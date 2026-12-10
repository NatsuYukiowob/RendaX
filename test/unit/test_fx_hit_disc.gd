extends GutTest

# 判定圈黃盤：逐幀表（打擊幀＝判定字出現那一幀＝第 0 幀，60fps）。
# 下面的表是測試自己的一份，不讀元件的常數。

const DISC := SkinLoader.IMG + "Effects/Hit_Effects.png"
const DT := 1.0 / 60.0
## 第 f 幀的不透明度（第 20 幀起消失）
const ALPHA := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		0.97, 0.88, 0.79, 0.71, 0.63, 0.54, 0.46, 0.39, 0.30, 0.23, 0.15, 0.06]
## Hit_Effects.png 810×195：195 格線上四格（小良、小可、大良、大可），右邊多 30px 空白
const CELL := 195.0
## 格子中心＝layout.json 的 hit_effect (617,386)
const CENTER := Vector2(617, 386)


func _disc(sizes := {DISC: Vector2i(810, 195)}) -> FxHitDisc:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	var d := FxHitDisc.new()
	d.setup(c)
	return d


func _hit(t: float, big := false, res := Judge.Res.GOOD) -> Dictionary:
	return {"type": &"hit", "t": t, "res": res, "big": big, "kind": Judge.DON, "note": null}


## 打擊（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(d: FxHitDisc, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return d.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func test_cell_follows_result_and_size() -> void:
	var cases := [[Judge.Res.GOOD, false, 0], [Judge.Res.OK, false, 1], [Judge.Res.GOOD, true, 2], [Judge.Res.OK, true, 3]]
	for c in cases:
		var d := _disc()
		d.on_event(_hit(1.0, c[1], c[0]))
		var items := _at(d, 1.0, 3)
		assert_eq(items.size(), 1)
		assert_eq(items[0]["tex"], DISC)
		assert_eq(items[0]["src"], Rect2(c[2] * CELL, 0, CELL, CELL), "res %d big %s → 第 %d 格" % [c[0], c[1], c[2]])
		assert_eq(items[0]["dst"], Rect2(CENTER - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL)), "原尺寸、置中在判定圈")
		assert_false(items[0].has("blend"), "一般混色")


func test_alpha_follows_reference_then_ends() -> void:
	var d := _disc()
	d.on_event(_hit(1.0))
	for f in ALPHA.size():
		var items := _at(d, 1.0, f)
		assert_eq(items.size(), 1, "第 %d 幀有黃盤" % f)
		assert_almost_eq((items[0]["mod"] as Color).a, float(ALPHA[f]), 1e-6, "第 %d 幀不透明度" % f)
	assert_eq(_at(d, 1.0, ALPHA.size()).size(), 0, "第 20 幀起消失")
	assert_eq(_at(d, 1.0, 60).size(), 0)


func test_only_note_hits_show_disc() -> void:
	var d := _disc()
	d.on_event({"type": &"roll_hit", "t": 1.0, "kind": Judge.DON, "count": 1, "note": null})
	d.on_event({"type": &"balloon_hit", "t": 1.0, "count": 1, "need": 5, "note": null})
	d.on_event({"type": &"bad", "t": 1.0, "passed": false, "note": null})
	d.on_event({"type": &"input", "t": 1.0, "side": 0, "outer": false})
	assert_eq(_at(d, 1.0, 0).size(), 0, "黃條、氣球、不可、空打都不出黃盤")


func test_new_hit_replaces_old() -> void:
	# 前一下在 6–9 幀前時，第 10–12 幀的 α 比「疊兩張」低、接近只畫新的一張 → 取代
	var d := _disc()
	d.on_event(_hit(1.0))
	d.on_event(_hit(1.0 + 5 * DT, false, Judge.Res.OK))
	var items := _at(d, 1.0, 5)
	assert_eq(items.size(), 1, "同時只有一張")
	assert_eq(items[0]["src"], Rect2(CELL, 0, CELL, CELL), "新的那一下（小可）")
	var later := _at(d, 1.0 + 5 * DT, 9)
	assert_almost_eq((later[0]["mod"] as Color).a, float(ALPHA[9]), 1e-6, "從新的一下起算")


func test_real_time_under_practice_speed() -> void:
	var d := _disc()
	d.on_event(_hit(1.0))
	for f in ALPHA.size():
		assert_almost_eq((_at(d, 1.0, f, 0.5)[0]["mod"] as Color).a, float(ALPHA[f]), 1e-6, "0.5 倍速第 %d 幀" % f)
	assert_eq(_at(d, 1.0, ALPHA.size(), 0.5).size(), 0, "實際 20 幀後消失（譜面時間只過了 10 幀）")


func test_clock_pulled_back_clamps_to_first_frame() -> void:
	var d := _disc()
	d.on_event(_hit(1.0))
	var items := d.draw_list(FxClock.make(null, 1.0 - 0.004, 1.0))
	assert_eq(items.size(), 1, "時鐘被往回拉幾毫秒：當第 0 幀畫")
	assert_almost_eq((items[0]["mod"] as Color).a, 1.0, 1e-6)


func test_reset_clears() -> void:
	var d := _disc()
	d.on_event(_hit(1.0))
	d.reset()
	assert_eq(_at(d, 1.0, 1).size(), 0, "seek／重開後不留殘影")


func test_missing_skin_draws_nothing() -> void:
	var d := _disc({})
	d.on_event(_hit(1.0))
	assert_eq(_at(d, 1.0, 1).size(), 0)


func test_same_clock_same_list() -> void:
	var d := _disc()
	d.on_event(_hit(1.0, true))
	var clock := FxClock.make(null, 1.0 + 9 * DT, 1.0)
	assert_eq(d.draw_list(clock), d.draw_list(clock), "draw_list() 是純函式")


func test_textures() -> void:
	assert_eq(_disc().textures(), PackedStringArray([DISC]))
