extends GutTest

# 觸控鼓面的命中測試。配置（2026-11-11）：
# **打鼓面（圓內）是咚，圓外只要還在觸控區裡全部都是咔**，左右以圓心的垂直中線分。

# 鼓面是填滿下半的扁橢圓，觸控區是整個畫面（2026-11-11：點到軌道以上沒反應）
const PAD := Rect2(160, 540, 1600, 760)
const ZONE := Rect2(0, 0, 1920, 1080)


func test_centre_is_don() -> void:
	var r := DrumPad.hit(Vector2(PAD.get_center().x, 700.0), PAD, ZONE)
	assert_true(bool(r["hit"]))
	assert_false(bool(r["outer"]), "圓內是咚")


func test_outside_the_circle_but_inside_the_zone_is_ka() -> void:
	# 鼓面以外整片都是咔
	var r := DrumPad.hit(Vector2(60, 860), PAD, ZONE)
	assert_true(bool(r["hit"]))
	assert_true(bool(r["outer"]))


func test_above_the_lane_is_ka_not_a_miss() -> void:
	# 觸控區是整個畫面：點在軌道以上也要有反應，橢圓外就是咔
	var r := DrumPad.hit(Vector2(400, 200), PAD, ZONE)
	assert_true(bool(r["hit"]))
	assert_true(bool(r["outer"]))


func test_outside_the_screen_is_a_miss() -> void:
	assert_false(bool(DrumPad.hit(Vector2(-10, 500), PAD, ZONE)["hit"]))


func test_left_and_right_split_at_the_circle_centre() -> void:
	var cx := PAD.get_center().x
	assert_eq(int(DrumPad.hit(Vector2(cx - 20, 700), PAD, ZONE)["side"]), 0)
	assert_eq(int(DrumPad.hit(Vector2(cx + 20, 700), PAD, ZONE)["side"]), 1)
	assert_eq(int(DrumPad.hit(Vector2(100, 300), PAD, ZONE)["side"]), 0, "左邊的咔還是左手")
	assert_eq(int(DrumPad.hit(Vector2(1800, 300), PAD, ZONE)["side"]), 1)


func test_ellipse_uses_each_axis_radius() -> void:
	# 圓心在可見範圍以下（鼓面是溢出畫面的）
	var c := PAD.get_center()
	# y=700 這條線上：正規化距離 0.86 在橢圓內、1.02 在外
	assert_false(bool(DrumPad.hit(Vector2(c.x + 600, 700), PAD, ZONE)["outer"]), "還在橢圓內")
	assert_true(bool(DrumPad.hit(Vector2(c.x + 740, 700), PAD, ZONE)["outer"]), "出橢圓就是咔")


func test_degenerate_pad_does_not_divide_by_zero() -> void:
	assert_false(bool(DrumPad.hit(Vector2(960, 700), Rect2(0, 0, 0, 0), ZONE)["hit"]))


func test_frame_of_maps_the_four_zones() -> void:
	# MiniTaiko.png 的 5 格，實測各格的不透明 bbox（格寬 180、中線 90）：
	# 格1 x 86..148＝右半、格2 x 31..93＝左半、格3 x 85..168＝右外、格4 x 11..94＝左外
	assert_eq(DrumPad.frame_of(0, false), 2, "左咚")
	assert_eq(DrumPad.frame_of(1, false), 1, "右咚")
	assert_eq(DrumPad.frame_of(0, true), 4, "左咔")
	assert_eq(DrumPad.frame_of(1, true), 3, "右咔")
