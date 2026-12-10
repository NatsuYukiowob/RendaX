extends GutTest

const FIXTURES := "res://test/fixtures/tja"


func test_title_prefers_ja_and_search_has_both() -> void:
	var h := TjaHeader.scan_bytes("TITLE:Pop Song\nTITLEJA:ポップ\nSUBTITLE:--Someone\nWAVE:a.ogg\nDEMOSTART:12.5\nCOURSE:Oni\nLEVEL:8\n#START\n1,\n#END\n".to_utf8_buffer())
	assert_eq(h["error"], "")
	assert_eq(h["title"], "ポップ")
	assert_true(h["search"].contains("pop song") and h["search"].contains("ポップ") and h["search"].contains("someone"))
	assert_eq(h["wave"], "a.ogg")
	assert_almost_eq(h["demostart"], 12.5, 0.001)
	assert_eq(h["courses"], {"oni": {"level": 8, "branch": false}})


func test_two_courses_and_branch_flag_is_per_course() -> void:
	var text := "TITLE:T\nCOURSE:Oni\nLEVEL:10\n#START\n1,\n#BRANCHSTART p,1,2\n#N\n1,\n#E\n1,\n#M\n1,\n#BRANCHEND\n#END\nCOURSE:Edit\nLEVEL:9\n#START\n1,\n#END\n"
	var h := TjaHeader.scan_bytes(text.to_utf8_buffer())
	assert_eq(h["error"], "")
	assert_eq(h["courses"], {"oni": {"level": 10, "branch": true}, "ura": {"level": 9, "branch": false}})


func test_bom_and_crlf_same_result() -> void:
	var text := "TITLE:T\nSUBTITLE:++S\nCOURSE:Hard\nLEVEL:6\n#START\n1,\n#END\n"
	var plain := TjaHeader.scan_bytes(text.to_utf8_buffer())
	var bom := PackedByteArray([0xEF, 0xBB, 0xBF])
	bom.append_array(text.replace("\n", "\r\n").to_utf8_buffer())
	var other := TjaHeader.scan_bytes(bom)
	assert_eq(plain["error"], "")
	assert_eq(other, plain)
	assert_eq(plain["subtitle"], "S")
	assert_eq(plain["courses"], {"hard": {"level": 6, "branch": false}})


func test_first_header_wins_and_course_keys_carry_over() -> void:
	var text := "TITLE:A\nTITLE:B\nTITLEJA:\nCOURSE:Oni\nLEVEL:7\n#START\n1,\n#END\nCOURSE:Oni\n#START\n1,\n#END\nCOURSE:3\n#START\n1,\n#END\n"
	var h := TjaHeader.scan_bytes(text.to_utf8_buffer())
	assert_eq(h["title"], "A")
	assert_eq(h["courses"], {"oni": {"level": 7, "branch": false}})


func test_missing_end_and_double_play() -> void:
	# Easy 缺 #END：緊接的 COURSE:Normal／LEVEL:3 要退回給下一段；Hard 是雙人譜要略過
	var text := "TITLE:T\nCOURSE:Easy\nLEVEL:2\n#START\n1,\nCOURSE:Normal\nLEVEL:3\n#START\n1,\n#END\nCOURSE:Hard\nLEVEL:4\n#START P1\n1,\n#END\n"
	var h := TjaHeader.scan_bytes(text.to_utf8_buffer())
	assert_eq(h["courses"], {"easy": {"level": 2, "branch": false}, "normal": {"level": 3, "branch": false}})


func test_non_utf8_is_not_a_transcode_error() -> void:
	# 非 UTF-8 改當 CP932 解，不再回「需轉碼為 UTF-8」（這份只有 TITLE、沒難度）
	var h := TjaHeader.scan_bytes(PackedByteArray([0x54, 0x49, 0x54, 0x4c, 0x45, 0x3a, 0x83, 0x65]))
	assert_false(String(h["error"]).contains("需轉碼"))
	assert_eq(h["title"], "テ")


func test_cp932_header_equals_utf8_header() -> void:
	var cp := TjaHeader.scan_bytes(SjisChart.cp932())
	var u := TjaHeader.scan_bytes(SjisChart.utf8())
	assert_eq(cp["error"], "")
	assert_eq(cp["title"], "テスト曲")
	assert_eq(cp["subtitle"], "表ソ能")   # 開頭的 -- 是 TJA 的記號、掃檔頭時拿掉
	assert_eq(cp["wave"], "曲ソ.ogg")
	assert_eq(cp, u)


func test_bom_utf8_with_stray_byte_still_scans() -> void:
	var clean := SjisChart.utf8()
	var dirty := PackedByteArray([0xEF, 0xBB, 0xBF])
	var at := clean.find(0x2D)   # SUBTITLE 的 "--"
	dirty.append_array(clean.slice(0, at))
	dirty.append(0xFF)
	dirty.append_array(clean.slice(at))
	var a := TjaHeader.scan_bytes(dirty)
	var c := TjaHeader.scan_bytes(clean)
	assert_eq(a["error"], "")
	assert_eq(a["title"], c["title"])
	assert_eq(a["title"], SjisChart.TITLE)


func test_utf16_le_bom_chart_scans_like_utf8() -> void:
	var u8 := TjaHeader.scan_bytes(SjisChart.utf8())
	var raw := PackedByteArray([0xFF, 0xFE])   # to_utf16_buffer 是 LE、不帶 BOM：自己補
	raw.append_array(SjisChart.utf8().get_string_from_utf8().to_utf16_buffer())
	var u16 := TjaHeader.scan_bytes(raw)
	assert_eq(u16["error"], "")
	for k in ["title", "subtitle", "wave"]:
		assert_eq(u16[k], u8[k], k)
	assert_eq(u16["title"], SjisChart.TITLE)


func test_no_course_reports_error() -> void:
	var h := TjaHeader.scan_bytes("TITLE:only\n".to_utf8_buffer())
	assert_eq(h["error"], "沒有可遊玩的難度")


func test_unreadable_file() -> void:
	assert_eq(TjaHeader.scan_file("/nonexistent.tja")["error"], "無法讀取檔案")


func test_matches_parser_on_fixtures() -> void:
	# 公開夾具一定掃；私有夾具資料夾在的時候也掃
	var dirs: Array[String] = [FIXTURES]
	if PrivateFixtures.exists("tja"):
		dirs.append(PrivateFixtures.path("tja"))
	var n_public := 0
	var paths: Array[String] = []
	for d in dirs:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".tja"):
				paths.append(d.path_join(f))
				if d == FIXTURES:
					n_public += 1
	for path in paths:
		var f := path.get_file()
		var chart := TjaParser.load_file(path)
		var h := TjaHeader.scan_file(path)
		assert_eq(h["error"], chart.error, f)
		assert_eq(h["title"], chart.title, f)
		assert_eq(h["subtitle"], chart.subtitle, f)
		assert_eq(h["wave"], chart.wave, f)
		var names_a: Array = chart.courses.keys()
		var names_b: Array = h["courses"].keys()
		names_a.sort()
		names_b.sort()
		assert_eq(names_b, names_a, f)
		for c: String in chart.courses:
			if h["courses"].has(c):
				assert_eq(h["courses"][c]["level"], chart.courses[c].level, "%s %s level" % [f, c])
				assert_eq(h["courses"][c]["branch"], chart.courses[c].has_branch(), "%s %s branch" % [f, c])
	assert_gt(n_public, 0, "公開夾具一定要掃到")
