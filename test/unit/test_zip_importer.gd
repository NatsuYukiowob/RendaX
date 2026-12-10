extends GutTest

# ZipImporter：zip 分析與寫入曲庫（目的檔、LFS 指標、相同不重寫、.part 改名、取消／空間／寫入失敗、結果字樣）。

const TJA := "TITLE:T\nWAVE:s.ogg\nCOURSE:Oni\nLEVEL:8\n#START\n1,\n#END\n"
const LFS := ZipImporter.LFS_HEAD + "\noid sha256:abc\nsize 9\n"

## _file_done 第一次呼叫就設 cancelled
class CancelAfter extends ZipImporter:
	func _file_done(_dst: String) -> void:
		cancelled = true


class NoSpace extends ZipImporter:
	func _space_left(_dir: String) -> int:
		return 0


## 指定的目的檔寫不進去（模擬建資料夾／開檔／改名失敗，不經引擎錯誤）
class FailStore extends ZipImporter:
	var fail_suffix := ""

	func _store(target: String, data: PackedByteArray) -> bool:
		if target.ends_with(fail_suffix):
			return false
		return super(target, data)


var _tmp := ""
var _songs := ""


func before_each() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_zip_importer_%d" % Time.get_ticks_usec())
	_songs = _tmp.path_join("Songs")   # 不先建：匯入要自己建


func after_each() -> void:
	WavFixture.rm_rf(_tmp)


func _zip(zname: String, entries: Dictionary) -> String:
	var p := _tmp.path_join("zips").path_join(zname)
	ZipFixture.make(p, entries)
	return p


func _put_abs(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _put(rel: String, text: String) -> void:
	_put_abs(_songs.path_join(rel), text)


func _run(paths: Array, box := "", im: ZipImporter = null) -> ZipImporter:
	if im == null:
		im = ZipImporter.new()
	im.analyze(PackedStringArray(paths))
	im.write(_songs, box)
	return im


func _read(rel: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_songs.path_join(rel))


func _with(base: Dictionary, over: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(over, true)
	return d


## Songs 底下所有檔（相對路徑，排序）
func _all_files(rel := "") -> Array:
	var out := []
	var da := DirAccess.open(_songs.path_join(rel) if rel != "" else _songs)
	if da == null:
		return out
	for f in da.get_files():
		out.append(rel.path_join(f) if rel != "" else f)
	for d in da.get_directories():
		out.append_array(_all_files(rel.path_join(d) if rel != "" else d))
	out.sort()
	return out


func test_loose_zip_into_chosen_box_creates_songs_root() -> void:
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG", "S/info.txt": "x"})], "Box")
	assert_eq(_read("Box/S/s.tja").get_string_from_utf8(), TJA)
	assert_eq(_read("Box/S/s.ogg").get_string_from_utf8(), "OGG")
	assert_false(FileAccess.file_exists(_songs.path_join("Box/S/info.txt")))
	assert_eq(im.result, {"added": 1, "written": 2, "same": 0, "lfs_songs": 0, "open_failed": 0, "no_songs": 0, "stop": "", "unreadable": 0})
	assert_eq([im.done, im.total], [2, 2])


func test_overwrite_keeps_neighbours() -> void:   # 覆蓋不刪旁邊的檔
	_put("S/s.tja", "OLD"); _put("S/mine.ogg", "MINE"); _put("S/s.ogg", "OLDOGG")
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})])
	assert_eq(_read("S/s.tja").get_string_from_utf8(), TJA)
	assert_eq(_read("S/mine.ogg").get_string_from_utf8(), "MINE")
	assert_eq([im.result["added"], im.result["written"]], [0, 2])


func test_identical_reimport_writes_nothing() -> void:   # 內容相同不重寫
	var z := _zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})
	_run([z])
	for rel in ["S/s.tja", "S/s.ogg"]:
		OS.execute("touch", ["-d", "@1000000000", _songs.path_join(rel)])   # 秒級 mtime：先撥回去，同一秒重寫也抓得到
	var im := _run([z])
	assert_eq([im.result["written"], im.result["same"], im.result["added"]], [0, 2, 0])
	for rel in ["S/s.tja", "S/s.ogg"]:
		assert_eq(FileAccess.get_modified_time(_songs.path_join(rel)), 1000000000, rel)


func test_lfs_pointer_never_overwrites_real_audio() -> void:
	_put("S/s.ogg", "REAL"); _put("S/s.tja", "OLD")
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": LFS})])
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "REAL")
	assert_eq(_read("S/s.tja").get_string_from_utf8(), TJA, "手機上有真音檔：譜面照常更新")
	assert_eq(im.result["lfs_songs"], 0)


func test_lfs_pointer_without_local_audio_skips_whole_song() -> void:
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": LFS, "T/t.tja": TJA.replace("s.ogg", "t.ogg"), "T/t.ogg": "OGG"})])
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.tja")))
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.ogg")))
	assert_true(FileAccess.file_exists(_songs.path_join("T/t.tja")))
	assert_eq([im.result["lfs_songs"], im.result["added"]], [1, 1])


func test_audio_written_before_tja_and_cancel_keeps_written() -> void:   # 取消後已寫的留著
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})], "", CancelAfter.new())
	assert_true(FileAccess.file_exists(_songs.path_join("S/s.ogg")))
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.tja")))
	assert_eq(im.result["stop"], "cancelled")


func test_no_part_left_and_old_part_overwritten() -> void:   # 中斷留下的舊 .part（比新內容長）被這次的寫入直接蓋掉
	_put("S/s.ogg.part", "STALE-AND-LONGER-THAN-NEW")
	_run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})])
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "OGG")
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.ogg.part")))
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.tja.part")))


func test_space_shortage_stops_before_writing() -> void:
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})], "", NoSpace.new())
	assert_eq([im.result["stop"], im.result["written"]], ["space", 0])
	assert_eq(_all_files(), [])


func test_write_failure_stops_and_keeps_written() -> void:
	_put("Blocked/keep.txt", "mine")
	var im := FailStore.new()
	im.fail_suffix = "Blocked/b.tja"
	_run([_zip("a.zip", {"A/a.tja": TJA.replace("s.ogg", "a.ogg"), "A/a.ogg": "OGG", "Blocked/b.tja": TJA, "Z/z.tja": TJA})], "", im)
	assert_eq(im.result["stop"], "write")
	assert_true(FileAccess.file_exists(_songs.path_join("A/a.tja")), "失敗前寫好的留著")
	assert_false(FileAccess.file_exists(_songs.path_join("Z/z.tja")), "失敗後不再往下寫")
	assert_eq(_read("Blocked/keep.txt").get_string_from_utf8(), "mine")
	assert_eq(ZipImporter.result_lines(im.result)[0], "書き込めませんでした")


func test_bad_zip_among_good_ones_is_counted_and_others_import() -> void:
	var html := _tmp.path_join("zips/html.zip"); _put_abs(html, "<html>404</html>")
	var empty := _tmp.path_join("zips/empty.zip"); _put_abs(empty, "")
	var im := _run([html, _zip("a.zip", {"S/s.tja": TJA}), empty, _zip("n.zip", {"r/readme.txt": "x"})])
	assert_eq([im.result["open_failed"], im.result["no_songs"], im.result["added"]], [2, 1, 1])


func test_library_zip_and_loose_zip_together() -> void:
	var lib := _zip("lib.zip", {"pack/01 Pop/box.def": "#TITLE:Pop", "pack/01 Pop/x/x.tja": TJA})
	var loose := _zip("one.zip", {"Y/y.tja": TJA})
	var im := ZipImporter.new()
	im.analyze(PackedStringArray([lib, loose]))
	assert_true(im.needs_box())
	assert_true(im.has_songs())
	im.write(_songs, "01 Pop")
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/x/x.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/Y/y.tja")))
	var only_lib := ZipImporter.new()
	only_lib.analyze(PackedStringArray([lib]))
	assert_false(only_lib.needs_box(), "全是曲庫形狀不問")


func test_utf8_names_written_verbatim() -> void:
	_run([_zip("a.zip", {"日本語/曲.tja": TJA})])
	assert_true(FileAccess.file_exists(_songs.path_join("日本語/曲.tja")))


func test_unsafe_entry_in_real_zip_not_written() -> void:   # test_zip_fixture 的探測確認 "../evil.tja" 進得了 zip
	var im := _run([_zip("a.zip", {"../evil.tja": TJA, "S/s.tja": TJA})])
	assert_false(FileAccess.file_exists(_tmp.path_join("evil.tja")))
	assert_eq(_all_files(), ["S/s.tja"])
	assert_eq(im.total, 1)


func test_unsafe_box_dir_cannot_escape_songs_root() -> void:   # 呼叫端給了帶 ".." 的箱名也不寫到曲庫外
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})], "../Evil")
	assert_false(DirAccess.dir_exists_absolute(_tmp.path_join("Evil")))
	assert_eq(_all_files(), [])
	assert_eq(im.result["written"], 0)


func test_zero_byte_audio_entry_leaves_existing_file_alone() -> void:
	_put("S/s.ogg", "GOOD")
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": PackedByteArray()})])
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "GOOD")
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.ogg.part")))
	assert_eq(im.result["stop"], "", "讀不到不停止匯入")
	assert_eq(_read("S/s.tja").get_string_from_utf8(), TJA, "其他檔照常寫")
	assert_eq(im.empty_skipped, ["S/s.ogg"] as Array[String])
	assert_eq(im.done, im.total)


func test_zero_byte_tja_entry_leaves_existing_file_alone() -> void:
	_put("S/s.tja", "OLD")
	var im := _run([_zip("a.zip", {"S/s.tja": PackedByteArray(), "S/s.ogg": "OGG"})])
	assert_eq(_read("S/s.tja").get_string_from_utf8(), "OLD")
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "OGG")
	assert_eq([im.result["stop"], im.result["added"], im.result["written"]], ["", 0, 1])


func test_zip_with_box_def_but_no_tja_writes_nothing() -> void:
	var im := _run([_zip("a.zip", {"X/box.def": "#TITLE:x", "X/a.ogg": "OGG"})])
	assert_eq(_all_files(), [])
	assert_eq([im.total, im.done, im.result["no_songs"], im.result["written"]], [0, 0, 1, 0])
	assert_eq(ZipImporter.result_lines(im.result), PackedStringArray(["zip に曲が見つかりません"]))


func test_colon_in_folder_name_loose_and_library() -> void:   # 路徑自己切：不交給會解讀 ":/" 的 Godot 路徑函式
	var loose := _run([_zip("l.zip", {"Pop:/s/a.tja": TJA, "Pop:/s/a.ogg": "OGG"})], "Pop:")
	assert_eq(_read("Pop:/s/a.tja").get_string_from_utf8(), TJA)
	assert_eq(_read("Pop:/s/a.ogg").get_string_from_utf8(), "OGG")
	assert_eq(loose.result["added"], 1)
	var lib := _run([_zip("b.zip", {"x/Rock:/box.def": "#TITLE:R", "x/Rock:/q/a.tja": TJA, "x/Rock:/q/a.ogg": "OGG"})])
	assert_eq(_read("Rock:/q/a.tja").get_string_from_utf8(), TJA)
	assert_eq(_read("Rock:/q/a.ogg").get_string_from_utf8(), "OGG")
	assert_eq(lib.result["added"], 1)
	assert_eq(_all_files(), ["Pop:/s/a.ogg", "Pop:/s/a.tja", "Rock:/box.def", "Rock:/q/a.ogg", "Rock:/q/a.tja"])


func test_lfs_pairing_for_file_directly_under_colon_folder() -> void:   # dst＝"Pop:/a.tja"：get_base_dir() 會得 "Pop:/"（帶尾斜線），LFS 配對與分組就錯
	var z := _zip("c.zip", {"Pop:/a.tja": TJA.replace("s.ogg", "a.ogg"), "Pop:/a.ogg": LFS})
	assert_engine_error("already exists")   # ZIPPacker 對 "Pop:/" 這種名字的引擎訊息（只在建 fixture 時；zip 照常寫成）
	var im := _run([z])
	assert_eq(im.result["lfs_songs"], 1)
	assert_false(FileAccess.file_exists(_songs.path_join("Pop:/a.tja")), "沒音檔的譜面不能寫進曲庫")
	assert_eq(_all_files(), [])


func test_result_lines_matrix() -> void:
	var r := {"added": 0, "written": 0, "same": 0, "lfs_songs": 0, "open_failed": 0, "no_songs": 0, "stop": ""}
	var soon := "曲リストはまもなく更新されます"
	assert_eq(ZipImporter.result_lines(_with(r, {"added": 12, "written": 30})), PackedStringArray(["12 曲を追加しました", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"written": 3})), PackedStringArray(["曲を更新しました", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"same": 5})), PackedStringArray(["変更はありませんでした"]))
	assert_eq(ZipImporter.result_lines(_with(r, {"lfs_songs": 34})), PackedStringArray(["音源が入っていない曲：34（スキップ）"]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "cancelled", "added": 2, "written": 4})), PackedStringArray(["取り込みを中止しました", "2 曲を追加しました", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "cancelled", "written": 1})), PackedStringArray(["取り込みを中止しました", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "cancelled", "same": 2})), PackedStringArray(["取り込みを中止しました"]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "space"})), PackedStringArray(["空き容量が足りません"]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "write", "added": 1, "written": 1})), PackedStringArray(["書き込めませんでした", "1 曲を追加しました", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"added": 1, "written": 2, "lfs_songs": 3, "open_failed": 1, "no_songs": 2})),
		PackedStringArray(["1 曲を追加しました", "音源が入っていない曲：3（スキップ）", "zip を開けませんでした", "zip に曲が見つかりません", soon]))
	assert_eq(ZipImporter.result_lines(_with(r, {"open_failed": 2})), PackedStringArray(["zip を開けませんでした"]))


func test_real_blocked_folder_stops_with_write() -> void:   # 真的建不了資料夾（同名是檔案）：不蓋掉那個檔
	_put("Blocked", "a plain file where a folder is needed")
	var im := _run([_zip("a.zip", {"A/a.tja": TJA.replace("s.ogg", "a.ogg"), "A/a.ogg": "OGG", "Blocked/b.tja": TJA})])
	assert_eq(im.result["stop"], "write")
	assert_true(FileAccess.file_exists(_songs.path_join("A/a.tja")))
	assert_eq(_read("Blocked").get_string_from_utf8(), "a plain file where a folder is needed")


## 數「讀既有檔來比」的次數
class CountRead extends ZipImporter:
	var reads: Array[String] = []

	func _read_existing(path: String) -> PackedByteArray:
		reads.append(path.get_file())
		return super(path)


func test_existing_file_read_only_when_size_matches() -> void:   # 先比大小，同大小才讀來比
	_put("S/s.tja", TJA)                  # 同內容 → 讀來比、不寫
	_put("S/s.ogg", "LONGER-THAN-ZIP")    # 大小不同 → 不讀、直接寫
	_put("T/t.ogg", "OGX")                # 同大小不同內容 → 讀來比、寫
	var im := CountRead.new()
	_run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG", "T/t.tja": TJA.replace("s.ogg", "t.ogg"), "T/t.ogg": "OGG"})], "", im)
	im.reads.sort()
	assert_eq(im.reads, ["s.tja", "t.ogg"] as Array[String])
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "OGG")
	assert_eq(_read("T/t.ogg").get_string_from_utf8(), "OGG")
	assert_eq([im.result["same"], im.result["written"], im.result["added"]], [1, 3, 1])


## 大型曲包（頂層資料夾＋其下的 box.def、10 箱各有 box.def、每箱 300 首、每首 tja＋132 bytes 的 LFS 指標 ogg）：匯入不可是 O(n²)
func test_wrapper_pack_shaped_zip_imports_fast() -> void:
	var entries := {}
	var oid := "0123456789abcdef".repeat(4)
	var ptr := ZipImporter.LFS_HEAD + "\noid sha256:" + oid + "\nsize 1234567\n"
	assert_eq(ptr.length(), 132)
	entries["pack/box.def"] = "#TITLE:Songs"
	for b in 10:
		var box := "pack/%02d Box%d" % [b + 1, b]
		entries[box + "/box.def"] = "#TITLE:Box%d\n" % b
		for s in 300:
			var song := "%s/song%03d/song%03d" % [box, s, s]
			entries[song + ".tja"] = TJA.replace("s.ogg", "song%03d.ogg" % s)
			entries[song + ".ogg"] = ptr
	var z := _zip("pack.zip", entries)
	var im := ZipImporter.new()
	var t0 := Time.get_ticks_msec()
	im.analyze(PackedStringArray([z]))
	var t1 := Time.get_ticks_msec()
	im.write(_songs, "")
	var t2 := Time.get_ticks_msec()
	gut.p("大型曲包同構 %d entries：analyze %d ms、write %d ms" % [entries.size(), t1 - t0, t2 - t1])
	assert_eq([im.result["lfs_songs"], im.result["written"], im.result["added"], im.result["stop"]], [3000, 0, 0, ""])
	assert_eq(_all_files(), [], "純 LFS 包匯入空曲庫：一個檔都不寫")
	assert_eq(_all_dirs(), [], "不建任何資料夾")
	assert_eq(im.done, im.total)
	assert_lt(t2 - t0, 5000)


func test_corrupt_entry_leaves_existing_file_and_continues() -> void:   # read 失敗（size > 0）：不寫、不動目的檔、不停
	_put("S/s.ogg", "GOOD")
	var zb := ZipBytes.new()
	zb.add("S/s.tja", TJA.to_utf8_buffer())
	zb.add("S/s.ogg", "BROKEN-AUDIO".repeat(10).to_utf8_buffer())["crc"] = 1   # deflate、CRC 錯（local 與 central 一致）
	var im := _run([zb.write(_tmp.path_join("zips/c.zip"))])
	assert_engine_error("err != 1")   # 引擎的 decompress 失敗訊息
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "GOOD")
	assert_eq(_read("S/s.tja").get_string_from_utf8(), TJA)
	assert_eq(im.empty_skipped, ["S/s.ogg"] as Array[String])
	assert_eq([im.result["stop"], im.result["written"], im.done, im.total], ["", 1, 2, 2])


func test_corrupt_stored_audio_leaves_existing_file() -> void:   # stored 也驗 CRC：壞掉的 stored 音檔不蓋掉好檔
	_put("S/s.ogg", "GOOD")
	var zb := ZipBytes.new()
	zb.add("S/s.tja", TJA.to_utf8_buffer(), 0)
	zb.add("S/s.ogg", "OggS-broken".to_utf8_buffer(), 0)["crc"] = 1
	var im := _run([zb.write(_tmp.path_join("zips/s.zip"))])
	assert_engine_error("err != 1")
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "GOOD")
	assert_eq(_read("S/s.tja").get_string_from_utf8(), TJA)
	assert_eq(im.empty_skipped, ["S/s.ogg"] as Array[String])
	assert_eq([im.result["stop"], im.result["written"]], ["", 1])


# ── 不為沒有歌的箱建資料夾 ──
const PTR := ZipImporter.LFS_HEAD + "\noid sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\nsize 1234567\n"


## _file_done 遇到指定的目的地就設 cancelled
class CancelAfterDst extends ZipImporter:
	var at := ""

	func _file_done(dst: String) -> void:
		if dst == at:
			cancelled = true


## 第一次查空間夠，之後都不夠
class SpaceOnce extends ZipImporter:
	var calls := 0

	func _space_left(_dir: String) -> int:
		calls += 1
		return 1 << 40 if calls == 1 else 0


## Songs 底下所有資料夾（相對路徑，排序）
func _all_dirs(rel := "") -> Array:
	var out := []
	var da := DirAccess.open(_songs.path_join(rel) if rel != "" else _songs)
	if da == null:
		return out
	for d in da.get_directories():
		var r := rel.path_join(d) if rel != "" else d
		out.append(r)
		out.append_array(_all_dirs(r))
	out.sort()
	return out


func _wrapper_pack(audio_a: String, audio_b: String) -> Dictionary:
	return {"pack/box.def": "#TITLE:Songs", "pack/01 Pop/box.def": "#TITLE:Pop\n",
		"pack/01 Pop/a/a.tja": TJA.replace("s.ogg", "a.ogg"), "pack/01 Pop/a/a.ogg": audio_a,
		"pack/01 Pop/b/b.tja": TJA.replace("s.ogg", "b.ogg"), "pack/01 Pop/b/b.ogg": audio_b}


func test_pure_lfs_library_into_empty_songs_writes_nothing() -> void:
	assert_eq(PTR.length(), 132)
	var im := _run([_zip("pack.zip", _wrapper_pack(PTR, PTR))])
	assert_eq([im.result["written"], im.result["lfs_songs"], im.result["stop"]], [0, 2, ""])
	assert_eq(_all_files(), [])
	assert_eq(_all_dirs(), [], "不建任何資料夾")
	assert_eq(ZipImporter.result_lines(im.result), PackedStringArray(["音源が入っていない曲：2（スキップ）"]))
	assert_eq([im.done, im.total], [5, 5])


func test_lfs_library_updates_song_with_local_audio_and_writes_box_def() -> void:
	_put("01 Pop/a/a.ogg", "REAL-AUDIO")
	var im := _run([_zip("pack.zip", _wrapper_pack(PTR, PTR))])
	assert_eq(_read("01 Pop/a/a.tja").get_string_from_utf8(), TJA.replace("s.ogg", "a.ogg"))
	assert_eq(_read("01 Pop/box.def").get_string_from_utf8(), "#TITLE:Pop\n")
	assert_eq(_read("01 Pop/a/a.ogg").get_string_from_utf8(), "REAL-AUDIO")
	assert_eq(im.result["lfs_songs"], 1)
	assert_eq(_all_files(), ["01 Pop/a/a.ogg", "01 Pop/a/a.tja", "01 Pop/box.def"])
	assert_eq([im.done, im.total], [5, 5])


func test_box_def_written_into_existing_empty_box_folder() -> void:   # 情況 1：資料夾在匯入前就存在
	DirAccess.make_dir_recursive_absolute(_songs.path_join("01 Pop"))
	var im := _run([_zip("pack.zip", _wrapper_pack(PTR, PTR))])
	assert_eq(_all_files(), ["01 Pop/box.def"])
	assert_eq(_all_dirs(), ["01 Pop"])
	assert_eq([im.result["written"], im.result["lfs_songs"]], [1, 2])
	assert_eq([im.done, im.total], [5, 5])


func _two_box_pack() -> Dictionary:
	return {"pack/box.def": "#TITLE:All", "pack/01 Pop/box.def": "#TITLE:Pop\n", "pack/02 Rock/box.def": "#TITLE:Rock\n",
		"pack/01 Pop/a/a.tja": TJA.replace("s.ogg", "a.ogg"), "pack/01 Pop/a/a.ogg": "OGG-A",
		"pack/01 Pop/b/b.tja": TJA.replace("s.ogg", "b.ogg"), "pack/01 Pop/b/b.ogg": "OGG-B",
		"pack/02 Rock/r/r.tja": TJA.replace("s.ogg", "r.ogg"), "pack/02 Rock/r/r.ogg": "OGG-R"}


func test_two_boxes_with_audio_write_both_box_defs() -> void:
	var im := _run([_zip("two.zip", _two_box_pack())])
	assert_eq(_read("01 Pop/box.def").get_string_from_utf8(), "#TITLE:Pop\n")
	assert_eq(_read("02 Rock/box.def").get_string_from_utf8(), "#TITLE:Rock\n")
	assert_eq([im.result["added"], im.result["written"], im.done, im.total], [3, 8, 8, 8])


func test_cancel_after_first_song_keeps_its_box_def_and_no_second_box() -> void:   # box.def 不能等到包尾才寫
	var im := CancelAfterDst.new()
	im.at = "01 Pop/a/a.tja"
	_run([_zip("two.zip", _two_box_pack())], "", im)
	assert_eq(im.result["stop"], "cancelled")
	assert_eq(_all_files(), ["01 Pop/a/a.ogg", "01 Pop/a/a.tja", "01 Pop/box.def"])
	assert_false(DirAccess.dir_exists_absolute(_songs.path_join("02 Rock")))


func test_space_shortage_on_box_def_leaves_no_box_folder() -> void:   # 先查歌的空間、再寫 box.def：停下時不留只有 box.def 的資料夾
	var im := _run([_zip("two.zip", _two_box_pack())], "", SpaceOnce.new())
	assert_eq([im.result["stop"], im.result["written"]], ["space", 0])
	assert_eq(_all_files(), [])
	assert_eq(_all_dirs(), [])


func test_nested_pending_box_defs_written_shallow_first() -> void:   # 兩個外層箱、其一底下有箱：寫歌前祖先箱的 box.def 都補上
	var im := CancelAfterDst.new()
	im.at = "A/x/s/s.tja"
	_run([_zip("n.zip", {"A/box.def": "#TITLE:A", "A/x/box.def": "#TITLE:X", "A/x/s/s.tja": TJA, "A/x/s/s.ogg": "OGG",
		"B/box.def": "#TITLE:B", "B/t/t.tja": TJA.replace("s.ogg", "t.ogg"), "B/t/t.ogg": "OGG"})], "", im)
	assert_eq(_all_files(), ["A/box.def", "A/x/box.def", "A/x/s/s.ogg", "A/x/s/s.tja"])
	assert_eq(im.result["written"], 4)
	WavFixture.rm_rf(_songs)
	var fs := FailStore.new()   # 深的那個寫不進去：淺的已經先寫了
	fs.fail_suffix = "A/x/box.def"
	_run([_zip("n2.zip", {"A/box.def": "#TITLE:A", "A/x/box.def": "#TITLE:X", "A/x/s/s.ogg": "OGG", "B/box.def": "#TITLE:B", "B/t/t.ogg": "OGG",
		"B/t/t.tja": TJA.replace("s.ogg", "t.ogg")})], "", fs)
	assert_eq(fs.result["stop"], "write")
	assert_eq(_all_files(), ["A/box.def"])


func test_file_directly_in_new_box_waits_for_box_def() -> void:   # 箱裡直接放的檔名排在 box.def 前面（"A.ogg" < "box.def"）也要先寫 box.def
	var pack := {"pack/box.def": "#TITLE:All", "pack/01 Pop/box.def": "#TITLE:Pop\n", "pack/01 Pop/A.ogg": "OGG-A",
		"pack/01 Pop/A.tja": TJA.replace("s.ogg", "A.ogg"), "pack/02 Rock/box.def": "#TITLE:Rock\n", "pack/02 Rock/r/r.tja": TJA}
	var im := _run([_zip("d.zip", pack)], "", CancelAfter.new())
	assert_eq(im.result["stop"], "cancelled")
	assert_eq(_all_files(), ["01 Pop/A.ogg", "01 Pop/box.def"])
	WavFixture.rm_rf(_songs)
	var full := _run([_zip("d.zip", pack)])
	assert_eq(_all_files(), ["01 Pop/A.ogg", "01 Pop/A.tja", "01 Pop/box.def", "02 Rock/box.def", "02 Rock/r/r.tja"])
	assert_eq([full.done, full.total], [5, 5])


func test_box_def_kept_when_only_a_direct_file_is_written() -> void:   # tja 是空 entry：箱裡只寫了音檔也要有 box.def
	var im := _run([_zip("e.zip", {"pack/box.def": "#TITLE:All", "pack/01 Pop/box.def": "#TITLE:Pop\n", "pack/01 Pop/A.ogg": "OGG-A",
		"pack/01 Pop/A.tja": PackedByteArray()})])
	assert_eq(_all_files(), ["01 Pop/A.ogg", "01 Pop/box.def"])
	assert_eq(im.done, im.total)


func test_colliding_names_import_first_entry() -> void:   # 兩個壞名字解成同一個字串：寫進曲庫的是第一個的內容（與 ZIPReader 依名字定位相同）
	var zb := ZipBytes.new()
	zb.add(PackedByteArray([0xff, 0x2f, 0xff]) + ".tja".to_utf8_buffer(), TJA.replace("TITLE:T", "TITLE:first").to_utf8_buffer())
	zb.add(PackedByteArray([0xfe, 0x2f, 0xfe]) + ".tja".to_utf8_buffer(), TJA.replace("TITLE:T", "TITLE:second").to_utf8_buffer())
	var im := _run([zb.write(_tmp.path_join("zips/dup.zip"))])
	var files := _all_files()
	assert_eq(files, ["\uFFFD/\uFFFD.tja"])
	assert_eq(_read("\uFFFD/\uFFFD.tja").get_string_from_utf8(), TJA.replace("TITLE:T", "TITLE:first"))
	assert_eq(im.result["stop"], "")


# ── 寫入失敗只看 get_error() 抓不到（Android 後端只報 EOF）→ 截斷的 .part 蓋掉好檔 ──
## 寫 .part 的那一下：只真的寫進前一半；ret 是 store_buffer 回報的值（模擬 Android：失敗只反映在回傳值，或根本沒反映）
class FailPut extends ZipImporter:
	var ret := false

	func _put_bytes(fa: FileAccess, data: PackedByteArray) -> bool:
		fa.store_buffer(data.slice(0, data.size() / 2))
		return ret


func test_store_buffer_false_keeps_existing_file() -> void:
	_put("S/s.ogg", "GOOD")
	var im := FailPut.new()
	_run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "NEW-AUDIO-BYTES"})], "", im)
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "GOOD", "目的檔不動")
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.ogg.part")), "不留 .part")
	assert_eq([im.result["stop"], im.result["written"], im.result["added"]], ["write", 0, 0])
	assert_eq(_all_files(), ["S/s.ogg"])


func test_truncated_part_keeps_existing_file() -> void:   # store_buffer 說成功、get_error 也 OK，但 .part 比資料短
	_put("S/s.ogg", "GOOD")
	var im := FailPut.new()
	im.ret = true
	_run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "NEW-AUDIO-BYTES"})], "", im)
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "GOOD", "目的檔不動")
	assert_false(FileAccess.file_exists(_songs.path_join("S/s.ogg.part")), "不留 .part")
	assert_eq([im.result["stop"], im.result["written"], im.result["added"]], ["write", 0, 0])
	assert_eq(_all_files(), ["S/s.ogg"])


# ── get_space_left() 回 0（Android 外部儲存暫時拿不到）當成不知道，讓寫入結果決定 ──
class ZeroRawSpace extends ZipImporter:
	func _raw_space_left(_da: DirAccess) -> int:
		return 0


func test_zero_space_left_means_unknown_and_writes() -> void:
	var im := _run([_zip("a.zip", {"S/s.tja": TJA, "S/s.ogg": "OGG"})], "", ZeroRawSpace.new())
	assert_eq([im.result["stop"], im.result["written"], im.result["added"]], ["", 2, 1])
	assert_eq(_read("S/s.ogg").get_string_from_utf8(), "OGG")


# ── 讀不到的檔（加密、不支援的壓縮法、CRC 錯、0 位元組）要列在結果，面板不可整片空白 ──
const UNREADABLE := "読み込めなかったファイル：%d"


func test_all_entries_unreadable_lists_them() -> void:
	var zb := ZipBytes.new()
	zb.add("S/s.tja", TJA.to_utf8_buffer())["flags"] = 1   # 加密旗標：ZipFile.read 回空（不經引擎錯誤）
	zb.add("S/s.ogg", "OGG".to_utf8_buffer())["flags"] = 1
	var im := _run([zb.write(_tmp.path_join("zips/enc.zip"))])
	assert_eq(im.result.get("unreadable", -1), 2)
	assert_eq([im.result["stop"], im.result["written"], im.done, im.total], ["", 0, 2, 2])
	assert_eq(_all_files(), [])
	assert_eq(ZipImporter.result_lines(im.result), PackedStringArray([UNREADABLE % 2]))


func test_only_tja_unreadable_is_listed() -> void:
	var zb := ZipBytes.new()
	zb.add("S/s.tja", TJA.to_utf8_buffer())["flags"] = 1
	zb.add("S/s.ogg", "OGG".to_utf8_buffer())
	var im := _run([zb.write(_tmp.path_join("zips/enc1.zip"))])
	assert_eq(im.result.get("unreadable", -1), 1)
	assert_eq(_all_files(), ["S/s.ogg"])
	assert_eq(ZipImporter.result_lines(im.result), PackedStringArray(["曲を更新しました", UNREADABLE % 1, "曲リストはまもなく更新されます"]))


func test_result_lines_unreadable_after_lfs_and_never_empty() -> void:
	var r := {"added": 0, "written": 0, "same": 0, "lfs_songs": 0, "open_failed": 0, "no_songs": 0, "stop": "", "unreadable": 0}
	assert_eq(ZipImporter.result_lines(r), PackedStringArray(["変更はありませんでした"]), "什麼都沒有也不回空的")
	assert_eq(ZipImporter.result_lines(_with(r, {"lfs_songs": 3, "unreadable": 2, "open_failed": 1})),
		PackedStringArray(["音源が入っていない曲：3（スキップ）", UNREADABLE % 2, "zip を開けませんでした"]))
	assert_eq(ZipImporter.result_lines(_with(r, {"stop": "cancelled", "unreadable": 1})), PackedStringArray(["取り込みを中止しました", UNREADABLE % 1]))


# ── tja 排在它的 LFS 音檔前面（音檔在子資料夾）、或 WAVE: 大小寫不同，也要認得是 LFS ──
## 記下預掃讀了哪些 entry（src 名）
class CountPrescan extends ZipImporter:
	var probed: Array[String] = []

	func _prescan_read(zf: ZipFile, i: int) -> PackedByteArray:
		probed.append(zf.names()[i])
		return super(zf, i)


func test_lfs_pointer_in_subfolder_skips_song() -> void:
	var im := _run([_zip("a.zip", {"S/a.tja": TJA.replace("s.ogg", "audio/a.ogg"), "S/audio/a.ogg": PTR})])
	assert_eq([im.result["lfs_songs"], im.result["added"], im.result["written"], im.result["stop"]], [1, 0, 0, ""])
	assert_eq(_all_files(), [], "沒音檔的譜面不寫")
	assert_eq([im.done, im.total], [2, 2])


func test_lfs_pointer_case_mismatch_skips_song() -> void:
	var im := _run([_zip("a.zip", {"S/a.tja": TJA.replace("s.ogg", "A.OGG"), "S/a.ogg": PTR})])
	assert_eq([im.result["lfs_songs"], im.result["added"], im.result["written"], im.result["stop"]], [1, 0, 0, ""])
	assert_eq(_all_files(), [])
	assert_eq([im.done, im.total], [2, 2])


func test_lfs_subfolder_with_local_audio_writes_tja() -> void:   # 手機上有真音檔 → 譜面照寫、音檔不動
	_put("S/audio/a.ogg", "REAL-AUDIO")
	var im := _run([_zip("a.zip", {"S/a.tja": TJA.replace("s.ogg", "audio/a.ogg"), "S/audio/a.ogg": PTR})])
	assert_eq(_read("S/a.tja").get_string_from_utf8(), TJA.replace("s.ogg", "audio/a.ogg"))
	assert_eq(_read("S/audio/a.ogg").get_string_from_utf8(), "REAL-AUDIO")
	assert_eq([im.result["lfs_songs"], im.result["added"], im.result["written"]], [0, 1, 1])
	assert_eq([im.done, im.total], [2, 2])


func test_prescan_reads_only_small_audio() -> void:   # 真音檔不會小於 1KB：大的不讀（不把整包讀兩遍）
	var big := PackedByteArray(); big.resize(1024)
	big.fill(65)
	var small := PackedByteArray(); small.resize(1023)
	small.fill(66)
	var im := CountPrescan.new()
	_run([_zip("a.zip", {"S/a.tja": TJA.replace("s.ogg", "audio/a.ogg"), "S/audio/a.ogg": PTR, "S/big.ogg": big, "S/small.ogg": small})], "", im)
	im.probed.sort()
	assert_eq(im.probed, ["S/audio/a.ogg", "S/small.ogg"] as Array[String])
	assert_eq(im.result["lfs_songs"], 1)
	assert_eq(_all_files(), ["S/big.ogg", "S/small.ogg"])
	assert_eq([im.done, im.total], [4, 4])


# ── CP932 名字的 zip（日本 Windows 做的包：名字是 CP932、沒設 UTF-8 旗標）──

const _SJ_NAME := "8B C8 83 5C"   # 曲ソ


func _hx(h: String) -> PackedByteArray:
	return SjisChart._hex(h)


func _cp_name(h: String, ext: String) -> PackedByteArray:
	return _hx(h) + ext.to_utf8_buffer()


func _sj_audio() -> PackedByteArray:
	var b := PackedByteArray()
	for i in 2048:
		b.append((i * 7 + 3) & 0xFF)
	return b


## 曲ソ/曲ソ.tja＋曲ソ/曲ソ.ogg；cp_names＝true 名字是 CP932 沒旗標、false 名字是 UTF-8 並設 0x800 旗標
func _sj_zip(tja: PackedByteArray, ogg: PackedByteArray, cp_names := true, zname := "sj.zip") -> String:
	var zb := ZipBytes.new()
	var d: PackedByteArray = _hx(_SJ_NAME) if cp_names else "曲ソ".to_utf8_buffer()
	var fl := 0 if cp_names else 0x800
	zb.add(d + "/".to_utf8_buffer() + d + ".tja".to_utf8_buffer(), tja)["flags"] = fl
	zb.add(d + "/".to_utf8_buffer() + d + ".ogg".to_utf8_buffer(), ogg)["flags"] = fl
	return zb.write(_tmp.path_join("zips").path_join(zname))


func _scan_songs() -> SongLibrary:
	var l := SongLibrary.new()
	l.begin(_songs)
	while not l.step(1_000_000):
		pass
	return l


func test_cp932_names_and_content_import_and_scan() -> void:
	var tja := SjisChart.cp932()
	var ogg := _sj_audio()
	var im := _run([_sj_zip(tja, ogg)])
	assert_eq(im.result["added"], 1)
	assert_true(FileAccess.file_exists(_songs.path_join("曲ソ/曲ソ.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("曲ソ/曲ソ.ogg")))
	assert_eq(_read("曲ソ/曲ソ.tja"), tja, "譜面位元組沒被轉碼")
	assert_eq(_read("曲ソ/曲ソ.ogg"), ogg)
	var l := _scan_songs()
	assert_eq(l.songs.size(), 1)
	assert_eq(l.songs[0]["title"], SjisChart.TITLE)
	assert_true(l.songs[0]["has_audio"])


func test_cp932_zip_reimport_is_same() -> void:
	var z := _sj_zip(SjisChart.cp932(), _sj_audio())
	_run([z])
	var im := _run([z])
	assert_eq([im.result["same"], im.result["written"], im.result["added"]], [2, 0, 0])


func test_utf8_content_with_cp932_names() -> void:
	var tja := SjisChart.utf8()
	var im := _run([_sj_zip(tja, _sj_audio())])
	assert_eq(im.result["added"], 1)
	assert_eq(_read("曲ソ/曲ソ.tja"), tja)
	var l := _scan_songs()
	assert_eq([l.songs.size(), l.songs[0]["title"], l.songs[0]["has_audio"]], [1, SjisChart.TITLE, true])


func test_cp932_content_with_utf8_flagged_names() -> void:
	var tja := SjisChart.cp932()
	var im := _run([_sj_zip(tja, _sj_audio(), false)])
	assert_eq(im.result["added"], 1)
	assert_eq(_read("曲ソ/曲ソ.tja"), tja)
	var l := _scan_songs()
	assert_eq([l.songs.size(), l.songs[0]["title"], l.songs[0]["has_audio"]], [1, SjisChart.TITLE, true])


func test_lfs_pointer_with_cp932_names_skips_song() -> void:
	var ptr := ZipImporter.LFS_HEAD + "\noid sha256:" + "0123456789abcdef".repeat(4) + "\nsize 1234567\n"
	assert_eq(ptr.length(), 132)
	var im := _run([_sj_zip(SjisChart.cp932(), ptr.to_utf8_buffer())])
	assert_eq(im.result["lfs_songs"], 1)
	assert_eq(_all_files(), [], "tja 與指標都不寫")


func test_two_cp932_songs_with_5c_trail_dont_collide() -> void:
	var zb := ZipBytes.new()
	for s: Array in [["95 5C", "表"], ["94 5C", "能"]]:
		var d := _hx(s[0])
		var tja := SjisChart.cp932()
		zb.add(d + "/".to_utf8_buffer() + d + ".tja".to_utf8_buffer(), tja)
		zb.add(d + "/".to_utf8_buffer() + d + ".ogg".to_utf8_buffer(), _sj_audio())
	var im := _run([zb.write(_tmp.path_join("zips/two.zip"))])
	assert_eq(im.result["added"], 2)
	assert_eq(_all_files(), ["能/能.ogg", "能/能.tja", "表/表.ogg", "表/表.tja"])


# ── 解碼後的名字不產生新的路徑記號（仿 test_unsafe_entry_in_real_zip_not_written 與 test_zip_import_plan 的 unsafe 案例）──

func _raw_zip(names: Array, zname := "raw.zip") -> String:
	var zb := ZipBytes.new()
	for h: String in names:
		zb.add(_hx(h), TJA.to_utf8_buffer())
	return zb.write(_tmp.path_join("zips").path_join(zname))


func test_cp932_real_backslash_is_separator_but_trail_5c_is_not() -> void:
	var im := _run([_raw_zip(["8B C8 83 5C 5C 8B C8 83 5C 2E 74 6A 61"])])   # 曲ソ ＋ 真的 "\" ＋ 曲ソ.tja
	assert_eq(_all_files(), ["曲ソ/曲ソ.tja"])
	assert_eq(im.result["added"], 1)


func test_cp932_dotdot_names_are_rejected_and_nothing_escapes() -> void:
	var im := _run([_raw_zip(["2E 2E 2F 95 5C 2E 74 6A 61", "2E 2E 5C 95 5C 2E 74 6A 61"])])   # ../表.tja 與 ..\表.tja
	assert_eq(_all_files(), [])
	assert_eq(im.total, 0)
	assert_false(FileAccess.file_exists(_tmp.path_join("表.tja")))
	assert_eq(DirAccess.get_files_at(_tmp), PackedStringArray(), "曲庫的上一層沒有新檔")
	assert_eq(DirAccess.get_directories_at(_tmp), PackedStringArray(["Songs", "zips"]))


func test_cp932_drive_prefixed_name_is_rejected() -> void:
	var im := _run([_raw_zip(["43 3A 5C 95 5C 2E 74 6A 61"])])   # C:\表.tja
	assert_eq(_all_files(), [])
	assert_eq(im.total, 0)
