extends GutTest

# PlayEvents：每幀比對 Judge 的狀態產生演出事件。譜面全用測試檔內的小 TJA（BPM 120 → 一拍 0.5 秒）。

const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n"


func _judge(body: String, head := "") -> Judge:
	var chart := TjaParser.parse(HEAD + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


## n 小節的 1111（4n 顆小咚，間隔 0.5 秒）
func _dons(bars: int) -> String:
	var body := ""
	for i in bars:
		body += "1111,\n"
	return body


func _of(evs: Array, type: StringName) -> Array:
	return evs.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_first_poll_primes_without_events() -> void:
	var j := _judge(_dons(2))
	j.hit(0.0, Judge.DON)
	j.hit(0.5, Judge.DON)
	var ev := PlayEvents.new()
	assert_eq(ev.poll(j, 0.6), [] as Array[Dictionary], "第一次只建快照，過去的判定不噴")
	assert_eq(ev.poll(j, 0.61), [] as Array[Dictionary], "快照之後沒有新東西也不噴")


func test_hit_event() -> void:
	var j := _judge(_dons(2))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(0.0, Judge.DON)
	var evs := ev.poll(j, 0.01)
	assert_eq(evs.size(), 1)
	var e: Dictionary = evs[0]
	assert_eq(e["type"], &"hit")
	assert_eq(e["res"], Judge.Res.GOOD)
	assert_eq(e["big"], false)
	assert_eq(e["kind"], Judge.DON)
	assert_eq(e["note"], j.playlist.notes[0])
	assert_almost_eq(float(e["t"]), 0.01, 1e-9, "t 是偵測到的那一幀，不是音符時間")


func test_hit_event_kind_follows_note_type() -> void:
	var j := _judge("4000,\n")
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(0.0, Judge.KA)
	var e: Dictionary = _of(ev.poll(j, 0.0), &"hit")[0]
	assert_eq(e["kind"], Judge.KA)
	assert_eq(e["big"], true)


func test_bad_passed_event() -> void:
	var j := _judge(_dons(1))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.update(0.2)
	var evs := ev.poll(j, 0.2)
	assert_eq(evs.size(), 1)
	assert_eq(evs[0]["type"], &"bad")
	assert_eq(evs[0]["passed"], true)
	assert_eq(evs[0]["note"], j.playlist.notes[0])


func test_bad_hit_is_not_passed() -> void:
	# oni 的可窗 75ms、不可窗 108ms → 晚 90ms 打下去是「打了但不可」
	var j := _judge(_dons(1))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	assert_eq(j.hit(0.09, Judge.DON), Judge.Hit.BAD, "前提：這一下要是不可")
	var bad := _of(ev.poll(j, 0.09), &"bad")
	assert_eq(bad.size(), 1)
	assert_eq(bad[0]["passed"], false)


func test_combo_event_every_ten() -> void:
	var j := _judge(_dons(3))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for i in 11:
		var t := i * 0.5
		j.hit(t, Judge.DON)
		var combos := _of(ev.poll(j, t), &"combo")
		if i == 9:
			assert_eq(combos.size(), 1, "第 10 顆發一筆")
			assert_eq(combos[0]["n"], 10)
		else:
			assert_eq(combos.size(), 0, "第 %d 顆不發" % (i + 1))


func test_combo_break_does_not_emit_zero() -> void:
	# combo 歸零時 0 % 10 == 0，不可當成「到 10 的倍數」
	var j := _judge(_dons(2))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(0.0, Judge.DON)
	ev.poll(j, 0.0)
	j.update(0.7)  # 0.5 那顆漏掉 → combo 歸零
	assert_eq(j.summary().combo, 0, "前提：連段斷了")
	assert_eq(_of(ev.poll(j, 0.7), &"combo").size(), 0)


func test_combo_cut_carries_the_lost_combo() -> void:
	# 斷連（咚醬的 miss_loop／combocut）：連段 >0 時被不可打斷才發，n＝斷掉前的連段；本來就是 0 的不可不發
	var j := _judge(_dons(2))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(0.0, Judge.DON)
	j.hit(0.5, Judge.DON)
	assert_eq(_of(ev.poll(j, 0.5), &"combo_cut").size(), 0, "連段 2 時不發")
	j.update(1.2)  # 1.0 那顆漏掉
	var cuts := _of(ev.poll(j, 1.2), &"combo_cut")
	assert_eq(cuts.size(), 1, "連段 2 → 0 發一筆")
	if cuts.size() == 1:
		assert_eq(cuts[0]["n"], 2, "n＝斷掉前的連段")
		assert_almost_eq(float(cuts[0]["t"]), 1.2, 1e-9, "t＝偵測到的那一幀")
	j.update(1.7)  # 1.5 那顆也漏掉：連段本來就是 0
	assert_eq(_of(ev.poll(j, 1.7), &"combo_cut").size(), 0, "連段 0 時的不可不發")


func test_gogo_edges() -> void:
	var j := _judge("1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n")
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var gogo: Array = []
	var t := 0.0
	while t <= 6.0:
		gogo.append_array(_of(ev.poll(j, t), &"gogo"))
		t += 0.25
	assert_eq(gogo.size(), 2, "開始、結束各一筆")
	assert_eq(gogo[0]["on"], true)
	assert_almost_eq(float(gogo[0]["t"]), 2.0, 1e-9, "第二小節開頭進 gogo")
	assert_eq(gogo[1]["on"], false)
	assert_almost_eq(float(gogo[1]["t"]), 4.0, 1e-9, "第三小節開頭出 gogo")


func test_gauge_clear_and_full() -> void:
	# LEVEL 9、40 顆 → 一個良 +100/30％截兩位＝3.33：第 24 顆 79.92、第 25 顆 83.25 才跨過 norma；
	# 第 30 顆 99.9 → 第 31 顆才到 100
	var j := _judge(_dons(10))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var gauge: Array = []
	for i in 40:
		var t := i * 0.5
		j.hit(t, Judge.DON)
		for e: Dictionary in _of(ev.poll(j, t), &"gauge"):
			e["i"] = i
			gauge.append(e)
	assert_eq(gauge.size(), 2, "達標與滿各只發一次")
	assert_eq(gauge[0]["clear"], true)
	assert_eq(gauge[0]["full"], false)
	assert_eq(gauge[0]["i"], 24, "第 25 顆達標")
	assert_eq(gauge[1]["clear"], true)
	assert_eq(gauge[1]["full"], true)
	assert_eq(gauge[1]["i"], 30, "第 31 顆滿")


func test_roll_and_balloon() -> void:
	# 黃條 0~3.5 秒：在頭過了 0.5 秒以上才打（舊的 [now−0.5, now+0.1] 索引窗看不到這種）
	var j := _judge("5000,\n0008,\n")
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var rolls: Array = []
	for t: float in [2.6, 2.8, 3.0]:
		j.hit(t, Judge.DON)
		rolls.append_array(_of(ev.poll(j, t), &"roll_hit"))
	assert_eq(rolls.size(), 3)
	assert_eq(rolls.map(func(e: Dictionary) -> int: return e["count"]), [1, 2, 3])
	assert_eq(rolls[0]["kind"], Judge.DON)
	assert_eq(rolls[0]["note"], j.playlist.notes[0])

	# 兩顆要 3 下的氣球：0~3.5 打破、4~7.5 只打一下
	var b := _judge("7000,\n0008,\n7000,\n0008,\n", "BALLOON:3,3\n")
	var bev := PlayEvents.new()
	bev.poll(b, -1.0)
	var got: Array = []
	for t: float in [1.0, 1.1, 1.2]:
		b.hit(t, Judge.DON)
		got.append_array(bev.poll(b, t))
	var hits := _of(got, &"balloon_hit")
	assert_eq(hits.map(func(e: Dictionary) -> int: return e["count"]), [1, 2, 3])
	assert_eq(hits[0]["need"], 3)
	var pops := _of(got, &"balloon_pop")
	assert_eq(pops.size(), 1, "打滿 → 破")
	assert_eq(pops[0]["note"], b.playlist.notes[0])
	b.hit(4.5, Judge.DON)
	bev.poll(b, 4.5)
	assert_eq(_of(bev.poll(b, 7.4), &"balloon_miss").size(), 0, "時間還沒到不算失敗")
	var miss := _of(bev.poll(b, 7.6), &"balloon_miss")
	assert_eq(miss.size(), 1, "沒打滿過了 end_time")
	assert_eq(miss[0]["note"], b.playlist.notes[1])
	assert_eq(_of(bev.poll(b, 7.7), &"balloon_miss").size(), 0, "只發一次")


func test_roll_hits_in_one_frame_each_emit() -> void:
	# 一幀內打了兩下 → 兩筆，count 連續
	var j := _judge("5000,\n0008,\n")
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(1.0, Judge.DON)
	j.hit(1.01, Judge.KA)
	var rolls := _of(ev.poll(j, 1.02), &"roll_hit")
	assert_eq(rolls.map(func(e: Dictionary) -> int: return e["count"]), [1, 2])


func test_roll_hit_kind_follows_input() -> void:
	# 黃條打數 +1 的那一下是咚還是咔：取這次 poll 之前（上次 poll 之後）最後一筆 input 的 outer；
	# 這段期間沒有 input（例如 Judge 被直接打）才填 DON。reset 後第一次 poll 只建快照、同時清掉留著的 input
	var j := _judge("5000,\n0008,\n")
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	ev.input(1, true, 1.0)
	j.hit(1.0, Judge.KA)
	assert_eq(_of(ev.poll(j, 1.0), &"roll_hit")[0]["kind"], Judge.KA, "按邊 → 咔")
	ev.input(0, false, 1.1)
	j.hit(1.1, Judge.DON)
	assert_eq(_of(ev.poll(j, 1.1), &"roll_hit")[0]["kind"], Judge.DON, "按面 → 咚")
	ev.input(0, false, 1.2)
	ev.input(1, true, 1.21)
	j.hit(1.2, Judge.DON)
	j.hit(1.21, Judge.KA)
	var two := _of(ev.poll(j, 1.22), &"roll_hit")
	assert_eq(two.map(func(e: Dictionary) -> int: return e["kind"]), [Judge.KA, Judge.KA], "一幀兩下：都取最後一筆")
	ev.input(1, true, 1.3)
	ev.poll(j, 1.3)  # 這一下沒打到黃條（例如打太快被吃掉）也要把它用掉
	j.hit(1.4, Judge.KA)
	assert_eq(_of(ev.poll(j, 1.4), &"roll_hit")[0]["kind"], Judge.DON, "上次 poll 之後沒有 input → DON，不沿用舊的咔")


func test_reset_reprimes() -> void:
	var j := _judge(_dons(2))
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.hit(0.0, Judge.DON)
	assert_eq(_of(ev.poll(j, 0.0), &"hit").size(), 1)
	ev.reset()
	j.hit(0.5, Judge.DON)
	assert_eq(ev.poll(j, 0.5), [] as Array[Dictionary], "reset 後第一次只建快照（seek 不重噴）")
	j.hit(1.0, Judge.DON)
	assert_eq(_of(ev.poll(j, 1.0), &"hit").size(), 1, "之後照常")


func test_input_event() -> void:
	var ev := PlayEvents.new()
	assert_eq(ev.input(1, true, 3.0), {"type": &"input", "side": 1, "outer": true, "t": 3.0})


func test_balloon_without_count_pops_on_first_hit() -> void:
	# #BALLOON 數量不足 → balloon 0：當成需要 1 下（Rules.balloon_need），第一下打破、不算失敗
	var b := _judge("7000,\n0008,\n")
	assert_eq(b.playlist.notes[0].balloon, 0, "前提：這顆氣球沒有打數")
	var ev := PlayEvents.new()
	ev.poll(b, -1.0)
	b.hit(1.0, Judge.DON)
	var got: Array = []
	for t: float in [1.0, 3.4, 3.6, 4.0, 6.0]:
		got.append_array(ev.poll(b, t))
	var hits := _of(got, &"balloon_hit")
	assert_eq(hits.size(), 1)
	assert_eq([hits[0]["count"], hits[0]["need"]], [1, 1])
	assert_eq(_of(got, &"balloon_pop").size(), 1)
	assert_eq(_of(got, &"balloon_miss").size(), 0, "打破了就不是失敗")


func test_balloon_without_count_missed_when_not_hit() -> void:
	# 一下都沒打：同有打數的氣球，過了 end_time（3.5）發 balloon_miss
	var b := _judge("7000,\n0008,\n")
	var ev := PlayEvents.new()
	ev.poll(b, -1.0)
	assert_eq(_of(ev.poll(b, 3.4), &"balloon_miss").size(), 0, "還沒結束")
	assert_eq(_of(ev.poll(b, 3.6), &"balloon_miss").size(), 1)
