extends GutTest

# FxGogoSplash（Go-Go 開始那一刻下段噴的一排火柱）。
# 期望值是測試自己的一份（不讀元件常數）：
#   Effects/GoGoSplash.png 2800×1632 ＝ 10 欄 × 3 列 ＝ 30 格 280×544；放大 1.2 倍（336×652.8）、格子底貼畫面底 y 1080；
#   6 根，中心 x ＝ 108、453、796、1079、1459、1799（layout 的 gogo_splash）；加算、不透明度 0.85；
#   一格 2 幀（實際時間），第 0 格從 &"gogo"{on} 那一幀起，30 格播完（第 60 幀起消失）。

const SPLASH := SkinLoader.IMG + "Effects/GoGoSplash.png"
const XS := [108.0, 453.0, 796.0, 1079.0, 1459.0, 1799.0]
const T0 := 2.0


func _fx(sizes := {SPLASH: Vector2i(2800, 1632)}) -> FxGogoSplash:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	var fx := FxGogoSplash.new()
	fx.setup(c)
	return fx


func _on(fx: FxGogoSplash, t := T0) -> void:
	fx.on_event({"type": &"gogo", "t": t, "on": true})


func _at(fx: FxGogoSplash, f: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(null, T0 + f / 60.0 * speed, speed))


func _src(c: int) -> Rect2:
	return Rect2((c % 10) * 280, (c / 10) * 544, 280, 544)


func test_six_columns_scaled_on_the_bottom() -> void:
	var fx := _fx()
	_on(fx)
	var items := _at(fx, 0)
	assert_eq(items.size(), 6)
	for i in items.size():
		var it := items[i]
		assert_eq(it["tex"], SPLASH)
		assert_eq(it["src"], _src(0), "第 0 幀是第 0 格")
		var dst: Rect2 = it["dst"]
		assert_almost_eq(dst.position.x, XS[i] - 168.0, 1e-4, "第 %d 根的中心 x" % i)
		assert_almost_eq(dst.position.y, 1080.0 - 652.8, 1e-4, "格子底貼畫面底")
		assert_almost_eq(dst.size.x, 336.0, 1e-4, "放大 1.2 倍")
		assert_almost_eq(dst.size.y, 652.8, 1e-4)
		assert_eq(it["blend"], "add")
		assert_eq(it["mod"], Color(1, 1, 1, 0.85))


func test_two_frames_per_cell_then_gone() -> void:
	var fx := _fx()
	_on(fx)
	var table := {0: 0, 1: 0, 2: 1, 3: 1, 10: 5, 21: 10, 39: 19, 40: 20, 58: 29, 59: 29}
	for f: int in table:
		var items := _at(fx, f)
		assert_eq(items.size(), 6, "第 %d 幀" % f)
		if items.size() == 6:
			assert_eq(items[0]["src"], _src(table[f]), "第 %d 幀" % f)
			assert_eq(items[5]["src"], _src(table[f]), "6 根同一格")
	assert_eq(_at(fx, 60), [] as Array[Dictionary], "30 格（60 幀＝1.0 秒）播完就消失")
	assert_eq(_at(fx, 200), [] as Array[Dictionary])


func test_nothing_without_event_even_in_gogo() -> void:
	# seek 進 Go-Go 中段：clock.gogo 是 true 但沒有開場事件 → 火柱不補播
	var fx := _fx()
	var clock := FxClock.make(null, T0 + 0.1, 1.0)
	clock.gogo = true
	assert_eq(fx.draw_list(clock), [] as Array[Dictionary])


func test_reset_clears() -> void:
	var fx := _fx()
	_on(fx)
	fx.reset()
	assert_eq(_at(fx, 10), [] as Array[Dictionary])


func test_off_event_does_not_start() -> void:
	var fx := _fx()
	fx.on_event({"type": &"gogo", "t": T0, "on": false})
	assert_eq(_at(fx, 10), [] as Array[Dictionary])


func test_half_speed_keeps_real_time() -> void:
	# 照實際時間：0.5 倍速下實際第 f 幀仍是第 f/2 格，總長仍是 60 幀
	var fx := _fx()
	_on(fx)
	assert_eq(_at(fx, 21, 0.5)[0]["src"], _src(10))
	assert_eq(_at(fx, 59, 0.5).size(), 6)
	assert_eq(_at(fx, 60, 0.5), [] as Array[Dictionary])


func test_new_start_restarts() -> void:
	var fx := _fx()
	_on(fx)
	_on(fx, T0 + 0.5)  # 第 30 幀又一次 Go-Go 開始（連續兩段之間隔不到 1 秒）
	assert_eq(_at(fx, 30)[0]["src"], _src(0), "從頭演，舊的不留")


func test_missing_texture_draws_nothing() -> void:
	var fx := _fx({})
	_on(fx)
	assert_eq(_at(fx, 10), [] as Array[Dictionary])


func test_draw_list_is_pure() -> void:
	var fx := _fx()
	_on(fx)
	var clock := FxClock.make(null, T0 + 0.2, 1.0)
	assert_eq(fx.draw_list(clock), fx.draw_list(clock))


func test_layer_above_footer() -> void:
	assert_eq(FxGogoSplash.new().layer(), EnsoView.Layer.LOWER, "火柱蓋在下段背景與 footer 上（footer 的白紅帶也變亮）")
	var i := EnsoView.COMPONENTS.find(preload("res://src/view/fx/gogo_splash.gd"))
	assert_gt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/footer.gd")), "同在 LOWER，footer 先畫")
