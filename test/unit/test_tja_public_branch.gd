extends GutTest
## 公開夾具（res://test/fixtures/tja/，自寫譜面）上的分歧解析測試：公開樹與私有樹都跑。
## 每個期望值都由譜面文字手推，推導寫在斷言旁。沿用的慣例以 test_tja_parser_branch.gd 的斷言為準（該檔在公開樹是 pending）。
## 解析規則（src/chart/tja_parser.gd）：三條路線 N／E／M 同時推進；#N／#E／#M 段只送該條；
## #BRANCHSTART／#BRANCHEND 時 _sync_lanes 把三條路線的時間對齊到「本區塊新增小節最多的那條」；#M 段尾的指令（含 #SECTION）帶到三條。

const DIR := "res://test/fixtures/tja/"
const EPS := 1e-9


func _course(name: String, course: String) -> TjaChart.Course:
	var chart := TjaParser.load_file(DIR + name + ".tja")
	assert_eq(chart.error, "", name)
	return chart.courses[course]


func _times(p: TjaChart.Path) -> Array:
	return p.notes.map(func(n: TjaChart.Note) -> float: return n.time)


func _hit_times(p: TjaChart.Path) -> Array:
	return p.notes.filter(func(n: TjaChart.Note) -> bool: return n.type >= 1 and n.type <= 4).map(func(n: TjaChart.Note) -> float: return n.time)


func _points(c: TjaChart.Course) -> Array:
	return c.branch_points.map(func(b: TjaChart.BranchPoint) -> Array: return [b.kind, b.e, b.m, b.bar, b.time])


func _bar_times(p: TjaChart.Path) -> Array:
	return p.bars.map(func(b: TjaChart.Bar) -> float: return b.time)


func test_chain_branch_points_and_counts() -> void:
	# branch_p_chain.tja 的 Normal（BPM 120：一拍 0.5 s、一小節 2 s）。
	#   第 0 小節 1111, 共通 → 0、0.5、1、1.5（三條路線各 4 顆）
	#   #BRANCHSTART p,60,90：分歧點在 N 路線的第 1 小節 → 時間 2.0
	#     N 1010, → 2.0、3.0；E 1212, → 2.0、2.5、3.0、3.5；M 1111,1111, → 2.0…5.5（8 顆，2 小節）
	#   #SECTION 在 #M 段尾 → 帶到三條；下一個 #BRANCHSTART 前對齊到新增最多的 M（3 小節）→ 三條路線的時間都是 6.0
	#   #BRANCHSTART p,70,100：N 路線已有 2 小節（0、2 秒），所以 bar = 2、時間 6.0
	#     N 2, → 6.0（整小節一格）；E 22, → 6.0、7.0；M 2222, → 6.0、6.5、7.0、7.5
	#   #BRANCHEND 後對齊到 8.0；共通 1111, → 8.0、8.5、9.0、9.5
	#   N：4+2+1+4 = 11；E：4+4+2+4 = 14；M：4+8+4+4 = 20
	var c := _course("branch_p_chain", "normal")
	assert_eq(c.level, 3)
	assert_true(c.has_branch())
	assert_eq(c.paths.keys(), ["N", "E", "M"])
	assert_eq(_points(c), [["p", 60.0, 90.0, 1, 2.0], ["p", 70.0, 100.0, 2, 6.0]])
	assert_eq([c.hit_count(c.paths["N"]), c.hit_count(c.paths["E"]), c.hit_count(c.paths["M"])], [11, 14, 20])
	assert_eq(_times(c.paths["N"]), [0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 6.0, 8.0, 8.5, 9.0, 9.5])
	assert_eq(_times(c.paths["E"]), [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 6.0, 7.0, 8.0, 8.5, 9.0, 9.5])
	var want_m := []
	for i in 20:
		want_m.append(0.5 * i)  # M 每 0.5 s 一顆，0…9.5
	assert_eq(_times(c.paths["M"]), want_m)
	assert_eq(c.master(), c.paths["M"])


func test_chain_sections_and_bar_starts() -> void:
	# 小節起點：N 的 2 秒小節只寫到 2.0（之後空到 6.0，沒有補小節）→ N [0,2,6,8]、E 同、M [0,2,4,6,8]。
	# #SECTION 帶到三條，落在第二個區塊的第一小節（6.0）：每條路線 1 個（慣例：test_tja_parser_branch.gd 的 `test_tail_section_reaches_all_paths`、`test_sections_per_path` 的 [2,2,2] 型）
	var c := _course("branch_p_chain", "normal")
	assert_eq(_bar_times(c.paths["N"]), [0.0, 2.0, 6.0, 8.0])
	assert_eq(_bar_times(c.paths["E"]), [0.0, 2.0, 6.0, 8.0])
	assert_eq(_bar_times(c.paths["M"]), [0.0, 2.0, 4.0, 6.0, 8.0])
	for k in ["N", "E", "M"]:
		var secs: Array = c.paths[k].bars.filter(func(b: TjaChart.Bar) -> bool: return b.section).map(func(b: TjaChart.Bar) -> float: return b.time)
		assert_eq(secs, [6.0], k)
	# 分歧點的時間落在每條路線的小節開頭（慣例：test_tja_parser_branch.gd 的 `test_branch_points_are_bar_starts_on_every_path`）
	for bp in c.branch_points:
		for k in ["N", "E", "M"]:
			assert_true(_bar_times(c.paths[k]).any(func(t: float) -> bool: return absf(t - bp.time) < EPS), "%s bp %d" % [k, bp.bar])
		assert_almost_eq(bp.time, c.paths["N"].bars[bp.bar].time, EPS)


func test_branch_only_in_declared_course() -> void:
	# 同一個檔：Normal 有分歧（上一個測試），Oni 沒有 → has_branch() 假、路線只有 ["N"]（慣例：test_tja_parser_branch.gd 的 `test_branch_only_where_declared`）
	# Oni 1212,1212, → 每小節 4 格 0.5 s：1 2 1 2 → 0、0.5、1、1.5、2、…、3.5 共 8 顆，沒有分歧點
	var c := _course("branch_p_chain", "oni")
	assert_false(c.has_branch())
	assert_eq(c.paths.keys(), ["N"])
	assert_eq(c.branch_points.size(), 0)
	assert_eq(c.hit_count(c.paths["N"]), 8)
	assert_eq(_times(c.paths["N"]), [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5])
	assert_eq(c.master(), c.paths["N"])


func test_roll_condition_branch_without_branchend() -> void:
	# branch_r_no_end.tja（BPM 120）。5000, → 黃條 5 在 0.0；0008, → 8 在第 4 格 = 2.0 + 3×0.5 = 3.5 → 黃條 0.0–3.5。
	# #BRANCHSTART r,3,6：r（連打數）、e=3、m=6；N 路線已有 2 小節 → bar 2、時間 4.0。
	# N 1, → 一顆在 4.0；E 22, → 4.0、5.0；M 3333, → 4.0、4.5、5.0、5.5。黃條在共通段，三條路線各一條。
	# 沒有 #BRANCHEND（#END 前不對齊）：三條路線各寫 1 小節 → 每條都是 3 個小節（慣例：test_tja_parser_branch.gd 的 `test_branch_without_branchend`，三條同數）
	var c := _course("branch_r_no_end", "oni")
	assert_eq(_points(c), [["r", 3.0, 6.0, 2, 4.0]])
	assert_eq([c.hit_count(c.paths["N"]), c.hit_count(c.paths["E"]), c.hit_count(c.paths["M"])], [1, 2, 4])
	assert_eq(_hit_times(c.paths["N"]), [4.0])
	assert_eq(_hit_times(c.paths["E"]), [4.0, 5.0])
	assert_eq(_hit_times(c.paths["M"]), [4.0, 4.5, 5.0, 5.5])
	for k in ["N", "E", "M"]:
		var rolls: Array = c.paths[k].notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 5)
		assert_eq(rolls.size(), 1, k)
		assert_almost_eq(rolls[0].time, 0.0, EPS, k)
		assert_almost_eq(rolls[0].end_time, 3.5, EPS, k)
		assert_eq(c.paths[k].bars.size(), 3, k + " 小節數")
		assert_eq(_bar_times(c.paths[k]), [0.0, 2.0, 4.0], k)


func test_balloon_counts_per_path() -> void:
	# branch_balloon.tja：BALLOONNOR:3、BALLOONEXP:4,6、BALLOONMAS:9 → 各路線自己的清單、各自從頭取（慣例：test_tja_parser_branch.gd 的 `test_balloon_per_branch_lists`）。
	# 第 0、1 小節 1111, ×2 共通 → 0–1.5、2–3.5；#BRANCHSTART 在 4.0。
	# 7080, 的 4 格各 0.5 s：7 在 4.0、8 在第 3 格 = 5.0。N、M 各 1 顆，E 兩小節 → 第二顆在 6.0、結束 7.0
	# 區塊後對齊到新增最多的 E（2 小節）= 8.0；共通 1111, → 8.0…9.5
	var c := _course("branch_balloon", "oni")
	var want := {"N": [[3, 4.0, 5.0]], "E": [[4, 4.0, 5.0], [6, 6.0, 7.0]], "M": [[9, 4.0, 5.0]]}
	for k: String in want:
		var got: Array = c.paths[k].notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 7).map(func(n: TjaChart.Note) -> Array: return [n.balloon, n.time, n.end_time])
		assert_eq(got, want[k], k)
	# 每條路線的打擊音符都是 4+4+4 = 12 顆（氣球不算打擊）；全部音符 N 13、E 14、M 13（多一顆氣球）
	assert_eq([c.hit_count(c.paths["N"]), c.hit_count(c.paths["E"]), c.hit_count(c.paths["M"])], [12, 12, 12])
	assert_eq([c.paths["N"].notes.size(), c.paths["E"].notes.size(), c.paths["M"].notes.size()], [13, 14, 13])
	for k in ["N", "E", "M"]:
		assert_almost_eq(c.paths[k].notes[-1].time, 9.5, EPS, k)
	# 小節：N、M [0,2,4,8]；E 多一小節 [0,2,4,6,8]
	assert_eq(_bar_times(c.paths["N"]), [0.0, 2.0, 4.0, 8.0])
	assert_eq(_bar_times(c.paths["E"]), [0.0, 2.0, 4.0, 6.0, 8.0])
	assert_eq(_bar_times(c.paths["M"]), [0.0, 2.0, 4.0, 8.0])
