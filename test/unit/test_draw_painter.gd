extends GutTest

# DrawPainter：照繪製清單（FxComponent 檔頭的格式）畫到 ci 上。用記錄呼叫的假 canvas item，不比對像素。
# 期望值自己推（base 變換、src／dst／mod 照項目），不 import 被測檔的常數。

# 不是 16:9：基準變換有平移與縮放，漏掉 base 的實作才會被抓到
const VIEWPORT := Vector2(2340, 1080)


## 代替 CanvasItem：把 paint 對它的呼叫依序記成 [名稱, 參數…]
class DrawSpy extends RefCounted:
	var calls: Array = []

	func draw_set_transform_matrix(m: Transform2D) -> void:
		calls.append(["xf", m])

	func draw_texture_rect_region(tex, rect, src, mod) -> void:
		calls.append(["region", tex, rect, src, mod])

	func draw_texture_rect(tex, rect, tile, mod) -> void:
		calls.append(["rect_tex", tex, rect, tile, mod])

	func draw_string_outline(font, pos, text, _align, _width, _size, outline, _color) -> void:
		calls.append(["outline", font, pos, text, outline])

	func draw_string(font, pos, text, _align, _width, _size, _color) -> void:
		calls.append(["string", font, pos, text])

	func draw_rect(rect, color) -> void:
		calls.append(["fill", rect, color])

	func draw_colored_polygon(points, color) -> void:
		calls.append(["poly", points, color])

	func names() -> Array:
		return calls.map(func(c: Array) -> String: return c[0])


func _painter(skin: SkinLoader = null) -> DrawPainter:
	var p := DrawPainter.new()
	p.skin = skin if skin != null else FakeSkin.new({"a.png": Vector2i(4, 4)})
	p.layout = Layout.load_default()
	return p


func _paint(p: DrawPainter, items: Array) -> DrawSpy:
	var spy := DrawSpy.new()
	p.paint(spy, items, VIEWPORT)
	return spy


func _base(p: DrawPainter) -> Transform2D:
	return p.layout.transform_for(VIEWPORT)


# ---- 貼圖 ----

func test_texture_with_src_draws_one_region_with_item_args() -> void:
	var p := _painter()
	var dst := Rect2(10, 20, 30, 40)
	var src := Rect2(1, 2, 3, 4)
	var mod := Color(0.2, 0.4, 0.6, 0.8)
	var spy := _paint(p, [{"tex": "a.png", "dst": dst, "src": src, "mod": mod}])
	assert_eq(spy.names(), ["xf", "region"], "基準變換 → 一次 draw_texture_rect_region")
	if spy.calls.size() != 2:
		return
	assert_same(spy.calls[1][1], p.skin.texture("a.png"))
	assert_eq(spy.calls[1][2], dst)
	assert_eq(spy.calls[1][3], src)
	assert_eq(spy.calls[1][4], mod)


func test_texture_without_src_draws_texture_rect() -> void:
	var p := _painter()
	var dst := Rect2(5, 6, 7, 8)
	var spy := _paint(p, [{"tex": "a.png", "dst": dst}])
	assert_eq(spy.names(), ["xf", "rect_tex"])
	if spy.calls.size() != 2:
		return
	assert_eq(spy.calls[1][2], dst)
	assert_eq(spy.calls[1][3], false, "不平鋪")
	assert_eq(spy.calls[1][4], Color.WHITE, "沒給 mod ＝ 白")


func test_rotation_sets_transform_before_and_restores_after() -> void:
	var p := _painter()
	var base := _base(p)
	var dst := Rect2(100, 100, 40, 20)
	var spy := _paint(p, [{"tex": "a.png", "dst": dst, "rot": 0.5}])
	assert_eq(spy.names(), ["xf", "xf", "rect_tex", "xf"], "基準 → 旋轉 → 畫 → 復原")
	if spy.calls.size() != 4:
		return
	var pivot := dst.get_center()
	var want := base * Transform2D(0.5, pivot) * Transform2D(0.0, -pivot)
	assert_eq(spy.calls[1][1], want, "預設以 dst 中心為軸")
	assert_eq(spy.calls[3][1], base, "復原成基準變換")


func test_rotation_with_pivot_rotates_around_the_given_point() -> void:
	var p := _painter()
	var base := _base(p)
	var dst := Rect2(100, 100, 40, 20)
	var pivot := Vector2(7, 9)  # 故意不在 dst 中心
	var spy := _paint(p, [{"tex": "a.png", "dst": dst, "rot": 0.5, "pivot": pivot}])
	assert_eq(spy.names(), ["xf", "xf", "rect_tex", "xf"])
	if spy.calls.size() != 4:
		return
	assert_eq(spy.calls[1][1], base * Transform2D(0.5, pivot) * Transform2D(0.0, -pivot), "軸用項目給的 pivot、不是 dst 中心")
	assert_eq(spy.calls[3][1], base)


func test_tile_repeats_at_native_size_and_clips_the_edges() -> void:
	# a.png 是 4×4；dst 10×6 → 3 欄×2 列，最右一欄寬 2、最下一列高 2，每塊的 src 從 (0,0) 取同樣大小（不拉伸）
	var p := _painter()
	var spy := _paint(p, [{"tex": "a.png", "dst": Rect2(10, 20, 10, 6), "tile": true, "mod": Color.RED}])
	assert_eq(spy.names(), ["xf", "region", "region", "region", "region", "region", "region"])
	if spy.calls.size() != 7:
		return
	var want := [
		[Rect2(10, 20, 4, 4), Rect2(0, 0, 4, 4)], [Rect2(14, 20, 4, 4), Rect2(0, 0, 4, 4)], [Rect2(18, 20, 2, 4), Rect2(0, 0, 2, 4)],
		[Rect2(10, 24, 4, 2), Rect2(0, 0, 4, 2)], [Rect2(14, 24, 4, 2), Rect2(0, 0, 4, 2)], [Rect2(18, 24, 2, 2), Rect2(0, 0, 2, 2)],
	]
	for i in 6:
		assert_eq(spy.calls[i + 1][2], want[i][0], "第 %d 塊的位置與大小" % i)
		assert_eq(spy.calls[i + 1][3], want[i][1], "第 %d 塊的 src" % i)
		assert_eq(spy.calls[i + 1][4], Color.RED, "mod 每塊都帶")


func test_rotation_zero_sets_no_extra_transform() -> void:
	var spy := _paint(_painter(), [{"tex": "a.png", "dst": Rect2(0, 0, 4, 4), "rot": 0.0}])
	assert_eq(spy.names(), ["xf", "rect_tex"])


func test_missing_texture_draws_nothing_but_base() -> void:
	var spy := _paint(_painter(), [{"tex": "missing.png", "dst": Rect2(0, 0, 4, 4)}])
	assert_eq(spy.names(), ["xf"])


func test_rect_item_draws_fill() -> void:
	var spy := _paint(_painter(), [{"rect": Rect2(1, 2, 3, 4), "color": Color.RED}])
	assert_eq(spy.names(), ["xf", "fill"])
	if spy.calls.size() == 2:
		assert_eq(spy.calls[1][1], Rect2(1, 2, 3, 4))
		assert_eq(spy.calls[1][2], Color.RED)


func test_poly_item_draws_coloured_polygon() -> void:
	var pts := PackedVector2Array([Vector2(1, 2), Vector2(30, 2), Vector2(15, 20)])
	var spy := _paint(_painter(), [{"poly": pts, "color": Color.CYAN}])
	assert_eq(spy.names(), ["xf", "poly"])
	if spy.calls.size() == 2:
		assert_eq(spy.calls[1][1], pts)
		assert_eq(spy.calls[1][2], Color.CYAN)


func test_no_skin_paints_nothing() -> void:
	var p := DrawPainter.new()
	p.layout = Layout.load_default()
	assert_eq(_paint(p, [{"rect": Rect2(), "color": Color.RED}]).calls.size(), 0)


# ---- 文字 ----

func test_text_with_outline_draws_outline_then_fill() -> void:
	var fv := FontVariation.new()
	var spy := _paint(_painter(), [{"text": "n", "font": fv, "size": 20, "pos": Vector2(5, 6), "outline": 3}])
	assert_eq(spy.names(), ["xf", "outline", "string"], "先描邊再填色")
	if spy.calls.size() == 3:
		assert_eq(spy.calls[1][4], 3)


func test_text_without_outline_draws_fill_only() -> void:
	var fv := FontVariation.new()
	var spy := _paint(_painter(), [{"text": "n", "font": fv, "size": 20, "pos": Vector2(5, 6)}])
	assert_eq(spy.names(), ["xf", "string"])


func test_text_scale_x_matrix_equals_text_transform() -> void:
	var p := _painter()
	var base := _base(p)
	var it := {"text": "long", "font": FontVariation.new(), "size": 53, "pos": Vector2(0, 0), "scale_x": 0.5, "pivot": Vector2(100, 0)}
	var spy := _paint(p, [it])
	assert_eq(spy.names(), ["xf", "xf", "string", "xf"], "基準 → 壓縮 → 畫 → 復原")
	if spy.calls.size() != 4:
		return
	assert_eq(spy.calls[1][1], base * DrawPainter.text_transform(it))
	assert_eq(spy.calls[3][1], base)
	# 期望值自己推：以 (100,0) 為軸 x 縮一半 → 軸上的點不動、左邊 100 變 50
	assert_eq(DrawPainter.text_transform(it) * Vector2(100, 0), Vector2(100, 0))
	assert_eq(DrawPainter.text_transform(it) * Vector2(0, 0), Vector2(50, 0))


func test_text_with_missing_font_draws_nothing_but_base() -> void:
	var spy := _paint(_painter(), [{"text": "n", "font": "no-such.ttf", "pos": Vector2(5, 6), "outline": 3}])
	assert_eq(spy.names(), ["xf"], "皮膚找不到字型：不畫字（也不描邊）")


func test_text_font_path_is_looked_up_in_the_skin() -> void:
	var skin := FakeSkin.new({})
	var ff := FontFile.new()
	skin.fonts["f.ttf"] = ff
	var spy := _paint(_painter(skin), [{"text": "n", "font": "f.ttf", "pos": Vector2(5, 6)}])
	assert_eq(spy.names(), ["xf", "string"])
	if spy.calls.size() == 2:
		assert_same(spy.calls[1][1], ff, "字型路徑交給皮膚解析")


func test_text_transform_identity_without_scale_x() -> void:
	assert_eq(DrawPainter.text_transform({"text": "a"}), Transform2D.IDENTITY)
	assert_eq(DrawPainter.text_transform({"text": "a", "scale_x": 1.0}), Transform2D.IDENTITY)


# ---- 切段 ----

func test_blend_runs_groups_consecutive_same_blend() -> void:
	var items: Array[Dictionary] = [{"tex": "a"}, {"tex": "b", "blend": "add"}, {"tex": "c", "blend": "add"}, {"tex": "d"}]
	var runs := DrawPainter.blend_runs(items)
	assert_eq(runs.size(), 3, "[\"\", add, add, \"\"] → 3 段")
	if runs.size() == 3:
		assert_eq(runs.map(func(r: Dictionary) -> String: return r["blend"]), ["", "add", ""])
		assert_eq((runs[1]["items"] as Array).size(), 2)


func test_blend_runs_splits_by_fx() -> void:
	var items: Array[Dictionary] = [{"tex": "a", "fx": "x"}, {"tex": "b", "fx": "y"}, {"tex": "c", "fx": "y"}]
	var runs := DrawPainter.blend_runs(items)
	assert_eq(runs.size(), 2, "同 blend 不同 fx → 分段")
	assert_eq(DrawPainter.blend_runs([] as Array[Dictionary]).size(), 0)


# ---- 材質 ----

func test_material_for_unknown_blend_reports_once_and_returns_plain() -> void:
	var p := _painter()
	assert_null(p.material_for("screen", ""), "照一般混色畫")
	assert_push_error_count(1)
	assert_null(p.material_for("screen", ""))
	assert_push_error_count(1, "連叫兩次只報一次")


func test_material_for_known_blends() -> void:
	var p := _painter()
	assert_null(p.material_for("", ""))
	var add := p.material_for("add", "") as CanvasItemMaterial
	assert_not_null(add)
	if add != null:
		assert_eq(add.blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)
	var mul := p.material_for("mul", "") as CanvasItemMaterial
	assert_not_null(mul)
	if mul != null:
		assert_eq(mul.blend_mode, CanvasItemMaterial.BLEND_MODE_MUL)
	assert_same(p.material_for("add", ""), add, "同一個材質重複使用")
	assert_push_error_count(0)


func test_material_for_unknown_fx_reports_once() -> void:
	var p := _painter()
	assert_null(p.material_for("", "no-such-fx"))
	assert_null(p.material_for("", "no-such-fx"))
	assert_push_error_count(1, "不認得的 fx 只報一次")


func test_material_for_fx_with_blend_warns_once_and_uses_shader() -> void:
	var p := _painter()
	var m := p.material_for("add", FxWhite.FX)
	assert_true(m is ShaderMaterial, "fx 優先、blend 被忽略")
	p.material_for("add", FxWhite.FX)
	assert_push_warning_count(1, "fx 與 blend 並用只警告一次")


# ---- check_mul：裁過透明邊的包貼圖用乘算會報（只報一次）----

func _trimmed(margin: Rect2) -> Dictionary:
	var at := AtlasTexture.new()
	at.atlas = ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	at.region = Rect2(0, 0, 4, 4)
	at.margin = margin
	return {"tex": at, "dst": Rect2(0, 0, 4, 4), "blend": "mul"}


func test_check_mul_reports_trimmed_atlas_texture_once() -> void:
	var p := _painter()
	p.check_mul([_trimmed(Rect2(1, 1, 2, 2))])
	assert_push_error_count(1)
	p.check_mul([_trimmed(Rect2(1, 1, 2, 2))])
	assert_push_error_count(1, "第二次不再報")


func test_check_mul_ignores_untrimmed_and_plain_textures() -> void:
	var p := _painter()
	p.check_mul([_trimmed(Rect2()), {"tex": "a.png", "dst": Rect2(0, 0, 4, 4)}, {"rect": Rect2(0, 0, 1, 1), "color": Color.RED}])
	assert_push_error_count(0)


# ---- DrawSurface：一整幀的清單切段、配到子節點 ----

func _surface() -> DrawSurface:
	var s := DrawSurface.new()
	add_child_autofree(s)
	s.setup(FakeSkin.new({"a.png": Vector2i(4, 4)}))
	return s


func _live_items(s: DrawSurface) -> Array:
	return s.get_children().map(func(n: Node) -> int: return (s._node_items[n] as Array).size())


func test_surface_setup_without_layout_uses_the_default_layout() -> void:
	var s := _surface()  # _surface() 的 setup() 沒給 layout
	assert_not_null(s._painter.layout, "省略 layout＝Layout.load_default()，不能留 null（painter 看到 null 會什麼都不畫）")
	assert_eq(s._painter.layout.values, Layout.load_default().values, "內容與預設相同")


func test_surface_show_list_makes_one_node_per_run_in_order() -> void:
	var s := _surface()
	var items: Array[Dictionary] = [{"tex": "a.png", "dst": Rect2(0, 0, 4, 4)}, {"tex": "a.png", "dst": Rect2(0, 0, 4, 4), "blend": "add"},
			{"tex": "a.png", "dst": Rect2(0, 0, 4, 4), "blend": "add"}]
	s.show_list(items)
	assert_eq(s.get_child_count(), 2)
	assert_eq(_live_items(s), [1, 2])
	assert_null((s.get_child(0) as Node2D).material)
	assert_true((s.get_child(1) as Node2D).material is CanvasItemMaterial)
	assert_eq(s.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_surface_fewer_runs_next_frame_blanks_extra_nodes() -> void:
	var s := _surface()
	var two: Array[Dictionary] = [{"tex": "a.png", "dst": Rect2(0, 0, 4, 4)}, {"tex": "a.png", "dst": Rect2(0, 0, 4, 4), "blend": "add"}]
	s.show_list(two)
	var one: Array[Dictionary] = [{"tex": "a.png", "dst": Rect2(0, 0, 4, 4)}]
	s.show_list(one)
	assert_eq(s.get_child_count(), 2, "節點只增不減")
	assert_eq(_live_items(s), [1, 0], "多的節點畫成空的，不凍在上一幀")
