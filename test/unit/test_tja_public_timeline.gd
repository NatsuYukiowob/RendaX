extends GutTest
## 公開夾具（res://test/fixtures/tja/，自寫譜面）上的時間線測試：公開樹與私有樹都跑。
## 每個期望值都由譜面文字手推，推導寫在斷言旁。

const DIR := "res://test/fixtures/tja/"
const EPS := 1e-6


func _chart(name: String) -> TjaChart:
	return TjaParser.load_file(DIR + name + ".tja")


func _path(name: String, course: String) -> TjaChart.Path:
	return _chart(name).courses[course].master()


func _times(p: TjaChart.Path) -> Array:
	return p.notes.map(func(n: TjaChart.Note) -> float: return n.time)


func _assert_times(got: Array, want: Array, label: String) -> void:
	assert_eq(got.size(), want.size(), label + " 數量")
	for i in mini(got.size(), want.size()):
		assert_almost_eq(got[i], want[i], EPS, "%s[%d]" % [label, i])


func test_plain_chart_by_hand() -> void:
	# plain.tja：BPM 120 → 一拍 60/120 = 0.5 s；4/4 → 一小節 4 拍 = 2 s。
	# 四小節 1212, 2121, 1122, 2211,：每小節 4 格 → 每格 1 拍 = 0.5 s，所以第 i 個音符在 0.5×i。
	# 共 4×4 = 16 個；每小節 2 個 1(don)＋2 個 2(ka) → don 8、ka 8；最後一個 = 0.5×15 = 7.5 s。
	var course: TjaChart.Course = _chart("plain").courses["oni"]
	var p := course.master()
	assert_eq(p.notes.size(), 16)
	assert_eq(course.hit_count(p), 16)
	# 型別順序直接由譜面文字：1212, 2121, 1122, 2211,
	assert_eq(p.notes.map(func(n: TjaChart.Note) -> int: return n.type), [1, 2, 1, 2, 2, 1, 2, 1, 1, 1, 2, 2, 2, 2, 1, 1])
	assert_eq(p.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 1).size(), 8)
	assert_eq(p.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 2).size(), 8)
	var want := []
	for i in 16:
		want.append(0.5 * i)
	_assert_times(_times(p), want, "plain")
	assert_eq(p.bars.size(), 4)
	for i in 4:
		assert_almost_eq(p.bars[i].time, 2.0 * i, EPS, "bar %d" % i)  # 一小節 2 s


func test_note_counts_and_first_last_times() -> void:
	# headers.tja（BPM 120：一格 0.5 s，一小節 2 s）
	var c := _chart("headers")
	# easy：1000, 1000, → 每小節 1 個，在 0.0 與 2.0 → 2 個，首 0.0 末 2.0
	_check_course(c, "easy", 2, 0.0, 2.0)
	# normal：1010, ×2 → 每小節格 0、2 → 0.0、1.0、2.0、3.0 → 4 個，首 0.0 末 3.0
	_check_course(c, "normal", 4, 0.0, 3.0)
	_assert_times(_times(c.courses["normal"].master()), [0.0, 1.0, 2.0, 3.0], "normal")
	# ura：1111, ×2 → 8 個，0.0…3.5（第二小節 2.0 + 3×0.5 = 3.5）
	_check_course(c, "ura", 8, 0.0, 3.5)
	_assert_times(_times(c.courses["ura"].master()), [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5], "ura")
	# oni：1, ,  , 11,：
	#   小節 0 只有 1 格 → 該格佔整小節 2 s，音符在 0.0；小節 1、2 是空小節，各佔 2 s → 第 3 小節從 6.0 起；
	#   11, 兩格各 2 拍 = 1 s → 6.0、7.0。共 3 個，首 0.0 末 7.0
	_check_course(c, "oni", 3, 0.0, 7.0)
	assert_eq(c.courses["oni"].master().bars.size(), 4)


func _check_course(c: TjaChart, name: String, count: int, first: float, last: float) -> void:
	var course: TjaChart.Course = c.courses[name]
	var notes := course.master().notes
	assert_eq(course.hit_count(course.master()), count, name)
	assert_almost_eq(notes[0].time, first, EPS, name + " first")
	assert_almost_eq(notes[-1].time, last, EPS, name + " last")


func test_balloons_rolls_and_continuation() -> void:
	# balloon_roll.tja（BPM 120）BALLOON:5,8,12,20，一格大小隨每小節格數而定。
	#   小節 0 7008, ：7 在 0.0（打數取清單第 1 個 5），8 在第 3 格 = 3×0.5 = 1.5 → end 1.5
	#   小節 1 5008, ：黃條 5 在 2.0，8 在 2.0 + 1.5 = 3.5 → end 3.5
	#   小節 2 70008000, ：8 格每格 0.25 s；7 在 4.0（打數 8），8 在第 4 格 = 4.0 + 4×0.25 = 5.0
	#   小節 3 7008, ：7 在 6.0（打數 12），8 在 7.5
	#   小節 4 6008, ：大黃條 6 在 8.0，8 在 9.5
	#   小節 5 9090, ：くす玉 9 在 10.0（打數 20）；第 3 格的 9 在 11.0 是接續，不另算一個
	#   小節 6 8000, ：8 在 12.0 → 9 的 end 12.0
	# 氣球（7、9）打數 [5,8,12,20] → 合計 45（清單恰好用完，沒有「打數不足」warning）
	# （氣球打數總和的慣例：test_tja_parser_timeline.gd 的 `test_balloon_hits_from_balloon_header`；「接續的 9 不吃 BALLOON 清單」有既有測試：test_tja_parser_timeline.gd 的 `test_kusudama_continuation`）
	# 以下由解析器程式碼推得、既有測試沒有直接斷言：第二個 9 接續進行中的氣球（TjaParser.Lane._cell：c==9 且 roll.type==9 時提早 return），
	# 結束時間取後面那個 8 的 12.0
	var c := _chart("balloon_roll")
	var p: TjaChart.Path = c.courses["oni"].master()
	assert_eq(c.error, "")
	assert_eq(c.warnings.size(), 0)
	var balloons: Array = p.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 7 or n.type == 9)
	assert_eq(balloons.map(func(n: TjaChart.Note) -> int: return n.balloon), [5, 8, 12, 20])
	assert_eq(balloons.reduce(func(a: int, n: TjaChart.Note) -> int: return a + n.balloon, 0), 45)
	# 音符共 6 個（7、5、7、7、6、9），接續的 9 不算；沒有 1–4 的打擊音符
	assert_eq(p.notes.map(func(n: TjaChart.Note) -> int: return n.type), [7, 5, 7, 7, 6, 9])
	_assert_times(_times(p), [0.0, 2.0, 4.0, 6.0, 8.0, 10.0], "balloon_roll")
	_assert_times(p.notes.map(func(n: TjaChart.Note) -> float: return n.end_time), [1.5, 3.5, 5.0, 7.5, 9.5, 12.0], "end_time")
	for n in p.notes:
		assert_gt(n.end_time, n.time)  # 黃條／氣球 end_time > time


func test_empty_balloon_header_gives_zero_hit_balloon() -> void:
	# balloon_empty.tja：BALLOON: 的清單是空的，而 7 需要一個打數卻拿不到 → 解析器照原樣給 0（src/play/rules.gd:85 的註解說明此行為）。
	# 這是解析器慣例，既有測試在解析器層級沒有斷言它。7 在 0.0、8 在 1.5。後面 3 小節 1111, 共 12 個 don。
	# 「恰好一條含 BALLOON 的 warning」同樣只釘住目前解析器的行為（內部訊息「BALLOON 打數不足」），不是 TJA 規則
	var c := _chart("balloon_empty")
	var course: TjaChart.Course = c.courses["oni"]
	var p := course.master()
	assert_eq(c.error, "")
	assert_eq(p.notes[0].type, 7)
	assert_eq(p.notes[0].balloon, 0)
	assert_almost_eq(p.notes[0].end_time, 1.5, EPS)
	assert_eq(course.hit_count(p), 12)
	assert_eq(c.warnings.size(), 1)
	assert_string_contains(c.warnings[0], "BALLOON")


func test_misspelled_command_is_warned_not_fatal() -> void:
	# scroll_typo.tja：#SCROL 3 不是指令 → 恰好一條含 "SCROL" 的 warning、沒有 error，
	# 捲速不變（仍是 1.0）、16 個音符（4 小節 × 4）、末音符 = 3 小節 × 2.0 + 3 × 0.5 = 7.5
	# （慣例：test_tja_parser_timeline.gd 的 `test_misspelled_command_is_warned_not_fatal`）
	var c := _chart("scroll_typo")
	assert_eq(c.error, "")
	assert_eq(c.warnings.size(), 1)
	assert_string_contains(c.warnings[0], "SCROL")
	var p: TjaChart.Path = c.courses["oni"].master()
	assert_eq(p.notes.size(), 16)
	for n in p.notes:
		assert_almost_eq(n.scroll, 1.0, EPS)
	assert_almost_eq(p.notes[-1].time, 7.5, EPS)


func test_negative_delay_moves_one_bar_backwards() -> void:
	# delay_negative.tja（BPM 120，一小節 2 s）：
	#   小節 0 從 0.0 起，結束在 2.0
	#   #DELAY -3 → 小節 1 從 2.0 - 3 = -1.0 起（比小節 0 早）；結束在 -1.0 + 2.0 = 1.0
	#   #DELAY 3 → 小節 2 從 1.0 + 3 = 4.0 起；小節 3 從 6.0 起
	# 小節時間 [0.0, -1.0, 4.0, 6.0]：只有索引 1 比前一個小；其餘遞增
	var p := _path("delay_negative", "oni")
	assert_eq(p.bars.size(), 4)
	var want_bars := [0.0, -1.0, 4.0, 6.0]
	for i in 4:
		assert_almost_eq(p.bars[i].time, want_bars[i], EPS, "bar %d" % i)
	for i in range(1, 4):
		if i == 1:
			assert_lt(p.bars[i].time, p.bars[i - 1].time, "negative DELAY")
		else:
			assert_gt(p.bars[i].time, p.bars[i - 1].time, "bar %d" % i)
	# 每小節 4 個音符，格距 0.5 s，從各小節的起點算
	_assert_times(_times(p), [
		0.0, 0.5, 1.0, 1.5,
		-1.0, -0.5, 0.0, 0.5,
		4.0, 4.5, 5.0, 5.5,
		6.0, 6.5, 7.0, 7.5,
	], "delay_negative")
	for i in p.notes.size():
		assert_eq(p.notes[i].bar, i / 4, "note %d bar" % i)  # 每 4 個音符一小節
		assert_between(p.notes[i].bar, 0, p.bars.size() - 1)
		assert_true(p.bars[p.notes[i].bar].time <= p.notes[i].time + 1e-9)


func test_bar_states_gogo_and_barline() -> void:
	# bars_gogo.tja：6 小節（索引 0–5），每小節 2 s。
	#   #GOGOSTART 在索引 2 前 → 索引 2、3 是 GOGO；索引 4 前 #GOGOEND → 結束
	#   #BARLINEOFF 在索引 3 前 → 索引 3 小節線隱藏；索引 4 前 #BARLINEON 恢復
	# [小節數, 第一個 GOGO 小節, 隱藏小節線數] = [6, 2, 1]（格式：test_tja_parser_timeline.gd 的 `test_bar_states`）
	var p := _path("bars_gogo", "oni")
	var first_gogo := -1
	var hidden := 0
	for i in p.bars.size():
		if p.bars[i].gogo and first_gogo < 0:
			first_gogo = i
		if not p.bars[i].visible:
			hidden += 1
	assert_eq([p.bars.size(), first_gogo, hidden], [6, 2, 1])
	assert_eq(p.bars.map(func(b: TjaChart.Bar) -> bool: return b.gogo), [false, false, true, true, false, false])
	assert_eq(p.bars.map(func(b: TjaChart.Bar) -> bool: return b.visible), [true, true, true, false, true, true])
	for n in p.notes:
		assert_eq(n.gogo, p.bars[n.bar].gogo)
	assert_eq(p.notes.filter(func(n: TjaChart.Note) -> bool: return n.gogo).size(), 8)  # 2 個 GOGO 小節 × 4


func test_scroll_bpmchange_and_measure() -> void:
	# scroll_measure.tja，song BPM 120（一拍 0.5 s）：
	#   小節 0 1111, ：4/4、格距 1 拍 = 0.5 s → 0.0 0.5 1.0 1.5；結束 2.0
	#   #SCROLL 2.5 → 小節 1 起每個音符 scroll 2.5：2.0 2.5 3.0 3.5；結束 4.0
	#   #BPMCHANGE 240 → 一拍 0.25 s；小節 2 1111,：4.0 4.25 4.5 4.75；結束 5.0
	#   #MEASURE 3/4 → 小節 3 長 3 拍；111, 格距 1 拍 = 0.25 s：5.0 5.25 5.5；結束 5.75
	#   #MEASURE 4/4、#BPMCHANGE 60 → 一拍 1 s；小節 4 11, 兩格各 2 拍 = 2 s：5.75 7.75；結束 9.75
	#   小節 5：11 後接 #BPMCHANGE 120（小節中途），再 11,；4 格各 1 拍：（小節中途 #BPMCHANGE：由 TJA 通則「指令之後的格用新速度」推得，既有測試沒有直接斷言）
	#     前兩格 60 BPM（各 1 s）→ 9.75 10.75；之後一拍 0.5 s → 11.75 12.25；結束 12.75
	var c := _chart("scroll_measure")
	assert_eq(c.error, "")
	assert_eq(c.warnings.size(), 0)
	var p: TjaChart.Path = c.courses["oni"].master()
	_assert_times(_times(p), [
		0.0, 0.5, 1.0, 1.5,
		2.0, 2.5, 3.0, 3.5,
		4.0, 4.25, 4.5, 4.75,
		5.0, 5.25, 5.5,
		5.75, 7.75,
		9.75, 10.75, 11.75, 12.25,
	], "scroll_measure")
	var bar_times := [0.0, 2.0, 4.0, 5.0, 5.75, 9.75]
	assert_eq(p.bars.size(), 6)
	for i in 6:
		assert_almost_eq(p.bars[i].time, bar_times[i], EPS, "bar %d" % i)
	assert_eq(p.bars.map(func(b: TjaChart.Bar) -> float: return b.beats), [4.0, 4.0, 4.0, 3.0, 4.0, 4.0])
	assert_eq(p.bars.map(func(b: TjaChart.Bar) -> float: return b.bpm), [120.0, 120.0, 240.0, 240.0, 60.0, 60.0])
	# 捲速：前 4 個音符 1.0，其後 17 個都是 2.5
	for i in p.notes.size():
		assert_almost_eq(p.notes[i].scroll, 1.0 if i < 4 else 2.5, EPS, "scroll %d" % i)
	# bar.bpm ＝ 該小節起點的速度；小節中途 #BPMCHANGE 之後的格用新速度，來自 TJA 通則推導、既有測試沒有直接斷言。
	# 音符 BPM：8 個 120、7 個 240、小節 4 的 2 個 60、小節 5 前兩個 60 後兩個 120
	var want_bpm := [120.0, 120.0, 120.0, 120.0, 120.0, 120.0, 120.0, 120.0]
	want_bpm.append_array([240.0, 240.0, 240.0, 240.0, 240.0, 240.0, 240.0])
	want_bpm.append_array([60.0, 60.0, 60.0, 60.0, 120.0, 120.0])
	assert_eq(p.notes.map(func(n: TjaChart.Note) -> float: return n.bpm), want_bpm)
