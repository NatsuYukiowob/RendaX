extends GutTest

# fixture 皮膚一律由測試自己產生純色 PNG，不放皮膚原檔。

const IMG := "Image/04.EnsoGame/"

var _tmp: Array[String] = []


func after_each() -> void:
	for d in _tmp:
		_rm_rf(d)
	_tmp.clear()


func test_missing_counts_broken_png_as_missing() -> void:
	var loader := SkinLoader.new(_fixture([IMG + "Bar.png"], [IMG + "Judge.png"]))
	var miss := loader.missing()
	assert_has(miss, IMG + "Judge.png")
	assert_does_not_have(miss, IMG + "Bar.png")
	# 毀損檔讓引擎印出載入錯誤，這是預期行為（SkinLoader 吞掉並計入 missing）
	assert_engine_error("Not a PNG file")
	for e in get_errors():
		e.handled = true


func test_missing_only_reports_required_paths() -> void:
	# 皮膚裡有 REQUIRED 以外的檔（Dancer）也不會被列進 missing
	var loader := SkinLoader.new(_fixture([IMG + "Dancer/0.png"], []))
	assert_does_not_have(loader.missing(), IMG + "Dancer/0.png")
	for rel in loader.missing():
		assert_has(SkinLoader.REQUIRED, rel)


func test_required_covers_note_sheets_and_sounds() -> void:
	assert_has(SkinLoader.REQUIRED, IMG + "Notes/Normal/2/10.png")
	assert_has(SkinLoader.REQUIRED, IMG + "Lane/Background_1P.png")
	assert_has(SkinLoader.REQUIRED, "Sound/Taiko/0.Taiko/don.ogg")
	assert_has(SkinLoader.REQUIRED, "Font/Default.otf")
	# 分數底下的半透明底板
	assert_has(SkinLoader.REQUIRED, IMG + "MiniTaiko/Background_Score.png")
	# footer 依組自己預熱（FxFooter.setup；test_fx_prewarm），不在必要清單裡
	assert_does_not_have(SkinLoader.REQUIRED, IMG + "Footer/0/0.png")


func test_texture_cached() -> void:
	var loader := SkinLoader.new(_fixture([IMG + "Bar.png"], []))
	var tex := loader.texture(IMG + "Bar.png")
	assert_not_null(tex)
	assert_same(tex, loader.texture(IMG + "Bar.png"))


func test_texture_missing_returns_null() -> void:
	var loader := SkinLoader.new(_fixture([], []))
	assert_null(loader.texture(IMG + "Bar.png"))


func test_audio_detected_by_header_not_extension() -> void:
	# 皮膚的打擊音副檔名是 .ogg，內容其實是 RIFF WAVE
	var loader := SkinLoader.new(_fixture([], []))
	var rel := "Sound/Taiko/0.Taiko/don.ogg"
	WavFixture.write(loader.root.path_join(rel))
	var stream := loader.audio(rel)
	assert_not_null(stream)
	assert_same(stream, loader.audio(rel))


func test_audio_of_garbage_returns_null() -> void:
	var rel := "Sound/Taiko/Balloon.ogg"
	var loader := SkinLoader.new(_fixture([], [rel]))
	assert_null(loader.audio(rel))
	for e in get_errors():
		e.handled = true


func test_region_grid() -> void:
	var loader := SkinLoader.new(_fixture([], []))
	var rel := IMG + "Notes/Normal/0/10.png"
	_write_png(loader.root.path_join(rel), 390, 195)
	assert_eq(loader.region(rel, 2, 1, 1, 0), Rect2(195, 0, 195, 195))


func test_region_of_missing_texture_is_empty() -> void:
	var loader := SkinLoader.new(_fixture([], []))
	assert_eq(loader.region(IMG + "Bar.png", 2, 1, 0, 0), Rect2())


func test_font_without_skin_file_falls_back_to_system_font() -> void:
	# 皮膚沒有 Default.otf：font() 回系統字型（畫得出字），但 missing() 照樣把字型算成缺
	var a := SkinLoader.new(_fixture([], []))
	var b := SkinLoader.new(_fixture([], []))
	var f := a.font("Font/Default.otf")
	assert_not_null(f, "沒有字型檔也有字型可畫")
	assert_true(f is SystemFont, "退路是系統字型")
	assert_same(f, SkinLoader.system_font(), "全部畫面共用同一個實例")
	assert_same(b.font("Font/Default.otf"), f, "換一個皮膚也是同一個")
	assert_null(a.skin_font("Font/Default.otf"), "皮膚裡確實沒有")
	assert_has(a.missing(), "Font/Default.otf", "「皮膚缺 N 項」照算字型")


func test_system_font_shapes_japanese_without_missing_glyphs() -> void:
	# 退路字型要畫得出日文：shape 一串漢字＋假名，每個字形都要有來源字型（缺字時文字伺服器給無效的 font_rid＝豆腐）。
	# 不用 OS.get_system_font_path_for_text 預判：Linux 上它只做 fontconfig 的最佳匹配、不看字元覆蓋，有任何字型就回非空。
	# 改看 shape 的結果：全部字形都無效＝這台機器完全沒有能畫日文的字型（公開 repo 的使用者環境不一定裝 CJK 字型）→ pending；
	# 一部分有效、一部分無效＝後備有作用卻漏字 → 失敗；全部有效＝通過
	var text := "譜面のうた"
	var f := SkinLoader.system_font()
	var ts := TextServerManager.get_primary_interface()
	var sh := ts.create_shaped_text()
	ts.shaped_text_add_string(sh, text, f.get_rids(), 32)
	ts.shaped_text_shape(sh)
	var glyphs := ts.shaped_text_get_glyphs(sh)
	var missing := 0
	for g: Dictionary in glyphs:
		if not (g["font_rid"] as RID).is_valid():
			missing += 1
	ts.free_rid(sh)
	assert_eq(glyphs.size(), text.length(), "一個字一個字形")
	if missing == glyphs.size():
		pending("這台機器沒有能畫日文的系統字型")
		return
	assert_eq(missing, 0, "沒有缺字（%s）" % str(glyphs))


func test_font_from_skin_file_is_not_replaced() -> void:
	var root := _fixture([], [])
	_write_bytes(root.path_join("Font/Default.otf"), (ThemeDB.fallback_font as FontFile).data)
	var loader := SkinLoader.new(root)
	var f := loader.font("Font/Default.otf")
	assert_true(f is FontFile, "有字型檔就用皮膚的")
	assert_same(f, loader.skin_font("Font/Default.otf"))
	assert_does_not_have(loader.missing(), "Font/Default.otf")


func test_config_with_bom() -> void:
	var loader := SkinLoader.new(_fixture([], []))
	_write_config(loader.root.path_join(IMG + "Footer/0/Config.json"))
	var cfg := loader.config(IMG + "Footer/0")
	assert_eq(int(cfg.get("x", -1)), 0)
	assert_eq(int(cfg.get("referencePoint", -1)), 0)
	assert_eq(str(cfg.get("songGenreID", "")), "default")


func test_config_missing_returns_empty() -> void:
	var loader := SkinLoader.new(_fixture([], []))
	assert_eq(loader.config(IMG + "Footer/0"), {})


## fixture helpers


func _fixture(good: Array, broken: Array) -> String:
	var root := OS.get_user_data_dir().path_join("test_skin_%d" % Time.get_ticks_usec())
	_tmp.append(root)
	for rel in good:
		_write_png(root.path_join(rel), 16, 16)
	for rel in broken:
		_write_bytes(root.path_join(rel), "this is not a png".to_utf8_buffer())
	return root


func _write_png(path: String, w: int, h: int) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	assert_eq(img.save_png(path), OK, "寫 fixture PNG 失敗：" + path)


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(f, "寫 fixture 失敗：" + path)
	if f != null:
		f.store_buffer(bytes)
		f.close()


func _write_config(path: String) -> void:
	var body := '{"x": 0, "y": 0, "songGenreID": "default", "referencePoint": 0}'
	var bytes := PackedByteArray([0xEF, 0xBB, 0xBF])
	bytes.append_array(body.to_utf8_buffer())
	_write_bytes(path, bytes)


func _rm_rf(path: String) -> void:
	WavFixture.rm_rf(path)
