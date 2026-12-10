extends GutTest

# FxFooter：每組只有 Footer/<n>/0.png（1920×66，測試用的皮膚三組都是靜態、Config.json 的 x／y 全 0）。
# 重播 fixture 用第 2 組（sets.footer）；位置照 layout 的 footer [0,1014,1920,66]。

const F := "Image/04.EnsoGame/Footer/"


func _fx(sizes: Dictionary, footer: int) -> FxFooter:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.sets = {"footer": footer}
	var fx := FxFooter.new()
	fx.setup(c)
	return fx


func test_draws_the_picked_set() -> void:
	var fx := _fx({F + "0/0.png": Vector2i(1920, 66), F + "2/0.png": Vector2i(1920, 66)}, 2)
	assert_eq((fx.ctx.skin as FakeSkin).asked.keys(), [F + "2/0.png"], "setup 只預熱選中那組")
	var items := fx.draw_list(FxClock.make(null, 1.0, 1.0))
	assert_eq(items.size(), 1)
	assert_eq(items[0]["tex"], F + "2/0.png")
	assert_eq(items[0]["dst"], Rect2(0, 1014, 1920, 66))
	assert_true(fx.uses_sets(), "換組（重播腳本的 sets）要重新 setup")


func test_missing_image_draws_nothing() -> void:
	var fx := _fx({F + "0/0.png": Vector2i(1920, 66)}, 1)
	assert_eq(fx.draw_list(FxClock.make(null, 1.0, 1.0)), [] as Array[Dictionary])
