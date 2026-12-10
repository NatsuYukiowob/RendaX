extends GutTest

# 加分字：每一下得分在咚醬腳下出一個橘色數字。判定字出現幀＝第 0 幀（60fps）。
# 下面的數值是測試自己的一份，不讀元件的常數。

const SCORE := SkinLoader.IMG + "MiniTaiko/Score.png"
const DT := 1.0 / 60.0
## 最後一位數字格的左上角（1400 四位分別在 x 143／173／203／233、y 229）
const ANCHOR := Vector2(233, 229)
const ADV := 30.0
## 素材格子 39×50（Score.png 390×150 ＝ 10 欄 × 3 列，橘色是第 1 列）
const CW := 39.0
const CH := 50.0
## 第 0–8 幀整串的 x 位移（第 9 幀起 0）與第 0–4 幀的不透明度（第 5 幀起 1）
const SLIDE_DX := [70.0, 50.0, 34.0, 19.0, 0.0, 1.0, 4.0, 6.0, 0.0]
const SLIDE_A := [0.33, 0.52, 0.66, 0.81, 0.95]
## 每一位（r＝從右數第幾位）第 16 幀起的 y 位移與不透明度；表跑完就消失
const DIGIT_DY := [
	[0.0, -4.0, -7.0, -10.0, -3.0, 20.0],
	[0.0, -3.0, -5.0, -8.0, -11.0, -4.0, 13.0],
	[0.0, -2.0, -4.0, -7.0, -9.0, -11.0, -8.0, 8.0],
	[0.0, -2.0, -3.0, -5.0, -7.0, -9.0, -11.0, -12.0, 5.0, 22.0],
]
const DIGIT_A := [
	[1.0, 1.0, 1.0, 1.0, 0.75, 0.2],
	[1.0, 1.0, 1.0, 1.0, 1.0, 0.75, 0.3],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.85, 0.45],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.1],
]


## 重播會讀設定的延遲校正：每條測試都把 Settings.path 指到一個不存在的暫存檔（＝預設值），不讀這台機器上的真設定
func before_each() -> void:
	Settings.path = OS.get_user_data_dir().path_join("test_fx_score_add_%d.json" % Time.get_ticks_usec())


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH


func _ctx(judge: Judge = null, sizes := {SCORE: Vector2i(390, 150)}) -> FxContext:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = judge
	return c


func _sa(judge: Judge = null, sizes := {SCORE: Vector2i(390, 150)}) -> FxScoreAdd:
	var sa := FxScoreAdd.new()
	sa.setup(_ctx(judge, sizes))
	return sa


## BPM 120 → 一格 0.125 秒（16 分）
func _judge(body: String, head := "") -> Judge:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n" + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


## 打擊（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(sa: FxScoreAdd, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return sa.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


## 清單裡每一筆是哪個數字（看 src 的欄）
func _digits(items: Array) -> String:
	var s := ""
	for it: Dictionary in items:
		s += str(int((it["src"] as Rect2).position.x / CW))
	return s


## 打一下（譜面秒 t_hit）、在 now 這一幀讓 PlayEvents 從 Judge 產生事件餵給元件；回傳這一下前後分數的差
func _hit_feed(sa: FxScoreAdd, ev: PlayEvents, j: Judge, t_hit: float, now: float) -> int:
	var before := j.summary().score
	j.hit(t_hit, Judge.DON)
	for e in ev.poll(j, now):
		sa.on_event(e)
	return j.summary().score - before


func test_value_is_score_gained_by_that_hit() -> void:
	var j := _judge("1100,\n")
	var sa := _sa(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var gained := _hit_feed(sa, ev, j, 0.0, 0.0)
	assert_gt(gained, 0)
	assert_eq(_digits(_at(sa, 0.0, 10)), str(gained), "良：數字＝這一下前後 summary().score 的差")
	gained = _hit_feed(sa, ev, j, 0.5 + 0.04, 0.55)  # 晚 40ms → 可
	assert_eq(_numbers(_at(sa, 0.55, 10)).back(), str(gained), "可：數字＝可的得分（疊在良的上面）")


func test_two_hits_in_one_frame_each_get_their_own_number() -> void:
	# 同一幀判到兩顆（良、可）：兩個數字各是自己那一下的分。期望值用另一個 Judge 一下一下打、各自取差
	var solo := _judge("1100,\n")
	var ev_solo := PlayEvents.new()
	ev_solo.poll(solo, -1.0)
	var good := _hit_feed(_sa(solo), ev_solo, solo, 0.0, 0.0)
	var ok := _hit_feed(_sa(solo), ev_solo, solo, 0.5 - 0.04, 0.46)  # 早 40ms → 可
	assert_gt(good, ok, "前提：良比可多")
	var j := _judge("1100,\n")
	var sa := _sa(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var before := j.summary().score
	j.hit(0.0, Judge.DON)
	j.hit(0.5 - 0.04, Judge.DON)
	for e in ev.poll(j, 0.46):  # 兩顆在同一次 poll 裡（PlayEvents 看 [now−0.5, now+0.1]）
		sa.on_event(e)
	var gained := j.summary().score - before
	assert_eq(_numbers(_at(sa, 0.46, 10)), [str(good), str(ok)], "各畫各的，先判到的在下面")
	assert_eq(good + ok, gained, "加起來＝這一幀 summary().score 的增加量")


## 定位時的清單拆回一串一串的數字：每串的最後一位貼在錨點 x
func _numbers(items: Array) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	for it: Dictionary in items:
		cur += str(int((it["src"] as Rect2).position.x / CW))
		if is_equal_approx((it["dst"] as Rect2).position.x, ANCHOR.x):
			out.append(cur)
			cur = ""
	return out


func test_roll_and_balloon_hits_show_100() -> void:
	var j := _judge("5008,\n7008,\n", "BALLOON:5\n")
	var sa := _sa(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var gained := _hit_feed(sa, ev, j, 0.5, 0.5)
	assert_eq(_digits(_at(sa, 0.5, 10)), str(gained), "黃條一下")
	assert_eq(gained, 100)
	gained = _hit_feed(sa, ev, j, 2.5, 2.5)
	assert_eq(gained, 100)
	assert_eq(_digits(_at(sa, 2.5, 10)), "100", "氣球一下也出（舊的黃條那個已經消失）")


func _hit(t: float, value_res := Judge.Res.GOOD) -> Dictionary:
	return {"type": &"hit", "t": t, "res": value_res, "big": false, "kind": Judge.DON, "note": null}


## 良是四位數的元件：640 顆 → 真打良 ceil(1,000,000 ÷ 640 ÷ 10) × 10 ＝ 1570
func _sa4() -> FxScoreAdd:
	var body := ""
	for i in 40:
		body += "1111111111111111,\n"
	return _sa(_judge(body))


func test_digits_right_aligned_and_slide_in_from_right() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	var at_rest := _at(sa, 1.0, 10)
	assert_eq(at_rest.size(), 4, "四位數")
	for i in 4:
		var r := 3 - i
		assert_eq((at_rest[i]["dst"] as Rect2), Rect2(ANCHOR.x - r * ADV, ANCHOR.y, CW, CH), "第 %d 位定位" % i)
		assert_eq((at_rest[i]["src"] as Rect2).position.y, CH, "橘色是第 1 列")
	for f in SLIDE_DX.size():
		var items := _at(sa, 1.0, f)
		assert_almost_eq((items[3]["dst"] as Rect2).position.x, ANCHOR.x + float(SLIDE_DX[f]), 0.01, "第 %d 幀 x" % f)
		assert_almost_eq((items[3]["dst"] as Rect2).position.y, ANCHOR.y, 0.01, "第 %d 幀 y（滑入時不上下動）" % f)
		var a: float = SLIDE_A[f] if f < SLIDE_A.size() else 1.0
		assert_almost_eq((items[3]["mod"] as Color).a, a, 1e-6, "第 %d 幀不透明度" % f)
	for f in range(9, 16):
		assert_eq(_at(sa, 1.0, f)[3]["dst"], at_rest[3]["dst"], "第 %d 幀停在定位" % f)


func test_digits_rise_then_drop_out_right_to_left() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	for f in range(16, 30):
		var items := _at(sa, 1.0, f)
		# 清單照左到右；還在的位是哪幾位
		var alive: Array[int] = []
		for r in range(3, -1, -1):
			if f - 16 < DIGIT_DY[r].size():
				alive.append(r)
		assert_eq(items.size(), alive.size(), "第 %d 幀還剩 %d 位" % [f, alive.size()])
		for i in alive.size():
			var r := alive[i]
			var dst := items[i]["dst"] as Rect2
			assert_almost_eq(dst.position.x, ANCHOR.x - r * ADV, 0.01, "第 %d 幀從右數第 %d 位 x" % [f, r])
			assert_almost_eq(dst.position.y, ANCHOR.y + float(DIGIT_DY[r][f - 16]), 0.01, "第 %d 幀從右數第 %d 位 y" % [f, r])
			assert_almost_eq((items[i]["mod"] as Color).a, float(DIGIT_A[r][f - 16]), 1e-6, "第 %d 幀從右數第 %d 位不透明度" % [f, r])
	# 最右一位最先走（第 22 幀），最左一位最後（第 26 幀全空）
	assert_eq(_at(sa, 1.0, 22).size(), 3)
	assert_eq(_at(sa, 1.0, 26).size(), 0)


func test_three_digit_number_uses_same_per_position_timing() -> void:
	# 700、100：位數照從右數，最右一位跟四位數的最右一位同一張表
	var sa := _sa(_judge("1,\n"))
	sa.on_event({"type": &"roll_hit", "t": 1.0, "kind": Judge.DON, "count": 1, "note": null})
	var rest := _at(sa, 1.0, 10)
	assert_eq(_digits(rest), "100")
	assert_eq((rest[2]["dst"] as Rect2).position.x, ANCHOR.x, "靠右對齊：最後一位貼錨點")
	assert_eq((rest[0]["dst"] as Rect2).position.x, ANCHOR.x - 2 * ADV)
	assert_eq(_at(sa, 1.0, 22).size(), 2, "最右一位第 22 幀走掉")
	assert_eq(_at(sa, 1.0, 24).size(), 0, "三位數第 24 幀全空")


func test_second_hit_stacks_on_top_and_old_one_keeps_its_own_clock() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	sa.on_event(_hit(1.0 + 12 * DT))
	# 舊的第 19 幀＝新的第 7 幀
	var items := _at(sa, 1.0, 19)
	assert_eq(items.size(), 4 + 4, "舊的沒被取代")
	assert_almost_eq((items[0]["dst"] as Rect2).position.y, ANCHOR.y + float(DIGIT_DY[3][3]), 0.01, "舊的照自己的時間上浮")
	assert_almost_eq((items[7]["dst"] as Rect2).position.x, ANCHOR.x + float(SLIDE_DX[7]), 0.01, "新的在第 7 幀，畫在後面（上面）")
	assert_eq(_at(sa, 1.0, 22).size(), 3 + 4, "舊的最右一位照自己的時間走掉")
	assert_eq(_at(sa, 1.0, 26).size(), 4, "舊的演完、新的還在")


func test_one_frame_many_roll_hits_all_drawn() -> void:
	var sa := _sa(_judge("1,\n"))
	for c in 3:
		sa.on_event({"type": &"roll_hit", "t": 1.0, "kind": Judge.DON, "count": c + 1, "note": null})
	assert_eq(_at(sa, 1.0, 10).size(), 9, "同一幀三下：三個 100 都在（疊在同一個位置）")


func test_runs_in_real_time_under_practice_speed() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	for f in [0, 3, 7, 17, 21]:
		assert_eq(_at(sa, 1.0, f, 0.5), _at(sa, 1.0, f, 1.0), "第 %d 幀（0.5 倍）" % f)
	assert_eq(_at(sa, 1.0, 26, 0.5).size(), 0, "實際 26 幀後消失（譜面只走了 13 幀）")


func test_clock_pulled_back_shows_first_frame() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	assert_eq(sa.draw_list(FxClock.make(null, 0.99, 1.0)), _at(sa, 1.0, 0), "年齡是負的 → 夾在第 0 幀")


func test_reset_clears() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	sa.reset()
	assert_eq(_at(sa, 1.0, 5).size(), 0)


func test_missing_texture_draws_nothing() -> void:
	var sa := _sa(_judge("1,\n"), {})
	sa.on_event(_hit(1.0))
	assert_eq(_at(sa, 1.0, 10).size(), 0)


func test_without_judge_no_number() -> void:
	var sa := _sa(null)
	sa.on_event(_hit(1.0))
	assert_eq(_at(sa, 1.0, 10).size(), 0, "沒有 Judge 算不出分，不畫")


func test_draw_list_is_pure() -> void:
	var sa := _sa4()
	sa.on_event(_hit(1.0))
	var c := FxClock.make(null, 1.0 + 18 * DT, 1.0)
	assert_eq(sa.draw_list(c), sa.draw_list(c))


func test_miss_and_input_do_not_show_numbers() -> void:
	var sa := _sa4()
	sa.on_event({"type": &"bad", "t": 1.0, "passed": true, "note": null})
	sa.on_event({"type": &"input", "t": 1.0, "side": 0, "outer": false})
	sa.on_event({"type": &"balloon_pop", "t": 1.0, "note": null})
	assert_eq(_at(sa, 1.0, 10).size(), 0)


# ---- 整首加總＝summary().score（Judge 計分改了而元件漂移時會紅） ----


## 把這一批事件逐個餵給元件、每個事件之後讀剛進來的數字累計（_nums 有 MAX_KEPT 上限，不能最後才讀）
func _feed_sum(sa: FxScoreAdd, events: Array[Dictionary]) -> int:
	var total := 0
	for e in events:
		sa.reset()
		sa.on_event(e)
		for num in sa._nums:
			total += int(num["value"])
	return total


func test_self_built_chart_numbers_sum_to_summary_score() -> void:
	# 小音符良／可／不可（放過去）、大音符、黃條 5 下、氣球 3 下（打破）
	var j := _judge("1113,\n5008,\n7008,\n", "BALLOON:3\n")
	var sa := _sa(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var inputs := [[0.0, Judge.DON], [0.5 + 0.04, Judge.DON], [1.5, Judge.DON], [1.5, Judge.KA]]
	for t in [2.1, 2.2, 2.3, 2.4, 2.5, 4.1, 4.2, 4.3]:
		inputs.append([t, Judge.DON])
	inputs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var total := 0
	var k := 0
	var t := -0.5
	while t < 8.0:
		t += DT
		while k < inputs.size() and inputs[k][0] <= t:
			j.hit(inputs[k][0], inputs[k][1])
			k += 1
		j.update(t)
		total += _feed_sum(sa, ev.poll(j, t))
	var s := j.summary()
	assert_eq(s.good, 2, "前提：大音符＋第一顆是良")
	assert_eq(s.ok, 1, "前提：有一顆可")
	assert_gte(s.bad, 1, "前提：有不可")
	assert_gt(total, 0)
	assert_eq(total, s.score, "整首事件的加分數字加總＝summary().score")


func test_fixture_replay_numbers_sum_to_final_score() -> void:
	# 示範曲的 fc（84 顆全中、連打 0 下）與 clear（連打 23 下）各跑一局：連打的加分也要算進加總，所以兩局都跑。
	# 期望值從成績檔讀（fc 的分數只來自打擊、clear 的分數有連打那一份）
	var chart := TjaParser.load_file(ResultFixtures.CHART)
	assert_eq(chart.error, "", "前提：示範曲解析 0 錯")
	for kind: String in ["fc", "clear"]:
		var rec := ResultFixtures.raw(kind)
		var r := Replay.load_file(ResultFixtures.replay_path(kind))
		assert_not_null(r, kind)
		var s := PlaySession.new()
		add_child_autofree(s)
		assert_eq(s.start(chart, "oni", "/nonexistent-song", SkinLoader.new("/nonexistent-skin"), true), OK)
		s.replay = r
		var sa := _sa(s.judge)
		var ev := PlayEvents.new()
		ev.poll(s.judge, s.start_time)
		var total := 0
		var t := s.start_time
		while t < s.duration() + 1.0:
			t += DT
			s.tick_at(t)
			total += _feed_sum(sa, ev.poll(s.judge, t))
		var sm := s.judge.summary()
		assert_eq([sm.good, sm.ok, sm.bad], [int(rec["good"]), int(rec["ok"]), int(rec["bad"])], "前提：%s 的判定數" % kind)
		assert_eq(sm.roll_hits, int(rec["roll_hits"]), "前提：%s 的連打下數" % kind)
		assert_eq(sm.score, int(rec["score"]), kind)
		assert_eq(total, int(rec["score"]), "%s：整首事件的加分數字加總＝最終分數" % kind)
