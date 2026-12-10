extends GutTest

# 使用者設定（user://settings.json）。測試一律改指暫存檔，不碰真的設定檔。

var _path := ""
var _dirs: Array[String] = []


func before_each() -> void:
	_path = OS.get_user_data_dir().path_join("test_settings_%d.json" % Time.get_ticks_usec())
	Settings.path = _path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	if FileAccess.file_exists(_path + ".tmp"):
		DirAccess.remove_absolute(_path + ".tmp")
	if DirAccess.dir_exists_absolute(_path + ".tmp"):
		DirAccess.remove_absolute(_path + ".tmp")
	for d in _dirs:
		WavFixture.rm_rf(d)
	_dirs.clear()


func test_missing_file_returns_fallback() -> void:
	assert_eq(Settings.load_default().get_value("drum_mode", "outline"), "outline")


func test_value_survives_reload() -> void:
	Settings.load_default().set_value("drum_mode", "opaque")
	assert_true(FileAccess.file_exists(_path), "set_value 要立刻寫檔")
	assert_eq(Settings.load_default().get_value("drum_mode", "outline"), "opaque")


func test_set_keeps_other_keys() -> void:
	var s := Settings.load_default()
	s.set_value("a", 1)
	s.set_value("drum_mode", "translucent")
	var again := Settings.load_default()
	assert_eq(int(again.get_value("a", 0)), 1)
	assert_eq(again.get_value("drum_mode", "outline"), "translucent")


func test_set_value_merges_into_file_changed_from_outside() -> void:
	# 同一個實例握整個執行期（SelectModel）：檔案在外面改過（工具推、之後的設定畫面），set_value 不可用舊快照蓋掉別的鍵
	var a := Settings.load_default()
	a.set_value("x", "old")
	var f := FileAccess.open(_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"x": "new", "z": 3}))
	f.close()
	a.set_value("y", 7)
	var again := Settings.load_default()
	assert_eq(again.get_value("x", ""), "new", "外面改的 x 留著")
	assert_eq(int(again.get_value("z", 0)), 3, "外面加的 z 留著")
	assert_eq(int(again.get_value("y", 0)), 7)
	assert_eq(a.get_value("x", ""), "new", "實例也看到磁碟上的新值")


func test_set_value_over_broken_file_keeps_snapshot() -> void:
	var a := Settings.load_default()
	a.set_value("x", 1)
	var f := FileAccess.open(_path, FileAccess.WRITE)
	f.store_string("{\"x\": ")
	f.close()
	a.set_value("y", 2)
	var again := Settings.load_default()
	assert_eq(int(again.get_value("x", 0)), 1, "檔案壞了：照實例的快照寫回")
	assert_eq(int(again.get_value("y", 0)), 2)


func test_set_value_leaves_no_tmp_and_complete_json() -> void:
	var s := Settings.load_default()
	s.set_value("a", 1)
	s.set_value("drum_mode", "opaque")
	assert_false(FileAccess.file_exists(_path + ".tmp"), "寫完 .tmp 要改名成正式檔，不留下來")
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(_path)), OK, "檔案是完整的 JSON")
	assert_eq(json.data, {"a": 1.0, "drum_mode": "opaque"})


func test_failed_tmp_write_leaves_old_file_intact() -> void:
	# 不可原地截斷重寫：寫 .tmp 失敗（這裡用同名資料夾擋住）時舊檔一個位元組都不動、留警告
	var s := Settings.load_default()
	s.set_value("drum_mode", "opaque")
	var before := FileAccess.get_file_as_bytes(_path)
	DirAccess.make_dir_absolute(_path + ".tmp")
	assert_false(s.set_value("drum_mode", "translucent"), "寫不進去回 false")
	assert_eq(FileAccess.get_file_as_bytes(_path), before, "舊檔不動")
	var warned := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text("設定檔寫不進去"):
			warned += 1
	assert_eq(warned, 1)


func test_set_values_writes_several_keys_once() -> void:
	var s := Settings.load_default()
	s.set_value("z", 3)
	var n := s.writes
	assert_true(s.set_values({"select_song": "A/a.tja", "select_course": "oni"}), "寫成功回 true")
	assert_eq(s.writes - n, 1, "兩個鍵一次寫")
	var again := Settings.load_default()
	assert_eq(again.get_value("select_song", ""), "A/a.tja")
	assert_eq(again.get_value("select_course", ""), "oni")
	assert_eq(int(again.get_value("z", 0)), 3, "別的鍵留著")
	assert_false(FileAccess.file_exists(_path + ".tmp"))


func test_broken_json_returns_fallback() -> void:
	var f := FileAccess.open(_path, FileAccess.WRITE)
	f.store_string("{\"drum_mode\": \"opa")
	f.close()
	assert_eq(Settings.load_default().get_value("drum_mode", "outline"), "outline")


func test_non_object_json_returns_fallback() -> void:
	var f := FileAccess.open(_path, FileAccess.WRITE)
	f.store_string("[\"opaque\"]")
	f.close()
	assert_eq(Settings.load_default().get_value("drum_mode", "outline"), "outline")


# ---- PlaySession 存／讀鼓面模式（存 user://settings.json，預設輪廓線）----

const SIMPLE := "WAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n"


func _session() -> PlaySession:
	var dir := OS.get_user_data_dir().path_join("test_settings_song_%d" % Time.get_ticks_usec())
	_dirs.append(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	WavFixture.write(dir.path_join("song.wav"))
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(TjaParser.parse(SIMPLE), "oni", dir, SkinLoader.new("/nonexistent-skin")), OK)
	return s


func test_session_reads_drum_mode_at_start() -> void:
	# 鼓面模式只在開曲時從設定檔讀一次（側欄鈕已拿掉，改 user://settings.json 的 drum_mode）
	var s := _session()
	assert_eq(s.hud.drum_mode, PlayHud.DrumMode.OUTLINE, "沒有設定檔 → 輪廓線")
	assert_eq(s.view._ctx.drum_mode, PlayHud.DrumMode.OUTLINE)
	Settings.load_default().set_value("drum_mode", "opaque")
	# 演奏中真的走幾個會碰到設定的路徑（影格、seek、變速、重新 setup 以外的 reset）後，這一局的鼓面模式仍是開曲讀到的
	for k in 5:
		s.tick_at(0.1 * k)
	s.seek_to(0.0)
	s.set_speed(0.5)
	s.tick_at(0.2)
	s.view.reset()
	s.view.advance(0.3)
	assert_eq(s.hud.drum_mode, PlayHud.DrumMode.OUTLINE, "演奏中改設定檔不影響這一局（走過影格、seek、變速、reset 之後）")
	assert_eq(s.view._ctx.drum_mode, PlayHud.DrumMode.OUTLINE)
	var again := _session()
	assert_eq(again.hud.drum_mode, PlayHud.DrumMode.OPAQUE, "下一局 start() 讀到")
	assert_eq(again.view._ctx.drum_mode, PlayHud.DrumMode.OPAQUE, "放進這一局的資訊（舞者 setup 時就知道）")


func test_session_with_unknown_saved_mode_falls_back_to_outline() -> void:
	Settings.load_default().set_value("drum_mode", 3)
	assert_eq(_session().hud.drum_mode, PlayHud.DrumMode.OUTLINE)


func test_offset_cms_rounds_and_clamps() -> void:
	assert_eq(Settings.offset_cms(12.34), 1234)
	assert_eq(Settings.offset_cms(-0.01), -1)
	assert_eq(Settings.offset_cms(0.004), 0)
	assert_eq(Settings.offset_cms(1e9), 20000)
	assert_eq(Settings.offset_cms(-250), -20000)
	assert_eq(Settings.offset_cms(1e308), 20000)
	assert_eq(Settings.offset_cms(-1e308), -20000)
	for bad: Variant in ["abc", null, true, [], {}, INF, NAN]:
		assert_eq(Settings.offset_cms(bad), 0, str(bad))


func test_cleaned_falls_back_per_key() -> void:
	assert_eq(Settings.cleaned({}), {"drum_mode": "outline", "chara": "katsu", "scoreboard": true, "audio_offset_ms": 0.0})
	assert_eq(Settings.cleaned({"drum_mode": 5, "chara": null, "scoreboard": "yes", "audio_offset_ms": "abc", "select_sort": "no_fc"}),
		{"drum_mode": "outline", "chara": "katsu", "scoreboard": true, "audio_offset_ms": 0.0})
	assert_eq(Settings.cleaned({"drum_mode": "opaque", "chara": "don", "scoreboard": false, "audio_offset_ms": -12.346}),
		{"drum_mode": "opaque", "chara": "don", "scoreboard": false, "audio_offset_ms": -12.35})


func test_cleaned_unknown_strings() -> void:
	var c := Settings.cleaned({"drum_mode": "bogus", "chara": "foo"})
	assert_eq(c["drum_mode"], "outline", "不認得的字串 → outline")
	assert_eq(c["chara"], "katsu", "不認得的字串 → katsu")
	assert_eq(Settings.cleaned({"drum_mode": "translucent"})["drum_mode"], "translucent")


func test_summary_line() -> void:
	assert_eq(Settings.summary({"chara": "don", "audio_offset_ms": 10}), "drum_mode=outline chara=don scoreboard=true offset_ms=10.00")
