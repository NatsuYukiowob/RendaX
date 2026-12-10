extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_a＝6 個分岐（p,80,80）與 6 個 #SECTION、有 BALLOONNOR/EXP/MAS、OFFSET -1.717

# 第 0 小節 4 顆（0–3 秒）、第 1 小節空（4 秒，結算點）、第 2 小節分岐（8 秒）
const P := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n0,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n1,\n#END\n"


func _judge(text: String) -> Judge:
	return Judge.new(TjaParser.parse(text).courses["oni"])


func _type_at(j: Judge, t: float) -> int:
	return j.playlist.notes[j.playlist.index_at(t)].type


func test_branch_by_precision() -> void:
	for c in [[[0, 1, 2, 3], 3], [[0, 1], 2], [[], 1]]:
		var j := _judge(P)
		for i in c[0]:
			j.hit(float(i), Judge.DON)
		j.update(5.0)
		assert_eq(_type_at(j, 8.0), c[1], str(c[0]))
		assert_eq(j.current_path(8.0), ["N", "E", "M"][c[1] - 1])


func test_not_evaluated_before_eval_time() -> void:
	var j := _judge(P)
	for i in 4:
		j.hit(float(i), Judge.DON)
	j.update(3.9)
	assert_eq(j.current_path(8.0), "N")


func test_branch_by_roll() -> void:
	var r := "BPM:60\nCOURSE:Oni\n#START\n5008,\n0,\n#BRANCHSTART r,5,10\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n#END\n"
	for c in [[10, "M"], [6, "E"], [4, "N"]]:
		var j := _judge(r)
		for i in c[0]:
			j.hit(0.1 + i * 0.2, Judge.DON)
		j.update(5.0)
		assert_eq(j.current_path(8.0), c[1], str(c[0]))


func test_section_resets_counts() -> void:
	# 第 0 小節 4 顆全漏、第 1 小節 #SECTION 後 4 顆全良、第 2 小節空（結算點 8 秒）、第 3 小節分岐
	# 不歸零 → 50% → E；歸零 → 100% → M
	var s := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n#SECTION\n1111,\n0,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n#END\n"
	var j := _judge(s)
	for i in 4:
		j.hit(4.0 + i, Judge.DON)
	j.update(9.0)
	assert_eq(j.current_path(12.0), "M")


func test_section_on_eval_bar_resets_after_evaluation() -> void:
	# 每小節 #SECTION＋#BRANCHSTART，結算點＝上一個分岐小節＝歸零點；同時刻先結算再歸零
	var s := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n"
	for k in 3:
		s += "#SECTION\n#BRANCHSTART p,75,90\n#N\n1111,\n#E\n1111,\n#M\n3333,\n"
	s += "#BRANCHEND\n#END\n"
	var j := _judge(s)
	var i := 0
	while i < j.playlist.notes.size():
		j.update(j.playlist.notes[i].time)
		var n := j.playlist.notes[i]
		j.hit(n.time, Judge.DON)
		i += 1
	j.update(100.0)
	assert_eq(j.current_path(4.0), "N")   # 第一個分岐：結算窗 [−∞, 0) 沒有音符
	assert_eq(j.current_path(8.0), "M")
	assert_eq(j.current_path(12.0), "M")


func test_adjacent_branch_points() -> void:
	# 兩個分岐點只隔 1 小節：第二個的結算點不早於第一個分岐點
	var a := "BPM:60\nCOURSE:Oni\n#START\n1111,\n0,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n#END\n"
	var j := _judge(a)
	for i in 4:
		j.hit(float(i), Judge.DON)
	j.update(5.0)
	assert_eq(j.current_path(8.0), "M")
	j.hit(8.0, Judge.DON)
	j.update(9.0)
	assert_eq(j.current_path(12.0), "M")


func test_frozen_and_manual_switch() -> void:
	var j := _judge(P)
	j.request_path("E", 1.0)       # 下一小節（4 秒）起改走 E
	assert_true(j.practice)
	assert_true(j.frozen)
	for i in 4:
		j.hit(float(i), Judge.DON)
	j.update(5.0)
	assert_eq(j.current_path(8.0), "E")
	assert_eq(_type_at(j, 8.0), 2)


func test_fixture_perfect_play_goes_master() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja"):
		return
	var course: TjaChart.Course = TjaParser.load_file(PrivateFixtures.path("tja/chart_a.tja")).courses["oni"]
	var j := Judge.new(course)
	var i := 0
	while i < j.playlist.notes.size():
		j.update(j.playlist.notes[i].time)
		var n := j.playlist.notes[i]   # update 可能切換路線，重讀
		if n.type >= 1 and n.type <= 4:
			j.hit(n.time, Judge.DON if n.type in [1, 3] else Judge.KA)
		i += 1
	j.update(1e9)
	var hits := 0
	for n in j.playlist.notes:
		if n.type >= 1 and n.type <= 4:
			hits += 1
	assert_eq(j.summary().good, hits)
	assert_eq(j.summary().bad, 0)
	assert_eq(j.summary().crown, "perfect")


func test_hit_before_update_runs_due_branch() -> void:
	# r 分岐：黃條 0–7.917 秒、分岐點 8 秒（結算點 7.917）。同一幀先處理輸入、後 update：
	# 7.98 秒的打擊要打在 M 的音符上，不能打到 N 的舊音符
	var s := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n5,\n" + "0".repeat(47) + "8,\n#BRANCHSTART r,1,2\n#N\n1,\n#E\n1,\n#M\n3,\n#BRANCHEND\n#END\n"
	var j := _judge(s)
	for t in [0.5, 1.0, 1.5]:
		j.hit(t, Judge.DON)
	j.update(7.85)
	assert_eq(j.hit(7.98, Judge.DON), Judge.Hit.GOOD)
	assert_eq(j.current_path(8.0), "M")
	j.update(9.0)
	assert_eq(j.summary().bad, 0)
	assert_eq(j.summary().good, 1)


# ── 分岐結算只由時間決定（呼叫節奏無關） ─────────────────────────────
# 結算點 ev 之前漏打的音符，不可窗在 ev 之後才到期 → 結算時還沒放過去、不算不可；
# 一幀跨過到期時刻也一樣（改前會被算成不可，路線從達人掉到玄人）。

## [每幀秒數, 相位]；每幀秒數 0 ＝中間完全不 update()，只有 hit() 與最後一次 update
const CADENCES := [[0.001, 0.0], [1.0 / 60.0, 0.0], [1.0 / 30.0, 0.0], [0.1, 0.0], [0.1, 0.03], [0.1, 0.048], [0.1, 0.07], [0.25, 0.01], [0.0, 0.0]]

# 第 0 小節：咚 0、咚 3.9375（漏打，不可窗到期 4.0455）；第 1 小節 5／6／7 秒；分岐點 8 秒、結算點 4 秒
# 只數 0 → 100% → M；把 3.9375 算成不可 → 50% → E
const STRADDLE := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1%s1,\n0111,\n#BRANCHSTART p,50,90\n#N\n1111,\n#E\n2222,\n#M\n1212,\n#BRANCHEND\n1111,\n#END\n"


## 照節奏驅動：每幀先送 (上一幀, t] 的打擊、再 update(t)（PlaySession 的順序）；pre_update 時每一下 hit 前先 update(同一刻)
func _play(j: Judge, dt: float, off: float, hits: Array, pre_update: bool, from := -1.0, until := 20.0) -> void:
	var k := 0
	var f := 0
	while dt > 0.0:
		var t := from + off + f * dt
		if t > until:
			break
		while k < hits.size() and hits[k] <= t:
			if pre_update:
				j.update(hits[k])
			j.hit(hits[k], Judge.DON)
			k += 1
		j.update(t)
		f += 1
	while k < hits.size() and hits[k] <= until:
		if pre_update:
			j.update(hits[k])
		j.hit(hits[k], Judge.DON)
		k += 1
	j.update(until)


func _outcome(j: Judge, at: Array) -> Array:
	var out := []
	for t in at:
		out.append(j.current_path(t))
	var s := j.summary()
	out.append_array([s.good, s.ok, s.bad, s.max_combo, s.gauge, s.score])
	return out


## 每種節奏 × 有沒有先 update 都跑一次：路線要是 want，整份結果要跟每 1ms 的一樣
func _assert_cadence_free(text: String, hits: Array, at: Array, want: Array, prep := Callable()) -> void:
	var ref := []
	for pre in [false, true]:
		for c in CADENCES:
			var j := _judge(text)
			if prep.is_valid():
				prep.call(j)
			_play(j, c[0], c[1], hits, pre)
			var got := _outcome(j, at)
			var label := "dt=%s off=%s pre_update=%s" % [c[0], c[1], pre]
			assert_eq(got.slice(0, at.size()), want, label)
			if ref.is_empty():
				ref = got
			assert_eq(got, ref, label)


func test_branch_ignores_miss_expiring_after_eval_time() -> void:
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 5.0, 6.0, 7.0], [9.0], ["M"])


func test_branch_cadence_free_two_consecutive_points() -> void:
	# 第 1 小節 #SECTION：咚 5、咚 7.9375（漏打，到期 8.0455）。分岐點 8 秒（結算 4 秒）、12 秒（結算 8 秒）
	var s := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1%s1,\n#SECTION\n%s1%s1,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n1,\n#END\n"
	s = s % ["0".repeat(62), "0".repeat(16), "0".repeat(46)]
	_assert_cadence_free(s, [0.0, 5.0], [9.0, 13.0], ["M", "M"])  # 兩個都是 100%，留在 M
	_assert_cadence_free(s, [0.0], [9.0, 13.0], ["M", "N"])  # 第二個：5 秒漏打（到期 5.108）算、7.9375 不算 → 0%
	# 沒有 #SECTION、第 1 小節只有 7.9375：一次 update 跨過兩個結算點時（只靠 hit 那組），第二個結算前也只補判到 8 秒
	# 第二個：0 良、3.9375 不可（到期 4.0455）、7.9375 不算 → 50% → E；算進去 → 33% → N
	var s2 := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1%s1,\n%s1,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHSTART p,50,90\n#N\n1,\n#E\n2,\n#M\n3,\n#BRANCHEND\n1,\n#END\n"
	_assert_cadence_free(s2 % ["0".repeat(62), "0".repeat(63)], [0.0], [9.0, 13.0], ["M", "E"])


func test_branch_cadence_free_with_roll_before_eval_time() -> void:
	# 第 0 小節：黃條 0–2 秒、咚 3、咚 3.9375（漏打）；p 條件不看連打，連打打點只是夾在中間的輸入
	var bar := "5" + "0".repeat(31) + "8" + "0".repeat(15) + "1" + "0".repeat(14) + "1"
	var hits := []
	for i in 19:
		hits.append(0.1 * (i + 1))
	hits.append_array([3.0, 5.0, 6.0, 7.0])
	var text := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n%s,\n0111,\n#BRANCHSTART p,50,90\n#N\n1111,\n#E\n2222,\n#M\n1212,\n#BRANCHEND\n1111,\n#END\n" % bar
	_assert_cadence_free(text, hits, [9.0], ["M"])


func test_branch_roll_condition_cadence_free() -> void:
	# r 條件：黃條 4–7.9375 秒，結算點＝黃條結束 7.9375；之前 6 下 → E，結算那一刻的那下不算
	# 分岐後放咔：7.9375 的咚不能被 8 秒的音符吃掉，要落在黃條上
	var s := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1,\n5%s8,\n#BRANCHSTART r,6,10\n#N\n2,\n#E\n2,\n#M\n4,\n#BRANCHEND\n#END\n" % "0".repeat(62)
	_assert_cadence_free(s, [4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 7.9375], [9.0], ["E"])
	_assert_cadence_free(s, [4.5, 5.0, 5.5, 6.0, 6.5, 7.9375], [9.0], ["N"])


func test_branch_eval_tie_hit_at_eval_time_not_counted() -> void:
	# 3.9375 那顆在結算點 4.0 那一刻打（誤差 62.5ms ＝可）：結算先、打擊後 → 只數 0 那顆 → 100% → M（算進去是 75% → E）
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 4.0, 5.0, 6.0, 7.0], [9.0], ["M"])


func test_branch_eval_tie_miss_expiring_at_eval_time_not_counted() -> void:
	# speed 調到 3.9375 的不可窗剛好在 4.0 到期（浮點也剛好相等）：那一刻還沒放過去 → 不算 → M
	var speed := 0.0625 / 0.108
	var probe := _judge(STRADDLE % "0".repeat(62))
	assert_eq(probe.playlist.notes[1].time + Rules.windows("oni")[2] * speed, 4.0)
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 5.0, 6.0, 7.0], [9.0], ["M"], func(j: Judge) -> void: j.speed = speed)


func test_branch_counts_miss_expiring_just_before_eval_time() -> void:
	# 3.9375 那顆的不可窗在結算點 4.0 之前 1ms 到期：結算時已放過去 → 算不可。
	# 到期 ＝ 3.9375 ＋ 0.108 × speed ＝ 3.999 → speed ＝ 0.0615 / 0.108（≈0.5694）
	# 1 良（0 那顆）＋ 1 不可 → 50% → E；若不算進去 → 100% → M
	var speed := 0.0615 / 0.108
	var probe := _judge(STRADDLE % "0".repeat(62))
	assert_almost_eq(probe.playlist.notes[1].time + Rules.windows("oni")[2] * speed, 3.999, 1e-9)
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 5.0, 6.0, 7.0], [9.0], ["E"], func(j: Judge) -> void: j.speed = speed)


func test_branch_counts_miss_expiring_0_1ms_before_eval_time() -> void:
	# 同上，早 0.1ms：到期 ＝ 3.9375 ＋ 0.108 × speed ＝ 3.9999 → speed ＝ 0.0624 / 0.108
	var speed := 0.0624 / 0.108
	var probe := _judge(STRADDLE % "0".repeat(62))
	assert_almost_eq(probe.playlist.notes[1].time + Rules.windows("oni")[2] * speed, 3.9999, 1e-9)
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 5.0, 6.0, 7.0], [9.0], ["E"], func(j: Judge) -> void: j.speed = speed)


func test_branch_frozen_cadence_free() -> void:
	# 練習模式手動切到 E：自動分岐不動，跟節奏無關
	_assert_cadence_free(STRADDLE % "0".repeat(62), [0.0, 5.0, 6.0, 7.0], [9.0], ["E"], func(j: Judge) -> void: j.request_path("E", 1.0))


func test_branch_seek_across_and_back_cadence_free() -> void:
	var text := STRADDLE % "0".repeat(62)
	var ref := []
	for pre in [false, true]:
		for c in CADENCES:
			var label := "dt=%s off=%s pre_update=%s" % [c[0], c[1], pre]
			# 先演過分岐點（M），seek 到分岐後再拉回開頭重打一次：凍結，路線不再變
			var j := _judge(text)
			_play(j, c[0], c[1], [0.0, 5.0, 6.0, 7.0], pre, -1.0, 10.0)
			assert_eq(j.current_path(9.0), "M", label)
			j.seek(9.0)
			j.seek(1.0)
			_play(j, c[0], c[1], [5.0, 6.0, 7.0], pre, -1.0, 20.0)
			# 還沒到結算點就 seek 跳過分岐點：從沒結算 → N
			var k := _judge(text)
			_play(k, c[0], c[1], [0.0], pre, -1.0, 2.0)
			k.seek(9.0)
			_play(k, c[0], c[1], [], pre, 9.0, 20.0)
			var got := _outcome(j, [9.0]) + _outcome(k, [9.0])
			assert_eq([got[0], got[7]], ["M", "N"], label)
			if ref.is_empty():
				ref = got
			assert_eq(got, ref, label)
