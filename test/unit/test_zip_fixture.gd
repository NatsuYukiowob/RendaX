extends GutTest

# ZipFixture：ZIPPacker 寫出的 zip 能被 ZIPReader 原樣讀回（匯入測試的地基）。

var _tmp := ""


func before_each() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_zip_fixture_%d" % Time.get_ticks_usec())


func after_each() -> void:
	WavFixture.rm_rf(_tmp)


# 4.7.2 的 get_files() 也列出資料夾 entry（"S/"）；這裡只比檔案。
func _files(zr: ZIPReader) -> PackedStringArray:
	return PackedStringArray(Array(zr.get_files()).filter(func(n: String): return not n.ends_with("/")))


func test_zip_fixture_round_trip() -> void:
	var p := _tmp.path_join("a.zip")
	ZipFixture.make(p, {"S/s.tja": "TITLE:x", "日本語/曲.ogg": PackedByteArray([1, 2, 3])})
	var zr := ZIPReader.new()
	assert_eq(zr.open(p), OK)
	assert_eq(_files(zr), PackedStringArray(["S/s.tja", "日本語/曲.ogg"]))
	assert_eq(zr.read_file("S/s.tja").get_string_from_utf8(), "TITLE:x")
	assert_eq(zr.read_file("日本語/曲.ogg"), PackedByteArray([1, 2, 3]))
	zr.close()


func test_entry_names_kept_verbatim_including_dotdot() -> void:   # 探測：../ 這種名字 ZIPPacker 寫得進去、ZIPReader 原樣讀出
	var p := _tmp.path_join("e.zip")
	ZipFixture.make(p, {"../evil.tja": "x", "Pop:/s/a.tja": "y"})
	var zr := ZIPReader.new()
	assert_eq(zr.open(p), OK)
	assert_eq(_files(zr), PackedStringArray(["../evil.tja", "Pop:/s/a.tja"]))
	zr.close()
