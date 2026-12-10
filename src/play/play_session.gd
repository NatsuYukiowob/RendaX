class_name PlaySession
extends Node
## 把純邏輯接上畫面與聲音：音訊節點、SongClock 收斂、鍵盤輸入 → Judge → EnsoView。
##
## 時間一律由 SongClock 給（譜面秒）。測試要能控制時間 → 取 ticks 的地方只有 _process／_input，
## 真正做事的是 tick(now_usec) 與 press(side, outer, now_usec)。
##
## 音訊：音樂走 Music bus（pitch_scale ＝ 速度，bus 上的 PitchShift 補回音高），打擊音走 Hit bus
## 不受變速影響。bus 在執行期用 AudioServer 建，不走 default_bus_layout.tres。
## 演出音效（連段語音、氣球破裂音、曲終音）：聽 view.fx_event，交給 sfx（Hit bus）；
## 氣球破裂音在 Android 跟咚一樣走 SoundPool。stop()／pause()／seek_to()／start() 停掉。

signal finished(summary: Judge.Summary)
## 這一局結束（緊接在這一局第一次 finished 之後，一局只發一次；seek 之後再 finished 不重發，start() 才算新的一局）。
## kind ＝ run_kind()（&"formal"／&"auto"／&"practice"）、result ＝ 那一刻的 end_result()
signal run_ended(kind: StringName, result: StringName, summary: Judge.Summary)

const MUSIC_BUS := "Music"
const HIT_BUS := "Hit"
## 最後一個音符之後再跑幾秒才算結束
const TAIL := 3.0
## 第一顆音符之前至少要留幾秒給音符進場
const LEAD_IN := 2.0
## 練習變速的範圍
const MIN_SPEED := 0.5
const MAX_SPEED := 1.0
## 變速一階
const SPEED_STEP := 0.05
## SoundPool 依序載的檔（皮膚相對路徑）：_pool.play(i) 的 i。氣球破裂音跟咚同時響，所以也走 SoundPool
const POOL_SOUNDS := ["Sound/Taiko/0.Taiko/don.ogg", "Sound/Taiko/0.Taiko/ka.ogg", "Sound/Taiko/Balloon.ogg"]
const POOL_BALLOON := 2
## 氣球破裂音在 SoundPool 的音量＝咚的 0.9 倍（線性）
const POOL_BALLOON_VOLUME := 0.9

var clock := SongClock.new()
var judge: Judge = null
var view: EnsoView = null
var hud: PlayHud = null
var skin: SkinLoader = null
var music: AudioStreamPlayer = null
var don_player: AudioStreamPlayer = null
var ka_player: AudioStreamPlayer = null
## Android 的低延遲打擊音（咚、咔、氣球破裂音：POOL_SOUNDS）。null ＝ 用上面兩個 player 與 sfx
var _pool: AndroidHitSound = null
## 連段語音、氣球破裂音（桌面）、曲終音
var sfx: Sfx = null
var pitch_shift: AudioEffectPitchShift = null
var speed: float = 1.0
var music_started: bool = false
var music_start_pos: float = 0.0  # play() 時給的音訊位置（秒）
## 診斷（不影響行為）：開局那一次開播後 DIAG_WINDOW_USEC 內每次 sync 的誤差，窗口結束印一行摘要（music_start_line）。
## seek／A-B 循環／暫停後繼續的開播不收，免得短迴圈洗 log；窗口結束前暫停、seek、停止就作廢
const DIAG_WINDOW_USEC := 500_000
var _diag_pending: bool = false  # start() 設：下一次開播是開局那一次
var _diag_until_usec: int = -1  # 收集到這個時刻為止；-1＝沒在收
var _diag_errs := PackedFloat64Array()
var music_start_diag: String = ""  # 最近印出的那一行（測試讀）
var start_usec: int = 0
## 開場的譜面時間（通常是負的：要從音訊 0 秒之前起算，前奏才播得到）
var start_time: float = 0.0

## 曲子結束（最後音符＋TAIL，全部路線取最長）：進度條、seek、AB 的範圍。這一局的結束看 session_end()
var _end_time: float = 0.0
var _finished: bool = false
## 曲終演出（EndShow）：起點照 judge.playlist.revision 快取（全掃音符是 O(n)，不每幀算）
var _show_start: float = INF
var _show_rev: int = -1
## 播到起點（減提前量）時查一次的結果（EndShow.result_of）；還沒查是 false。start()／seek_to()／換線重置
var _show_checked: bool = false
var _show_result: StringName = &""
## 局的種類：查結果的同一刻定下、之後按 AUTO／暫停不改；_reset_show() 清回 &"practice"。從來沒查（A-B 循環中、
## 目前路線沒有音符）就維持 &"practice"
var _run_kind: StringName = &"practice"
## 這一局發過 run_ended 沒有：只在 start() 歸零，seek 不歸零
var _run_ended: bool = false
## 這一局有沒有 seek 跳過的音符（Judge.seek 把落點之前記成 SKIPPED、不進魂槽）。seek_to() 每次照當下的路線重掃、start() 清掉；
## 換線不重掃（路線重建時音符物件可能換掉，掃新路線會漏）。有跳過 → 魂槽是殘缺的，_check_show 當練習局
var _skipped_notes: bool = false
## 暫停中（練習操作與中斷都會設）
var paused: bool = false
var _pause_at: float = 0.0
## 這一局的譜面起點（含前奏）。seek 會改 start_time，進度條要的是固定的那個起點。
var _song_start: float = 0.0
## AB 循環的兩端（已對齊小節）。沒設是 NAN。
var loop_a: float = NAN
var loop_b: float = NAN
## 重播腳本（null ＝ 不重播）。tick_at() 依 (上一幀, 這一幀] 把它的輸入送進 press_at()
var replay: Replay = null
## 非 null 時 press_at() 把每一下輸入收進去（開發用的遊玩紀錄）；start()、seek_to() 會清空
var record: RunRecord = null
## start(..., silent) 的值：true ＝ 不播音樂與打擊音、時鐘不跟音訊同步（桌面逐幀渲染、測試）
var _silent: bool = false
## 自動演奏開關（工具列的 AUTO）。start() 不重設：換局維持上一局的值
var auto: bool = false
var _last_t: float = 0.0  # 最近一次 tick_at 的譜面時間（暫停中切 AUTO 時給時間碼用）
var _course_key: String = ""
var _song_dir: String = ""
var _replay_t: float = -INF  # 上一次 tick_at 的譜面時間
var _replay_side: int = 0  # 重播輸入左右手交替
var _replay_bound: Replay = null  # 已經對 judge.playlist 建好輸入表的腳本
var _replay_rev: int = -1  # 建表時的 judge.playlist.revision：分岐換線會變 → 要重建


func _ready() -> void:
	_ensure_buses()
	music = AudioStreamPlayer.new()
	music.bus = MUSIC_BUS
	add_child(music)
	# 咚與咔各一個 player：stream 在 start() 指派一次。每次打擊重新指派 stream 會把正在響的聲音
	# 切掉，max_polyphony 就失去意義（連打會變成斷音）。
	don_player = _make_hit_player()
	ka_player = _make_hit_player()
	sfx = Sfx.new()
	add_child(sfx)
	view = EnsoView.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	view.fx_event.connect(_on_fx_event)
	# HUD 在 view 之後 add_child → 畫在上層。它發出來的意圖全部由這裡接。
	hud = PlayHud.new()
	add_child(hud)
	hud.drum_pressed.connect(func(side: int, outer: bool) -> void: press(side, outer, Time.get_ticks_usec()))
	hud.seek_requested.connect(func(ratio: float) -> void: seek_to(time_at(ratio)))
	hud.toolbar_action.connect(_on_toolbar_action)
	# 一幀內的多次敲擊不要被合併成一個事件（節奏遊戲要每一下都進 Judge）
	Input.use_accumulated_input = false
	set_process(false)


## 音檔讀不到 → ERR_CANT_OPEN；讀得到但不是認得的格式 → ERR_FILE_UNRECOGNIZED（不得崩潰）
## silent：不需要音檔、不建音訊播放（桌面渲染工具與測試用合成時鐘自己呼叫 tick_at）
func start(chart: TjaChart, course_key: String, song_dir: String, skin_loader: SkinLoader, silent := false) -> Error:
	if music == null or view == null:
		return ERR_UNCONFIGURED  # 還沒進場景樹（_ready 才建音訊節點與畫面）
	if not chart.courses.has(course_key):
		return ERR_INVALID_PARAMETER
	var stream: AudioStream = null
	if not silent:
		var music_path := song_dir.path_join(chart.wave)
		if chart.wave.is_empty() or not FileAccess.file_exists(music_path):
			return ERR_CANT_OPEN
		stream = SkinLoader.load_audio(music_path)
		if stream == null:
			return ERR_FILE_UNRECOGNIZED
	_silent = silent
	_course_key = course_key
	_song_dir = song_dir

	skin = skin_loader
	judge = Judge.new(chart.courses[course_key])
	if record != null:
		record.clear()
	# 速度要重新套到新的 Judge 與音訊上：Judge.speed 預設 1.0，不設的話時鐘走 0.5 倍、判定卻用
	# 1.0 倍換算，窗會寬一倍；Music bus 的 PitchShift 是 AudioServer 的全域物件，上一局留下的
	# pitch_scale 會讓這一局原速播放卻高一個八度。
	_apply_speed()
	music.stream = stream
	if _pool != null:
		_pool.release()
		_pool = null
	if not silent:
		don_player.stream = skin.audio("Sound/Taiko/0.Taiko/don.ogg")
		ka_player.stream = skin.audio("Sound/Taiko/0.Taiko/ka.ogg")
		var pool_paths := PackedStringArray()
		for rel: String in POOL_SOUNDS:
			pool_paths.append(skin.root.path_join(rel))
		_pool = AndroidHitSound.create(pool_paths)
		if _pool != null: print("hit sound: " + _pool.report())
	if sfx != null:
		sfx.setup(skin, silent)  # 會先 stop_all：重開時上一局的曲終音停掉
		sfx.preload_streams(Sfx.preload_list(chart.courses[course_key]))  # silent 不載
	music_started = false
	_cancel_start_diag()
	_diag_pending = true
	_finished = false
	_run_ended = false
	_skipped_notes = false
	_reset_show()
	_show_rev = -1  # 新的 Judge 的 playlist.revision 會跟上一局的撞號 → 一定要重算起點
	# 要掃過全部路線，不能只看 judge.playlist.notes（開局是 N）：分岐譜走到更長的 M 會被提早
	# stop()，實測最糟的一首（oni）是 N 99.38 秒 vs M 120.05 秒，砍掉 17.7 秒
	_end_time = TAIL
	for path: TjaChart.Path in chart.courses[course_key].paths.values():
		for n in path.notes:
			_end_time = maxf(_end_time, maxf(n.time, n.end_time) + TAIL)

	var settings := Settings.load_default()  # 開曲讀一次、演奏中不換
	clock.user_offset = Settings.offset_cms(settings.get_value(Settings.KEY_AUDIO_OFFSET, 0)) / 100000.0  # 0.01ms → 秒
	# 譜面時間 ＝ 音訊秒數 ＋ OFFSET（SongClock）。TJA 的 OFFSET 多半是負的（譜面第一小節落在
	# 音訊的 −OFFSET 秒處）→ 從譜面 0 開始會把前奏整段跳掉，所以起點取 OFFSET 與 −LEAD_IN 的較早者。
	# 音樂要比時鐘提早 lead 開播（tick()）：起點再早 lead，音檔才能從開頭附近放（lead 為負時不用；silent 沒有音樂，
	# 起點不動，逐幀渲染的步進格點才不會隨這台機器的輸出延遲變）。沒有留餘量：音檔開頭少放的量＝這裡取錨點到第一次
	# tick() 之間的時間，再加上開播那一刻的 since_mix×speed（最多一個混音週期）；時鐘與音樂仍然對齊、不會跳。
	clock.offset = chart.offset
	clock.speed = speed  # output_latency 由上面的 _apply_speed() 設（要含 PitchShift 的延遲）
	var head := 0.0 if silent else maxf(clock.lead(), 0.0)
	start_time = minf(chart.offset - head, -LEAD_IN)
	_song_start = start_time
	_replay_t = start_time
	_last_t = start_time
	_replay_side = 0
	_replay_bound = null  # 新的 Judge／playlist → 腳本要重新對一次
	paused = false
	clear_ab()
	var l := Layout.load_default()
	var drum_mode := PlayHud.drum_mode_from_key(str(settings.get_value(Settings.KEY_DRUM_MODE, "")))
	var info := {"sets": StageSets.roll(skin.root), "drum_mode": drum_mode}  # 這一局的資訊：選組每局抽一次（seek／A-B 走 view.reset()，不重抽）
	info["title"] = chart.title  # 曲名（FxSongTitle；TjaParser 已經 TITLEJA 優先）
	view.setup(skin, l, judge, info)  # speed_mult 是使用者的音符速度設定，不在這裡重設
	set_input_enabled(true)
	if hud != null:
		hud.setup(skin, l)
		hud.drum_mode = drum_mode
		hud.drum_enabled = true
		hud.speed = speed
	replay = null
	if auto:
		_attach_auto_replay()  # judge 與 hud 都建好之後；內含 judge.practice = true
		if replay != null and not replay.sets.is_empty():
			view.apply_sets(replay.sets)  # 腳本記的組優先（開演前；中途開 AUTO 不換組）
	start_usec = Time.get_ticks_usec()
	clock.start(start_time, start_usec)
	set_process(true)
	return OK


func stop() -> void:
	set_process(false)
	clock.stop(Time.get_ticks_usec())
	if music != null:
		music.stop()
	music_started = false
	_cancel_start_diag()
	if sfx != null:
		sfx.stop_all()


## 暫停（練習操作，也是中斷處理）。音樂停掉而不是只 pause stream：
## 繼續時要從小節的預備拍重播，停在原位沒有意義。
## 這一局已經結束（finished 發過、停在全黑）就不理：不然繼續會 seek、再發一次 finished
func pause() -> void:
	if paused or judge == null or _finished:
		return
	paused = true
	if hud != null:
		hud.drum_enabled = false
	_pause_at = clock.time(Time.get_ticks_usec())
	clock.stop(Time.get_ticks_usec())
	if music != null:
		music.stop()
	music_started = false
	_cancel_start_diag()
	if sfx != null:
		sfx.stop_all()
	judge.practice = true
	judge.frozen = true


## 繼續 ＝ seek(暫停點所在小節)。例外：暫停點之後已經沒有東西可判（過了最後一顆音符與最後一個分岐點
## 的較晚者再加不可窗）→ 從暫停處接著播（_resume_show），不論查過結果沒有、查到哪一種：seek 會把落點小節
## 之前的音符記成跳過，finished 帶出殘缺的成績、打完的局沒有演出。還沒查的話照常在起點查（pause() 已設 practice →
## 沒過關是 &""）。不可窗跟 Judge 一樣乘 speed（換成譜面秒）。_show_start 是 INF（目前路線沒有音符）時不成立
func resume() -> void:
	if not paused:
		return
	paused = false
	if hud != null:
		hud.drum_enabled = true
	var w_bad := Rules.windows(judge.course.name)[2] * speed
	if _pause_at >= _show_start - EndShow.START_DELAY + w_bad:
		_resume_show()
		return
	seek_to(_pause_at)


## 最後一顆音符之後暫停再繼續：不 seek——Judge.seek 會把落點之前的音符記成跳過，重查到的是殘缺魂槽的結果。
## 時鐘從暫停點接著跑（暫停的時間不算進演出的年齡）；結果、畫面、Judge 都不動，finished 照原訂的時刻發；
## 曲終音不補播（暫停時 stop_all 了）。樂曲交給 tick()：從暫停點對應的音訊位置＋lead 起播，那個位置超過音檔長度就不放
func _resume_show() -> void:
	start_time = _pause_at
	start_usec = Time.get_ticks_usec()
	clock.start(_pause_at, start_usec)


## 跳到 chart_time 所在小節（規則在 Judge.seek()，這裡只負責重設時鐘與音訊）
func seek_to(chart_time: float) -> void:
	if judge == null:
		return
	var plan := judge.seek(clampf(chart_time, _song_start, _end_time))
	if record != null:
		record.clear()  # 跳過的音符不進成績，這一局之後算練習局，收到的輸入不再對得上 Judge
	_skipped_notes = judge.playlist.notes.any(func(n: TjaChart.Note) -> bool: return judge.result_of(n) == Judge.Res.SKIPPED)
	if music != null:
		music.stop()
	music_started = false
	_cancel_start_diag()
	if sfx != null:
		sfx.stop_all()  # 曲終音、語音
	start_time = plan.start_time
	_replay_t = plan.start_time  # 重播從預備拍起重新送；更早的輸入一律不送（AB 循環、拖進度條都走這裡）
	start_usec = Time.get_ticks_usec()
	clock.start(plan.start_time, start_usec)
	if paused:
		# 暫停中拖進度條：時鐘不能跑起來，而且繼續時要回到拖過去的位置而不是原本的暫停點
		clock.stop(start_usec)
		_pause_at = plan.bar_time
	_finished = false
	_reset_show()  # 演出取消；拖回去重播到起點時再查一次結果
	set_process(true)  # 曲終時 stop() 關掉了，拖回去要能繼續跑
	if view != null:
		view.reset()
		view.advance(plan.start_time)  # 第一次 advance 只建快照，不會把過去的判定噴成特效


## AB 段落循環（A、B 對齊小節；播到 B 時 seek(A)）
func set_a(t: float) -> void:
	_set_loop(t, true)


func set_b(t: float) -> void:
	_set_loop(t, false)


func clear_ab() -> void:
	loop_a = NAN
	loop_b = NAN


func _set_loop(t: float, is_a: bool) -> void:
	if judge == null:
		return
	judge.practice = true
	judge.frozen = true
	var at := judge.playlist.bar_at(clampf(t, _song_start, _end_time))
	if is_a:
		loop_a = at
	else:
		loop_b = at
	if is_nan(loop_a) or is_nan(loop_b):
		return
	if loop_a > loop_b:
		var tmp := loop_a
		loop_a = loop_b
		loop_b = tmp
	if is_equal_approx(loop_a, loop_b):
		clear_ab()  # 兩點同一小節 → 區間是 0，會變成每幀都在 seek


## 整首（含前奏與尾巴）的譜面長度，進度條與 seek 的上界
func duration() -> float:
	return _end_time


## 進度條的 0~1 換回譜面時間
func time_at(ratio: float) -> float:
	return _song_start + clampf(ratio, 0.0, 1.0) * (_end_time - _song_start)


## 來電、切到背景、失去焦點 → 自動暫停
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pause()
	elif what == NOTIFICATION_PREDELETE and _pool != null:
		_pool.release()  # SoundPool 佔著系統的音訊 track，不放會漏到 App 結束


## 練習變速（範圍 0.5x–1.0x）。音高用 bus 上的 PitchShift 補回來。
## 變速是練習功能 → 分岐凍結在當下那條，之後只接受 request_path。
func set_speed(s: float) -> void:
	speed = clampf(s, MIN_SPEED, MAX_SPEED)
	_apply_speed()
	if view != null and judge != null and not _finished:  # 結束後停在全黑：不重推（τ 會照新速度重算成演出中途）
		view.advance(view.now)  # reset 後第一次 advance 只建快照：現在先建，這一幀之後判到的打擊才有演出（不用 _last_t：seek 不更新它）
	if judge != null:
		judge.practice = true
		judge.frozen = true  # 真正擋自動分岐的是這個旗標（judge.gd 的 update()）


## 工具列的速度鈕：0.05 一階往下，到底回 1.0
func cycle_speed() -> void:
	var next := snappedf(speed - SPEED_STEP, SPEED_STEP)  # snapped：按十次不會被浮點誤差推過頭
	set_speed(next if next >= MIN_SPEED else MAX_SPEED)


func _on_toolbar_action(action: String) -> void:
	match action:
		"pause": resume() if paused else pause()
		"speed": cycle_speed()
		"set_a": set_a(clock.time(Time.get_ticks_usec()))
		"set_b": set_b(clock.time(Time.get_ticks_usec()))
		"clear_ab": clear_ab()
		"auto": set_auto(not auto)


## 自動演奏開關。開：掛上曲子資料夾的 replay-<難度>.json，讀不到或對不上譜面就用全良腳本；
## 關：拿掉腳本。游標每幀都在走，所以中途開只會送出開了之後的輸入。
func set_auto(on: bool) -> void:
	if judge == null:
		return
	auto = on
	if on:
		_attach_auto_replay()
	else:
		replay = null
	_feed_hud_auto(_pause_at if paused else _last_t)  # 暫停中 tick_at 不跑，這裡就要讓 HUD 對上新狀態


## 自動演奏鈕的亮底與時間碼（t 是譜面時間）
func _feed_hud_auto(t: float) -> void:
	if hud == null:
		return
	hud.auto_on = auto
	hud.timecode_ms = int(round(t * 1000.0)) if auto else -1


func _attach_auto_replay() -> void:
	judge.practice = true  # 自動演奏不算正式成績
	var path := _song_dir.path_join("replay-%s.json" % _course_key)
	replay = null
	if FileAccess.file_exists(path):
		var r := Replay.load_file(path)
		if r != null:
			var err := r.validate(judge.playlist)
			if err.is_empty():
				replay = r
			else:
				push_error("重播腳本對不上譜面，改用全良：%s（%s）" % [path, err])
	if replay == null:
		replay = Replay.perfect(judge.playlist.course)
	# 全良腳本是照開局路線建的：中途開 AUTO 時可能已經換過線 → 交給 _bind_replay() 對目前的 playlist 建表
	_replay_bound = null
	_bind_replay()


## 把目前的 speed 套到時鐘、判定與音訊上。start() 也要跑一次：Judge 是新建的（speed 預設 1.0），
## 而 Music bus 與它的 PitchShift 是 AudioServer 的全域物件，會留著上一局的值。
func _apply_speed() -> void:
	clock.set_speed(speed, Time.get_ticks_usec())
	if judge != null:
		judge.speed = speed
		if not is_equal_approx(speed, 1.0):
			# 帶速度就一定是練習：新開的一局也要凍結分岐、標記成練習，不能當正式成績
			judge.practice = true
			judge.frozen = true
	if music != null:
		music.pitch_scale = speed
	if pitch_shift != null:
		pitch_shift.pitch_scale = 1.0 / speed
	if hud != null:
		hud.speed = speed
		hud.queue_redraw()
	if view != null:
		view.speed = speed  # 演出的 real 時鐘＝譜面秒 ÷ 練習速度
		view.reset()  # 進行中的演出以舊速度起算，清掉不補播
	clock.output_latency = output_latency(AudioServer.get_output_latency(), OS.get_name()) + _pitch_shift_latency()


## Godot 4.7.2 的 Android 只有 OpenSL 驅動（固定 44100Hz、走不到 fast track），get_output_latency() 回 0。
## S22+ 的 `dumpsys media.audio_flinger` 量到這條 AudioTrack 的 Latency＝129～131ms（2026-11-11）。
## 已知限制：一台機器量的值；使用者用設定的 audio_offset_ms（clock.user_offset）自己調
const ANDROID_OUTPUT_LATENCY := 0.13


static func output_latency(reported: float, os_name: String) -> float:
	if reported <= 0.0 and os_name == "Android":
		return ANDROID_OUTPUT_LATENCY
	return reported


## AudioEffectPitchShift 的 STFT 要先填滿 FIFO 才有輸出，固定晚 fft − fft/oversampling 個取樣
## （預設 2048 − 512 ＝ 1536 ≈ 35ms）。`pitch_scale == 1.0` 時引擎整段 bypass
## （servers/audio/effects/audio_effect_pitch_shift.cpp 的 is_equal_approx 判斷）→ 原速不補。
## **補償值是從引擎原始碼算的，沒有用耳朵／示波器驗過**，練習速度的對拍感要實機確認。
func _pitch_shift_latency() -> float:
	if pitch_shift == null or is_equal_approx(speed, 1.0):
		return 0.0
	var fft := float(256 << pitch_shift.fft_size)  # FFT_SIZE_256..4096 ＝ enum 0..4
	return (fft - fft / float(pitch_shift.oversampling)) / AudioServer.get_mix_rate()


func _process(_delta: float) -> void:
	tick(Time.get_ticks_usec())


## 一幀（真實時鐘）：算出譜面時間 → 音訊開播與收斂 → tick_at
## 時鐘是「聽到的」位置，混音器放出去的聲音要再過 lead 才到耳朵 → 音樂從「時鐘對應的音訊位置＋lead−since_mix×speed」
## 開播，開播那一刻量到的位置就等於時鐘（不然第一次 sync 會把時鐘往回拉 lead，畫面抽一下）。開局、seek、A-B 循環、
## 暫停後繼續都是 music_started 歸零後走這裡開播；位置超過音檔長度就不放。
func tick(now_usec: int) -> void:
	if judge == null or paused:
		return
	var t := clock.time(now_usec)
	# 扣掉距上次混音的時間：get_playback_position() 到下一次混音前停在 play() 給的位置，sync 量的是「讀數＋since_mix」，
	# 不扣的話開播後量到的誤差恆等於開播那一刻的 since_mix×speed（0～一個混音週期），只能靠 GAIN 慢慢收斂
	var play_at := clock.audio_pos(t) + clock.lead() - _since_mix() * speed
	if not music_started and play_at >= 0.0 and music.stream != null:
		music_started = true
		# 落點（＋lead）已過音檔結尾就不放、視為已開播：Ogg／MP3 超過長度的 seek 可能繞回曲頭。長度未知（0）照放
		var length := music.stream.get_length()
		if length <= 0.0 or play_at < length:
			music.play(play_at)
			music_start_pos = play_at
			if _diag_pending:
				_diag_until_usec = now_usec + DIAG_WINDOW_USEC
				_diag_errs.clear()
		_diag_pending = false
	# 前奏（OFFSET 為正）期間不 sync：音訊還沒開始，位置是 0，會把時鐘拉回去
	if music_started and music.playing:
		var err := _sync_clock(now_usec)
		if _diag_until_usec >= 0:
			if now_usec < _diag_until_usec:
				_diag_errs.append(err)
			else:
				music_start_diag = music_start_line(clock.lead(), _diag_errs)
				print(music_start_diag)
				_diag_until_usec = -1
	tick_at(t)


func _cancel_start_diag() -> void:
	_diag_pending = false
	_diag_until_usec = -1


## 開局開播後的誤差摘要（毫秒、小數一位）。誤差與 lead 都是譜面秒×1000：1x 時等於真實毫秒
static func music_start_line(lead: float, errs: PackedFloat64Array) -> String:
	if errs.is_empty():
		return "clock: music start lead_ms=%.1f n=0" % (lead * 1000.0)
	var lo := INF
	var hi := -INF
	var sum := 0.0
	for e in errs:
		lo = minf(lo, e)
		hi = maxf(hi, e)
		sum += e
	return "clock: music start lead_ms=%.1f first_ms=%.1f mean_ms=%.1f min_ms=%.1f max_ms=%.1f n=%d" % [
		lead * 1000.0, errs[0] * 1000.0, sum / errs.size() * 1000.0, lo * 1000.0, hi * 1000.0, errs.size()]


## 讀音訊位置、收斂時鐘；回傳 SongClock.sync 的誤差。測試覆寫這裡注入音訊讀數（headless 讀不到真的位置）
func _sync_clock(now_usec: int) -> float:
	return clock.sync(music.get_playback_position(), _since_mix(), now_usec)


## 距上一次混音的真實秒數。測試覆寫（headless 的 Dummy 驅動一次混一大塊，值在 0～0.1 秒之間亂跳）
func _since_mix() -> float:
	return AudioServer.get_time_since_last_mix()


## 一幀（給定譜面時間 t）：AB 循環 → 重播輸入 → 判定 → 畫面 → 曲終。
## 桌面逐幀渲染與測試用合成時鐘直接呼叫這個（silent 開局時不碰音樂與時鐘同步）。
func tick_at(t: float) -> void:
	if judge == null or paused or view == null:
		return  # view＝null：run_ended 之後演奏畫面已放掉（PlayMain.release_play_view）
	if not is_nan(loop_a) and not is_nan(loop_b) and t >= loop_b:
		seek_to(loop_a)
		return
	_last_t = t
	_feed_replay(t)
	judge.update(t)
	_check_show(t)  # 在 view.advance 之前：查到結果的那一幀畫面就拿得到
	view.advance(t)
	if hud != null:
		hud.set_progress(progress_at(t))
		_feed_hud_auto(t)
	if not _finished and t > session_end():
		_finished = true
		stop()  # 不然時鐘停了、畫面凍在最後一幀，音樂卻繼續播到檔案結束
		# finished 的接收端可能 seek／重開：run_ended 要帶的先取好
		var sum := judge.summary()
		var kind := _run_kind
		var result := _show_result
		# 先鎖再發：finished 的接收端若重開（start() 把旗標清掉），回來不能再把新的一局的旗標設成 true
		var first := not _run_ended
		_run_ended = true
		finished.emit(sum)
		if first:
			run_ended.emit(kind, result, sum)


## 這一局在譜面時間幾秒結束（stop()＋finished）。最近一次 tick_at 已查到曲終結果（四種任一，end_result() 非空）→
## 起點＋演出長度（實際秒，換成譜面秒要乘 speed），但不早於 _end_time；否則（練習局沒過關、還沒到）＝_end_time。
## 不早於 _end_time：分岐譜走較短路線時不可比最長路線的 TAIL 早結束（音樂會被截、進度條走不完）。
## 進度條與 seek 的範圍不看這個。
func session_end() -> float:
	if _show_result != &"":
		return maxf(_end_time, _show_start + EndShow.length() * speed)
	return _end_time


## 曲終結果（EndShow.result_of）；還沒查到、練習局沒過關是 &""。這個值變成非空的那一幀播曲終音（_check_show）
func end_result() -> StringName:
	return _show_result


## 局的種類（_run_kind）；還沒查到結果是 &"practice"
func run_kind() -> StringName:
	return _run_kind


## 演奏畫面收不收輸入（成績畫面顯示期間關掉）。關：這裡與 hud 的 _unhandled_input 都不跑、hud 藏起來。start() 一律設回開
func set_input_enabled(on: bool) -> void:
	set_process_unhandled_input(on)
	if hud != null:
		hud.set_process_unhandled_input(on)
		hud.visible = on


## 每幀（judge.update 之後、view.advance 之前）：換線就重算起點並取消已查的結果（曲終音已經在響就停掉）；播到
## 起點 − 裝置延遲×speed（曲終音跟第一幀對齊的時刻）時查一次結果，交給畫面、播曲終音（一次）。
## 裝置延遲＝clock.output_latency 扣掉 PitchShift 的延遲：變速時時鐘的延遲含 PitchShift（_apply_speed），
## 曲終音走 Hit bus、不經 PitchShift，照扣會早約 35ms。
## 那時已過最後一顆音符的不可窗（1.5 秒遠大於不可窗＋延遲），結果不會再變；seek 會重置。
## 練習局＝Judge.practice 而且不是 AUTO：practice 由 seek（拖進度條、暫停後繼續、A-B 跳回）、A-B 設點、
## 變速、request_path 設；AUTO 也會設，所以要排除。另外這一局有 seek 跳過的音符（_skipped_notes）也算：
## 魂槽是殘缺的，AUTO 跳段沒過關不可播失敗。
func _check_show(t: float) -> void:
	if judge.playlist.revision != _show_rev:
		_show_rev = judge.playlist.revision
		_show_start = EndShow.start_time(judge.playlist)
		if _show_result != &"" and sfx != null:
			sfx.stop_all()  # 查到結果之後才換線（練習局 request_path）：上一個起點的曲終音不留著
		_reset_show()
	if not _show_checked and t >= _show_start - maxf(clock.output_latency - _pitch_shift_latency(), 0.0) * speed:
		_show_checked = true
		if not is_nan(loop_a) and not is_nan(loop_b):
			# A-B 循環中：播到 B 就跳回 A（seek_to 會重置），到不了曲終 → 不查、不播。
			# 循環在這之後才取消 → 這一局維持 &""（不從中途冒出演出、不播曲終音），照曲子結束收
			return
		var practiced := (judge.practice and not auto) or _skipped_notes
		_show_result = EndShow.result_of(judge.summary(), practiced)
		_run_kind = &"practice" if practiced else (&"auto" if auto else &"formal")
		if view != null:
			view.set_end_result(_show_result)
		if _show_result != &"" and sfx != null:
			var se: Array = Sfx.END[_show_result]
			sfx.play(se[0], se[1])


func _reset_show() -> void:
	_show_checked = false
	_show_result = &""
	_run_kind = &"practice"
	if view != null:
		view.set_end_result(&"")


## side：0 左 1 右；outer：true ＝邊（咔）。回傳 Judge.Hit
func press(side: int, outer: bool, now_usec: int) -> int:
	return press_at(side, outer, clock.time(now_usec))


## 在譜面時間 t 打一下：觸控、鍵盤與重播都走這裡。回傳 Judge.Hit
func press_at(side: int, outer: bool, t: float) -> int:
	if judge == null or paused or view == null:
		return Judge.Hit.EMPTY  # 暫停中不判定、不播打擊音；view＝null：演奏畫面已放掉
	var kind := Judge.KA if outer else Judge.DON
	# Judge.hit() 內部會先 update()，不要自己先呼叫
	if record != null:
		record.add(t, kind, side)
	var result := judge.hit(t, kind)
	if record != null and (result == Judge.Hit.ROLL or result == Judge.Hit.BALLOON or result == Judge.Hit.POP):
		record.add_roll_hit(t)
	if not _silent:
		_play_hit(kind)
	view.drum_hit(side, outer, t)  # 事件時間是這一下自己的時間；畫面由這一幀的 advance() 重算
	return result


## 把重播腳本在 (上一幀, t] 的輸入依序送進 press_at（用輸入自己的時間判定，不是這一幀的時間）。
## 每個輸入只送一次：_replay_t 只往前走，seek_to() 才會把它重設到預備拍；
## 時鐘沒 seek 卻往回一點（Judge 沒重置）時不重送，不然同一下會打兩次。
##
## 分岐換線（judge.playlist.revision 變了）時輸入表要照新路線重建：每一下送之前先讓 Judge 結算到這一下的時間
## （Judge.hit() 本來也會先 update()，判定結果不變），換了線就重建、從上一個已送的時間接著送（不重送也不漏送）。
## 一幀可能同時涵蓋結算時刻與新路線的音符（大步長的渲染、結算時刻＝分岐點），所以不能只在每幀開頭檢查。
func _feed_replay(t: float) -> void:
	_bind_replay()
	var from := _replay_t
	while replay != null:
		var switched := false
		for e in replay.inputs_between(from, t):
			judge.update(e["t"])
			if judge.playlist.revision != _replay_rev:
				switched = true
				break
			press_at(_replay_side, e["kind"] == Judge.KA, e["t"])
			_replay_side = 1 - _replay_side
			from = e["t"]
		if not switched:
			break
		_bind_replay()
	_replay_t = maxf(_replay_t, t)


## replay 還沒對目前的 judge.playlist 建表（新指定的腳本、或分岐換線之後）就建。
## 全良腳本照目前的路線重新產生，一定對得上；檔案腳本對不上時：
## - 還沒建過表（開局前後指定）→ push_error、不重播；
## - 換線之後（含換線後才指定；目前的音符不再是開局路線那一串）→ 一律 push_error 一次、改用全良。檔案腳本是開局
##   路線錄的：就算新路線音符數相同、validate() 會過，res／dt 也是別的音符的，不能默默套上去。
func _bind_replay() -> void:
	if replay == null or (replay == _replay_bound and judge.playlist.revision == _replay_rev):
		return
	# 檔案腳本是開局路線錄的：不管是建過表、還是換線後才指定的，目前路線不是開局路線就不能套
	if not replay.is_perfect() \
			and judge.playlist.notes != Playlist.new(judge.playlist.course).notes:
		push_error("重播腳本是開局路線錄的，分岐換線後改用全良")
		replay = Replay.perfect(judge.playlist.course)
	var err := replay.validate(judge.playlist)  # 全良腳本照目前路線重建，一定對得上
	if not err.is_empty():
		push_error("重播腳本對不上譜面：%s" % err)
		replay = null
	_replay_bound = replay
	_replay_rev = judge.playlist.revision


## 譜面時間 t 的 0~1 播放進度（給進度條）
func progress_at(t: float) -> float:
	var span := _end_time - _song_start
	if span <= 0.0:
		return 0.0
	return clampf((t - _song_start) / span, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var now_usec := Time.get_ticks_usec()
	if event.is_action_pressed("drum_left_don"):
		press(0, false, now_usec)
	elif event.is_action_pressed("drum_right_don"):
		press(1, false, now_usec)
	elif event.is_action_pressed("drum_left_ka"):
		press(0, true, now_usec)
	elif event.is_action_pressed("drum_right_ka"):
		press(1, true, now_usec)
	else:
		return
	get_viewport().set_input_as_handled()


func _play_hit(kind: int) -> void:
	if _pool != null and _pool.play(0 if kind == Judge.DON else 1):
		return
	var player := don_player if kind == Judge.DON else ka_player
	if player != null and player.stream != null:
		player.play()


## 演出事件（EnsoView.fx_event）→ 聲音。連段語音在事件那一幀播、不補償延遲（只補曲終音）。
## silent 時 sfx 自己不播；_pool 只在非 silent 的 Android 才有
func _on_fx_event(ev: Dictionary) -> void:
	if sfx == null:
		return
	match ev["type"]:
		&"combo":
			var rel := Sfx.combo_voice(ev["n"])
			if not rel.is_empty():
				sfx.play(rel, Sfx.COMBO_DB)
		&"balloon_pop":
			var rel: String = POOL_SOUNDS[POOL_BALLOON]
			if _pool != null and _pool.play(POOL_BALLOON, POOL_BALLOON_VOLUME):
				sfx.record(rel, linear_to_db(POOL_BALLOON_VOLUME), "SoundPool %s" % POOL_BALLOON_VOLUME)
			else:
				sfx.play(rel, Sfx.BALLOON_DB)


func _make_hit_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = HIT_BUS
	p.max_polyphony = 8  # 連打不要互相截斷
	add_child(p)
	return p


func _ensure_buses() -> void:
	var music_idx := AudioServer.get_bus_index(MUSIC_BUS)
	if music_idx == -1:
		AudioServer.add_bus()
		music_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(music_idx, MUSIC_BUS)
		AudioServer.add_bus_effect(music_idx, AudioEffectPitchShift.new())
	pitch_shift = AudioServer.get_bus_effect(music_idx, 0) as AudioEffectPitchShift
	if pitch_shift == null:
		pitch_shift = AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(music_idx, pitch_shift)
	if AudioServer.get_bus_index(HIT_BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, HIT_BUS)
