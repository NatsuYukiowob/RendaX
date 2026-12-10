extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_e＝1 個連打量分岐（r,1,2）
#   chart_a＝6 個分岐（p,80,80）與 6 個 #SECTION、有 BALLOONNOR/EXP/MAS、OFFSET -1.717
#   chart_c＝1 個分岐（p,50,90）與 #SECTION，另有 BPMCHANGE／SCROLL／MEASURE，BALLOON 有多組，Normal／Easy 另有音符 9
#   chart_j＝normal 有 2 個分岐與 2 個 #SECTION

# 時間一律用 session.start_usec 當基準，不靠真實時鐘推進

const SIMPLE := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n2222,\n#END\n"
const OFFSET_POSITIVE := "WAVE:song.wav\nBPM:120\nOFFSET:1.5\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n"
const OFFSET_NEGATIVE := "WAVE:song.wav\nBPM:120\nOFFSET:-1.5\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n"
# M 路線比 N 多一小節（BPM 120 → N 最後 1.5 秒、M 最後 3.5 秒）
const BRANCH_LONG_M := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n1111,\n1111,\n#BRANCHEND\n#END\n"

var _dirs: Array[String] = []
var _settings_path := ""


## PlaySession 會建 EnsoView（讀 drum_mode、scoreboard 設定）：設定檔指到暫存路徑，不碰開發機真的 user://settings.json
func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_play_session_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)
	for d in _dirs:
		WavFixture.rm_rf(d)
	_dirs.clear()


func _song_dir(wave := "song.wav") -> String:
	var dir := OS.get_user_data_dir().path_join("test_song_%d" % Time.get_ticks_usec())
	_dirs.append(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	if not wave.is_empty():
		WavFixture.write(dir.path_join(wave))
	return dir


func _session(tja := SIMPLE, wave := "song.wav") -> PlaySession:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "")
	var s := PlaySession.new()
	add_child_autofree(s)
	var err := s.start(chart, "oni", _song_dir(wave), SkinLoader.new("/nonexistent-skin"))
	assert_eq(err, OK, "start() 應該成功")
	return s


## 譜面時間 t 對應的 usec
func _at(s: PlaySession, chart_time: float) -> int:
	return s.start_usec + int((chart_time - s.start_time) * 1e6)


func test_speed_sets_both() -> void:
	var s := _session()
	s.set_speed(0.5)
	assert_almost_eq(s.music.pitch_scale, 0.5, 1e-6)
	assert_almost_eq(s.pitch_shift.pitch_scale, 2.0, 1e-6)
	assert_almost_eq(s.judge.speed, 0.5, 1e-6)
	assert_true(s.judge.frozen, "變速屬練習模式 → 分岐要真的凍結（擋自動分岐的是 frozen）")
	assert_true(s.judge.practice)


func test_speed_is_clamped_to_spec_range() -> void:
	var s := _session()
	s.set_speed(4.0)
	assert_almost_eq(s.speed, 1.0, 1e-6, "上限 1.0x")
	s.set_speed(0.01)
	assert_almost_eq(s.speed, 0.5, 1e-6, "下限 0.5x")


func test_frozen_blocks_automatic_branch() -> void:
	# 變速後自動分岐不得再動路線
	var tja := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#BRANCHSTART p,0,0\n#N\n1111,\n#E\n2222,\n#M\n3333,\n#BRANCHEND\n#END\n"
	var s := _session(tja)
	s.set_speed(0.5)
	var before := s.judge.playlist.path_at(3.0)
	s.tick(_at(s, 6.0))
	assert_eq(s.judge.playlist.path_at(3.0), before, "凍結後路線不該被自動結算換掉")


func test_restart_reapplies_speed_to_new_judge_and_bus() -> void:
	# 變速狀態會經由全域 audio bus 與新建的 Judge 洩到下一局
	var s := _session()
	s.set_speed(0.5)
	var chart := TjaParser.parse(SIMPLE)
	assert_eq(s.start(chart, "oni", _song_dir(), SkinLoader.new("/nonexistent-skin")), OK)
	assert_almost_eq(s.judge.speed, s.speed, 1e-6, "新的 Judge 也要吃到速度，否則判定窗寬一倍")
	assert_almost_eq(s.music.pitch_scale, s.speed, 1e-6)
	assert_almost_eq(s.pitch_shift.pitch_scale, 1.0 / s.speed, 1e-6, "bus 上的 PitchShift 要跟著歸位")
	assert_true(s.judge.frozen, "帶著變速開的新局也還是練習模式 → 分岐要凍結")
	assert_true(s.judge.practice, "不能當成正式成績")


func test_start_before_ready_is_rejected() -> void:
	var s := PlaySession.new()  # 沒 add_child → _ready 還沒跑
	var chart := TjaParser.parse(SIMPLE)
	assert_eq(s.start(chart, "oni", _song_dir(), SkinLoader.new("/nonexistent-skin")), ERR_UNCONFIGURED)
	s.free()


func test_negative_audio_time_waits() -> void:
	# OFFSET 1.5 → 譜面 0 秒時音訊位置是 −1.5 秒，前奏期間只靠 ticks 推進（輸出延遲與 since_mix 固定 0，不吃這台機器的值）
	var s := _fake_session(OFFSET_POSITIVE, 1.0, 10.0, 0.0)
	s.tick(_at(s, 0.0))
	assert_false(s.music_started, "譜面 0 秒時音訊還在 −1.5 秒，不能 play()")
	s.tick(_at(s, 1.6))
	assert_true(s.music_started, "過了 1.5 秒才開始播")


func test_negative_offset_does_not_skip_intro() -> void:
	# OFFSET −1.5：譜面第一小節落在音訊 1.5 秒處 → 起點要在音訊 0 之前，前奏才播得到（輸出延遲與 since_mix 固定 0）
	var s := _fake_session(OFFSET_NEGATIVE, 1.0, 10.0, 0.0)
	assert_lte(s.start_time, -1.5, "起點要早於音訊 0 秒所對應的譜面時間")
	s.tick(_at(s, s.start_time))
	assert_false(s.music_started)
	s.tick(_at(s, -1.5))
	assert_true(s.music_started, "音訊 0 秒時就要開始播")
	assert_almost_eq(s.music_start_pos, 0.0, 0.05, "要從音訊頭開始播，不是從 1.5 秒（會跳掉前奏）")


## Android 的開播條件：輸出延遲固定 0.13 秒（_apply_speed 每次都重算，這裡蓋回去），音訊讀數＝play() 給的位置
## ＋開播後經過的真實時間×speed＋bias（固定偏差），距上次混音固定 since_mix 秒。get_playback_position() 到下一次混音前
## 停在 play() 給的位置，所以「讀數＋since_mix×speed」從開播起就是 play 位置＋開播那一刻的 since_mix×speed＋經過時間。
## 假設讀數沒有抖動（實機開頭的讀數要看 `clock: music start` 那行 log）
class FakeAudioSession extends PlaySession:
	var latency := 0.13
	var bias := 0.0
	var since_mix := 0.0
	var play_usec := -1  # 開播那一幀（開播後第一次 sync 就在同一幀）；-1＝還沒開播
	var play_pos := 0.0  # play() 給的音訊位置
	var play_t := 0.0  # 開播那一幀的時鐘
	var errs: Array[float] = []

	func _apply_speed() -> void:
		super()
		clock.output_latency = latency

	func _sync_clock(now_usec: int) -> float:
		if play_usec < 0:
			play_usec = now_usec
			play_pos = music_start_pos
			play_t = clock.time(now_usec)
		var err := clock.sync(play_pos + (now_usec - play_usec) / 1e6 * speed + bias, since_mix, now_usec)
		errs.append(err)
		return err

	func _since_mix() -> float:
		return since_mix


const FAKE_FRAME_USEC := 8333  # 120Hz（S22+）
# 第一顆音符就在音樂開頭（譜面 0 秒＝音訊 0.015 秒）
const NOTE_AT_MUSIC_START := "WAVE:song.wav\nBPM:144\nOFFSET:-0.015\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#END\n"


func _fake_session(tja: String, spd := 1.0, wav_sec := 10.0, latency := 0.13) -> FakeAudioSession:
	var dir := _song_dir("")
	WavFixture.write(dir.path_join("song.wav"), int(44100 * wav_sec))
	var s := FakeAudioSession.new()
	s.latency = latency
	add_child_autofree(s)
	s.set_speed(spd)
	assert_eq(s.start(TjaParser.parse(tja), "oni", dir, SkinLoader.new("/nonexistent-skin")), OK)
	return s


## 從 start_usec 起逐幀 tick 到時鐘過 until_t；回傳每幀 tick 用的時鐘（最後再加一幀）
func _fake_frames(s: FakeAudioSession, until_t: float) -> Array[float]:
	var ts: Array[float] = []
	var now := s.start_usec
	while s.clock.time(now) < until_t:
		ts.append(s.clock.time(now))
		s.tick(now)
		now += FAKE_FRAME_USEC
	ts.append(s.clock.time(now))
	return ts


## 逐幀單調不減，而且一幀的推進不超過正常的一幀（×speed）加 2ms
func _assert_smooth(ts: Array[float], spd: float, label: String) -> void:
	var step := FAKE_FRAME_USEC / 1e6 * spd
	for i in range(1, ts.size()):
		var d := ts[i] - ts[i - 1]
		if d < 0.0 or d > step + 0.002:
			fail_test("%s：第 %d 幀時鐘 %.4f → %.4f（差 %.1fms，一幀應是 %.1fms）" % [label, i, ts[i - 1], ts[i], d * 1000.0, step * 1000.0])
			return
	pass_test(label)


## 開播（開局、seek）那一刻時鐘不回跳：音樂提早 lead＝(輸出延遲＋使用者偏移)×speed、再扣掉距上次混音的時間開播，
## 聲音到耳朵時剛好對上時鐘。讀數有小偏差（bias）時開播也不硬跳，照 GAIN 慢慢收斂。
## 使用者偏移從設定檔讀（start() 要先讀設定再算起點）
func test_music_start_does_not_jump_the_clock() -> void:
	# [speed, audio_offset_ms, bias, since_mix]
	for c: Array in [[1.0, 0, 0.0, 0.0], [0.5, 0, 0.0, 0.0], [1.0, -200, 0.0, 0.0], [1.0, 0, -0.02, 0.0],
			[1.0, 0, 0.0, 0.015], [0.5, 0, 0.0, 0.015]]:
		Settings.load_default().set_value("audio_offset_ms", c[1])
		var s := _fake_session(NOTE_AT_MUSIC_START, c[0])
		assert_almost_eq(s.clock.user_offset, c[1] / 1000.0, 1e-9, "前提：設定檔的偏移有讀進來")
		s.bias = c[2]
		s.since_mix = c[3]
		var lead: float = (0.13 + c[1] / 1000.0) * c[0]
		for leg in ["開局", "seek"]:
			var label := "speed=%s offset_ms=%s bias=%s since_mix=%s %s" % [c[0], c[1], c[2], c[3], leg]
			if leg == "seek":
				s.seek_to(0.3)
				s.play_usec = -1
				s.errs.clear()
			_assert_smooth(_fake_frames(s, s.start_time + 2.5), c[0], label)
			assert_true(s.music_started, "前提：%s 音樂開播" % label)
			assert_almost_eq(s.play_pos, s.clock.audio_pos(s.play_t) + lead - c[3] * c[0], 1e-6, "%s：play() 位置＝時鐘對應的音訊位置＋lead−since_mix×speed" % label)
			assert_false(s.errs.is_empty(), "%s：開播後有 sync" % label)
			if not s.errs.is_empty():
				assert_almost_eq(s.errs[0], c[2], 0.002, "%s：開播後第一次 sync 的誤差＝讀數偏差" % label)


func test_music_start_line_formats_known_errors() -> void:
	var errs := PackedFloat64Array([-0.02, 0.01, 0.004])
	assert_eq(PlaySession.music_start_line(0.13, errs),
		"clock: music start lead_ms=130.0 first_ms=-20.0 mean_ms=-2.0 min_ms=-20.0 max_ms=10.0 n=3")
	assert_eq(PlaySession.music_start_line(0.065, PackedFloat64Array()), "clock: music start lead_ms=65.0 n=0", "沒收到也不出錯")


## 開局那一次開播後收 0.5 秒的 sync 誤差、窗口結束印一行；seek 後的開播不印；窗口結束前暫停就作廢
func test_music_start_diag_only_for_the_opening_play() -> void:
	var s := _fake_session(NOTE_AT_MUSIC_START)
	s.bias = -0.02
	_fake_frames(s, 0.5)  # 開播在 −0.145 左右 → 跑過開播後 0.5 秒
	# 120Hz：開播那幀起 k×8333µs < 0.5 秒 → k＝0..60，前 61 次 sync 的誤差；第一次＝bias，之後照 GAIN 往 0 收
	assert_eq(s.music_start_diag, PlaySession.music_start_line(0.13, PackedFloat64Array(s.errs.slice(0, 61))))
	assert_string_starts_with(s.music_start_diag, "clock: music start lead_ms=130.0 first_ms=-20.0 ")
	assert_string_contains(s.music_start_diag, " min_ms=-20.0 ")
	assert_string_ends_with(s.music_start_diag, " n=61")
	var first := s.music_start_diag
	s.music_start_diag = ""
	s.seek_to(0.3)
	s.play_usec = -1
	_fake_frames(s, s.start_time + 2.5)
	assert_true(s.music.playing, "前提：seek 後重新開播")
	assert_eq(s.music_start_diag, "", "seek 後的開播不印（開局印的是：%s）" % first)
	# 新的一局：窗口結束前暫停 → 作廢，繼續之後也不印
	var p := _fake_session(NOTE_AT_MUSIC_START)
	_fake_frames(p, 0.0)  # 開播後約 0.15 秒
	assert_true(p.music.playing, "前提：已開播")
	p.pause()
	p.resume()
	p.play_usec = -1
	_fake_frames(p, p.start_time + 2.5)
	assert_eq(p.music_start_diag, "", "窗口結束前暫停 → 不印")
	# 窗口結束前 seek → 作廢，seek 後的開播也不印
	var q := _fake_session(NOTE_AT_MUSIC_START)
	_fake_frames(q, 0.0)
	assert_true(q.music.playing, "前提：已開播")
	q.seek_to(0.3)
	q.play_usec = -1
	_fake_frames(q, q.start_time + 2.5)
	assert_true(q.music.playing, "前提：seek 後重新開播")
	assert_eq(q.music_start_diag, "", "窗口結束前 seek → 不印")
	# 窗口結束前 stop → 不印、不出錯。stop() 之後 _process 關掉、時鐘停在 stop 那一刻；之後要再開播只能經過
	# start() 或 seek_to()，兩者都會作廢窗口，所以這裡守的是「stop 之後照樣 tick 不出錯、不印」
	var r := _fake_session(NOTE_AT_MUSIC_START)
	_fake_frames(r, 0.0)
	assert_true(r.music.playing, "前提：已開播")
	r.stop()
	r.play_usec = -1
	var now := _at(r, 0.0)  # 接著假時鐘的時間軸（_fake_frames 從 start_usec 起算，比真實時間快）
	for i in 80:  # 0.67 秒，超過窗口
		r.tick(now + i * FAKE_FRAME_USEC)
	assert_eq(r.music_start_diag, "", "窗口結束前 stop → 不印")


## 前奏很長（OFFSET 比 −LEAD_IN 早，或差不到 lead）：起點要再早 lead，音樂才能從音檔 0 秒開播、不吃掉開頭
## 使用者偏移（設定檔）也算進 lead：start() 要先讀設定再算起點
func test_long_intro_keeps_the_head_of_the_music() -> void:
	for c: Array in [[-3.0, 0], [-1.95, 0], [-3.0, 100]]:
		var off: float = c[0]
		Settings.load_default().set_value("audio_offset_ms", c[1])
		var s := _fake_session("WAVE:song.wav\nBPM:120\nOFFSET:%s\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n" % off)
		var lead: float = 0.13 + c[1] / 1000.0
		assert_lte(s.start_time, off - lead + 1e-6, "OFFSET %s offset_ms %s：起點要早於音訊 0 秒再早 lead" % c)
		_fake_frames(s, off + 0.2)
		assert_true(s.music_started, "前提：OFFSET %s 音樂開播" % off)
		assert_between(s.play_pos, 0.0, FAKE_FRAME_USEC / 1e6, "OFFSET %s：從音檔頭開播" % off)


## silent 沒有音樂：起點不跟著 lead 提早（逐幀渲染從起點每 1/60 秒步進，格點不隨機器的輸出延遲變）
func test_silent_start_ignores_lead() -> void:
	var s := FakeAudioSession.new()
	add_child_autofree(s)
	var chart := TjaParser.parse("WAVE:song.wav\nBPM:120\nOFFSET:-3\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_almost_eq(s.clock.lead(), 0.13, 1e-9, "前提：lead 是 0.13")
	assert_almost_eq(s.start_time, -3.0, 1e-9, "silent：起點＝OFFSET")


func test_missing_audio_does_not_crash() -> void:
	var chart := TjaParser.parse(SIMPLE)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin")), ERR_CANT_OPEN)


func test_unsupported_audio_does_not_crash() -> void:
	# 副檔名不認得、內容也不是音訊
	var chart := TjaParser.parse("WAVE:song.m4a\n" + SIMPLE)
	var dir := _song_dir("")
	var f := FileAccess.open(dir.path_join("song.m4a"), FileAccess.WRITE)
	f.store_string("not audio")
	f.close()
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", dir, SkinLoader.new("/nonexistent-skin")), ERR_FILE_UNRECOGNIZED)
	for e in get_errors():
		e.handled = true


func test_unknown_course_is_rejected() -> void:
	var chart := TjaParser.parse(SIMPLE)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "ura", _song_dir(), SkinLoader.new("/nonexistent-skin")), ERR_INVALID_PARAMETER)


func test_press_calls_judge_hit() -> void:
	var s := _session()
	# 左面＝咚，第一顆音符在 0 秒
	assert_eq(s.press(0, false, _at(s, 0.0)), Judge.Hit.GOOD)
	assert_eq(s.judge.result_of(s.judge.playlist.notes[0]), Judge.Res.GOOD)


func test_press_wrong_colour_is_empty() -> void:
	var s := _session()
	assert_eq(s.press(0, true, _at(s, 0.0)), Judge.Hit.EMPTY)
	assert_eq(s.judge.result_of(s.judge.playlist.notes[0]), Judge.Res.NONE)


func test_view_follows_clock() -> void:
	var s := _session()
	s.tick(_at(s, 0.5))
	assert_almost_eq(s.view.now, 0.5, 0.01)


func test_finished_emitted_once_after_last_note() -> void:
	var s := _session()
	watch_signals(s)
	s.tick(_at(s, 2.0))
	assert_signal_emit_count(s, "finished", 0, "最後一顆之後還要留一點尾巴")
	s.tick(_at(s, 20.0))
	assert_signal_emit_count(s, "finished", 1)
	s.tick(_at(s, 30.0))
	assert_signal_emit_count(s, "finished", 1, "只能發一次")
	assert_false(s.music_started, "結束後音樂不能繼續播到檔案尾")
	assert_false(s.is_processing(), "也不要再空轉")


func test_input_map_has_drum_actions() -> void:
	for action in ["drum_left_ka", "drum_left_don", "drum_right_don", "drum_right_ka"]:
		assert_true(InputMap.has_action(action), action)


func test_end_time_covers_every_branch_path() -> void:
	# 結束時間只照一開始的 N 路線算的話，玩家走到更長的 M 路線會被提早 stop()：
	# 曲包裡最糟的一首（M 段比 N 段長的譜）N 99.38 秒、M 120.05 秒，會砍掉 17.7 秒
	var s := _session(BRANCH_LONG_M)
	assert_almost_eq(s._end_time, 3.5 + PlaySession.TAIL, 1e-3, "結束時間要照最長的那條路線算")


func test_pitch_shift_latency_is_compensated_at_practice_speed() -> void:
	# AudioEffectPitchShift 的 STFT 要先填滿 FIFO 才有輸出 → 固定延遲 fft − fft/osamp 取樣
	# （預設 2048 − 512 ＝ 1536 ≈ 35ms）。不補的話 0.5x／0.75x 時按著音樂打會整整晚 35ms，
	# 超出 良 的 25ms 窗 → 練習模式永遠打不到 良。原速時引擎整段 bypass，不能補。
	var s := _session()
	var base := s.clock.output_latency
	var expect := 1536.0 / AudioServer.get_mix_rate()
	s.set_speed(0.5)
	assert_almost_eq(s.clock.output_latency - base, expect, 1e-4, "變速時要補 PitchShift 的 FIFO 延遲")
	s.set_speed(1.0)
	assert_almost_eq(s.clock.output_latency, base, 1e-4, "原速時 pitch_scale＝1，引擎 bypass，不該補")


func test_pause_freezes_the_chart_clock() -> void:
	var s := _session()
	s.tick(_at(s, 1.0))
	s.pause()
	var frozen := s.clock.time(_at(s, 2.0))
	s.tick(_at(s, 3.0))
	assert_almost_eq(s.clock.time(_at(s, 3.0)), frozen, 1e-6, "暫停後時鐘不能再走")


func test_pressing_while_paused_does_not_judge() -> void:
	# 暫停中打鼓不該判定，不然魂槽會被亂扣
	var s := _session()
	s.pause()
	assert_eq(s.press(0, false, _at(s, 0.0)), Judge.Hit.EMPTY)
	var sum := s.judge.summary()
	assert_eq(sum.good + sum.ok + sum.bad, 0)


func test_pause_marks_practice() -> void:
	# 任一練習操作 → practice=true、分岐凍結
	var s := _session()
	s.pause()
	assert_true(s.judge.practice)
	assert_true(s.judge.frozen)


func test_resume_restarts_from_the_prepared_bar() -> void:
	# 暫停後繼續 ＝ seek(暫停點所在小節)，音訊從前一小節起播
	var s := _session()  # BPM 120 兩小節 → 小節線在 0.0 與 2.0
	s.tick(_at(s, 3.0))
	s.pause()
	s.resume()
	assert_false(s.paused)
	assert_lt(s.clock.time(Time.get_ticks_usec()), 3.0, "要退回預備拍")


func test_pause_twice_keeps_the_first_point() -> void:
	# 連按兩次暫停（或暫停中又失焦）不該把暫停點往前推
	var s := _session()
	s.tick(_at(s, 1.0))
	s.pause()
	var first := s.clock.time(_at(s, 2.0))
	s.pause()
	assert_almost_eq(s.clock.time(_at(s, 3.0)), first, 1e-6)


func test_seek_rewinds_clock_to_the_prepared_bar() -> void:
	var s := _session()
	s.tick(_at(s, 3.0))
	s.seek_to(3.0)
	assert_lt(s.clock.time(Time.get_ticks_usec()), 3.0, "要退到預備拍")


func test_seek_skips_earlier_notes() -> void:
	# T 之前的音符標為跳過、不計分
	var s := _session()
	s.seek_to(2.0)
	assert_eq(s.judge.result_of(s.judge.playlist.notes[0]), Judge.Res.SKIPPED)


func test_progress_is_clamped() -> void:
	# 進度條拖到兩端、或程式算出界，都不能跑出 0~1
	var s := _session()
	s.seek_to(-5.0)
	assert_between(s.progress_at(s.clock.time(Time.get_ticks_usec())), 0.0, 1.0)
	s.seek_to(1e9)
	assert_between(s.progress_at(s.clock.time(Time.get_ticks_usec())), 0.0, 1.0)
	assert_eq(s.progress_at(-1e9), 0.0)
	assert_eq(s.progress_at(1e9), 1.0)


func test_progress_starts_at_zero_and_duration_covers_the_tail() -> void:
	var s := _session()
	assert_almost_eq(s.progress_at(s.start_time), 0.0, 1e-3)
	assert_gt(s.duration(), 0.0)


func _long() -> String:
	var body := ""
	for i in 10:
		body += "1111,\n"
	return "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n"


func test_reaching_b_jumps_back_to_a() -> void:
	var s := _session(_long())
	s.set_a(2.0)
	s.set_b(6.0)
	s.tick(_at(s, 6.1))
	# seek 會把 start_time 設成 A 所在小節的預備拍（A＝2.0 → 前一小節 0.0）
	assert_almost_eq(s.start_time, 0.0, 1e-6, "播到 B 要跳回 A")


func test_b_before_a_is_swapped() -> void:
	# 先點 B 再點 A：不能讓區間反過來，不然每幀都在 seek
	var s := _session(_long())
	s.set_b(2.0)
	s.set_a(6.0)
	assert_lt(s.loop_a, s.loop_b)


func test_a_and_b_in_the_same_bar_is_rejected() -> void:
	# 兩點對齊到同一小節 → 區間塌成 0，當成沒設
	var s := _session(_long())
	s.set_a(2.1)
	s.set_b(2.9)
	assert_true(is_nan(s.loop_a))
	assert_true(is_nan(s.loop_b))


func test_clear_ab_stops_looping() -> void:
	var s := _session(_long())
	s.set_a(2.0)
	s.set_b(6.0)
	s.clear_ab()
	var before := s.start_usec
	s.tick(_at(s, 6.1))
	assert_eq(s.start_usec, before, "清掉 AB 後不該再 seek 回去")


func test_ab_marks_practice() -> void:
	var s := _session(_long())
	s.set_a(2.0)
	assert_true(s.judge.practice)
	assert_true(s.judge.frozen)


func test_ab_aligns_to_bars() -> void:
	# A、B 對齊小節。BPM 120 → 小節線在 0／2／4／6…
	var s := _session(_long())
	s.set_a(3.3)
	s.set_b(7.7)
	assert_almost_eq(s.loop_a, 2.0, 1e-6)
	assert_almost_eq(s.loop_b, 6.0, 1e-6)


func test_cycle_speed_steps_down_and_wraps() -> void:
	# 0.5x–1.0x、0.05 一階
	var s := _session()
	assert_almost_eq(s.speed, 1.0, 1e-6)
	s.cycle_speed()
	assert_almost_eq(s.speed, 0.95, 1e-6)
	for i in 9:
		s.cycle_speed()
	assert_almost_eq(s.speed, 0.5, 1e-6, "十階之後剛好是下限")
	s.cycle_speed()
	assert_almost_eq(s.speed, 1.0, 1e-6, "到底回到原速")


func test_toolbar_pause_button_toggles() -> void:
	var s := _session()
	s.hud.toolbar_action.emit("pause")
	assert_true(s.paused)
	assert_false(s.hud.drum_enabled, "暫停中鼓面不吃觸控")
	s.hud.toolbar_action.emit("pause")
	assert_false(s.paused)
	assert_true(s.hud.drum_enabled)


func test_toolbar_ab_buttons_set_and_clear() -> void:
	var s := _session(_long())
	s.tick(_at(s, 2.5))
	s.hud.toolbar_action.emit("set_a")
	assert_false(is_nan(s.loop_a))
	s.hud.toolbar_action.emit("clear_ab")
	assert_true(is_nan(s.loop_a))
	assert_true(is_nan(s.loop_b))


func test_hud_drum_touch_reaches_the_session() -> void:
	# 整條鏈路：PlayHud 的觸控 → PlaySession.press → EnsoView 的鼓面會亮。
	# （判定結果不在這裡斷言：press 用的是真實時鐘，測試無法把它對到音符上）
	var s := _session()
	s.tick(_at(s, 0.0))
	var l := Layout.load_default()
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = true
	# 鼓面圓心在可見範圍以下，挑圓內、y=700 的一點
	e.position = l.transform_for(s.hud.get_viewport_rect().size) * Vector2(l.rect("drum_pad").get_center().x - 20.0, 700.0)
	assert_true(s.hud.feed(e))
	var panel: FxTaikoPanel = null
	for c in s.view._components:
		if c is FxTaikoPanel:
			panel = c
	assert_true(panel._flash.has(DrumPad.frame_of(0, false)), "左咚要傳到 EnsoView")


func test_setting_only_b_does_not_loop() -> void:
	# 只點 B（或 A/B 被同小節規則清掉之後再點 B）→ loop_a 是 NAN，
	# 不擋的話 tick 會 seek_to(NAN) 把整首跳回開頭
	# 只 tick 一次：tick 裡的 clock.sync() 在 headless（音訊位置永遠 0）會把錨點拉走
	var s := _session(_long())
	s.set_b(6.0)
	var before := s.start_usec
	s.tick(_at(s, 6.1))
	assert_eq(s.start_usec, before, "只有 B 不該觸發循環")


func test_seek_while_paused_survives_resume() -> void:
	# 暫停中拖進度條是支援的操作（工具列與進度條在暫停時照常可按）
	var s := _session(_long())
	s.tick(_at(s, 1.0))
	s.pause()
	s.seek_to(12.0)
	s.resume()
	assert_gt(s.clock.time(Time.get_ticks_usec()), 8.0, "繼續要從拖過去的位置播，不是暫停點")


func test_seek_while_paused_keeps_the_clock_stopped() -> void:
	var s := _session(_long())
	s.tick(_at(s, 1.0))
	s.pause()
	s.seek_to(12.0)
	var t := s.clock.time(Time.get_ticks_usec())
	assert_false(s.clock.running, "暫停中時鐘不能被 seek 重新跑起來")
	assert_almost_eq(s.clock.time(Time.get_ticks_usec()), t, 1e-6)


func test_seek_after_the_song_ends_revives_the_session() -> void:
	# 曲終會 stop()（set_process(false)）；拖進度條回去要能繼續跑
	var s := _session()
	s.tick(_at(s, 100.0))
	assert_false(s.is_processing())
	s.seek_to(0.0)
	assert_true(s.is_processing(), "seek 之後要恢復每幀處理")


func test_android_output_latency_falls_back_when_godot_reports_zero() -> void:
	# Godot 4.7.2 的 Android（OpenSL）get_output_latency() 回 0，實際 AudioTrack 延遲 130ms
	# （S22+ dumpsys media.audio_flinger，2026-11-11）→ 不補的話畫面比音樂早 130ms
	assert_almost_eq(PlaySession.output_latency(0.0, "Android"), PlaySession.ANDROID_OUTPUT_LATENCY, 1e-9)
	assert_almost_eq(PlaySession.output_latency(0.025, "Android"), 0.025, 1e-9, "引擎有回報就信它")
	assert_almost_eq(PlaySession.output_latency(0.0, "Linux"), 0.0, 1e-9, "桌面不套 Android 的值")


func test_speed_reaches_view() -> void:
	# 演出的 real 時鐘＝譜面秒 ÷ 練習速度 → EnsoView 要知道速度
	var s := _session()
	s.tick(_at(s, 0.0))
	s.set_speed(0.5)
	assert_almost_eq(s.view.speed, 0.5, 1e-6)


## 記下 EnsoView 派出的 &"hit" 事件時間
class HitSpyFx extends FxComponent:
	var hits: Array[float] = []

	func layer() -> int:
		return EnsoView.Layer.PANEL

	func on_event(ev: Dictionary) -> void:
		if ev["type"] == &"hit":
			hits.append(float(ev["t"]))


func test_hit_in_the_speed_change_frame_still_gets_its_effects() -> void:
	# 變速當下清掉進行中的演出（不補播），但同一幀變速「之後」判到的打擊要有演出：
	# 變速只 reset 不重建快照的話，下一次 advance 只建快照、這一下的事件被吞。
	# SIMPLE：BPM 120，咚在 0、0.5、1.0…；good 窗內按 → 判定 GOOD
	var s := _silent_session()
	var spy := HitSpyFx.new()
	s.view._components.append(spy)
	s.tick_at(0.0)
	s.press_at(0, false, 0.0)
	s.tick_at(0.0)
	assert_eq(spy.hits, [0.0], "前提：變速前的打擊有演出")
	s.press_at(1, false, 0.5)  # 變速前判到、還沒畫：屬於「變速前的舊事件」，不補播
	s.set_speed(0.5)
	s.press_at(0, false, 1.0)  # 變速之後同一幀判到
	s.tick_at(1.0)
	assert_eq(spy.hits, [0.0, 1.0], "變速後那一下有演出、變速前沒畫到的不補播")
	s.press_at(1, false, 1.5)
	s.tick_at(1.5)
	assert_eq(spy.hits, [0.0, 1.0, 1.5], "之後照常")


func test_seek_resets_the_view() -> void:
	# seek（拖進度條、A-B 跳回、繼續）要清掉進行中的演出：少了 view.reset()，舊的爆炸與加分字
	# 會留在清單裡、年齡被時鐘倒退夾成第 0 幀，凍在畫面上
	var s := _replaying(_long())
	_advance(s, s.start_time, 3.0)
	var boom: FxExplosion = s.view._components.filter(func(c: FxComponent) -> bool: return c is FxExplosion)[0]
	var plus: FxScoreAdd = s.view._components.filter(func(c: FxComponent) -> bool: return c is FxScoreAdd)[0]
	assert_gt(boom._hits.size(), 0, "前提：打過之後有爆炸")
	assert_gt(plus._nums.size(), 0, "前提：打過之後有加分字")
	s.seek_to(0.0)
	assert_eq(boom._hits.size(), 0, "seek 之後爆炸清單是空的")
	assert_eq(plus._nums.size(), 0, "seek 之後加分字清單是空的")


func test_speed_change_while_paused_keeps_the_view_time() -> void:
	# 暫停中拖進度條（seek_to 更新 view.now）再按速度：畫面不能被拉回拖之前的時間（所以不能用 _last_t）
	var s := _silent_session()
	s.tick_at(0.5)
	s.pause()
	s.seek_to(1.5)
	var at: float = s.view.now
	s.set_speed(0.5)
	assert_eq(s.view.now, at)


func test_silent_start_needs_no_audio() -> void:
	# 桌面逐幀渲染與重播測試：沒有音檔也要能開局，而且不建音訊播放
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_null(s.music.stream, "silent 不載音樂")
	s.tick_at(1.0)
	assert_false(s.music_started, "silent 不碰音樂")
	assert_eq(s.press_at(0, false, 1.01), Judge.Hit.GOOD, "press_at 用給定的譜面時間判定（1.0 秒那顆）")


func test_tick_at_feeds_replay() -> void:
	var chart := TjaParser.parse(SIMPLE)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.perfect(chart.courses["oni"])
	var t := s.start_time
	while t < 6.0:
		t += 1.0 / 60.0
		s.tick_at(t)
	var sum := s.judge.summary()
	assert_eq(sum.good, 8, "重播輸入每顆都經 press_at 送進 Judge")
	assert_eq(sum.max_combo, 8)


## 記下每一次 press_at（重播輸入走的就是這個入口）
class Recorder extends PlaySession:
	var sent: Array[Dictionary] = []

	func press_at(side: int, outer: bool, t: float) -> int:
		sent.append({"side": side, "outer": outer, "t": t})
		return super(side, outer, t)


## silent 開局、replay ＝ perfect 的 Recorder
func _replaying(tja: String) -> Recorder:
	var chart := TjaParser.parse(tja)
	var s := Recorder.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.perfect(chart.courses["oni"])
	return s


## 從 t0（不含）以 step 推到 t1
func _advance(s: PlaySession, t0: float, t1: float, step := 1.0 / 60.0) -> void:
	var t := t0
	while t < t1:
		t = minf(t + step, t1)
		s.tick_at(t)


func _results(s: PlaySession) -> Array:
	var out := []
	for n in s.judge.playlist.notes:
		out.append(s.judge.result_of(n))
	return out


## seek 之後：送出的輸入恰好是 (新起點, 曲尾] 的那些（沒有更早的、不漏、不重複）；
## seek 點所在小節起每顆都良，之前的結果不被動到
func _assert_resumes_after_seek(s: Recorder, target: float) -> void:
	s.seek_to(target)
	var bar := s.judge.playlist.bar_at(target)
	var before := _results(s)
	s.sent.clear()
	var from := s.start_time
	_advance(s, from, s.duration() + 1.0)
	var sent_t: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	var want: Array = s.replay.inputs_between(from, INF).map(func(e: Dictionary) -> float: return e["t"])
	assert_eq(sent_t, want, "seek 後只送 (%.3f, 曲尾] 的輸入，各一次" % from)
	var after := _results(s)
	var notes := s.judge.playlist.notes
	for i in notes.size():
		if notes[i].time >= bar:
			assert_eq(after[i], Judge.Res.GOOD, "seek 點之後的音符 %d 要良" % i)
		else:
			assert_eq(after[i], before[i], "seek 點之前的音符 %d 不能被舊輸入改掉" % i)


func test_replay_resumes_after_forward_seek() -> void:
	var s := _replaying(_long())
	_advance(s, s.start_time, 3.0)
	_assert_resumes_after_seek(s, 12.3)


func test_replay_resumes_after_backward_seek() -> void:
	var s := _replaying(_long())
	_advance(s, s.start_time, 15.0)
	_assert_resumes_after_seek(s, 4.5)


func test_replay_clock_stepping_back_does_not_resend() -> void:
	# 真實時鐘偶爾會往回一點（不是 seek）：Judge 沒重置，同一個輸入再送一次就是多打一下
	var s := _replaying(_long())
	_advance(s, s.start_time, 3.0)
	s.tick_at(2.9)
	_advance(s, 2.9, s.duration() + 1.0)
	var sent_t: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	var want: Array = s.replay.inputs_between(-INF, INF).map(func(e: Dictionary) -> float: return e["t"])
	assert_eq(sent_t, want, "每個輸入恰好一次")


func test_replay_follows_ab_loop() -> void:
	var s := _replaying(_long())
	s.set_a(4.0)
	s.set_b(8.0)
	_advance(s, s.start_time, 8.1)  # 推過 B → 跳回 A 的預備拍
	var from := s.start_time
	s.sent.clear()
	_advance(s, from, 7.9)
	var sent_t: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	var want: Array = s.replay.inputs_between(from, 7.9).map(func(e: Dictionary) -> float: return e["t"])
	assert_eq(sent_t, want, "跳回 A 之後從預備拍起送，不送更早的、不重複")
	for n in s.judge.playlist.notes:
		if n.time >= 4.0 and n.time < 7.8:
			assert_eq(s.judge.result_of(n), Judge.Res.GOOD)


func test_replay_uses_input_time_not_frame_time() -> void:
	# 一幀 0.2 秒：如果用這一幀的時間判定，誤差最大 0.2 秒會變可或不可
	var chart := TjaParser.parse(_long())
	var s := _replaying(_long())
	_advance(s, s.start_time, s.duration() + 1.0, 0.2)
	var sum := s.judge.summary()
	assert_eq(sum.good, 40)
	assert_eq(sum.ok + sum.bad, 0)


func test_replay_alternates_hands() -> void:
	var s := _replaying(_long())
	_advance(s, s.start_time, 5.0)
	assert_gt(s.sent.size(), 3)
	for k in range(1, s.sent.size()):
		assert_ne(s.sent[k]["side"], s.sent[k - 1]["side"], "第 %d 下要換手" % k)


# ---- 自動演奏鈕 ----

func _silent_session(tja := SIMPLE, dir := "") -> PlaySession:
	var chart := TjaParser.parse(tja)
	var s := PlaySession.new()
	add_child_autofree(s)
	var d := dir if not dir.is_empty() else _song_dir("")
	assert_eq(s.start(chart, "oni", d, SkinLoader.new("/nonexistent-skin"), true), OK)
	return s


func _write_replay(dir: String, d: Dictionary) -> void:
	var f := FileAccess.open(dir.path_join("replay-oni.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


## SIMPLE 的 8 顆都良的腳本；miss_i >= 0 的那一顆改成 miss
func _script(miss_i := -1, count := 8) -> Dictionary:
	var notes := []
	for i in 8:
		notes.append({"i": i, "res": "miss" if i == miss_i else "good", "dt": 0.0})
	return {"note_count": count, "notes": notes, "rolls": []}


func test_auto_toggle_attaches_perfect_replay() -> void:
	var s := _silent_session()
	assert_false(s.auto)
	s._on_toolbar_action("auto")
	assert_true(s.auto)
	assert_not_null(s.replay)
	assert_true(s.judge.practice, "自動演奏不算正式成績")
	_advance(s, s.start_time, s.duration() + 1.0)
	for r in _results(s):
		assert_eq(r, Judge.Res.GOOD)


func test_auto_off_stops_inputs() -> void:
	var s := _silent_session()
	s._on_toolbar_action("auto")
	s._on_toolbar_action("auto")
	assert_false(s.auto)
	assert_null(s.replay)
	_advance(s, s.start_time, s.duration() + 1.0)
	for r in _results(s):
		assert_eq(r, Judge.Res.BAD, "沒人打 → 全不可")


func test_auto_mid_song_sends_only_later_inputs() -> void:
	# 看實際送出的輸入（Recorder 記 press_at）：開之前沒送、開之後只送 (開關時間, 曲尾] 的
	var chart := TjaParser.parse(SIMPLE)
	var s := Recorder.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	_advance(s, s.start_time, 2.9)
	assert_eq(s.sent.size(), 0, "還沒開 AUTO 不送輸入")
	s._on_toolbar_action("auto")
	_advance(s, 2.9, s.duration() + 1.0)
	var sent_t: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	var want: Array = Replay.perfect(chart.courses["oni"]).inputs_between(2.9, INF).map(func(e: Dictionary) -> float: return e["t"])
	assert_gt(want.size(), 0, "測試要真的有開之後的輸入")
	assert_lt(want.size(), 8, "也要有被略過的更早輸入")
	assert_eq(sent_t, want, "只送開關之後的輸入，各一次")
	var notes := s.judge.playlist.notes
	for i in notes.size():
		if notes[i].time > 2.9 + 0.2:
			assert_eq(s.judge.result_of(notes[i]), Judge.Res.GOOD, "開之後的音符 %d 全良" % i)


func test_auto_loads_script_next_to_chart() -> void:
	var dir := _song_dir("")
	_write_replay(dir, _script(3))
	var s := _silent_session(SIMPLE, dir)
	s._on_toolbar_action("auto")
	_advance(s, s.start_time, s.duration() + 1.0)
	var r := _results(s)
	assert_eq(r[3], Judge.Res.BAD, "腳本寫 miss 的那一顆是不可")
	for i in r.size():
		if i != 3:
			assert_eq(r[i], Judge.Res.GOOD, "其餘照腳本 %d" % i)


func test_auto_falls_back_when_script_invalid() -> void:
	var dir := _song_dir("")
	_write_replay(dir, _script(-1, 99))
	var s := _silent_session(SIMPLE, dir)
	s._on_toolbar_action("auto")
	assert_push_error_count(1)
	assert_not_null(s.replay, "退回 perfect 而不是關掉")
	_advance(s, s.start_time, s.duration() + 1.0)
	for r in _results(s):
		assert_eq(r, Judge.Res.GOOD)


func test_auto_survives_restart() -> void:
	var s := _silent_session()
	s._on_toolbar_action("auto")
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_true(s.auto, "下一局維持")
	assert_not_null(s.replay, "重新掛腳本")
	assert_true(s.judge.practice)
	_advance(s, s.start_time, s.duration() + 1.0)
	for r in _results(s):
		assert_eq(r, Judge.Res.GOOD)


func test_tick_feeds_timecode() -> void:
	var s := _silent_session()
	s.tick_at(1.2345)
	assert_eq(s.hud.timecode_ms, -1)
	assert_false(s.hud.auto_on)
	s._on_toolbar_action("auto")
	s.tick_at(1.2345)
	assert_eq(s.hud.timecode_ms, 1235, "四捨五入到毫秒")
	assert_true(s.hud.auto_on)


func test_auto_toggle_while_paused_updates_hud() -> void:
	var s := _silent_session(_long())
	s.tick_at(1.0)
	s.pause()
	s._on_toolbar_action("auto")
	assert_true(s.hud.auto_on, "暫停中開 AUTO，按鈕馬上亮")
	assert_eq(s.hud.timecode_ms, int(round(s._pause_at * 1000.0)), "暫停中開 AUTO，時間碼馬上出現（暫停點）")
	assert_ne(s.hud.timecode_ms, -1)
	s._on_toolbar_action("auto")
	assert_false(s.hud.auto_on)
	assert_eq(s.hud.timecode_ms, -1, "暫停中關 AUTO，時間碼馬上消失")


# ---- 分岐譜面上的 AUTO----

# 前兩小節全良 → 第二小節線結算 p＝100 → 第三小節起換 M。N 是 4 顆咔、M 是 8 顆咚：
# 照開局（N）的表打的話，換線後顏色與時間都不對
const BRANCH_TO_M := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#BRANCHSTART p,50,100\n#N\n2222,\n#E\n2222,\n#M\n11111111,\n#BRANCHEND\n1111,\n#END\n"


## 目前 judge.playlist 的打擊音符數（換線後的路線）
func _hit_notes(s: PlaySession) -> int:
	return s.judge.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type >= 1 and n.type <= 4).size()


## AUTO 開著、silent、1/60 秒一步推到曲尾；回傳走過的路線
func _auto_to_end(s: PlaySession) -> Dictionary:
	s.set_auto(true)
	var paths := {}
	var t := s.start_time
	while t < s.duration() + 0.5:
		t += 1.0 / 60.0
		s.tick_at(t)
		paths[s.judge.playlist.path_at(t)] = true
	return paths


func test_auto_follows_branch_switch_on_fixture_charts() -> void:
	# 現在的程式：chart_e 良 301／不可 358、chart_a 414／67、chart_c 570／3／3
	if PrivateFixtures.missing(self, "tja/chart_e.tja") or PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja"):
		return
	for f in ["chart_e", "chart_a", "chart_c"]:
		var chart := TjaParser.load_file(PrivateFixtures.path("tja/%s.tja" % f))
		assert_eq(chart.error, "", f)
		var s := PlaySession.new()
		add_child_autofree(s)
		assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
		var paths := _auto_to_end(s)
		assert_gt(paths.size(), 1, "%s：全良要換過線，測試才有意義（走過 %s）" % [f, paths.keys()])
		var sum := s.judge.summary()
		assert_eq(sum.good, _hit_notes(s), "%s：良＝換線後路線的音符數" % f)
		assert_eq(sum.ok, 0, "%s：可" % f)
		assert_eq(sum.bad, 0, "%s：不可" % f)


func test_auto_without_branch_is_unchanged() -> void:
	if PrivateFixtures.missing(self, "tja/chart_j.tja"):
		return
	var chart := TjaParser.load_file(PrivateFixtures.path("tja/chart_j.tja"))
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_eq(_auto_to_end(s).keys(), ["N"])
	var sum := s.judge.summary()
	assert_eq([sum.good, sum.ok, sum.bad], [345, 0, 0])


func test_replay_rebuilds_when_branch_switches_inside_one_frame() -> void:
	# 一幀涵蓋「結算（第二小節線 2.0 秒）」與「新路線的音符（4.0 秒起）」：每幀只檢查一次的話，
	# 這一幀剩下的輸入還是舊表（N 的咔）
	var s := _replaying(BRANCH_TO_M)
	s.tick_at(1.9)
	s.tick_at(s.duration() + 1.0)
	assert_eq(s.judge.playlist.path_at(4.0), "M", "前提：全良要換到 M")
	var sum := s.judge.summary()
	assert_eq(sum.good, _hit_notes(s), "換線後照 M 的 8 顆咚打")
	assert_eq(sum.ok + sum.bad, 0)
	var sent_t: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	var sorted := sent_t.duplicate()
	sorted.sort()
	assert_eq(sent_t, sorted, "輸入依時間送")
	for k in range(1, sent_t.size()):
		assert_ne(sent_t[k], sent_t[k - 1], "同一下不重送")


func test_auto_script_falls_back_to_perfect_after_branch_switch() -> void:
	# 檔案腳本只對開局路線（N：2＋1＋1 小節＝4＋4＋4＋4＝16 顆）。換到 M（20 顆）後對不上 →
	# push_error 一次、改用全良，不能照舊索引錯位打
	var dir := _song_dir("")
	var notes := []
	for i in 16:
		notes.append({"i": i, "res": "good", "dt": 0.0})
	_write_replay(dir, {"note_count": 16, "notes": notes, "rolls": []})
	var s := _silent_session(BRANCH_TO_M, dir)
	var paths := _auto_to_end(s)
	assert_true(paths.has("M"), "前提：全良要換到 M")
	assert_push_error_count(1, "換線後對不上只報一次")
	var sum := s.judge.summary()
	assert_eq(sum.good, _hit_notes(s))
	assert_eq(sum.ok + sum.bad, 0)


# N 與 M 都是 4 顆（咔 vs 咚）：換線後音符數相同、validate() 會過
const BRANCH_SAME_COUNT := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#BRANCHSTART p,50,100\n#N\n2222,\n#E\n2222,\n#M\n1111,\n#BRANCHEND\n1111,\n#END\n"


func test_file_script_falls_back_after_branch_switch_with_same_note_count() -> void:
	# 換線後新路線音符數相同、型態相符時，舊程式只跑 validate() 就過，
	# 開局路線（N）錄的 res／dt 被默默套到 M 的音符上。腳本在 N 的分岐段（i 8–11）錄的是 miss →
	# 照舊表會在 M 漏 4 顆。換線後的檔案腳本一律改用全良、push_error 一次
	var dir := _song_dir("")
	var notes := []
	for i in 16:
		notes.append({"i": i, "res": "miss" if i >= 8 and i < 12 else "good", "dt": 0.0})
	_write_replay(dir, {"note_count": 16, "notes": notes, "rolls": []})
	var s := _silent_session(BRANCH_SAME_COUNT, dir)
	var paths := _auto_to_end(s)
	assert_true(paths.has("M"), "前提：前兩小節全良要換到 M")
	assert_eq(_hit_notes(s), 16, "前提：換線後音符數跟開局一樣")
	assert_push_error_count(1, "換線後改用全良，報一次")
	var sum := s.judge.summary()
	assert_eq(sum.good, 16, "換線後照全良打，不套用 N 的 miss")
	assert_eq(sum.ok + sum.bad, 0)


func _same_count_file_script() -> String:
	var dir := _song_dir("")
	var notes := []
	for i in 16:
		notes.append({"i": i, "res": "miss" if i >= 8 and i < 12 else "good", "dt": 0.0})
	_write_replay(dir, {"note_count": 16, "notes": notes, "rolls": []})
	return dir


func test_file_script_assigned_after_branch_switch_falls_back() -> void:
	# 換線「之後」才開 AUTO：檔案腳本是第一次綁，不能只靠 validate()（音符數相同會過）
	var s := _silent_session(BRANCH_SAME_COUNT, _same_count_file_script())
	s.tick_at(s.start_time + 0.1)
	s.judge.playlist.switch("M", 4.0)
	s.set_auto(true)
	assert_push_error_count(1, "換線後才指定的檔案腳本：改用全良、報一次")
	assert_true(s.replay.is_perfect(), "改用全良，不套用 N 錄的 res／dt")
	s.tick_at(s.start_time + 0.2)
	assert_push_error_count(1, "之後的幀不重報")


func test_file_script_kept_when_branch_switches_away_and_back() -> void:
	# N→M→N：revision 變了但路線內容回到開局路線，檔案腳本仍對得上 → 照用、不報錯
	var s := _silent_session(BRANCH_SAME_COUNT, _same_count_file_script())
	s.set_auto(true)
	assert_false(s.replay.is_perfect(), "前提：載入的是檔案腳本")
	var rev: int = s.judge.playlist.revision
	s.judge.playlist.switch("M", 4.0)
	s.judge.playlist.switch("N", 4.0)
	assert_ne(s.judge.playlist.revision, rev, "前提：revision 變了")
	s.tick_at(s.start_time + 0.2)
	assert_false(s.replay.is_perfect(), "路線回到開局路線，檔案腳本照用")
	assert_push_error_count(0)


# ---- 輸入事件的時間----

## 記下 EnsoView 派出的 &"input" 事件
class InputSpyFx extends FxComponent:
	var inputs: Array[Dictionary] = []

	func layer() -> int:
		return EnsoView.Layer.PANEL

	func on_event(ev: Dictionary) -> void:
		if ev["type"] == &"input":
			inputs.append(ev)


func test_press_at_input_event_uses_press_time() -> void:
	# 上一幀在 1.0；這一下在 1.0123 → 事件的 t 是 1.0123，不是畫面的 now（1.0）
	var s := _silent_session()
	var spy := InputSpyFx.new()
	s.view._components.append(spy)
	s.tick_at(1.0)
	s.press_at(1, true, 1.0123)
	assert_eq(spy.inputs.size(), 1)
	assert_eq(float(spy.inputs[0]["t"]), 1.0123, "&\"input\" 的 t 是這一下自己的譜面時間")
	assert_eq([spy.inputs[0]["side"], spy.inputs[0]["outer"]], [1, true])


func test_replay_input_events_use_input_times() -> void:
	# 重播一幀送好幾下：每下的事件時間各是那一下的時間
	var s := _replaying(_long())
	var spy := InputSpyFx.new()
	s.view._components.append(spy)
	s.tick_at(-0.5)
	s.tick_at(1.6)
	var want: Array = s.sent.map(func(e: Dictionary) -> float: return e["t"])
	assert_gt(want.size(), 2, "這一幀要有好幾下，測試才有意義")
	assert_eq(spy.inputs.map(func(e: Dictionary) -> float: return e["t"]), want)


func test_auto_script_without_sets_keeps_the_rolled_sets() -> void:
	# 舊腳本沒有 sets：不可以被洗成全 0 組。皮膚只有上段 1 號（沒有 0 號）→ 抽籤一定是 1；套空的 sets 會退成 0
	var bg := "Image/04.EnsoGame/Background/"
	var t := Aup2Tree.new()
	t.scene(bg + "Upper/1/Normal_1P/0", 1920, 276, [Aup2Tree.obj("u1.png", 100, 50, [0, 9])])
	var dir := _song_dir("")
	var d := _script()
	assert_false(d.has("sets"), "這條測的是沒有 sets 的腳本")
	_write_replay(dir, d)
	var chart := TjaParser.parse(SIMPLE)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", dir, t.skin(), true), OK)
	s.set_auto(true)
	assert_eq(s.start(chart, "oni", dir, t.skin(), true), OK, "AUTO 開著重開：開演前掛腳本")
	assert_not_null(s.replay, "AUTO 掛上了腳本")
	assert_true(s.replay.sets.is_empty())
	assert_eq(int(s.view._ctx.sets["upper"]), 1, "沒有 sets：保留抽到的組")
	t.remove()


func test_auto_script_sets_apply_before_start_only() -> void:
	# 重播腳本記的組：開演前套用；中途開 AUTO 不換組（換組要載貼圖，演奏中不載）。
	# 上段 1 號標成別的曲種 → 抽籤（沒有曲種）只會抽到 0，套腳本才會是 1
	var bg := "Image/04.EnsoGame/Background/"
	var t := Aup2Tree.new()
	for u in 2:
		t.scene(bg + "Upper/%d/Normal_1P/0" % u, 1920, 276, [Aup2Tree.obj("u%d.png" % u, 100, 50, [0, 9])])
	t.config(bg + "Upper/1", {"songGenreID": "anime"})
	var dir := _song_dir("")
	var d := _script()
	d["sets"] = {"upper": 1}
	_write_replay(dir, d)
	var chart := TjaParser.parse(SIMPLE)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", dir, t.skin(), true), OK)
	assert_eq(int(s.view._ctx.sets["upper"]), 0, "抽籤")
	s.set_auto(true)
	assert_eq(int(s.view._ctx.sets["upper"]), 0, "中途開 AUTO：不換組")
	assert_eq(s.start(chart, "oni", dir, t.skin(), true), OK)
	assert_eq(int(s.view._ctx.sets["upper"]), 1, "AUTO 開著重開：開演前換成腳本的組")
	t.remove()


func test_start_passes_chart_title_to_view() -> void:
	# 曲名：TjaParser 的 chart.title（TITLEJA 優先）放進這一局的資訊，EnsoView 抄進 FxContext
	var s := _session("TITLE:Test Song\nTITLEJA:テスト曲\n" + SIMPLE)
	assert_eq(s.view._ctx.song_title, "テスト曲")
	var plain := _session()
	assert_eq(plain.view._ctx.song_title, "", "沒有 TITLE：空字串")


func test_drum_mode_reaches_the_view_before_setup() -> void:
	# 不透明鼓面＝不要舞者（2026-11-14）：模式要在 view.setup() 之前放進這一局的資訊，不然舞者已經載了
	var dan := "Image/04.EnsoGame/Dancer/"
	var t := Aup2Tree.new()
	DirAccess.make_dir_recursive_absolute(t.root.path_join(dan + "0"))
	var f := FileAccess.open(t.root.path_join(dan + "0/MainConfig.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"dancerShowCount": 1, "dancerTypeLock": [0], "dancerGaugePercent": [0]}))
	f.close()
	t.config(dan + "0/0", {"loopMotionMeasureCount": 1, "dancerLoopX": [0], "dancerLoopY": [0], "dancerLoopMotionIndex": [0]})
	t.png(dan + "0/0/Loop/0.png", 10, 10)
	var chart := TjaParser.parse(SIMPLE)
	for mode: String in ["outline", "opaque"]:
		Settings.load_default().set_value("drum_mode", mode)
		var skin := t.skin()
		var s := PlaySession.new()
		add_child_autofree(s)
		assert_eq(s.start(chart, "oni", _song_dir(), skin, true), OK)
		var got := skin.asked.keys().filter(func(p: String) -> bool: return p.contains("/Dancer/"))
		assert_eq(got, [dan + "0/0/Loop/0.png"] if mode == "outline" else [], "%s：舞者路徑" % mode)
		assert_eq(s.view._ctx.drum_mode, PlayHud.drum_mode_from_key(mode))
	t.remove()


func test_toolbar_has_no_drum_mode_branch() -> void:
	# 側欄鈕拿掉後 PlaySession 也不再存 drum_mode：就算有人送了這個動作，設定檔不變
	var s := _session()
	s._on_toolbar_action("drum_mode")
	assert_eq(Settings.load_default().get_value("drum_mode", null), null, "不存檔")


# ---- 重播腳本的組：auto 在 start() 之前設好才套腳本記的組；start() 之後才開 AUTO 不換組 ----

func _sets_tree() -> Aup2Tree:
	var t := Aup2Tree.new()
	for n in 3:
		t.png("Image/04.EnsoGame/Background/Upper/%d/Normal_1P/0/0.png" % n, 4, 4)
	return t


func _sets_session(t: Aup2Tree, auto_first: bool) -> PlaySession:
	var dir := _song_dir("")
	var d := _script()
	d["sets"] = {"upper": 2}
	_write_replay(dir, d)
	var s := PlaySession.new()
	add_child_autofree(s)
	s.auto = auto_first
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", dir, SkinLoader.new(t.root, ""), true), OK)
	return s


func test_auto_set_before_start_applies_the_scripts_sets() -> void:
	var t := _sets_tree()
	var s := _sets_session(t, true)
	assert_eq(s.view._ctx.sets["upper"], 2, "腳本記的組")
	t.remove()


func test_auto_turned_on_after_start_keeps_the_rolled_sets() -> void:
	var t := _sets_tree()
	var s := _sets_session(t, false)
	var before: Dictionary = s.view._ctx.sets.duplicate()
	s.set_auto(true)
	assert_eq(s.view._ctx.sets, before, "中途開 AUTO 不換組")
	t.remove()
	var t2 := _sets_tree()
	var s2 := _sets_session(t2, true)
	var applied: Dictionary = s2.view._ctx.sets.duplicate()
	s2.set_auto(true)  # play_main 在 start() 之後又呼叫一次：冪等，不換回去、不重抽
	assert_eq(s2.view._ctx.sets, applied)
	t2.remove()


# ---- 曲終：過關時這一局延到演出播完，沒過關照舊 ----
# SIMPLE 的最後一顆在 3.5 秒 → 演出起點 5.0、曲子結束（最後音符＋TAIL）6.5。
# 演出長 9.0（淡到全黑）＋ 19/60（全黑 19 幀）實際秒；期望值照抄、不 import EndShow 的常數。
const SHOW_START := 5.0
const SHOW_LEN := 9.0 + 19.0 / 60.0
const SONG_END := 6.5
## SIMPLE 後面多五個空小節（到 12 秒）：seek 夾範圍的上界若被拉到演出結束，會對到 6 秒以後的小節
const SIMPLE_TRAILING := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n2222,\n0,\n0,\n0,\n0,\n0,\n#END\n"
## 整個難度零音符 parser 會丟掉 → 會走到的零音符是「目前路線（N）一顆都沒有」
const EMPTY_N := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n0,\n#E\n0,\n#M\n1,\n#BRANCHEND\n#END\n"
## 第 0 小節 4 顆、第 1 小節空（2.0 秒結算）、第 2 小節（4.0 秒）起分岐：N 一顆（最後 4.0）、M 八顆（最後 7.5）
const BRANCH_END_DIFFERS := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n0,\n#BRANCHSTART p,50,100\n#N\n1,\n#E\n1,\n#M\n1111,\n1111,\n#BRANCHEND\n#END\n"


func test_cleared_session_runs_through_the_show() -> void:
	var s := _replaying(SIMPLE)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_true(s.judge.summary().cleared, "前提：全良過關")
	assert_signal_emit_count(s, "finished", 0, "過關：曲子結束（6.5）之後演出還在播，這一局不能結束")
	assert_almost_eq(s.view.now, SHOW_START + 5.0, 1e-6, "演出中畫面的時鐘照走（每幀都 view.advance）")
	assert_true(s.is_processing(), "演出中不能 stop()")
	_advance(s, SHOW_START + 5.0, SHOW_START + SHOW_LEN - 0.05)
	assert_signal_emit_count(s, "finished", 0, "全黑之後的 19 幀還沒停完")
	_advance(s, SHOW_START + SHOW_LEN - 0.05, SHOW_START + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "演出播完才結束這一局")
	assert_false(s.is_processing(), "結束後照舊 stop()")
	s.tick_at(SHOW_START + SHOW_LEN + 1.0)
	assert_signal_emit_count(s, "finished", 1, "只能發一次")
	assert_almost_eq(s.view.now, SHOW_START + SHOW_LEN + 1.0, 1e-6, "finished 之後 tick_at 仍推畫面（桌面渲染工具 靠這個出到譜面結束之後）")
	assert_almost_eq(s.session_end(), SHOW_START + SHOW_LEN, 1e-3)


func test_failed_full_run_plays_the_fail_show() -> void:
	# 從頭完整打、沒過關 → 失敗也有演出，跟過關一樣延到 起點＋長度
	var s := _silent_session()
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_false(s.judge.summary().cleared, "前提：沒送輸入 → 沒過關")
	assert_false(s.judge.practice, "前提：沒拖過進度條，不是練習局")
	assert_eq(s.end_result(), &"fail")
	assert_eq(s.view._ctx.end_result, &"fail", "畫面拿到同一個結果（元件讀 ctx.end_result）")
	assert_signal_emit_count(s, "finished", 0, "曲子結束（6.5）之後失敗演出還在播")
	_advance(s, SHOW_START + 5.0, SHOW_START + SHOW_LEN - 0.05)
	assert_signal_emit_count(s, "finished", 0)
	_advance(s, SHOW_START + SHOW_LEN - 0.05, SHOW_START + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "失敗演出播完才結束")
	assert_almost_eq(s.session_end(), SHOW_START + SHOW_LEN, 1e-3)


func test_progress_and_seek_range_unchanged() -> void:
	var s := _replaying(SIMPLE_TRAILING)
	assert_almost_eq(s.duration(), SONG_END, 1e-3, "最後音符＋3.0")
	assert_almost_eq(s.time_at(1.0), SONG_END, 1e-3)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_true(s.judge.summary().cleared, "前提：全良過關、演出中")
	assert_almost_eq(s.duration(), SONG_END, 1e-3, "演出期間進度條的範圍也不變")
	assert_almost_eq(s.time_at(1.0), SONG_END, 1e-3)
	assert_eq(s.progress_at(SHOW_START + 5.0), 1.0, "演出期間進度條停在 100%")
	s.seek_to(SHOW_START + 5.0)
	assert_lt(s.start_time, SHOW_START, "seek 夾在曲子結束以內：落點（預備小節）在演出起點之前（實得 %s）" % s.start_time)


func test_half_speed_show_lasts_same_real_seconds() -> void:
	var s := _replaying(SIMPLE)
	s.set_speed(0.5)
	watch_signals(s)
	var end := SHOW_START + SHOW_LEN * 0.5  # 起點是譜面時間；之後的 9.0＋19/60 是實際秒＝譜面秒÷0.5
	_advance(s, s.start_time, end - 0.05)
	assert_true(s.judge.summary().cleared, "前提：全良過關")
	assert_signal_emit_count(s, "finished", 0, "0.5x 不能提早結束")
	_advance(s, end - 0.05, end + 0.05)
	assert_signal_emit_count(s, "finished", 1, "0.5x 不能延後結束")


func test_seek_back_during_show_restarts_cleanly() -> void:
	var s := _replaying(SIMPLE)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_signal_emit_count(s, "finished", 0, "前提：演出中")
	s.seek_to(1.0)
	assert_false(s._finished)
	assert_true(s.is_processing())
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_true(s.judge.summary().cleared, "前提：重播接著送 → 這一輪也過關")
	assert_signal_emit_count(s, "finished", 0, "重播到演出中：不能因為上一輪提早或重複結束")
	_advance(s, SHOW_START + 5.0, SHOW_START + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "再播到底，總共只發一次")


func test_seek_back_during_show_then_fail_ends_at_song_end() -> void:
	# 上一輪過關的結果不能帶到 seek 之後：這一輪沒打 → 照曲子結束的時刻收
	var s := _replaying(SIMPLE)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_true(s.judge.summary().cleared, "前提：上一輪過關、演出中")
	s.seek_to(1.0)
	s.replay = null
	_advance(s, s.start_time, SONG_END + 0.05)
	assert_false(s.judge.summary().cleared, "前提：這一輪沒打 → 沒過關")
	assert_signal_emit_count(s, "finished", 1, "沒過關的這一輪照最後音符＋TAIL 結束")


func test_empty_chart_finishes() -> void:
	var s := _silent_session(EMPTY_N)
	assert_eq(s.judge.playlist.notes.size(), 0, "前提：目前路線零音符")
	watch_signals(s)
	_advance(s, s.start_time, 2.9)
	assert_signal_emit_count(s, "finished", 0)
	s.tick_at(3.1)
	assert_signal_emit_count(s, "finished", 1, "零音符：照 TAIL 結束、不當機")
	assert_eq(s.judge.playlist.notes.size(), 0, "前提：一路都沒換線")


func test_show_start_follows_branch_switch() -> void:
	# 起點跟著目前路線的最後一顆走（換線後重算）
	var s := _replaying(BRANCH_END_DIFFERS)
	watch_signals(s)
	var end := 7.5 + 1.5 + SHOW_LEN
	_advance(s, s.start_time, end - 0.05)
	assert_eq(s.judge.playlist.path_at(4.0), "M", "前提：全良換到 M")
	assert_true(s.judge.summary().cleared, "前提：過關")
	assert_signal_emit_count(s, "finished", 0, "起點是換線後 M 的 7.5＋1.5，不是開局 N 的 4.0＋1.5")
	_advance(s, end - 0.05, end + 0.05)
	assert_signal_emit_count(s, "finished", 1)


## 第 0 小節 4 顆（N 最後 1.5）、兩個空小節、第 3 小節（6.0）起分岐：N 空、E／M 各 4 顆（6.0～7.5）。
## 分岐在前一條小節線 4.0 結算（Judge._eval_time）：全良 → M。修之前 N 的起點 1.5＋1.5＝3.0 早於結算 → 先播曲終又被換線取消
const BRANCH_AFTER_N_ENDS := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n0,\n0,\n#BRANCHSTART p,50,100\n#N\n0,\n#E\n1111,\n#M\n1111,\n#BRANCHEND\n#END\n"


func test_show_waits_for_the_last_branch_point() -> void:
	# 分岐點之前不查結果、不播曲終音；換到 M 之後播到 M 最後一顆 7.5＋1.5＝9.0 才查，曲終音整局一次
	var s := _loud(BRANCH_AFTER_N_ENDS)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	assert_almost_eq(s.judge.course.branch_points[0].time, 6.0, 1e-6, "前提：分岐點 6.0")
	var early := []  # 分岐點之前每一幀的結果
	var t := s.start_time
	while t < 6.0 - 0.05:
		t = minf(t + 1.0 / 60.0, 6.0 - 0.05)
		s.tick_at(t)
		early.append(s.end_result())
	assert_eq(s.judge.playlist.path_at(6.0), "M", "前提：4.0 結算全良 → 換到 M")
	assert_true(early.all(func(r: StringName) -> bool: return r == &""), "分岐點之前一直沒有結果（%d 幀裡有 %d 幀查到）" % [early.size(), early.count(&"dfc")])
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [], "分岐點之前沒有曲終音")
	var plays := _end_plays(s, 6.0 - 0.05, 9.0 + 0.05)
	assert_eq(s.end_result(), &"dfc", "M 全良")
	assert_eq(plays.size(), 1, "換線後曲終音一次")
	assert_between(plays[0][0], 9.0, 9.0 + 1.0 / 60.0, "在新路線的起點 9.0 播")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [END_SE[&"dfc"] + [true]], "整局只有一次")


func test_restart_mid_show_uses_the_new_charts_show() -> void:
	# 重開（同一個 PlaySession 再 start()）：上一局查到的結果與起點不能留下來。
	# 兩局都沒分岐 → 新 Judge 的 playlist.revision 跟上一局一樣是 1，起點快取不能只看 revision
	var s := _replaying(SIMPLE)
	_advance(s, s.start_time, SHOW_START + 5.0)
	assert_true(s.judge.summary().cleared, "前提：第一局過關、演出中")
	var short := TjaParser.parse("WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")  # 最後一顆 1.5 → 起點 3.0
	assert_eq(s.start(short, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_almost_eq(s.session_end(), 4.5, 1e-3, "剛重開、還沒 tick：這一局的結束是新譜的曲子結束（1.5＋3.0），不是上一局的演出結束")
	s.replay = Replay.perfect(short.courses["oni"])  # start() 會清掉 replay
	watch_signals(s)
	var end := 3.0 + SHOW_LEN
	_advance(s, s.start_time, end - 0.05)
	assert_true(s.judge.summary().cleared, "前提：第二局也過關")
	assert_signal_emit_count(s, "finished", 0, "第二局的演出照它自己的起點 3.0 播完才結束")
	_advance(s, end - 0.05, end + 0.05)
	assert_signal_emit_count(s, "finished", 1, "不能沿用第一局的起點 5.0（會晚 2 秒）")


## BPM 240（一小節 1 秒）只有一顆在 0.0 → 演出起點 1.5、曲子結束 3.0；小節線 0／1／2／3／4
const ONE_NOTE_FAST := "WAVE:song.wav\nBPM:240\nCOURSE:Oni\nLEVEL:9\n#START\n1000,\n0,\n0,\n0,\n0,\n#END\n"


func test_seek_past_the_show_start_does_not_play_it() -> void:
	# 進度條的範圍是最後音符＋3.0、演出起點是＋1.5：小節短的譜拖到最後，落點（預備小節）會在演出起點之後。
	# Judge.seek() 把落點之前的音符記成 SKIPPED、不計魂槽 → 沒過關 → 不播演出，照曲子結束收
	var s := _replaying(ONE_NOTE_FAST)
	_advance(s, s.start_time, 2.5)
	assert_true(s.judge.summary().cleared, "前提：seek 之前已過關、演出中")
	s.seek_to(s.duration())
	assert_gte(s.start_time, 1.5, "前提：落點在演出起點之後（實得 %s）" % s.start_time)
	watch_signals(s)
	_advance(s, s.start_time, 3.05)
	assert_false(s.judge.summary().cleared, "seek 跳過的音符不算 → 沒過關")
	assert_true(s.judge.practice and not s.auto, "前提：拖過進度條 → 練習局")
	assert_eq(s.end_result(), &"", "練習局沒過關不播失敗（2026-11-15）")
	assert_signal_emit_count(s, "finished", 1, "照曲子結束 3.0 收，不播演出")


## 第 0 小節 4 顆、第 1 小節空、第 2 小節（4.0 秒）起分岐：N 一顆（最後 4.0）、M 六小節（最後 15.5）。
## 條件 p,101,101 永遠達不到 → 全良也留在 N。N 的演出播完是 4.0＋1.5＋9.3167＝14.82，曲子結束（最長的 M＋TAIL）是 18.5
const BRANCH_SHORT_STAYS_N := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n0,\n#BRANCHSTART p,101,101\n#N\n1,\n#E\n1,\n#M\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n#BRANCHEND\n#END\n"


func test_cleared_short_route_does_not_end_before_song_end() -> void:
	# 過關的局絕不比現在早結束。分岐譜走較短路線時，
	# 演出播完（全黑）還沒到最長路線的 TAIL → 等到曲子結束才收，不然音樂被截、進度條走不完
	var s := _replaying(BRANCH_SHORT_STAYS_N)
	watch_signals(s)
	_advance(s, s.start_time, 18.5 - 0.05)
	assert_eq(s.judge.playlist.path_at(4.0), "N", "前提：留在較短的 N")
	assert_true(s.judge.summary().cleared, "前提：過關")
	assert_signal_emit_count(s, "finished", 0, "演出 14.82 已播完，但曲子結束 18.5 之前不能收")
	assert_eq(s.progress_at(18.5 - 0.05) < 1.0, true, "前提：進度條還沒走完")
	_advance(s, 18.5 - 0.05, 18.5 + 0.05)
	assert_signal_emit_count(s, "finished", 1, "曲子結束時收")



# ---- 曲終四種結果與練習局----
## 第 0 小節一顆（0.0）、之後四小節各 4 顆（2.0～9.5）→ 起點 11.0、曲子結束 12.5。seek 到第 1 小節會跳過第一顆
const SKIP_ONE := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1000,\n1111,\n1111,\n1111,\n1111,\n#END\n"


func test_practice_failed_session_ends_at_song_end() -> void:
	# 練習局（拖過進度條／A-B）沒過關 → 照沒有曲終演出時的時刻結束、不播失敗
	var s := _silent_session()
	s.seek_to(0.0)
	watch_signals(s)
	_advance(s, s.start_time, SONG_END - 0.05)
	assert_signal_emit_count(s, "finished", 0)
	s.tick_at(SONG_END + 0.05)
	assert_true(s.judge.practice, "前提：seek 過 → 練習局")
	assert_false(s.judge.summary().cleared, "前提：沒過關")
	assert_eq(s.end_result(), &"")
	assert_eq(s.view._ctx.end_result, &"")
	assert_signal_emit_count(s, "finished", 1, "練習局沒過關照最後音符＋TAIL 結束")
	assert_almost_eq(s.session_end(), SONG_END, 1e-3)


func test_practice_cleared_session_plays_clear() -> void:
	# 練習局過關照播過關類演出。seek 跳過的那顆是 SKIPPED → summary 的 crown 是 ""（judge.gd 的 open）→ &"clear"
	var s := _replaying(SKIP_ONE)
	_advance(s, s.start_time, 1.0)
	s.seek_to(2.0)
	watch_signals(s)
	_advance(s, s.start_time, 11.0 + 5.0)
	var sum := s.judge.summary()
	assert_true(s.judge.practice and not s.auto, "前提：練習局")
	assert_true(sum.cleared, "前提：跳過一顆仍過關（gauge %s）" % sum.gauge)
	assert_eq(sum.crown, "", "前提：有跳過的音符 → 王冠空白")
	assert_eq(s.end_result(), &"clear")
	assert_signal_emit_count(s, "finished", 0, "過關演出延長：曲子結束 12.5 之後還在播")
	_advance(s, 11.0 + 5.0, 11.0 + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1)


func test_auto_perfect_plays_dfc() -> void:
	var s := _silent_session()
	s.set_auto(true)  # 曲子資料夾沒有腳本 → 全良
	_advance(s, s.start_time, SHOW_START + 1.0)
	assert_true(s.judge.practice, "前提：AUTO 會設 practice（不算正式成績）")
	assert_eq(s.judge.summary().crown, "perfect", "前提")
	assert_eq(s.end_result(), &"dfc", "自動演奏不算練習局：照結果播")


func test_auto_full_combo_plays_fc() -> void:
	var s := _silent_session()
	s.set_auto(true)
	s.replay = Replay.full_combo(s.judge.playlist.course, 4)  # 8 顆裡 2 顆可
	_advance(s, s.start_time, SHOW_START + 1.0)
	var sum := s.judge.summary()
	assert_eq([sum.ok > 0, sum.bad, sum.cleared], [true, 0, true], "前提：有可、零不可、過關（gauge %s）" % sum.gauge)
	assert_eq(s.end_result(), &"fc")


func test_auto_failed_plays_fail() -> void:
	# AUTO 開著但沒有輸入（腳本拿掉）：practice 是 true，但自動演奏不算練習局 → 照結果播失敗
	var s := _silent_session()
	s.set_auto(true)
	s.replay = null
	_advance(s, s.start_time, SHOW_START + 1.0)
	assert_true(s.judge.practice and s.auto, "前提")
	assert_false(s.judge.summary().cleared, "前提")
	assert_eq(s.end_result(), &"fail")


func test_end_result_is_known_one_output_latency_early() -> void:
	# 曲終音要在 起點 − output_latency×speed 那一幀播曲終音 → 結果要在那一刻就查好；這一局的結束時刻仍以起點為準
	var s := _replaying(SIMPLE)
	s.clock.output_latency = 0.13
	_advance(s, s.start_time, SHOW_START - 0.2)
	assert_eq(s.end_result(), &"", "提前量之外還沒查")
	_advance(s, SHOW_START - 0.2, SHOW_START - 0.1)
	var early := s.end_result()
	assert_eq(early, &"dfc", "提前量（0.13 秒）內已經查到")
	assert_almost_eq(s.session_end(), SHOW_START + SHOW_LEN, 1e-3, "延長仍從起點算")
	_advance(s, SHOW_START - 0.1, SHOW_START + 0.05)
	assert_eq(EndShow.result_of(s.judge.summary(), s.judge.practice and not s.auto), early, "提前查到的結果＝起點時的結果")
	assert_eq(s.end_result(), early)


func test_seek_clears_the_views_end_result() -> void:
	var s := _replaying(SIMPLE)
	_advance(s, s.start_time, SHOW_START + 1.0)
	assert_eq(s.view._ctx.end_result, &"dfc", "前提：演出中")
	s.seek_to(1.0)
	assert_eq(s.end_result(), &"")
	assert_eq(s.view._ctx.end_result, &"", "seek 後畫面的結果回到空")


class SpyView extends EnsoView:
	var seen: Array = []  # 每次 advance 開頭的 [t, ctx.end_result]

	func advance(t: float) -> void:
		seen.append([t, _ctx.end_result])
		super(t)


func test_view_gets_the_result_in_the_frame_it_is_known() -> void:
	# _check_show 在 view.advance 之前：查到結果的那一幀畫面就拿得到，不會晚一幀
	var s := PlaySession.new()
	add_child_autofree(s)
	s.remove_child(s.view)
	s.view.free()
	s.view = SpyView.new()
	s.add_child(s.view)
	var chart := TjaParser.parse(SIMPLE)
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.perfect(chart.courses["oni"])
	s.clock.output_latency = 0.0
	_advance(s, s.start_time, SHOW_START + 0.1)
	var first: Array = []
	for e: Array in (s.view as SpyView).seen:
		if e[0] >= SHOW_START:
			first = e
			break
	assert_false(first.is_empty(), "前提：有一幀 ≥ 起點")
	assert_eq(first[1], &"dfc", "起點那一幀（t=%s）advance 時就要有結果" % (first[0] if not first.is_empty() else "?"))


func test_end_result_lead_scales_with_speed() -> void:
	# 提前量是實際秒（輸出延遲）→ 換成譜面秒要乘 speed：0.5x 時 0.13 秒＝譜面 0.065 秒
	var s := _replaying(SIMPLE)
	s.set_speed(0.5)
	s.clock.output_latency = 0.13 + s._pitch_shift_latency()  # 裝置延遲 0.13（時鐘的延遲含 PitchShift、曲終音不含）；set_speed 會照音訊驅動重設，之後再固定
	_advance(s, s.start_time, SHOW_START - 0.1)
	assert_eq(s.end_result(), &"", "譜面 0.1 秒前還在提前量（0.065）之外")
	_advance(s, SHOW_START - 0.1, SHOW_START - 0.05)
	assert_ne(s.end_result(), &"", "譜面 0.05 秒前已在提前量內")


func test_branch_switch_after_the_result_cancels_and_rechecks_it() -> void:
	# 換線（playlist.revision 變）→ 已查到的結果取消、起點照新路線重算、播到新的起點再查一次
	var s := _replaying(BRANCH_SWITCH_LATE)
	s.clock.output_latency = 0.0
	watch_signals(s)
	_advance(s, s.start_time, 5.6)
	assert_eq(s.judge.playlist.path_at(4.0), "N", "前提：留在 N（最後一顆 4.0 → 起點 5.5）")
	assert_eq(s.end_result(), &"dfc", "前提：N 的起點已過、查到結果")
	s.judge.request_path("M", 5.6)  # 下一小節（6.0）起改走 M：最後一顆 15.5 → 起點 17.0
	s.tick_at(5.62)
	assert_eq(s.end_result(), &"", "換線後已查的結果取消（新起點 17.0 還沒到）")
	assert_eq(s.view._ctx.end_result, &"", "畫面也收回")
	_advance(s, 5.62, 17.0 - 0.05)
	assert_eq(s.end_result(), &"", "新起點之前不再查")
	_advance(s, 17.0 - 0.05, 17.05)
	assert_eq(s.end_result(), &"dfc", "播到新起點再查一次（全良換線後照新路線也全良）")
	_advance(s, 17.05, 17.0 + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "照新起點的演出播完，只發一次")


# ---- 聲音：連段語音、氣球破裂音、曲終音 ----
# 檔名與 dB 在這裡自己抄一份，不 import Sfx 的常數。
const VOICE := "Sound/EnsoGame/Combo/1P/%d.ogg"
const BALLOON_SE := "Sound/Taiko/Balloon.ogg"
const END_SE := {
	&"clear": ["Sound/EnsoGame/End/Clear.ogg", "-0.80"],
	&"fail": ["Sound/EnsoGame/End/Failed.ogg", "-3.20"],
	&"fc": ["Sound/EnsoGame/End/FullCombo.ogg", "-2.20"],
	&"dfc": ["Sound/EnsoGame/End/DondaFullCombo.ogg", "-1.20"],
}
## 一顆咚（0.0）＋氣球（2.0～3.5，3 下）→ 起點 5.0
const BALLOON_TJA := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:3\n#START\n1000,\n7008,\n#END\n"
## 第 0 小節 4 顆、第 1 小節空、第 2 小節（4.0）起分岐，條件達不到 → 全良也留在 N。
## N 一顆（4.0）＋五個空小節（6.0～14.0 有小節線 → request_path 在 5.6 有「下一小節」）；M 六小節（最後 15.5）
const BRANCH_SWITCH_LATE := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n0,\n#BRANCHSTART p,101,101\n#N\n1,\n0,\n0,\n0,\n0,\n0,\n#E\n1,\n0,\n0,\n0,\n0,\n0,\n#M\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n#BRANCHEND\n#END\n"


## BPM 240（一小節 1 秒）、bars 小節、每小節 per_bar 顆（16 → 62.5ms 一顆、8 → 125ms）
func _dense(bars: int, per_bar := 16) -> String:
	var body := ""
	for i in bars:
		body += "1".repeat(per_bar) + ",\n"
	return "WAVE:song.wav\nBPM:240\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n"


## 有全部音效檔的暫存皮膚（WavFixture，相對路徑同一般皮膚）
func _sound_skin() -> SkinLoader:
	var root := _song_dir("")
	var rels: Array = [BALLOON_SE]
	for r: StringName in END_SE:
		rels.append(END_SE[r][0])
	for n in [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1100, 1200, 1300, 1400]:
		rels.append(VOICE % n)
	for rel: String in rels:
		WavFixture.write(root.path_join(rel))
	return SkinLoader.new(root, "")


class SpySfx extends Sfx:
	var stops: int = 0

	func stop_all() -> void:
		stops += 1
		super()

	func _say(_line: String) -> void:
		pass  # 測試不印


## 非 silent（有音檔、Sfx 真的播）；只用 tick_at 推，不碰真實時鐘。sfx 換成 SpySfx（start 之前換，start 會 setup 它）
func _loud(tja: String, skin: SkinLoader = null, silent := false) -> PlaySession:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "")
	var s := PlaySession.new()
	add_child_autofree(s)
	s.remove_child(s.sfx)
	s.sfx.free()
	s.sfx = SpySfx.new()
	s.add_child(s.sfx)
	assert_eq(s.start(chart, "oni", _song_dir(), skin if skin != null else _sound_skin(), silent), OK)
	return s


## dB 寫成小數兩位的字串（浮點比對不會差在最後一位）
func _db(db: float) -> String:
	return "%.2f" % db


## log 裡的 [rel, dB 字串, ok]
func _sfx_log(s: PlaySession, prefix := "") -> Array:
	var out := []
	for e: Dictionary in s.sfx.log:
		if (e["rel"] as String).begins_with(prefix):
			out.append([e["rel"], _db(e["db"]), e["ok"]])
	return out


## 從 t0（不含）推到 t1，回傳這段期間播的曲終音 [幀時間, rel, db]
func _end_plays(s: PlaySession, t0: float, t1: float) -> Array:
	var out := []
	var t := t0
	while t < t1:
		t = minf(t + 1.0 / 60.0, t1)
		var before := s.sfx.log.size()
		s.tick_at(t)
		for e: Dictionary in s.sfx.log.slice(before):
			if (e["rel"] as String).begins_with("Sound/EnsoGame/End/"):
				out.append([t, e["rel"], _db(e["db"])])
	return out


func test_sfx_hangs_off_the_hit_bus() -> void:
	var s := _loud(SIMPLE)
	assert_eq(s.sfx.get_parent(), s)
	s.sfx.play(VOICE % 50, -2.3)
	for p in s.sfx.get_children():
		assert_eq((p as AudioStreamPlayer).bus, &"Hit", "不可掛 Music bus（有 PitchShift）")


func test_combo_voices_play_at_50_and_100() -> void:
	var s := _loud(_dense(7))  # 112 顆
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 8.0)  # 最後一顆 6.9375 → 起點 8.4375，曲終音還沒到
	assert_eq(s.judge.summary().combo, 112, "前提：全良")
	assert_eq(_sfx_log(s), [[VOICE % 50, "-2.30", true], [VOICE % 100, "-2.30", true]], "50、100 各一次、−2.3 dB，其餘（10、20…、110）不播")


func test_combo_voice_again_after_a_cut() -> void:
	# 斷連後重新到 50 會再響：第 60 顆不可 → 連段 59 斷掉，之後 52 顆再到 50。
	# 一顆 125ms（比不可窗寬）：漏掉的那顆不會被下一下打到
	var s := _loud(_dense(14, 8))
	var notes := []
	for i in 112:
		notes.append({"i": i, "res": "miss" if i == 59 else "good", "dt": 0.0})
	var dir := _song_dir("")
	_write_replay(dir, {"note_count": 112, "notes": notes, "rolls": []})
	s.replay = Replay.load_file(dir.path_join("replay-oni.json"))
	_advance(s, s.start_time, 15.0)  # 最後一顆 13.875 → 起點 15.375
	assert_eq(s.judge.summary().max_combo, 59, "前提：斷在 59")
	assert_eq(_sfx_log(s), [[VOICE % 50, "-2.30", true], [VOICE % 50, "-2.30", true]])


func test_balloon_pop_plays_once() -> void:
	var s := _loud(BALLOON_TJA)
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 4.5)
	assert_gte(s.judge.popped_at(s.judge.playlist.notes[1]), 0.0, "前提：打破")
	assert_eq(_sfx_log(s), [[BALLOON_SE, "-0.80", true]], "打破那一下一次、−0.8 dB（桌面走 Sfx）")


func test_failed_balloon_is_silent() -> void:
	var s := _loud(BALLOON_TJA)  # 沒有輸入 → 氣球沒破
	_advance(s, s.start_time, 4.5)
	assert_eq(_sfx_log(s, BALLOON_SE), [], "失敗的氣球沒有聲音")


class FakePool extends AndroidHitSound:
	var calls: Array = []
	var ok: bool = true

	func play(i: int, volume := 1.0) -> bool:
		calls.append([i, volume])
		return ok


func test_balloon_pop_goes_to_the_sound_pool_on_android() -> void:
	# Android：跟咚同時、走 SoundPool 第三個檔、咚的 0.9 倍；也記進 Sfx.log 給 logcat 核對
	var s := _loud(BALLOON_TJA)
	var pool := FakePool.new()
	s._pool = pool
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 4.5)
	var pops := pool.calls.filter(func(c: Array) -> bool: return c[0] == 2)
	assert_eq(pops, [[2, 0.9]], "第三個檔（索引 2）、線性音量 0.9、一次")
	assert_eq(_sfx_log(s), [[BALLOON_SE, "-0.92", true]], "記一筆（dB＝0.9 換算），不再經 Sfx 播第二次")
	s._pool = null  # FakePool 沒有真的 SoundPool：別讓 PREDELETE 去 release


func test_balloon_pop_falls_back_when_the_pool_is_not_ready() -> void:
	var s := _loud(BALLOON_TJA)
	var pool := FakePool.new()
	pool.ok = false  # SoundPool 還沒載完 play() 回 0
	s._pool = pool
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 4.5)
	assert_eq(_sfx_log(s), [[BALLOON_SE, "-0.80", true]], "退回 Sfx（桌面那條）")
	s._pool = null


func test_pool_loads_balloon_third() -> void:
	assert_eq(PlaySession.POOL_SOUNDS, ["Sound/Taiko/0.Taiko/don.ogg", "Sound/Taiko/0.Taiko/ka.ogg", BALLOON_SE],
		"_pool.play(2, …) 是氣球破裂音")


func test_end_sound_per_result() -> void:
	# 四種結果各播對應的檔一次、dB 照表；在 起點 − output_latency×speed 到起點之間的第一幀播
	var cases := [
		[&"dfc", 1.0, func(s: PlaySession) -> void: s.replay = Replay.perfect(s.judge.playlist.course)],
		[&"fc", 1.0, func(s: PlaySession) -> void: s.replay = Replay.full_combo(s.judge.playlist.course, 4)],
		[&"fail", 1.0, func(_s: PlaySession) -> void: pass],
		[&"dfc", 0.5, func(s: PlaySession) -> void: s.replay = Replay.perfect(s.judge.playlist.course)],
	]
	for c: Array in cases:
		var s := _loud(SIMPLE)
		if c[1] != 1.0:
			s.set_speed(c[1])
		s.clock.output_latency = 0.13 + s._pitch_shift_latency()  # 裝置延遲 0.13（變速時時鐘的延遲含 PitchShift、曲終音不含）；start／set_speed 照音訊驅動設，之後固定
		(c[2] as Callable).call(s)
		var plays := _end_plays(s, s.start_time, SHOW_START + 5.0)
		var lead: float = 0.13 * c[1]
		var tag := "%s @%sx" % [c[0], c[1]]
		assert_eq(s.end_result(), c[0], "前提：" + tag)
		assert_eq(plays.size(), 1, "一次：" + tag)
		assert_eq([plays[0][1], plays[0][2]], END_SE[c[0]], tag)
		assert_between(plays[0][0], SHOW_START - lead, SHOW_START - lead + 1.0 / 60.0, "時刻（提前 %s 譜面秒）：%s" % [lead, tag])


func test_end_sound_lead_excludes_pitch_shift_latency() -> void:
	# 變速時 clock.output_latency ＝ 裝置延遲＋PitchShift 延遲（_apply_speed），但曲終音走 Hit bus、不經 PitchShift
	# → 提前量只能用裝置延遲：在 起點 − 裝置延遲×speed 那一幀播，不是 起點 −（裝置＋PitchShift）×speed（早約 17ms 譜面秒）
	var s := _loud(SIMPLE)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.set_speed(0.5)  # 不覆寫 clock.output_latency
	var device := PlaySession.output_latency(AudioServer.get_output_latency(), OS.get_name())
	var pitch := 1536.0 / AudioServer.get_mix_rate()  # PitchShift 預設 fft 2048、oversampling 4（同 test_pitch_shift_latency_is_compensated_at_practice_speed）
	assert_almost_eq(s.clock.output_latency, device + pitch, 1e-4, "前提：變速時時鐘的延遲含 PitchShift")
	assert_gt(pitch * 0.5, 0.005, "前提：PitchShift 換成譜面秒大於細步長 5 倍")
	_advance(s, s.start_time, SHOW_START - 0.1)
	var step := 0.001
	var first := INF
	for i in 111:  # SHOW_START − 0.1 ～ ＋0.01，每 1ms 一幀
		var t := SHOW_START - 0.1 + (i + 1) * step
		var before := s.sfx.log.size()
		s.tick_at(t)
		if is_inf(first) and s.sfx.log.slice(before).any(func(e: Dictionary) -> bool: return (e["rel"] as String).begins_with("Sound/EnsoGame/End/")):
			first = t
	var want := SHOW_START - device * 0.5
	assert_between(first, want - 1e-9, want + step + 1e-9, "裝置延遲 %s 秒 → 在 %s 播（實得 %s；含 PitchShift 會是 %s）" % [device, want, first, want - pitch * 0.5])


func test_practice_cleared_plays_the_clear_sound() -> void:
	# 練習局過關（跳過一顆 → 王冠空白）→ clear
	var s := _loud(SKIP_ONE)
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 1.0)
	s.seek_to(2.0)
	s.clock.output_latency = 0.0
	var plays := _end_plays(s, s.start_time, 11.0 + 1.0)
	assert_eq(s.end_result(), &"clear", "前提")
	assert_eq(plays.map(func(p: Array) -> Array: return [p[1], p[2]]), [END_SE[&"clear"]])


func test_practice_failed_plays_no_end_sound() -> void:
	var s := _loud(SIMPLE)
	s.seek_to(0.0)  # 練習局、沒有輸入
	assert_eq(_end_plays(s, s.start_time, SONG_END + 0.05), [], "練習局沒過關不播（2026-11-15）")


func test_seek_during_the_show_stops_and_replays_the_end_sound() -> void:
	var s := _loud(SIMPLE)
	var spy := s.sfx as SpySfx
	s.replay = Replay.perfect(s.judge.playlist.course)
	assert_eq(_end_plays(s, s.start_time, SHOW_START + 1.0).size(), 1, "前提：演出中、曲終音播了")
	var before := spy.stops
	s.seek_to(1.0)
	assert_eq(spy.stops, before + 1, "seek → stop_all")
	assert_eq(_end_plays(s, s.start_time, SHOW_START + SHOW_LEN + 0.05).size(), 1, "再播到起點又播一次")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [END_SE[&"dfc"] + [true], END_SE[&"dfc"] + [true]], "整局共兩次")


func test_stop_pause_and_restart_stop_the_sounds() -> void:
	var s := _loud(SIMPLE)
	var spy := s.sfx as SpySfx
	var n := spy.stops
	s.pause()
	assert_eq(spy.stops, n + 1, "pause")
	s.stop()
	assert_eq(spy.stops, n + 2, "stop")
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(), _sound_skin()), OK)
	assert_gt(spy.stops, n + 2, "重開（start）")


func test_branch_switch_after_the_end_sound_stops_it_and_plays_again() -> void:
	# 練習局換線（request_path）把結果取消 → 正在響的曲終音停掉；播到新起點再播一次
	var s := _loud(BRANCH_SWITCH_LATE)
	var spy := s.sfx as SpySfx
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	assert_eq(_end_plays(s, s.start_time, 5.6).size(), 1, "前提：N 的曲終音")
	var before := spy.stops
	s.judge.request_path("M", 5.6)
	s.tick_at(5.62)
	assert_eq(spy.stops, before + 1, "結果取消 → 停")
	assert_eq(_end_plays(s, 5.62, 17.05).size(), 1, "新起點 17.0 再播一次")


func test_speed_change_at_combo_120_does_not_replay_voices() -> void:
	# 變速 → 畫面 reset、Judge 不動（連段還是 120）；reset 之後的第一次 poll 只建快照（既有行為）→ 不補播 50／100 的語音。
	# （「seek 進連段 120」不需要這條：Judge.seek 把落點之前記成跳過，seek 後連段一定從 0 起算，測不出快照有沒有擋）
	var s := _loud(_dense(8))  # 128 顆
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 7.45)
	assert_eq(s.judge.summary().combo, 120, "前提：連段 120")
	var heard := _sfx_log(s)
	assert_eq(heard.size(), 2, "前提：50、100 播過")
	s.set_speed(0.75)  # 變速：畫面 reset、Judge 不動（連段還是 120）
	_advance(s, 7.45, 7.6)
	assert_eq(s.judge.summary().combo, 122, "前提：變速後連段接著走")
	assert_eq(_sfx_log(s), heard, "變速 reset 時不補播")


## 數 audio() 讀了哪些檔（SkinLoader.audio 每個 rel 只讀一次就快取：要看的是「什麼時候第一次被要」）
class CountingSkin extends SkinLoader:
	var asked: Array[String] = []

	func audio(rel: String) -> AudioStream:
		asked.append(rel)
		return super(rel)


## 有音效檔的 CountingSkin（同 _sound_skin）
func _counting_skin() -> CountingSkin:
	var src := _sound_skin()
	return CountingSkin.new(src.root, "")


## BPM 240：七小節 16 分（112 顆，到得了 100）＋ 第 8 小節一顆氣球（7.0～7.75，3 下）→ 起點 9.25
func _dense_with_balloon() -> String:
	return _dense(7).replace("BPM:240\n", "BPM:240\nBALLOON:3\n").replace("#END", "7008,\n#END")


func _sfx_players(s: PlaySession) -> Array:
	return s.sfx.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer)


func test_silent_session_plays_and_loads_no_sound() -> void:
	# 桌面渲染工具走的路：silent 開局 → 連段語音、氣球、曲終都不播、不讀檔（皮膚裡檔都在也一樣）
	var skin := _counting_skin()
	var s := _loud(_dense_with_balloon(), skin, true)
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 9.25 + 1.0)
	assert_eq(s.end_result(), &"dfc", "前提：播到曲終")
	var rels := (s.sfx.log as Array).map(func(e: Dictionary) -> String: return e["rel"])
	assert_eq(rels, [VOICE % 50, VOICE % 100, BALLOON_SE, END_SE[&"dfc"][0]], "前提：該播的時刻都有走到 play()")
	assert_true(s.sfx.log.all(func(e: Dictionary) -> bool: return not e["ok"]), "silent：每一筆都沒播成")
	assert_eq(_sfx_players(s), [], "silent：沒建任何 player（沒預載、沒現載）")
	assert_eq(skin.asked, [] as Array[String], "silent：一個音檔都不讀（連咚咔也不讀）")


func test_start_preloads_the_sounds_and_play_reads_no_file() -> void:
	# 演奏中不讀檔：start() 之後要播的檔都已經有 player；之後播連段、氣球、曲終都不再跟皮膚要音檔
	var skin := _counting_skin()
	var s := _loud(_dense_with_balloon(), skin)
	var want := [VOICE % 50, VOICE % 100, BALLOON_SE]
	for r: StringName in END_SE:
		want.append(END_SE[r][0])
	var sfx_asked := skin.asked.filter(func(rel: String) -> bool: return not rel.begins_with("Sound/Taiko/0.Taiko/"))
	assert_eq(sfx_asked.size(), want.size(), "start() 時讀了這些（實得 %s）" % [sfx_asked])
	for rel: String in want:
		assert_has(sfx_asked, rel)
	assert_eq(_sfx_players(s).size(), want.size(), "每個檔一個 player，都在 start() 建好")
	var asked_at_start := skin.asked.size()
	s.replay = Replay.perfect(s.judge.playlist.course)
	_advance(s, s.start_time, 9.25 + 1.0)
	assert_eq(_sfx_log(s).map(func(e: Array) -> bool: return e[2]), [true, true, true, true], "前提：50、100、氣球、曲終都播了")
	assert_eq(skin.asked.size(), asked_at_start, "演奏中不再讀檔（實得多了 %s）" % [skin.asked.slice(asked_at_start)])
	assert_eq(_sfx_players(s).size(), want.size(), "演奏中不再建 player")


func test_start_skips_the_balloon_sound_without_balloons() -> void:
	var skin := _counting_skin()
	var s := _loud(_dense(7), skin)  # 沒有氣球
	assert_false(skin.asked.has(BALLOON_SE), "沒有氣球的譜不載氣球破裂音")
	assert_eq(_sfx_players(s).size(), 6, "四個曲終音＋50＋100")


# ---- 曲終演出與 seek／暫停----
## BPM 120、八小節各 4 顆（0.0～15.5，32 顆）→ 演出起點 17.0、曲子結束 18.5
const EIGHT_BARS := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n#END\n"
const EIGHT_SHOW := 17.0
const EIGHT_END := 18.5
## 共同六小節（24 顆，0.0～11.5），第 6 小節（12.0）起分岐、條件達不到（留在 N）：N 一顆（12.0）、M 4 顆（12.0～13.5）。
## 曲子結束＝最長的 M 13.5＋3.0＝16.5
const LATE_BRANCH := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n#BRANCHSTART p,101,101\n#N\n1,\n#E\n1,\n#M\n1111,\n#BRANCHEND\n#END\n"


func test_auto_seek_to_late_bars_before_the_show_plays_nothing() -> void:
	# A：AUTO 開著、開演前把進度條拖到後段 → 跳過的 24 顆不進魂槽、沒過關。
	# 有跳過音符的局算練習局 → 不播失敗、沒有曲終音、照曲子結束收（原本是失敗演出＋Failed.ogg）
	var s := _loud(EIGHT_BARS)
	s.set_auto(true)  # 曲子資料夾沒有腳本 → 全良
	s.clock.output_latency = 0.0
	s.seek_to(12.5)
	watch_signals(s)
	_advance(s, s.start_time, EIGHT_END - 0.05)
	assert_signal_emit_count(s, "finished", 0)
	_advance(s, EIGHT_END - 0.05, EIGHT_END + 0.05)
	var sum := s.judge.summary()
	assert_eq([sum.good, sum.cleared], [8, false], "前提：只打到落點之後的 8 顆、沒過關（gauge %s）" % sum.gauge)
	assert_eq(s.end_result(), &"", "跳過音符的局沒過關 → 不播失敗")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [], "沒有曲終音")
	assert_signal_emit_count(s, "finished", 1, "照曲子結束 18.5 收")


func test_auto_seek_to_early_bars_still_plays_clear() -> void:
	# A：跳過的少、魂槽仍達標 → 照播過關（跳過音符 → 王冠空白 → clear）
	var s := _silent_session(EIGHT_BARS)
	s.set_auto(true)
	s.seek_to(2.5)
	_advance(s, s.start_time, EIGHT_SHOW + 1.0)
	var sum := s.judge.summary()
	assert_eq([sum.good, sum.cleared, sum.crown], [28, true, ""], "前提：跳過第 0 小節、仍過關（gauge %s）" % sum.gauge)
	assert_eq(s.end_result(), &"clear")


func test_auto_seek_to_the_end_during_the_show_plays_nothing() -> void:
	# A：AUTO 全良演出中把進度條拖到 100% → 重查時魂槽是殘缺的；原本翻成 &"fail"
	var s := _silent_session(EIGHT_BARS)
	s.set_auto(true)
	watch_signals(s)
	_advance(s, s.start_time, EIGHT_SHOW + 1.0)
	assert_eq(s.end_result(), &"dfc", "前提：演出中")
	s.seek_to(s.time_at(1.0))
	_advance(s, s.start_time, EIGHT_END + 0.05)
	assert_false(s.judge.summary().cleared, "前提：落點之後的音符不夠過關")
	assert_eq(s.end_result(), &"", "不是 &\"fail\"")
	assert_signal_emit_count(s, "finished", 1, "照曲子結束收")


func test_full_branch_run_without_seek_still_fails() -> void:
	# A 不誤傷正常的分岐局：完整打（不 seek、不暫停）換到 M 之後不打 → 沒過關 → 照播失敗
	var s := _replaying(BRANCH_TO_M)
	_advance(s, s.start_time, 4.5)
	assert_eq(s.judge.playlist.path_at(4.0), "M", "前提：換到 M")
	s.replay = null
	_advance(s, 4.5, 9.0 + 1.0)  # M 最後一顆 7.5 → 起點 9.0
	assert_false(s.judge.practice, "前提：不是練習局")
	assert_false(s.judge.summary().cleared, "前提：沒過關")
	assert_false(s._skipped_notes, "換線不算跳過音符")
	assert_eq(s.end_result(), &"fail")


func test_auto_perfect_branch_run_plays_dfc() -> void:
	var s := _silent_session(BRANCH_TO_M)
	s.set_auto(true)
	_advance(s, s.start_time, 9.0 + 1.0)
	assert_eq(s.judge.playlist.path_at(4.0), "M", "前提：全良換到 M")
	assert_false(s._skipped_notes, "換線不算跳過音符")
	assert_eq(s.end_result(), &"dfc")


func test_auto_seek_then_branch_switch_still_plays_nothing() -> void:
	# A：跳段之後再換線（路線重建、音符陣列換掉）→ 仍記得這一局跳過了音符
	var s := _silent_session(LATE_BRANCH)
	s.set_auto(true)
	s.seek_to(10.5)  # 落點 10.0：共同段的 20 顆跳過
	_advance(s, s.start_time, 10.6)
	s.judge.request_path("M", 10.6)  # 下一小節（12.0）起走 M
	watch_signals(s)
	_advance(s, 10.6, 16.5 + 0.05)
	assert_eq(s.judge.playlist.path_at(12.0), "M", "前提：換到 M")
	var sum := s.judge.summary()
	assert_eq([sum.good, sum.cleared], [8, false], "前提：只打到 8 顆、沒過關（gauge %s）" % sum.gauge)
	assert_eq(s.end_result(), &"")
	assert_signal_emit_count(s, "finished", 1, "照曲子結束 16.5 收")


func test_auto_seek_back_to_the_top_counts_as_a_full_run() -> void:
	# A：跳段之後再拖回開頭（沒有跳過的音符）→ 照完整那一局的結果：全良 dfc；AUTO 沒輸入 → fail（AUTO 不算練習局）
	for perfect: bool in [true, false]:
		var s := _silent_session(EIGHT_BARS)
		s.set_auto(true)
		s.seek_to(12.5)
		_advance(s, s.start_time, 13.0)
		s.seek_to(0.0)
		if not perfect:
			s.replay = null
		_advance(s, s.start_time, EIGHT_SHOW + 1.0)
		assert_eq(s.end_result(), &"dfc" if perfect else &"fail", "全良 %s" % perfect)


func test_restart_clears_the_skipped_notes_flag() -> void:
	var s := _silent_session(EIGHT_BARS)
	s.seek_to(12.5)
	assert_true(s._skipped_notes, "前提：跳過了音符")
	assert_eq(s.start(TjaParser.parse(EIGHT_BARS), "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_false(s._skipped_notes, "重開是新的一局")


## 真實時鐘停在 tick_at 推到的譜面時間 t，再 pause()（pause 讀的是 clock.time(現在)）。回傳暫停前畫面上演出的年齡 τ。
## 同一個 u start 再 stop：時鐘不跑 → 暫停點剛好是 t，跟兩次取 ticks 之間被排程延遲多久無關
func _pause_at_show_time(s: PlaySession, t: float, show_start: float) -> float:
	var u := Time.get_ticks_usec()
	s.clock.start(t, u)
	s.clock.stop(u)
	var tau := s.view._clock.age_of(show_start)
	s.pause()
	assert_almost_eq(s._pause_at, t, 1e-6, "前提：暫停點＝推到的譜面時間")
	return tau


func test_pause_in_show_resumes_where_it_paused() -> void:
	# B：演出已開始後的暫停→繼續，從暫停處接著播、不 seek（原本演出消失、finished 帶出 good=4／沒過關）
	var s := _replaying(EIGHT_BARS)
	watch_signals(s)
	_advance(s, s.start_time, EIGHT_SHOW + 2.0)
	assert_eq(s.end_result(), &"dfc", "前提：完整打全良、演出中")
	var tau := _pause_at_show_time(s, EIGHT_SHOW + 2.0, EIGHT_SHOW)
	assert_almost_eq(tau, 2.0, 1e-6, "前提：演出第 2 秒")
	s.clock.stop(Time.get_ticks_usec() - 5000000)  # 當作暫停了 5 秒
	s.resume()
	assert_false(s.paused)
	var u := Time.get_ticks_usec()
	# 跟真實時鐘比的絕對值容差 0.1（要分的是暫停的 5 秒算不算）；時鐘在不在跑用差值（不靠排程延遲 < 10ms）
	assert_almost_eq(s.clock.time(u), EIGHT_SHOW + 2.0, 0.1, "時鐘從暫停處接著跑，暫停的 5 秒不算")
	assert_almost_eq(s.clock.time(u + 1000000) - s.clock.time(u), 1.0, 1e-6, "繼續之後時鐘真的在跑（不是停在暫停點）")
	s.tick(u)
	assert_almost_eq(s.view._clock.age_of(EIGHT_SHOW), tau, 0.1, "演出的年齡 τ 前後連續")
	assert_eq(s.end_result(), &"dfc", "結果保持")
	assert_eq(s.view._ctx.end_result, &"dfc", "畫面的結果保持")
	assert_true(s.judge.practice, "照 pause() 既有行為標成練習（不影響已查到的結果）")
	_advance(s, s.view.now, EIGHT_END + 0.05)
	assert_signal_emit_count(s, "finished", 0, "不在曲子結束收")
	_advance(s, EIGHT_END + 0.05, EIGHT_SHOW + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "照原訂的演出結束發一次")
	var got: Array = get_signal_parameters(s, "finished")
	if got != null and got.size() == 1:
		var sum: Judge.Summary = got[0]
		assert_eq([sum.good, sum.cleared, sum.crown], [32, true, "perfect"], "summary 是完整那一局的")


func test_auto_pause_in_show_keeps_dfc_and_its_sound() -> void:
	# B：AUTO 全良、演出中暫停→繼續 → 仍是 dfc、不播 Failed.ogg、曲終音不重播（原本翻成失敗）
	var s := _loud(EIGHT_BARS)
	s.set_auto(true)
	s.clock.output_latency = 0.0
	assert_eq(_end_plays(s, s.start_time, EIGHT_SHOW + 2.0).size(), 1, "前提：dfc 的曲終音播了")
	_pause_at_show_time(s, EIGHT_SHOW + 2.0, EIGHT_SHOW)
	s.resume()
	assert_eq(_end_plays(s, EIGHT_SHOW + 2.0, EIGHT_SHOW + SHOW_LEN + 0.05), [], "繼續之後不再播曲終音")
	assert_eq(s.end_result(), &"dfc")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [END_SE[&"dfc"] + [true]], "整局只有一次 dfc，沒有 Failed.ogg")


func test_pause_in_show_restarts_the_music_where_it_paused() -> void:
	# B：樂曲從暫停處接著放（tick() 照原本的方式起播）；暫停處超過音檔長度就不放
	for wav_sec: float in [10.0, 3.0]:
		var dir := _song_dir("")
		WavFixture.write(dir.path_join("song.wav"), int(44100 * wav_sec))
		var s := FakeAudioSession.new()
		s.latency = 0.0  # 輸出延遲與 since_mix 固定 0：不吃這台機器的值
		add_child_autofree(s)
		var chart := TjaParser.parse(SIMPLE)
		assert_eq(s.start(chart, "oni", dir, SkinLoader.new("/nonexistent-skin")), OK)
		s.replay = Replay.perfect(chart.courses["oni"])
		_advance(s, s.start_time, SHOW_START + 1.0)
		assert_eq(s.end_result(), &"dfc", "前提：演出中（音檔 %s 秒）" % wav_sec)
		_pause_at_show_time(s, SHOW_START + 1.0, SHOW_START)
		s.resume()
		s.tick(Time.get_ticks_usec())
		if wav_sec > SHOW_START + 1.0:
			assert_true(s.music.playing, "暫停處 6.0 秒在音檔內 → 接著放")
			assert_almost_eq(s.music_start_pos, SHOW_START + 1.0, 0.1, "從暫停處（音訊 6.0 秒）放，不是從預備小節")
		else:
			assert_false(s.music.playing, "暫停處 6.0 秒超過 3 秒的音檔 → 不放")


func test_pause_in_show_does_not_play_past_the_end_after_lead() -> void:
	# 演出中暫停→繼續：tick() 從暫停處＋lead 開播 → 「超過音檔長度就不放」也要算上 lead
	for wav_sec: float in [SHOW_START + 1.05, SHOW_START + 1.25]:
		var dir := _song_dir("")
		WavFixture.write(dir.path_join("song.wav"), int(44100 * wav_sec))
		var s := FakeAudioSession.new()
		add_child_autofree(s)
		var chart := TjaParser.parse(SIMPLE)
		assert_eq(s.start(chart, "oni", dir, SkinLoader.new("/nonexistent-skin")), OK)
		s.replay = Replay.perfect(chart.courses["oni"])
		_advance(s, s.start_time, SHOW_START + 1.0)
		assert_eq(s.end_result(), &"dfc", "前提：演出中（音檔 %s 秒）" % wav_sec)
		_pause_at_show_time(s, SHOW_START + 1.0, SHOW_START)
		s.music_start_pos = -1.0  # 哨兵：只有真的呼叫 play() 才會改它
		s.resume()
		s.tick(Time.get_ticks_usec())
		if wav_sec > SHOW_START + 1.0 + 0.13:
			assert_true(s.music.playing, "暫停處＋lead＝6.13 秒在 %s 秒的音檔內 → 接著放" % wav_sec)
			assert_almost_eq(s.music_start_pos, SHOW_START + 1.0 + 0.13, 0.1, "從暫停處＋lead 放")
		else:
			assert_eq(s.music_start_pos, -1.0, "暫停處＋lead＝6.13 秒超過 %s 秒的音檔 → 沒有呼叫 play()" % wav_sec)
			assert_true(s.music_started, "視為已開播")


## seek 落點＋lead 落在音檔最後 lead 秒內：不 play() 到超過長度的位置（Ogg／MP3 超過長度的 seek 可能繞回曲頭），
## 視為已開播、時鐘照常走。先量 seek_to(2.0) 的起點在音訊幾秒，再用「起點＋0.05 秒」長的音檔重來
func test_seek_near_the_end_does_not_play_past_it() -> void:
	var probe := _fake_session(SIMPLE)
	probe.seek_to(2.0)
	var ap := probe.clock.audio_pos(probe.start_time)
	var s := _fake_session(SIMPLE, 1.0, ap + 0.05)
	assert_almost_eq(s.music.stream.get_length(), ap + 0.05, 0.001, "前提：音檔長度")
	s.seek_to(2.0)
	assert_almost_eq(s.start_time, probe.start_time, 1e-9, "前提：同一個落點")
	s.music_start_pos = -1.0  # 哨兵：只有真的呼叫 play() 才會改它
	_assert_smooth(_fake_frames(s, s.start_time + 0.5), 1.0, "seek 到音檔尾")
	assert_true(s.music_started, "視為已開播（不再每幀嘗試）")
	assert_eq(s.music_start_pos, -1.0, "play 位置 %.3f 超過音檔長度 %.3f → 沒有呼叫 play()" % [ap + 0.13, ap + 0.05])
	assert_eq(s.play_usec, -1, "沒有開播 → 不 sync")


## 長度未知的串流（get_length()＝0）不擋：照常開播
func test_unknown_length_stream_still_plays() -> void:
	var s := _fake_session(SIMPLE)
	s.music.stream = AudioStreamGenerator.new()
	assert_eq(s.music.stream.get_length(), 0.0, "前提：長度未知")
	s.music_start_pos = -1.0  # 哨兵
	_fake_frames(s, 0.1)
	assert_true(s.music_started)
	assert_almost_eq(s.music_start_pos, s.clock.audio_pos(s.play_t) + 0.13, 1e-6, "有呼叫 play()，位置＝時鐘對應的音訊位置＋lead")


func test_pause_after_finished_does_nothing() -> void:
	# B：finished 之後（停在全黑）按暫停→繼續：no-op，不 seek、不再發第二次 finished
	var s := _replaying(SIMPLE)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + SHOW_LEN + 0.05)
	assert_signal_emit_count(s, "finished", 1, "前提：已結束")
	var start := s.start_time
	s.pause()
	assert_false(s.paused, "按了沒反應")
	assert_true(s.hud.drum_enabled, "鼓面不變")
	s.resume()
	assert_eq(s.start_time, start, "沒有 seek")
	assert_false(s.is_processing(), "沒有重新跑起來")
	_advance(s, s.start_time, SHOW_START + SHOW_LEN + 1.0)
	assert_signal_emit_count(s, "finished", 1, "finished 只有一筆")


func test_pause_after_a_practice_fail_resumes_without_seek() -> void:
	# （翻掉 B 的「練習局沒過關照舊 seek」）：查到 &""（練習局沒過關）之後暫停→繼續也不 seek。
	# 原本 seek 回暫停點所在小節（2.0）→ 前 4 顆記成跳過，finished 帶出殘缺的成績（不可 4）
	var s := _silent_session()
	s.seek_to(0.0)
	_advance(s, s.start_time, SHOW_START + 0.5)
	assert_true(s._show_checked and s.end_result() == &"", "前提：查過、沒有演出")
	assert_false(s._skipped_notes, "前提：seek 到 0.0 沒跳過音符")
	_pause_at_show_time(s, SHOW_START + 0.5, SHOW_START)
	s.resume()
	assert_almost_eq(s.start_time, SHOW_START + 0.5, 1e-6, "從暫停處接著播，不退回預備小節")
	watch_signals(s)
	_advance(s, SHOW_START + 0.5, SONG_END + 0.05)
	assert_signal_emit_count(s, "finished", 1, "照曲子結束收")
	var got: Array = get_signal_parameters(s, "finished")
	if got != null and got.size() == 1:
		var sum: Judge.Summary = got[0]
		assert_eq([sum.good, sum.ok, sum.bad], [0, 0, 8], "summary 是完整那一局的（8 顆都是不可，沒有跳過）")
	assert_false(s.judge.playlist.notes.any(func(n: TjaChart.Note) -> bool: return s.judge.result_of(n) == Judge.Res.SKIPPED), "沒有 SKIPPED")


func test_pause_after_the_last_note_resumes_without_seek() -> void:
	# 最後一顆（15.5）的不可窗之後、起點（17.0）之前暫停→繼續 → 還沒查結果也不 seek：
	# 照常在起點查到 dfc、曲終音一次、finished 一次且是完整那一局的成績（原本 seek 回 14.0 → 跳過 28 顆、沒有演出）
	var s := _loud(EIGHT_BARS)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	_advance(s, s.start_time, 16.0)
	assert_eq(s.end_result(), &"", "前提：還沒到起點")
	_pause_at_show_time(s, 16.0, EIGHT_SHOW)
	s.resume()
	assert_almost_eq(s.start_time, 16.0, 1e-6, "從暫停處接著播，不退回預備小節")
	watch_signals(s)
	var plays := _end_plays(s, 16.0, EIGHT_SHOW + SHOW_LEN + 0.05)
	assert_eq(s.end_result(), &"dfc", "照常在起點查到")
	assert_eq(plays.map(func(p: Array) -> Array: return [p[1], p[2]]), [END_SE[&"dfc"]], "曲終音一次")
	assert_signal_emit_count(s, "finished", 1, "演出播完發一次")
	var got: Array = get_signal_parameters(s, "finished")
	if got != null and got.size() == 1:
		var sum: Judge.Summary = got[0]
		assert_eq([sum.good, sum.cleared, sum.crown], [32, true, "perfect"], "summary 完整")


func test_pause_inside_the_last_bad_window_still_seeks() -> void:
	# 邊界：暫停點還在最後一顆（3.5）的不可窗（Oni 0.108）之內 → 還可能判到 → 照舊 seek；窗外 → 不 seek
	for c: Array in [[3.5 + 0.108 - 0.01, true], [3.5 + 0.108 + 0.01, false]]:
		var s := _replaying(SIMPLE)
		_advance(s, s.start_time, c[0])
		_pause_at_show_time(s, c[0], SHOW_START)
		s.resume()
		if c[1]:
			assert_lt(s.start_time, 3.5, "窗內 %s：退回預備小節（實得 %s）" % [c[0], s.start_time])
		else:
			assert_almost_eq(s.start_time, c[0], 1e-6, "窗外 %s：從暫停處接著播" % c[0])


# ---- A-B 的 B 落在演出起點之後、結束後變速----

## 從現在的畫面時間起每 1/60 秒推 n 幀，A-B 跳回（畫面時間往回）時接著從跳回的地方推。回傳跳回幾次
func _run_frames(s: PlaySession, n: int) -> int:
	var jumps := 0
	var t := s.view.now
	for i in n:
		t += 1.0 / 60.0
		s.tick_at(t)
		if s.view.now < t:
			t = s.view.now
			jumps += 1
	return jumps


func test_ab_loop_past_the_show_start_plays_no_end_sound() -> void:
	# SIMPLE_TRAILING 起點 5.0、B 夾到曲子結束 6.5 再對齊小節 → 6.0。A-B 循環中到不了曲終 → 不查、不播
	var s := _loud(SIMPLE_TRAILING)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	s.set_a(0.5)
	s.set_b(6.4)
	assert_eq([s.loop_a, s.loop_b], [0.0, 6.0], "前提：A 0、B 6.0（在起點 5.0 之後）")
	var jumps := _run_frames(s, 30 * 60)
	assert_gte(jumps, 3, "前提：30 秒內跳回好幾次")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [], "循環中沒有曲終音")
	assert_eq(s.view._ctx.end_result, &"", "也沒有演出")


func test_ab_cleared_after_the_show_start_ends_without_show() -> void:
	# 邊界：A-B 在譜面時間已過演出起點之後才取消 → 這一局當 &""（不從中途冒出演出、不播曲終音），照曲子結束收
	var s := _loud(SIMPLE_TRAILING)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	s.set_a(0.5)
	s.set_b(6.4)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + 0.5)
	s.clear_ab()
	_advance(s, SHOW_START + 0.5, SONG_END + 0.05)
	assert_true(s.judge.summary().cleared, "前提：全良過關")
	assert_eq(s.end_result(), &"")
	assert_eq(_sfx_log(s, "Sound/EnsoGame/End/"), [], "沒有曲終音")
	assert_signal_emit_count(s, "finished", 1, "照曲子結束 6.5 收")


func test_ab_cleared_before_the_show_start_checks_as_usual() -> void:
	# 邊界：A-B 在起點之前取消 → 照常查（練習局過關照播）
	var s := _loud(SIMPLE_TRAILING)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	s.set_a(0.5)
	s.set_b(6.4)
	_advance(s, s.start_time, SHOW_START - 0.5)
	s.clear_ab()
	var plays := _end_plays(s, SHOW_START - 0.5, SHOW_START + 1.0)
	assert_eq(s.end_result(), &"dfc")
	assert_eq(plays.map(func(p: Array) -> Array: return [p[1], p[2]]), [END_SE[&"dfc"]], "曲終音一次")


func test_only_a_set_still_checks_the_show() -> void:
	# 邊界：只設了 A（沒有 B）不是循環 → 播到底照常查、照常播曲終音
	var s := _loud(SIMPLE_TRAILING)
	s.replay = Replay.perfect(s.judge.playlist.course)
	s.clock.output_latency = 0.0
	s.set_a(0.5)
	var plays := _end_plays(s, s.start_time, SHOW_START + 1.0)
	assert_eq(s.end_result(), &"dfc")
	assert_eq(plays.map(func(p: Array) -> Array: return [p[1], p[2]]), [END_SE[&"dfc"]], "曲終音一次")


## END 層（曲終演出）目前配到的清單
func _end_items(s: PlaySession) -> Array:
	var out := []
	for n: Node2D in s.view._runs[EnsoView.Layer.END]:
		out.append_array(s.view._run_items[n])
	return out


func test_speed_change_after_finished_keeps_the_black_screen() -> void:
	# 0.5x 播完停在全黑，按速度鈕繞回 1.0 → 畫面不變（不重推：τ 會照新速度重算成演出中途）
	var s := _replaying(SIMPLE)
	s.set_speed(0.5)
	watch_signals(s)
	_advance(s, s.start_time, SHOW_START + SHOW_LEN * 0.5 + 0.05)
	assert_signal_emit_count(s, "finished", 1, "前提：已結束")
	var before := _end_items(s)
	assert_eq(before, [{"rect": Rect2(0, 0, 1920, 1080), "color": Color(0, 0, 0, 1)}], "前提：全黑")
	s.cycle_speed()  # 0.45 < 0.5 → 繞回 1.0
	assert_almost_eq(s.speed, 1.0, 1e-6, "前提：速度換了")
	assert_eq(_end_items(s), before, "畫面不變")


func test_restart_does_not_pile_up_sfx_players() -> void:
	# 同一個 PlaySession 重開，上一局的 player 要丟掉（Sfx.setup 的 remove_child／queue_free）
	var s := _loud(SIMPLE)
	var n := s.sfx.get_child_count()
	assert_eq(n, 4, "前提：四個曲終音都預載了")
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(), _sound_skin()), OK)
	assert_eq(s.sfx.get_child_count(), n, "重開後 player 數不變")


# ---- 局的種類與 run_ended----
## 種類在查曲終結果的那一刻定（之後按 AUTO、暫停都不改）；run_ended 一局一次、緊接在第一次 finished 之後。
## 期望值照抄（&"formal"／&"auto"／&"practice"），不 import 被測檔的常數

## 短的公開譜（無分岐）
const RUN_FIXTURE := "res://test/fixtures/tja/plain.tja"


## finished 與 run_ended 依發生順序記下來：["finished", 分數] 或 ["run_ended", 種類, 結果, 分數]
func _log_runs(s: PlaySession) -> Array:
	var events := []
	s.finished.connect(func(sum: Judge.Summary) -> void: events.append(["finished", sum.score]))
	s.run_ended.connect(func(kind: StringName, result: StringName, sum: Judge.Summary) -> void:
		events.append(["run_ended", kind, result, sum.score]))
	return events


func _runs(events: Array) -> Array:
	return events.filter(func(e: Array) -> bool: return e[0] == "run_ended")


## 從 from 推到這一局 finished（_finished 變 true）為止
func _play_out(s: PlaySession, from: float, step := 1.0 / 60.0) -> void:
	var t := from
	var limit := s.duration() + 30.0
	while not s._finished and t < limit:
		t += step
		s.tick_at(t)
	assert_true(s._finished, "前提：推到 finished")


## 從 from 推到查到曲終結果（end_result() 非空）那一幀；回傳那一幀的譜面時間
func _play_to_result(s: PlaySession, from: float) -> float:
	var t := from
	while s.end_result() == &"" and t < s.duration():
		t += 1.0 / 60.0
		s.tick_at(t)
	assert_ne(s.end_result(), &"", "前提：查到結果")
	return t


## silent 開局；auto 在 start() 之前設（同 play_main 的 auto 設定）
func _run_session(tja: String, auto_first := false) -> PlaySession:
	return _session_from_chart(TjaParser.parse(tja), auto_first)


func _fixture_session(auto_first := false) -> PlaySession:
	return _session_from_chart(TjaParser.load_file(RUN_FIXTURE), auto_first)


func _session_from_chart(chart: TjaChart, auto_first: bool) -> PlaySession:
	assert_eq(chart.error, "")
	var s := PlaySession.new()
	add_child_autofree(s)
	s.auto = auto_first
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	return s


func test_run_ended_formal_perfect_run() -> void:
	# 全良重播（同桌面渲染工具：直接設 replay、auto 維持 false）→ 正式局
	var s := _fixture_session()
	s.replay = Replay.perfect(s.judge.playlist.course)
	assert_eq(s.run_kind(), &"practice", "還沒查到結果是 practice")
	var events := _log_runs(s)
	_play_out(s, s.start_time, 0.1)
	var score := s.judge.summary().score
	assert_gt(score, 0, "前提：有分數")
	assert_eq(events, [["finished", score], ["run_ended", &"formal", &"dfc", score]], "finished 之後緊接一次 run_ended，分數同一刻")
	assert_eq(s.run_kind(), &"formal")


func test_run_ended_auto_run() -> void:
	var s := _fixture_session(true)
	var events := _log_runs(s)
	_play_out(s, s.start_time, 0.1)
	assert_eq(_runs(events), [["run_ended", &"auto", &"dfc", s.judge.summary().score]])


func test_run_ended_zero_input_run_is_formal_fail() -> void:
	var s := _fixture_session()
	var events := _log_runs(s)
	_play_out(s, s.start_time, 0.1)
	assert_eq(_runs(events), [["run_ended", &"formal", &"fail", s.judge.summary().score]])


func test_run_ended_after_seek_is_practice() -> void:
	# SKIP_ONE：seek_to(2.0) 跳過第一顆（test_practice_cleared_session_plays_clear）
	for auto_first: bool in [false, true]:
		var s := _run_session(SKIP_ONE, auto_first)
		if not auto_first:
			s.replay = Replay.perfect(s.judge.playlist.course)
		var events := _log_runs(s)
		_advance(s, s.start_time, 1.0)
		s.seek_to(2.0)
		assert_true(s._skipped_notes, "前提：跳過了音符")
		_play_out(s, s.start_time)
		assert_eq(_runs(events), [["run_ended", &"practice", &"clear", s.judge.summary().score]], "auto=%s：seek 跳過音符 → practice" % auto_first)


func test_run_ended_after_pause_before_last_note_is_practice() -> void:
	var s := _replaying(SIMPLE)
	var events := _log_runs(s)
	_advance(s, s.start_time, 1.0)
	_pause_at_show_time(s, 1.0, SHOW_START)
	s.resume()
	_play_out(s, s.start_time)
	var runs := _runs(events)
	assert_eq(runs.size(), 1)
	assert_eq(runs[0][1], &"practice", "最後一顆之前暫停→繼續 → practice")


func test_run_ended_after_ab_loop_past_the_show_start_is_practice() -> void:
	# A-B 循環中播過起點 → 不查、不定種類；之後 clear_ab() 播到尾仍是預設的 practice。
	# auto 開局那一輪才分得出「在 A-B 提早 return 之前就定了種類」（judge.practice 被 A-B 設成 true，非 auto 怎麼算都是 practice）
	for auto_first: bool in [false, true]:
		var s := _run_session(SIMPLE_TRAILING, auto_first)
		if not auto_first:
			s.replay = Replay.perfect(s.judge.playlist.course)
		s.set_a(0.5)
		s.set_b(6.4)
		var events := _log_runs(s)
		_advance(s, s.start_time, SHOW_START + 0.5)
		assert_eq(s._finished, false, "前提：還沒結束")
		s.clear_ab()
		_play_out(s, SHOW_START + 0.5)
		assert_eq(_runs(events), [["run_ended", &"practice", &"", s.judge.summary().score]], "auto=%s" % auto_first)


func test_run_kind_is_snapshotted_when_the_result_is_known() -> void:
	# 查到結果之後、finished 之前按 AUTO（set_auto 會掛腳本並設 judge.practice）或暫停→繼續，種類不變
	var cases := [
		[false, "auto_on", &"formal"],
		[true, "auto_off", &"auto"],
		[false, "pause", &"formal"],
		[true, "pause", &"auto"],
	]
	for c: Array in cases:
		var s := _run_session(SIMPLE, c[0])
		if not c[0]:
			s.replay = Replay.perfect(s.judge.playlist.course)
		var events := _log_runs(s)
		var t := _play_to_result(s, s.start_time)
		assert_eq(events, [], "前提：finished 之前（%s）" % [c])
		assert_eq(s.run_kind(), c[2], "前提：查到的那一刻（%s）" % [c])
		match c[1]:
			"auto_on": s.set_auto(true)
			"auto_off": s.set_auto(false)
			"pause":
				_pause_at_show_time(s, t, SHOW_START)
				s.resume()
				assert_almost_eq(s.start_time, t, 1e-6, "前提：從暫停處接著播（不 seek）")
		assert_eq(s.run_kind(), c[2], "動作之後立刻（%s）" % [c])
		_play_out(s, t)
		assert_eq(_runs(events), [["run_ended", c[2], &"dfc", s.judge.summary().score]], "%s" % [c])


func test_seek_resets_run_kind() -> void:
	var s := _replaying(SIMPLE)
	_play_to_result(s, s.start_time)
	assert_eq(s.run_kind(), &"formal", "前提")
	s.seek_to(1.0)
	assert_eq(s.run_kind(), &"practice", "seek 取消已查的結果 → 種類清回 practice")


func test_run_ended_once_per_run_even_if_finished_twice() -> void:
	# finished 之後 seek 回去再播到尾 → finished 第二次、run_ended 仍一次；start() 重開 → 照常再發
	var chart := TjaParser.parse(SIMPLE)
	var s := _replaying(SIMPLE)
	var events := _log_runs(s)
	_play_out(s, s.start_time)
	s.seek_to(0.0)
	_play_out(s, s.start_time)
	assert_eq(events.map(func(e: Array) -> String: return e[0]), ["finished", "run_ended", "finished"], "seek 不重發 run_ended")
	assert_eq(s.start(chart, "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.perfect(chart.courses["oni"])  # start() 清掉 replay
	_play_out(s, s.start_time)
	assert_eq(events.map(func(e: Array) -> String: return e[0]), ["finished", "run_ended", "finished", "finished", "run_ended"], "重開的下一局照常發")
	assert_eq(_runs(events).slice(-1), [["run_ended", &"formal", &"dfc", s.judge.summary().score]], "第二局的 run_ended")


func test_run_never_checked_is_practice() -> void:
	# 目前路線沒有音符（起點是 INF）→ 從來不查 → 預設 practice、結果空
	var s := _silent_session(EMPTY_N)
	var events := _log_runs(s)
	_play_out(s, s.start_time)
	assert_eq(_runs(events), [["run_ended", &"practice", &"", s.judge.summary().score]])


func test_set_input_enabled_turns_off_session_and_hud_input() -> void:
	var s := _silent_session()
	assert_true(s.is_processing_unhandled_input() and s.hud.is_processing_unhandled_input() and s.hud.visible, "前提：開局都開著")
	s.set_input_enabled(false)
	assert_eq([s.is_processing_unhandled_input(), s.hud.is_processing_unhandled_input(), s.hud.visible], [false, false, false])
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_eq([s.is_processing_unhandled_input(), s.hud.is_processing_unhandled_input(), s.hud.visible], [true, true, true], "start() 一律設回開")


## run_ended 之後演奏畫面已放掉（PlayMain.release_play_view → view＝null）。seek_to() 會把 process 開回來，
## 之後的 tick_at()／press_at() 不能再碰 view（SCRIPT ERROR 會讓 GUT 判失敗），也不能把曲終結算重做一次
func test_tick_and_press_after_view_released_do_nothing() -> void:
	var s := _fixture_session()
	s.replay = Replay.perfect(s.judge.playlist.course)
	var events := _log_runs(s)
	_play_out(s, s.start_time, 0.1)
	assert_eq(_runs(events).size(), 1, "前提：run_ended 發了一次")
	s.set_input_enabled(false)
	load("res://src/play/play_main.gd").release_play_view(s, SkinLoader.new("/nonexistent-skin"))
	assert_null(s.view, "前提：view 已放掉")
	s.seek_to(1.0)
	assert_true(s.is_processing(), "前提：seek_to 把 process 開回來了（這就是風險）")
	s.tick_at(2.0)
	s.tick_at(s.duration() + 30.0)  # seek_to 清了 _finished：沒有 guard 的話這裡會再發一次 run_ended
	assert_eq(s.press_at(0, false, 2.0), Judge.Hit.EMPTY, "view 放掉後 press_at 不判定")
	assert_eq(_runs(events).size(), 1, "run_ended 沒有再發")


## finished 的接收端同步重開（start()）：舊的一局的 run_ended 照發一次，新的一局跑完也要發（旗標不能被舊局在 handler 之後才設的 true 吃掉）
func test_run_ended_survives_restart_inside_finished_handler() -> void:
	var s := _run_session(SIMPLE, true)
	var events := _log_runs(s)
	var restarted := []
	s.finished.connect(func(_sum: Judge.Summary) -> void:
		if restarted.is_empty():
			restarted.append(true)
			assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", _song_dir(""), SkinLoader.new("/nonexistent-skin"), true), OK))
	var t := s.start_time
	while _runs(events).is_empty() and t < s.duration() + 30.0:
		t += 0.1
		s.tick_at(t)
	assert_eq(restarted.size(), 1, "前提：finished 的接收端重開了")
	assert_eq(_runs(events).size(), 1, "舊的一局的 run_ended 發了一次")
	_play_out(s, s.start_time, 0.1)
	assert_eq(_runs(events).size(), 2, "新的一局跑完也發")


func test_start_reads_audio_offset_into_clock() -> void:
	Settings.load_default().set_value("audio_offset_ms", 100)
	assert_almost_eq(_session().clock.user_offset, 0.1, 1e-9)


func test_start_clamps_and_ignores_bad_audio_offset() -> void:
	assert_almost_eq(_session().clock.user_offset, 0.0, 1e-9, "沒有設定檔")
	Settings.load_default().set_value("audio_offset_ms", 999)
	assert_almost_eq(_session().clock.user_offset, 0.2, 1e-9, "夾在 +200ms")
	Settings.load_default().set_value("audio_offset_ms", "abc")
	assert_almost_eq(_session().clock.user_offset, 0.0, 1e-9, "不是數字")
