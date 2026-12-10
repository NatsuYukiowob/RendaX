extends GutTest

# 讀取卡（LoadCard）：停住的樣子、退場逐幀表、曲名與副標、素材齊不齊、退場時鐘。
# 數字在這裡自己抄一份，不讀被測檔的常數。e＝退場開始後的 60fps 幀數。
# 皮膚字型不進 repo：字型用 Godot 內建的 ThemeDB.fallback_font 的複本（只有拉丁字，所以曲名用 ASCII）。

const DIR := "Image/03.SongLoading/"
const BG := DIR + "Background.png"
const FADE := DIR + "Background_Fade.png"
const LIGHT := DIR + "Background_Light.png"
const LIGHT_HINT := DIR + "Background_Light..png"
const CHARA := DIR + "Chara.png"
const PLATE := DIR + "Plate.png"
const FONT := "Font/Default.otf"
## 曲名／副標：置中 x＝960、基線 y 417／491
const CENTER_X := 960.0
const TITLE_BASE := 417.0
const SUB_BASE := 491.0
## 長曲名的寬度上限（板子帶體約 1440）
const MAX_W := 1440.0


func _font() -> FontFile:
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	return f


func _skin(skip := "") -> FakeSkin:
	var sizes := {}
	for rel in [BG, FADE, LIGHT, CHARA, PLATE]:
		if rel != skip:
			sizes[rel] = Vector2i(4, 4)
	var s := FakeSkin.new(sizes)
	s.fonts[FONT] = _font()
	return s


func _texs(items: Array[Dictionary]) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it.has("tex")).map(
		func(it: Dictionary) -> String: return it["tex"])


func _of(items: Array[Dictionary], tex: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.get("tex", "") == tex:
			out.append(it)
	return out


func _texts(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("text"):
			out.append(it)
	return out


func _alpha(it: Dictionary) -> float:
	return (it.get("mod", Color.WHITE) as Color).a


func _width(it: Dictionary) -> float:
	return (it["font"] as Font).get_string_size(it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, it["size"]).x


func _palt(f: FontVariation) -> int:
	var feats := f.opentype_features
	var tag := TextServerManager.get_primary_interface().name_to_tag("palt")
	return int(feats.get("palt", feats.get(tag, 0)))


# ---- clean_subtitle ----

func test_clean_subtitle() -> void:
	assert_eq(LoadCard.clean_subtitle("--demo+artist"), "demo+artist")
	assert_eq(LoadCard.clean_subtitle("++x"), "x")
	assert_eq(LoadCard.clean_subtitle("a--b"), "a--b")
	assert_eq(LoadCard.clean_subtitle(""), "")


# ---- 停住的樣子 ----

func test_hold_list_order_and_places() -> void:
	var t: Array[Dictionary] = [{"text": "T", "font": _font(), "size": 10, "pos": Vector2(1, 2), "color": Color.WHITE}]
	var items := LoadCard.hold_list(t)
	assert_eq(_texs(items), [BG, LIGHT, PLATE, CHARA], "Background → Light → Plate → Chara")
	assert_eq(items.size(), 5, "四張圖＋一筆字")
	assert_eq(items[4], t[0], "字畫在最上面、原封不動")
	assert_eq((items[0]["dst"] as Rect2).position, Vector2.ZERO)
	assert_eq((items[1]["dst"] as Rect2).position, Vector2.ZERO)
	assert_almost_eq(_alpha(items[1]), 1.0, 1e-6, "光層停住時不透明")
	assert_eq(items[2]["dst"], Rect2(160, 265, 1600, 270), "板子左上 (160,265)、1:1")
	assert_eq((items[3]["dst"] as Rect2).position, Vector2.ZERO)
	assert_false(_texs(items).has(LIGHT_HINT), "不是有提示文字的 Background_Light..png")
	assert_false(_texs(items).has(FADE), "停住時不畫簾幕")


# ---- 退場 ----

func test_exit_e1() -> void:
	var items := LoadCard.exit_list(1.0)
	assert_eq(_texts(items), [] as Array[Dictionary], "e ≥ 0 不畫字")
	assert_eq(_of(items, LIGHT).size(), 1)
	assert_almost_eq(_alpha(_of(items, LIGHT)[0]), 1.0, 1e-6)
	var p: Rect2 = _of(items, PLATE)[0]["dst"]
	assert_almost_eq(p.size.x, 1600.0, 1e-3)
	assert_almost_eq(p.size.y, 270.0 * 0.99, 1e-3)
	assert_almost_eq(p.get_center().x, 960.0, 1e-3)
	assert_almost_eq(p.get_center().y, 400.0, 1e-3)


func test_exit_e5() -> void:
	var items := LoadCard.exit_list(5.0)
	assert_almost_eq(_alpha(_of(items, LIGHT)[0]), 0.5, 0.03, "1164 幀讀數 0.505 ÷ 0.955")
	# ±0.03 分不出「÷0.955」（0.5288）與「不換算」（0.505），再用緊的容許量釘一次
	assert_almost_eq(_alpha(_of(items, LIGHT)[0]), 0.505 / 0.955, 1e-4, "0.5288，不是 0.505")
	var pl := _of(items, PLATE)[0]
	var p: Rect2 = pl["dst"]
	assert_almost_eq(p.size.y, 270.0 * 0.55, 1e-3)
	assert_almost_eq(p.size.x, 1600.0 * 1.45, 1e-3)
	assert_almost_eq(p.get_center().x, 960.0, 1e-3)
	assert_almost_eq(p.get_center().y, 400.0, 1e-3)
	assert_almost_eq(_alpha(pl), 0.534, 0.02)
	assert_almost_eq((_of(items, CHARA)[0]["dst"] as Rect2).position.y, -2.0, 1e-3)
	assert_eq((_of(items, CHARA)[0]["dst"] as Rect2).position.x, 0.0, "退場角色 dx＝0")


## 光層：a＝讀數 ÷ 0.955（a＝1.0 讀到 0.955）。
func test_exit_light_scale() -> void:
	assert_almost_eq(_alpha(_of(LoadCard.exit_list(9.0), LIGHT)[0]), 0.039 / 0.955, 0.005, "1168 幀讀數 0.039")
	assert_almost_eq(_alpha(_of(LoadCard.exit_list(2.0), LIGHT)[0]), 0.838 / 0.955, 0.005, "1161 幀讀數 0.838")
	assert_eq(_of(LoadCard.exit_list(10.0), LIGHT).size(), 0, "1169 起純 Background")


## 小數 e：表與表之間線性內插（e＝4 與 e＝5 兩筆的正中間）
func test_exit_fractional_e_interpolates() -> void:
	var pl := _of(LoadCard.exit_list(4.5), PLATE)[0]
	assert_almost_eq((pl["dst"] as Rect2).size.y, 270.0 * (0.63 + 0.55) / 2.0, 1e-3)
	assert_almost_eq(_alpha(pl), (0.608 + 0.534) / 2.0, 1e-4)


## e＝0 是退場第一個畫出來的幀：必須跟停住的樣子一模一樣（不然 start_exit 那一幀畫面會跳一下）
func test_exit_e0_is_identical_to_the_held_card_without_text() -> void:
	# （退場清單的板子、角色帶 mod 白不透明、停住的沒帶：看起來一樣，所以比貼圖順序、位置、不透明度）
	var held := LoadCard.hold_list([] as Array[Dictionary])
	var first := LoadCard.exit_list(0.0)
	assert_eq(_texs(first), _texs(held))
	for i in held.size():
		assert_eq(first[i]["dst"], held[i]["dst"], "%s 位置大小" % held[i]["tex"])
		assert_almost_eq(_alpha(first[i]), _alpha(held[i]), 1e-6, "%s 不透明度" % held[i]["tex"])


## e 還差一點到 19：卡片只剩底圖（角色 alpha 在 e≈18.64 就退到 0、不畫負的）；e＝18.5 角色還在、已經很淡
func test_exit_just_before_the_curtain_has_only_the_background() -> void:
	var late := LoadCard.exit_list(18.5)
	var ch := _of(late, CHARA)
	assert_eq(ch.size(), 1, "18.5 角色還在")
	if ch.size() == 1:
		assert_almost_eq(_alpha(ch[0]), 0.31 - 0.055 * 5.5, 1e-4)
	var edge := LoadCard.exit_list(18.99)
	assert_eq(_texs(edge), [BG], "18.99：只剩底圖（沒有負 alpha 的角色、沒有簾幕）")
	assert_eq(_texs(LoadCard.exit_list(19.0)), [FADE, FADE], "19：換成簾幕")


func test_exit_e13() -> void:
	var items := LoadCard.exit_list(13.0)
	assert_eq(_of(items, LIGHT).size(), 0, "光層已退完")
	assert_eq(_of(items, PLATE).size(), 0, "板子已退完")
	var ch := _of(items, CHARA)[0]
	assert_almost_eq((ch["dst"] as Rect2).position.y, -342.0, 1e-3)
	assert_almost_eq(_alpha(ch), 0.31, 0.02)
	assert_eq(_of(items, BG).size(), 1, "底圖還在")
	assert_eq(_texs(items)[0], BG, "底圖在最下面")


## e ∈ (13, 19)：表之後角色每幀 −45px、alpha 每幀 −0.055
func test_exit_e15_chara_keeps_rising() -> void:
	var ch := _of(LoadCard.exit_list(15.0), CHARA)[0]
	assert_almost_eq((ch["dst"] as Rect2).position.y, -342.0 - 90.0, 1e-3)
	assert_almost_eq(_alpha(ch), 0.31 - 0.11, 1e-3)


func test_exit_e19_curtain() -> void:
	var items := LoadCard.exit_list(19.0)
	assert_eq(_of(items, BG).size(), 0, "e ≥ 19 卡片不畫")
	assert_eq(_of(items, CHARA).size(), 0)
	var f := _of(items, FADE)
	assert_eq(f.size(), 2, "簾幕兩半")
	assert_eq(items.size(), 2, "只剩簾幕")
	assert_eq(f[0]["src"], Rect2(0, 0, 960, 1080))
	assert_eq(f[1]["src"], Rect2(960, 0, 960, 1080))
	assert_almost_eq((f[0]["dst"] as Rect2).position.x, 0.0, 1e-3)
	assert_almost_eq((f[1]["dst"] as Rect2).position.x, 960.0, 1e-3)
	assert_eq((f[0]["dst"] as Rect2).size, Vector2(960, 1080), "1:1 不縮放")


func test_exit_e34_and_end() -> void:
	var f := _of(LoadCard.exit_list(34.0), FADE)
	assert_almost_eq((f[0]["dst"] as Rect2).position.x, -480.0, 1e-3)
	assert_almost_eq((f[1]["dst"] as Rect2).position.x, 1440.0, 1e-3)
	assert_eq(LoadCard.exit_list(49.0), [] as Array[Dictionary], "e ≥ 49 結束")


func test_exit_frame_counts() -> void:
	assert_eq(LoadCard.EXIT_CARD_FRAMES, 19)
	assert_eq(LoadCard.CURTAIN_FRAMES, 30)


# ---- 曲名與副標 ----

func test_text_items() -> void:
	var items := LoadCard.text_list(_font(), "Test Song", "--demo+artist")
	assert_eq(items.size(), 2)
	var t := items[0]
	var s := items[1]
	assert_eq(t["text"], "Test Song")
	assert_eq(s["text"], "demo+artist", "副標過 clean_subtitle()")
	assert_eq(t["color"], Color.WHITE)
	assert_eq(t.get("outline_color", Color.BLACK), Color.BLACK)
	assert_gt(int(t.get("outline", 0)), 0, "曲名白字黑邊")
	assert_eq(s["color"], Color.BLACK)
	assert_eq(int(s.get("outline", 0)), 0, "副標無外框")
	assert_almost_eq((t["pos"] as Vector2).y, TITLE_BASE, 1e-3)
	assert_almost_eq((s["pos"] as Vector2).y, SUB_BASE, 1e-3)
	assert_almost_eq((t["pos"] as Vector2).x + _width(t) / 2.0, CENTER_X, 1e-3, "置中 x＝960")
	assert_almost_eq((s["pos"] as Vector2).x + _width(s) / 2.0, CENTER_X, 1e-3)
	assert_eq(_palt(t["font"]), 1)
	assert_eq(_palt(s["font"]), 1)
	assert_false(t.has("scale_x"), "短曲名不壓扁")
	# 字級／字距／描邊
	assert_eq(t["size"], 64)
	assert_eq((t["font"] as FontVariation).spacing_glyph, -4)
	assert_eq(int(t["outline"]), 28)
	assert_eq(s["size"], 40)
	assert_eq((s["font"] as FontVariation).spacing_glyph, -1)


func test_no_subtitle_no_item() -> void:
	var items := LoadCard.text_list(_font(), "Test Song", "")
	assert_eq(items.size(), 1)
	assert_almost_eq((items[0]["pos"] as Vector2).y, TITLE_BASE, 1e-3, "沒有副標時曲名位置不變")


func test_long_title_squeezed() -> void:
	var items := LoadCard.text_list(_font(), "W".repeat(80), "")
	var t := items[0]
	assert_true(_width(t) > MAX_W, "前提：字寬超過上限")
	assert_true(t.has("scale_x"))
	assert_almost_eq(_width(t) * float(t["scale_x"]), MAX_W, 1e-2)
	assert_almost_eq((t["pivot"] as Vector2).x, CENTER_X, 1e-3)


# ---- 素材 ----

func test_is_available() -> void:
	assert_true(LoadCard.is_available(_skin()), "五個檔都在")
	for rel in [BG, FADE, LIGHT, CHARA, PLATE]:
		assert_false(LoadCard.is_available(_skin(rel)), "少了 %s" % rel)


# ---- 節點：setup 與退場時鐘 ----

func _card() -> LoadCard:
	var c := LoadCard.new()
	add_child_autofree(c)
	c.setup(_skin(), "Test Song", "--demo+artist")
	return c


func test_card_setup() -> void:
	var c := _card()
	assert_eq(c.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(c.exit_frame(), -1.0, "setup 後是停住的樣子")


## 卡片底下的每一個 Control（裁切框、DrawSurface）都不收輸入，不然會吃掉觸控
func test_card_children_ignore_mouse() -> void:
	var c := _card()
	var controls: Array[Control] = []
	var stack: Array[Node] = [c]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
			if ch is Control:
				controls.append(ch)
	assert_gt(controls.size(), 0, "至少有 DrawSurface")
	assert_true(controls.any(func(x: Control) -> bool: return x is DrawSurface), "有 DrawSurface")
	for x in controls:
		assert_eq(x.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s 不收輸入" % x.get_class())


## 裁切：只畫在 1920×1080 的遊戲區（contain 版面，黑邊屬於 HUD）
func test_clip_rect() -> void:
	var l := Layout.load_default()
	assert_eq(LoadCard.clip_rect(l, Vector2(2340, 1080)), Rect2(210, 0, 1920, 1080), "S22+：左右各 210 黑邊")
	assert_eq(LoadCard.clip_rect(l, Vector2(1920, 1080)), Rect2(0, 0, 1920, 1080), "16:9＝整個畫面")
	assert_eq(LoadCard.clip_rect(l, Vector2(960, 540)), Rect2(0, 0, 960, 540), "等比縮小")


## 節點：裁切框照目前視窗算、真的裁；DrawSurface 的全域原點仍是 (0,0)（DrawPainter 自己加 base 變換）
## setup() 在進樹之前呼叫（桌面渲染工具就是這樣：_initialize 時 root 還不在樹上）：不可以報引擎錯，進樹之後裁切框照樣對齊
func test_setup_before_tree() -> void:
	var vpn := SubViewport.new()
	vpn.size = Vector2i(2340, 1080)
	add_child_autofree(vpn)
	var c := LoadCard.new()
	c.setup(_skin(), "Test Song", "")
	assert_engine_error_count(0, "不在樹上時不量 viewport")
	vpn.add_child(c)
	var clips: Array = c.get_children().filter(func(n: Node) -> bool: return n is Control and (n as Control).clip_contents)
	assert_eq(clips.size(), 1)
	if not clips.is_empty():
		assert_eq((clips[0] as Control).get_global_rect(), Rect2(210, 0, 1920, 1080))
		var surf: Array = (clips[0] as Control).get_children().filter(func(n: Node) -> bool: return n is DrawSurface)
		assert_eq(surf.size(), 1)
		if surf.size() == 1:
			var ds: Control = surf[0]
			assert_eq(ds.global_position, Vector2.ZERO, "DrawSurface 的全域原點仍是 (0,0)")
			assert_eq(ds.size, Vector2(2340, 1080), "大小＝整個視窗（DrawPainter 照視窗大小自己加 base 變換）")
			# DrawSurface.setup() 每次把錨點設回鋪滿；再 setup 一次（換一首的曲名）之後位置與大小仍要被 _fit 補回來
			c.setup(_skin(), "Another", "")
			assert_eq(ds.global_position, Vector2.ZERO, "再 setup 一次之後也是")
			assert_eq(ds.size, Vector2(2340, 1080))


## 放在 2340×1080 的 SubViewport 裡（GUT 的視窗是 16:9，黑邊是 0，位移錯了也看不出來）
func test_card_clips_to_game_area() -> void:
	var vpn := SubViewport.new()
	vpn.size = Vector2i(2340, 1080)
	add_child_autofree(vpn)
	var c := LoadCard.new()
	vpn.add_child(c)
	c.setup(_skin(), "Test Song", "--demo+artist")
	var want := Rect2(210, 0, 1920, 1080)
	var clips: Array = c.get_children().filter(func(n: Node) -> bool: return n is Control and (n as Control).clip_contents)
	assert_eq(clips.size(), 1, "有一個 clip_contents 的裁切框")
	if clips.is_empty():
		return
	var clip: Control = clips[0]
	assert_eq(clip.get_global_rect(), want)
	var surf: Array = clip.get_children().filter(func(n: Node) -> bool: return n is DrawSurface)
	assert_eq(surf.size(), 1, "DrawSurface 在裁切框裡")
	if not surf.is_empty():
		assert_eq((surf[0] as Control).global_position, Vector2.ZERO)


## 退場的第一幀是 e＝0：開曲載入卡住的那一大段不可以算進退場（不然一出來就已經播完）
func test_exit_clock_starts_at_first_frame() -> void:
	var c := _card()
	watch_signals(c)
	c.start_exit()
	var t0 := Time.get_ticks_usec() + 5_000_000  # 載入卡了 5 秒之後的第一幀
	c.advance(t0)
	assert_almost_eq(c.exit_frame(), 0.0, 1e-6)
	c.advance(t0 + 500_000)
	assert_almost_eq(c.exit_frame(), 30.0, 1e-3)
	assert_signal_emit_count(c, "finished", 0)
	c.advance(t0 + 816_667)  # 49 幀
	assert_signal_emit_count(c, "finished", 1)
	c.advance(t0 + 900_000)
	assert_signal_emit_count(c, "finished", 1, "只發一次")


func test_no_exit_before_start() -> void:
	var c := _card()
	watch_signals(c)
	c.advance(Time.get_ticks_usec() + 10_000_000)
	assert_eq(c.exit_frame(), -1.0, "沒 start_exit 就一直停住")
	assert_signal_emit_count(c, "finished", 0)


## 寬螢幕：停住期間沒有演奏畫面（PlayHud 的黑邊還沒有），兩側不能露出引擎的預設灰 → 卡片底下鋪全螢幕黑。
## 退場是蓋在演奏畫面上面播的：黑一拿掉，側欄按鈕才看得到 → start_exit() 就拿掉
func _black_rects(c: LoadCard) -> Array:
	return c.get_children().filter(func(n: Node) -> bool: return n is ColorRect)


func test_hold_has_full_screen_black_under_the_clip_and_exit_removes_it() -> void:
	var vpn := SubViewport.new()
	vpn.size = Vector2i(2340, 1080)
	add_child_autofree(vpn)
	var c := LoadCard.new()
	vpn.add_child(c)
	c.setup(_skin(), "Test Song", "--demo+artist")
	await get_tree().process_frame  # 錨點排版要一幀
	var blacks := _black_rects(c)
	assert_eq(blacks.size(), 1, "一塊黑底")
	if blacks.is_empty():
		return
	var b: ColorRect = blacks[0]
	assert_eq(b.color, Color.BLACK)
	assert_eq(b.get_global_rect(), Rect2(0, 0, 2340, 1080), "整個螢幕")
	assert_true(b.visible, "停住時看得到")
	assert_eq(b.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var clips := c.get_children().filter(func(n: Node) -> bool: return n is Control and (n as Control).clip_contents)
	assert_lt(b.get_index(), (clips[0] as Node).get_index(), "在裁切框底下（先畫）")
	c.start_exit()
	assert_false(b.visible, "start_exit 就拿掉：底下的演奏畫面（側欄）要看得到")
