extends GutTest

# 連段橫幅：連段到 50、100、200…時畫面上緣展開的捲軸。
# 數值以到達門檻那一下的判定字出現幀為第 0 幀，60fps。下面的數值是測試自己的一份，不讀元件的常數。

const BASE := SkinLoader.IMG + "Popup/Combo_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Combo_Number.png"
const TEXT := SkinLoader.IMG + "Popup/Combo_Text.png"
const SIZES := {BASE: Vector2i(1080, 690), NUMBER: Vector2i(760, 180), TEXT: Vector2i(117, 46)}
const DT := 1.0 / 60.0
const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n"

## Combo_Base 的格子（2 欄 × 3 列）貼在 (433,10)；紅色是第 0 欄
const ORIGIN := Vector2(433, 10)
const CELL := Vector2(540, 230)
## 數字格 76×90（10 欄 × 2 列，紅色第 0 列），整串置中在 x 617、上緣 y 75、位距 64；「コンボ!」左上 (719,124)
const NUM_CELL := Vector2(76, 90)
const NUM_CX := 617.0
const NUM_Y := 75.0
const NUM_ADV := 64.0
const TEXT_POS := Vector2(719, 124)
const TEXT_SIZE := Vector2(117, 46)


## 第 f 幀應該畫什麼：[列（-1 不畫）, 捲軸不透明度, 字的不透明度（0 不畫）, 字的 x 位移]
func _expect(f: int) -> Array:
	var row := -1
	var a := 1.0
	if f <= 2:
		row = 0
		a = [0.33, 0.67, 1.0][f]
	elif f <= 8:
		row = 1
	elif f <= 96:
		row = 2
	elif f <= 102:
		row = 1
	elif f <= 106:
		row = 0
		a = [1.0, 0.8, 0.5, 0.23][f - 103]
	var ta := 0.0
	if f >= 5 and f <= 8:
		ta = [0.07, 0.31, 0.59, 0.82][f - 5]
	elif f >= 9 and f <= 92:
		ta = 1.0
	elif f >= 93 and f <= 96:
		ta = [0.81, 0.58, 0.38, 0.19][f - 93]
	return [row, a, ta, 10.0 if row == 1 else 0.0]


func _ctx(judge: Judge = null, sizes := SIZES) -> FxContext:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = judge
	return c


func _bn(judge: Judge = null, sizes := SIZES) -> FxComboBanner:
	var bn := FxComboBanner.new()
	bn.setup(_ctx(judge, sizes))
	return bn


func _judge(body: String) -> Judge:
	var chart := TjaParser.parse(HEAD + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


## n 小節的 1111（4n 顆小咚，間隔 0.5 秒）
func _dons(bars: int) -> String:
	var body := ""
	for i in bars:
		body += "1111,\n"
	return body


func _combo(n: int, t: float) -> Dictionary:
	return {"type": &"combo", "t": t, "n": n}


## 事件（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(bn: FxComboBanner, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return bn.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func _of(items: Array, path: String) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == path)


## 數字那幾筆是哪些數字（看 src 的欄）
func _digits(items: Array) -> String:
	var s := ""
	for it: Dictionary in _of(items, NUMBER):
		s += str(int((it["src"] as Rect2).position.x / NUM_CELL.x))
	return s


## 對第 f 幀的清單逐筆比對期望（n 是門檻數）
func _check_frame(items: Array, f: int, n: int) -> void:
	var e := _expect(f)
	var row: int = e[0]
	if row < 0:
		assert_eq(items.size(), 0, "第 %d 幀已經收完" % f)
		return
	var base := _of(items, BASE)
	assert_eq(base.size(), 1, "第 %d 幀一張捲軸" % f)
	if base.size() != 1:
		return
	assert_eq(items[0]["tex"], BASE, "第 %d 幀捲軸在最下面" % f)
	assert_eq(base[0]["dst"], Rect2(ORIGIN, CELL), "第 %d 幀捲軸位置" % f)
	assert_eq(base[0]["src"], Rect2(Vector2(0, row * CELL.y), CELL), "第 %d 幀捲軸用第 0 欄第 %d 列" % [f, row])
	assert_almost_eq((base[0]["mod"] as Color).a, float(e[1]), 1e-6, "第 %d 幀捲軸不透明度" % f)
	var ta: float = e[2]
	var nums := _of(items, NUMBER)
	var txt := _of(items, TEXT)
	if ta <= 0.0:
		assert_eq(nums.size() + txt.size(), 0, "第 %d 幀沒有字" % f)
		return
	var s := str(n)
	assert_eq(_digits(items), s, "第 %d 幀的數字" % f)
	var left := NUM_CX - ((s.length() - 1) * NUM_ADV + NUM_CELL.x) / 2.0 + float(e[3])
	for i in nums.size():
		var it: Dictionary = nums[i]
		assert_eq(it["dst"], Rect2(left + i * NUM_ADV, NUM_Y, NUM_CELL.x, NUM_CELL.y), "第 %d 幀第 %d 位的位置" % [f, i])
		assert_eq((it["src"] as Rect2).position.y, 0.0, "紅字（第 0 列）")
		assert_almost_eq((it["mod"] as Color).a, ta, 1e-6, "第 %d 幀數字不透明度" % f)
	assert_eq(txt.size(), 1, "第 %d 幀一個「コンボ!」" % f)
	if txt.size() == 1:
		assert_eq(txt[0]["dst"], Rect2(TEXT_POS + Vector2(float(e[3]), 0), TEXT_SIZE), "第 %d 幀「コンボ!」位置" % f)
		assert_almost_eq((txt[0]["mod"] as Color).a, ta, 1e-6, "第 %d 幀「コンボ!」不透明度" % f)


func test_frame_table_two_digits() -> void:
	var bn := _bn()
	bn.on_event(_combo(50, 10.0))
	for f in 110:
		_check_frame(_at(bn, 10.0, f), f, 50)


func test_frame_table_three_digits_centered() -> void:
	# 100／200／300／500：左上 x 515／579／643（兩位數 50 是 547／611），兩種都以 617 置中
	var bn := _bn()
	bn.on_event(_combo(200, 3.0))
	for f in [0, 3, 5, 8, 9, 50, 93, 96, 97, 103, 106, 107]:
		_check_frame(_at(bn, 3.0, f), f, 200)
	var nums := _of(_at(bn, 3.0, 50), NUMBER)
	assert_eq(nums.size(), 3, "三位數三格")
	if nums.size() == 3:
		assert_eq((nums[0]["dst"] as Rect2).position.x, 515.0, "三位數最左格 x 515")


func test_which_combos_show() -> void:
	# 50、100、200、300、400、500 有；150、250、350、450、550 沒有。600 以上照每 100 外推
	var shown: Array[int] = []
	for n in range(10, 1510, 10):
		var bn := _bn()
		bn.on_event(_combo(n, 1.0))
		if not _at(bn, 1.0, 50).is_empty():
			shown.append(n)
	assert_eq(shown, [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1100, 1200, 1300, 1400, 1500])


func test_non_threshold_combo_does_not_restart() -> void:
	var bn := _bn()
	bn.on_event(_combo(50, 1.0))
	var before := _at(bn, 1.0, 40)
	bn.on_event(_combo(60, 1.2))
	assert_eq(_at(bn, 1.0, 40), before, "連段 60 不影響正在顯示的 50")


func test_next_threshold_while_showing_restarts() -> void:
	# 新的直接從頭演、舊的不留
	var bn := _bn()
	bn.on_event(_combo(100, 1.0))
	bn.on_event(_combo(200, 1.5))
	for f in [0, 5, 9, 60, 106, 107]:
		_check_frame(_at(bn, 1.5, f), f, 200)


func test_break_then_fifty_again_with_real_judge() -> void:
	# 26 小節 104 顆：打 0–49 → 50；50 漏掉斷連；打 51–100 → 再到 50
	var j := _judge(_dons(26))
	var bn := _bn(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	var starts: Array[float] = []
	for i in 101:
		var t := i * 0.5
		if i != 50:
			j.hit(t, Judge.DON)
		else:
			j.update(t + 0.3)  # 不可窗過了 → 斷連
		var now := t + 0.3 if i == 50 else t
		for e in ev.poll(j, now):
			bn.on_event(e)
			if e["type"] == &"combo" and int(e["n"]) == 50:
				starts.append(now)
	assert_eq(starts, [24.5, 50.0], "前提：連段 50 到了兩次")
	_check_frame(_at(bn, 50.0, 0), 0, 50)
	_check_frame(_at(bn, 50.0, 40), 40, 50)


func test_seek_does_not_replay() -> void:
	# EnsoView.reset()：PlayEvents 與元件一起 reset，第一次 poll 只建快照 → 開場動畫不補播
	var j := _judge(_dons(13))
	var bn := _bn(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for i in 50:
		j.hit(i * 0.5, Judge.DON)
		for e in ev.poll(j, i * 0.5):
			bn.on_event(e)
	assert_false(_at(bn, 24.5, 10).is_empty(), "前提：到 50 時有橫幅")
	ev.reset()
	bn.reset()
	for e in ev.poll(j, 24.6):
		bn.on_event(e)
	assert_eq(_at(bn, 24.5, 10), [] as Array[Dictionary], "seek 之後不補播")


func test_half_speed_keeps_real_time() -> void:
	# 照實際時間演（皮膚沒有橫幅的 *MotionBeat 欄位）：0.5 倍速時每一幀的清單跟 1.0 倍速一樣
	var bn := _bn()
	bn.on_event(_combo(100, 4.0))
	for f in [0, 1, 3, 6, 9, 94, 100, 104, 106, 107]:
		_check_frame(_at(bn, 4.0, f, 0.5), f, 100)


func test_other_events_do_not_change_list() -> void:
	# 扇子（roll_hit）、氣球、Go-Go、判定都不影響橫幅自己的時鐘
	var bn := _bn()
	bn.on_event(_combo(100, 1.0))
	var before := _at(bn, 1.0, 30)
	for e in [{"type": &"roll_hit", "t": 1.1, "kind": Judge.DON, "count": 1, "note": null},
			{"type": &"balloon_hit", "t": 1.2, "count": 1, "need": 4, "note": null},
			{"type": &"balloon_pop", "t": 1.3, "note": null},
			{"type": &"gogo", "t": 1.3, "on": true},
			{"type": &"hit", "t": 1.4, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null}]:
		bn.on_event(e)
	assert_eq(_at(bn, 1.0, 30), before)


func test_missing_textures_draw_nothing() -> void:
	var bn := _bn(null, {})
	bn.on_event(_combo(50, 1.0))
	for f in [0, 10, 50, 104]:
		assert_eq(_at(bn, 1.0, f), [] as Array[Dictionary], "缺圖第 %d 幀回空" % f)
	var only_base := _bn(null, {BASE: Vector2i(1080, 690)})
	only_base.on_event(_combo(50, 1.0))
	var items := _at(only_base, 1.0, 50)
	assert_eq(items.size(), 1, "缺數字與字的圖：只畫捲軸")
	if items.size() == 1:
		assert_eq(items[0]["tex"], BASE)


func test_setup_preloads_only_when_fifty_is_reachable() -> void:
	var short := _bn(_judge(_dons(12)))  # 48 顆：到不了 50
	assert_eq(short.ctx.skin._tex.size(), 0, "到不了 50 連段的譜不載")
	assert_eq(_bn(null).ctx.skin._tex.size(), 0, "沒有 Judge 不載")
	var long := _bn(_judge("1111,\n".repeat(12) + "11,\n"))  # 50 顆
	for p: String in [BASE, NUMBER, TEXT]:
		assert_true(long.ctx.skin._tex.has(p), "50 顆的譜在 setup 就載 %s" % p)


func test_no_event_draws_nothing() -> void:
	var bn := _bn()
	assert_eq(_at(bn, 0.0, 0), [] as Array[Dictionary])


func test_draw_list_is_repeatable() -> void:
	var bn := _bn()
	bn.on_event(_combo(50, 2.0))
	var c := FxClock.make(null, 2.0 + 7 * DT, 1.0)
	assert_eq(bn.draw_list(c), bn.draw_list(c), "同一個時鐘呼叫兩次清單一樣")


func test_setup_preloads_when_any_branch_path_reaches_fifty() -> void:
	# 分岐譜：N 只有 4 顆、M 有 52 顆 → 換線後才到得了 50，setup 就要載（不然到 50 那一幀才現載 3.5MB）
	var body := "#BRANCHSTART p,50,90\n#N\n1111,\n#E\n1111,\n#M\n" + "1111,\n".repeat(13) + "#BRANCHEND\n"
	var bn := _bn(_judge(body))
	for p: String in [BASE, NUMBER, TEXT]:
		assert_true(bn.ctx.skin._tex.has(p), "任一路線 >=50 顆就在 setup 載 %s" % p)
	var none := _bn(_judge("#BRANCHSTART p,50,90\n#N\n1111,\n#E\n1111,\n#M\n" + "1111,\n".repeat(12) + "#BRANCHEND\n"))
	assert_eq(none.ctx.skin._tex.size(), 0, "每條路線都 <50 顆（M 48）不載")


func test_jump_from_49_to_51_in_one_poll_still_shows_fifty() -> void:
	# 同一次 poll 連段 49 → 51（兩下一起進來）：PlayEvents 對 50 照發，橫幅照出
	var j := _judge(_dons(13))
	var bn := _bn(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for i in 49:
		j.hit(i * 0.5, Judge.DON)
		for e in ev.poll(j, i * 0.5):
			bn.on_event(e)
	assert_true(_at(bn, 0.0, 10).is_empty(), "前提：49 連段還沒有橫幅")
	j.hit(24.5, Judge.DON)
	j.hit(25.0, Judge.DON)
	var evs := ev.poll(j, 25.0)
	for e in evs:
		bn.on_event(e)
	assert_eq(j.summary().combo, 51, "前提：一次 poll 後連段 51")
	_check_frame(_at(bn, 25.0, 10), 10, 50)


func test_negative_age_clamps_to_frame_zero() -> void:
	# 時鐘被音訊收斂往回拉：事件時間在未來（age < 0）→ 第 0 幀，不噴錯
	var bn := _bn()
	bn.on_event(_combo(50, 5.0))
	var zero := _at(bn, 5.0, 0)
	for f in [-1, -5, -600]:
		var items := _at(bn, 5.0, f)
		assert_eq(items, zero, "第 %d 幀（未來）等同第 0 幀" % f)
	_check_frame(zero, 0, 50)
