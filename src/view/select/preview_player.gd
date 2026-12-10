class_name PreviewPlayer
extends Node
## 選曲的試聽：清單停在一首有音檔的歌 DWELL 秒之後，從 DEMOSTART 播那首歌的音檔；播完從 DEMOSTART 再來。
##
## 狀態：IDLE（沒有要試聽的，或讀不到）→ focus(路徑) → WAITING（數 DWELL）→ LOADING（WorkerThreadPool 在讀）→ PLAYING。
## - focus(同一個路徑)：什麼都不做（不重新計時、不重載、不從頭播）。focus(別的路徑)／focus("")／cancel()：停播、放掉解好的檔、
##   有在播才發 stopped，然後（新路徑）重新計時。
## - 讀檔只在 DWELL 之後、只在 worker 執行緒（捲動中主執行緒不解碼）。worker 的工作只碰一個 Job（RefCounted：loader、路徑、結果），
##   不碰這個節點；結果由 advance() 在主執行緒收。收到時「仍是同一次 focus、還在 LOADING、節點在樹上、不是 silent」才播，否則丟掉。
## - 一次只有一個工作在跑：舊的工作還沒做完時，新路徑的 DWELL 到了也先等它做完（丟掉結果）再開始讀 → 一次最多留一個解好的音檔。
## - 節點被 free 時還有工作在跑：NOTIFICATION_PREDELETE 等它做完（WorkerThreadPool 的工作一定要有人 wait；4.7.2 實測引擎結束時
##   還有沒收的工作會 abort）。解好的檔跟著 Job 一起放掉，不會留到演奏中。
## - 沒有 _process：時間由擁有者每幀叫 advance(delta)（SongSelect._process；測試直接叫）。
## - silent：照樣記 focus 與計時（測試看 focused()），但不讀、不播、不發訊號。
## - 開播印一行「preview: <檔名> from <秒>（載入 <ms> ms）」（ms＝worker 上 loader 花的時間；手機 logcat 看這行）。
## - player 走 Hit bus（跟 Sfx 同一條；bus 不存在時引擎退回 Master）。**不可走 Music bus**：那裡有 PitchShift、演奏的時鐘讀它。

const DWELL := 0.5
## advance 的 delta 上限（秒；同 ListScroll.MAX_DELTA）
const MAX_DELTA := 0.1

signal started
signal stopped

## path → AudioStream 或 null；在 worker 執行緒被叫（測試換成假的）
var loader: Callable = SkinLoader.load_audio
var silent := false

enum State { IDLE, WAITING, LOADING, PLAYING }

var _state := State.IDLE
var _path := ""
var _demostart := 0.0
var _start := 0.0
var _wait := 0.0
var _gen := 0          # 每次 focus 換路徑 +1；工作帶著它，收到時比對
var _job: Job = null
var _player: AudioStreamPlayer = null


class Job extends RefCounted:
	var loader: Callable
	var path := ""
	var gen := 0
	var id := -1
	var stream: AudioStream = null
	var usec := 0   # loader 花的時間（worker 上量）

	func run() -> void:
		var t0 := Time.get_ticks_usec()
		var s: Variant = loader.call(path)
		stream = s if s is AudioStream else null
		usec = Time.get_ticks_usec() - t0


func _init() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = PlaySession.HIT_BUS
	_player.finished.connect(_on_finished)
	add_child(_player)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job != null:
		WorkerThreadPool.wait_for_task_completion(_job.id)
		_job = null


## audio_path：絕對路徑；"" ＝現在沒有可試聽的。同一個路徑重複叫不重來
func focus(audio_path: String, demostart: float) -> void:
	if audio_path == _path:
		return
	_halt()
	_path = audio_path
	_demostart = demostart
	_gen += 1
	if audio_path != "":
		_state = State.WAITING
		_wait = DWELL


func cancel() -> void:
	focus("", 0.0)


## 每幀叫一次：收 worker 的結果、數 DWELL（delta 夾在 MAX_DELTA：setup 那一幀很長也不會一口氣跳過 DWELL）
func advance(delta: float) -> void:
	delta = minf(delta, MAX_DELTA)
	if _job != null and WorkerThreadPool.is_task_completed(_job.id):
		WorkerThreadPool.wait_for_task_completion(_job.id)
		var job := _job
		_job = null
		if _state == State.LOADING and job.gen == _gen:
			if job.stream != null and is_inside_tree() and not silent:
				_begin(job.stream)
				print("preview: %s from %.3f（載入 %.1f ms）" % [_path.get_file(), _start, job.usec / 1000.0])
			else:
				_state = State.IDLE   # 讀不到（或不在樹上）：這個路徑不再試，直到換路徑
	if _state == State.WAITING:
		_wait -= delta
		if _wait <= 0.0 and _job == null and not silent:
			_state = State.LOADING
			var job := Job.new()
			job.loader = loader
			job.path = _path
			job.gen = _gen
			job.id = WorkerThreadPool.add_task(job.run, false, "preview " + _path.get_file())
			_job = job


func is_playing() -> bool:
	return _state == State.PLAYING


## DWELL 已過：讀檔中，或排著等上一個工作收完（silent 永遠 false）
func loading() -> bool:
	return not silent and (_state == State.LOADING or (_state == State.WAITING and _wait <= 0.0))


## 目前 focus 的路徑（"" ＝沒有）
func focused() -> String:
	return _path


## 這次從哪裡播（demostart，超過長度＝0）；沒在播 -1
func start_pos() -> float:
	return _start if _state == State.PLAYING else -1.0


func player() -> AudioStreamPlayer:
	return _player


## 測試縫：有工作、而且 WorkerThreadPool 已經把它標成完成（還沒被 advance 收）
func job_done() -> bool:
	return _job != null and WorkerThreadPool.is_task_completed(_job.id)


func _begin(stream: AudioStream) -> void:
	_player.stream = stream
	var length := stream.get_length()
	_start = _demostart if _demostart >= 0.0 and _demostart < length else 0.0
	_player.play(_start)
	_state = State.PLAYING
	started.emit()


## 停播、放掉解好的檔；在跑的工作留著等收（gen 已不同，結果會被丟掉）
func _halt() -> void:
	var was := _state == State.PLAYING
	_state = State.IDLE
	_player.stop()
	_player.stream = null
	if was:
		stopped.emit()


func _on_finished() -> void:
	if _state == State.PLAYING:
		_player.play(_start)
