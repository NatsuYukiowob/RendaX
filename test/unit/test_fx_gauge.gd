extends GutTest

# FxGauge 的繪製清單（把現在的行為釘住）。
# 期望值是測試自己算好的數字（data/layout.json ＋ 皮膚素材尺寸），不呼叫元件的 static 函式。
#   gauge [725,204,1195,84]、gauge_fill [738,249,1050,33]、soul_text [1792,204]、clear_text [1549,213]
#   Gauge_Base 1195×756（9 列 × 84）、Gauge_Light 126×66（6 欄 × 21；上半 66 高格、下半 33 短格）、
#   Soul_Text 85×255（3 列 × 85）、Gauge_Clear_Text 90×80（2 列 × 40）

const BASE := SkinLoader.IMG + "Gauge/Gauge_Base.png"
const LIGHT := SkinLoader.IMG + "Gauge/Gauge_Light.png"
const SOUL := SkinLoader.IMG + "Gauge/Soul_Text.png"
const CLEAR := SkinLoader.IMG + "Gauge/Gauge_Clear_Text.png"
const BOX := Rect2(725, 204, 1195, 84)


## summary() 回固定值的 Judge（魂槽只讀 summary().gauge 與 course.name）
class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


## now 0.2：達標後的閃黃從實際時間 0 起算（沒有事件時），0.2s ＝ 第 12 幀不在閃 → 這幾條舊測試的清單不受閃黃影響
func _gauge(gauge: float, course := "Oni", now := 0.2) -> Array[Dictionary]:
	var chart := TjaParser.parse("BPM:120\nCOURSE:%s\nLEVEL:5\n#START\n1111,\n#END\n" % course)
	assert_eq(chart.error, "")
	var j := FixedJudge.new(chart.courses[chart.courses.keys()[0]])
	j.fixed.gauge = gauge
	var c := FxContext.new()
	c.skin = FakeSkin.new({BASE: Vector2i(1195, 756), LIGHT: Vector2i(126, 66), SOUL: Vector2i(85, 255), CLEAR: Vector2i(90, 80)})
	c.layout = Layout.load_default()
	c.judge = j
	var g := FxGauge.new()
	g.setup(c)
	return g.draw_list(FxClock.make(null, now, 1.0))


func _cells(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == LIGHT)


func test_empty_gauge_layers() -> void:
	var items := _gauge(0.0)
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]), [BASE, BASE, SOUL, CLEAR],
			"底 → （格子）→ 刻度層 → 魂 → クリア")
	assert_eq(items[0]["dst"], BOX)
	assert_eq(items[0]["src"], Rect2(0, 0, 1195, 84), "おに（norma 80）用第 0 列")
	assert_false(items[0].has("mod"), "底不調不透明度")
	assert_eq(items[1]["dst"], BOX)
	assert_eq(items[1]["src"], Rect2(0, 6 * 84, 1195, 84), "刻度層＝第 6 列")
	assert_eq(items[1]["mod"], Color(1, 1, 1, 0.28), "刻度層只壓暗約三成")
	assert_eq(items[2]["dst"], Rect2(1792, 204, 85, 85))
	assert_eq(items[2]["src"], Rect2(0, 85, 85, 85), "未滿魂：魂用第 1 列（白）")
	assert_eq(items[3]["dst"], Rect2(1549, 213, 90, 40))
	assert_eq(items[3]["src"], Rect2(0, 0, 90, 40), "未達標：クリア 用第 0 列（暗）")


func test_red_cells_below_norma() -> void:
	# 50% → 25 格，全部在クリア 段（第 39 格起）之前：下半的紅色短格
	var cells := _cells(_gauge(50.0))
	assert_eq(cells.size(), 25)
	for i in cells.size():
		assert_eq(cells[i]["dst"], Rect2(738 + 21 * i, 249, 21, 33), "第 %d 格的位置" % i)
		assert_eq(cells[i]["src"], Rect2(0, 33, 21, 33), "第 %d 格是紅色短格" % i)


func test_clear_section_uses_tall_cells() -> void:
	# 87.5% → 43 格：0~38 紅短格、39 クリア 段第一格（左上圓角，第 3 欄高格）、40~42 其餘高格（第 4 欄）
	var items := _gauge(87.5)
	var cells := _cells(items)
	assert_eq(cells.size(), 43)
	assert_eq(cells[38]["dst"], Rect2(738 + 21 * 38, 249, 21, 33))
	assert_eq(cells[38]["src"], Rect2(0, 33, 21, 33))
	assert_eq(cells[39]["dst"], Rect2(1557, 216, 21, 66), "クリア 段的格子高一倍、往上長")
	assert_eq(cells[39]["src"], Rect2(63, 0, 21, 66))
	for i in [40, 41, 42]:
		assert_eq(cells[i]["dst"], Rect2(738 + 21 * i, 216, 21, 66), "第 %d 格" % i)
		assert_eq(cells[i]["src"], Rect2(84, 0, 21, 66), "第 %d 格" % i)
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]).find(LIGHT), 1, "格子畫在底之上")
	assert_eq(items[44]["tex"], BASE, "刻度層蓋在格子上面")
	assert_eq(items[46]["src"], Rect2(0, 40, 90, 40), "達標：クリア 換第 1 列（亮）")
	assert_eq(items[45]["src"], Rect2(0, 85, 85, 85), "沒滿：魂還是白")


func test_full_gauge() -> void:
	# 沒有 Rainbow 素材時滿魂退回 50 格黃格（舊行為），魂字白底上疊金（閃爍，見 test_soul_text_flickers_when_full）
	var items := _gauge(100.0)
	assert_eq(_cells(items).size(), 50)
	assert_eq(items[-2]["src"], Rect2(0, 170, 85, 85), "滿魂：魂換第 2 列（金）")
	assert_eq(items[-1]["src"], Rect2(0, 40, 90, 40))


func test_lower_norma_uses_its_row_and_clear_cell() -> void:
	# かんたん（norma 60）：底用第 2 列、刻度第 8 列，クリア 段從第 29 格起
	var items := _gauge(62.5, "Easy")
	assert_eq(items[0]["src"], Rect2(0, 2 * 84, 1195, 84))
	var cells := _cells(items)
	assert_eq(cells.size(), 31)
	assert_eq(cells[28]["src"], Rect2(0, 33, 21, 33))
	assert_eq(cells[29]["src"], Rect2(63, 0, 21, 66))
	assert_eq(cells[30]["src"], Rect2(84, 0, 21, 66))
	assert_eq(items[32]["src"], Rect2(0, 8 * 84, 1195, 84))
	assert_eq(items[-1]["src"], Rect2(0, 40, 90, 40), "62.5 ≥ 60 → 達標")


# ---- 點亮門檻、達標後的閃黃、滿魂的彩虹與魂火、魂字閃爍 ----
# 數值（60fps；「第 f 幀」從 &"gauge" 事件那一幀＝0 起算）。
# 下面的數值是測試自己的一份，不讀元件的常數。
#   亮幾格 ＝ floor(值 ÷ 2)，第一格沒有特例
#   閃黃：達標起每 0.5302s 一次，紅段的格子上疊黃短格（Gauge_Light 21×33 第 2 欄）9 幀 PULSE_A
#   彩虹：Rainbow.png 1056×1848 ＝ 24 格 1056×77（norma 80／70／60 各 8 格），貼在 (732,210)；
#         一格 0.085s、相鄰兩格交叉淡變；相位從第一次滿魂起算、再次滿魂不重設
#   淡入 FADE_IN（第 5 幀起不透明）、掉下來淡出 FADE_OUT（第 6 幀起消失）
#   魂火：Soul_Anime.png 1696×224 ＝ 8 格 212×224，貼在 (1764,89)，一格 3 幀，每次滿魂從第 0 格起
#   魂字：滿魂時白（第 1 列）上疊金（第 2 列），α ＝ 0.5 ＋ 0.4·sin(2π·age／(3.94/60))

const RAINBOW := SkinLoader.IMG + "Gauge/Rainbow.png"
const FIRE := SkinLoader.IMG + "Gauge/Soul_Anime.png"
const ALL := {BASE: Vector2i(1195, 756), LIGHT: Vector2i(126, 66), SOUL: Vector2i(85, 255),
		CLEAR: Vector2i(90, 80), RAINBOW: Vector2i(1056, 1848), FIRE: Vector2i(1696, 224)}
const DT := 1.0 / 60.0
const PULSE_A: Array[float] = [0.15, 0.37, 0.57, 0.81, 0.95, 0.79, 0.57, 0.38, 0.17]
const PULSE_PERIOD := 0.5302
const FADE_IN: Array[float] = [0.15, 0.41, 0.68, 0.71, 0.90]
const FADE_OUT: Array[float] = [0.98, 0.78, 0.65, 0.50, 0.28, 0.10]
const RB_SEC := 0.085
const RB_DST := Rect2(732, 210, 1056, 77)
const FIRE_DST := Rect2(1764, 89, 212, 224)
const PULSE_SRC := Rect2(42, 33, 21, 33)
const T0 := 10.0


## [元件, 固定值的 Judge]；sizes 預設全部素材都有
func _mk(gauge: float, course := "Oni", sizes := ALL, notes := "1111,") -> Array:
	var chart := TjaParser.parse("BPM:120\nCOURSE:%s\nLEVEL:5\n#START\n%s\n#END\n" % [course, notes])
	assert_eq(chart.error, "")
	var j := FixedJudge.new(chart.courses[chart.courses.keys()[0]])
	j.fixed.gauge = gauge
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = j
	var g := FxGauge.new()
	g.setup(c)
	return [g, j]


func _at(g: FxGauge, now: float, speed := 1.0) -> Array[Dictionary]:
	return g.draw_list(FxClock.make(null, now, speed))


func _ev(g: FxGauge, t: float, clear: bool, full: bool) -> void:
	g.on_event({"type": &"gauge", "t": t, "clear": clear, "full": full})


func _of(items: Array[Dictionary], path: String) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == path)


## 格子（不含閃黃那層：閃黃一律帶 mod）
func _plain_cells(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == LIGHT and not it.has("mod"))


func _pulses(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == LIGHT and it.has("mod"))


## 兩筆彩虹疊起來的整體不透明度
func _rb_alpha(items: Array[Dictionary]) -> float:
	var rb := _of(items, RAINBOW)
	var keep := 1.0
	for it in rb:
		keep *= 1.0 - (it["mod"] as Color).a if it.has("mod") else 0.0
	return 1.0 - keep


func test_cell_count_boundaries() -> void:
	# 亮的格數 ＝ floor(值 ÷ 2)，第一格沒有特例。58.0 是浮點陷阱：0.58 × 50 ＝ 28.999…
	var table := {0.0: 0, 1.99: 0, 2.0: 1, 2.06: 1, 57.99: 28, 58.0: 29, 79.99: 39, 79.999999: 39, 80.0: 40, 99.99: 49,
			-5.0: 0, -0.01: 0}
	for v: float in table:
		var g: FxGauge = _mk(v, "Oni", ALL)[0]
		assert_eq(_plain_cells(_at(g, 0.2)).size(), table[v], "值 %s" % v)
	# 超過 100 夾到 50 格（用沒有 Rainbow 的皮膚：有的話滿魂是彩虹、格子不畫）
	var no_rb := {BASE: Vector2i(1195, 756), LIGHT: Vector2i(126, 66), SOUL: Vector2i(85, 255), CLEAR: Vector2i(90, 80)}
	for v: float in [100.0, 120.0, 1000.0]:
		var g: FxGauge = _mk(v, "Oni", no_rb)[0]
		assert_eq(_plain_cells(_at(g, 0.2)).size(), 50, "值 %s 夾到 50 格" % v)


func test_hard_norma_70_cells_and_clear_cell() -> void:
	# むずかしい（norma 70）：底第 1 列、刻度第 7 列，クリア 段從第 34 格起（70% × 50 ＝ 35 格，index 34）
	var items := _gauge(70.0, "Hard")
	assert_eq(items[0]["src"], Rect2(0, 84, 1195, 84))
	var cells := _cells(items)
	assert_eq(cells.size(), 35, "70.0 → 35 格")
	assert_eq(cells[33]["src"], Rect2(0, 33, 21, 33), "第 33 格還是紅短格")
	assert_eq(cells[34]["src"], Rect2(63, 0, 21, 66), "第 34 格是クリア 段第一格")
	assert_eq(cells[34]["dst"], Rect2(738 + 21 * 34, 216, 21, 66))
	assert_eq(items[-1]["src"], Rect2(0, 40, 90, 40), "70.0 ≥ 70 → 達標")
	# 69.99 → 34 格、還沒達標，全是紅短格
	var below := _gauge(69.99, "Hard")
	assert_eq(_cells(below).size(), 34)
	assert_eq(_cells(below)[33]["src"], Rect2(0, 33, 21, 33))
	assert_eq(below[-1]["src"], Rect2(0, 0, 90, 40), "69.99 < 70 → 未達標")
	assert_eq(_cells(_gauge(62.5, "Hard")).size(), 31)


func test_clear_pulse_frames() -> void:
	# 達標那一下起每 0.5302s 閃一次黃：紅段（第 0–38 格）每格疊黃短格，9 幀
	var g: FxGauge = _mk(85.0)[0]
	_ev(g, T0, true, false)
	for f in 40:
		var p := _pulses(_at(g, T0 + f * DT))
		if f < 9:
			assert_eq(p.size(), 39, "第 %d 幀：紅段 39 格都閃" % f)
			assert_almost_eq((p[0]["mod"] as Color).a, PULSE_A[f], 1e-6, "第 %d 幀的不透明度" % f)
			assert_eq(p[0]["src"], PULSE_SRC)
			assert_eq(p[5]["dst"], Rect2(738 + 21 * 5, 249, 21, 33))
		elif f < 32:
			assert_eq(p.size(), 0, "第 %d 幀不閃" % f)
	# 第 32 幀：32/60 − 0.5302 ＝ 0.0031s → 下一次的第 0 幀
	assert_almost_eq((_pulses(_at(g, T0 + 32 * DT))[0]["mod"] as Color).a, PULSE_A[0], 1e-6)
	# 下一次的第 4 幀
	assert_almost_eq((_pulses(_at(g, T0 + PULSE_PERIOD + 4.2 * DT))[0]["mod"] as Color).a, PULSE_A[4], 1e-6)


func test_no_pulse_before_clear() -> void:
	var g: FxGauge = _mk(79.0)[0]
	for f in 40:
		assert_eq(_pulses(_at(g, T0 + f * DT)).size(), 0)


func test_pulse_after_seek_runs_from_real_time() -> void:
	# seek 進達標段（沒有事件）：閃黃還是週期性的，從實際時間 0 起算
	var g: FxGauge = _mk(85.0)[0]
	g.reset()
	assert_almost_eq((_pulses(_at(g, 3 * PULSE_PERIOD + 2.2 * DT))[0]["mod"] as Color).a, PULSE_A[2], 1e-6)
	assert_eq(_pulses(_at(g, 3 * PULSE_PERIOD + 20 * DT)).size(), 0)


func test_pulse_half_speed_keeps_real_time() -> void:
	# 閃黃照實際時間（週期 31.8 幀 ≠ 2 拍 32.7 幀）：0.5 倍速時譜面時間要走 0.5 倍
	var g: FxGauge = _mk(85.0)[0]
	_ev(g, T0, true, false)
	for f in 9:
		var p := _pulses(_at(g, T0 + f * DT * 0.5, 0.5))
		assert_almost_eq((p[0]["mod"] as Color).a, PULSE_A[f], 1e-6, "0.5 倍速第 %d 幀" % f)
	assert_eq(_pulses(_at(g, T0 + 12 * DT * 0.5, 0.5)).size(), 0)


func test_rainbow_fades_in_then_covers_cells() -> void:
	var r: Array = _mk(99.99)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	_ev(g, T0 - 1.0, true, false)
	assert_eq(_of(_at(g, T0 - DT), RAINBOW).size(), 0, "還沒滿：沒有彩虹")
	j.fixed.gauge = 100.0
	_ev(g, T0, true, true)
	for f in 8:
		var items := _at(g, T0 + f * DT)
		var want := FADE_IN[f] if f < FADE_IN.size() else 1.0
		assert_almost_eq(_rb_alpha(items), want, 1e-4, "第 %d 幀彩虹的整體不透明度" % f)
		assert_eq(_plain_cells(items).size(), 50 if f < FADE_IN.size() else 0, "第 %d 幀：淡入中底下還有格子" % f)
		var rb := _of(items, RAINBOW)
		assert_eq(rb[0]["dst"], RB_DST)
		var base_idx := items.find(rb[0])
		assert_gt(base_idx, items.find(_plain_cells(items)[0]) if f < FADE_IN.size() else 0, "彩虹在格子上面")
		assert_lt(base_idx, items.size() - 3, "刻度層、魂、クリア 在彩虹上面")


func test_rainbow_cycle_frames() -> void:
	# 一格 0.085s、8 格一圈；相位＝滿魂起的實際秒 ÷ 0.085，畫第 i 格，再疊第 i+1 格（α＝小數部分）
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	for f: int in [5, 12, 30, 41, 60, 97]:
		var p := f * DT / RB_SEC
		var i := int(floor(p)) % 8
		var frac: float = p - floor(p)
		var rb := _of(_at(g, T0 + f * DT), RAINBOW)
		assert_eq(rb.size(), 2, "第 %d 幀" % f)
		assert_eq(rb[0]["src"], Rect2(0, i * 77, 1056, 77), "第 %d 幀是第 %d 格" % [f, i])
		assert_eq(rb[1]["src"], Rect2(0, ((i + 1) % 8) * 77, 1056, 77))
		assert_almost_eq((rb[1]["mod"] as Color).a, frac, 1e-4, "第 %d 幀疊下一格的比例" % f)
		assert_almost_eq((rb[0]["mod"] as Color).a, 1.0, 1e-4, "不透明時第 i 格不透明")


func test_rainbow_uses_norma_group() -> void:
	# Rainbow 每 8 格一組，階梯位置對應 norma 80／70／60（素材結構）
	for row: Array in [["Oni", 0], ["Hard", 8], ["Easy", 16]]:
		var g: FxGauge = _mk(100.0, row[0])[0]
		_ev(g, T0, true, true)
		var rb := _of(_at(g, T0 + 10 * DT), RAINBOW)
		assert_eq(rb[0]["src"], Rect2(0, (row[1] + 1) * 77, 1056, 77), "%s：第 10 幀是該組第 1 格" % row[0])


func test_rainbow_phase_continues_on_refull_fire_restarts() -> void:
	# 兩次滿魂：彩虹相位相差 14.00 圈（不重設），魂火每次從第 0 格起
	var r: Array = _mk(100.0)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	_ev(g, T0, true, true)
	j.fixed.gauge = 99.64
	_ev(g, T0 + 2.0, true, false)
	j.fixed.gauge = 100.0
	var t2 := T0 + 2.3
	_ev(g, t2, true, true)
	var now := t2 + 40 * DT
	var p := (now - T0) / RB_SEC
	var rb := _of(_at(g, now), RAINBOW)
	assert_eq(rb[0]["src"], Rect2(0, (int(floor(p)) % 8) * 77, 1056, 77), "彩虹相位從第一次滿魂起算")
	assert_eq(_of(_at(g, t2 + 2 * DT), FIRE)[0]["src"], Rect2(0, 0, 212, 224), "魂火重新從第 0 格")
	assert_eq(_of(_at(g, t2 + 3 * DT), FIRE)[0]["src"], Rect2(212, 0, 212, 224))


func test_rainbow_fades_out_when_dropping() -> void:
	var r: Array = _mk(100.0)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	_ev(g, T0, true, true)
	j.fixed.gauge = 99.64
	var t1 := T0 + 3.0
	_ev(g, t1, true, false)
	for f in 8:
		var items := _at(g, t1 + f * DT)
		var want := FADE_OUT[f] if f < FADE_OUT.size() else 0.0
		assert_almost_eq(_rb_alpha(items), want, 1e-4, "第 %d 幀彩虹淡出" % f)
		assert_eq(_plain_cells(items).size(), 49, "底下是 49 格")
		assert_eq(_of(items, FIRE).size(), 0, "不滿：魂火立刻消失")
		assert_eq(_of(items, SOUL).size(), 1, "不滿：魂只剩白")


func test_fire_frames() -> void:
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	for f in 50:
		var fire := _of(_at(g, T0 + f * DT), FIRE)
		assert_eq(fire.size(), 1, "第 %d 幀" % f)
		assert_eq(fire[0]["dst"], FIRE_DST)
		assert_eq(fire[0]["src"], Rect2(212 * (floori(f / 3.0) % 8), 0, 212, 224), "第 %d 幀是第 %d 格" % [f, floori(f / 3.0) % 8])
	var items := _at(g, T0)
	assert_lt(items.find(_of(items, FIRE)[0]), items.find(_of(items, SOUL)[0]), "魂火在魂字下面")


func test_fire_half_speed_keeps_real_time() -> void:
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	for f in 30:
		var fire := _of(_at(g, T0 + f * DT * 0.5, 0.5), FIRE)
		assert_eq(fire[0]["src"], Rect2(212 * (floori(f / 3.0) % 8), 0, 212, 224), "0.5 倍速第 %d 幀" % f)
	assert_almost_eq(_rb_alpha(_at(g, T0 + 2 * DT * 0.5, 0.5)), FADE_IN[2], 1e-4, "淡入也照實際時間")


func test_soul_text_flickers_when_full() -> void:
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	var period := 3.94 / 60.0
	for k in 12:
		var age := k * period / 8.0
		var s := _of(_at(g, T0 + age), SOUL)
		assert_eq(s.size(), 2, "白＋金")
		assert_eq(s[0]["src"], Rect2(0, 85, 85, 85))
		assert_false(s[0].has("mod"))
		assert_eq(s[1]["src"], Rect2(0, 170, 85, 85))
		assert_almost_eq((s[1]["mod"] as Color).a, 0.5 + 0.4 * sin(TAU * age / period), 1e-4, "age %f" % age)
	var g2: FxGauge = _mk(85.0)[0]
	var s2 := _of(_at(g2, T0), SOUL)
	assert_eq(s2.size(), 1, "達標但沒滿：只有白")
	assert_eq(s2[0]["src"], Rect2(0, 85, 85, 85))


func test_seek_into_full_skips_fade_in() -> void:
	# seek 到滿魂中間（沒有事件）：彩虹直接不透明、魂火與魂字照實際時間，不補淡入
	var g: FxGauge = _mk(100.0)[0]
	g.reset()
	var items := _at(g, 50.0)
	assert_almost_eq(_rb_alpha(items), 1.0, 1e-4)
	assert_eq(_plain_cells(items).size(), 0)
	assert_eq(_of(items, FIRE).size(), 1)
	assert_eq(_of(items, SOUL).size(), 2)


func test_seek_clears_fade_out_leftover() -> void:
	# 掉魂淡出中 seek 走：不留彩虹殘影
	var r: Array = _mk(100.0)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	_ev(g, T0, true, true)
	j.fixed.gauge = 99.0
	_ev(g, T0 + 1.0, true, false)
	g.reset()
	assert_eq(_of(_at(g, T0 + 1.0 + 2 * DT), RAINBOW).size(), 0)


func test_repeated_calls_same_list() -> void:
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	var c := FxClock.make(null, T0 + 3 * DT, 1.0)
	assert_eq(g.draw_list(c), g.draw_list(c))


func test_clock_pulled_back_before_event() -> void:
	# 時鐘被音訊收斂往回拉：年齡是小小的負值，當第 0 幀
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	var items := _at(g, T0 - 0.004)
	assert_almost_eq(_rb_alpha(items), FADE_IN[0], 1e-4)
	assert_eq(_of(items, FIRE)[0]["src"], Rect2(0, 0, 212, 224))
	var g2: FxGauge = _mk(85.0)[0]
	_ev(g2, T0, true, false)
	assert_almost_eq((_pulses(_at(g2, T0 - 0.004))[0]["mod"] as Color).a, PULSE_A[0], 1e-6)


func test_missing_rainbow_and_fire_textures() -> void:
	# 皮膚缺 Rainbow／Soul_Anime：滿魂退回黃格、沒有魂火，不噴錯
	var g: FxGauge = _mk(100.0, "Oni", {BASE: Vector2i(1195, 756), LIGHT: Vector2i(126, 66), SOUL: Vector2i(85, 255)})[0]
	_ev(g, T0, true, true)
	var items := _at(g, T0 + 3 * DT)
	assert_eq(_plain_cells(items).size(), 50)
	assert_eq(_of(items, RAINBOW).size(), 0)
	assert_eq(_of(items, FIRE).size(), 0)
	var empty: FxGauge = _mk(100.0, "Oni", {})[0]
	_ev(empty, T0, true, true)
	assert_eq(_at(empty, T0 + 3 * DT), [] as Array[Dictionary], "全部缺圖：清單是空的")


func test_preload_only_when_gauge_can_fill() -> void:
	# 有音符的譜在 setup 就解碼 Rainbow（7.8MB）與 Soul_Anime，滿魂那一刻不卡；只有黃條（魂槽不會動）的不載
	var r: Array = _mk(0.0)
	var g: FxGauge = r[0]
	assert_true(g.ctx.skin._tex.has(RAINBOW), "有音符：setup 就載彩虹")
	assert_true(g.ctx.skin._tex.has(FIRE), "有音符：setup 就載魂火")
	var r2: Array = _mk(0.0, "Oni", ALL, "5008,")
	assert_false((r2[0] as FxGauge).ctx.skin._tex.has(RAINBOW), "沒有音符：不載")
	assert_false((r2[0] as FxGauge).ctx.skin._tex.has(FIRE))


func test_no_rainbow_load_when_drawing_unfilled() -> void:
	# 沒滿時 draw_list 不可以去碰 Rainbow（不然只有黃條的譜第一幀就解碼 7.8MB）
	var r: Array = _mk(0.0, "Oni", ALL, "5008,")
	var g: FxGauge = r[0]
	_at(g, 0.2)
	assert_false(g.ctx.skin._tex.has(RAINBOW), "沒滿：畫過也不載彩虹")
	assert_false(g.ctx.skin._tex.has(FIRE), "沒滿：畫過也不載魂火")


func test_rainbow_phase_half_speed_keeps_real_time() -> void:
	# 彩虹的格相位與交叉淡變照實際時間：0.5 倍速、譜面時間走 f*DT*0.5，要跟 1.0 倍速第 f 幀一樣
	# （用譜面秒當齡的話相位只走一半）
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	for f: int in [5, 12, 30, 41, 60, 97]:
		var p := f * DT / RB_SEC
		var i := int(floor(p)) % 8
		var frac: float = p - floor(p)
		var rb := _of(_at(g, T0 + f * DT * 0.5, 0.5), RAINBOW)
		assert_eq(rb.size(), 2, "0.5 倍速第 %d 幀" % f)
		assert_eq(rb[0]["src"], Rect2(0, i * 77, 1056, 77), "0.5 倍速第 %d 幀是第 %d 格" % [f, i])
		assert_eq(rb[1]["src"], Rect2(0, ((i + 1) % 8) * 77, 1056, 77))
		assert_almost_eq((rb[1]["mod"] as Color).a, frac, 1e-4, "0.5 倍速第 %d 幀疊下一格的比例" % f)
	for f in 8:  # 淡入的 α 也照實際時間
		var want := FADE_IN[f] if f < FADE_IN.size() else 1.0
		assert_almost_eq(_rb_alpha(_at(g, T0 + f * DT * 0.5, 0.5)), want, 1e-4, "0.5 倍速淡入第 %d 幀" % f)


func test_soul_flicker_half_speed_keeps_real_time() -> void:
	var g: FxGauge = _mk(100.0)[0]
	_ev(g, T0, true, true)
	var period := 3.94 / 60.0
	for k in 12:
		var age := k * period / 8.0  # 實際秒
		var s := _of(_at(g, T0 + age * 0.5, 0.5), SOUL)
		assert_eq(s.size(), 2)
		assert_almost_eq((s[1]["mod"] as Color).a, 0.5 + 0.4 * sin(TAU * age / period), 1e-4, "0.5 倍速 age %f" % age)


func test_seek_into_full_then_drop_has_no_fade_out() -> void:
	# 已知的選擇（釘住現況）：seek 進滿魂段（reset 後沒有任何事件）之後掉魂，彩虹立刻消失、沒有 6 幀淡出。
	# 原因：on_event 只在見過滿魂事件（_full_t 有值）時才記掉魂時刻。反向做法（把 clear 變化誤當掉魂）更糟，所以不補。
	# 只影響 seek 後的第一次掉魂；之後再滿再掉恢復正常（見最後一段）。
	var r: Array = _mk(100.0)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	g.reset()
	assert_almost_eq(_rb_alpha(_at(g, 50.0)), 1.0, 1e-4, "seek 進來：滿魂、直接不透明")
	j.fixed.gauge = 99.0
	var t1 := 51.0
	_ev(g, t1, true, false)
	for f in 8:
		var items := _at(g, t1 + f * DT)
		assert_eq(_of(items, RAINBOW).size(), 0, "掉魂第 %d 幀：沒有彩虹（沒有淡出）" % f)
		assert_eq(_plain_cells(items).size(), 49)
	# 之後再滿、再掉：淡入淡出恢復正常
	j.fixed.gauge = 100.0
	_ev(g, t1 + 1.0, true, true)
	assert_almost_eq(_rb_alpha(_at(g, t1 + 1.0 + DT)), FADE_IN[1], 1e-4)
	j.fixed.gauge = 99.0
	_ev(g, t1 + 2.0, true, false)
	assert_almost_eq(_rb_alpha(_at(g, t1 + 2.0 + DT)), FADE_OUT[1], 1e-4)


func test_repeated_calls_same_list_without_events() -> void:
	# 無事件路徑（seek 後、ctx.judge 現況是滿／達標）：同一個 clock 呼叫兩次，結果相同（draw_list 沒有偷改狀態）
	for gauge: float in [100.0, 85.0]:
		var g: FxGauge = _mk(gauge)[0]
		g.reset()
		var c := FxClock.make(null, 50.0 + 3 * DT, 1.0)
		var first := g.draw_list(c)
		assert_gt(first.size(), 4, "gauge %s 有畫東西" % gauge)
		assert_eq(g.draw_list(c), first, "gauge %s 兩次相同" % gauge)
		# 再往後一幀再回來：也不受前一次呼叫影響
		g.draw_list(FxClock.make(null, 50.0 + 20 * DT, 1.0))
		assert_eq(g.draw_list(c), first, "gauge %s 繞一圈回來還是相同" % gauge)


# ---- 新亮一格的光暈 ----
# 數值：
#   Gauge/Gauge_Light_Glow.png 120×83 ＝ 4 欄 30×83（紅／青／クリア 段第一格黃／其餘黃，同 Gauge_Light 的欄序）
#   整欄 30×83 貼在 (格左緣 − 5, 208)（Gauge_Light 高格原點 (格左緣, 216) 往左 5、往上 8），一般混色，
#   畫在格子（與閃黃）之上、刻度層之下（刻度把它也壓暗）
#   從格子亮的那一刻（hit 事件）起 35 幀，不透明度 GLOW_A；照實際時間
#   掉格不亮、重亮再亮；同一幀亮兩格兩格都亮；seek（reset）不補播；畫面上沒亮的格子不畫光暈

const GLOW := SkinLoader.IMG + "Gauge/Gauge_Light_Glow.png"
const GLOW_SIZES := {BASE: Vector2i(1195, 756), LIGHT: Vector2i(126, 66), SOUL: Vector2i(85, 255),
		CLEAR: Vector2i(90, 80), RAINBOW: Vector2i(1056, 1848), FIRE: Vector2i(1696, 224), GLOW: Vector2i(120, 83)}
const GLOW_A: Array[float] = [0.87, 0.87, 0.86, 0.84, 0.83, 0.81, 0.79, 0.77, 0.75, 0.71, 0.70, 0.68, 0.65, 0.63, 0.60,
		0.57, 0.55, 0.52, 0.49, 0.48, 0.44, 0.41, 0.40, 0.37, 0.34, 0.32, 0.29, 0.25, 0.24, 0.19, 0.17, 0.13, 0.11, 0.08, 0.05]


func _hit(g: FxGauge, t: float) -> void:
	g.on_event({"type": &"hit", "t": t})


func _bad(g: FxGauge, t: float) -> void:
	g.on_event({"type": &"bad", "t": t, "passed": true})


func _glows(items: Array[Dictionary]) -> Array[Dictionary]:
	return _of(items, GLOW)


## 第 i 格光暈的 dst
func _glow_dst(i: int) -> Rect2:
	return Rect2(738 + 21 * i - 5, 208, 30, 83)


func test_glow_frames_on_new_cell() -> void:
	# 9.0（4 格）→ 10.0（5 格）：第 4 格亮，紅光暈（第 0 欄）35 幀
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	j.fixed.gauge = 10.0
	_hit(g, T0)
	for f in 40:
		var gl := _glows(_at(g, T0 + f * DT))
		if f < GLOW_A.size():
			assert_eq(gl.size(), 1, "第 %d 幀有光暈" % f)
			assert_eq(gl[0]["dst"], _glow_dst(4))
			assert_eq(gl[0]["src"], Rect2(0, 0, 30, 83), "紅格用第 0 欄")
			assert_almost_eq((gl[0]["mod"] as Color).a, GLOW_A[f], 1e-6, "第 %d 幀的不透明度" % f)
			assert_false(gl[0].has("blend"), "一般混色")
		else:
			assert_eq(gl.size(), 0, "第 %d 幀已消失" % f)


func test_glow_between_cells_and_tick_layer() -> void:
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	(r[1] as FixedJudge).fixed.gauge = 10.0
	_hit(g, T0)
	var items := _at(g, T0 + 2 * DT)
	var gi := items.find(_glows(items)[0])
	assert_gt(gi, items.find(_plain_cells(items)[-1]), "光暈在格子之上")
	var ticks := _of(items, BASE)
	assert_lt(gi, items.find(ticks[1]), "光暈在刻度層之下（刻度壓暗的地方不被光暈拉亮）")


func test_glow_under_rainbow_on_full_transition() -> void:
	# 第 50 格亮起的那一下剛好滿魂：彩虹淡入（第 0–4 幀）期間光暈要在彩虹之下；彩虹全不透明（第 5 幀起）就不畫光暈
	var sizes := ALL.duplicate()
	sizes[GLOW] = Vector2i(120, 83)
	var r: Array = _mk(98.0, "Oni", sizes)
	var g: FxGauge = r[0]
	(r[1] as FixedJudge).fixed.gauge = 100.0
	_hit(g, T0)
	_ev(g, T0, true, true)
	for f in FADE_IN.size():
		var items := _at(g, T0 + f * DT)
		var gl := _glows(items)
		assert_eq(gl.size(), 1, "第 %d 幀：淡入中，第 50 格的光暈還在" % f)
		assert_lt(items.find(gl[0]), items.find(_of(items, RAINBOW)[0]), "第 %d 幀：光暈在彩虹之下" % f)
	assert_eq(_glows(_at(g, T0 + FADE_IN.size() * DT)).size(), 0, "彩虹全不透明：不畫光暈")


func test_no_glow_without_new_cell() -> void:
	# 打中但格數沒變（9.0 → 9.18）：不亮；沒事件：不亮
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	assert_eq(_glows(_at(g, T0)).size(), 0, "沒事件不亮")
	(r[1] as FixedJudge).fixed.gauge = 9.18
	_hit(g, T0)
	assert_eq(_glows(_at(g, T0 + DT)).size(), 0, "格數沒變不亮")


func test_glow_two_cells_same_frame_and_consecutive() -> void:
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	j.fixed.gauge = 12.0  # 4 → 6 格：第 4、5 格同時亮
	_hit(g, T0)
	var gl := _glows(_at(g, T0 + 3 * DT))
	assert_eq(gl.map(func(it: Dictionary) -> Rect2: return it["dst"]), [_glow_dst(4), _glow_dst(5)])
	j.fixed.gauge = 14.0  # 10 幀後第 6 格亮：各自的年齡
	_hit(g, T0 + 10 * DT)
	gl = _glows(_at(g, T0 + 12 * DT))
	assert_eq(gl.size(), 3)
	assert_almost_eq((gl[0]["mod"] as Color).a, GLOW_A[12], 1e-6, "第 4 格第 12 幀")
	assert_almost_eq((gl[2]["mod"] as Color).a, GLOW_A[2], 1e-6, "第 6 格第 2 幀")
	assert_eq(gl[2]["dst"], _glow_dst(6))


func test_glow_drop_does_not_glow_and_relight_restarts() -> void:
	# 掉一格後又亮回來：重亮那一格重新亮（a 0.61→0 跟一般的一樣）
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	j.fixed.gauge = 10.0
	_hit(g, T0)
	j.fixed.gauge = 9.64  # 掉回 4 格
	_bad(g, T0 + 5 * DT)
	for f in range(5, 10):
		assert_eq(_glows(_at(g, T0 + f * DT)).size(), 0, "掉格：第 4 格沒亮，光暈也不畫（第 %d 幀）" % f)
	j.fixed.gauge = 9.0
	_bad(g, T0 + 6 * DT)
	assert_eq(_glows(_at(g, T0 + 7 * DT)).size(), 0, "繼續掉也不亮")
	j.fixed.gauge = 10.0
	_hit(g, T0 + 10 * DT)
	var gl := _glows(_at(g, T0 + 10 * DT))
	assert_eq(gl.size(), 1, "重亮")
	assert_almost_eq((gl[0]["mod"] as Color).a, GLOW_A[0], 1e-6, "從第 0 幀重來")


func test_glow_not_replayed_after_seek() -> void:
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	j.fixed.gauge = 10.0
	_hit(g, T0)
	g.reset()
	assert_eq(_glows(_at(g, T0 + DT)).size(), 0, "seek：進行中的光暈清掉")
	# seek 到已經 20 格的地方：reset 以現況為基準，下一下打中沒有新格不亮、有新格只亮新的那一格
	j.fixed.gauge = 40.5
	g.reset()
	_hit(g, T0 + 1.0)
	assert_eq(_glows(_at(g, T0 + 1.0 + DT)).size(), 0, "seek 後第一下沒新格：不補播前面 20 格")
	j.fixed.gauge = 42.0
	_hit(g, T0 + 2.0)
	var gl := _glows(_at(g, T0 + 2.0 + DT))
	assert_eq(gl.size(), 1)
	assert_eq(gl[0]["dst"], _glow_dst(20))


func test_glow_clear_section_columns() -> void:
	# おに（norma 80）クリア 段：第 39 格（第一格）用第 2 欄、之後用第 3 欄；dst 一樣以 (格左緣 − 5, 208) 貼
	var r: Array = _mk(77.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	var j: FixedJudge = r[1]
	j.fixed.gauge = 82.0  # 38 → 41 格：第 38（紅）、39（第一格）、40
	_hit(g, T0)
	var gl := _glows(_at(g, T0 + DT))
	assert_eq(gl.map(func(it: Dictionary) -> Rect2: return it["src"]),
			[Rect2(0, 0, 30, 83), Rect2(60, 0, 30, 83), Rect2(90, 0, 30, 83)])
	assert_eq(gl[1]["dst"], _glow_dst(39))


func test_glow_half_speed_keeps_real_time() -> void:
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	(r[1] as FixedJudge).fixed.gauge = 10.0
	_hit(g, T0)
	for f in 40:
		var gl := _glows(_at(g, T0 + f * DT * 0.5, 0.5))
		if f < GLOW_A.size():
			assert_almost_eq((gl[0]["mod"] as Color).a, GLOW_A[f], 1e-6, "0.5 倍速第 %d 幀" % f)
		else:
			assert_eq(gl.size(), 0, "0.5 倍速第 %d 幀已消失" % f)


func test_glow_missing_texture() -> void:
	# 皮膚缺 Gauge_Light_Glow：不畫光暈、其餘照舊、不噴錯
	var r: Array = _mk(9.0, "Oni", ALL)
	var g: FxGauge = r[0]
	(r[1] as FixedJudge).fixed.gauge = 10.0
	_hit(g, T0)
	var items := _at(g, T0 + DT)
	assert_eq(_glows(items).size(), 0)
	assert_eq(_plain_cells(items).size(), 5)


func test_glow_repeated_calls_same_list() -> void:
	var r: Array = _mk(9.0, "Oni", GLOW_SIZES)
	var g: FxGauge = r[0]
	(r[1] as FixedJudge).fixed.gauge = 10.0
	_hit(g, T0)
	var c := FxClock.make(null, T0 + 3 * DT, 1.0)
	assert_eq(g.draw_list(c), g.draw_list(c))


func test_glow_preloaded_when_gauge_can_fill() -> void:
	var g: FxGauge = _mk(0.0, "Oni", GLOW_SIZES)[0]
	assert_true(g.ctx.skin._tex.has(GLOW), "有音符：setup 就載光暈")
	var g2: FxGauge = _mk(0.0, "Oni", GLOW_SIZES, "5008,")[0]
	assert_false(g2.ctx.skin._tex.has(GLOW), "沒有音符：不載")
