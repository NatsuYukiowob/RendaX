extends GutTest

# BPM 60、一小節 4 秒：氣球 1~3 秒（"0708,"），打數 4
const TJA := "BPM:60\nCOURSE:Oni\nBALLOON:4\n#START\n0708,\n#END\n"
const BROKE := 2.0
const MISS := 1.5


func _judge(text := TJA) -> Judge:
	return Judge.new(TjaParser.parse(text).courses["oni"])


func _at(j: Judge, now: float) -> Dictionary:
	return BalloonShow.pick(j.playlist.notes, j, now, BROKE, MISS)


func test_nothing_before_the_balloon() -> void:
	assert_eq(_at(_judge(), 0.9)["phase"], BalloonShow.Phase.NONE)


func test_breaking_starts_on_the_first_hit_counts_down_and_inflates() -> void:
	# 對話框與咚醬是第一下打中那幀才出現（之前是氣球一開始就演）
	var j := _judge()
	assert_eq(_at(j, 1.0)["phase"], BalloonShow.Phase.NONE, "還沒打不演")
	j.hit(1.2, Judge.DON)
	var s := _at(j, 1.2)
	assert_eq(s["phase"], BalloonShow.Phase.BREAKING)
	assert_eq(s["remaining"], 3)
	assert_eq(s["inflate"], 1, "1×6÷4")
	j.hit(1.3, Judge.DON)
	j.hit(1.4, Judge.DON)
	s = _at(j, 1.5)
	assert_eq(s["remaining"], 1)
	assert_eq(s["inflate"], 4, "3×6÷4 ＝ 4.5 捨去；最後一下前還沒到炸開那格")


func test_inflate_matches_the_table() -> void:
	# 兩顆氣球每一下的格子（4 下：1、3、4；8 下：0、1、2、3、3、4、5）
	assert_eq([1, 2, 3].map(func(h: int) -> int: return BalloonShow.inflate_of(h, 4)), [1, 3, 4])
	assert_eq([1, 2, 3, 4, 5, 6, 7].map(func(h: int) -> int: return BalloonShow.inflate_of(h, 8)), [0, 1, 2, 3, 3, 4, 5])
	assert_eq(BalloonShow.inflate_of(3, 0), 0, "打數 0 不除以 0")


func test_balloon_never_hit_shows_nothing() -> void:
	# 一下都沒打：進行中與結束後都不演
	var j := _judge()
	for now in [1.5, 2.9, 3.1]:
		assert_eq(_at(j, now)["phase"], BalloonShow.Phase.NONE, "%.1f 秒" % now)


func test_pop_plays_broke_from_the_popping_hit() -> void:
	var j := _judge()
	for t in [1.1, 1.2, 1.3, 1.4]:
		j.hit(t, Judge.DON)
	var s := _at(j, 1.9)
	assert_eq(s["phase"], BalloonShow.Phase.BROKE)
	assert_almost_eq(float(s["age"]), 0.5, 1e-9)
	assert_eq(_at(j, 1.4 + BROKE + 0.01)["phase"], BalloonShow.Phase.NONE, "演完就收")


func test_unfinished_balloon_plays_miss_from_its_end() -> void:
	var j := _judge()
	j.hit(1.5, Judge.DON)
	var s := _at(j, 3.25)
	assert_eq(s["phase"], BalloonShow.Phase.MISS)
	assert_almost_eq(float(s["age"]), 0.25, 1e-9)
	assert_eq(_at(j, 3.0 + MISS + 0.01)["phase"], BalloonShow.Phase.NONE)


func test_balloon_without_count_breaks_on_first_hit() -> void:
	# balloon == 0（#BALLOON 數量不足）當成需要 1 下（Rules.balloon_need）：第一下就打破、照打破演
	var text := "BPM:60\nCOURSE:Oni\n#START\n0708,\n#END\n"
	var j := _judge(text)
	assert_eq(j.playlist.notes[0].balloon, 0, "fixture 要是 0 打數")
	assert_true(BalloonShow.has_breakable(j), "要載氣球素材")
	assert_eq(_at(j, 1.4)["phase"], BalloonShow.Phase.NONE, "還沒打")
	j.hit(1.5, Judge.DON)
	var s := _at(j, 1.6)
	assert_eq(s["phase"], BalloonShow.Phase.BROKE)
	assert_almost_eq(float(s["age"]), 0.1, 1e-9)
	# 一下都沒打：同一般氣球，進行中與結束都不演
	var k := _judge(text)
	assert_eq(_at(k, 1.5)["phase"], BalloonShow.Phase.NONE)
	assert_eq(_at(k, 3.2)["phase"], BalloonShow.Phase.NONE)


func test_next_balloon_takes_over_a_running_miss() -> void:
	# 第一顆 1~3 秒沒打完（失敗演到 4.5），第二顆 4 秒就開始 → 換演第二顆
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:4,4\n#START\n00700080,\n70008000,\n#END\n")
	j.hit(1.5, Judge.DON)
	j.hit(4.05, Judge.DON)
	assert_eq(_at(j, 3.5)["phase"], BalloonShow.Phase.MISS, "第二顆開始前演第一顆的失敗")
	var s := _at(j, 4.1)
	assert_eq(s["phase"], BalloonShow.Phase.BREAKING)
	assert_eq(s["note"], j.playlist.notes[1])


func test_seek_back_replays_the_balloon() -> void:
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:1\n#START\n1111,\n0700,\n0008,\n#END\n")
	j.hit(5.1, Judge.DON)
	assert_eq(_at(j, 5.2)["phase"], BalloonShow.Phase.BROKE)
	j.seek(4.5)
	assert_eq(_at(j, 5.15)["phase"], BalloonShow.Phase.NONE, "拉回去之後打數清掉，還沒打不演")
	j.hit(5.2, Judge.DON)
	assert_eq(_at(j, 5.3)["phase"], BalloonShow.Phase.BROKE, "重新打破")


func test_broke_holds_when_clock_pulls_back_before_pop() -> void:
	# 打破後時鐘被拉回到 pop 前（SongClock 誤差超過 RESYNC 時錨點往回跳）：仍是打破後、年齡 0，
	# 不退回吹氣中（那會畫出打數到不了的第 6 格與剩 1 下）。打數 0 與 BALLOON:4 各一顆
	for c: Array in [["BPM:60\nCOURSE:Oni\n#START\n0708,\n#END\n", [1.5]], [TJA, [1.1, 1.2, 1.3, 1.4]]]:
		var j := _judge(c[0])
		for t: float in c[1]:
			j.hit(t, Judge.DON)
		var pop: float = c[1][-1]
		assert_almost_eq(j.popped_at(j.playlist.notes[0]), pop, 1e-9, "前提：在最後一下打破")
		var s := _at(j, pop - 0.001)
		assert_eq(s["phase"], BalloonShow.Phase.BROKE, "pop %.1f 前 1ms" % pop)
		assert_eq(float(s.get("age", -1.0)), 0.0, "年齡夾 0")
