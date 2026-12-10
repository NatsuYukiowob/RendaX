extends GutTest


func test_scale_16_9() -> void:
	assert_almost_eq(Layout.load_default().scale_for(Vector2(1920, 1080)), 1.0, 1e-6)


func test_scale_non_16_9() -> void:
	# S22+ 是 2340×1080：照高度等比（contain）→ 1:1、左右黑邊
	assert_almost_eq(Layout.load_default().scale_for(Vector2(2340, 1080)), 1.0, 1e-6)


func test_portrait_viewport_does_not_break() -> void:
	# 誤轉成直向 1080×2340 也不能回 0／負倍率
	var l := Layout.load_default()
	assert_gt(l.scale_for(Vector2(1080, 2340)), 0.0)
	assert_gt((l.transform_for(Vector2(1080, 2340)) * l.rect("lane")).size.x, 0.0)


func test_degenerate_viewport() -> void:
	assert_gt(Layout.load_default().scale_for(Vector2(0, 0)), 0.0)


func test_keys_present() -> void:
	var l := Layout.load_default()
	for key in ["upper_bg", "lower_bg", "lane", "lane_band", "judge_circle", "taiko_panel",
			"mini_taiko", "gauge", "gauge_fill", "combo", "combo_text", "score", "judge_text",
			"soul_text", "clear_text", "footer", "judge_frame", "hit_effect",
			"drum_pad", "drum_zone"]:
		assert_true(l.has(key), key)
	for key in ["note_small", "note_big", "note_canvas", "score_advance", "combo_advance", "bar_top"]:
		assert_gt(l.number(key), 0.0, key)


func test_gauge_texts_sit_on_the_gauge() -> void:
	# 「魂」在魂槽右端、「クリア」壓在達標段的框上，兩個都要落在 Gauge_Base 的範圍裡
	var l := Layout.load_default()
	var g := l.rect("gauge")
	assert_true(g.has_point(l.point("soul_text")), "「魂」要在魂槽上")
	assert_true(g.has_point(l.point("clear_text")), "「クリア」要在魂槽上")
	assert_gt(l.point("soul_text").x, l.rect("gauge_fill").end.x, "「魂」在格子右邊，不能蓋到格子")


func test_gauge_fill_splits_into_whole_cells() -> void:
	# 魂槽是 50 格（Gauge_Light 的亮塊剛好 21 寬），填充要落在格線上
	var l := Layout.load_default()
	assert_almost_eq(l.rect("gauge_fill").size.x / float(EnsoView.GAUGE_CELLS), 21.0, 1e-6)


func test_gauge_fill_inside_gauge() -> void:
	# 填充只能畫在 Gauge_Base 的內條，不是整張 1195×84（上下各有黑框）
	var l := Layout.load_default()
	assert_true(l.rect("gauge").encloses(l.rect("gauge_fill")), "魂槽填充要在魂槽底圖內")


func test_panel_contents_inside_panel() -> void:
	# 鼓、分數都畫在左側面板上，跑出去就代表版面值抄錯
	var l := Layout.load_default()
	var panel := l.rect("taiko_panel")
	assert_true(panel.has_point(l.point("mini_taiko")), "鼓的左上角要在面板內")
	assert_true(panel.has_point(l.point("score")), "分數的右端錨點要在面板內")
	assert_true(panel.has_point(l.point("combo")), "連擊的置中錨點要在面板內")
	assert_true(panel.has_point(l.point("combo_text")), "「コンボ」小字要在面板內")


func test_lane_band_inside_lane() -> void:
	var l := Layout.load_default()
	assert_true(l.rect("lane").encloses(l.rect("lane_band")), "軌道帶要在軌道底圖內")


func test_judge_circle_inside_lane_band() -> void:
	var l := Layout.load_default()
	assert_true(l.rect("lane_band").has_point(l.point("judge_circle")), "判定點要落在軌道帶上")


func test_missing_key_returns_zero() -> void:
	var l := Layout.load_default()
	assert_false(l.has("nope"))
	assert_eq(l.rect("nope"), Rect2())
	assert_eq(l.point("nope"), Vector2.ZERO)
	assert_eq(l.number("nope"), 0.0)


# ---- contain 版面 ----

func test_contain_s22() -> void:
	# 2340×1080：照高度等比 → 1:1，置中，左右各 210 黑邊
	var l := Layout.load_default()
	var t := l.transform_for(Vector2(2340, 1080))
	assert_almost_eq(l.scale_for(Vector2(2340, 1080)), 1.0, 1e-6)
	assert_almost_eq(t * Vector2(0, 0), Vector2(210, 0), Vector2(1e-3, 1e-3))
	assert_almost_eq(t * Vector2(1920, 1080), Vector2(2130, 1080), Vector2(1e-3, 1e-3))


func test_contain_16_9() -> void:
	var t := Layout.load_default().transform_for(Vector2(1920, 1080))
	assert_almost_eq(t * Vector2(0, 0), Vector2.ZERO, Vector2(1e-3, 1e-3))
	assert_almost_eq(t * Vector2(1920, 1080), Vector2(1920, 1080), Vector2(1e-3, 1e-3))


func test_contain_portrait() -> void:
	# 誤轉成直向：照寬度縮（0.5625），上下置中
	var l := Layout.load_default()
	assert_almost_eq(l.scale_for(Vector2(1080, 2340)), 0.5625, 1e-6)
	var t := l.transform_for(Vector2(1080, 2340))
	assert_almost_eq(t * Vector2(0, 0), Vector2(0, 866.25), Vector2(1e-3, 1e-3))


func test_zero_viewport() -> void:
	# 任一邊 ≤0 回 1.0；矩陣要可逆（PlayHud 用 affine_inverse 把觸控換回基準座標）
	var l := Layout.load_default()
	for vp: Vector2 in [Vector2(0, 0), Vector2(100, 0)]:
		assert_almost_eq(l.scale_for(vp), 1.0, 1e-6, str(vp))
		assert_ne(l.transform_for(vp).determinant(), 0.0, "可逆 %s" % vp)


func test_drum_pad_physical_size_locked() -> void:
	# 反目標：鼓面的實體尺寸與位置不可因版面改變而變。改版前（寬度縮放 1.21875、crop_top 110、
	# drum_pad [500,620,920,920]）在 S22+ 上是圓心 (1170,1182)px、直徑 1121px。
	var l := Layout.load_default()
	var t := l.transform_for(Vector2(2340, 1080))
	var screen := t * l.rect("drum_pad")
	assert_almost_eq(screen.get_center().x, 1170.0, 0.5, "圓心 x")
	assert_almost_eq(screen.get_center().y, 1182.0, 0.5, "圓心 y")
	assert_almost_eq(screen.size.x, 1121.0, 0.5, "直徑")
	assert_almost_eq(screen.size.y, 1121.0, 0.5, "正圓")


func test_margins_s22() -> void:
	var l := Layout.load_default()
	assert_eq(l.margins_for(Vector2(2340, 1080)), Vector2(210, 0))
	assert_eq(l.margins_for(Vector2(1920, 1080)), Vector2.ZERO)


func test_drum_zone_covers_the_side_bars() -> void:
	# 黑邊也是鼓面觸控區（沒有按鈕的地方一律是咔）
	var l := Layout.load_default()
	var m: Vector2 = l.margins_for(Vector2(2340, 1080))
	assert_true(l.rect("drum_zone").encloses(Rect2(-m, l.base() + m * 2.0)))
	var pad := l.rect("drum_pad")
	assert_almost_eq(pad.get_center().x, l.base().x * 0.5, 1e-6, "鼓面左右置中")
	assert_gt(pad.position.y, l.rect("lane").end.y, "鼓不能壓到軌道")
