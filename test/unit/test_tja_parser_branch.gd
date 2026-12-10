extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_a＝6 個分岐（p,80,80）與 6 個 #SECTION、有 BALLOONNOR/EXP/MAS、OFFSET -1.717
#   chart_j＝normal 有 2 個分岐與 2 個 #SECTION
#   chart_c＝1 個分岐（p,50,90）與 #SECTION，另有 BPMCHANGE／SCROLL／MEASURE，BALLOON 有多組，Normal／Easy 另有音符 9
#   chart_e＝1 個連打量分岐（r,1,2）

const DIR := PrivateFixtures.DIR + "tja/"
const EPS := 1e-4


func _course(name: String, course: String) -> TjaChart.Course:
	return TjaParser.load_file(DIR + name + ".tja").courses[course]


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


func test_master_counts() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_j.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	for c in [["chart_a", "oni", 514], ["chart_j", "normal", 87], ["chart_c", "oni", 576], ["chart_e", "oni", 661]]:
		var course := _course(c[0], c[1])
		assert_eq(course.hit_count(course.master()), c[2], c[0])


func test_master_first_last_times() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	for c in [["chart_a", "oni", 4.8, 113.6], ["chart_c", "oni", 0.0, 110.954435], ["chart_e", "oni", 3.529412, 117.132353]]:
		var hits := _hits(_course(c[0], c[1]).master())
		assert_almost_eq(hits[0].time, c[2], EPS, c[0])
		assert_almost_eq(hits[-1].time, c[3], EPS, c[0])


func test_branch_only_where_declared() -> void:
	if PrivateFixtures.missing(self, "tja/chart_j.tja"):
		return
	var chart := TjaParser.load_file(DIR + "chart_j.tja")
	assert_true(chart.courses["normal"].has_branch())
	for k in ["oni", "hard", "easy"]:
		assert_false(chart.courses[k].has_branch(), k)
		assert_eq(chart.courses[k].paths.keys(), ["N"], k)


func _points(name: String, course: String) -> Array:
	var out := []
	for bp in _course(name, course).branch_points:
		out.append([bp.kind, bp.e, bp.m])
	return out


func test_branch_points_p() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_j.tja"):
		return
	var b := _points("chart_a", "oni")
	assert_eq(b.size(), 6)
	for p in b:
		assert_eq(p, ["p", 80.0, 80.0])
	assert_eq(_points("chart_j", "normal"), [["p", 75.0, 90.0], ["p", 75.0, 90.0]])


func test_branch_point_r() -> void:
	if PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	assert_eq(_points("chart_e", "oni"), [["r", 1.0, 2.0]])


func test_per_path_counts() -> void:
	if PrivateFixtures.missing(self, "tja/chart_j.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_a.tja"):
		return
	var cases := [
		["chart_j", "normal", 84, 87, 87],
		["chart_e", "oni", 604, 649, 661],
		["chart_c", "oni", 574, 569, 576],
		["chart_a", "oni", 441, 441, 514],
	]
	for c in cases:
		var course := _course(c[0], c[1])
		var got := [course.hit_count(course.paths["N"]), course.hit_count(course.paths["E"]), course.hit_count(course.paths["M"])]
		assert_eq(got, [c[2], c[3], c[4]], c[0])


func test_branch_without_branchend() -> void:
	if PrivateFixtures.missing(self, "tja/chart_c.tja"):
		return
	var course := _course("chart_c", "oni")
	assert_eq(course.branch_points.size(), 1)
	assert_eq([course.branch_points[0].kind, course.branch_points[0].e, course.branch_points[0].m], ["p", 50.0, 90.0])
	for k in ["N", "E", "M"]:
		assert_eq(course.paths[k].bars.size(), 64, k)


func test_branch_points_align_with_bars() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_j.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	for c in [["chart_a", "oni"], ["chart_j", "normal"], ["chart_c", "oni"], ["chart_e", "oni"]]:
		var course := _course(c[0], c[1])
		for bp in course.branch_points:
			assert_almost_eq(bp.time, course.paths["N"].bars[bp.bar].time, 1e-9, c[0])


func _sections(course: TjaChart.Course) -> Array:
	var out := []
	for k in ["N", "E", "M"]:
		var n := 0
		for b in course.paths[k].bars:
			if b.section:
				n += 1
		out.append(n)
	return out


func test_sections_per_path() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_j.tja"):
		return
	# 段尾 #SECTION（#M 之後、下一個 #BRANCHSTART 之前）帶到三條路線
	assert_eq(_sections(_course("chart_a", "oni")), [6, 6, 6])
	assert_eq(_sections(_course("chart_j", "normal")), [2, 2, 2])


func test_balloon_per_branch_lists() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja"):
		return
	var course := _course("chart_a", "oni")
	for k in ["N", "E", "M"]:
		assert_eq(_balloons(course.paths[k]), [7, 7, 7, 7, 10], k)


func test_balloon_file_order_with_branches() -> void:
	if PrivateFixtures.missing(self, "tja/chart_c.tja"):
		return
	var course := _course("chart_c", "oni")
	assert_eq(_balloons(course.paths["M"]), [15, 13, 66])
	assert_eq(_balloons(course.paths["N"]), [15, 13, 66])
	assert_eq(_balloons(course.paths["E"]), [15, 13, 66, 7])


func _times(p: TjaChart.Path) -> Array:
	var out := []
	for n in p.notes:
		out.append(snappedf(n.time, 1e-6))
	return out


func test_branchend_syncs_to_longest_lane() -> void:
	# E 有 2 小節、N/M 各 1 小節；M 段尾的 BPMCHANGE 套到三條
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n1,\n#M\n1,\n#BPMCHANGE 120\n#BRANCHEND\n1,\n1,\n#END\n")
	var course: TjaChart.Course = c.courses["oni"]
	assert_eq(_times(course.paths["N"]), [0.0, 8.0, 10.0])
	assert_eq(_times(course.paths["E"]), [0.0, 4.0, 8.0, 10.0])
	assert_eq(_times(course.paths["M"]), [0.0, 8.0, 10.0])
	assert_eq(course.paths["N"].notes[-1].bpm, 120.0)


func test_next_branchstart_syncs_lanes() -> void:
	# #M 段尾的 BPMCHANGE 要成為下一段的共通 BPM
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n#M\n1,\n#BPMCHANGE 120\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n#M\n1,\n#BRANCHEND\n1,\n#END\n")
	var course: TjaChart.Course = c.courses["oni"]
	for k in ["N", "E", "M"]:
		assert_eq(_times(course.paths[k]), [0.0, 4.0, 6.0], k)
	assert_almost_eq(course.branch_points[1].time, 4.0, 1e-9)


func test_only_n_block_leaves_em_empty() -> void:
	# 區塊只寫 #N → E/M 沒有音符，但之後的共通段時間一致
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,50,90\n#N\n1,\n1,\n#BRANCHEND\n2,\n#END\n")
	var course: TjaChart.Course = c.courses["oni"]
	assert_eq(_times(course.paths["N"]), [0.0, 4.0, 8.0])
	assert_eq(_times(course.paths["E"]), [8.0])
	assert_eq(_times(course.paths["M"]), [8.0])


func test_tail_section_reaches_all_paths() -> void:
	# #SECTION 寫在 #M 段尾 → 三條路線下一小節都有 section
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n#M\n1,\n#SECTION\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n#M\n1,\n#BRANCHEND\n#END\n")
	for k in ["N", "E", "M"]:
		assert_true(c.courses["oni"].paths[k].bars[1].section, k)


func test_longest_is_per_block() -> void:
	# 第一區塊 N 長（3 小節，0–12 秒）、第二區塊 E 長（2 小節，12–20 秒）：累計小節 N=4 > E=3，要取本區塊的 E
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,50,90\n#N\n1,\n1,\n1,\n#E\n1,\n#M\n1,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n1,\n1,\n#M\n1,\n#BRANCHEND\n2,\n#END\n")
	for k in ["N", "E", "M"]:
		assert_almost_eq(c.courses["oni"].paths[k].notes[-1].time, 20.0, 1e-9, k)


func test_branch_points_are_bar_starts_on_every_path() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_j.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	for c in [["chart_a", "oni"], ["chart_j", "normal"], ["chart_c", "oni"], ["chart_e", "oni"]]:
		var course := _course(c[0], c[1])
		for bp in course.branch_points:
			for k in ["N", "E", "M"]:
				var found := false
				for b in course.paths[k].bars:
					if absf(b.time - bp.time) < 1e-6:
						found = true
				assert_true(found, "%s %s bp %d" % [c[0], k, bp.bar])
