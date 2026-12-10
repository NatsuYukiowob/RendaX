extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_g＝只有 hard、有負的 #DELAY 與大量 BPMCHANGE
#   chart_f＝4 個難度（含以數字 0／1 標的課程）、BPM 72、OFFSET -3.532、副標題帶 -- 前綴
#   chart_b＝含雙打（STYLE:Double）區段、沒有分岐
#   chart_h＝各難度的 BALLOON: 標頭是空的、譜面沒有氣球音符（7／9），大量 BPMCHANGE／SCROLL
#   chart_i＝有 Edit 難度（讀成 ura）
#   chart_c＝1 個分岐（p,50,90）與 #SECTION，另有 BPMCHANGE／SCROLL／MEASURE，BALLOON 有多組，Normal／Easy 另有音符 9

const DIR := PrivateFixtures.DIR + "tja/"
const EPS := 1e-4


func _course(name: String, course: String) -> TjaChart.Course:
	return TjaParser.load_file(DIR + name + ".tja").courses[course]


func _path(name: String, course: String) -> TjaChart.Path:
	return _course(name, course).master()


func _hits(p: TjaChart.Path) -> Array[TjaChart.Note]:
	var out: Array[TjaChart.Note] = []
	for n in p.notes:
		if n.type >= 1 and n.type <= 4:
			out.append(n)
	return out


func _balloons(p: TjaChart.Path) -> Array[int]:
	var out: Array[int] = []
	for n in p.notes:
		if n.type == 7 or n.type == 9:
			out.append(n.balloon)
	return out


func _of_type(p: TjaChart.Path, t: int) -> Array[TjaChart.Note]:
	var out: Array[TjaChart.Note] = []
	for n in p.notes:
		if n.type == t:
			out.append(n)
	return out


func test_note_counts() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja") or PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_b.tja") or PrivateFixtures.missing(self, "tja/chart_h.tja") or PrivateFixtures.missing(self, "tja/chart_i.tja"):
		return
	var cases := [
		["chart_g", "hard", 692],
		["chart_f", "oni", 227], ["chart_f", "normal", 171], ["chart_f", "easy", 79],
		["chart_b", "hard", 201], ["chart_b", "normal", 127], ["chart_b", "easy", 95],
		["chart_h", "oni", 411], ["chart_h", "easy", 114],
		["chart_i", "ura", 298], ["chart_i", "oni", 165],
	]
	for c in cases:
		var course := _course(c[0], c[1])
		assert_eq(course.hit_count(course.master()), c[2], "%s %s" % [c[0], c[1]])


func test_first_and_last_note_times() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja") or PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_h.tja") or PrivateFixtures.missing(self, "tja/chart_b.tja"):
		return
	var cases := [
		["chart_g", "hard", 0.0, 203.254004],
		["chart_f", "oni", 10.0, 97.083333],
		["chart_h", "easy", 6.465642, 94.697092],
		["chart_b", "hard", 0.0, 84.489796],
	]
	for c in cases:
		var hits := _hits(_path(c[0], c[1]))
		assert_almost_eq(hits[0].time, c[2], EPS, "%s %s first" % [c[0], c[1]])
		assert_almost_eq(hits[-1].time, c[3], EPS, "%s %s last" % [c[0], c[1]])


func test_balloon_hits_from_balloon_header() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja") or PrivateFixtures.missing(self, "tja/chart_f.tja"):
		return
	for c in [["chart_g", "hard", 348], ["chart_f", "oni", 12]]:
		var total := 0
		for b in _balloons(_path(c[0], c[1])):
			total += b
		assert_eq(total, c[2], c[0])


func test_rolls_have_end_time() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja"):
		return
	var n_rolls := 0
	for n in _path("chart_g", "hard").notes:
		if n.type >= 5:
			n_rolls += 1
			assert_gt(n.end_time, n.time)
	assert_gt(n_rolls, 0)


func test_bars_are_increasing() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja"):
		return
	# 原檔第 97 行 #DELAY -12.923 讓第 44 小節往回跳，第 102 行 #DELAY 12.923 再補回
	var p := _path("chart_g", "hard")
	for i in range(1, p.bars.size()):
		if i == 44:
			assert_lt(p.bars[i].time, p.bars[i - 1].time, "negative DELAY")
		else:
			assert_gt(p.bars[i].time, p.bars[i - 1].time, "bar %d" % i)
	for n in p.notes:
		assert_between(n.bar, 0, p.bars.size() - 1)
		assert_true(p.bars[n.bar].time <= n.time + 1e-9)


func _bar_summary(p: TjaChart.Path) -> Array:
	var first_gogo := -1
	var hidden := 0
	for i in p.bars.size():
		if p.bars[i].gogo and first_gogo < 0:
			first_gogo = i
		if not p.bars[i].visible:
			hidden += 1
	return [p.bars.size(), first_gogo, hidden]


func test_bar_states() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja") or PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_h.tja"):
		return
	assert_eq(_bar_summary(_path("chart_g", "hard")), [98, 29, 0])
	assert_eq(_bar_summary(_path("chart_f", "oni")), [30, 17, 0])
	assert_eq(_bar_summary(_path("chart_h", "oni")), [55, 4, 1])


func test_note_states() -> void:
	if PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_g.tja"):
		return
	var chart := TjaParser.load_file(DIR + "chart_f.tja")
	for n in chart.courses["normal"].master().notes:
		assert_almost_eq(n.scroll, 1.39, 1e-6)
	for n in chart.courses["oni"].master().notes:
		assert_almost_eq(n.scroll, 1.0, 1e-6)
		assert_eq(n.bpm, chart.bpm)
	var p := _path("chart_g", "hard")
	for n in p.notes:
		assert_eq(n.gogo, p.bars[n.bar].gogo)


func test_kusudama_continuation() -> void:
	if PrivateFixtures.missing(self, "tja/chart_c.tja"):
		return
	assert_eq(_balloons(_path("chart_c", "normal")), [10, 3, 3, 5, 20])


func test_roll_interrupted_by_new_roll() -> void:
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\nBALLOON:4\n#START\n5070,\n8000,\n#END\n")
	var p: TjaChart.Path = c.courses["oni"].master()
	assert_almost_eq(_of_type(p, 5)[0].end_time, 2.0, EPS)
	var b := _of_type(p, 7)[0]
	assert_almost_eq(b.end_time, 4.0, EPS)
	assert_eq(b.balloon, 4)
	assert_gt(c.warnings.size(), 0)


func test_hit_inside_roll_keeps_roll() -> void:
	var c := TjaParser.parse("COURSE:Oni\nBPM:60\n#START\n5010,\n8000,\n#END\n")
	var course: TjaChart.Course = c.courses["oni"]
	assert_eq(course.hit_count(course.master()), 1)
	assert_almost_eq(_of_type(course.master(), 5)[0].end_time, 4.0, EPS)


func test_stray_end_and_unclosed_roll() -> void:
	var c := TjaParser.parse("COURSE:Oni\nBPM:60\n#START\n1080,\n6000,\n#END\n")
	var p: TjaChart.Path = c.courses["oni"].master()
	assert_eq(p.notes.size(), 1)
	assert_eq(p.notes[0].type, 1)
	assert_gte(c.warnings.size(), 2)


func test_misspelled_command_is_warned_not_fatal() -> void:
	if PrivateFixtures.missing(self, "tja/chart_h.tja"):
		return
	var c := TjaParser.load_file(DIR + "chart_h.tja")
	assert_eq(c.error, "")
	assert_eq(Array(c.warnings).filter(func(w: String) -> bool: return w.contains("SCROL")).size() > 0, true)


func test_empty_course_is_dropped() -> void:
	var c := TjaParser.parse("BPM:120\nCOURSE:Oni\n#START\n0000,\n#END\n")
	assert_eq(c.courses.size(), 0)
	assert_ne(c.error, "")


func test_command_name_ignores_trailing_garbage() -> void:
	# 譜面庫的 .tja 第 371 行是 "#GOGOEND" 後接 U+0081 "@"
	var c := TjaParser.parse("COURSE:Oni\nBPM:60\n#START\n#GOGOSTART\n1,\n#GOGOEND\u0081@\n1,\n#END\n")
	var notes: Array[TjaChart.Note] = c.courses["oni"].master().notes
	assert_true(notes[0].gogo)
	assert_false(notes[1].gogo)


func test_non_positive_measure_is_ignored() -> void:
	for m in ["-4/4", "0/4"]:
		var c := TjaParser.parse("COURSE:Oni\nBPM:60\n#START\n#MEASURE %s\n11,\n11,\n#END\n" % m)
		var times := []
		for n in c.courses["oni"].master().notes:
			times.append(n.time)
		assert_eq(times, [0.0, 2.0, 4.0, 6.0], m)
		assert_gt(c.warnings.size(), 0, m)


func test_bar_beats_follow_measure() -> void:
	# 小節長度（拍）給演出的拍子時鐘用：4/4＝4、3/4＝3、7/8＝3.5；小節中間的 #MEASURE 從下一小節起算
	var c := TjaParser.parse("COURSE:Oni\nBPM:120\n#START\n1111,\n#MEASURE 3/4\n111,\n#MEASURE 7/8\n1111111,\n11\n#MEASURE 4/4\n11,\n1111,\n#END\n")
	var bars: Array[TjaChart.Bar] = (c.courses["oni"] as TjaChart.Course).master().bars
	assert_eq(bars.map(func(b: TjaChart.Bar) -> float: return b.beats), [4.0, 3.0, 3.5, 3.5, 4.0])
