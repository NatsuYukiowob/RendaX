extends GutTest

# 曲庫：曲種歸屬、索引快取、分幀掃描。暫存樹在 user:// 下，快取檔也在暫存樹外的同一個暫存目錄。

## 走到第 cancel_at 個資料夾時才取消（模擬 _walk 中途取消）；listed＝真的列了目錄的資料夾數
class WalkCancel extends SongLibrary:
	var cancel_at := 2
	var entered := 0

	func _walk(rel: String, in_box: bool) -> void:
		entered += 1
		if entered == cancel_at:
			cancelled = true
		super(rel, in_box)


## 第一次查音檔時就被取消（模擬 _build 途中取消）
class CancelInBuild extends SongLibrary:
	var audio_calls := 0

	func _has_audio_file(p: String, wave: String) -> bool:
		audio_calls += 1
		cancelled = true
		return super(p, wave)


var _tmp := ""
var _root := ""
var _saved_cache := ""


func before_each() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_song_library_%d" % Time.get_ticks_usec())
	_root = _tmp.path_join("Songs")
	DirAccess.make_dir_recursive_absolute(_root)
	_saved_cache = SongLibrary.cache_path
	SongLibrary.cache_path = _tmp.path_join("index.json")


func after_each() -> void:
	SongLibrary.cache_path = _saved_cache
	WavFixture.rm_rf(_tmp)


func _put(rel: String, text: String) -> void:
	var path := _root.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _tja(rel: String, title := "T", courses := "Oni:8", wave := "a.ogg") -> void:
	var s := "TITLE:%s\nWAVE:%s\nDEMOSTART:1.5\n" % [title, wave]
	for c: String in courses.split(",", false):
		var p := c.split(":")
		s += "COURSE:%s\nLEVEL:%s\n#START\n1,\n#END\n" % [p[0], p[1]]
	_put(rel, s)


func _scan(root := "") -> SongLibrary:
	var lib := SongLibrary.new()
	lib.begin(_root if root == "" else root)
	var n := 0
	while not lib.step(1_000_000):
		n += 1
		assert_lt(n, 100000, "step 不收斂")
		if n >= 100000:
			break
	return lib


func test_part_file_is_not_a_song() -> void:   # 守現況（先綠），反例：_walk 的 ends_with(".tja") 改成 contains(".tja") → 紅
	_tja("A/x.tja.part")   # 匯入中斷留下的半成品：內容是合法 tja 也不算歌
	_tja("A/y.tja", "Y", "Oni:8", "y.ogg")
	_put("A/y.ogg.part", "half")   # 也不算音檔
	var lib := _scan()
	assert_eq(lib.songs.size(), 1)
	assert_eq(lib.songs[0]["path"], "A/y.tja")
	assert_false(lib.songs[0]["has_audio"], "y.ogg.part 不是 y.ogg")


func test_box_def_folder_is_a_genre_and_deep_tja_belong_to_it() -> void:
	_put("A/box.def", "#TITLE:Aaa\n#GENRE:J-POP\n")
	_tja("A/x/y/s.tja")
	var lib := _scan()
	assert_eq(lib.boxes.size(), 1)
	assert_eq(lib.boxes[0]["dir"], "A")
	assert_eq(lib.boxes[0]["genre"], "J-POP")
	assert_eq(lib.boxes[0]["bar"], 1)
	assert_eq(lib.songs.size(), 1)
	assert_eq(lib.songs[0]["path"], "A/x/y/s.tja")
	assert_eq(lib.songs[0]["box"], 0)
	assert_eq(lib.boxes[0]["songs"], [0])


func test_tja_outside_any_box_goes_to_unsorted_last() -> void:
	_put("B/box.def", "#TITLE:B\n")
	_tja("B/b.tja")
	_tja("loose/l.tja")
	_tja("0top.tja")
	var lib := _scan()
	assert_eq(lib.boxes.size(), 2)
	assert_eq(lib.boxes[-1]["title"], "未分類")
	assert_eq(lib.boxes[-1]["bar"], 0)
	assert_eq(lib.boxes[-1]["dir"], "")
	assert_eq(lib.boxes[-1]["songs"].size(), 2)
	assert_eq(lib.songs[lib.boxes[-1]["songs"][0]]["path"], "0top.tja")
	assert_eq(lib.boxes[0]["dir"], "B")


func test_no_unsorted_box_when_every_song_is_in_a_genre() -> void:
	_put("B/box.def", "#TITLE:B\n")
	_tja("B/b.tja")
	assert_eq(_scan().boxes.size(), 1)


func test_nested_box_def_merges_into_outer() -> void:
	_put("A/box.def", "#TITLE:Outer\n")
	_put("A/B/box.def", "#TITLE:Inner\n")
	_tja("A/B/s.tja")
	var lib := _scan()
	assert_eq(lib.boxes.size(), 1)
	assert_eq(lib.boxes[0]["title"], "Outer")
	assert_eq(lib.songs[0]["path"], "A/B/s.tja")


func test_box_without_songs_not_listed_and_boxes_sorted_by_dir() -> void:
	_put("10 Z/box.def", "#TITLE:Z\n")
	_tja("10 Z/z.tja")
	_put("2 Y/box.def", "#TITLE:Y\n")
	_tja("2 Y/y.tja")
	_put("0 Empty/box.def", "#TITLE:E\n")
	var lib := _scan()
	assert_eq(lib.boxes.size(), 2)
	assert_eq(lib.boxes[0]["dir"], "2 Y")
	assert_eq(lib.boxes[1]["dir"], "10 Z")
	assert_eq(lib.songs[0]["path"], "2 Y/y.tja")


func test_box_title_fallbacks() -> void:
	var d := SongLibrary.parse_box_def("#TITLEJA:日本\n#TITLE:Eng\n", "dir")
	assert_eq(d["title"], "日本")
	d = SongLibrary.parse_box_def("﻿#TITLE:Eng\r\n#GENRE:アニメ\r\n", "dir")
	assert_eq(d["title"], "Eng")
	assert_eq(d["genre"], "アニメ")
	d = SongLibrary.parse_box_def("#GENRE:x\n", "dir")
	assert_eq(d["title"], "dir")
	assert_eq(d["explain"], PackedStringArray())
	d = SongLibrary.parse_box_def("#TITLEJA:\n#TITLE:E\n", "dir")
	assert_eq(d["title"], "E")


func test_box_explanation_prefers_ja_and_drops_blank_lines() -> void:
	var d := SongLibrary.parse_box_def("#BOXEXPLANATION1:a\n#BOXEXPLANATION2:b\n#BOXEXPLANATIONJA1:あ\n#BOXEXPLANATIONJA2:\n#BOXEXPLANATIONJA3:う\n", "d")
	assert_eq(d["explain"], PackedStringArray(["あ", "う"]))
	d = SongLibrary.parse_box_def("#BOXEXPLANATION1:a\n#BOXEXPLANATION2:\n#BOXEXPLANATION3:c\n", "d")
	assert_eq(d["explain"], PackedStringArray(["a", "c"]))


func test_box_title_from_real_file_uses_folder_name_without_def_title() -> void:
	_put("Folder/box.def", "#GENRE:クラシック\n")
	_tja("Folder/s.tja")
	var lib := _scan()
	assert_eq(lib.boxes[0]["title"], "Folder")
	assert_eq(lib.boxes[0]["bar"], 7)


func test_bar_index() -> void:
	var want := {"J-POP": 1, "アニメ": 3, "どうよう": 2, "VOCALOID": 4, "ボーカロイド": 4, "ゲームミュージック": 5,
			"ナムコオリジナル": 6, "クラシック": 7, "バラエティ": 8, "バラエティー": 8, "": 0, "謎": 0}
	for g: String in want:
		assert_eq(SongLibrary.bar_index(g), want[g], g)


func test_song_without_course_not_listed() -> void:
	_put("nocourse.tja", "TITLE:N\n")
	_tja("ok.tja")
	var lib := _scan()
	assert_eq(lib.songs.size(), 1)
	assert_eq(lib.skipped, 0)


func test_cp932_song_is_listed_not_skipped() -> void:
	_put_bytes("sjis.tja", SjisChart.cp932())
	_tja("ok.tja")
	var lib := _scan()
	assert_eq(lib.songs.size(), 2)
	assert_eq(lib.skipped, 0)
	var titles := lib.songs.map(func(x: Dictionary) -> String: return x["title"])
	assert_true(titles.has("テスト曲"))
	# 第二次從快取來也一樣
	var lib2 := _scan()
	assert_eq(lib2.rescanned(), 0)
	assert_eq(lib2.skipped, 0)
	assert_eq(lib2.songs, lib.songs)


func test_two_tja_in_one_folder_are_two_songs() -> void:
	_put("G/box.def", "#TITLE:G\n")
	_tja("G/a.tja", "A")
	_tja("G/b.tja", "B")
	var lib := _scan()
	assert_eq(lib.songs.size(), 2)
	assert_eq(lib.boxes[0]["songs"], [0, 1])
	assert_eq(lib.find("G/b.tja"), 1)
	assert_eq(lib.find("G/zzz.tja"), -1)


func test_same_content_in_two_folders_shares_chart_key() -> void:
	_tja("one/s.tja", "Same")
	_tja("two/s.tja", "Same")
	var lib := _scan()
	assert_eq(lib.songs.size(), 2)
	assert_ne(lib.songs[0]["hash"], "")
	assert_eq(SongLibrary.chart_key(lib.songs[0], "oni"), SongLibrary.chart_key(lib.songs[1], "oni"))
	assert_eq(SongLibrary.chart_key(lib.songs[0], "oni"), ChartKey.of_file(_root.path_join("one/s.tja"), "oni"))


func test_has_audio_follows_the_file() -> void:
	_tja("s.tja")
	var lib := _scan()
	assert_false(lib.songs[0]["has_audio"])
	_put("a.ogg", "x")
	var lib2 := _scan()
	assert_eq(lib2.rescanned(), 0)
	assert_true(lib2.songs[0]["has_audio"])
	assert_eq(lib2.abs_path(lib2.songs[0]), _root.path_join("s.tja"))


func test_empty_wave_has_no_audio() -> void:
	_tja("s.tja", "T", "Oni:8", "")
	assert_false(_scan().songs[0]["has_audio"])


func test_second_run_scans_nothing() -> void:
	_put("A/box.def", "#TITLE:A\n")
	_tja("A/s.tja", "S", "Oni:8,Hard:5")
	_tja("loose.tja")
	var first := _scan()
	assert_eq(first.pending(), 0)
	assert_eq(first.rescanned(), 2)
	var second := SongLibrary.new()
	second.begin(_root)
	assert_eq(second.pending(), 2, "begin 不逐檔檢查")
	assert_eq(second.total(), 2)
	while not second.step(0):
		pass
	assert_eq(second.rescanned(), 0)
	assert_eq(second.pending(), 0)
	assert_eq(second.songs, first.songs)
	assert_eq(second.boxes, first.boxes)
	var s := second.songs[0]
	assert_eq(typeof(s["courses"]["oni"]["level"]), TYPE_INT)
	assert_eq(typeof(s["courses"]["oni"]["branch"]), TYPE_BOOL)
	assert_eq(typeof(s["demostart"]), TYPE_FLOAT)
	assert_almost_eq(s["demostart"], 1.5, 0.0001)
	assert_eq(typeof(s["has_audio"]), TYPE_BOOL)
	assert_eq(s["courses"]["oni"]["level"], 8)
	# 快取裡的 size／mtime 回來要能跟磁碟比對（比對不上就不會是 pending 0）
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	assert_eq(int(cache["version"]), SongLibrary.CACHE_VERSION)
	assert_true(cache["files"].has("A/s.tja"))
	assert_eq(int(cache["files"]["A/s.tja"]["size"]), FileAccess.get_file_as_bytes(_root.path_join("A/s.tja")).size())


func _put_bytes(rel: String, bytes: PackedByteArray) -> void:
	var path := _root.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func test_cp932_box_def_and_tja_are_scanned() -> void:
	_put_bytes("箱/box.def", SjisChart.box_def_cp932())
	_put_bytes("箱/曲ソ/曲ソ.tja", SjisChart.cp932())
	_put("箱/曲ソ/曲ソ.ogg", "x")
	var lib := _scan()
	assert_eq(lib.skipped, 0)
	assert_eq(lib.boxes.size(), 1)
	assert_eq(lib.boxes[0]["title"], "太鼓")
	assert_eq(lib.boxes[0]["bar"], 1)
	assert_eq(lib.songs.size(), 1)
	assert_eq(lib.songs[0]["title"], "テスト曲")
	assert_eq(lib.songs[0]["wave"], "曲ソ.ogg")
	assert_true(lib.songs[0]["has_audio"])


func test_stale_transcode_error_entry_is_rescanned() -> void:
	# 舊版把 CP932 的 tja 記成「需轉碼為 UTF-8」（size／mtime 都相符）：不升 CACHE_VERSION，靠載入時當成沒快取
	_tja("a.tja", "A")
	_put_bytes("b.tja", SjisChart.cp932())
	_scan()
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	cache["files"]["b.tja"]["header"]["error"] = "需轉碼為 UTF-8"
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()
	assert_false(SongLibrary.new().load_cached(_root), "load_cached 不收含舊錯誤的快取")
	var lib := _scan()
	assert_eq(lib.rescanned(), 1, "只重掃 b，a 照用快取")
	assert_eq(lib.songs.size(), 2)
	assert_eq(lib.skipped, 0)
	var titles := [lib.songs[0]["title"], lib.songs[1]["title"]]
	titles.sort()
	assert_eq(titles, ["A", "テスト曲"])
	var again: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	assert_eq(again["files"]["b.tja"]["header"]["error"], "", "快取重寫、舊錯誤不留")
	assert_eq(_scan().rescanned(), 0)


func test_changed_file_is_the_only_one_rescanned() -> void:
	_tja("a.tja", "A")
	_tja("b.tja", "B")
	_scan()
	_tja("b.tja", "B changed longer")
	var lib := _scan()
	assert_eq(lib.rescanned(), 1)
	assert_eq(lib.total(), 2)
	assert_eq(lib.songs[1]["title"], "B changed longer")


func test_removed_file_is_dropped() -> void:
	_tja("a.tja", "A")
	_tja("b.tja", "B")
	_scan()
	DirAccess.remove_absolute(_root.path_join("b.tja"))
	var lib := _scan()
	assert_eq(lib.songs.size(), 1)
	assert_eq(lib.rescanned(), 0)
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	assert_false(cache["files"].has("b.tja"))


func test_corrupt_cache_rescans_all() -> void:
	_tja("a.tja")
	_tja("b.tja")
	_scan()
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string("{")
	f.close()
	var lib := SongLibrary.new()
	lib.begin(_root)
	assert_eq(lib.pending(), lib.total())
	while not lib.step(1_000_000):
		pass
	assert_eq(lib.rescanned(), lib.total())
	assert_eq(lib.total(), 2)
	assert_eq(lib.songs.size(), 2)
	assert_engine_error_count(0)


func test_wrong_version_or_shape_rescans_all() -> void:
	_tja("a.tja")
	_scan()
	for text in ['{"version": 99, "files": {}}', '[1]', '{"version": 1, "files": 5}', '{"version": 1, "files": {"a.tja": 3}}']:
		var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var lib := _scan()
		assert_eq(lib.rescanned(), 1, text)
		assert_eq(lib.songs.size(), 1, text)
	assert_engine_error_count(0)


func test_step_with_zero_budget_still_finishes() -> void:
	for i in 5:
		_tja("s%d.tja" % i)
	var lib := SongLibrary.new()
	lib.begin(_root)
	var calls := 0
	var done := false
	while not done and calls < 100:
		done = lib.step(0)
		calls += 1
	assert_true(done)
	assert_lte(calls, lib.total())
	assert_eq(lib.songs.size(), 5)
	assert_true(lib.step(0), "完成後再叫仍是 true")
	assert_eq(lib.songs.size(), 5)


func test_missing_root_gives_empty_library() -> void:
	var lib := SongLibrary.new()
	lib.begin(_tmp.path_join("nonexistent"))
	assert_true(lib.step(1_000_000))
	assert_eq(lib.boxes.size(), 0)
	assert_eq(lib.songs.size(), 0)
	assert_eq(lib.total(), 0)
	assert_engine_error_count(0)


func test_cache_is_written_via_tmp() -> void:
	_tja("a.tja")
	_scan()
	assert_true(FileAccess.file_exists(SongLibrary.cache_path))
	assert_false(FileAccess.file_exists(SongLibrary.cache_path + ".tmp"))


func test_songs_agree_with_song_filter() -> void:
	_tja("s.tja", "Agree", "Oni:8")
	var lib := _scan()
	var song := lib.songs[0]
	var records := {SongLibrary.chart_key(song, "oni"): {"plays": 1, "crown": "clear", "score": 1}}
	var f := SongFilter.default_filter()
	f["played"] = "played"
	assert_true(SongFilter.matching_courses(song, f, records).has("oni"))
	assert_true(SongFilter.matching_courses(song, f, {}).is_empty())
	var g := SongFilter.default_filter()
	g["text"] = "agree"
	assert_true(SongFilter.matches(song, g, {}))


func test_first_zero_budget_step_checks_exactly_one_file() -> void:
	for i in 4:
		_tja("s%d.tja" % i)
	var lib := SongLibrary.new()
	lib.begin(_root)
	assert_eq(lib.pending(), 4)
	assert_false(lib.step(0))
	assert_eq(lib.pending(), lib.total() - 1)
	assert_eq(lib.songs.size(), 0, "沒掃完不建清單")


func test_same_length_content_with_other_mtime_is_rescanned() -> void:
	_tja("a.tja", "AAA", "Oni:8")
	_scan()
	# 檔案系統 mtime 只到秒，真的等一秒會讓測試變慢又不穩：改快取裡那筆的 mtime 模擬「檔被換掉」
	_tja("a.tja", "BBB", "Oni:9")  # 長度相同
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	cache["files"]["a.tja"]["mtime"] = int(cache["files"]["a.tja"]["mtime"]) - 5
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()
	var lib := _scan()
	assert_eq(lib.rescanned(), 1)
	assert_eq(lib.songs[0]["title"], "BBB")
	assert_eq(lib.songs[0]["courses"]["oni"]["level"], 9)


func test_prefix_named_genre_folders_do_not_swallow_each_other() -> void:
	for d in ["A", "AB", "01 Pop", "01 Pop 2"]:
		_put(d.path_join("box.def"), "#TITLE:%s\n" % d)
		_tja(d.path_join("s.tja"), d)
	var lib := _scan()
	assert_eq(lib.boxes.size(), 4)
	for s in lib.songs:
		assert_eq(lib.boxes[s["box"]]["dir"], String(s["path"]).get_base_dir())
		assert_eq(lib.boxes[s["box"]]["songs"].size(), 1)


func test_root_that_walks_to_nothing_keeps_the_cache() -> void:
	# Android：Songs/ 在但讀不到（沒權限）時走目錄什麼都拿不到 → 這次曲庫是空的，快取不重寫（真的清空的根分不出來，一樣留著）
	_tja("a.tja")
	_tja("A/b.tja")
	_scan()
	var before := FileAccess.get_file_as_string(SongLibrary.cache_path)
	DirAccess.remove_absolute(_root.path_join("a.tja"))
	DirAccess.remove_absolute(_root.path_join("A/b.tja"))
	var lib := _scan()
	assert_eq(lib.songs.size(), 0, "這次曲庫是空的")
	assert_eq(FileAccess.get_file_as_string(SongLibrary.cache_path), before, "快取原封不動")
	assert_false(FileAccess.file_exists(SongLibrary.cache_path + ".tmp"))


func test_one_bad_cache_entry_only_drops_that_entry() -> void:
	_tja("a.tja", "A")
	_tja("b.tja", "B")
	_scan()
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	cache["files"]["b.tja"]["hash"] = 5   # 型別不對的一筆
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()
	var lib := _scan()
	assert_eq(lib.rescanned(), 1, "只重掃壞的那一筆，其餘照用快取")
	assert_eq(lib.songs.size(), 2)
	assert_eq(lib.songs[1]["title"], "B")
	var again: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	assert_eq(typeof(again["files"]["b.tja"]["hash"]), TYPE_STRING, "快取重寫、壞的那筆換成好的")
	assert_eq(_scan().rescanned(), 0)
	assert_engine_error_count(0)


func test_unreadable_file_is_retried_next_launch() -> void:
	_tja("a.tja", "A")
	_tja("b.tja", "B")
	var b := _root.path_join("b.tja")
	assert_eq(FileAccess.set_unix_permissions(b, 0), OK, "前提：改得了權限")
	if FileAccess.get_file_as_bytes(b).size() > 0:
		FileAccess.set_unix_permissions(b, 420)
		pass_test("以 root 執行讀得到 0 權限的檔，測不了")
		return
	var first := _scan()
	assert_eq(first.songs.size(), 1)
	assert_eq(first.skipped, 1)
	assert_eq(first.rescanned(), 2)
	var second := _scan()
	assert_eq(second.rescanned(), 1, "讀不到的那個每次啟動重試一次")
	assert_eq(second.skipped, 1)
	FileAccess.set_unix_permissions(b, 420)   # 權限回來，修改時間沒變
	var third := _scan()
	assert_eq(third.rescanned(), 1)
	assert_eq(third.songs.size(), 2, "讀得到了就列出來")
	assert_eq(third.skipped, 0)
	assert_eq(_scan().rescanned(), 0, "讀到之後照常靠快取")


# ---- 只從快取建（load_cached）與取消（cancelled）----

## 箱、未分類、CP932 的歌、沒音檔的歌、box.def 有說明：各種欄位都走過一次
func _mixed_tree() -> void:
	_put("B/box.def", "#TITLE:Bee\n#GENRE:アニメ\n#BOXEXPLANATION1:one\n#BOXEXPLANATION2:two\n")
	_tja("B/x/s2.tja", "S2", "Oni:7,Edit:9")
	_tja("B/s10.tja", "S10", "Easy:2")
	_put("A/Box.DEF", "#TITLEJA:エー\n#GENRE:J-POP\n")
	_tja("A/a.tja", "A", "Oni:8", "a.ogg")
	_put("A/a.ogg", "x")
	_tja("A/nowave.tja", "NoWave", "Oni:8", "")
	_tja("loose.tja", "Loose", "Oni:5", "loose.ogg")
	_put("loose.ogg", "x")
	_tja("nosound.tja", "NoSound", "Oni:3", "gone.ogg")
	_put_bytes("sjis.tja", SjisChart.cp932())   # CP932 的歌：照常列出（以前這裡是「需轉碼」被略過的那一首）


func _assert_same_library(got: SongLibrary, want: SongLibrary) -> void:
	assert_eq(got.boxes.size(), want.boxes.size(), "箱數")
	for i in mini(got.boxes.size(), want.boxes.size()):
		for k: String in want.boxes[i]:
			assert_eq(got.boxes[i][k], want.boxes[i][k], "boxes[%d].%s" % [i, k])
	assert_eq(got.songs.size(), want.songs.size(), "歌數")
	for i in mini(got.songs.size(), want.songs.size()):
		for k: String in want.songs[i]:
			assert_eq(got.songs[i][k], want.songs[i][k], "songs[%d].%s" % [i, k])
			assert_eq(typeof(got.songs[i][k]), typeof(want.songs[i][k]), "songs[%d].%s 的型別" % [i, k])
	assert_eq(got.skipped, want.skipped, "skipped")
	assert_true(got.boxes == want.boxes and got.songs == want.songs, "整份相等（AppMain 用 == 判斷要不要重整）")


func test_load_cached_matches_full_scan_field_by_field() -> void:
	_mixed_tree()
	var full := _scan()
	assert_eq(full.skipped, 0, "前提：CP932 不再算 skipped（skipped != 0 的欄位比對這條不再涵蓋；讀不到的檔要 chmod，root 測不了）")
	assert_true(full.songs.any(func(x: Dictionary) -> bool: return x["title"] == "テスト曲"), "前提：CP932 解出的曲名也走快取比對")
	assert_eq(full.boxes[-1]["title"], SongLibrary.UNSORTED, "前提：有未分類箱")
	assert_eq(full.boxes[1]["explain"], PackedStringArray(["one", "two"]), "前提：箱說明")
	var audio := full.songs.map(func(s: Dictionary) -> bool: return s["has_audio"])
	assert_true(audio.has(true) and audio.has(false), "前提：有音檔與沒音檔的歌都有")
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root))
	_assert_same_library(cached, full)
	assert_eq(cached.find("B/s10.tja"), full.find("B/s10.tja"))
	assert_eq(cached.abs_path(cached.songs[0]), full.abs_path(full.songs[0]))
	assert_eq(cached.pending(), 0)
	assert_engine_error_count(0)


func test_load_cached_does_not_touch_songs_root() -> void:
	_mixed_tree()
	var full := _scan()
	WavFixture.rm_rf(_root)   # 同一個根（快取記的）、但磁碟上整個不見
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root), "根不存在也照建（沒去看磁碟）")
	_assert_same_library(cached, full)
	assert_engine_error_count(0)


func test_load_cached_matches_rescanned_headers() -> void:
	# 重掃過的那筆（header 直接來自 TjaHeader、沒經過 JSON）與快取讀回的要逐欄相等，不然比對會一直說「變了」
	_mixed_tree()
	_scan()
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	for p: String in cache["files"]:
		cache["files"][p]["mtime"] = 1   # 全部對不上 → 全部重掃
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()
	var full := _scan()
	assert_eq(full.rescanned(), full.total(), "前提：全部重掃")
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root))
	_assert_same_library(cached, full)


func test_load_cached_rejects_missing_old_or_boxless_cache() -> void:
	_tja("a.tja")
	var lib := SongLibrary.new()
	assert_false(lib.load_cached(_root), "沒有快取")
	_scan()
	var good := FileAccess.get_file_as_string(SongLibrary.cache_path)
	var cache: Dictionary = JSON.parse_string(good)
	var texts := {}
	var v1 := cache.duplicate(true)
	v1["version"] = 1
	v1.erase("boxes")
	texts["v1"] = JSON.stringify(v1)
	var no_boxes := cache.duplicate(true)
	no_boxes.erase("boxes")
	texts["沒有 boxes"] = JSON.stringify(no_boxes)
	var old_ver := cache.duplicate(true)
	old_ver["version"] = 1
	texts["舊版本號"] = JSON.stringify(old_ver)
	var no_audio := cache.duplicate(true)
	no_audio["files"]["a.tja"].erase("has_audio")
	texts["缺 has_audio"] = JSON.stringify(no_audio)
	texts["壞檔"] = "{"
	for k: String in texts:
		var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
		f.store_string(texts[k])
		f.close()
		var l := SongLibrary.new()
		assert_false(l.load_cached(_root), k)
		assert_eq(l.songs.size(), 0, k)
		assert_eq(l.boxes.size(), 0, k)
	var f2 := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f2.store_string(good)
	f2.close()
	assert_true(SongLibrary.new().load_cached(_root), "原本那份收")
	assert_engine_error_count(0)


func test_v1_cache_is_reused_for_compare_and_rewritten() -> void:
	_tja("a.tja")
	_tja("b.tja")
	_scan()
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	cache["version"] = 1
	cache.erase("boxes")
	for p: String in cache["files"]:
		cache["files"][p].erase("has_audio")
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()
	var lib := _scan()
	assert_eq(lib.rescanned(), 0, "v1 的大小／修改時間照用，不重掃檔頭")
	var again: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	assert_eq(int(again["version"]), SongLibrary.CACHE_VERSION, "重寫成新版")
	assert_true(SongLibrary.new().load_cached(_root))


func test_box_def_change_alone_rewrites_cache() -> void:
	_put("A/box.def", "#TITLE:Old\n")
	_tja("A/s.tja")
	_scan()
	_put("A/box.def", "#TITLE:New\n")
	var lib := _scan()
	assert_eq(lib.rescanned(), 0, "前提：tja 沒變")
	assert_eq(lib.boxes[0]["title"], "New")
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root))
	assert_eq(cached.boxes[0]["title"], "New", "快取跟著寫了")


func test_audio_change_alone_rewrites_cache() -> void:
	_tja("s.tja", "S", "Oni:8", "s.ogg")
	_scan()
	var c0 := SongLibrary.new()
	c0.load_cached(_root)
	assert_false(c0.songs[0]["has_audio"], "前提：沒音檔")
	_put("s.ogg", "x")
	var lib := _scan()
	assert_eq(lib.rescanned(), 0, "前提：tja 沒變")
	assert_true(lib.songs[0]["has_audio"])
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root))
	assert_true(cached.songs[0]["has_audio"], "快取跟著寫了")


func test_cancel_before_begin_walks_nothing() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja")
	_tja("b.tja")
	var lib := SongLibrary.new()
	lib.cancelled = true
	lib.begin(_root)
	assert_eq(lib.total(), 0, "_walk 一進來就收手")
	assert_false(lib.step(1_000_000), "取消的一輪不算完成")
	assert_false(FileAccess.file_exists(SongLibrary.cache_path), "沒寫快取")


func test_cancel_mid_step_stops_without_building_or_writing() -> void:
	_tja("a.tja")
	_tja("b.tja")
	_tja("c.tja")
	_scan()
	var before := FileAccess.get_file_as_string(SongLibrary.cache_path)
	DirAccess.remove_absolute(_root.path_join("c.tja"))
	_tja("d.tja")
	var lib := SongLibrary.new()
	lib.begin(_root)
	assert_false(lib.step(0), "前提：一個檔一步")
	var left := lib.pending()
	lib.cancelled = true
	assert_false(lib.step(1_000_000))
	assert_eq(lib.pending(), left, "取消後一個檔都不再看")
	assert_eq(lib.songs.size(), 0, "沒建清單")
	assert_eq(FileAccess.get_file_as_string(SongLibrary.cache_path), before, "快取原封不動")


func test_cancel_during_build_stops_and_does_not_write() -> void:
	_put("A/box.def", "#TITLE:Old\n")
	_tja("A/s.tja")
	_tja("A/t.tja")
	_scan()
	_put("A/box.def", "#TITLE:New\n")   # 沒取消的話這一輪會重寫快取
	var before := FileAccess.get_file_as_string(SongLibrary.cache_path)
	var lib := CancelInBuild.new()
	lib.begin(_root)
	assert_false(lib.step(1_000_000), "取消的一輪不算完成")
	assert_eq(lib.audio_calls, 1, "取消後下一首就不再查")
	assert_eq(FileAccess.get_file_as_string(SongLibrary.cache_path), before, "快取原封不動")


func test_load_cached_rejects_empty_library() -> void:
	# 空的 Songs/ 開過一次就有一份 0 首的快取：之後放了歌不可以直接進空的選曲
	var first := _scan()
	assert_eq(first.songs.size(), 0)
	assert_true(FileAccess.file_exists(SongLibrary.cache_path), "前提：空快取寫出來了")
	_tja("a.tja")
	var lib := SongLibrary.new()
	assert_false(lib.load_cached(_root))
	assert_eq(lib.songs.size(), 0)


func test_load_cached_rejects_cache_of_other_root() -> void:
	_tja("a.tja")
	_scan()
	var other := _tmp.path_join("Other")
	DirAccess.make_dir_recursive_absolute(other)
	var lib := SongLibrary.new()
	assert_false(lib.load_cached(other), "快取是別的根的")
	assert_eq(lib.songs.size(), 0)
	assert_true(SongLibrary.new().load_cached(_root + "/"), "同一個根（尾巴的 / 不算）照收")


func test_name_less_is_a_total_order() -> void:
	var a := ["p 1/s.tja", "p 01/s.tja", "P 1/s.tja", "a10", "a9"]
	var b := a.duplicate()
	b.reverse()
	a.sort_custom(SongLibrary.name_less)
	b.sort_custom(SongLibrary.name_less)
	assert_eq(a, b, "輸入順序不同，排出來一樣")
	assert_eq(a.slice(0, 2), ["a9", "a10"], "仍是自然序")


func test_tied_names_build_the_same_from_cache_and_disk() -> void:
	# a1／a01、Box 1／Box 01／box 2 在 naturalnocasecmp_to 下平手：begin（走目錄的順序）與 load_cached（快取 JSON 的鍵，碼位序）
	# 要排出一樣的清單。形狀照重現用的曲庫（540 首；小的時候 sort 碰巧穩定，測不出來）
	for n in 40:
		_tja("t %d.tja" % n, "t")
		_tja("t %02d.tja" % n, "t")
	for g: String in ["Box 1", "Box 01", "Box 001", "box 2", "Box 02", "x 1", "x 01"]:
		if g.to_lower().begins_with("b"):
			_put(g.path_join("box.def"), "#TITLE:%s\n" % g)
		for n in 20:
			_tja(g.path_join("s %d.tja" % n), "s")
			_tja(g.path_join("s %02d.tja" % n), "s")
			_tja(g.path_join("d %d" % (n % 3)).path_join("s %d.tja" % n), "s")
			_tja(g.path_join("d %02d" % (n % 3)).path_join("s %02d.tja" % n), "s")
	var full := _scan()
	var cached := SongLibrary.new()
	assert_true(cached.load_cached(_root))
	assert_eq(cached.boxes.map(func(b: Dictionary) -> String: return b["dir"]), full.boxes.map(func(b: Dictionary) -> String: return b["dir"]))
	assert_true(cached.songs == full.songs and cached.boxes == full.boxes, "快取建的與磁碟建的相等")
	var again := SongLibrary.new()
	assert_true(again.verify(_root) >= 0)
	assert_true(again.songs == cached.songs and again.boxes == cached.boxes, "再比對一次仍相等（不會每次都判成有變）")


func test_cancel_mid_walk_stops_listing() -> void:
	for i in 5:
		_tja("d%d/s.tja" % i)
	var lib := WalkCancel.new()
	lib.cancel_at = 3   # 根、第一個資料夾走完，第二個資料夾進來時取消
	lib.begin(_root)
	assert_eq(lib.total(), 1, "取消之後不再列目錄（只拿到第一個資料夾的檔）")
	assert_false(lib.step(1_000_000))


func test_instance_keeps_cache_path_from_construction() -> void:
	# 背景執行緒不讀 static cache_path：路徑在主執行緒建實例時就定了
	_tja("a.tja")
	var mine := SongLibrary.cache_path
	var lib := SongLibrary.new()
	SongLibrary.cache_path = _tmp.path_join("elsewhere.json")
	assert_true(lib.verify(_root) >= 0)
	SongLibrary.cache_path = mine
	assert_true(FileAccess.file_exists(mine), "寫到建實例時的路徑")
	assert_false(FileAccess.file_exists(_tmp.path_join("elsewhere.json")), "不讀之後改過的 static")


## 快取的 root 改成 v（null＝拿掉這欄），其餘不動
func _set_cache_root(v: Variant) -> void:
	var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
	if v == null:
		cache.erase("root")
	else:
		cache["root"] = v
	var f := FileAccess.open(SongLibrary.cache_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(cache))
	f.close()


func test_cache_with_other_or_missing_root_is_rewritten() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja")
	_tja("b.tja")
	_scan()
	for v: Variant in ["/somewhere/else", null]:
		_set_cache_root(v)
		assert_false(SongLibrary.new().load_cached(_root), "前提：%s → 不收" % v)
		var lib := _scan()
		assert_eq(lib.rescanned(), 0, "%s：內容沒變、不重掃檔頭" % v)
		var cache: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SongLibrary.cache_path))
		assert_eq(cache.get("root"), _root, "%s：快取重寫、root 是現在的根" % v)
		assert_true(SongLibrary.new().load_cached(_root), "%s：之後 load_cached 收" % v)
