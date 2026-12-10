extends GutTest

const BR := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n0,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n1,\n#END\n"


func _course(text: String) -> TjaChart.Course:
	return TjaParser.parse(text).courses["oni"]


func _types(p: Playlist) -> Array:
	var out := []
	for n in p.notes:
		out.append(n.type)
	return out


func test_windows_and_norma() -> void:
	assert_eq(Rules.windows("oni"), PackedFloat64Array([0.025, 0.075, 0.108]))
	assert_eq(Rules.windows("ura"), PackedFloat64Array([0.025, 0.075, 0.108]))
	assert_eq(Rules.windows("hard"), PackedFloat64Array([0.025, 0.075, 0.108]))
	assert_eq(Rules.windows("easy"), PackedFloat64Array([0.041, 0.108, 0.125]))
	assert_eq(Rules.windows("normal"), PackedFloat64Array([0.041, 0.108, 0.125]))
	assert_eq([Rules.norma("easy"), Rules.norma("normal"), Rules.norma("hard"), Rules.norma("oni"), Rules.norma("ura")], [60.0, 70.0, 70.0, 80.0, 80.0])


## 三個步長逐一比（容許 1e-12；PackedFloat64Array 直接比會把 −0.0 與 0.0、14.28÷2 與 7.14 的末位當成不同）
func _assert_steps(got: PackedFloat64Array, want: Array, msg := "") -> void:
	assert_eq(got.size(), 3, msg)
	for i in 3:
		assert_almost_eq(got[i], float(want[i]), 1e-12, "%s [%d] %s" % [msg, i, got])


func test_gauge_steps_by_level() -> void:
	# 良截到小數兩位、可＝良÷2、不可＝−damage×良（導出值不再截）
	_assert_steps(Rules.gauge_steps(10, 10), [13.33, 6.665, -26.66])    # 100/7.5＝13.333…
	_assert_steps(Rules.gauge_steps(8, 10), [14.28, 7.14, -8.925])      # 100/7＝14.285…
	_assert_steps(Rules.gauge_steps(5, 10), [14.14, 7.07, -8.8375])     # 100/7.07＝14.144…


func test_gauge_steps_reference_chart() -> void:
	# 711 顆、LEVEL 10：100/(711×0.75)＝0.18753 → 良 0.18、可 0.09、不可 −0.36。
	# 「各自截」會是 −0.37，所以不可是從截過的良導出
	_assert_steps(Rules.gauge_steps(10, 711), [0.18, 0.09, -0.36])


func test_trunc_hundredths_boundaries() -> void:
	assert_eq(Rules.trunc_hundredths(0.18753), 0.18)
	assert_eq(Rules.trunc_hundredths(13.3333), 13.33)
	assert_eq(Rules.trunc_hundredths(0.0099), 0.0)
	# 剛好兩位的值不可以掉一格：0.29×100＝28.999…、0.57×100＝56.999…、0.58×100＝57.999…（浮點）
	for x: float in [0.18, 0.29, 0.57, 0.58, 1.0, 13.33]:
		assert_eq(Rules.trunc_hundredths(x), x, str(x))


func test_gauge_step_zero_for_huge_charts() -> void:
	# 截兩位的副作用照實保留（不加下限）：13334 顆、LEVEL 10 → 良 0.009999… → 0
	_assert_steps(Rules.gauge_steps(10, 13334), [0.0, 0.0, 0.0])
	assert_gt(Rules.gauge_steps(10, 13333)[0], 0.0, "13333 顆還是 0.01")


func test_shinuchi_values() -> void:
	var p := _course("BPM:60\nCOURSE:Oni\n#START\n1111,\n111,\n#END\n").master()
	assert_eq(Rules.shinuchi_good(p), 142860)
	assert_eq(Rules.shinuchi_ok(142860), 71430)
	# 氣球 5 打、長 1 秒（16.6 打上限 16 → 取 5）
	var b := _course("BPM:60\nCOURSE:Oni\nBALLOON:5\n#START\n1111,\n1117,\n8000,\n#END\n").master()
	assert_eq(Rules.shinuchi_good(b), 142790)
	# 氣球打數 0（#BALLOON 數量不足）當成 1 下：(1,000,000 − 100)／7 → 142850
	var z := _course("BPM:60\nCOURSE:Oni\n#START\n1111,\n1117,\n8000,\n#END\n").master()
	assert_eq(z.notes[7].balloon, 0, "前提")
	assert_eq(Rules.shinuchi_good(z), 142850)
	# 黃條 2 秒
	var r := _course("BPM:60\nCOURSE:Oni\n#START\n1111,\n1115,\n0800,\n#END\n").master()
	assert_eq(Rules.shinuchi_good(r), 142390)


func test_choose() -> void:
	var bp := TjaChart.BranchPoint.new()
	bp.kind = "p"
	bp.e = 50.0
	bp.m = 90.0
	assert_eq(BranchEvaluator.choose(bp, 4, 0, 0, 0), "M")
	assert_eq(BranchEvaluator.choose(bp, 2, 0, 2, 0), "E")
	assert_eq(BranchEvaluator.choose(bp, 0, 2, 2, 0), "N")
	assert_eq(BranchEvaluator.choose(bp, 0, 0, 0, 0), "N")
	bp.kind = "r"
	bp.e = 5.0
	bp.m = 10.0
	assert_eq(BranchEvaluator.choose(bp, 0, 0, 0, 10), "M")
	assert_eq(BranchEvaluator.choose(bp, 0, 0, 0, 9), "E")


func test_playlist_switch_splices_paths() -> void:
	var pl := Playlist.new(_course(BR))
	assert_eq(_types(pl), [1, 1, 1, 1, 1, 1])
	pl.switch("M", 8.0)
	assert_eq(_types(pl), [1, 1, 1, 1, 3, 1])
	assert_eq(pl.path_at(7.9), "N")
	assert_eq(pl.path_at(8.0), "M")
	pl.switch("E", 8.0)
	assert_eq(_types(pl), [1, 1, 1, 1, 2, 1])
	assert_eq(pl.bars.size(), 4)


func test_playlist_queries() -> void:
	var pl := Playlist.new(_course(BR))
	assert_eq(pl.next_bar_after(1.0), 4.0)
	assert_eq(pl.next_bar_after(4.0), 8.0)
	assert_eq(pl.index_at(2.5), 3)
	assert_eq(pl.index_at(100.0), pl.notes.size())


func test_playlist_unequal_lanes() -> void:
	# E 段比 N 段長，切到 E 後不重複、不漏
	var c := _course("BPM:60\nCOURSE:Oni\n#START\n0,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n2,\n#M\n3,\n#BRANCHEND\n1,\n#END\n")
	var pl := Playlist.new(c)
	pl.switch("E", 4.0)
	var times := []
	for n in pl.notes:
		times.append(n.time)
	assert_eq(_types(pl), [2, 2, 1])
	assert_eq(times, [4.0, 8.0, 12.0])


func test_bar_at_takes_the_last_bar_not_later_than_t() -> void:
	# 「對齊到 ≤t 的最近小節起點」。BPM 120 → 小節線在 0／2／4
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n1111,\n#END\n")
	var pl := Playlist.new(chart.courses["oni"])
	assert_almost_eq(pl.bar_at(3.3), 2.0, 1e-6)
	assert_almost_eq(pl.bar_at(2.0), 2.0, 1e-6, "正好落在小節線上就是它自己")
	assert_almost_eq(pl.bar_at(-1.0), -1.0, 1e-6, "比第一條小節線還早 → 回 t 本身")
