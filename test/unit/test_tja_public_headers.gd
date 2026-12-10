extends GutTest
## 公開夾具（res://test/fixtures/tja/，自寫譜面）上的檔頭測試：公開樹與私有樹都跑。
## 期望值都由譜面文字手推；沿用的慣例（TITLEJA 優先、COURSE:Edit → ura 等）以
## test_tja_parser_headers.gd 的斷言為準。

const DIR := "res://test/fixtures/tja/"


func _load(name: String) -> TjaChart:
	return TjaParser.load_file(DIR + name + ".tja")


func test_title_prefers_titleja() -> void:
	# headers.tja：TITLE:Header Sample 與 TITLEJA:見本の歌 並存 → TITLEJA（慣例：test_tja_parser_headers.gd 的 `test_title_prefers_titleja`）
	assert_eq(_load("headers").title, "見本の歌")


func test_subtitle_strips_prefix_and_empty_ja_falls_back() -> void:
	# SUBTITLE:--Sample Sub 去掉開頭 "--"（test_tja_parser_headers.gd 的 `test_subtitle_strips_prefix`）；SUBTITLEJA: 是空的 → 退回 SUBTITLE（test_tja_parser_headers.gd 的 `test_cp932_file_parses_like_utf8` 的 inline 譜面）
	assert_eq(_load("headers").subtitle, "Sample Sub")


func test_song_headers() -> void:
	var c := _load("headers")
	assert_almost_eq(c.offset, -1.5, 1e-6)  # OFFSET:-1.5（負值）
	assert_eq(c.bpm, 120.0)
	assert_eq(c.wave, "headers.ogg")
	assert_almost_eq(c.demostart, 30.5, 1e-6)
	assert_eq(c.error, "")


func test_course_names_and_levels() -> void:
	# COURSE:0 → easy、COURSE:1 → normal、COURSE:Edit → ura、COURSE:Oni → oni（沒有 hard）
	# （慣例：test_tja_parser_headers.gd 的 `test_course_names_and_levels`、`test_edit_course_is_ura`）
	var c := _load("headers")
	var keys: Array = c.courses.keys()
	keys.sort()
	assert_eq(keys, ["easy", "normal", "oni", "ura"])
	assert_eq(c.courses["easy"].level, 2)
	assert_eq(c.courses["normal"].level, 3)
	assert_eq(c.courses["ura"].level, 9)
	assert_eq(c.courses["oni"].level, 7)


func test_score_headers() -> void:
	var c := _load("headers")
	assert_eq(c.courses["easy"].score_init, 300)
	assert_eq(c.courses["easy"].score_diff, 80)
	# SCOREINIT:500,900 取第一個整數 500：由解析器程式碼（TjaParser._first_int）推得，既有測試沒有直接斷言
	assert_eq(c.courses["normal"].score_init, 500)
	assert_eq(c.courses["normal"].score_diff, 120)
	assert_eq(c.courses["ura"].score_init, 700)
	assert_eq(c.courses["ura"].score_diff, 200)
	# Oni 沒寫 SCOREINIT／SCOREDIFF → 0
	assert_eq(c.courses["oni"].score_init, 0)
	assert_eq(c.courses["oni"].score_diff, 0)


func test_double_play_course_is_skipped_with_one_warning() -> void:
	# double.tja：COURSE:Oni 是 STYLE:Double，#START P1 與 #START P2 兩段 → oni 不存在；
	# Hard 照常；P1／P2 只算一條 warning（慣例：test_tja_parser_headers.gd 的 `test_double_play_sections_are_skipped`）
	var c := _load("double")
	assert_false(c.courses.has("oni"))
	assert_true(c.courses.has("hard"))
	assert_eq(c.courses["hard"].level, 6)
	assert_eq(Array(c.warnings).filter(func(w: String) -> bool: return w.contains("P1")).size(), 1)
	assert_eq(c.warnings.size(), 1)
	assert_eq(c.error, "")


func test_header_scan_agrees_with_hand_derivation() -> void:
	# TjaHeader.scan_file 對同一份 headers.tja 給出同樣的標題、難度與等級，且沒有分岐
	var h := TjaHeader.scan_file(DIR + "headers.tja")
	assert_eq(h["error"], "")
	assert_eq(h["title"], "見本の歌")
	assert_eq(h["subtitle"], "Sample Sub")
	assert_eq(h["wave"], "headers.ogg")
	assert_eq(h["courses"], {
		"easy": {"level": 2, "branch": false},
		"normal": {"level": 3, "branch": false},
		"ura": {"level": 9, "branch": false},
		"oni": {"level": 7, "branch": false},
	})
	var d := TjaHeader.scan_file(DIR + "double.tja")
	assert_eq(d["courses"], {"hard": {"level": 6, "branch": false}})
