extends GutTest

# FxComponent.anim_frame()：實際秒的年齡 → 60fps 的第幾幀（查逐幀表用）。

const DT := 1.0 / 60.0


func test_frame_edges() -> void:
	assert_eq(FxComponent.anim_frame(0.0), 0, "事件那一幀")
	assert_eq(FxComponent.anim_frame(DT * 0.5), 0, "幀中間")
	assert_eq(FxComponent.anim_frame(DT * 0.99), 0, "下一幀之前")
	assert_eq(FxComponent.anim_frame(DT), 1, "剛好在幀邊界")
	assert_eq(FxComponent.anim_frame(17.0 * DT), 17)


func test_float_just_below_edge_counts_as_that_frame() -> void:
	# (now − t)／speed 在幀邊界可能算成 f − 1e-12：照 f 算，不往前錯一整幀
	assert_eq(FxComponent.anim_frame(3.0 * DT - 1e-12), 3)
	var now := 1.0 + 3.0 * DT * 0.5  # 練習 0.5 倍時，第 3 幀的譜面時間
	assert_eq(FxComponent.anim_frame((now - 1.0) / 0.5), 3)


func test_negative_age_is_frame_zero() -> void:
	# 時鐘被音訊收斂往回拉 → 年齡小小負值，夾在第 0 幀
	assert_eq(FxComponent.anim_frame(-0.004), 0)
	assert_eq(FxComponent.anim_frame(-1.0), 0)
