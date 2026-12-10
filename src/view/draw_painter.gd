class_name DrawPainter
extends RefCounted
## 照繪製清單畫（清單格式見 FxComponent 檔頭）。EnsoView（演奏畫面）與 DrawSurface（成績畫面、讀取卡）共用：
## 從 EnsoView 原封搬來，畫法不改一個像素。
## ci 故意不標 CanvasItem：測試要塞記錄呼叫的假物件（原生方法覆寫不了）。

var skin: SkinLoader
var layout: Layout

var _materials := {}  # blend → CanvasItemMaterial（一般混色是 null）
var _fx_materials := {}  # fx → ShaderMaterial（第一次用到才建）
var _reported := {}  # 已經報過的 blend／fx 字串（每個只報一次）


func _init() -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_materials = {"": null, "add": add, "mul": mul}


## 把清單依順序切成連續同混色、同 fx 的段 [{"blend": ""｜"add"｜"mul", "fx": ""｜CharaTint.FX｜…, "items": Array}]（一般混色、不套 shader 是 ""）
static func blend_runs(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		var b: String = it.get("blend", "")
		var f: String = it.get("fx", "")
		if out.is_empty() or out[-1]["blend"] != b or out[-1]["fx"] != f:
			out.append({"blend": b, "fx": f, "items": []})
		(out[-1]["items"] as Array).append(it)
	return out


## 文字項目的局部變形：有 "scale_x" 就以 "pivot"（可省＝pos）為軸橫向縮放（長曲名），否則不變形
static func text_transform(it: Dictionary) -> Transform2D:
	var sx := float(it.get("scale_x", 1.0))
	if sx == 1.0:
		return Transform2D.IDENTITY
	var pivot: Vector2 = it.get("pivot", it.get("pos", Vector2.ZERO))
	return Transform2D(0.0, Vector2(sx, 1.0), 0.0, pivot) * Transform2D(0.0, -pivot)


## 這一段（blend, fx）要掛的材質。不認得的 blend／fx 與 fx 和 blend 並用：照一般混色（或 shader）畫，各報一次
func material_for(blend: String, fx: String) -> Material:
	if not _materials.has(blend) and not _reported.has(blend):
		# 拼錯的混色（例如 "screen"）照一般混色畫，但要報一次，不然看起來只是「顏色怪怪的」
		_reported[blend] = true
		push_error("DrawPainter：不認得的 blend \"%s\"（只有 add／mul），先照一般混色畫" % blend)
	if not fx.is_empty() and not blend.is_empty() and not _reported.has("fx+blend:" + fx):
		# 套 shader 的段一律一般混色：blend 會被忽略（行為不變）。報一次，不然看起來只是「加算沒生效」
		_reported["fx+blend:" + fx] = true
		push_warning("DrawPainter：清單項目同時帶 fx \"%s\" 與 blend \"%s\"：fx 與 blend 不可並用，blend 被忽略" % [fx, blend])
	return _materials.get(blend) if fx.is_empty() else _fx_material(fx)


## "fx" → 材質（第一次用到才建）。不認得的 fx 報一次、照一般混色畫（null）
func _fx_material(fx: String) -> Material:
	if not _fx_materials.has(fx):
		if fx == CharaTint.FX:
			_fx_materials[fx] = CharaTint.material()
		elif fx == FxWhite.FX:
			_fx_materials[fx] = FxWhite.material()
		else:
			if not _reported.has("fx:" + fx):
				_reported["fx:" + fx] = true
				push_error("DrawPainter：不認得的 fx \"%s\"（只有 %s／%s），先照一般混色畫" % [fx, CharaTint.FX, FxWhite.FX])
			return null
	return _fx_materials[fx]


## 照清單畫到 ci 上。viewport_size：視窗大小（Layout.transform_for 等比縮放置中用）
func paint(ci, items: Array, viewport_size: Vector2) -> void:
	if skin == null or layout == null:
		return
	var base := layout.transform_for(viewport_size)
	ci.draw_set_transform_matrix(base)
	for it: Dictionary in items:
		if it.has("tex"):
			_paint_texture(ci, it, base)
		elif it.has("rect"):
			ci.draw_rect(it["rect"], it["color"])
		elif it.has("poly"):
			ci.draw_colored_polygon(it["poly"], it["color"])
		elif it.has("text"):
			_paint_text(ci, it, base)


## 繪製清單項目的 "tex" → 貼圖：Texture2D 直接用（不問皮膚），否則當皮膚相對路徑
func texture_of(it: Dictionary) -> Texture2D:
	return it["tex"] if it["tex"] is Texture2D else skin.texture(it["tex"])


## 文字項目的 "font" → 字型：Font 直接用（不問皮膚；例：FxSongTitle 的 FontVariation），否則當皮膚相對路徑
func font_of(it: Dictionary) -> Font:
	return it["font"] if it["font"] is Font else skin.font(it["font"])


## 包裡的貼圖裁掉了透明邊（帶 margin 的 AtlasTexture）：用 "mul" 混色時裁掉的那一圈不參與乘算，畫得跟 PNG 不同。照畫、報一次（測試用的皮膚沒有乘算物件）
func check_mul(items: Array) -> void:
	for it: Dictionary in items:
		if not it.has("tex"):
			continue
		var t := texture_of(it)
		if t is AtlasTexture and (t as AtlasTexture).margin != Rect2() and not _reported.has("mul-trimmed"):
			_reported["mul-trimmed"] = true
			push_error("DrawPainter：\"mul\" 混色畫到裁過的包貼圖（%s），裁掉的透明邊不參與乘算、跟 PNG 路徑不同" % str(it["tex"]))


func _paint_text(ci, it: Dictionary, base: Transform2D) -> void:
	var font := font_of(it)
	if font == null:
		return
	var local := text_transform(it)
	if local != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(base * local)
	if int(it.get("outline", 0)) > 0:
		ci.draw_string_outline(font, it["pos"], it["text"], it.get("align", HORIZONTAL_ALIGNMENT_LEFT),
				it.get("width", -1.0), it.get("size", 16), int(it["outline"]), it.get("outline_color", Color.BLACK))
	ci.draw_string(font, it["pos"], it["text"], it.get("align", HORIZONTAL_ALIGNMENT_LEFT),
			it.get("width", -1.0), it.get("size", 16), it.get("color", Color.WHITE))
	if local != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(base)


func _paint_texture(ci, it: Dictionary, base: Transform2D) -> void:
	# "tex" 通常是皮膚的相對路徑；角色動作（CharaMotion，不在皮膚快取裡）直接放 Texture2D
	var tex := texture_of(it)
	if tex == null:
		return
	var dst: Rect2 = it["dst"]
	var mod: Color = it.get("mod", Color.WHITE)
	var rot := float(it.get("rot", 0.0))
	if rot != 0.0:
		var pivot: Vector2 = it.get("pivot", dst.get_center())
		ci.draw_set_transform_matrix(base * Transform2D(rot, pivot) * Transform2D(0.0, -pivot))
	if it.get("tile", false):
		_paint_tile(ci, tex, dst, mod)
	elif it.has("src"):
		ci.draw_texture_rect_region(tex, dst, it["src"], mod)
	else:
		ci.draw_texture_rect(tex, dst, false, mod)
	if rot != 0.0:
		ci.draw_set_transform_matrix(base)


## 以素材原尺寸鋪滿 dest（超出的裁掉）。皮膚的 tile 素材不能拉伸（見 FxBackground）
func _paint_tile(ci, tex: Texture2D, dest: Rect2, mod: Color) -> void:
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw <= 0.0 or th <= 0.0 or dest.size.x <= 0.0 or dest.size.y <= 0.0:
		return
	var rows := int(ceilf(dest.size.y / th))
	var cols := int(ceilf(dest.size.x / tw))
	for r in rows:
		for c in cols:
			var at := dest.position + Vector2(c * tw, r * th)
			var w := minf(tw, dest.end.x - at.x)
			var h := minf(th, dest.end.y - at.y)
			if w > 0.0 and h > 0.0:
				ci.draw_texture_rect_region(tex, Rect2(at, Vector2(w, h)), Rect2(0, 0, w, h), mod)
