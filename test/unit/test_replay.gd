extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_d-oni.json＝那一局（oni）的重播腳本，含校準過的 video_offset／judge_lag（expected.json 釘住）

# 重播腳本：讀檔、完美演奏、判定窗夾值、輸入區間、與 PlaySession 同一條輸入路徑

# BPM 120：一小節 2 秒。打擊音符 0–3（咚咚咔咔，0／0.5／1／1.5 秒）、4 黃條 2.0–3.5、5 氣球 4.0–5.5（3 下）、
# 6–9 大咚大咚大咔大咔（6／6.5／7／7.5 秒）
const TJA := "TITLE:t\nWAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:3\n#START\n1122,\n5008,\n7008,\n3344,\n#END\n"
const HIT_NOTES := 8
const HIT_IDX := [0, 1, 2, 3, 6, 7, 8, 9]  # TJA 裡打擊音符的 playlist 索引
const FIXTURE := "replay/chart_d-oni.json"

var _files: Array[String] = []


func after_each() -> void:
	for f in _files:
		DirAccess.remove_absolute(f)
	_files.clear()


func _course() -> TjaChart.Course:
	var chart := TjaParser.parse(TJA)
	assert_eq(chart.error, "")
	return chart.courses["oni"]


func _write(text: String) -> String:
	var path := OS.get_user_data_dir().path_join("test_replay_%d.json" % Time.get_ticks_usec())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	_files.append(path)
	return path


## notes 是 [{i, res, dt}]；hit_idx 裡沒列到的打擊音符補成 miss（validate 要求每顆都列），其餘欄位補齊
func _script(notes: Array, rolls: Array = [], note_count := 10, hit_idx: Array = HIT_IDX) -> String:
	var listed := notes.map(func(e: Dictionary) -> int: return int(e["i"]))
	var all := notes.duplicate()
	for i in hit_idx:
		if not i in listed:
			all.append({"i": i, "res": "miss"})
	return _raw(all, rolls, note_count)


## 原樣寫出，不補 miss
func _raw(notes: Array, rolls: Array = [], note_count := 10) -> String:
	return JSON.stringify({"chart": "t", "course": "oni", "video_offset": 0.0, "note_count": note_count,
		"notes": notes, "rolls": rolls, "sets": {"upper": 1, "lower": 2, "dancer": 3, "footer": 0}})


func _feed(j: Judge, r: Replay) -> void:
	for e in r.inputs_between(-INF, INF):
		j.hit(e["t"], e["kind"])
	j.update(1e9)


## 走 PlaySession（silent）＋tick_at 每 1/60 秒推到曲尾 → 跟觸控同一條 press_at 路徑
func _play(r: Replay) -> PlaySession:
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(TjaParser.parse(TJA), "oni", "/nonexistent-song", SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = r
	var t := s.start_time
	while t < 10.0:
		t += 1.0 / 60.0
		s.tick_at(t)
	return s


func test_perfect_covers_every_note() -> void:
	var c := _course()
	var j := Judge.new(c)
	_feed(j, Replay.perfect(c))
	var s := j.summary()
	assert_eq(s.good, HIT_NOTES, "完美演奏要全良")
	assert_eq(s.ok + s.bad, 0)
	assert_eq(s.max_combo, HIT_NOTES, "連段＝打擊音符數")
	assert_eq(j.roll_hits_of(j.playlist.notes[4]), 13, "黃條 1.5 秒每 1/16 拍（0.125s）一下，含頭尾 13 下")
	assert_gte(j.popped_at(j.playlist.notes[5]), 0.0, "氣球要打破")


func test_perfect_pops_balloon_without_count() -> void:
	# #BALLOON 數量不足 → balloon 0：全良腳本照 Rules.balloon_need 打 1 下，要打破
	var c: TjaChart.Course = TjaParser.parse("TITLE:t\nWAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1708,\n1,\n#END\n").courses["oni"]
	var j := Judge.new(c)
	var balloon := j.playlist.notes[1]
	assert_eq(balloon.balloon, 0, "前提")
	_feed(j, Replay.perfect(c))
	assert_eq(j.roll_hits_of(balloon), 1)
	assert_gte(j.popped_at(balloon), 0.0, "要打破")


func test_inputs_between_half_open() -> void:
	var r := Replay.perfect(_course())
	var all := r.inputs_between(-INF, INF)
	assert_gt(all.size(), HIT_NOTES)
	for k in range(1, all.size()):
		assert_true(all[k - 1]["t"] <= all[k]["t"], "依 t 排序")
	var edge: float = all[3]["t"]
	var head := r.inputs_between(-INF, edge)
	var tail := r.inputs_between(edge, INF)
	assert_eq(head.size(), 4, "邊界上的輸入屬於 (t0, t1] 的右端")
	assert_almost_eq(float(head[-1]["t"]), edge, 1e-9)
	assert_gt(float(tail[0]["t"]), edge, "也就不屬於下一個區間")
	# 用 1/60 秒的連續區間切完整首：不重複不遺漏
	var total := 0
	var t := -1.0
	while t < 10.0:
		total += r.inputs_between(t, t + 1.0 / 60.0).size()
		t += 1.0 / 60.0
	assert_eq(total, all.size())


func test_ok_is_judged_ok() -> void:
	# 腳本裡的 dt 可能在良窗內（一幀的誤差），重播時要夾到可窗裡，結果才會是可
	var notes := [{"i": 0, "res": "ok", "dt": 0.004}, {"i": 1, "res": "ok", "dt": -0.2},
		{"i": 2, "res": "ok", "dt": 0.0}, {"i": 3, "res": "good", "dt": 0.03}]
	var r := Replay.load_file(_write(_script(notes)))
	assert_not_null(r)
	var s := _play(r)
	var pl := s.judge.playlist
	assert_eq(s.judge.result_of(pl.notes[0]), Judge.Res.OK, "dt 0.004 → 夾到 +0.030")
	assert_eq(s.judge.result_of(pl.notes[1]), Judge.Res.OK, "dt −0.2 → 夾到 −0.070，不能變成不可")
	assert_eq(s.judge.result_of(pl.notes[2]), Judge.Res.OK, "dt 0 也要推出良窗")
	assert_eq(s.judge.result_of(pl.notes[3]), Judge.Res.GOOD, "良的 dt 0.03 → 夾到 0.020")


func test_ok_keeps_the_sign_of_dt() -> void:
	var r := Replay.load_file(_write(_script([{"i": 0, "res": "ok", "dt": -0.004}, {"i": 1, "res": "ok", "dt": 0.2}])))
	assert_eq(r.validate(Playlist.new(_course())), "")
	var all := r.inputs_between(-INF, INF)
	assert_almost_eq(float(all[0]["t"]), 0.0 - 0.030, 1e-6, "早的可留在早的那一側")
	assert_almost_eq(float(all[1]["t"]), 0.5 + 0.070, 1e-6)


func test_miss_sends_no_input() -> void:
	var notes := [{"i": 0, "res": "good", "dt": 0.0}, {"i": 1, "res": "miss"}, {"i": 2, "res": "good", "dt": 0.0}]
	var r := Replay.load_file(_write(_script(notes)))
	assert_eq(r.validate(Playlist.new(_course())), "")
	assert_eq(r.inputs_between(-INF, INF).size(), 2, "不打的音符不產生輸入")
	assert_eq(r.inputs_between(0.3, 0.7).size(), 0, "音符 1（0.5 秒）附近沒有輸入")
	var s := _play(r)
	assert_eq(s.judge.result_of(s.judge.playlist.notes[1]), Judge.Res.BAD, "沒打 → 過了窗口判不可")


func test_rolls_and_balloons_follow_the_script() -> void:
	var rolls := [{"i": 4, "hits": [2.1, 2.2, 2.3]}, {"i": 5, "hits": [4.1, 4.2]}]
	var r := Replay.load_file(_write(_script([], rolls)))
	var s := _play(r)
	var pl := s.judge.playlist
	assert_eq(s.judge.roll_hits_of(pl.notes[4]), 3)
	assert_eq(s.judge.roll_hits_of(pl.notes[5]), 2, "氣球 3 下只打 2 下")
	assert_lt(s.judge.popped_at(pl.notes[5]), 0.0, "沒打破")


func test_roll_hits_do_not_steal_a_nearby_note() -> void:
	# 32 分：黃條 0–1.25 秒，咚在 1.3125 秒。1.25 那一下若用咚，Judge.hit() 會先把那顆咚判成可
	var tja := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n50000000000000000000810000000000,\n#END\n"
	var chart := TjaParser.parse(tja)
	var c: TjaChart.Course = chart.courses["oni"]
	var r := Replay.load_file(_write(_script([{"i": 1, "res": "good", "dt": 0.0}], [{"i": 0, "hits": [0.5, 1.25]}], 2, [1])))
	var j := Judge.new(c)
	assert_eq(r.validate(j.playlist), "")
	_feed(j, r)
	assert_eq(j.result_of(j.playlist.notes[1]), Judge.Res.GOOD, "那顆咚要留給它自己的輸入")
	assert_eq(j.roll_hits_of(j.playlist.notes[0]), 2, "兩下都算連打")
	j = Judge.new(c)
	_feed(j, Replay.perfect(c))
	assert_eq(j.summary().good, 1, "完美演奏也一樣")


func test_validate_rejects_wrong_note_count() -> void:
	var pl := Playlist.new(_course())
	var r := Replay.load_file(_write(_script([], [], 11)))
	assert_ne(r.validate(pl), "", "note_count 跟譜面不合")
	r = Replay.load_file(_write(_script([{"i": 10, "res": "good", "dt": 0.0}])))
	assert_ne(r.validate(pl), "", "索引超出範圍")
	r = Replay.load_file(_write(_script([{"i": 4, "res": "good", "dt": 0.0}])))
	assert_ne(r.validate(pl), "", "notes 的 i 指到黃條")
	r = Replay.load_file(_write(_script([], [{"i": 0, "hits": [0.0]}])))
	assert_ne(r.validate(pl), "", "rolls 的 i 指到打擊音符")
	r = Replay.load_file(_write(_script([{"i": 0, "res": "good", "dt": 0.0}])))
	assert_eq(r.validate(pl), "")


func test_validate_requires_every_hit_note_once() -> void:
	var pl := Playlist.new(_course())
	var full := []
	for i in HIT_IDX:
		full.append({"i": i, "res": "good", "dt": 0.0})
	assert_eq(Replay.load_file(_write(_raw(full))).validate(pl), "")
	var missing := full.slice(0, -1)
	assert_string_contains(Replay.load_file(_write(_raw(missing))).validate(pl), "少了", "少列一顆不能默默當成沒打")
	var twice := full + [{"i": 0, "res": "ok", "dt": 0.05}]
	assert_string_contains(Replay.load_file(_write(_raw(twice))).validate(pl), "重複")


func test_load_rejects_non_integer_index() -> void:
	assert_null(Replay.load_file(_write(_script([{"i": 0.5, "res": "good", "dt": 0.0}]))), "0.5 不能變成第 0 顆")
	assert_push_error("整數 i")
	assert_null(Replay.load_file(_write(_script([{"i": "1", "res": "good", "dt": 0.0}]))), "字串索引")
	assert_push_error("整數 i")
	assert_null(Replay.load_file(_write(_script([], [{"i": 4.5, "hits": [2.1]}]))))
	assert_push_error("整數 i")


func test_load_rejects_non_numeric_hit() -> void:
	assert_null(Replay.load_file(_write(_script([], [{"i": 4, "hits": [2.1, "2.2"]}]))))
	assert_push_error("hits 只能是譜面秒數")
	assert_null(Replay.load_file(_write(_script([], [{"i": 4, "hits": [2.1, null]}]))))
	assert_push_error("hits 只能是譜面秒數")


func test_load_bad_file_returns_null() -> void:
	assert_null(Replay.load_file("/nonexistent/replay.json"))
	assert_push_error("讀不到")
	assert_null(Replay.load_file(_write("{not json")))
	assert_push_error("格式")
	assert_null(Replay.load_file(_write("{\"note_count\": 3}")), "缺 notes／rolls")
	assert_push_error("格式")
	assert_null(Replay.load_file(_write(_script([{"i": 0, "res": "great"}]))), "res 只能是 good／ok／miss")
	assert_push_error("格式")


func test_fixture_matches_chart() -> void:
	# 示範曲＋fc 的重播：重播檔對得上譜面；sets 與音符數都不寫字面（sets 每局隨機）
	var chart := TjaParser.load_file(ResultFixtures.CHART)
	assert_eq(chart.error, "", "前提：示範曲解析 0 錯")
	var course: TjaChart.Course = chart.courses["oni"]
	var pl := Playlist.new(course)
	var r := Replay.load_file(ResultFixtures.replay_path("fc"))
	assert_not_null(r)
	assert_eq(r.validate(pl), "")
	var file_sets: Dictionary = ResultFixtures.load_json(ResultFixtures.replay_path("fc"))["sets"]
	assert_false(file_sets.is_empty(), "前提：檔裡有 sets")
	assert_eq(r.sets.size(), file_sets.size(), "sets 的鍵數同檔內")
	for k: String in file_sets:
		assert_eq(r.sets.get(k), int(file_sets[k]), "sets[%s] 同檔內（JSON 數字是 float，載入時轉 int）" % k)
	# 音符數從譜面算：playlist 85 個 note＝84 顆打擊＋黃連打 1 條（細節見 test_demo_fixtures）
	assert_eq(r.note_count, pl.notes.size(), "note_count 同 playlist")
	assert_eq(r.note_count, course.hit_count(course.master()) + 1, "84 顆打擊＋1 條黃連打")


func test_fixture_pins_calibrated_offsets() -> void:
	# 重播 fixture 的偏移是校正的結果（畫面秒 ＝ 譜面秒 ＋ video_offset）；期望值釘在 test/private/expected.json，改了要有意識地改那裡
	if PrivateFixtures.missing(self, FIXTURE) or PrivateFixtures.missing(self, "expected.json"):
		return
	var want := PrivateFixtures.expected()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PrivateFixtures.path(FIXTURE)))
	assert_true(parsed is Dictionary, "fixture 是 JSON 物件")
	assert_almost_eq(float(parsed["video_offset"]), float(want["video_offset"]), 1e-6, "video_offset")
	assert_almost_eq(float(parsed["judge_lag"]), float(want["judge_lag"]), 1e-6, "judge_lag")


# ---- 全連腳本（桌面渲染工具的 fc）----

func test_full_combo_has_oks_and_no_bads() -> void:
	# 每 3 顆打擊音符第 3 顆判可（TJA 的 8 顆 → 第 3、6 顆，即索引 2、7），其餘同全良
	var c := _course()
	var j := Judge.new(c)
	_feed(j, Replay.full_combo(c, 3))
	var s := j.summary()
	assert_eq([s.good, s.ok, s.bad], [6, 2, 0], "8 顆裡 2 顆可、零不可")
	assert_eq(j.result_of(j.playlist.notes[2]), Judge.Res.OK, "第 3 顆（索引 2）")
	assert_eq(j.result_of(j.playlist.notes[7]), Judge.Res.OK, "第 6 顆（索引 7）")
	assert_eq(s.max_combo, HIT_NOTES, "可不斷連")
	assert_eq(j.roll_hits_of(j.playlist.notes[4]), 13, "黃條同全良")
	assert_gte(j.popped_at(j.playlist.notes[5]), 0.0, "氣球同全良")


func test_full_combo_default_on_fixture_chart_is_fc() -> void:
	# 示範曲（84 顆打擊，夠多）：預設間隔要是「有可、零不可、過關」→ 王冠 fc
	var chart := TjaParser.load_file(ResultFixtures.CHART)
	assert_eq(chart.error, "", "前提：示範曲解析 0 錯")
	var c: TjaChart.Course = chart.courses["oni"]
	var j := Judge.new(c)
	_feed(j, Replay.full_combo(c))
	var s := j.summary()
	assert_gt(s.ok, 0)
	assert_eq(s.bad, 0)
	assert_true(s.cleared)
	assert_eq(s.crown, "fc")


## N 4 顆（0.0～1.5）、M 12 顆（0.0～3.5）：分岐從第 0 小節起
const BRANCH := "TITLE:t\nWAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n11111111,\n1111,\n#BRANCHEND\n#END\n"


func test_full_combo_regenerates_per_route() -> void:
	# 跟全良一樣照目前路線重新產生：PlaySession 換線後不能把它當檔案腳本改成全良。
	# 真的換線（N → M）後再 validate：腳本照 M 重建，每 3 顆一顆可、零不可
	var chart := TjaParser.parse(BRANCH)
	assert_eq(chart.error, "")
	var c: TjaChart.Course = chart.courses["oni"]
	var r := Replay.full_combo(c, 3)
	assert_true(r.is_perfect(), "產生的腳本（is_perfect＝每次 validate 照路線重建）")
	var j := Judge.new(c)
	assert_eq(r.validate(j.playlist), "")
	assert_eq(r.note_count, 4, "前提：開局是 N")
	j.request_path("M", -1.0)  # 第 0 小節起走 M（也凍結自動分岐）
	assert_eq(j.playlist.path_at(0.0), "M", "前提：換到 M")
	assert_eq(r.validate(j.playlist), "", "換線後照新路線重建，對得上")
	assert_eq(r.note_count, 12)
	_feed(j, r)
	var s := j.summary()
	assert_eq([s.good, s.ok, s.bad], [8, 4, 0], "M 的 12 顆：第 3、6、9、12 顆可")


## 原始輸入模式：同一個 t 的兩下（多指同一幀、一咚一咔）保持檔案裡的順序；sort_custom 不穩定，數量夠多時會換掉
func test_raw_presses_keep_file_order_at_equal_times() -> void:
	var presses: Array = []
	var want: Array = []
	for k in 40:
		var t := 0.1 * (k / 2)  # 每個時刻兩下：k 偶數咚、奇數咔
		var kind := k % 2
		presses.append({"t": t, "kind": kind, "side": 0})
		want.append([t, kind])
	var all := {"chart": "t", "course": "oni", "video_offset": 0.0, "note_count": 10, "notes": [], "rolls": [],
		"sets": {}, "presses": presses}
	var notes: Array = []
	for i in HIT_IDX:
		notes.append({"i": i, "res": "miss"})
	all["notes"] = notes
	var r := Replay.load_file(_write(JSON.stringify(all)))
	assert_not_null(r)
	assert_eq(r.validate(Playlist.new(_course())), "")
	var got := r.inputs_between(-INF, INF)
	assert_eq(got.size(), want.size())
	# JSON 往返會讓 0.1 的倍數差一個 ulp，所以時間用近似比較；順序看 kind 的序列（每個時刻咚在咔前）
	assert_eq(got.map(func(e: Dictionary) -> int: return e["kind"]), want.map(func(w: Array) -> int: return w[1]), "同一個 t 的輸入順序同檔案")
	for k in got.size():
		assert_almost_eq(float(got[k]["t"]), float(want[k][0]), 1e-9)
