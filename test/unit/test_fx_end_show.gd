extends GutTest

# FxEndShow：曲終演出（過關、失敗）。期望值照表手抄，不 import 元件常數。
# 表的「F+i」＝演出第 i 個看得到的幀；起點在第 0 幀之前半幀 → τ＝(i＋0.5)／60 實際秒。
# 譜面：BPM 120、一顆咚在 0 秒 → 演出起點＝0＋1.5＝1.5 譜面秒。
# Godot 的 "rot" 正值＝畫面上順時針（y 朝下）；「逆時針」是負值。

const E := "Image/04.EnsoGame/End/"
const CHARA := E + "Chara.png"
const TEXT := E + "Text.png"
const STAR := E + "Star.png"
const FAN := E + "Fan.png"
const CONF := E + "Confetti.png"
const FC_TEXT := E + "FullCombo_Text.png"
const DFC_TEXT := E + "DondaFullCombo_Text.png"
const DFC_BG := E + "DondaFullCombo_Background.png"
const START := 1.5


func _fx(result: StringName) -> FxEndShow:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var sizes := {CHARA: Vector2i(1200, 750), TEXT: Vector2i(800, 300), STAR: Vector2i(64, 64), FAN: Vector2i(700, 1320),
			CONF: Vector2i(5200, 1840), FC_TEXT: Vector2i(800, 400), DFC_TEXT: Vector2i(1000, 400), DFC_BG: Vector2i(1422, 240)}
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	assert_almost_eq(EndShow.start_time(c.judge.playlist), START, 1e-6, "前提：起點 1.5")
	var fx := FxEndShow.new()
	fx.setup(c)
	c.end_result = result
	return fx


## 起點之後 τ 實際秒的清單
func _tau(fx: FxEndShow, tau: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, START + tau * speed, speed))


## 表第 F+i 幀的清單
func _at(fx: FxEndShow, i: float) -> Array[Dictionary]:
	return _tau(fx, (i + 0.5) / 60.0)


func _of(items: Array, rel: String) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex") == rel)


## Chara.png 的格號（6 欄 × 3 列、每格 200×250，列優先）→ 那一筆
func _cells(items: Array) -> Dictionary:
	var out := {}
	for it: Dictionary in _of(items, CHARA):
		var s: Rect2 = it["src"]
		out[int(s.position.x / 200.0) + 6 * int(s.position.y / 250.0)] = it
	return out


func _rot_deg(it: Dictionary) -> float:
	return rad_to_deg(float(it.get("rot", 0.0)))


func _white(it: Dictionary) -> float:
	return (it["mod"] as Color).r if it.get("fx", "") == FxWhite.FX else 0.0


func _fades(items: Array) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it.has("rect"))


func _assert_cell(cells: Dictionary, cell: int, x: float, y: float, tol: float, tag: String) -> void:
	assert_true(cells.has(cell), "%s：有 c%d（實得 %s）" % [tag, cell, cells.keys()])
	if not cells.has(cell):
		return
	var d: Rect2 = cells[cell]["dst"]
	assert_almost_eq(d.position.x, x, tol, "%s c%d x" % [tag, cell])
	assert_almost_eq(d.position.y, y, tol, "%s c%d y" % [tag, cell])
	assert_almost_eq(d.size, Vector2(200, 250), Vector2(0.01, 0.01), "%s c%d 1:1" % [tag, cell])


func test_nothing_when_no_result_or_before_start() -> void:
	var none := _fx(&"")
	for tau in [0.0, 0.5, 1.2, 7.5, 9.5]:
		assert_eq(_tau(none, tau), [] as Array[Dictionary], "沒有結果（練習局沒過關、還沒到）→ 不畫（τ %s）" % tau)
	for r: StringName in [&"clear", &"fail"]:
		var fx := _fx(r)
		# 結果比起點早最多一個輸出延遲就有值：起點之前不畫
		for tau in [-0.2, -1.0 / 120.0, -1e-4]:
			assert_eq(_tau(fx, tau), [] as Array[Dictionary], "%s：起點之前不畫（τ %s）" % [r, tau])
		assert_false(_tau(fx, 1.0 / 120.0).is_empty(), "%s：起點之後有畫" % r)


func test_clear_chara_cells_and_positions() -> void:
	var fx := _fx(&"clear")
	# 表：[F+i, 左格, 左 x, 左 y, 右格, 右 x, 右 y, 容忍]
	var table := [
		[0, 0, 1065, 276, 1, 1147, 276, 0.5],
		[9, 6, 1057, 276, 7, 1155, 276, 0.5],
		[24, 6, 810, 276, 7, 1402, 276, 1.0],  # 外移 1057−322·(1−(1−15/29)²)＝810
		[45, 0, 717, 276, 1, 1495, 276, 0.5],
		[49, 12, 732, 236, 13, 1480, 236, 0.5],
		[52, 2, 732, 236, 3, 1480, 236, 0.5],
		[55, 8, 753, 276, 9, 1458, 276, 0.5],
		[60, 14, 775, 276, 15, 1436, 276, 0.5],
		[300, 14, 775, 276, 15, 1436, 276, 0.5],
	]
	for row: Array in table:
		var tag := "F+%d" % row[0]
		var cells := _cells(_at(fx, row[0]))
		assert_eq(cells.size(), 2, "%s：左右各一格" % tag)
		_assert_cell(cells, row[1], row[2], row[3], row[7], tag)
		_assert_cell(cells, row[4], row[5], row[6], row[7], tag)
	# 淡入：F+4 的 α .515
	for it: Dictionary in _of(_at(fx, 4), CHARA):
		var a: float = (it["mod"] as Color).a
		assert_true(a >= 0.45 and a <= 0.58, "F+4 角色 α 在 0.45–0.58（實得 %s）" % a)
	for it: Dictionary in _of(_at(fx, 30), CHARA):
		assert_almost_eq((it["mod"] as Color).a if it.has("mod") else 1.0, 1.0, 1e-6, "外移時不透明")
		assert_false(it.has("rot"), "過關的角色不旋轉")


func test_clear_text_reveals_per_glyph() -> void:
	var fx := _fx(&"clear")
	# Text.png 下列（y 150–300）；五字切界 x＝149／248／293／423／538／650
	var glyphs := func(i: int) -> Dictionary:
		var out := {}
		for it: Dictionary in _of(_at(fx, i), TEXT):
			var s: Rect2 = it["src"]
			assert_almost_eq(s.position.y, 150.0, 1e-6, "F+%d：用下列（クリア成功）" % i)
			out[int(s.position.x)] = it
		return out
	assert_true(glyphs.call(16).is_empty(), "F+16 還沒有字（ク F+17.0 起）")
	var g20: Dictionary = glyphs.call(20)
	assert_eq(g20.keys().size(), 2, "F+20 只有ク、リ（實得 %s）" % [g20.keys()])
	assert_true(g20.has(149) and g20.has(248), "F+20 是ク（x 149）與リ（x 248）")
	if g20.has(248):
		assert_eq((g20[248]["src"] as Rect2).size.x, 45.0, "リ寬 248→293")
	var g26: Dictionary = glyphs.call(26)
	assert_true(g26.has(149), "F+26 有ク")
	if g26.has(149):
		var d: Rect2 = g26[149]["dst"]
		var sy := d.size.y / 150.0
		assert_almost_eq(sy, 1.28, 0.03, "F+26 ク y 縮放 1.28")
		assert_almost_eq(d.size.x, 99.0, 1e-3, "x 不縮放")
		assert_almost_eq(d.position.y + (455.0 - 309.0) * sy, 455.0, 0.5, "軸心 y 455（格內第 146 列）不動")
		assert_almost_eq(d.position.x, 810.0 + 149.0, 0.5, "x 不動")
	var g55: Dictionary = glyphs.call(55)
	assert_eq(g55.keys().size(), 5, "F+55 五字都在")
	var cuts := [149, 248, 293, 423, 538, 650]
	for k in 5:
		var x0: int = cuts[k]
		assert_true(g55.has(x0), "F+55 有第 %d 字" % k)
		if not g55.has(x0):
			continue
		var it: Dictionary = g55[x0]
		var s: Rect2 = it["src"]
		assert_almost_eq(s.size.x, float(cuts[k + 1] - x0), 1e-6, "第 %d 字寬" % k)
		var d: Rect2 = it["dst"]
		assert_almost_eq(d.position, Vector2(810 + x0, 309), Vector2(0.5, 0.5), "第 %d 字：整串左上 (810,309)" % k)
		assert_almost_eq(d.size, s.size, Vector2(0.01, 0.01), "第 %d 字 1:1" % k)
		assert_almost_eq((it["mod"] as Color).a, 1.0, 1e-6, "第 %d 字不透明" % k)


func test_clear_flash_once() -> void:
	var fx := _fx(&"clear")
	var w := func(tau: float) -> float:
		var items := _of(_tau(fx, tau), TEXT)
		assert_eq(items.size(), 5, "前提：τ %s 五字都在" % tau)
		var m := 0.0
		for it: Dictionary in items:
			m = maxf(m, _white(it))
		return m
	assert_almost_eq(w.call(1.2), 1.0, 0.05, "τ 1.2s 白到頂")
	for tau in [0.9, 1.5, 3.0]:
		assert_eq(w.call(tau), 0.0, "τ %s 不白" % tau)
	# 只閃一次：起點到淡黑前每一幀，白度 > 0 的區段只有一段
	var runs := 0
	var was := false
	for k in 420:
		var on := false
		for it: Dictionary in _of(_tau(fx, (k + 0.5) / 60.0), TEXT):
			on = on or _white(it) > 0.0
		if on and not was:
			runs += 1
		was = on
	assert_eq(runs, 1, "閃白只有一段")
	# 閃白的時候五字一起白
	for it: Dictionary in _of(_tau(fx, 1.2), TEXT):
		assert_eq(it.get("fx"), FxWhite.FX, "五字一起白")
		assert_false(it.has("blend"), "fx 不與 blend 並用")


func test_clear_stars_cycle() -> void:
	var fx := _fx(&"clear")
	var near := func(items: Array, c: Vector2) -> Array:
		return _of(items, STAR).filter(func(it: Dictionary) -> bool: return (it["dst"] as Rect2).get_center().distance_to(c) < 3.0)
	assert_true(_of(_at(fx, 105), STAR).is_empty(), "第一輪 A 星 F+106 之前沒有星星")
	for i in [115, 205]:
		var a: Array = near.call(_at(fx, i), Vector2(1207, 313))
		assert_eq(a.size(), 1, "F+%d 有 A 星（中心 (1207,313)）" % i)
		if a.size() == 1:
			var d: Rect2 = a[0]["dst"]
			assert_almost_eq(d.get_center(), Vector2(1207, 313), Vector2(0.5, 0.5), "F+%d A 星中心" % i)
			assert_almost_eq(d.size.x / 64.0, 1.0, 0.02, "F+%d A 星縮放 1.0" % i)
			assert_almost_eq(d.size.y / 64.0, 1.0, 0.02)
	assert_eq((near.call(_at(fx, 126), Vector2(1207, 313)) as Array).size(), 0, "F+126 A 星已經消失（17 幀）")
	# 一輪 7 顆：F+136（＝106＋30）時第 7 顆 G 剛出現在 (1311,457)
	assert_eq((near.call(_at(fx, 140), Vector2(1311, 457)) as Array).size(), 1, "F+140 有 G 星")


func test_fail_chara_sequence() -> void:
	var fx := _fx(&"fail")
	var c3 := _cells(_at(fx, 3))
	_assert_cell(c3, 0, 1065, 276, 0.5, "F+3")
	_assert_cell(c3, 1, 1147, 276, 0.5, "F+3")
	var c8 := _cells(_at(fx, 8))
	assert_eq(c8.size(), 2, "F+8 左右各一格")
	_assert_cell(c8, 6, 1022, 276, 0.5, "F+8")
	_assert_cell(c8, 7, 1190, 276, 0.5, "F+8")
	# F+19：c4/c5 整格繞格中心旋轉 14°，左逆時針（Godot rot 負）、右順時針（正）；左中心 (938,373)
	var c19 := _cells(_at(fx, 19))
	assert_eq(c19.size(), 2, "F+19 左右各一格")
	assert_true(c19.has(4) and c19.has(5), "F+19 是 c4/c5（實得 %s）" % [c19.keys()])
	if c19.has(4) and c19.has(5):
		assert_almost_eq(_rot_deg(c19[4]), -14.0, 0.5, "左逆時針 14°")
		assert_almost_eq(_rot_deg(c19[5]), 14.0, 0.5, "右順時針 14°")
		var dl: Rect2 = c19[4]["dst"]
		assert_almost_eq(dl.get_center(), Vector2(938, 373), Vector2(0.5, 0.5), "左格中心")
		assert_almost_eq(dl.size, Vector2(200, 250), Vector2(0.01, 0.01), "整格旋轉、不縮放")
		assert_false(c19[4].has("pivot") and (c19[4]["pivot"] as Vector2).distance_to(dl.get_center()) > 0.01, "繞格中心")
		assert_almost_eq((c19[5]["dst"] as Rect2).get_center().x, 2416.0 - 938.0, 0.5, "右鏡像（中心和 2416）")
		assert_almost_eq((c19[5]["dst"] as Rect2).get_center().y, 368.0, 0.5, "右格中心 y 比左格高 5px（(1478,368)）")
	# F+35–41：定角 30°、往下掉，中心 y 從 329 一路增到 358
	var prev := -INF
	for i in range(35, 42):
		var c := _cells(_at(fx, i))
		assert_true(c.has(4), "F+%d 還是 c4" % i)
		if not c.has(4):
			continue
		assert_almost_eq(_rot_deg(c[4]), -30.0, 0.5, "F+%d 定角 30°" % i)
		var y := (c[4]["dst"] as Rect2).get_center().y
		assert_gt(y, prev, "F+%d 往下掉（中心 y 單調增）" % i)
		prev = y
		if i == 35:
			assert_almost_eq(y, 328.5, 1.0, "F+35 中心 y 328–329")
	assert_almost_eq(prev, 358.0, 0.5, "F+41 中心 y 358")
	# F+46：c10/c11、以底邊 y 508 為錨壓扁到 0.54
	var c46 := _cells(_at(fx, 46))
	assert_true(c46.has(10) and c46.has(11), "F+46 是 c10/c11（實得 %s）" % [c46.keys()])
	for k in [10, 11]:
		if not c46.has(k):
			continue
		var d: Rect2 = c46[k]["dst"]
		assert_almost_eq(d.size.y / 250.0, 0.54, 0.01, "c%d sy 0.54" % k)
		assert_almost_eq(d.end.y, 508.0, 0.5, "c%d 底邊 508" % k)
		assert_almost_eq(d.size.x, 200.0, 1e-3, "x 不縮放")
		assert_almost_eq(d.position.x, 776.0 if k == 10 else 1436.0, 0.5, "c%d x" % k)
		assert_eq(_rot_deg(c46[k]), 0.0, "橫躺不旋轉")
	for i in [60, 300]:
		var c := _cells(_at(fx, i))
		assert_eq(c.size(), 2, "F+%d 左右各一格" % i)
		_assert_cell(c, 10, 776, 258, 0.5, "F+%d 定格" % i)
		_assert_cell(c, 11, 1436, 258, 0.5, "F+%d 定格" % i)


func test_fail_text_fades_together_then_tilts() -> void:
	var fx := _fx(&"fail")
	assert_true(_of(_at(fx, 17), TEXT).is_empty(), "F+17 還沒有字（F+17.8 起）")
	var t26 := _of(_at(fx, 26), TEXT)
	assert_gt(t26.size(), 0, "F+26 有字")
	var covered := 0.0
	for it: Dictionary in t26:
		var s: Rect2 = it["src"]
		assert_eq(s.position.y, 0.0, "用上列（クリア失敗）")
		covered += s.size.x
		var a: float = (it["mod"] as Color).a
		assert_true(a >= 0.42 and a <= 0.52, "F+26 α 在 0.42–0.52（實得 %s）" % a)
		assert_almost_eq((it["dst"] as Rect2).size, s.size, Vector2(0.01, 0.01), "1:1、沒有縱向拉伸")
	assert_gte(covered, 650.0 - 149.0, "五字都在（x 149–650）")
	for it: Dictionary in _of(_at(fx, 50), TEXT):
		assert_almost_eq((it["mod"] as Color).a, 1.0, 1e-6, "F+50 不透明")
		assert_eq(_rot_deg(it), 0.0, "F+50 還沒傾斜")
		assert_almost_eq((it["dst"] as Rect2).position.y, 309.0, 0.5)
	var t140 := _of(_at(fx, 140), TEXT)
	assert_gt(t140.size(), 0, "F+140 有字")
	for it: Dictionary in t140:
		assert_almost_eq(_rot_deg(it), 4.0, 0.05, "F+140 順時針 4.0°")
		assert_almost_eq(it.get("pivot", Vector2.ZERO), Vector2(981, 435), Vector2(0.5, 0.5), "軸心 (981,435)")
	var mid := _of(_at(fx, 136), TEXT)
	assert_eq(mid.size(), 1, "F+136 有字（整格一筆）")
	if mid.size() == 1:
		assert_almost_eq(_rot_deg(mid[0]), 2.9, 0.05, "F+136 傾斜 2.9°（緩出）")


func test_fail_has_no_flash_no_stars() -> void:
	var fx := _fx(&"fail")
	var texts := 0
	for k in 540:
		for it: Dictionary in _tau(fx, (k + 0.5) / 60.0):
			assert_false(it.has("fx"), "失敗沒有閃白（F+%d）" % k)
			assert_ne(it.get("tex"), STAR, "失敗沒有星星（F+%d）" % k)
			if it.get("tex") == TEXT:
				texts += 1
				assert_eq((it["src"] as Rect2).position.y, 0.0, "只有上列（F+%d）" % k)
	assert_gt(texts, 0, "前提：有畫字")


func test_fade_table() -> void:
	for r: StringName in [&"clear", &"fail"]:
		var fx := _fx(r)
		assert_true(_fades(_tau(fx, 6.9)).is_empty(), "%s：τ 6.9 沒有色塊" % r)
		var f75 := _fades(_tau(fx, 7.0 + 30.0 / 60.0))
		assert_eq(f75.size(), 1, "%s：τ 7.5 有一個色塊" % r)
		if f75.size() == 1:
			assert_almost_eq((f75[0]["color"] as Color).a, 1.0 - 0.605, 0.01, "%s：Δ30 k .605" % r)
			assert_eq(f75[0]["rect"], Rect2(0, 0, 1920, 1080), "全畫面")
			var c: Color = f75[0]["color"]
			assert_eq(Color(c.r, c.g, c.b), Color.BLACK, "黑色")
		var f84 := _fades(_tau(fx, 7.0 + 84.0 / 60.0))
		assert_eq(f84.size(), 1, "%s：τ 8.4 有一個色塊" % r)
		if f84.size() == 1:
			assert_almost_eq((f84[0]["color"] as Color).a, 1.0 - 0.233, 0.01, "%s：Δ84 k .233" % r)
		for tau in [9.0, 9.2, 30.0]:
			var items := _tau(fx, tau)
			var f := _fades(items)
			assert_eq(f.size(), 1, "%s：τ %s 有色塊" % [r, tau])
			if f.size() == 1:
				assert_eq((f[0]["color"] as Color).a, 1.0, "%s：τ %s 全黑" % [r, tau])
			assert_eq(items.back(), f[0] if f.size() == 1 else null, "色塊在最上面")


## 兩份清單一樣（浮點容忍 1e-6）
func _same(a: Array, b: Array, tag: String) -> void:
	assert_eq(a.size(), b.size(), "%s：筆數" % tag)
	if a.size() != b.size():
		return
	for i in a.size():
		var x: Dictionary = a[i]
		var y: Dictionary = b[i]
		assert_eq(x.keys(), y.keys(), "%s #%d 欄位" % [tag, i])
		for k in x.keys():
			if x[k] is Rect2:
				assert_almost_eq((x[k] as Rect2).position, (y[k] as Rect2).position, Vector2(1e-4, 1e-4), "%s #%d %s" % [tag, i, k])
				assert_almost_eq((x[k] as Rect2).size, (y[k] as Rect2).size, Vector2(1e-4, 1e-4), "%s #%d %s" % [tag, i, k])
			elif x[k] is Color:
				assert_almost_eq(_v4(x[k]), _v4(y[k]), Vector4(1e-5, 1e-5, 1e-5, 1e-5), "%s #%d %s" % [tag, i, k])
			elif x[k] is float:
				assert_almost_eq(x[k], y[k], 1e-6, "%s #%d %s" % [tag, i, k])
			elif x[k] is Vector2:
				assert_almost_eq(x[k], y[k], Vector2(1e-4, 1e-4), "%s #%d %s" % [tag, i, k])
			else:
				assert_eq(x[k], y[k], "%s #%d %s" % [tag, i, k])


func _v4(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)


func test_half_speed_same_real_length() -> void:
	# 演出長度走實際秒：0.5 倍速時譜面時間只過一半，畫面一樣
	for r: StringName in [&"clear", &"fail"]:
		var fx := _fx(r)
		for tau in [0.05, 0.4, 0.75, 1.2, 1.9, 2.3, 7.5, 8.95, 9.5]:
			var full := _tau(fx, tau, 1.0)
			var half := _tau(fx, tau, 0.5)
			assert_gt(full.size(), 0, "前提：τ %s 有畫" % tau)
			_same(full, half, "%s τ %s" % [r, tau])
		var early := _tau(fx, 4.0, 0.5)  # 譜面 2 秒＝實際 4 秒：已經沒有開場的 c0/c1 淡入
		assert_false(_cells(early).has(0), "%s：0.5 倍速的實際 4 秒不是開場" % r)


func test_order_within_layer() -> void:
	# 層內由下到上：文字 → 星星 → 角色 → 淡黑。F+475：A 星第 5 輪的第 9 幀、淡黑中
	for r: StringName in [&"clear", &"fail"]:
		var items := _at(_fx(r), 475)
		var rank := func(it: Dictionary) -> int:
			if it.has("rect"):
				return 3
			match it.get("tex"):
				TEXT:
					return 0
				STAR:
					return 1
				CHARA:
					return 2
			return -1
		var ranks: Array = items.map(rank)
		assert_false(ranks.has(-1), "%s：沒有別的東西" % r)
		assert_true(ranks.has(0) and ranks.has(2) and ranks.has(3), "%s：前提：字、角色、淡黑都在（%s）" % [r, ranks])
		if r == &"clear":
			assert_true(ranks.has(1), "前提：過關有星星")
		var sorted := ranks.duplicate()
		sorted.sort()
		assert_eq(ranks, sorted, "%s：文字 → 星星 → 角色 → 淡黑" % r)
	# 角色在文字之上要在兩者重疊的時候也成立：F+20 字（ク）與角色（外移中）同框
	var early: Array = _at(_fx(&"clear"), 20).map(func(it: Dictionary) -> String: return it.get("tex", "rect"))
	assert_lt(early.rfind(TEXT), early.find(CHARA), "F+20：字全部在角色之前")


func test_missing_textures_skip_only_their_parts() -> void:
	# 皮膚缺圖：缺的那幾筆略過、其他照畫（Text.png 缺 → 角色與淡黑照畫）
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n")
	var c := FxContext.new()
	c.skin = FakeSkin.new({CHARA: Vector2i(1200, 750)})
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var fx := FxEndShow.new()
	fx.setup(c)
	c.end_result = &"clear"
	var items := _at(fx, 475)
	assert_eq(_of(items, TEXT).size(), 0)
	assert_eq(_of(items, STAR).size(), 0)
	assert_eq(_cells(items).size(), 2, "角色照畫")
	assert_eq(_fades(items).size(), 1, "淡黑照畫")
	# 全連／全良：只有 Chara.png → 扇子、紙花、字、金底、星星都略過，角色與淡黑照畫，不當機
	for r: StringName in [&"fc", &"dfc"]:
		c.end_result = r
		for f in [60.0, 85.0, 130.0, 300.0, 500.0]:
			var got := _f(fx, f)
			var texs := _texs(got).filter(func(t: String) -> bool: return t != "rect")
			assert_eq(texs, [CHARA, CHARA], "%s f %s 只剩角色（實得 %s）" % [r, f, texs])
		assert_eq(_fades(_f(fx, 500.0)).size(), 1, "%s 淡黑照畫" % r)
	# 反過來：缺 Chara.png、其他都在 → 角色略過，其他照畫
	var c2 := FxContext.new()
	c2.skin = FakeSkin.new({TEXT: Vector2i(800, 300), STAR: Vector2i(64, 64), FAN: Vector2i(700, 1320), CONF: Vector2i(5200, 1840),
			FC_TEXT: Vector2i(800, 400), DFC_TEXT: Vector2i(1000, 400), DFC_BG: Vector2i(1422, 240)})
	c2.layout = Layout.load_default()
	c2.judge = c.judge
	var fx2 := FxEndShow.new()
	fx2.setup(c2)
	c2.end_result = &"dfc"
	var t2 := _texs(_f(fx2, 130.0))
	assert_false(t2.has(CHARA), "缺 Chara.png：沒有角色")
	for want: String in [DFC_BG, CONF, FAN, DFC_TEXT, STAR]:
		assert_true(t2.has(want), "缺 Chara.png：%s 照畫" % want)


func test_white_apply() -> void:
	var c := Color(0.2, 0.4, 0.6, 0.3)
	assert_eq(FxWhite.apply(c, 0.0), c, "w 0：原色")
	assert_almost_eq(_v4(FxWhite.apply(c, 1.0)), Vector4(1, 1, 1, 0.3), Vector4(1e-6, 1e-6, 1e-6, 1e-6), "w 1：白、alpha 不變")
	assert_almost_eq(_v4(FxWhite.apply(c, 0.5)), Vector4(0.6, 0.7, 0.8, 0.3), Vector4(1e-6, 1e-6, 1e-6, 1e-6), "w 0.5：一半")


func test_start_follows_branch_switch() -> void:
	# 起點跟著目前路線；EndShow.start_time 照 playlist.revision 快取 → 換線後要重算
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n1111,\n1111,\n#BRANCHEND\n#END\n")
	assert_eq(chart.error, "")
	var c := FxContext.new()
	c.skin = FakeSkin.new({CHARA: Vector2i(1200, 750)})
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var fx := FxEndShow.new()
	fx.setup(c)
	c.end_result = &"clear"
	assert_false(fx.draw_list(FxClock.make(c.judge, 3.1, 1.0)).is_empty(), "N：起點 3.0 → 3.1 有畫")
	c.judge.playlist.switch("M", 0.0)
	assert_true(fx.draw_list(FxClock.make(c.judge, 3.1, 1.0)).is_empty(), "換到 M：起點 5.0 → 3.1 不畫")
	assert_false(fx.draw_list(FxClock.make(c.judge, 5.1, 1.0)).is_empty(), "M：5.1 有畫")


func test_zero_note_route_draws_nothing() -> void:
	# 零音符的路線：起點是 INF → 不畫、不當機（結果有值也一樣）
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n0000,\n#E\n1111,\n#M\n1111,\n#BRANCHEND\n#END\n")
	assert_eq(chart.error, "")
	var c := FxContext.new()
	c.skin = FakeSkin.new({CHARA: Vector2i(1200, 750), TEXT: Vector2i(800, 300), STAR: Vector2i(64, 64)})
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	assert_eq(c.judge.playlist.notes.size(), 0, "前提：N 路線沒有音符")
	var fx := FxEndShow.new()
	fx.setup(c)
	for r: StringName in [&"clear", &"fail"]:
		c.end_result = r
		for now in [0.0, 5.0, 100.0, 1e6]:
			assert_eq(fx.draw_list(FxClock.make(c.judge, now, 1.0)), [] as Array[Dictionary], "%s：零音符路線不畫（%s）" % [r, now])



# ---- 逐幀表：每張表逐點比；期望值是這裡手抄的一份，不 import 元件常數 ----

## 過關角色：[F+ 起, 左格, 左 (x,y), 右 (x,y)]（外移段另算）
const T_CLEAR_STEPS := [
	[42, 0, Vector2(717, 276), Vector2(1495, 276)],
	[48, 12, Vector2(732, 236), Vector2(1480, 236)],
	[51, 2, Vector2(732, 236), Vector2(1480, 236)],
	[54, 8, Vector2(753, 276), Vector2(1458, 276)],
	[57, 14, Vector2(775, 276), Vector2(1436, 276)],
]
## 開場 α（F+0..8）
const T_INTRO_A := [0.084, 0.147, 0.271, 0.410, 0.515, 0.609, 0.749, 0.848, 0.978]


## 過關角色在 F+i 應有的 [左格, 左左上, 右左上, α]
func _clear_chara_want(i: int) -> Array:
	if i <= 8:
		return [0, Vector2(1065, 276), Vector2(1147, 276), T_INTRO_A[i]]
	if i < 42:
		var u := minf(i - 9, 29) / 29.0
		var lx := 1057.0 - 322.0 * (1.0 - (1.0 - u) * (1.0 - u))
		return [6, Vector2(lx, 276), Vector2(2212 - lx, 276), 1.0]
	var row: Array = T_CLEAR_STEPS[0]
	for r: Array in T_CLEAR_STEPS:
		if i >= r[0]:
			row = r
	return [row[1], row[2], row[3], 1.0]


func test_clear_chara_table_every_frame() -> void:
	# F+0..70 每一幀：格號（換格點前一幀與當幀）、左右左上、α（開場 9 個點）
	var fx := _fx(&"clear")
	for i in 71:
		var want := _clear_chara_want(i)
		var cells := _cells(_at(fx, i))
		var tag := "過關 F+%d" % i
		assert_eq(cells.keys().size(), 2, "%s 左右兩格" % tag)
		_assert_cell(cells, want[0], want[1].x, want[1].y, 0.5, tag)
		_assert_cell(cells, want[0] + 1, want[2].x, want[2].y, 0.5, tag)
		for k in [want[0], want[0] + 1]:
			if cells.has(k):
				assert_almost_eq((cells[k]["mod"] as Color).a, float(want[3]), 0.005, "%s c%d α" % [tag, k])


## 五字切界與開始的 F+
const T_CUTS := [149, 248, 293, 423, 538, 650]
const T_GLYPH_FROM := [17.0, 19.6, 21.5, 24.4, 27.3]


## 第 k 字在 F+i 的 [α, sy]：α 10 幀 0→1；sy 1.0→1.28（8 幀）→ 持平 4 幀 → 1.0（9.5 幀）
func _glyph_want(k: int, i: int) -> Vector2:
	var u: float = i - float(T_GLYPH_FROM[k])  # F+i 的 f＝i＋0.5、開始的 f＝起點＋0.5
	var a := clampf(u / 10.0, 0.0, 1.0)
	var sy := 1.0
	if u < 0.0:
		sy = 1.0
	elif u < 8.0:
		sy = 1.0 + 0.28 * u / 8.0
	elif u < 12.0:
		sy = 1.28
	elif u < 21.5:
		sy = 1.28 - 0.28 * (u - 12.0) / 9.5
	return Vector2(a, sy)


func test_clear_text_table_every_frame() -> void:
	var fx := _fx(&"clear")
	for i in range(14, 60):
		var got := {}
		for it: Dictionary in _of(_at(fx, i), TEXT):
			got[int((it["src"] as Rect2).position.x)] = it
		for k in 5:
			var want := _glyph_want(k, i)
			var x0: int = T_CUTS[k]
			var tag := "F+%d 第 %d 字" % [i, k]
			if is_equal_approx(float(i), float(T_GLYPH_FROM[k])):
				continue  # 剛好 α＝0 的那一幀：f 是整數邊界，浮點誤差決定畫不畫（α 都 <1e-6），不測
			if want.x <= 0.0:
				assert_false(got.has(x0), "%s 還沒出現" % tag)
				continue
			assert_true(got.has(x0), "%s 有畫" % tag)
			if not got.has(x0):
				continue
			var d: Rect2 = got[x0]["dst"]
			assert_almost_eq((got[x0]["mod"] as Color).a, want.x, 0.005, "%s α" % tag)
			assert_almost_eq(d.size.y / 150.0, want.y, 0.005, "%s sy" % tag)
			assert_almost_eq(d.position.y, 455.0 - 146.0 * want.y, 0.5, "%s 以 y 455 為軸" % tag)
			assert_almost_eq(d.position.x, 810.0 + x0, 0.5, "%s x" % tag)
			assert_almost_eq(d.size.x, float(T_CUTS[k + 1] - x0), 1e-3, "%s 寬" % tag)


func test_clear_flash_every_frame() -> void:
	# 閃白：τ 1.0 秒起 12 幀升到 1、再 12 幀降到 0。每一幀比白度
	var fx := _fx(&"clear")
	for k in range(50, 95):
		var tau := (k + 0.5) / 60.0
		var u := tau - 1.0
		var want := 0.0
		if u > 0.0 and u < 0.2:
			want = u / 0.2
		elif u >= 0.2 and u < 0.4:
			want = 1.0 - (u - 0.2) / 0.2
		var items := _of(_tau(fx, tau), TEXT)
		assert_eq(items.size(), 5, "第 %d 幀五字都在" % k)
		for it: Dictionary in items:
			assert_almost_eq(_white(it), want, 0.005, "第 %d 幀（τ %.3f）白度" % [k, tau])


## [比 A 晚幾幀, 中心]（A..G）
const T_STARS := [
	[0, Vector2(1207, 313)], [6, Vector2(1390, 313)], [9, Vector2(1026, 313)], [14, Vector2(1089, 457)],
	[19, Vector2(1444, 435)], [25, Vector2(967, 430)], [30, Vector2(1311, 457)],
]
## 單顆第 i 幀：縮放（i 0..8，之後 1.0）、α（i 9..16，之前 1；17 消失）
const T_STAR_S := [0.18, 0.28, 0.42, 0.50, 0.60, 0.68, 0.82, 0.94, 1.00]
const T_STAR_A := [0.99, 0.85, 0.70, 0.54, 0.46, 0.31, 0.20, 0.06]


func test_clear_stars_table_every_star() -> void:
	# 七顆各自的中心與延遲、單顆 17 幀的縮放與 α、第一輪與第二輪（F+106、F+196 起）
	# 量測點的 f 剛好是整數（i＝0 出現、i＝17 消失的邊界），取樣往裡偏 0.001 幀，不讓浮點誤差決定邊界的那一邊
	var fx := _fx(&"clear")
	var at := func(frame: int) -> Array[Dictionary]:
		return _tau(fx, (frame + 0.5 + 0.001) / 60.0)
	for n in 2:
		for s: Array in T_STARS:
			var c: Vector2 = s[1]
			for i in range(-1, 19):
				var frame: int = 106 + 90 * n + int(s[0]) + i
				var tag := "第 %d 輪 %s 星 i=%d（F+%d）" % [n + 1, c, i, frame]
				var here := _of(at.call(frame), STAR).filter(func(it: Dictionary) -> bool: return (it["dst"] as Rect2).get_center().distance_to(c) < 0.5)
				if i < 0 or i >= 17:
					assert_eq(here.size(), 0, "%s 不在" % tag)
					continue
				assert_eq(here.size(), 1, "%s 在" % tag)
				if here.size() != 1:
					continue
				var d: Rect2 = here[0]["dst"]
				var sc: float = T_STAR_S[mini(i, 8)]
				var a: float = 1.0 if i < 9 else T_STAR_A[i - 9]
				assert_almost_eq(d.size, Vector2(64, 64) * sc, Vector2(0.01, 0.01), "%s 縮放 %s（以星心為軸）" % [tag, sc])
				assert_almost_eq((here[0]["mod"] as Color).a, a, 0.005, "%s α" % tag)
	# 同一幀的星星數＝表上這一幀在 0–16 的顆數（沒有多畫別的）
	for frame in range(100, 300, 7):
		var want := 0
		for s: Array in T_STARS:
			var i: int = frame - 106 - int(s[0])
			if i >= 0 and i % 90 < 17:
				want += 1
		assert_eq(_of(at.call(frame), STAR).size(), want, "F+%d 星星數" % frame)


## 18 點：Δ（τ＝7.0＋Δ/60）→ k
const T_FADE := [[0, 0.984], [6, 0.896], [12, 0.810], [18, 0.737], [24, 0.665], [30, 0.605], [36, 0.547], [42, 0.499], [48, 0.456],
		[54, 0.414], [60, 0.373], [72, 0.296], [84, 0.233], [96, 0.161], [108, 0.080], [113, 0.037], [117, 0.010], [119, 0.0]]


func test_fade_every_table_point_and_midpoint() -> void:
	# 每一點 alpha＝1−k；相鄰兩點的正中間＝兩點 k 的平均（表中多插一點、少一點、改一點都會偏）
	var fx := _fx(&"clear")
	var alpha := func(dt: float) -> float:
		var f := _fades(_tau(fx, 7.0 + dt / 60.0))
		assert_eq(f.size(), 1, "Δ%s 有一個色塊" % dt)
		return (f[0]["color"] as Color).a if f.size() == 1 else -1.0
	for j in T_FADE.size():
		var p: Array = T_FADE[j]
		assert_almost_eq(alpha.call(float(p[0])), 1.0 - float(p[1]), 0.002, "Δ%d k %s" % [p[0], p[1]])
		if j + 1 < T_FADE.size():
			var q: Array = T_FADE[j + 1]
			var mid := (float(p[0]) + float(q[0])) / 2.0
			assert_almost_eq(alpha.call(mid), 1.0 - (float(p[1]) + float(q[1])) / 2.0, 0.002, "Δ%s（%d 與 %d 中間）" % [mid, p[0], q[0]])
	assert_almost_eq(alpha.call(119.5), 1.0, 1e-6, "Δ119 之後 k 0")


## 失敗角色（第 8434 幀＝F+13 起）
const T_FAIL_OUT_L := [1056, 1022, 1003, 979, 964, 958]  # F+7..12
const T_FAIL_OUT_R := [1156, 1190, 1209, 1233, 1248, 1254]
## F+13..41：θ（度，左逆時針）、左格中心
const T_FAIL_TH := [0, 2, 4, 6, 10, 12, 14, 16, 18, 20, 20, 22, 24, 24, 26, 26, 28, 28, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30]
const T_FAIL_C := [Vector2(989, 406), Vector2(983, 401), Vector2(972, 395), Vector2(966, 391), Vector2(957, 385), Vector2(947, 379),
		Vector2(938, 373), Vector2(933, 369), Vector2(925, 364), Vector2(918, 359), Vector2(910, 354), Vector2(906, 351), Vector2(900, 347),
		Vector2(893, 344), Vector2(888, 340), Vector2(884, 337), Vector2(881, 335), Vector2(877, 333), Vector2(874, 331), Vector2(872, 329),
		Vector2(871, 329), Vector2(870, 328), Vector2(869, 328),
		Vector2(869, 329), Vector2(869, 331), Vector2(869, 336), Vector2(869, 342), Vector2(869, 351), Vector2(869, 358)]
## F+42..51：c10/c11 的 sy（底邊 508）
const T_FAIL_SY := [1.00, 0.96, 0.84, 0.74, 0.54, 0.68, 0.84, 0.92, 0.98, 1.00]


func test_fail_chara_table_every_frame() -> void:
	var fx := _fx(&"fail")
	assert_eq(T_FAIL_TH.size(), 29, "前提：手抄的 θ 表 F+13..41")
	assert_eq(T_FAIL_C.size(), 29, "前提：手抄的中心表 F+13..41")
	for i in 61:
		var cells := _cells(_at(fx, i))
		var tag := "失敗 F+%d" % i
		assert_eq(cells.keys().size(), 2, "%s 左右兩格" % tag)
		if i <= 6:
			_assert_cell(cells, 0, 1065, 276, 0.5, tag)
			_assert_cell(cells, 1, 1147, 276, 0.5, tag)
			for k in [0, 1]:
				if cells.has(k):
					assert_almost_eq((cells[k]["mod"] as Color).a, float(T_INTRO_A[i]), 0.005, "%s α（開場共用過關的表）" % tag)
		elif i <= 12:
			_assert_cell(cells, 6, T_FAIL_OUT_L[i - 7], 276, 0.5, tag)
			_assert_cell(cells, 7, T_FAIL_OUT_R[i - 7], 276, 0.5, tag)
		elif i <= 41:
			var th: float = T_FAIL_TH[i - 13]
			var c: Vector2 = T_FAIL_C[i - 13]
			assert_true(cells.has(4) and cells.has(5), "%s 是 c4/c5（實得 %s）" % [tag, cells.keys()])
			if not (cells.has(4) and cells.has(5)):
				continue
			assert_almost_eq(_rot_deg(cells[4]), -th, 0.05, "%s 左 θ" % tag)
			assert_almost_eq(_rot_deg(cells[5]), th, 0.05, "%s 右 θ" % tag)
			assert_almost_eq((cells[4]["dst"] as Rect2).get_center(), c, Vector2(0.5, 0.5), "%s 左中心" % tag)
			assert_almost_eq((cells[5]["dst"] as Rect2).get_center(), Vector2(2416 - c.x, c.y - 5), Vector2(0.5, 0.5), "%s 右中心" % tag)
			assert_almost_eq((cells[4]["dst"] as Rect2).size, Vector2(200, 250), Vector2(0.01, 0.01), "%s 整格不縮放" % tag)
		else:
			var sy: float = T_FAIL_SY[i - 42] if i <= 51 else 1.0
			for k in [10, 11]:
				assert_true(cells.has(k), "%s 有 c%d" % [tag, k])
				if not cells.has(k):
					continue
				var d: Rect2 = cells[k]["dst"]
				assert_almost_eq(d.size.y / 250.0, sy, 0.005, "%s c%d sy" % [tag, k])
				assert_almost_eq(d.end.y, 508.0, 0.5, "%s c%d 底邊 508" % [tag, k])
				assert_almost_eq(d.position.x, 776.0 if k == 10 else 1436.0, 0.5, "%s c%d x" % [tag, k])


# ---- 全連／全良：期望值照表手抄，不 import 元件常數 ----
# 時間：「F+i」→ f＝i＋0.8；「＋x」→ f＝x；幀號 N → f＝N−8273.1。

## 演出第 f 幀（60fps，從起點算）的清單
func _f(fx: FxEndShow, f: float, speed := 1.0) -> Array[Dictionary]:
	return _tau(fx, f / 60.0, speed)


func _texs(items: Array) -> Array:
	return items.map(func(it: Dictionary) -> String: return it.get("tex", "rect"))


## 星星的 [中心, 邊長, α]
func _stars(items: Array) -> Array:
	return _of(items, STAR).map(func(it: Dictionary) -> Array:
		var d: Rect2 = it["dst"]
		return [d.get_center(), d.size.x, (it["mod"] as Color).a])


## 中心在 c（±0.5px）的星；沒有回 []
func _star_at(items: Array, c: Vector2) -> Array:
	for s: Array in _stars(items):
		if (s[0] as Vector2).distance_to(c) < 0.5:
			return s
	return []


func _row_of(it: Dictionary) -> int:
	return int((it["src"] as Rect2).position.y / 220.0)


## 蹲 sy(F+57..73)
const T_SQUAT := [0.98, 0.97, 0.95, 0.94, 0.93, 0.93, 0.92, 0.91, 0.91, 0.90, 0.90, 0.90, 0.90, 0.92, 0.94, 0.96, 1.00]
## 跳起左格左上 F+73..113（F+73＝蹲完的 (775,276)；F+105＝518）
const T_JX := [775, 764, 755, 748, 738, 729, 719, 712, 702, 693, 684, 677, 668, 659, 650, 647, 638, 629, 621, 615, 606,
		597, 589, 583, 575, 567, 559, 553, 545, 538, 530, 525, 518, 511, 506, 502, 495, 489, 483, 480, 475]
const T_JY := [276, 252, 231, 217, 198, 181, 164, 152, 139, 125, 114, 106, 97, 89, 82, 80, 75, 71, 68, 67, 66,
		67, 68, 70, 74, 80, 86, 91, 100, 110, 121, 129, 142, 157, 168, 179, 197, 216, 236, 250, 272]
## 落地 sy F+113..125（F+119–121 用 .98 1.0 與 F+122 的 1.0 補）
const T_LAND := [1.00, 0.98, 0.93, 0.88, 0.83, 0.97, 0.98, 1.00, 1.00, 1.00, 1.04, 1.02, 1.00]


## 左角色在 F+i 的 [x, 格左上 y, sy]
func _fc_chara_want(i: int) -> Array:
	if i <= 73:
		var sy: float = T_SQUAT[i - 57]
		return [775.0, 526.0 - 250.0 * sy, sy]
	if i <= 113:
		return [float(T_JX[i - 73]), float(T_JY[i - 73]), 1.0]
	if i <= 125:
		var sy: float = T_LAND[i - 113]
		return [475.0, 526.0 - 250.0 * sy, sy]
	return [475.0, 276.0, 1.0]


func test_fc_prefix_matches_clear_until_f57() -> void:
	# 開頭到 c14 同過關（角色、クリア成功 逐字）
	var clear := _fx(&"clear")
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for f in [3.0, 15.0, 30.0, 45.0, 56.5]:
			var a := _f(fx, f)
			var b := _f(clear, f)
			_same(_of(a, CHARA), _of(b, CHARA), "%s f %s 角色" % [r, f])
			_same(_of(a, TEXT), _of(b, TEXT), "%s f %s 字" % [r, f])
			assert_eq(a.size(), b.size(), "%s f %s：沒有別的東西" % [r, f])
		# 沒有過關的閃白峰值（τ 1.2）、沒有過關的 A 星 (1207,313)（F+115）
		assert_gt(_f(clear, 72.0).filter(func(it: Dictionary) -> bool: return it.get("fx") == FxWhite.FX).size(), 0, "前提：過關 τ 1.2 在閃白")
		assert_eq(_tau(fx, 1.2).filter(func(it: Dictionary) -> bool: return it.get("fx") == FxWhite.FX).size(), 0, "%s τ 1.2 沒有閃白" % r)
		assert_eq(_star_at(_at(clear, 115), Vector2(1207, 313)).size(), 3, "前提：過關 F+115 有 A 星")
		assert_eq(_star_at(_at(fx, 115), Vector2(1207, 313)), [], "%s F+115 沒有 A 星" % r)


func test_fan_rows_and_positions() -> void:
	# r0 F+66 → r1 72 → r2 75 → r3 76 → r4 78；F+117 起 r5 在 +6n+{0,1,2}、r4 在 +{3,4,5}
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for i in range(60, 420):
			var fans := _of(_f(fx, i + 0.8), FAN)
			var tag := "%s F+%d" % [r, i]
			if i < 66:
				assert_eq(fans.size(), 0, "%s 還沒有扇子" % tag)
				continue
			var want := 0 if i < 72 else 1 if i < 75 else 2 if i < 76 else 3 if i < 78 else 4
			if i >= 117:
				want = 5 if (i - 117) % 6 < 3 else 4
			assert_eq(fans.size(), 2, "%s 兩把" % tag)
			if fans.size() != 2:
				continue
			for k in 2:
				var it: Dictionary = fans[k]
				assert_eq(_row_of(it), want, "%s 第 %d 把的列" % [tag, k])
				assert_eq(it["src"], Rect2(350 * k, 220 * want, 350, 220), "%s 第 %d 把的來源（左扇取左欄）" % [tag, k])
				assert_eq(it["dst"], Rect2([557, 1502][k], 295, 350, 220), "%s 第 %d 把的位置" % [tag, k])
		var a := _of(_f(fx, 117.8), FAN)
		var b := _of(_f(fx, 120.8), FAN)
		assert_ne(_row_of(a[0]), _row_of(b[0]), "%s f 117.8 與 120.8 的列不同（r4／r5 交換）" % r)
		assert_eq(_of(_f(fx, 60.0), FAN).size(), 0, "%s f 60 沒有扇子" % r)
		assert_eq(_of(_f(fx, 535.0), FAN).size(), 2, "%s 淡黑中還在" % r)


func test_jump_trajectory() -> void:
	# F+57..125 每一幀（左格；右 x＝2211−左 x、y 與 sy 同），之後定格
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for i in range(57, 131):
			var want := _fc_chara_want(i)
			var f := i + 0.8
			# 全良：第 8372 幀（f ≥ 98.4）起換和服 c16/c17，軌跡與落地壓扁同一條
			var c0 := 16 if r == &"dfc" and f >= 98.4 else 14
			var cells := _cells(_f(fx, f))
			var tag := "%s F+%d" % [r, i]
			assert_eq(cells.keys(), [c0, c0 + 1], "%s c%d/c%d" % [tag, c0, c0 + 1])
			if cells.size() != 2 or not cells.has(c0):
				continue
			for k in 2:
				var d: Rect2 = cells[c0 + k]["dst"]
				assert_almost_eq(d.position.x, want[0] if k == 0 else 2211.0 - want[0], 0.01, "%s %s x" % [tag, "左右"[k]])
				assert_almost_eq(d.position.y, want[1], 0.01, "%s %s 格左上 y" % [tag, "左右"[k]])
				assert_almost_eq(d.size.y, 250.0 * want[2], 0.01, "%s %s 高（sy %s）" % [tag, "左右"[k], want[2]])
				assert_almost_eq(d.size.x, 200.0, 0.01, "%s 只縮 y" % tag)
		var c65 := _cells(_f(fx, 65.0))
		if r == &"fc":
			var d: Rect2 = c65[14]["dst"]
			assert_almost_eq(d.size.y / 250.0, 0.90, 0.02, "f 65 sy 0.90")
			assert_almost_eq(d.end.y, 526.0, 0.01, "f 65 底邊不動")
			assert_almost_eq((_cells(_f(fx, 93.8))[14]["dst"] as Rect2).position.y, 66.0, 1.0, "f 93.8 頂點 y 66")
		var land := _of(_f(fx, 113.8), CHARA)
		assert_almost_eq((land[0]["dst"] as Rect2).position.x, 475.0, 1.0, "%s f 113.8 左 x 475" % r)
		assert_almost_eq((land[1]["dst"] as Rect2).position.x, 1736.0, 1.0, "%s f 113.8 右 x 1736" % r)
		var still := _of(_f(fx, 200.0), CHARA)
		assert_eq(still.map(func(it: Dictionary) -> Rect2: return it["dst"]), [Rect2(475, 276, 200, 250), Rect2(1736, 276, 200, 250)], "%s f 200 定格" % r)
	# 中間點照表內插：f 94.3（F+93.5）在 606（F+93）與 597（F+94）正中間
	assert_almost_eq((_cells(_f(_fx(&"fc"), 94.3))[14]["dst"] as Rect2).position.x, 601.5, 0.01, "表的中間線性內插")


func test_confetti_frames() -> void:
	# n＝floor(((f−69.5) mod 96)/1.92)、格 i＝(n%5)*10＋n/5、來源 (i%10*520, i/10*368)；左 (580,200)、右 (1306,200) 水平翻轉
	# 量測點避開格界（f 165.5、165.5＋1.92×7 正好在格界上，浮點會落到前一格 → 取該格中間）
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for loop in [0, 1, 2]:  # 第 3 圈的尾巴已過全黑
			for n in 50:
				var f: float = 165.5 + 96.0 * loop + 1.92 * n + 0.96
				var conf := _of(_f(fx, f), CONF)
				var tag := "%s 第 %d 圈 n %d" % [r, loop, n]
				assert_eq(conf.size(), 2, "%s 左右兩筆" % tag)
				if conf.size() != 2:
					continue
				var i := (n % 5) * 10 + floori(n / 5.0)
				var src := Rect2((i % 10) * 520, floori(i / 10.0) * 368, 520, 368)
				assert_eq(conf[0]["src"], src, "%s 左 格 %d" % [tag, i])
				assert_eq(conf[1]["src"], src, "%s 右 同一格" % tag)
				assert_eq(conf[0]["dst"], Rect2(580, 200, 520, 368), "%s 左 1:1 不翻轉" % tag)
				# 負寬 dst＝Godot 在同一個左上翻過來畫（x 1306–1826）
				assert_eq(conf[1]["dst"], Rect2(1306, 200, -520, 368), "%s 右 水平翻轉、畫在 1306–1826" % tag)
		# 出現：f 122.8 起、那時 n＝27（格 i＝2*10＋5＝25）、α 0.3 → 1（10 幀）
		assert_eq(_of(_f(fx, 120.0), CONF).size(), 0, "%s f 120 沒有" % r)
		assert_eq(_of(_f(fx, 122.7), CONF).size(), 0, "%s f 122.7 沒有" % r)
		var first := _of(_f(fx, 122.801), CONF)
		assert_eq(first.size(), 2, "%s f 122.8 兩筆" % r)
		if first.size() == 2:
			assert_eq(first[0]["src"], Rect2(5 * 520, 2 * 368, 520, 368), "%s f 122.8 n 27 → 格 25" % r)
			assert_almost_eq((first[0]["mod"] as Color).a, 0.3, 0.05, "%s f 122.8 α 0.3" % r)
		assert_almost_eq((_of(_f(fx, 127.8), CONF)[0]["mod"] as Color).a, 0.65, 0.01, "%s 淡入一半" % r)
		assert_almost_eq((_of(_f(fx, 140.0), CONF)[1]["mod"] as Color).a, 1.0, 1e-6, "%s 淡入完" % r)


## 6 組 [比 S1 晚幾幀, 左中心, 右中心]（S4 不鏡像）；單顆縮放（i0–i8，之後 .75）與 α（i0–i16）
const T_SPARKS := [
	[0, Vector2(804, 375), Vector2(1615, 375)], [18, Vector2(699, 396), Vector2(1719, 396)],
	[31, Vector2(789, 328), Vector2(1629, 328)], [49, Vector2(816, 449), Vector2(1602, 328)],
	[65, Vector2(855, 349), Vector2(1563, 349)], [83, Vector2(668, 432), Vector2(1749, 432)],
]
const T_SPARK_S := [0.15, 0.20, 0.25, 0.35, 0.45, 0.50, 0.65, 0.70, 0.75]
const T_SPARK_A := [0.5, 1, 1, 1, 1, 1, 1, 1, 1, 0.85, 0.76, 0.69, 0.56, 0.42, 0.30, 0.21, 0.06]
## 大星 [f 起, 中心]；動畫照過關的星
const T_BIG := [[112.8, Vector2(891, 385)], [120.8, Vector2(1292, 452)], [127.3, Vector2(1109, 315)], [134.8, Vector2(1041, 452)],
		[136.8, Vector2(1527, 412)], [148.8, Vector2(1414, 314)], [157.8, Vector2(891, 385)]]
## （縮放用上面過關的 T_STAR_S）
const T_BIG_A := [1, 1, 1, 1, 1, 1, 1, 1, 1, 0.99, 0.85, 0.70, 0.54, 0.46, 0.31, 0.20, 0.06]


func test_sparkle_groups() -> void:
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		# S1 在 f 122.8＋8 與再一輪
		for f in [130.8, 232.8]:
			for c: Vector2 in [Vector2(804, 375), Vector2(1615, 375)]:
				var s := _star_at(_f(fx, f + 0.001), c)
				assert_eq(s.size(), 3, "%s f %s S1 %s" % [r, f, c])
				if s.size() == 3:
					assert_almost_eq(s[1] / 64.0, 0.75, 0.01, "%s f %s 縮放 0.75" % [r, f])
		assert_eq(_star_at(_f(fx, 152.8), Vector2(804, 375)), [], "%s f 122.8＋30 S1 不在" % r)
		# 整表：6 組 × 3 輪 × 17 幀，左右兩顆；之前、之後不在
		for g: Array in T_SPARKS:
			for k in 3:
				var t0: float = 122.8 + g[0] + 102.0 * k
				for i in 17:
					var items := _f(fx, t0 + i + 0.001)
					for c: Vector2 in [g[1], g[2]]:
						var s := _star_at(items, c)
						var tag := "%s S+%d 第 %d 輪 i%d %s" % [r, g[0], k, i, c]
						assert_eq(s.size(), 3, tag)
						if s.size() == 3:
							assert_almost_eq(s[1] / 64.0, T_SPARK_S[mini(i, 8)], 0.001, "%s 縮放" % tag)
							assert_almost_eq(s[2], float(T_SPARK_A[i]), 0.001, "%s α" % tag)
				assert_eq(_star_at(_f(fx, t0 + 17.2), g[1]), [], "%s S+%d 第 %d 輪 17 幀後不在" % [r, g[0], k])
				assert_eq(_star_at(_f(fx, t0 - 0.2), g[1]), [], "%s S+%d 第 %d 輪之前不在" % [r, g[0], k])
		# 大星：各一次（縮放到 1.0）
		for b: Array in T_BIG:
			for i in 17:
				var s := _star_at(_f(fx, b[0] + i + 0.001), b[1])
				var tag := "%s 大星 %s i%d" % [r, b[1], i]
				assert_eq(s.size(), 3, tag)
				if s.size() == 3:
					assert_almost_eq(s[1] / 64.0, T_STAR_S[mini(i, 8)], 0.001, "%s 縮放" % tag)
					assert_almost_eq(s[2], float(T_BIG_A[i]), 0.001, "%s α" % tag)
		for b: Array in T_BIG:
			for f: float in [100.0, 180.0, b[0] + 102.0 + 8.0, b[0] + 90.0 + 8.0, b[0] + 204.0 + 4.0]:
				assert_eq(_star_at(_f(fx, f), b[1]), [], "%s 大星 %s 只出現一次（f %s 不在）" % [r, b[1], f])


## 字（兩種共用）：白剪影 α（8335..8372；8335 補 0、8360 起的淡出由 min-ch 換算 (m−97)/(255−97)）
const T_SILH_A := [0.0, 0.05, 0.12, 0.30, 0.40, 0.55, 0.78, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		1.0, 1.0, 1.0, 1.0, 1.0, 0.96, 0.93, 0.89, 0.87, 0.80, 0.74, 0.65, 0.56, 0.44, 0.28, 0.14, 0.08, 0.0]
## 兩列的格左上 y（8341..8372）：到 8361（每 2 幀一點，中間取中點）、8362 起落回 289
const T_TEXT_Y := [254, 252, 251, 250, 249, 248, 247, 246, 245.5, 245, 244.5, 244, 244, 244, 244.5, 245, 245.5, 246, 247.5,
		249, 251, 254, 256, 257, 260, 262, 266, 271, 277, 281, 285, 289]
## 落地壓扁 sy（8372..8377，格底邊 489 不動）
const T_TEXT_SQ := [1.0, 0.96, 0.92, 0.80, 0.91, 1.0]


func test_fc_text_swap() -> void:
	var fx := _fx(&"fc")
	var t60 := _f(fx, 60.0)
	assert_gt(_of(t60, TEXT).size(), 0, "f 60 有クリア成功")
	assert_eq(_of(t60, FC_TEXT).size(), 0, "f 60 還沒有フルコンボ")
	var t70 := _f(fx, 70.0)
	assert_eq(_of(t70, TEXT).size(), 0, "f 70 クリア成功 沒了")
	var fc70 := _of(t70, FC_TEXT)
	assert_eq(fc70.size(), 2, "f 70 彩色字＋白剪影")
	if fc70.size() == 2:
		assert_eq(fc70[0]["src"], Rect2(0, 0, 800, 200), "上列彩色字在下")
		assert_eq(fc70[1]["src"], Rect2(0, 200, 800, 200), "下列白剪影在上")
		assert_almost_eq((fc70[0]["dst"] as Rect2).position, Vector2(802, 250.9), Vector2(0.01, 0.01), "f 70 x 802、y 浮起（表 8343–8344 之間）")
	var t110 := _of(_f(fx, 110.0), FC_TEXT)
	assert_eq(t110.size(), 1, "f 110 只剩彩色字")
	assert_eq(t110[0]["dst"], Rect2(802, 289, 800, 200), "f 110 定在 (802,289)")
	assert_false(t110[0].has("fx"), "f 110 定色（不閃白）")
	assert_eq(t110[0]["mod"], Color.WHITE, "f 110 不透明原色")


func test_full_text_table_every_frame() -> void:
	# 第 8333..8380 幀（f＝N−8273.1）：白剪影 α、兩列 y、壓扁；クリア成功 ×(1−α) 到白剪影全不透明為止
	var clear := _fx(&"clear")
	for spec: Array in [[&"fc", FC_TEXT, 802.0, 800.0], [&"dfc", DFC_TEXT, 702.0, 1000.0]]:
		var fx := _fx(spec[0])
		for n in range(8333, 8381):
			var f := n - 8273.1 + 0.001
			var items := _f(fx, f)
			var tag := "%s 第 %d 幀" % [spec[0], n]
			var a: float = T_SILH_A[clampi(n - 8335, 0, T_SILH_A.size() - 1)]
			var rise := a if n < 8342 else 1.0
			var y: float = T_TEXT_Y[clampi(n - 8341, 0, T_TEXT_Y.size() - 1)]
			var sy: float = T_TEXT_SQ[clampi(n - 8372, 0, T_TEXT_SQ.size() - 1)]
			# α 是表的線性內插，取樣點偏 0.001 幀 → 表上 0 的點可能有 1e-4 的 α：小於 0.001 當沒畫
			var rows := _of(items, spec[1]).filter(func(it: Dictionary) -> bool: return (it["mod"] as Color).a >= 0.001)
			var want_n := (1 if rise > 0.0 else 0) + (1 if a > 0.0 else 0)
			assert_eq(rows.size(), want_n, "%s 筆數" % tag)
			if rows.size() >= 1:
				var d: Rect2 = rows[0]["dst"]
				assert_almost_eq((rows[0]["mod"] as Color).a, rise, 0.002, "%s 彩色字 α" % tag)
				assert_almost_eq(d.position.x, spec[2], 0.01, "%s x" % tag)
				assert_almost_eq(d.size, Vector2(spec[3], 200.0 * sy), Vector2(0.01, 0.05), "%s 尺寸（sy %s）" % [tag, sy])
				assert_almost_eq(d.end.y, y + 200.0, 0.05, "%s 格底邊（y %s）" % [tag, y])
			if rows.size() == 2:
				assert_almost_eq((rows[1]["mod"] as Color).a, a, 0.002, "%s 白剪影 α" % tag)
				assert_eq(rows[1]["dst"], rows[0]["dst"], "%s 白剪影與彩色字同位" % tag)
				assert_eq((rows[1]["src"] as Rect2).position.y, 200.0, "%s 白剪影是下列" % tag)
			# クリア成功：過關同一刻的字，α 乘 (1−rise)
			var want := _of(_f(clear, f), TEXT)
			var got := _of(items, TEXT)
			if rise >= 1.0:
				assert_eq(got.size(), 0, "%s クリア成功 被蓋掉" % tag)
				continue
			assert_eq(got.size(), want.size(), "%s クリア成功 筆數" % tag)
			for k in mini(got.size(), want.size()):
				var cw: Color = want[k]["mod"]
				assert_almost_eq(_v4(got[k]["mod"]), Vector4(cw.r, cw.g, cw.b, cw.a * (1.0 - rise)), Vector4(1e-4, 1e-4, 1e-4, 1e-3), "%s クリア成功 #%d" % [tag, k])


## 和服白度 w（8372..8381，8382 起 0）
const T_KIMONO_W := [0.96, 0.84, 0.75, 0.68, 0.55, 0.42, 0.30, 0.22, 0.09, 0.02, 0.0]


func test_dfc_extras() -> void:
	var dfc := _fx(&"dfc")
	var fc := _fx(&"fc")
	var it130 := _f(dfc, 130.0)
	assert_eq(it130[0].get("tex"), DFC_BG, "金底最底")
	assert_eq(it130[0]["dst"], Rect2(498, 288, 1422, 240), "金底 (498,288) 1:1")
	assert_eq((it130[0]["mod"] as Color).a, 1.0, "金底淡入完")
	assert_eq(_of(it130, DFC_TEXT)[0]["dst"], Rect2(702, 289, 1000, 200), "彩虹字 (702,289)")
	# 金底 α：線性，0 在 8339.0（f 65.9）、1 在 8356.3（f 83.2）
	for row: Array in [[65.0, 0.0], [66.0, 0.1 / 17.3], [70.0, 4.1 / 17.3], [74.55, 0.5], [80.0, 14.1 / 17.3], [83.5, 1.0], [300.0, 1.0]]:
		var bg := _of(_f(dfc, row[0]), DFC_BG)
		if row[1] == 0.0:
			assert_eq(bg.size(), 0, "f %s 還沒有金底" % row[0])
		else:
			assert_almost_eq((bg[0]["mod"] as Color).a, row[1], 0.002, "f %s 金底 α" % row[0])
	# 和服：第 8372 幀起（f ≥ 93＋5.6）c16/c17，白剪影 w 漸回
	assert_eq(_cells(_f(dfc, 97.9)).keys(), [14, 15], "8371（f 97.9）還是 c14/c15")
	for j in T_KIMONO_W.size():
		var f := 98.9 + j + 0.001
		var cells := _cells(_f(dfc, f))
		var tag := "第 %d 幀" % (8372 + j)
		assert_eq(cells.keys(), [16, 17], "%s c16/c17" % tag)
		for c: int in cells:
			assert_almost_eq(_white(cells[c]), float(T_KIMONO_W[j]), 0.002, "%s c%d 白度" % [tag, c])
			assert_eq((cells[c]["mod"] as Color).a, 1.0, "%s 不透明" % tag)
	var still := _cells(_f(dfc, 200.0))
	assert_eq(still.keys(), [16, 17], "定格是和服")
	assert_eq([still[16]["dst"], still[17]["dst"]], [Rect2(475, 276, 200, 250), Rect2(1736, 276, 200, 250)], "落點同全連")
	assert_false(still[16].has("fx"), "定格原色")
	# 全連沒有這三樣
	for f in range(0, 540, 7):
		var items := _f(fc, f + 0.5)
		assert_eq(_of(items, DFC_BG).size() + _of(items, DFC_TEXT).size(), 0, "全連 f %s 沒有金底、彩虹字" % f)
		assert_false(_cells(items).has(16) or _cells(items).has(17), "全連 f %s 沒有和服" % f)


func test_order_fc_dfc() -> void:
	var rank := func(t: String) -> int:
		return {DFC_BG: 0, CONF: 1, FAN: 2, TEXT: 3, FC_TEXT: 3, DFC_TEXT: 3, CHARA: 4, STAR: 5, "rect": 6}.get(t, -1)
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		# f 130：[金底] → 紙花 → 扇子 → 字 → 角色 → 星
		var ranks: Array = _texs(_f(fx, 130.0)).map(rank)
		var want := [0, 1, 2, 3, 4, 5] if r == &"dfc" else [1, 2, 3, 4, 5]
		var uniq: Array = []
		for k in ranks:
			if not uniq.has(k):
				uniq.append(k)
		assert_eq(uniq, want, "%s f 130 各類都有、照順序" % r)
		var sorted := ranks.duplicate()
		sorted.sort()
		assert_eq(ranks, sorted, "%s f 130 順序" % r)
		# 不論扇子在哪，字一定在角色之前
		for f in [74.5, 85.0, 97.8, 130.0]:
			var t := _texs(_f(fx, f))
			var key := DFC_TEXT if r == &"dfc" else FC_TEXT
			assert_lt(t.rfind(key), t.find(CHARA), "%s f %s：字在角色之前" % [r, f])
	# 全連：扇子在角色之上 f 74–98.3（F+74 起扇子在上，F+93–97 仍是、F+98 起角色在上），兩個邊界各釘一點
	var fc := _fx(&"fc")
	for f in [74.05, 77.0, 85.0, 92.5, 95.0, 97.8, 98.25]:
		var t := _texs(_f(fc, f))
		assert_gt(t.find(FAN), t.rfind(CHARA), "fc f %s：扇子在角色之上" % f)
	for f in [70.0, 73.95, 98.35, 98.8, 130.0]:
		var t := _texs(_f(fc, f))
		assert_lt(t.rfind(FAN), t.find(CHARA), "fc f %s：角色在扇子之上" % f)
	# 全良：沒有「扇子在上」（字在扇子上）→ 全程 扇子 → 字 → 角色
	var dfc := _fx(&"dfc")
	for f in [70.0, 74.05, 77.0, 80.0, 86.0, 92.5, 97.8, 98.25, 130.0]:
		var t := _texs(_f(dfc, f))
		assert_lt(t.rfind(FAN), t.find(DFC_TEXT), "dfc f %s：字在扇子之上" % f)
		assert_lt(t.rfind(FAN), t.find(CHARA), "dfc f %s：角色在扇子之上" % f)


## 換字前後的小星：[f 起, 中心]；動畫照過關的星（T_STAR_S／T_BIG_A）
const T_SMALL := [[70.8, Vector2(1311, 457)], [72.8, Vector2(1089, 457)], [76.8, Vector2(1444, 435)], [78.8, Vector2(967, 430)],
		[83.8, Vector2(1026, 313)]]


func test_small_stars_around_text_swap() -> void:
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		var key := DFC_TEXT if r == &"dfc" else FC_TEXT
		for b: Array in T_SMALL:
			for i in 17:
				var items := _f(fx, b[0] + i + 0.001)
				var s := _star_at(items, b[1])
				var tag := "%s 小星 %s i%d" % [r, b[1], i]
				assert_eq(s.size(), 3, tag)
				if s.size() == 3:
					assert_almost_eq(s[1] / 64.0, T_STAR_S[mini(i, 8)], 0.001, "%s 縮放" % tag)
					assert_almost_eq(s[2], float(T_BIG_A[i]), 0.001, "%s α" % tag)
				# 全連在字之上、角色之下；全良在字之下、扇子之上
				var t := _texs(items)
				if r == &"dfc":
					assert_lt(t.find(STAR), t.find(key), "%s：星在字之下" % tag)
					assert_gt(t.find(STAR), t.rfind(FAN), "%s：星在扇子之上" % tag)
				else:
					assert_gt(t.find(STAR), t.rfind(key), "%s：星在字之上" % tag)
					assert_lt(t.find(STAR), t.find(CHARA), "%s：星在角色之下" % tag)
			for f: float in [b[0] - 0.2, b[0] + 17.2, b[0] + 90.0, b[0] + 102.0, 300.0]:
				assert_eq(_star_at(_f(fx, f), b[1]), [], "%s 小星 %s 只出現一次（f %s 不在）" % [r, b[1], f])
	# 過關的七顆照舊（小星只在全連／全良）
	assert_eq(_star_at(_f(_fx(&"clear"), 76.801), Vector2(1311, 457)), [], "過關 f 76.8 沒有 G")


func test_missing_full_text_keeps_clear_text() -> void:
	# 皮膚缺 FullCombo_Text／DondaFullCombo_Text：「クリア成功」不淡掉（不會變成沒字）
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n")
	var c := FxContext.new()
	c.skin = FakeSkin.new({CHARA: Vector2i(1200, 750), TEXT: Vector2i(800, 300), STAR: Vector2i(64, 64), FAN: Vector2i(700, 1320)})
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var fx := FxEndShow.new()
	fx.setup(c)
	for r: StringName in [&"fc", &"dfc"]:
		c.end_result = r
		for f in [80.0, 130.0, 300.0]:
			var txt := _of(_f(fx, f), TEXT)
			assert_eq(txt.size(), 5, "%s f %s：過關的字 5 筆" % [r, f])
			for it: Dictionary in txt:
				assert_almost_eq((it["mod"] as Color).a, 1.0, 0.001, "%s f %s：過關的字不淡" % [r, f])
	# 有全連的字時照舊淡掉
	assert_eq(_of(_f(_fx(&"fc"), 80.0), TEXT).size(), 0, "fc f 80：有全連的字 → 過關的字已淡掉")


func test_fade_and_half_speed_still_hold() -> void:
	var clear := _fx(&"clear")
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for tau in [6.99, 7.0, 7.3, 8.0, 8.9, 8.999, 9.0, 9.4]:
			_same(_fades(_tau(fx, tau)), _fades(_tau(clear, tau)), "%s τ %s 淡黑同過關" % [r, tau])
		assert_eq(_tau(fx, 9.2).size(), 1, "%s 全黑之後只剩色塊" % r)
		for tau in [0.05, 0.9, 1.2, 1.6, 1.95, 2.3, 4.0, 7.5, 8.95, 9.5]:
			var full := _tau(fx, tau, 1.0)
			assert_gt(full.size(), 0, "前提：τ %s 有畫" % tau)
			_same(full, _tau(fx, tau, 0.5), "%s 0.5 倍速 τ %s" % [r, tau])


func test_white_shader_warm_before_start() -> void:
	# 手機 Compatibility 第一次用 FxWhite 畫東西才編譯 shader（實測卡 142ms）→ 開演前（譜面 < 0 秒）每幀一筆看不見的 FxWhite 項目
	for r: StringName in [&"", &"clear", &"fc"]:
		var fx := _fx(r)
		for now in [-30.0, -2.0, -0.5, -0.001]:
			var items := fx.draw_list(FxClock.make(fx.ctx.judge, now, 1.0))
			assert_eq(items.size(), 1, "%s 譜面 %s 秒：一筆" % [r, now])
			if items.size() != 1:
				continue
			var it: Dictionary = items[0]
			assert_eq(it.get("fx"), FxWhite.FX, "FxWhite")
			assert_eq((it["mod"] as Color).a, 0.0, "看不見：mod alpha 0")
			assert_false(it.has("src"), "整張畫（包的 AtlasTexture 不會因為 src 在透明邊而整筆略過）")
			var d: Rect2 = it["dst"]
			assert_true(Rect2(0, 0, 1920, 1080).encloses(d) and d.has_area(), "在畫面內、有面積（不被 cull）")
		for now in [0.0, 0.5, 1.4]:
			if r == &"":
				assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, now, 1.0)), [] as Array[Dictionary], "演奏中沒有（譜面 %s）" % now)
	# 練習速度：判斷用譜面時間
	var fx := _fx(&"")
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, -1.0, 0.5)).size(), 1, "0.5 倍速開演前也有")


## 落地後的週期小跳：F+227..283 的 [sy, 格左上 y]
const T_HOP := [[1.00, 276], [0.98, 281], [0.94, 291], [0.92, 296], [0.92, 296], [0.90, 301], [0.90, 301], [0.90, 301], [0.90, 301],
		[0.90, 301], [0.90, 301], [0.90, 301], [0.92, 296], [0.92, 296], [0.94, 291], [0.98, 281],
		[1, 274], [1, 270], [1, 265], [1, 260], [1, 256], [1, 253], [1, 249], [1, 246], [1, 243], [1, 242], [1, 240], [1, 238], [1, 237],
		[1, 236], [1, 236], [1, 236], [1, 236], [1, 237], [1, 238], [1, 239], [1, 241], [1, 243], [1, 245], [1, 247], [1, 251], [1, 253],
		[1, 257], [1, 262], [1, 265], [1, 270], [1, 276],
		[0.96, 286], [0.92, 296], [0.92, 296], [0.90, 301], [0.90, 301], [0.92, 296], [0.92, 296], [0.96, 286], [1.00, 276], [1.00, 276]]


func _assert_hop(cells: Dictionary, c0: int, sy: float, top: float, tag: String) -> void:
	assert_eq(cells.keys(), [c0, c0 + 1], "%s 格" % tag)
	if not cells.has(c0) or not cells.has(c0 + 1):
		return
	for k in 2:
		var d: Rect2 = cells[c0 + k]["dst"]
		assert_almost_eq(d.position.x, [475.0, 1736.0][k], 0.01, "%s %s x 不動" % [tag, "左右"[k]])
		assert_almost_eq(d.position.y, top, 0.5, "%s %s 格左上 y" % [tag, "左右"[k]])
		assert_almost_eq(d.size.y, 250.0 * sy, 0.01, "%s %s 高（sy %s）" % [tag, "左右"[k], sy])


func test_periodic_hop() -> void:
	# 每 156 幀一輪（F+227..283、F+383..439）；之間定格；角色、和服都跳
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		var c0 := 16 if r == &"dfc" else 14
		for loop in 2:
			for j in T_HOP.size():
				var i := 227 + 156 * loop + j
				_assert_hop(_cells(_f(fx, i + 0.8)), c0, T_HOP[j][0], T_HOP[j][1], "%s 第 %d 輪 F+%d" % [r, loop + 1, i])
		for f in [200.0, 226.5, 300.0, 383.0, 450.0]:
			_assert_hop(_cells(_f(fx, f)), c0, 1.0, 276.0, "%s f %s 定格" % [r, f])
		# 第三輪在 f 539.8 起（已到全黑，畫面上只剩色塊）：static 函式照樣循環
		var conf := {"chara_cell": Vector2(200, 250)}
		for j in T_HOP.size():
			var got := {}
			for it: Dictionary in FxEndShow.chara_full(227 + 312 + j + 0.8, conf, r == &"dfc"):
				var src: Rect2 = it["src"]
				got[int(src.position.x / 200.0) + 6 * int(src.position.y / 250.0)] = it
			_assert_hop(got, c0, T_HOP[j][0], T_HOP[j][1], "%s 第 3 輪 F+%d" % [r, 539 + j])
	# 中間線性內插：F+256.5（f 257.3）在 lift 40 與 40 之間＝236；F+243.5 在 274 與 270 之間＝272
	assert_almost_eq((_cells(_f(_fx(&"fc"), 244.3))[14]["dst"] as Rect2).position.y, 272.0, 0.01, "內插")


func test_only_one_full_text_missing() -> void:
	# 皮膚只缺一張全連／全良的字 → 缺的那一種留著「クリア成功」、有的那一種照常換字（判斷要看自己那張圖）
	for missing: String in [FC_TEXT, DFC_TEXT]:
		var sizes := {CHARA: Vector2i(1200, 750), TEXT: Vector2i(800, 300), STAR: Vector2i(64, 64), FAN: Vector2i(700, 1320),
				FC_TEXT: Vector2i(800, 400), DFC_TEXT: Vector2i(1000, 400)}
		sizes.erase(missing)
		var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n")
		var c := FxContext.new()
		c.skin = FakeSkin.new(sizes)
		c.layout = Layout.load_default()
		c.judge = Judge.new(chart.courses["oni"])
		var fx := FxEndShow.new()
		fx.setup(c)
		for r: StringName in [&"fc", &"dfc"]:
			c.end_result = r
			var own := FC_TEXT if r == &"fc" else DFC_TEXT
			for f in [80.0, 130.0, 300.0]:
				var items := _f(fx, f)
				var tag := "缺 %s、%s f %s" % [missing.get_file(), r, f]
				if own == missing:
					assert_eq(_of(items, TEXT).size(), 5, "%s：留著過關的字" % tag)
					assert_eq(_of(items, own).size(), 0, "%s：沒有自己的字" % tag)
				else:
					assert_eq(_of(items, TEXT).size(), 0, "%s：過關的字已淡掉" % tag)
					assert_gt(_of(items, own).size(), 0, "%s：畫自己的字" % tag)


func test_small_stars_are_only_five() -> void:
	# 換字前後的小星只有 G D E F C 五顆（A、B 不畫）：f 70–100 每個取樣點的星數＝當下該亮的顆數
	for r: StringName in [&"fc", &"dfc"]:
		var fx := _fx(r)
		for k in 31:
			var f := 70.3 + k
			var want := 0
			for b: Array in T_SMALL:
				if f - b[0] >= 0.0 and f - b[0] < 17.0:
					want += 1
			assert_eq(_stars(_f(fx, f)).size(), want, "%s f %s：星 %d 顆" % [r, f, want])
