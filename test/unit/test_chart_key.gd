extends GutTest

# 譜面鍵：tja 原始位元組去 BOM、CRLF→LF 後的 SHA-256 ＋ ":" ＋ 難度。暫存檔寫在 user://test-chartkey/。

const DIR := "user://test-chartkey"
const BASE := "TITLE:x\nBPM:120\nCOURSE:Oni\n#START\n1111,\n#END\n"


func before_each() -> void:
	WavFixture.rm_rf(DIR)
	DirAccess.make_dir_recursive_absolute(DIR.path_join("a"))
	DirAccess.make_dir_recursive_absolute(DIR.path_join("b"))


func after_each() -> void:
	WavFixture.rm_rf(DIR)


func _write(rel: String, bytes: PackedByteArray) -> String:
	var p := DIR.path_join(rel)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return p


func _hash_of(key: String) -> String:
	return key.get_slice(":", 0)


func test_lf_and_crlf_same_key() -> void:
	var lf := _write("a/x.tja", BASE.to_utf8_buffer())
	var crlf := _write("a/y.tja", BASE.replace("\n", "\r\n").to_utf8_buffer())
	assert_eq(ChartKey.of_file(lf, "oni"), ChartKey.of_file(crlf, "oni"))


func test_bom_and_no_bom_same_key() -> void:
	var plain := _write("a/x.tja", BASE.to_utf8_buffer())
	var bom := PackedByteArray([0xEF, 0xBB, 0xBF])
	bom.append_array(BASE.to_utf8_buffer())
	var with_bom := _write("a/y.tja", bom)
	assert_eq(ChartKey.of_file(plain, "oni"), ChartKey.of_file(with_bom, "oni"))


func test_folder_and_filename_do_not_matter() -> void:
	var p1 := _write("a/x.tja", BASE.to_utf8_buffer())
	var p2 := _write("b/other name.tja", BASE.to_utf8_buffer())
	assert_eq(ChartKey.of_file(p1, "oni"), ChartKey.of_file(p2, "oni"))


func test_one_more_char_changes_key() -> void:
	var p1 := _write("a/x.tja", BASE.to_utf8_buffer())
	var p2 := _write("a/y.tja", (BASE + " ").to_utf8_buffer())
	assert_ne(ChartKey.of_file(p1, "oni"), ChartKey.of_file(p2, "oni"))


func test_courses_differ_and_format() -> void:
	var p := _write("a/x.tja", BASE.to_utf8_buffer())
	var oni := ChartKey.of_file(p, "oni")
	var hard := ChartKey.of_file(p, "hard")
	assert_ne(oni, hard)
	assert_true(oni.ends_with(":oni"))
	assert_true(hard.ends_with(":hard"))
	var re := RegEx.create_from_string("^[0-9a-f]{64}:(oni|hard)$")
	assert_not_null(re.search(oni), oni)
	assert_not_null(re.search(hard), hard)
	assert_eq(_hash_of(oni), _hash_of(hard), "同檔的雜湊相同、只差難度")


func test_missing_file_returns_empty() -> void:
	assert_eq(ChartKey.of_file(DIR.path_join("nope.tja"), "oni"), "")


func test_non_utf8_bytes_still_key() -> void:
	var b := BASE.to_utf8_buffer()
	b.append(0x82)
	b.append(0xA0)
	var p := _write("a/sjis.tja", b)
	var key := ChartKey.of_file(p, "oni")
	assert_eq(_hash_of(key).length(), 64)
	assert_true(key.ends_with(":oni"))


func test_one_invalid_byte_difference_changes_key() -> void:
	# 兩檔只差一個非法 UTF-8 位元組：先解碼成字串再雜湊的話兩個都變成同一個替代字元、鍵會相同
	var a := BASE.to_utf8_buffer()
	a.append(0xFF)
	var b := BASE.to_utf8_buffer()
	b.append(0xFE)
	assert_ne(ChartKey.of_file(_write("a/x.tja", a), "oni"), ChartKey.of_file(_write("a/y.tja", b), "oni"))


func test_known_sha256_vector() -> void:
	# "abc" 的 SHA-256（FIPS 180-2 標準向量）：確認真的是雜湊原始位元組
	var p := _write("a/abc.tja", "abc".to_utf8_buffer())
	assert_eq(ChartKey.of_file(p, "oni"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad:oni")


func test_lone_cr_is_kept() -> void:
	# 只有 \r\n 才換成 \n；單獨的 \r 不動（內容不同 → 鍵不同）
	var p1 := _write("a/x.tja", "a\rb".to_utf8_buffer())
	var p2 := _write("a/y.tja", "a\nb".to_utf8_buffer())
	assert_ne(ChartKey.of_file(p1, "oni"), ChartKey.of_file(p2, "oni"))


func test_of_hash_matches_of_file() -> void:
	var p := _write("a/x.tja", BASE.to_utf8_buffer())
	assert_eq(ChartKey.of_hash(ChartKey.file_hash(p), "oni"), ChartKey.of_file(p, "oni"))
	assert_eq(ChartKey.file_hash(p).length(), 64)
	assert_eq(ChartKey.file_hash(DIR.path_join("nope.tja")), "")
	assert_eq(ChartKey.of_hash("", "oni"), "")
