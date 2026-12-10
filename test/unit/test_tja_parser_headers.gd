extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_f＝4 個難度（含以數字 0／1 標的課程）、BPM 72、OFFSET -3.532、副標題帶 -- 前綴
#   chart_a＝6 個分岐（p,80,80）與 6 個 #SECTION、有 BALLOONNOR/EXP/MAS、OFFSET -1.717
#   chart_i＝有 Edit 難度（讀成 ura）
#   chart_b＝含雙打（STYLE:Double）區段、沒有分岐

const DIR := PrivateFixtures.DIR + "tja/"


func _load(name: String) -> TjaChart:
	return TjaParser.load_file(DIR + name + ".tja")


func test_title_prefers_titleja() -> void:
	# 標題／副標／WAVE 的期望值放在 test/private/expected.json 的 headers 區塊（獨立於 .tja、不是從它讀回來；第三方字串不寫進公開的測試碼）
	if PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "expected.json"):
		return
	var want: Dictionary = PrivateFixtures.expected()["headers"]
	assert_eq(_load("chart_f").title, want["chart_f"]["title"])
	assert_eq(_load("chart_a").title, want["chart_a"]["title"])


func test_subtitle_strips_prefix() -> void:
	# 期望值在 test/private/expected.json 的 headers 區塊
	if PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "expected.json"):
		return
	var want: Dictionary = PrivateFixtures.expected()["headers"]
	assert_eq(_load("chart_f").subtitle, want["chart_f"]["subtitle"])


func test_song_headers() -> void:
	# wave 的期望值在 test/private/expected.json 的 headers 區塊
	if PrivateFixtures.missing(self, "tja/chart_f.tja") or PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "expected.json"):
		return
	var want: Dictionary = PrivateFixtures.expected()["headers"]
	var c := _load("chart_f")
	assert_almost_eq(c.offset, -3.532, 1e-6)
	assert_eq(c.bpm, 72.0)
	assert_eq(c.wave, want["chart_f"]["wave"])
	assert_almost_eq(c.demostart, 60.2, 1e-6)
	assert_almost_eq(_load("chart_a").offset, -1.717, 1e-6)


func test_course_names_and_levels() -> void:
	if PrivateFixtures.missing(self, "tja/chart_f.tja"):
		return
	var c := _load("chart_f")
	var keys: Array = c.courses.keys()
	keys.sort()
	assert_eq(keys, ["easy", "hard", "normal", "oni"])
	assert_eq(c.courses["normal"].level, 1)
	assert_eq(c.courses["easy"].level, 3)
	assert_eq(c.courses["oni"].level, 5)
	assert_eq(c.error, "")


func test_edit_course_is_ura() -> void:
	if PrivateFixtures.missing(self, "tja/chart_i.tja"):
		return
	var c := _load("chart_i")
	assert_true(c.courses.has("ura"))
	assert_eq(c.courses["ura"].level, 9)


func test_double_play_sections_are_skipped() -> void:
	if PrivateFixtures.missing(self, "tja/chart_b.tja"):
		return
	var c := _load("chart_b")
	assert_false(c.courses.has("oni"))
	for k in ["hard", "normal", "easy"]:
		assert_true(c.courses.has(k), k)
	assert_eq(Array(c.warnings).filter(func(w: String) -> bool: return w.contains("P1")).size(), 1)


func test_score_headers() -> void:
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_f.tja"):
		return
	var b: TjaChart.Course = _load("chart_a").courses["oni"]
	assert_eq(b.score_init, 550)
	assert_eq(b.score_diff, 138)
	var m: TjaChart.Course = _load("chart_f").courses["oni"]
	assert_eq(m.score_init, 1180)
	assert_eq(m.score_diff, 383)


func test_non_utf8_is_read_as_cp932() -> void:
	var path := "user://non_utf8.tja"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(PackedByteArray([0x82, 0xA0, 0x0A]))
	f.close()
	var c := TjaParser.load_file(path)
	assert_false(c.error.contains("需轉碼"))   # 改當 CP932 解：這份只有一個全形字、沒有譜面，錯誤是別的
	assert_eq(c.courses.size(), 0)
	DirAccess.remove_absolute(path)


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func test_cp932_file_parses_like_utf8() -> void:
	var cp_path := "user://sjis_cp932.tja"
	var u_path := "user://sjis_utf8.tja"
	_write_bytes(cp_path, SjisChart.cp932())
	_write_bytes(u_path, SjisChart.utf8())
	var cp := TjaParser.load_file(cp_path)
	var u := TjaParser.load_file(u_path)
	assert_eq(cp.error, "")
	assert_eq(u.error, "")
	assert_eq(cp.title, "テスト曲")
	assert_eq(cp.title, u.title)
	assert_eq(cp.subtitle, "表ソ能")
	assert_eq(cp.subtitle, u.subtitle)
	assert_eq(cp.wave, u.wave)
	assert_eq(cp.courses["oni"].hit_count(cp.courses["oni"].master()), SjisChart.NOTES)
	assert_eq(cp.courses["oni"].hit_count(cp.courses["oni"].master()), u.courses["oni"].hit_count(u.courses["oni"].master()))
	DirAccess.remove_absolute(cp_path)
	DirAccess.remove_absolute(u_path)


func test_missing_file_reports_error() -> void:
	assert_ne(TjaParser.load_file("user://nope.tja").error, "")


func test_no_playable_course_reports_error() -> void:
	assert_ne(TjaParser.parse("TITLE:x\nBPM:120\n").error, "")


func test_empty_ja_header_falls_back() -> void:
	# 譜面庫有 358 個檔案是空的 SUBTITLEJA: 加上有值的 SUBTITLE:
	var c := TjaParser.parse("TITLE:A\nTITLEJA:\nSUBTITLE:--B\nSUBTITLEJA:\nCOURSE:Oni\n#START\n1,\n#END\n")
	assert_eq(c.title, "A")
	assert_eq(c.subtitle, "B")


func test_missing_end_does_not_swallow_next_course() -> void:
	var c := TjaParser.parse("BPM:60\nCOURSE:Oni\n#START\n1,\nCOURSE:Hard\n#START\n11,\n#END\n")
	assert_true(c.courses.has("oni"))
	assert_true(c.courses.has("hard"))
	assert_eq(c.courses["oni"].master().notes.size(), 1)
	assert_eq(c.courses["hard"].master().notes.size(), 2)
	assert_gt(c.warnings.size(), 0)
