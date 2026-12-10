extends GutTest

# 演出音效：路徑、缺檔、silent、預載。期望值照規格抄，不 import Sfx 的常數。
# 音檔用 WavFixture 寫到暫存的假皮膚資料夾（相對路徑跟皮膚的一樣），不依賴真皮膚。

const VOICE := "Sound/EnsoGame/Combo/1P/%d.ogg"
const BALLOON := "Sound/Taiko/Balloon.ogg"
## 夾具音檔 5 秒：斷言 playing 時要有足夠餘裕：主執行緒要被搶超過 5 秒才會讓真的音訊執行緒播完（預設 200 samples 只有 4.5ms）
const LONG_SAMPLES := 220500
const ENDS := ["Sound/EnsoGame/End/Clear.ogg", "Sound/EnsoGame/End/Failed.ogg",
	"Sound/EnsoGame/End/FullCombo.ogg", "Sound/EnsoGame/End/DondaFullCombo.ogg"]

var _dirs: Array[String] = []


func after_each() -> void:
	for d in _dirs:
		WavFixture.rm_rf(d)
	_dirs.clear()


## 只有 rels 這幾個檔的皮膚（不讀皮膚包）
func _skin(rels: Array) -> SkinLoader:
	var root := OS.get_user_data_dir().path_join("test_sfx_%d" % Time.get_ticks_usec())
	_dirs.append(root)
	DirAccess.make_dir_recursive_absolute(root)
	for rel: String in rels:
		WavFixture.write(root.path_join(rel), LONG_SAMPLES)
	return SkinLoader.new(root, "")


class Talky extends Sfx:
	var lines: Array[String] = []

	func _say(line: String) -> void:
		lines.append(line)


func _sfx(rels: Array, silent := false) -> Talky:
	var s := Talky.new()
	add_child_autofree(s)
	s.setup(_skin(rels), silent)
	return s


func test_combo_voice_paths() -> void:
	assert_eq(Sfx.combo_voice(50), VOICE % 50)
	assert_eq(Sfx.combo_voice(100), VOICE % 100)
	assert_eq(Sfx.combo_voice(1400), VOICE % 1400)
	assert_eq(Sfx.combo_voice(150), "", "150／250… 不播")
	assert_eq(Sfx.combo_voice(10), "")
	assert_eq(Sfx.combo_voice(0), "")
	assert_eq(Sfx.combo_voice(1500), VOICE % 1500, "門檻只看 FxComboBanner.shows：檔不存在由 play() 處理")


func test_play_puts_the_file_on_the_hit_bus_at_the_given_volume() -> void:
	if AudioServer.get_bus_index("Hit") == -1:  # PlaySession._ensure_buses() 建的；bus 不存在時 player.bus 讀回 Master
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Hit")
	var s := _sfx([VOICE % 50])
	assert_true(s.play(VOICE % 50, -2.3))
	assert_eq(s.log, [{"rel": VOICE % 50, "db": -2.3, "ok": true}] as Array[Dictionary])
	assert_eq(s.lines, ["sfx: " + VOICE % 50] as Array[String], "成功印一行")
	var players := s.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer)
	assert_eq(players.size(), 1)
	var p: AudioStreamPlayer = players[0]
	assert_eq(p.bus, &"Hit", "不可掛 Music bus（有 PitchShift，變速會變調）")
	assert_almost_eq(p.volume_db, -2.3, 1e-6)


func test_play_missing_file_returns_false_and_logs_once() -> void:
	var s := _sfx([])
	assert_false(s.play(VOICE % 1500, -2.3))
	assert_false(s.play(VOICE % 1500, -2.3), "第二次也是 false")
	assert_eq(s.log.size(), 2, "每次都記")
	assert_false(s.log[0]["ok"])
	assert_eq(s.lines, ["sfx: 找不到 " + VOICE % 1500] as Array[String], "同一個路徑只印一次")


## 數 audio() 被要了哪些檔
class CountingSkin extends SkinLoader:
	var asked: Array[String] = []

	func audio(rel: String) -> AudioStream:
		asked.append(rel)
		return super(rel)


func test_preload_is_quiet_and_play_reports_a_missing_path_once() -> void:
	# 預載時缺檔不印（長譜的 1500.ogg…、測試用的空皮膚每局 4 行），第一次播到才印一行
	var skin := CountingSkin.new(_skin([ENDS[0]]).root, "")
	var s := Talky.new()
	add_child_autofree(s)
	s.setup(skin, false)
	s.preload_streams(PackedStringArray([ENDS[0], ENDS[1], ENDS[1]]))
	assert_eq(s.lines, [] as Array[String], "預載不印")
	var asked := skin.asked.size()
	assert_false(s.play(ENDS[1], -3.2))
	assert_eq(s.lines, ["sfx: 找不到 " + ENDS[1]] as Array[String], "第一次播到缺的才印一行")
	assert_false(s.play(ENDS[1], -3.2))
	assert_eq(s.lines.size(), 1, "同一路徑一局只印一次")
	assert_eq(skin.asked.size(), asked, "預載時已知缺的，播的時候不再讀檔")
	assert_true(s.play(ENDS[0], -0.8), "預載過的照播")


func test_setup_reports_missing_paths_again() -> void:
	# 缺檔的記錄每局清（換皮膚、重開都重新找、重新印一次）
	var s := _sfx([])
	s.play(ENDS[1], -3.2)
	assert_eq(s.lines.size(), 1, "前提：印了一行")
	s.setup(s._skin, false)
	s.play(ENDS[1], -3.2)
	assert_eq(s.lines, ["sfx: 找不到 " + ENDS[1], "sfx: 找不到 " + ENDS[1]] as Array[String], "新的一局再印一次")


func test_silent_plays_nothing() -> void:
	var s := _sfx([VOICE % 50], true)
	s.preload_streams(PackedStringArray([VOICE % 50]))
	assert_false(s.play(VOICE % 50, -2.3))
	assert_eq(s.log, [{"rel": VOICE % 50, "db": -2.3, "ok": false}] as Array[Dictionary], "silent 也記（ok false）")
	assert_eq(s.get_children().size(), 0, "silent 不建 player")
	assert_eq(s.lines, [] as Array[String], "silent 不印")


func test_stop_all_stops_every_player() -> void:
	var s := _sfx([VOICE % 50, BALLOON])
	s.play(VOICE % 50, -2.3)
	s.play(BALLOON, -0.8)
	var players := s.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer)
	assert_eq(players.size(), 2, "一個檔一個 player：氣球不會切掉正在響的語音")
	assert_true(players.all(func(p: AudioStreamPlayer) -> bool: return p.playing), "前提：都在播")
	s.stop_all()
	assert_true(players.all(func(p: AudioStreamPlayer) -> bool: return not p.playing))


## loop(rel)：player 自己拿一份複製再設循環（SkinLoader 快取的 stream 是共用的）；Ogg、WAV 各自的屬性（MP3 的空 stream 複製會讓引擎印解碼錯誤，沒測）
func test_loop_on_a_wav_sets_loop_on_a_copy() -> void:
	var s := _sfx(["a.wav"])
	s.play("a.wav", 0.0)
	var shared: AudioStreamWAV = s._skin.audio("a.wav")
	s.loop("a.wav")
	var p: AudioStreamPlayer = s._players["a.wav"]
	assert_ne(p.stream, shared, "複製一份")
	assert_eq((p.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(shared.loop_mode, AudioStreamWAV.LOOP_DISABLED, "共用的原 stream 不動")
	assert_true(p.playing, "已在播的繼續播")
	s.loop("沒有這個檔")  # 缺檔：什麼都不做、不報錯


## 真的 Ogg／MP3（test/fixtures/audio/，5 秒靜音；來源見 SOURCES.md）放進假皮膚、經 SkinLoader 載入。
## 以前 Ogg 分支用 AudioStreamOggVorbis.new()（空 stream）：複製出一份沒資料的 stream 也算過
func _real_sfx(rel: String, fixture: String) -> Talky:
	var root := OS.get_user_data_dir().path_join("test_sfx_real_%d" % Time.get_ticks_usec())
	_dirs.append(root)
	DirAccess.make_dir_recursive_absolute(root.path_join(rel).get_base_dir())
	DirAccess.copy_absolute("res://test/fixtures/audio/%s" % fixture, root.path_join(rel))
	var s := Talky.new()
	add_child_autofree(s)
	s.setup(SkinLoader.new(root, ""), false)
	return s


func test_loop_on_a_real_ogg_copies_the_data_and_leaves_the_shared_stream_alone() -> void:
	var s := _real_sfx("b.ogg", "silence_vorbis.bin")
	var shared := s._skin.audio("b.ogg") as AudioStreamOggVorbis
	assert_not_null(shared, "前提：真的 Ogg 載得進來")
	assert_false(shared.loop, "前提：載入時不循環")
	assert_gt(shared.get_length(), 4.0, "前提：不是空 stream（約 5 秒）")
	assert_true(s.play("b.ogg", 0.0), "前提：在播")
	s.loop("b.ogg")
	var p: AudioStreamPlayer = s._players["b.ogg"]
	var st := p.stream as AudioStreamOggVorbis
	assert_not_null(st)
	assert_ne(st, shared, "複製一份")
	assert_true(st.loop, "Ogg 循環")
	assert_false(shared.loop, "共用的原 stream 不動")
	assert_almost_eq(st.get_length(), shared.get_length(), 1e-3, "複製出來的有資料（不是空 stream）")
	assert_true(p.playing, "已在播的繼續播")


func test_loop_on_a_real_mp3_copies_the_data_and_leaves_the_shared_stream_alone() -> void:
	var s := _real_sfx("b.mp3", "silence_mp3.bin")
	var shared := s._skin.audio("b.mp3") as AudioStreamMP3
	assert_not_null(shared, "前提：真的 MP3 載得進來")
	assert_false(shared.loop, "前提：載入時不循環")
	assert_gt(shared.get_length(), 4.0, "前提：不是空 stream（約 5 秒）")
	assert_true(s.play("b.mp3", 0.0), "前提：在播")
	s.loop("b.mp3")
	var p: AudioStreamPlayer = s._players["b.mp3"]
	var st := p.stream as AudioStreamMP3
	assert_not_null(st)
	assert_ne(st, shared, "複製一份")
	assert_true(st.loop, "MP3 循環")
	assert_false(shared.loop, "共用的原 stream 不動")
	assert_almost_eq(st.get_length(), shared.get_length(), 1e-3, "複製出來的有資料")
	assert_true(p.playing, "已在播的繼續播")


func test_record_logs_an_external_play() -> void:
	var s := _sfx([])
	s.record(BALLOON, -0.9, "SoundPool 0.9")
	assert_eq(s.log, [{"rel": BALLOON, "db": -0.9, "ok": true}] as Array[Dictionary])
	assert_eq(s.lines, ["sfx: %s（SoundPool 0.9）" % BALLOON] as Array[String])


# ---- 預載清單 ----

## BPM 240：一小節 1 秒；16 分 16 顆
func _bars(n: int, bar := "1111111111111111") -> String:
	var body := ""
	for i in n:
		body += bar + ",\n"
	return body


func _course(tja: String) -> TjaChart.Course:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "")
	return chart.courses["oni"]


func test_preload_list_covers_reachable_voices_and_end_sounds() -> void:
	# 112 顆 → 到得了 100、到不了 200；沒有氣球 → 不載氣球破裂音
	var c := _course("BPM:240\nCOURSE:Oni\nLEVEL:9\n#START\n" + _bars(7) + "#END\n")
	var want := PackedStringArray(ENDS)
	want.append(VOICE % 50)
	want.append(VOICE % 100)
	assert_eq(Sfx.preload_list(c), want)


func test_preload_list_follows_the_longest_route_and_balloons() -> void:
	# N 4 顆、M 52 顆（含氣球）→ 到得了 50；有氣球（任一路線）→ 載氣球破裂音
	var c := _course("BPM:240\nCOURSE:Oni\nLEVEL:9\nBALLOON:3\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n"
		+ _bars(3) + "1111,\n7008,\n#BRANCHEND\n#END\n")
	var want := PackedStringArray(ENDS)
	want.append(VOICE % 50)
	want.append(BALLOON)
	assert_eq(Sfx.preload_list(c), want)


func test_reachable_combo_agrees_with_fx_context() -> void:
	# 同一個規則寫在兩邊（FxContext 在 src/view/fx/）：對每個 n 兩邊說法一致
	var c := _course("BPM:240\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n11111111,\n#M\n"
		+ _bars(3) + "#BRANCHEND\n#END\n")
	var ctx := FxContext.new()
	ctx.judge = Judge.new(c)
	var top := Sfx.reachable_combo(c)
	assert_eq(top, 48)
	for n in range(1, 60):
		assert_eq(ctx.can_reach_combo(n), n <= top, "n=%d" % n)


func test_setup_starts_a_new_log() -> void:
	# 每局一份 log：A-B 循環或連玩多首不會一直長
	var s := _sfx([VOICE % 50])
	s.play(VOICE % 50, -2.3)
	assert_eq(s.log.size(), 1, "前提")
	s.setup(_skin([VOICE % 50]), false)
	assert_eq(s.log, [] as Array[Dictionary], "setup() 清空")
	s.play(VOICE % 50, -2.3)
	assert_eq(s.log.size(), 1, "新的一局照記")


# ---- 選曲 ----

func test_stop_only_stops_that_file() -> void:
	var s := _sfx([VOICE % 50, BALLOON])
	s.play(VOICE % 50, 0.0)
	s.play(BALLOON, 0.0)
	assert_true(s.is_playing(VOICE % 50) and s.is_playing(BALLOON), "前提：都在播")
	s.stop(VOICE % 50)
	assert_false(s.is_playing(VOICE % 50), "停了那一個")
	assert_true(s.is_playing(BALLOON), "另一個照播")
	assert_false(s._players[VOICE % 50].playing)
	assert_true(s._players[BALLOON].playing)
	s.stop(VOICE % 50)        # 沒在播
	s.stop("沒有這個檔")      # 沒有這個檔
	assert_false(s.is_playing("沒有這個檔"))
	assert_engine_error_count(0)


## 開打音：player 掛在別的節點下（選曲畫面同一幀就被 free），不握 Sfx／皮膚，播完自己 free
func test_play_detached_outlives_the_sfx_and_frees_itself() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var s := _sfx([BALLOON])
	var skin_ref: WeakRef = weakref(s._skin)
	assert_true(s.play_detached(BALLOON, -1.5, host))
	assert_eq(s.log, [{"rel": BALLOON, "db": -1.5, "ok": true}] as Array[Dictionary])
	assert_eq(s.lines, ["sfx: %s" % BALLOON] as Array[String])
	assert_eq(host.get_child_count(), 1)
	var p: AudioStreamPlayer = host.get_child(0)
	assert_true(p.playing)
	assert_eq(p.volume_db, -1.5)
	assert_eq(p.bus, s._players[BALLOON].bus, "跟其他音效同一條 bus")
	remove_child(s)
	s.free()
	assert_null(skin_ref.get_ref(), "Sfx 走了皮膚就沒人握（開打音不握 SkinLoader）")
	assert_true(is_instance_valid(p) and p.playing, "Sfx 走了還在播")
	p.finished.emit()  # 不等真的播完（牆鐘）：直接發「播完」，守的是 finished → queue_free 的接線
	await get_tree().process_frame
	assert_false(is_instance_valid(p), "播完自己 free")
	assert_eq(host.get_child_count(), 0)


func test_play_detached_silent_or_missing_creates_nothing() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var s := _sfx([BALLOON], true)
	assert_false(s.play_detached(BALLOON, 0.0, host))
	assert_eq(s.log, [{"rel": BALLOON, "db": 0.0, "ok": false}] as Array[Dictionary], "silent 照記")
	var s2 := _sfx([])
	assert_false(s2.play_detached(BALLOON, 0.0, host))
	assert_eq(s2.log.size(), 1)
	assert_eq(host.get_child_count(), 0)
	assert_engine_error_count(0)


## 開打音的 bus 直接設成 Hit（Hit bus 還不存在時讀回來是 Master，不可以照抄）；parent 不在樹上 → 不建
func test_play_detached_uses_the_hit_bus_name_and_needs_a_parent_in_tree() -> void:
	var idx := AudioServer.get_bus_index("Hit")
	if idx != -1:
		AudioServer.remove_bus(idx)
	var host := Node.new()
	add_child_autofree(host)
	var s := _sfx([BALLOON])
	assert_true(s.play_detached(BALLOON, 0.0, host))
	var p: AudioStreamPlayer = host.get_child(0)
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "Hit")   # 之後才建（PlaySession._ensure_buses）
	assert_eq(p.bus, &"Hit", "存的是 Hit：bus 建好後就走 Hit")
	var loose := Node.new()   # 不在樹上
	assert_false(s.play_detached(BALLOON, 0.0, loose))
	assert_eq(loose.get_child_count(), 0, "不在樹上的 parent：不建")
	assert_eq(s.log.back(), {"rel": BALLOON, "db": 0.0, "ok": false}, "照記")
	loose.free()
	assert_engine_error_count(0)


func test_play_quiet_plays_without_printing() -> void:
	# 選曲的捲動 ka：照播、照記，但不印「sfx: …」（一條一聲會洗版 logcat）
	var s := _sfx([VOICE % 50])
	assert_true(s.play_quiet(VOICE % 50, 0.0))
	assert_true(s.is_playing(VOICE % 50))
	assert_eq(s.lines, [] as Array[String], "不印")
	assert_eq(s.log, [{"rel": VOICE % 50, "db": 0.0, "ok": true}] as Array[Dictionary], "照記")
	assert_eq(s.quiet_plays, 1)
	assert_true(s.play(VOICE % 50, 0.0))
	assert_eq(s.lines, ["sfx: " + VOICE % 50] as Array[String], "其他的 play 照印")
	assert_eq(s.quiet_plays, 1)


func test_log_keeps_only_the_last_entries() -> void:
	# 選曲畫面活很久：log 不可無限長（只留最後 LOG_MAX 筆），次數另外數
	var s := _sfx([], true)
	for i in Sfx.LOG_MAX + 50:
		s.play_quiet("Sound/Taiko/0.Taiko/ka.ogg", float(i))
	assert_eq(s.log.size(), Sfx.LOG_MAX)
	assert_eq(s.log.back()["db"], float(Sfx.LOG_MAX + 49), "留的是最新的")
	assert_eq(s.quiet_plays, Sfx.LOG_MAX + 50, "次數照數")
	s.play("x.ogg", 0.0)
	assert_eq(s.log.size(), Sfx.LOG_MAX, "一般的 play 也照這個上限")
