extends GutTest

# 連打扇子：黃條打第一下時畫面上緣展開的扇子，上面是這條黃條的打數與「連打!!」。
# 數值：第 0 幀＝第一下的分數變化那幀 S，收合從最後一下的那幀 L 算。
# 下面的數值是測試自己的一份，不讀元件的常數。

const BASE := SkinLoader.IMG + "Popup/Roll_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Roll_Number.png"
const TEXT := SkinLoader.IMG + "Popup/Roll_Text.png"
const SIZES := {BASE: Vector2i(380, 1200), NUMBER: Vector2i(900, 108), TEXT: Vector2i(89, 35)}
const DT := 1.0 / 60.0
const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n"

## Roll_Base 的格子（1 欄 × 5 列）貼在 (428,26)
const ORIGIN := Vector2(428, 26)
const CELL := Vector2(380, 240)
## 數字格 90×108（10 欄），整串以 x 618 置中、位距 80；平常上緣 y 58（下緣 166），彈跳時只往上拉高、下緣不動
const NUM_CELL := Vector2(90, 108)
const NUM_CX := 618.0
const NUM_BOTTOM := 166.0
const NUM_ADV := 80.0
## 「連打!!」89×35 左上 (572,170)
const TEXT_RECT := Rect2(572, 170, 89, 35)
## 展開中途就有的狀態（變速後接著打）：當成早就展開完
const OPENED := 1000


## fo：從展開那一下起第幾幀；fl：從最近一下起第幾幀。回 [列（-1 不畫）, 扇子不透明度, 字的不透明度, 數字的縱向倍率]
func _expect(fo: int, fl: int) -> Array:
	var row := 4
	var a := 1.0
	if fl >= 96:
		row = -1
	elif fl >= 91:
		row = 0
		a = [0.9, 0.68, 0.5, 0.3, 0.07][fl - 91]
	elif fl >= 89:
		row = 1
	elif fl == 88:
		row = 2
	elif fo <= 2:
		row = 0
		a = [0.25, 0.5, 0.82][fo]
	elif fo <= 4:
		row = 1
	elif fo == 5:
		row = 2
	elif fo <= 7:
		row = 3
	var ta := 1.0
	if fo < 5:
		ta = 0.0
	elif fo <= 9:
		ta = [0.14, 0.3, 0.47, 0.63, 0.79][fo - 5]
	if fl >= 87:
		ta = 0.0
	elif fl >= 84:
		ta = minf(ta, [0.82, 0.52, 0.31][fl - 84])
	var sy := 1.0
	if fl < 8:
		sy = [1.02, 1.05, 1.08, 1.08, 1.07, 1.06, 1.04, 1.02][fl]
	return [row, a, ta, sy]


func _ctx(judge: Judge = null, sizes := SIZES) -> FxContext:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = judge
	return c


func _fan(judge: Judge = null, sizes := SIZES) -> FxRollFan:
	var fan := FxRollFan.new()
	fan.setup(_ctx(judge, sizes))
	return fan


func _judge(body: String, head := "") -> Judge:
	var chart := TjaParser.parse(HEAD + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


func _hit(count: int, t: float, note: TjaChart.Note = null) -> Dictionary:
	return {"type": &"roll_hit", "t": t, "kind": Judge.DON, "count": count, "note": note}


## 第一下（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(fan: FxRollFan, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return fan.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func _of(items: Array, path: String) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == path)


func _digits(items: Array) -> String:
	var s := ""
	for it: Dictionary in _of(items, NUMBER):
		s += str(int((it["src"] as Rect2).position.x / NUM_CELL.x))
	return s


## 對一幀的清單逐筆比對期望；n 是應該顯示的打數
func _check(items: Array, fo: int, fl: int, n: int, tag: String) -> void:
	var e := _expect(fo, fl)
	var row: int = e[0]
	if row < 0:
		assert_eq(items.size(), 0, "%s：已經收完" % tag)
		return
	var base := _of(items, BASE)
	assert_eq(base.size(), 1, "%s：一把扇子" % tag)
	if base.size() != 1:
		return
	assert_eq(items[0]["tex"], BASE, "%s：扇子在最下面" % tag)
	assert_eq(base[0]["dst"], Rect2(ORIGIN, CELL), "%s：扇子位置" % tag)
	assert_eq(base[0]["src"], Rect2(Vector2(0, row * CELL.y), CELL), "%s：第 %d 列" % [tag, row])
	assert_almost_eq((base[0]["mod"] as Color).a, float(e[1]), 1e-6, "%s：扇子不透明度" % tag)
	var ta: float = e[2]
	var nums := _of(items, NUMBER)
	var txt := _of(items, TEXT)
	if ta <= 0.0:
		assert_eq(nums.size() + txt.size(), 0, "%s：沒有字" % tag)
		return
	var s := str(n)
	assert_eq(_digits(items), s, "%s：數字" % tag)
	var h := NUM_CELL.y * float(e[3])
	var left := NUM_CX - ((s.length() - 1) * NUM_ADV + NUM_CELL.x) / 2.0
	for i in nums.size():
		var r: Rect2 = nums[i]["dst"]
		assert_true(r.is_equal_approx(Rect2(left + i * NUM_ADV, NUM_BOTTOM - h, NUM_CELL.x, h)),
				"%s：第 %d 位 %s，應為 %s" % [tag, i, r, Rect2(left + i * NUM_ADV, NUM_BOTTOM - h, NUM_CELL.x, h)])
		assert_eq((nums[i]["src"] as Rect2).size, NUM_CELL, "%s：整格" % tag)
		assert_almost_eq((nums[i]["mod"] as Color).a, ta, 1e-6, "%s：數字不透明度" % tag)
	assert_eq(txt.size(), 1, "%s：一個「連打!!」" % tag)
	if txt.size() == 1:
		assert_eq(txt[0]["dst"], TEXT_RECT, "%s：「連打!!」位置" % tag)
		assert_almost_eq((txt[0]["mod"] as Color).a, ta, 1e-6, "%s：「連打!!」不透明度" % tag)


func test_single_hit_frame_table() -> void:
	# 只打一下：展開（第 0–7 幀）→ 停住 → 第 84 幀起字淡出 → 第 88 幀起收合 → 第 96 幀起不畫
	var fan := _fan()
	fan.on_event(_hit(1, 10.0))
	for f in 100:
		_check(_at(fan, 10.0, f), f, f, 1, "第 %d 幀" % f)


func test_number_follows_count_and_each_hit_bounces() -> void:
	# 第 0、3、12 幀各打一下：數字跟著打數，每一下從頭彈一次；收合從最後一下（第 12 幀）起算
	_play_and_check([0, 3, 12], range(112), 1.0)


## 照幀序演：打擊在它那一幀才送進元件（跟 EnsoView 一樣先派事件再取清單），每一幀對期望表
func _play_and_check(hits: Array, frames: Array, speed: float) -> void:
	var fan := _fan()
	var sent := 0
	for f: int in frames:
		while sent < hits.size() and hits[sent] <= f:
			fan.on_event(_hit(sent + 1, 2.0 + hits[sent] * DT * speed))
			sent += 1
		var last: int = hits[sent - 1] if sent > 0 else 0
		if sent == 0:
			assert_eq(_at(fan, 2.0, f, speed), [] as Array[Dictionary], "第 %d 幀還沒打" % f)
			continue
		_check(_at(fan, 2.0, f, speed), f, f - last, sent, "%.1f 倍速第 %d 幀" % [speed, f])


func test_two_digits_centered() -> void:
	# 10 下以上：兩位數左上 x 533／613（一位數 573），都以 618 置中
	var fan := _fan()
	for i in 12:
		fan.on_event(_hit(i + 1, 1.0 + i * 2 * DT))
	var items := _at(fan, 1.0, 40)
	_check(items, 40, 40 - 22, 12, "第 40 幀")
	var nums := _of(items, NUMBER)
	assert_eq(nums.size(), 2)
	if nums.size() == 2:
		assert_eq((nums[0]["dst"] as Rect2).position.x, 533.0)
		assert_eq((nums[1]["dst"] as Rect2).position.x, 613.0)


func test_opens_on_first_hit_not_roll_start_with_real_judge() -> void:
	# 黃條 0～1.5 秒；0.3 秒才打第一下 → 之前不出，第一下那幀是第 0 幀
	var j := _judge("5008,\n")
	var fan := _fan(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for now in [0.0, 0.1, 0.2]:
		for e in ev.poll(j, now):
			fan.on_event(e)
		assert_eq(fan.draw_list(FxClock.make(j, now, 1.0)), [] as Array[Dictionary], "%.1f 秒還沒打：不出" % now)
	j.hit(0.3, Judge.DON)
	for e in ev.poll(j, 0.3):
		fan.on_event(e)
	_check(_at(fan, 0.3, 0), 0, 0, 1, "第一下那幀")
	_check(_at(fan, 0.3, 10), 10, 10, 1, "第一下後第 10 幀")


func test_roll_without_any_hit_draws_nothing() -> void:
	# 一下都沒打就過了：沒有 roll_hit → 不出（照「第一下才出」）
	var j := _judge("5008,\n")
	var fan := _fan(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for i in 120:
		var now := i * DT * 2.0
		j.update(now)
		for e in ev.poll(j, now):
			fan.on_event(e)
		assert_eq(fan.draw_list(FxClock.make(j, now, 1.0)), [] as Array[Dictionary], "%.2f 秒" % now)


func test_reset_mid_roll_leaves_nothing() -> void:
	# 黃條還沒結束就 seek 走（EnsoView.reset → 元件 reset）：扇子不留
	var fan := _fan()
	fan.on_event(_hit(1, 1.0))
	fan.on_event(_hit(2, 1.0 + 3 * DT))
	assert_false(_at(fan, 1.0, 20).is_empty(), "前提：有扇子")
	fan.reset()
	for f in [20, 40, 90]:
		assert_eq(_at(fan, 1.0, f), [] as Array[Dictionary], "reset 後第 %d 幀不畫" % f)


func test_seek_into_middle_of_roll_skips_it() -> void:
	# 黃條 1.5～2.5 秒跨過 2.0 的小節線；seek 到 2.2 → 對齊到 2.0，黃條在小節前開始 → SKIPPED、打不到 → 不出
	var j := _judge("0005,\n0800,\n")
	var fan := _fan(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	j.seek(2.2)
	ev.reset()
	fan.reset()
	ev.poll(j, 2.2)
	assert_eq(j.hit(2.3, Judge.DON), Judge.Hit.EMPTY, "前提：跳過的黃條打不到")
	for e in ev.poll(j, 2.3):
		fan.on_event(e)
	assert_eq(fan.draw_list(FxClock.make(j, 2.3, 1.0)), [] as Array[Dictionary])


func test_reset_without_seek_resumes_opened() -> void:
	# 變速（PlaySession._apply_speed → EnsoView.reset，Judge 的打數留著）之後接著打：
	# 開場動畫不補播，直接是展開的扇子與目前的打數
	var j := _judge("5008,\n")
	var fan := _fan(j)
	var ev := PlayEvents.new()
	ev.poll(j, -1.0)
	for i in 3:
		var t := 0.1 + i * 0.05
		j.hit(t, Judge.DON)
		for e in ev.poll(j, t):
			fan.on_event(e)
	assert_false(_at(fan, 0.1, 10).is_empty(), "前提：有扇子")
	ev.reset()
	fan.reset()
	for e in ev.poll(j, 0.5):
		fan.on_event(e)
	assert_eq(fan.draw_list(FxClock.make(j, 0.5, 1.0)), [] as Array[Dictionary], "reset 後還沒打：不畫")
	j.hit(0.6, Judge.DON)
	for e in ev.poll(j, 0.6):
		fan.on_event(e)
	for f in [0, 3, 50, 88, 95, 96]:
		_check(_at(fan, 0.6, f), OPENED, f, 4, "接著打的第 %d 幀" % f)


func test_half_speed_keeps_real_time() -> void:
	# 照實際時間演（皮膚沒有連打的 *MotionBeat 欄位）：0.5 倍速時每一幀的清單跟 1.0 倍速一樣
	_play_and_check([0, 4, 9], [0, 2, 4, 5, 9, 10, 20, 92, 96, 97, 100, 104, 105], 0.5)


func test_gap_longer_than_hold_reopens_in_real_time() -> void:
	# 兩下相隔譜面 1.0 秒：1.0 倍速是 60 幀（還停著 → 不重開），0.5 倍速是 120 幀（已經收完 → 第二下重新展開）
	for speed: float in [1.0, 0.5]:
		var fan := _fan()
		fan.on_event(_hit(1, 3.0, null))
		fan.on_event(_hit(2, 4.0, null))
		var second := int(round(1.0 / speed * 60.0))
		for f in [0, 2, 5, 9]:
			var fo: int = second + f if speed == 1.0 else f
			_check(_at(fan, 3.0, second + f, speed), fo, f, 2, "%.1f 倍速第二下後第 %d 幀" % [speed, f])


func test_hit_while_closing_reopens() -> void:
	# 收合中（最後一下後第 88–95 幀）又打一下：從第 0 列重新展開
	var fan := _fan()
	fan.on_event(_hit(1, 1.0))
	fan.on_event(_hit(2, 1.0 + 90 * DT))
	for f in [0, 1, 3, 5, 8, 20]:
		_check(_at(fan, 1.0, 90 + f), f, f, 2, "重開後第 %d 幀" % f)


func test_next_roll_while_showing_keeps_fan_open() -> void:
	# 上一條的扇子還停著（最後一下後 < 88 幀）就打到下一條：扇子不重開，數字換成新黃條的打數
	var j := _judge("5800580000000000,\n")
	var rolls := j.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 5)
	assert_eq(rolls.size(), 2, "前提：兩條黃條")
	var fan := _fan(j)
	fan.on_event(_hit(1, 0.0, rolls[0]))
	fan.on_event(_hit(2, 0.05, rolls[0]))
	fan.on_event(_hit(1, 0.5, rolls[1]))
	_check(_at(fan, 0.5, 0), 30, 0, 1, "第二條的第一下")
	_check(_at(fan, 0.5, 30), 60, 30, 1, "之後第 30 幀")


func test_long_chain_keeps_latest_hits() -> void:
	# 長串連打（每 0.02 秒一下、打 150 下都沒停到收合）：一直是展開好的扇子，數字是最新的打數，收合從最後一下算
	# （三位數照位距外推；這條測的是元件只留最近幾下時不會丟掉最新的那幾下）
	var fan := _fan()
	for i in 150:
		fan.on_event(_hit(i + 1, 1.0 + i * 0.02))
	var last := 1.0 + 149 * 0.02
	for f in [0, 3, 40, 88, 96]:
		_check(_at(fan, last, f), OPENED, f, 150, "最後一下後第 %d 幀" % f)


func test_other_events_do_not_change_list() -> void:
	# 連段橫幅正在顯示（例：連段 100 的橫幅還沒收、扇子就出來）等其他事件不影響扇子自己的時鐘與數字
	var fan := _fan()
	fan.on_event(_hit(1, 1.0))
	var frames := [30, 75, 100]
	var before := frames.map(func(f: int) -> Array: return _at(fan, 1.0, f))
	assert_eq((before[2] as Array).size(), 0, "前提：只打一下的扇子第 100 幀已經收完")
	for e in [{"type": &"combo", "t": 0.9, "n": 100},
			{"type": &"balloon_hit", "t": 1.2, "count": 3, "need": 4, "note": null},
			{"type": &"balloon_pop", "t": 1.3, "note": null},
			{"type": &"gogo", "t": 1.3, "on": true},
			{"type": &"input", "t": 1.35, "side": 0, "outer": false},
			{"type": &"hit", "t": 1.4, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null}]:
		fan.on_event(e)
	for i in frames.size():
		assert_eq(_at(fan, 1.0, frames[i]), before[i], "第 %d 幀" % frames[i])


func test_missing_textures_draw_nothing() -> void:
	var fan := _fan(null, {})
	fan.on_event(_hit(1, 1.0))
	for f in [0, 10, 50, 92]:
		assert_eq(_at(fan, 1.0, f), [] as Array[Dictionary], "缺圖第 %d 幀回空" % f)
	var only_base := _fan(null, {BASE: Vector2i(380, 1200)})
	only_base.on_event(_hit(1, 1.0))
	var items := _at(only_base, 1.0, 50)
	assert_eq(items.size(), 1, "缺數字與字的圖：只畫扇子")
	if items.size() == 1:
		assert_eq(items[0]["tex"], BASE)


func test_setup_preloads_only_when_chart_has_roll() -> void:
	assert_eq(_fan(_judge("1111,\n")).ctx.skin._tex.size(), 0, "沒有黃條的譜不載")
	assert_eq(_fan(_judge("7008,\n", "BALLOON:5\n")).ctx.skin._tex.size(), 0, "只有氣球的譜不載")
	assert_eq(_fan(null).ctx.skin._tex.size(), 0, "沒有 Judge 不載")
	for body: String in ["5008,\n", "6008,\n"]:
		var fan := _fan(_judge(body))
		for p: String in [BASE, NUMBER, TEXT]:
			assert_true(fan.ctx.skin._tex.has(p), "有黃條（%s）就在 setup 載 %s" % [body.strip_edges(), p])
	var branch := _fan(_judge("#BRANCHSTART p,50,90\n#N\n1111,\n#E\n1111,\n#M\n5008,\n#BRANCHEND\n"))
	assert_true(branch.ctx.skin._tex.has(BASE), "任一路線有黃條就載")


func test_registered_between_chara_and_popup() -> void:
	# 同一層照註冊順序畫：橫幅 → 咚醬 → 扇子 → 氣球彈出物。扇子蓋在連段橫幅上與咚醬上、
	# 對話框蓋在扇子上
	var names: Array = EnsoView.COMPONENTS.map(func(s: Script) -> String: return s.resource_path.get_file())
	var fan := names.find("roll_fan.gd")
	assert_true(fan > names.find("combo_banner.gd"), "扇子在橫幅之後：%s" % [names])
	var chara := names.find("balloon_chara.gd")
	var popup := names.find("balloon_popup.gd")
	assert_true(chara > names.find("combo_banner.gd"), "咚醬在橫幅之後：%s" % [names])
	assert_true(chara < fan, "咚醬在扇子之前（扇子蓋咚醬）：%s" % [names])
	assert_true(fan < popup, "扇子在氣球彈出物之前（對話框蓋扇子）：%s" % [names])
	assert_eq(FxRollFan.new().layer(), EnsoView.Layer.POPUP)


func test_no_event_draws_nothing() -> void:
	assert_eq(_at(_fan(), 0.0, 0), [] as Array[Dictionary])


func test_draw_list_is_repeatable() -> void:
	var fan := _fan()
	fan.on_event(_hit(1, 2.0))
	var c := FxClock.make(null, 2.0 + 7 * DT, 1.0)
	assert_eq(fan.draw_list(c), fan.draw_list(c), "同一個時鐘呼叫兩次清單一樣")


func test_negative_age_clamps_to_frame_zero() -> void:
	# 時鐘被音訊收斂往回拉：事件時間在未來（age < 0）→ 第 0 幀，不噴錯
	var fan := _fan()
	fan.on_event(_hit(1, 5.0))
	var zero := _at(fan, 5.0, 0)
	for f in [-1, -5, -600]:
		assert_eq(_at(fan, 5.0, f), zero, "第 %d 幀（未來）等同第 0 幀" % f)
	_check(zero, 0, 0, 1, "第 0 幀")
