extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_g＝只有 hard、有負的 #DELAY 與大量 BPMCHANGE

const S := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n1111,\n1111,\n#END\n"


func _judge(text: String) -> Judge:
	return Judge.new(TjaParser.parse(text).courses["oni"])


func test_seek_aligns_to_bar_and_preroll() -> void:
	var j := _judge(S)
	var plan := j.seek(9.5)
	assert_eq(plan.bar_time, 8.0)
	assert_eq(plan.start_time, 4.0)
	assert_true(j.practice)
	assert_true(j.frozen)


func test_seek_first_bar_preroll() -> void:
	var plan := _judge(S).seek(1.0)
	assert_eq(plan.bar_time, 0.0)
	assert_eq(plan.start_time, -4.0)


func test_seek_marks_skipped_and_resets() -> void:
	var j := _judge(S)
	for i in 6:
		j.hit(float(i), Judge.DON)
	j.seek(4.5)
	var notes := j.playlist.notes
	assert_eq(j.result_of(notes[3]), Judge.Res.SKIPPED)
	assert_eq(j.result_of(notes[4]), Judge.Res.NONE)
	assert_eq(j.summary().combo, 0)
	assert_eq(j.summary().good, 0)
	assert_eq(j.hit(4.0, Judge.DON), Judge.Hit.GOOD)
	assert_eq(j.summary().crown, "")


func test_seek_resets_roll_in_progress() -> void:
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:5\n#START\n7000,\n0008,\n1,\n#END\n")
	j.hit(0.1, Judge.DON)
	j.seek(4.5)
	assert_eq(j.roll_hits_of(j.playlist.notes[0]), 0)
	assert_eq(j.result_of(j.playlist.notes[0]), Judge.Res.SKIPPED)
	assert_eq(j.hit(4.5, Judge.DON), Judge.Hit.EMPTY)


func test_seek_back_clears_pop_time() -> void:
	# 練習時拉回氣球之前，那顆氣球要能重打、重新炸一次
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:1\n#START\n1111,\n0700,\n0008,\n#END\n")
	var balloon := j.playlist.notes[4]
	j.hit(5.1, Judge.DON)
	assert_almost_eq(j.popped_at(balloon), 5.1, 1e-9)
	j.seek(4.5)
	assert_lt(j.popped_at(balloon), 0.0)
	assert_eq(j.hit(5.2, Judge.DON), Judge.Hit.POP)
	assert_almost_eq(j.popped_at(balloon), 5.2, 1e-9)


func test_seek_negative_delay_bar() -> void:
	if PrivateFixtures.missing(self, "tja/chart_g.tja"):
		return
	var course: TjaChart.Course = TjaParser.load_file(PrivateFixtures.path("tja/chart_g.tja")).courses["hard"]
	var j := Judge.new(course)
	var bars := j.playlist.bars
	var plan := j.seek(bars[44].time + 0.01)
	assert_lte(plan.start_time, plan.bar_time)
	assert_lte(plan.bar_time, bars[44].time + 0.01)
	for t in [bars[43].time, bars[45].time + 0.01]:
		var p := j.seek(t)
		assert_lte(p.start_time, p.bar_time)
		assert_lte(p.bar_time, t)


func test_seek_back_over_reordered_section_matches_fresh() -> void:
	# 小節 1（4 秒起）有「咔漏打、緊接的咚在咔的窗到期前打中」。整段打過、跳到小節 2、再拉回小節 1 重打：
	# 連段與魂槽要等於「一開始就 seek 到小節 1、照同樣輸入打」
	var text := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n121%s,\n1111,\n#END\n" % "0".repeat(61)
	var again := [4.0, 4.125, 8.0, 9.0, 10.0, 11.0]
	var j := _judge(text)
	for t: float in [0.0, 1.0, 2.0, 3.0, 4.0, 4.125]:
		j.hit(t, Judge.DON)
	j.update(5.0)
	j.seek(8.5)
	j.hit(8.0, Judge.DON)
	j.hit(9.0, Judge.DON)
	j.update(9.5)
	j.seek(4.5)
	for t: float in again:
		j.hit(t, Judge.DON)
	j.update(20.0)
	var fresh := _judge(text)
	fresh.seek(4.5)
	for t: float in again:
		fresh.hit(t, Judge.DON)
	fresh.update(20.0)
	var a := j.summary()
	var b := fresh.summary()
	assert_eq([a.combo, a.max_combo], [4, 4], "照登記順序：咚 咚 斷連，再 4 顆")
	assert_eq([a.score, a.good, a.ok, a.bad, a.combo, a.max_combo, a.gauge, a.cleared, a.crown],
		[b.score, b.good, b.ok, b.bad, b.combo, b.max_combo, b.gauge, b.cleared, b.crown])
