extends GutTest

# ZipImportPlan（zip 匯入的 entry 分類，純函式）：不安全路徑、資料夾／隱藏／型別過濾、曲庫與散歌兩種形狀的目的地。


func _dsts(r: Dictionary) -> Array:
	return r["files"].map(func(f): return f["dst"])


func _why(r: Dictionary, src: String) -> String:
	for s: Dictionary in r["skipped"]:
		if s["src"] == src:
			return s["why"]
	return ""


func test_normalize() -> void:
	assert_eq(ZipImportPlan.normalize("a\\b/./c.tja"), "a/b/c.tja")
	assert_eq(ZipImportPlan.normalize("a//b.tja"), "a/b.tja")
	for bad in ["../x.tja", "a/../../x.tja", "a/../b.tja", "/abs/x.tja", "C:/x.tja", "c:\\x\\y.tja"]:
		assert_eq(ZipImportPlan.normalize(bad), "", bad)


func test_unsafe_entries_dropped() -> void:   # .. 與絕對路徑被丟掉
	var r := ZipImportPlan.classify(PackedStringArray(["../evil.tja", "/abs/x.tja", "C:/x.ogg", "S/../../y.tja", "S/s.tja"]), "")
	assert_eq(_dsts(r), ["S/s.tja"])
	for s in ["../evil.tja", "/abs/x.tja", "C:/x.ogg", "S/../../y.tja"]:
		assert_eq(_why(r, s), "unsafe", s)


func test_dirs_hidden_and_type_skipped() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["S/", "S/s.tja", "S/s.OGG", "S/b.Mp3", "S/c.wav", "__MACOSX/S/._s.ogg",
		"S/.DS_Store", ".git/x.tja", "S/readme.txt", "S/movie.mp4", "S/bg.png", "S/x.flac"]), "")
	assert_eq(_dsts(r), ["S/s.tja", "S/s.OGG", "S/b.Mp3", "S/c.wav"])
	assert_eq(r["files"].map(func(f): return f["kind"]), ["tja", "audio", "audio", "audio"])
	assert_eq(_why(r, "S/"), "dir")
	for s in ["__MACOSX/S/._s.ogg", "S/.DS_Store", ".git/x.tja"]:
		assert_eq(_why(r, s), "hidden", s)
	for s in ["S/readme.txt", "S/movie.mp4", "S/bg.png", "S/x.flac"]:
		assert_eq(_why(r, s), "type", s)


func test_backslash_names() -> void:
	assert_eq(_dsts(ZipImportPlan.classify(PackedStringArray(["S\\s.tja", "S\\s.ogg"]), "")), ["S/s.tja", "S/s.ogg"])


func test_loose_single_folder_goes_under_chosen_box() -> void:   # 樣本 zip
	var n := PackedStringArray(["Test Song/Test Song.tja",
		"Test Song/Test Song.ogg", "Test Song/Test Song_-_info.txt"])
	var r := ZipImportPlan.classify(n, "01 Pop")
	assert_eq(r["shape"], "loose")
	assert_eq(_dsts(r), ["01 Pop/Test Song/Test Song.tja", "01 Pop/Test Song/Test Song.ogg"])
	assert_eq(_dsts(ZipImportPlan.classify(n, ""))[0], "Test Song/Test Song.tja")


func test_loose_unit_is_topmost_tja_folder() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["pack/A/a.tja", "pack/A/a.ogg", "pack/A/sub/b.tja", "pack/B/b.tja", "pack/notes/x.ogg"]), "Box")
	assert_eq(_dsts(r), ["Box/A/a.tja", "Box/A/a.ogg", "Box/A/sub/b.tja", "Box/B/b.tja"])
	assert_eq(_why(r, "pack/notes/x.ogg"), "no_unit")


func test_loose_unit_topmost_regardless_of_entry_order() -> void:   # 深的 tja 先出現也不能當單位
	var r := ZipImportPlan.classify(PackedStringArray(["pack/A/sub/b.tja", "pack/A/a.tja"]), "Box")
	assert_eq(_dsts(r), ["Box/A/sub/b.tja", "Box/A/a.tja"])


func test_tja_at_zip_root_makes_one_folder() -> void:   # zip 根目錄直接放 tja
	var r := ZipImportPlan.classify(PackedStringArray(["b.tja", "a.tja", "a.ogg", "sub/c.ogg"]), "")
	assert_eq(r["shape"], "loose")
	assert_eq(_dsts(r), ["a/b.tja", "a/a.tja", "a/a.ogg", "a/sub/c.ogg"])


func test_wrapper_box_merges_into_genre_boxes() -> void:   # 真的譜面庫 master.zip 的頂層結構
	var r := ZipImportPlan.classify(PackedStringArray(["pack/box.def", "pack/.gitattributes", "pack/.gitignore", "pack/README.md",
		"pack/tjavalidator.py", "pack/x.png", "pack/01 Pop/box.def", "pack/01 Pop/360/360.tja", "pack/01 Pop/360/360.ogg",
		"pack/02 Anime/box.def", "pack/02 Anime/a/a.tja", "pack/02 Anime/a/a.ogg"]), "Ignored")
	assert_eq(r["shape"], "library")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/360/360.tja", "01 Pop/360/360.ogg", "02 Anime/box.def", "02 Anime/a/a.tja", "02 Anime/a/a.ogg"])
	assert_eq(r["files"][0]["kind"], "def")
	assert_eq(_why(r, "pack/box.def"), "root_def")
	for s in ["pack/README.md", "pack/tjavalidator.py", "pack/x.png"]:
		assert_eq(_why(r, s), "type", s)
	for s in ["pack/.gitattributes", "pack/.gitignore"]:
		assert_eq(_why(r, s), "hidden", s)


func test_two_outer_boxes_one_nested_not_split() -> void:   # 最外層的箱不只一個：照舊，曲庫根＝zip 根
	var r := ZipImportPlan.classify(PackedStringArray(["A/box.def", "A/x/box.def", "A/x/s/s.tja", "B/box.def", "B/t/t.tja"]), "")
	assert_eq(_dsts(r), ["A/box.def", "A/x/box.def", "A/x/s/s.tja", "B/box.def", "B/t/t.tja"])


func test_single_outer_box_without_inner_box_stays_one_box() -> void:
	assert_eq(_dsts(ZipImportPlan.classify(PackedStringArray(["Pop/box.def", "Pop/s/s.tja"]), "")), ["Pop/box.def", "Pop/s/s.tja"])


func test_double_wrapped_outer_box_merges() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["wrap/pack/box.def", "wrap/pack/01 Pop/box.def", "wrap/pack/01 Pop/s/s.tja"]), "")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/s/s.tja"])
	assert_eq(_why(r, "wrap/pack/box.def"), "root_def")


func test_song_directly_in_outer_box_lands_at_library_root() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["pack/box.def", "pack/01 Pop/box.def", "pack/01 Pop/s/s.tja", "pack/loose/l.tja"]), "")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/s/s.tja", "loose/l.tja"])


func test_files_outside_merged_outer_box_are_outside() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["pack/box.def", "pack/01 Pop/box.def", "pack/01 Pop/s/s.tja", "other/o.tja"]), "")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/s/s.tja"])
	assert_eq(_why(r, "other/o.tja"), "outside")


func test_library_without_wrapper() -> void:
	assert_eq(_dsts(ZipImportPlan.classify(PackedStringArray(["01 Pop/box.def", "01 Pop/x/x.tja"]), "")), ["01 Pop/box.def", "01 Pop/x/x.tja"])


func test_single_outer_box_with_inner_box_is_library_root() -> void:   # 唯一的外層箱底下有箱 → 曲庫根就是它自己
	var r := ZipImportPlan.classify(PackedStringArray(["lib/A/box.def", "lib/A/B/box.def", "lib/A/B/x.tja"]), "")
	assert_eq(_dsts(r), ["B/box.def", "B/x.tja"])
	assert_eq(_why(r, "lib/A/box.def"), "root_def")


func test_library_root_tie_picks_first_sorted() -> void:   # 同深度多個箱：取字串排序第一個的上一層
	var r := ZipImportPlan.classify(PackedStringArray(["b/Z/box.def", "b/Z/z/z.tja", "a/Y/box.def", "a/Y/y/y.tja"]), "")
	assert_eq(r["shape"], "library")
	assert_eq(_dsts(r), ["Y/box.def", "Y/y/y.tja"])
	assert_eq(_why(r, "b/Z/box.def"), "outside")
	assert_eq(_why(r, "b/Z/z/z.tja"), "outside")


func test_box_def_only_at_zip_root_is_loose() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["box.def", "S/s.tja"]), "Box")
	assert_eq(r["shape"], "loose")
	assert_eq(_why(r, "box.def"), "root_def")
	assert_eq(_dsts(r), ["Box/S/s.tja"])


func test_library_root_box_def_skipped() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["box.def", "01 Pop/box.def", "01 Pop/x/x.tja"]), "")
	assert_eq(r["shape"], "library")
	assert_eq(_why(r, "box.def"), "root_def")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/x/x.tja"])


func test_both_shapes_in_one_zip_keep_original_paths() -> void:   # 兩種形狀混在一包
	var r := ZipImportPlan.classify(PackedStringArray(["01 Pop/box.def", "01 Pop/x/x.tja", "Loose/y.tja", "Loose/y.ogg"]), "Box")
	assert_eq(r["shape"], "library")
	assert_eq(_dsts(r), ["01 Pop/box.def", "01 Pop/x/x.tja", "Loose/y.tja", "Loose/y.ogg"])


func test_library_files_outside_root() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["pack/01 Pop/box.def", "pack/01 Pop/x/x.tja", "other.tja"]), "")
	assert_eq(_why(r, "other.tja"), "outside")


func test_no_tja_is_none() -> void:
	assert_eq(ZipImportPlan.classify(PackedStringArray(["a/readme.txt", "a/x.ogg"]), "")["shape"], "none")
	assert_eq(ZipImportPlan.classify(PackedStringArray(["01 Pop/box.def"]), "")["shape"], "none")
	assert_eq(ZipImportPlan.classify(PackedStringArray(), "")["shape"], "none")


func test_non_ascii_and_mojibake_names_pass_through() -> void:
	assert_eq(_dsts(ZipImportPlan.classify(PackedStringArray(["日本語/曲.tja", "û╝æOâeâXâg/x.tja"]), "")), ["日本語/曲.tja", "û╝æOâeâXâg/x.tja"])


# 真實歌曲包有上千首：分類不能對每個 entry 重掃整包（曾是 O(n²) 以上）。時間上限放寬，主要擋數量級。
func test_loose_scales_to_1000_songs() -> void:
	var n := PackedStringArray()
	for i in 1000:
		n.append("pack/s%04d/s%04d.tja" % [i, i])
		n.append("pack/s%04d/s%04d.ogg" % [i, i])
		n.append("pack/s%04d/info.txt" % i)
	var t := Time.get_ticks_msec()
	var r := ZipImportPlan.classify(n, "Box")
	var ms := Time.get_ticks_msec() - t
	gut.p("loose 1000 songs: %d ms" % ms)
	assert_eq(r["shape"], "loose")
	assert_eq(r["files"].size(), 2000)
	assert_eq(r["skipped"].size(), 1000)
	assert_eq(r["files"][0]["dst"], "Box/s0000/s0000.tja")
	assert_lt(ms, 2000)


func test_library_scales_to_3000_songs_in_8_boxes() -> void:
	var n := PackedStringArray()
	for b in 8:
		n.append("pack/%02d box/box.def" % b)
		for i in 375:
			n.append("pack/%02d box/s%03d/s%03d.tja" % [b, i, i])
			n.append("pack/%02d box/s%03d/s%03d.ogg" % [b, i, i])
	var t := Time.get_ticks_msec()
	var r := ZipImportPlan.classify(n, "")
	var ms := Time.get_ticks_msec() - t
	gut.p("library 3000 songs: %d ms" % ms)
	assert_eq(r["shape"], "library")
	assert_eq(r["files"].size(), 6008)
	assert_eq(r["files"][0]["dst"], "00 box/box.def")
	assert_lt(ms, 2000)


# Godot 的 get_base_dir() 把 "x:/" 當磁碟前綴（"Foo:/" 的上一層還是 "Foo:/"）；自己切 "/" 才會終止。
func test_colon_slash_dir_names_terminate_and_classify() -> void:
	var r := ZipImportPlan.classify(PackedStringArray(["Foo:/s/a.tja", "Foo:/s/a.ogg", "Foo:/s/sub/b.tja", "Foo:/t.txt"]), "Box")
	assert_eq(r["shape"], "loose")
	assert_eq(_dsts(r), ["Box/s/a.tja", "Box/s/a.ogg", "Box/s/sub/b.tja"])
	assert_eq(_why(r, "Foo:/t.txt"), "type")
	assert_eq(_dsts(ZipImportPlan.classify(PackedStringArray(["Foo:/s/a.tja"]), "Box")), ["Box/s/a.tja"])


func test_colon_slash_box_dir_in_library() -> void:   # 這裡曾錯判 outside；箱是 x/Pop:/b、曲庫根是 x/Pop:
	var r := ZipImportPlan.classify(PackedStringArray(["x/Pop:/b/box.def", "x/Pop:/b/c.tja"]), "")
	assert_eq(r["shape"], "library")
	assert_eq(_dsts(r), ["b/box.def", "b/c.tja"])
