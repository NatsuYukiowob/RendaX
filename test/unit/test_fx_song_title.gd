extends GutTest

# 曲名（FxSongTitle）：演奏畫面右上、白字黑邊、靠右。期望值是這裡自己的一份，不讀元件的常數。
# 皮膚字型不進 repo：字型用 Godot 內建的 ThemeDB.fallback_font（只有拉丁字，所以曲名用 ASCII）的複本，
# 每條測試一份新的（字形快取是字型物件自己的）。

const FONT := "Font/Default.otf"
## 字級、描邊（Godot 的 outline_size）、字距、右緣（字串 advance 的終點）與基線
const SIZE := 53
const OUTLINE := 24
const SPACING := -3
const RIGHT := 1865.0
const BASELINE := 86.0
## 長曲名：字串寬超過這個就橫向壓到這個寬（未確認）
const MAX_WIDTH := 960.0
const TITLE := "Test Song"


func _font() -> FontFile:
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	return f


func _ctx(title: String, with_font := true) -> FxContext:
	var skin := FakeSkin.new({})
	if with_font:
		skin.fonts[FONT] = _font()
	var c := FxContext.new()
	c.skin = skin
	c.layout = Layout.load_default()
	c.song_title = title
	return c


func _setup(title: String, with_font := true) -> FxSongTitle:
	var fx := FxSongTitle.new()
	fx.setup(_ctx(title, with_font))
	return fx


func _palt(f: FontVariation) -> int:
	var feats := f.opentype_features
	var tag := TextServerManager.get_primary_interface().name_to_tag("palt")
	return int(feats.get("palt", feats.get(tag, 0)))


## 這一筆畫出來的寬（字串 advance；字距只加在字與字之間）
func _width(it: Dictionary) -> float:
	return (it["font"] as Font).get_string_size(it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, it["size"]).x


func test_layer_is_song_info() -> void:
	assert_eq(FxSongTitle.new().layer(), EnsoView.Layer.SONG_INFO)


func test_title_item() -> void:
	var fx := _setup(TITLE)
	var items := fx.draw_list(FxClock.make(null, 0.0, 1.0))
	assert_eq(items.size(), 1, "一筆文字")
	var it: Dictionary = items[0]
	assert_eq(it["text"], TITLE)
	assert_eq(it["size"], SIZE)
	assert_eq(it["color"], Color.WHITE, "白字")
	assert_eq(it["outline"], OUTLINE)
	assert_eq(it["outline_color"], Color.BLACK, "黑邊")
	assert_true(it["font"] is FontVariation, "字型是皮膚字型的變體（palt、字距）")
	var f: FontVariation = it["font"]
	assert_same(f.base_font, fx.ctx.skin.font(FONT), "底下是皮膚的 Default.otf")
	assert_eq(_palt(f), 1, "OpenType palt（假名用比例寬）")
	assert_eq(f.spacing_glyph, SPACING)
	var pos: Vector2 = it["pos"]
	assert_almost_eq(pos.x + _width(it), RIGHT, 0.01, "靠右：字串終點在右緣")
	assert_eq(pos.y, BASELINE, "基線")
	assert_false(it.has("scale_x"), "短曲名不壓")


func test_list_is_static() -> void:
	# 曲名不動：時鐘、練習速度、Go-Go、事件、reset() 都不改清單
	var fx := _setup(TITLE)
	var first := fx.draw_list(FxClock.make(null, 0.0, 1.0))
	fx.on_event({"type": &"hit", "t": 1.0, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null})
	fx.on_event({"type": &"gogo", "t": 1.0, "on": true})
	for clock: FxClock in [FxClock.make(null, -2.0, 1.0), FxClock.make(null, 50.0, 0.5), FxClock.make(null, 120.0, 1.5)]:
		assert_eq(fx.draw_list(clock), first)
	fx.reset()
	assert_eq(fx.draw_list(FxClock.make(null, 3.0, 1.0)), first, "reset() 之後一樣")


func test_empty_title_draws_nothing() -> void:
	for t: String in ["", "   "]:
		var fx := _setup(t)
		assert_eq(fx.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary], "曲名「%s」：不畫" % t)
		assert_false((fx.ctx.skin as FakeSkin).asked.has(FONT), "沒有曲名：連字型都不要")


func test_title_is_trimmed() -> void:
	# 前後空白不算寬（不然靠右會被尾巴的空白往左推）
	var items := _setup("  " + TITLE + " ").draw_list(FxClock.make(null, 0.0, 1.0))
	assert_eq(items[0]["text"], TITLE)


func test_missing_font_draws_nothing() -> void:
	# 皮膚缺字型：不噴錯、不畫（EnsoView._paint 對讀不到的字型也是略過，但清單本身就要是空的）
	var fx := _setup(TITLE, false)
	assert_eq(fx.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary])
	assert_engine_error_count(0)


func test_no_skin_or_layout_draws_nothing() -> void:
	var c := _ctx(TITLE)
	c.layout = null
	var fx := FxSongTitle.new()
	fx.setup(c)
	assert_eq(fx.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary], "沒有 layout")
	c = _ctx(TITLE)
	c.skin = null
	fx = FxSongTitle.new()
	fx.setup(c)
	assert_eq(fx.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary], "沒有皮膚")
	assert_engine_error_count(0)


func test_long_title_is_squeezed_to_max_width() -> void:
	# 長曲名（未確認）：橫向壓到 MAX_WIDTH，右緣與基線不動
	var long := TITLE
	while true:
		var probe := _setup(long).draw_list(FxClock.make(null, 0.0, 1.0))
		if _width(probe[0]) > MAX_WIDTH * 1.5:
			break
		long += " " + TITLE
	var it: Dictionary = _setup(long).draw_list(FxClock.make(null, 0.0, 1.0))[0]
	var w := _width(it)
	assert_true(it.has("scale_x"), "超寬要壓")
	assert_almost_eq(float(it["scale_x"]), MAX_WIDTH / w, 1e-6)
	assert_eq(it["pivot"], Vector2(RIGHT, BASELINE), "以右緣、基線為軸壓")
	assert_almost_eq((it["pos"] as Vector2).x + w, RIGHT, 0.01, "壓之前也是靠右")
	# 剛好在上限內的不壓
	var short := _setup(TITLE).draw_list(FxClock.make(null, 0.0, 1.0))[0]
	assert_lt(_width(short), MAX_WIDTH)
	assert_false(short.has("scale_x"))


func test_setup_again_replaces_title() -> void:
	# 下一首（重新 setup）：換成新的曲名；舊的不留
	var fx := _setup(TITLE)
	var c := _ctx("Another Song")
	fx.setup(c)
	var items := fx.draw_list(FxClock.make(null, 0.0, 1.0))
	assert_eq(items.size(), 1)
	assert_eq(items[0]["text"], "Another Song")
	c.song_title = ""
	fx.setup(c)
	assert_eq(fx.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary], "下一首沒有曲名：不畫")
