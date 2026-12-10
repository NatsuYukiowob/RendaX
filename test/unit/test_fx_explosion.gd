extends GutTest

# 打擊爆炸的時間與格子（打擊幀＝第 0 幀，60fps）。下面的表是測試自己的一份，不讀元件的常數。

const EXPLOSION := SkinLoader.IMG + "Effects/Hit_Explosion.png"
const EXPLOSION_BIG := SkinLoader.IMG + "Effects/Hit_Explosion_Big.png"
const DT := 1.0 / 60.0
## 逐幀表：第 f 幀用 Hit_Explosion 的第幾欄（-1＝這一幀沒有點環）
const SMALL_COLS := [0, 0, 1, 1, 2, 2, 3, 3, 4]
const BIG_COLS := [-1, 0, 0, 0, 0, 1, 1, 2, 2, 2, 3, 4, 4]
## 大音符的 Hit_Explosion_Big 長光芒：第 4–19 幀（8–11 幀由 7 與 12 內插）
const BIG_RAY_FRAMES := [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]
## 兩段的頭尾：幀 → [縮放, 不透明度]
const BIG_RAY_KEYS := {4: [0.75, 1.0], 7: [0.9, 0.25], 12: [0.8, 1.0], 19: [1.1, 0.25]}


func _ex(with_big := true) -> FxExplosion:
	var sizes := {EXPLOSION: Vector2i(1950, 1560)}
	if with_big:
		sizes[EXPLOSION_BIG] = Vector2i(390, 780)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	var ex := FxExplosion.new()
	ex.setup(c)
	return ex


func _hit(t: float, big := false, res := Judge.Res.GOOD) -> Dictionary:
	return {"type": &"hit", "t": t, "res": res, "big": big, "kind": Judge.DON, "note": null}


func _at(ex: FxExplosion, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return ex.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func _of(items: Array[Dictionary], tex: String) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == tex)


func test_small_columns_follow_reference_then_end() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0))
	for f in SMALL_COLS.size():
		var items := _of(_at(ex, 1.0, f), EXPLOSION)
		assert_eq(items.size(), 1, "第 %d 幀有一格" % f)
		assert_eq(items[0]["src"], Rect2(SMALL_COLS[f] * 390, 0, 390, 390), "第 %d 幀：良、第 %d 欄" % [f, SMALL_COLS[f]])
	assert_eq(_at(ex, 1.0, SMALL_COLS.size()).size(), 0, "小音符 9 幀後消失")
	assert_eq(_at(ex, 1.0, 0).size(), 1, "小音符沒有長光芒")


func test_big_columns_follow_reference_and_last_longer() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0, true))
	for f in BIG_COLS.size():
		var items := _of(_at(ex, 1.0, f), EXPLOSION)
		if BIG_COLS[f] < 0:
			assert_eq(items.size(), 0, "大音符第 %d 幀還沒有點環" % f)
			continue
		assert_eq(items.size(), 1, "第 %d 幀有一格" % f)
		assert_eq(items[0]["src"], Rect2(BIG_COLS[f] * 390, 2 * 390, 390, 390), "第 %d 幀：大良、第 %d 欄" % [f, BIG_COLS[f]])
	assert_eq(_of(_at(ex, 1.0, BIG_COLS.size()), EXPLOSION).size(), 0, "點環 13 幀後消失")
	assert_gt(_at(ex, 1.0, SMALL_COLS.size() + 5).size(), 0, "大音符比小音符長")
	assert_eq(_at(ex, 1.0, 20).size(), 0, "大音符 20 幀後全部消失")


func test_big_rays_frames_and_growth() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0, true))
	var sizes: Array[float] = []
	for f in 21:
		var rays := _of(_at(ex, 1.0, f), EXPLOSION_BIG)
		if f in BIG_RAY_FRAMES:
			assert_eq(rays.size(), 1, "第 %d 幀有長光芒" % f)
			assert_eq(rays[0]["src"], Rect2(0, 0, 390, 390), "良是 Hit_Explosion_Big 第 0 列")
			assert_eq(rays[0]["blend"], "add")
			var d: Rect2 = rays[0]["dst"]
			assert_almost_eq(d.get_center().x, 617.0, 0.01, "以 hit_effect (617,386) 為中心")
			assert_almost_eq(d.get_center().y, 386.0, 0.01)
			sizes.append(d.size.x)
			if BIG_RAY_KEYS.has(f):
				assert_almost_eq(d.size.x, 390.0 * BIG_RAY_KEYS[f][0], 0.01, "第 %d 幀縮放" % f)
				assert_almost_eq((rays[0]["mod"] as Color).a, float(BIG_RAY_KEYS[f][1]), 1e-6, "第 %d 幀不透明度" % f)
		else:
			assert_eq(rays.size(), 0, "第 %d 幀沒有長光芒" % f)
	# 內插的 8–11 幀：不透明度在第 7、12 幀之間一路變亮（不閃）
	for f in range(8, 12):
		var a: float = (_of(_at(ex, 1.0, f), EXPLOSION_BIG)[0]["mod"] as Color).a
		var prev: float = (_of(_at(ex, 1.0, f - 1), EXPLOSION_BIG)[0]["mod"] as Color).a
		assert_gt(a, prev, "第 %d 幀比前一幀亮" % f)
		assert_lt(a, 1.0)
	# 第二段（12–19 幀）一路放大
	var second := sizes.slice(8)
	for i in range(1, second.size()):
		assert_gte(second[i], second[i - 1], "長光芒不縮小")
	assert_gt(second[-1], second[0])


func test_big_without_big_sheet_still_draws_ring() -> void:
	# 皮膚缺 Hit_Explosion_Big → 只畫點環，不出錯
	var ex := _ex(false)
	ex.on_event(_hit(1.0, true))
	assert_eq(_at(ex, 1.0, 5).size(), 1)
	assert_eq(_of(_at(ex, 1.0, 5), EXPLOSION_BIG).size(), 0)


func test_ok_uses_ok_rows() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0, false, Judge.Res.OK))
	assert_eq(_at(ex, 1.0, 4)[0]["src"], Rect2(SMALL_COLS[4] * 390, 390, 390, 390), "可是第 1 列")
	var big := _ex()
	big.on_event(_hit(1.0, true, Judge.Res.OK))
	assert_eq(_of(_at(big, 1.0, 5), EXPLOSION)[0]["src"], Rect2(BIG_COLS[5] * 390, 3 * 390, 390, 390), "大可是第 3 列")
	assert_eq(_of(_at(big, 1.0, 13), EXPLOSION_BIG)[0]["src"], Rect2(0, 390, 390, 390), "大可的長光芒是第 1 列")


func test_items_are_additive_and_centered() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0))
	ex.on_event(_hit(1.0, true))
	for f in 20:
		for it in _at(ex, 1.0, f):
			assert_eq(it["blend"], "add", "第 %d 幀" % f)
	var d: Rect2 = _at(ex, 1.0, 0)[0]["dst"]
	assert_eq(d.size, Vector2(390, 390))
	assert_almost_eq(d.get_center().x, 617.0, 0.01, "中心 (617,386)")
	assert_almost_eq(d.get_center().y, 386.0, 0.01)


func test_dense_hits_stack() -> void:
	# 連三下（間隔 4 幀）：第二下的第 0 幀點環是飽和的 → 前一下的爆炸沒有被取代
	var ex := _ex()
	ex.on_event(_hit(1.0))
	ex.on_event(_hit(1.0 + 4 * DT))
	var items := _at(ex, 1.0, 4)
	assert_eq(items.size(), 2)
	assert_eq(items[0]["src"], Rect2(SMALL_COLS[4] * 390, 0, 390, 390), "第一下照自己的年齡")
	assert_eq(items[1]["src"], Rect2(SMALL_COLS[0] * 390, 0, 390, 390), "第二下從頭")


func test_rolls_and_balloons_do_not_explode() -> void:
	var ex := _ex()
	ex.on_event({"type": &"roll_hit", "t": 1.0, "kind": Judge.DON, "count": 1, "note": null})
	ex.on_event({"type": &"balloon_hit", "t": 1.0, "count": 1, "need": 5, "note": null})
	ex.on_event({"type": &"bad", "t": 1.0, "passed": false, "note": null})
	assert_eq(_at(ex, 1.0, 0).size(), 0)


func test_real_time_under_practice_speed() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0))
	for f in SMALL_COLS.size():
		assert_eq(_at(ex, 1.0, f, 0.5)[0]["src"], _at(ex, 1.0, f, 1.0)[0]["src"], "第 %d 幀" % f)
	assert_eq(_at(ex, 1.0, SMALL_COLS.size(), 0.5).size(), 0, "實際 9 幀後消失")


func test_reset_clears() -> void:
	var ex := _ex()
	ex.on_event(_hit(1.0))
	ex.reset()
	assert_eq(_at(ex, 1.0, 1).size(), 0)
