class_name Sfx
extends Node
## 演出音效：連段語音、氣球破裂音（桌面；Android 走 SoundPool）、曲終音。
## PlaySession 聽 EnsoView.fx_event 決定播什麼，這裡只管「載、播、停、記」。
##
## 每個檔一個 AudioStreamPlayer，掛 Hit bus（**不可掛 Music bus**：那裡有 PitchShift，變速會變調）。
## 檔各自一個 player → 氣球破裂音落在 1 秒的連段語音裡也不會把它切掉；同一個檔再播一次＝從頭播（新的蓋掉舊的）。
## 音量是相對樂曲的 dB（近似）。
##
## 缺檔不當機：play() 回 false；每個路徑一局只印一次「sfx: 找不到 <rel>」，在第一次播到它的時候。預載時缺的只記下、不印、
## 之後也不再讀檔（長譜的 1500.ogg…、沒有音效的皮膚每局一串雜訊）。
## 播成功印一行「sfx: <rel>」：手機 logcat 靠這行核對。play_quiet()（選曲的捲動 ka）不印這行。

## 連段語音（Combo/1P/<n>.ogg），相對樂曲
const COMBO_DB := -2.3
## 氣球破裂音（Taiko/Balloon.ogg），相對樂曲；Android 走 SoundPool 時是咚的 0.9 倍（PlaySession）
const BALLOON_DB := -0.8
## 曲終結果（EndShow.result_of）→ [檔, dB]。四種都只播一個檔
const END := {
	&"clear": ["Sound/EnsoGame/End/Clear.ogg", -0.8],
	&"fail": ["Sound/EnsoGame/End/Failed.ogg", -3.2],
	&"fc": ["Sound/EnsoGame/End/FullCombo.ogg", -2.2],
	&"dfc": ["Sound/EnsoGame/End/DondaFullCombo.ogg", -1.2],
}

## 每次 play()（與 record()、play_quiet()）記一筆 {"rel": String, "db": float, "ok": bool}；測試與核對用。一局一份：setup() 清空。
## 只留最後 LOG_MAX 筆（選曲畫面一直開著、捲動 ka 一條一筆，不可無限長）
@warning_ignore("shadowed_global_identifier")
var log: Array[Dictionary] = []
const LOG_MAX := 256
## play_quiet() 叫過幾次（log 會截掉舊的，次數在這裡數）
var quiet_plays := 0

var _skin: SkinLoader = null
var _silent: bool = true
var _players: Dictionary = {}  # rel → AudioStreamPlayer
var _missing: Dictionary = {}  # rel → bool：讀不到的檔（之後不再讀）；值＝這一局印過「找不到」了沒


## 換一套皮膚／開新的一局：停掉並丟掉上一局的 player、清空 log。silent ＝ 什麼都不載、不播（桌面逐幀渲染、測試）
func setup(skin: SkinLoader, silent: bool) -> void:
	stop_all()
	log.clear()
	for p: AudioStreamPlayer in _players.values():
		remove_child(p)
		p.queue_free()
	_players.clear()
	_missing.clear()
	_skin = skin
	_silent = silent


## 開曲時先讀好（演奏中不讀檔）。silent 什麼都不做；檔不存在的只記下、不印（播到時才印）
func preload_streams(rels: PackedStringArray) -> void:
	if _silent:
		return
	for rel in rels:
		_player(rel)


## silent 或沒有檔 → false；成功印一行「sfx: <rel>」。不管成不成功都記進 log
func play(rel: String, db: float) -> bool:
	return _play(rel, db, true)


## 同 play()，但成功時不印「sfx: <rel>」（選曲的捲動 ka：一條一聲，印出來洗版）；缺檔照樣印一次。quiet_plays 加一
func play_quiet(rel: String, db: float) -> bool:
	quiet_plays += 1
	return _play(rel, db, false)


func _play(rel: String, db: float, say: bool) -> bool:
	var p: AudioStreamPlayer = null if _silent else _player(rel)
	var ok := p != null
	if ok:
		p.volume_db = db
		p.play()
		if say:
			_say("sfx: %s" % rel)
	elif _missing.has(rel) and not _missing[rel]:
		_missing[rel] = true
		_say("sfx: 找不到 %s" % rel)
	_log(rel, db, ok)
	return ok


func _log(rel: String, db: float, ok: bool) -> void:
	log.append({"rel": rel, "db": db, "ok": ok})
	if log.size() > LOG_MAX:
		log.pop_front()


## rel 的 player 改成循環播放（成績畫面的 BGM：比檔長的停留不可以變沉默）。player 拿自己的一份複製來設，
## SkinLoader.audio() 快取的 stream 是共用的，不能動它。Ogg／MP3 設 loop；WAV 要設 loop_mode 與 loop_end（預設 0＝沒有區間）。
## 檔不存在（沒有 player）：什麼都不做
func loop(rel: String) -> void:
	var p := _player(rel)
	if p == null:
		return
	var st: AudioStream = p.stream.duplicate()
	if st is AudioStreamWAV:
		var wav := st as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	elif st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	var was_playing := p.playing
	var pos := p.get_playback_position() if was_playing else 0.0
	p.stream = st
	if was_playing:
		p.play(pos)


## 不經這裡的 player、但要一起核對的播放（Android 的 SoundPool 氣球破裂音）：記一筆 ok 的 log、印一行「sfx: <rel>（how）」
func record(rel: String, db: float, how: String) -> void:
	_log(rel, db, true)
	_say("sfx: %s（%s）" % [rel, how])


## 只停 rel 那一個 player（選曲：試聽開始時停 BGM）。沒在播、沒有這個檔都不出錯
func stop(rel: String) -> void:
	if _players.has(rel):
		(_players[rel] as AudioStreamPlayer).stop()


func is_playing(rel: String) -> bool:
	return _players.has(rel) and (_players[rel] as AudioStreamPlayer).playing


## 播一次、player 掛在 parent 底下（選曲的開打音：選曲畫面同一幀就被 free，掛在它底下的 player 會跟著走）。
## 那個 player 只握 stream（不握這個 Sfx、不握 SkinLoader），播完自己 queue_free。log 與「sfx: <rel>」照 play() 的規則；
## silent、沒有檔、parent 是 null 或不在樹上 → 不建任何東西、回 false。
## bus 直接設 Hit（跟 _player 一樣）：Hit bus 還沒建時 src.bus 讀回來是 Master，照抄就永遠走 Master
func play_detached(rel: String, db: float, parent: Node) -> bool:
	var src: AudioStreamPlayer = null if _silent or parent == null or not parent.is_inside_tree() else _player(rel)
	var ok := src != null
	if ok:
		var p := AudioStreamPlayer.new()
		p.stream = src.stream
		p.bus = PlaySession.HIT_BUS
		p.volume_db = db
		p.finished.connect(p.queue_free)
		parent.add_child(p)
		p.play()
		_say("sfx: %s" % rel)
	elif _missing.has(rel) and not _missing[rel]:
		_missing[rel] = true
		_say("sfx: 找不到 %s" % rel)
	_log(rel, db, ok)
	return ok


func stop_all() -> void:
	for p: AudioStreamPlayer in _players.values():
		p.stop()


## FxComboBanner.shows(n)（連段橫幅同門檻：50，之後每 100）→ 語音檔的相對路徑，否則 ""。
## 1500 以上皮膚沒有檔：路徑照給，由 play() 回 false
static func combo_voice(n: int) -> String:
	return "Sound/EnsoGame/Combo/1P/%d.ogg" % n if FxComboBanner.shows(n) else ""


## 這張譜到得了的最大連段＝任一路線的咚咔顆數（不含黃條、氣球）取最大。
## 跟 FxContext.can_reach_combo(n) 同一個規則（can_reach_combo(n) ⇔ n ≤ 這個值，n ≥ 1）；那邊在 src/view/fx/，不搬
static func reachable_combo(course: TjaChart.Course) -> int:
	var best := 0
	for path: TjaChart.Path in course.paths.values():
		best = maxi(best, course.hit_count(path))
	return best


## 開曲要預載的檔：四個曲終音、到得了的連段語音（50、100…）、有氣球（含くす玉）的譜才載氣球破裂音
static func preload_list(course: TjaChart.Course) -> PackedStringArray:
	var out := PackedStringArray()
	for r: StringName in END:
		out.append(END[r][0])
	for n in range(10, reachable_combo(course) + 1, 10):  # 連段事件只在 10 的倍數發
		var rel := combo_voice(n)
		if not rel.is_empty():
			out.append(rel)
	for path: TjaChart.Path in course.paths.values():
		for note in path.notes:
			if note.type == 7 or note.type == 9:
				out.append("Sound/Taiko/Balloon.ogg")
				return out
	return out


## rel 的 player；沒有檔回 null（記進 _missing、不印：印由 play() 決定）
func _player(rel: String) -> AudioStreamPlayer:
	if _players.has(rel):
		return _players[rel]
	if _missing.has(rel) or _skin == null:
		return null
	var stream := _skin.audio(rel)
	if stream == null:
		_missing[rel] = false
		return null
	var p := AudioStreamPlayer.new()
	p.bus = PlaySession.HIT_BUS
	p.stream = stream
	add_child(p)
	_players[rel] = p
	return p


## 印一行（測試換掉它來數行數）
func _say(line: String) -> void:
	print(line)
