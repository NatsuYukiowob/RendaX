extends GutTest

# ZipFile：自讀 zip 的 central directory、以索引常數次讀檔取 entry。
# 對照組是引擎的 ZIPReader（能開的包逐項比）；ZipBytes 組的包的形狀另在 scratch 用 python zipfile 驗過。

## 數 seek／get_buffer 次數的縫
class Counting extends ZipFile:
	var calls := 0

	func _io_seek(pos: int) -> void:
		calls += 1
		super(pos)

	func _io_get(n: int) -> PackedByteArray:
		calls += 1
		return super(n)


## 檔長的兩條路：get_length 與 seek_end＋get_position（各自可設成回 0）
class Length extends ZipFile:
	var length_zero := false
	var end_zero := false

	func _io_length() -> int:
		return 0 if length_zero else super()

	func _io_end_position() -> int:
		return 0 if end_zero else super()


var _tmp := ""


func before_each() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_zip_file_%d" % Time.get_ticks_usec())


func after_each() -> void:
	WavFixture.rm_rf(_tmp)


func _p(n: String) -> String:
	return _tmp.path_join(n)


func _put(path: String, data: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	return path


func _open(path: String) -> ZipFile:
	var zf := ZipFile.new()
	assert_eq(zf.open(path), OK, "open：" + zf.last_error)
	return zf


func _text(n: int, seed_text: String) -> PackedByteArray:
	return seed_text.repeat(n).to_utf8_buffer()


## ZipFile 與 ZIPReader 逐項比：names、每個 read、size
func _same_as_zipreader(path: String) -> void:
	var zr := ZIPReader.new()
	assert_eq(zr.open(path), OK)
	var zf := _open(path)
	assert_eq(zf.names(), zr.get_files(), "names 與 ZIPReader 相同")
	assert_eq(zf.count(), zr.get_files().size())
	var names := zf.names()
	for i in zf.count():
		if names[i].ends_with("/"):
			continue
		var want := zr.read_file(names[i])
		assert_eq(zf.read(i), want, "read(%d) %s" % [i, names[i]])
		assert_eq(zf.size(i), want.size(), "size(%d)" % i)
	zr.close()
	zf.close()


## 前提：zip 裡的 raw DEFLATE 包成 gzip（10 bytes 檔頭＋raw＋CRC32＋大小）就能用引擎的 COMPRESSION_GZIP 解。
func test_gzip_wrap_inflates_raw_deflate_from_zippacker() -> void:
	var text := "太鼓".repeat(500) + "abcdefg".repeat(300)
	var p := _p("a.zip")
	ZipFixture.make(p, {"x.tja": text})
	var z := FileAccess.get_file_as_bytes(p)
	assert_eq(z.decode_u32(0), 0x04034b50)
	assert_eq(z.decode_u16(8), 8, "ZIPPacker 預設 deflate")
	# 大小與 CRC 以 central directory 為準
	var cd := z.size() - 22 - 46 - 5   # 單一 entry、名字 5 bytes、無 extra／註解
	assert_eq(z.decode_u32(cd), 0x02014b50)
	assert_eq(z.decode_u16(cd + 30), 0, "central 沒有 extra")
	var crc := z.decode_u32(cd + 16)
	var csize := z.decode_u32(cd + 20)
	var usize := z.decode_u32(cd + 24)
	var start := 30 + z.decode_u16(26) + z.decode_u16(28)
	var raw := z.slice(start, start + csize)
	var g := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 0xff])
	g.append_array(raw)
	g.append_array(ZipBytes.le(crc, 4))
	g.append_array(ZipBytes.le(usize, 4))
	var out := g.decompress(usize, FileAccess.COMPRESSION_GZIP)
	assert_eq(out, text.to_utf8_buffer())
	assert_eq(crc, ZipBytes.crc32(text.to_utf8_buffer()), "ZipBytes.crc32 與 ZIPPacker 一致")
	assert_eq(ZipBytes.raw_deflate(text.to_utf8_buffer()), raw, "ZipBytes.raw_deflate 與 ZIPPacker 同壓縮等級時位元組相同")
	# CRC 錯：解不開（引擎順便驗 CRC）
	var bad := g.duplicate()
	bad.encode_u32(bad.size() - 8, crc ^ 1)
	assert_eq(bad.decompress(usize, FileAccess.COMPRESSION_GZIP), PackedByteArray(), "CRC 錯要解不開")
	assert_engine_error("err != 1")   # 引擎的 decompress 失敗訊息


# ---- 差分（ZIPPacker 寫的包） ----

func test_matches_zipreader_on_zippacker_zip() -> void:
	var rnd := Crypto.new().generate_random_bytes(1_200_000)
	var p := _p("d.zip")
	ZipFixture.make(p, {
		"pack/readme.txt": "hello",
		"pack/01 Pop/box.def": "#TITLE:Pop",
		"日本語/曲.tja": "TITLE:曲\n#START\n1,\n#END\n",
		"日本語/空.ogg": PackedByteArray(),
		"bin/random.bin": rnd,
		"bin/dong.txt": _text(200000, "ドン"),   # 1.2MB、高度可壓縮
		"a/b/c/d.txt": _text(1, "x" + "y".repeat(400)),
	})
	var zr := ZIPReader.new()
	zr.open(p)
	assert_true(Array(zr.get_files()).any(func(n: String): return n.ends_with("/")), "fixture 含資料夾 entry")
	zr.close()
	_same_as_zipreader(p)
	var zf := _open(p)
	var i := Array(zf.names()).find("bin/random.bin")
	assert_eq(zf.read(i), rnd)
	assert_eq(zf.last_error, "")


# ---- ZipBytes 手工組的包 ----

func test_hand_built_shapes_match_zipreader() -> void:
	var big := _text(2000, "太鼓の達人 ")
	var zb := ZipBytes.new()
	zb.add("stored.txt", "hello stored".to_utf8_buffer(), 0)
	zb.add("dd.txt", big)["descriptor"] = true
	zb.add("lx.txt", "local extra".to_utf8_buffer())["local_extra"] = PackedByteArray([0xfe, 0xca, 3, 0, 1, 2, 3])
	zb.add("cx.txt", "central extra".to_utf8_buffer())["central_extra"] = PackedByteArray([0xad, 0xde, 5, 0, 9, 9, 9, 9, 9])
	zb.add("z64.txt", big)["zip64"] = true
	zb.add("日本語/曲.tja", "TJA".to_utf8_buffer())
	zb.add("long/" + "長".repeat(120) + ".tja", "LONG".to_utf8_buffer())   # 名字 > 256 bytes
	zb.add("empty.ogg", PackedByteArray())
	zb.add("empty-stored.ogg", PackedByteArray(), 0)
	zb.add("bin/random-stored.bin", Crypto.new().generate_random_bytes(1_200_000), 0)   # >1MB 的 stored（驗 CRC 的路徑）
	zb.comment = "plain comment".to_utf8_buffer()
	var p := zb.write(_p("hand.zip"))
	_same_as_zipreader(p)
	var zf := _open(p)
	assert_eq(zf.names()[1], "dd.txt")
	assert_eq(zf.read(1), big, "data descriptor：大小以 central 為準")
	assert_eq(zf.read(2).get_string_from_utf8(), "local extra", "local extra 與 central 不同長")
	assert_eq(zf.read(4), big, "zip64 extra 的大小與位移")


func test_data_descriptor_entry_uses_central_sizes() -> void:
	var data := _text(300, "data descriptor ")
	var zb := ZipBytes.new()
	zb.add("a.txt", "A".to_utf8_buffer())
	zb.add("dd.txt", data)["descriptor"] = true
	zb.add("z.txt", "Z".to_utf8_buffer())
	var zf := _open(zb.write(_p("dd.zip")))
	assert_eq(zf.size(1), data.size())
	assert_eq(zf.read(1), data)
	assert_eq(zf.read(2).get_string_from_utf8(), "Z")


func test_eocd_signature_inside_comment_is_ignored() -> void:
	var zb := ZipBytes.new()
	zb.add("a.txt", "AAA".to_utf8_buffer())
	zb.add("b.txt", "BBB".to_utf8_buffer(), 0)
	# 註解裡放一組 50 4b 05 06＋看起來像 EOCD 的欄位；它的註解長度（60000）超出檔尾 → 不算數
	var fake := PackedByteArray([0x50, 0x4b, 0x05, 0x06, 0, 0, 0, 0, 1, 0, 1, 0, 46, 0, 0, 0, 0, 0, 0, 0, 0x60, 0xea])
	zb.comment = "note:".to_utf8_buffer() + fake + "tail".to_utf8_buffer()
	var zf := _open(zb.write(_p("c.zip")))
	assert_eq(zf.names(), PackedStringArray(["a.txt", "b.txt"]))
	assert_eq(zf.read(0).get_string_from_utf8(), "AAA")
	assert_eq(zf.read(1).get_string_from_utf8(), "BBB")


## 假簽名的欄位看起來合法（註解長度不超出檔尾），但它的 central directory 落在它自己之後 → 不算數
func test_fake_eocd_with_central_after_it_is_ignored() -> void:
	var zb := ZipBytes.new()
	zb.add("a.txt", "AAA".to_utf8_buffer())
	zb.add("b.txt", "BBB".to_utf8_buffer(), 0)
	var fake := PackedByteArray([0x50, 0x4b, 0x05, 0x06, 0, 0, 0, 0, 1, 0, 1, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	zb.comment = fake + "tail".to_utf8_buffer()
	var b := zb.bytes()
	var fake_at := b.size() - 4 - 22
	assert_eq(b.decode_u32(fake_at), 0x06054b50)
	b.encode_u32(fake_at + 16, fake_at + 22)   # central＝假 EOCD 後面的 "tail"（4 bytes，在檔內）
	var zf := _open(_put(_p("f.zip"), b))
	assert_eq(zf.names(), PackedStringArray(["a.txt", "b.txt"]))
	assert_eq(zf.read(1).get_string_from_utf8(), "BBB")


## EOCD 後面多接資料（ZIPReader 開得了）：照樣開、內容相同
func test_trailing_bytes_after_eocd() -> void:
	var zb := ZipBytes.new()
	var big := _text(300, "trailing ")
	zb.add("a.txt", big)
	zb.add("b.txt", "BBB".to_utf8_buffer(), 0)
	zb.comment = "c".to_utf8_buffer()
	var p := _put(_p("t.zip"), zb.bytes() + "x".repeat(100).to_utf8_buffer())
	var zr := ZIPReader.new()
	assert_eq(zr.open(p), OK, "對照：ZIPReader 開得了")
	zr.close()
	var zf := _open(p)
	assert_eq(zf.names(), PackedStringArray(["a.txt", "b.txt"]))
	assert_eq(zf.read(0), big)
	assert_eq(zf.read(1).get_string_from_utf8(), "BBB")
	_same_as_zipreader(p)


## stored 也驗 CRC（ZIPReader 兩種都驗）：CRC 錯 → 讀不到，其他照常
func test_stored_entry_with_bad_crc_fails() -> void:
	var zb := ZipBytes.new()
	zb.add("ok.txt", "fine".to_utf8_buffer(), 0)
	zb.add("bad.ogg", "OggS-broken-audio".to_utf8_buffer(), 0)["crc"] = 1   # local 與 central 一致但錯
	zb.add("end.txt", "end".to_utf8_buffer())
	var zf := _open(zb.write(_p("sc.zip")))
	assert_eq(zf.read(1), PackedByteArray())
	assert_ne(zf.last_error, "")
	assert_engine_error("err != 1")   # 引擎的 decompress 失敗訊息
	assert_eq(zf.read(0).get_string_from_utf8(), "fine")
	assert_eq(zf.read(2).get_string_from_utf8(), "end")


## stored 包成 deflate stored block（每塊 ≤ 65535）：邊界大小逐位元組相同
func test_stored_block_boundaries() -> void:
	var zb := ZipBytes.new()
	var datas := []
	for n in [1, 65535, 65536, 3 * 65535 + 7]:
		var d := Crypto.new().generate_random_bytes(n)
		datas.append(d)
		zb.add("s%d.bin" % n, d, 0)
	var p := zb.write(_p("sb.zip"))
	var zf := _open(p)
	for i in datas.size():
		assert_eq(zf.read(i), datas[i], "stored %d bytes" % datas[i].size())
		assert_eq(zf.last_error, "")
	_same_as_zipreader(p)


func test_local_extra_length_differs_from_central() -> void:
	var zb := ZipBytes.new()
	zb.add("a.txt", "local extra 長".to_utf8_buffer())["local_extra"] = PackedByteArray([0xfe, 0xca, 12, 0]) + PackedByteArray([7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7])
	zb.add("b.txt", "B".to_utf8_buffer(), 0)["central_extra"] = PackedByteArray([0xad, 0xde, 2, 0, 1, 1])
	var zf := _open(zb.write(_p("lx.zip")))
	assert_eq(zf.read(0).get_string_from_utf8(), "local extra 長")
	assert_eq(zf.read(1).get_string_from_utf8(), "B")


func test_zip64_eocd_and_zip64_extra() -> void:
	var big := _text(500, "zip64 ")
	var zb := ZipBytes.new()
	zb.add("a.txt", "AAA".to_utf8_buffer())
	zb.add("z.txt", big)["zip64"] = true
	zb.add("s.txt", "stored64".to_utf8_buffer(), 0)["zip64"] = true
	zb.zip64_eocd = true
	var bytes := zb.bytes()
	var tail := bytes.size() - 22
	assert_eq([bytes.decode_u16(tail + 10), bytes.decode_u32(tail + 12), bytes.decode_u32(tail + 16)], [0xFFFF, 0xFFFFFFFF, 0xFFFFFFFF], "EOCD 欄位寫滿")
	var p := _put(_p("z64.zip"), bytes)
	var zf := _open(p)
	assert_eq(zf.names(), PackedStringArray(["a.txt", "z.txt", "s.txt"]))
	assert_eq(zf.size(1), big.size())
	assert_eq(zf.read(1), big)
	assert_eq(zf.read(2).get_string_from_utf8(), "stored64")
	_same_as_zipreader(p)


func test_colliding_invalid_utf8_names_read_by_index() -> void:
	var zb := ZipBytes.new()
	zb.add(PackedByteArray([0xff, 0x41]), "first".to_utf8_buffer(), 0)
	zb.add(PackedByteArray([0xfe, 0x41]), "second".to_utf8_buffer())
	var p := zb.write(_p("bad.zip"))
	var zf := _open(p)
	assert_eq(zf.names()[0], zf.names()[1], "兩個壞名字解成同一個字串")
	assert_eq(zf.names()[0], "�A")
	assert_eq(zf.read(0).get_string_from_utf8(), "first")
	assert_eq(zf.read(1).get_string_from_utf8(), "second")
	var zr := ZIPReader.new()
	zr.open(p)
	assert_eq(zf.names(), zr.get_files(), "名字解碼與 ZIPReader 相同")
	zr.close()


# ---- 不支援 ----

func test_encrypted_and_bzip2_entries_fail_others_read() -> void:
	var zb := ZipBytes.new()
	zb.add("ok1.txt", "one".to_utf8_buffer())
	zb.add("enc.txt", "secret".to_utf8_buffer(), 0)["flags"] = 1
	zb.add("bz.txt", "BZh9 not really".to_utf8_buffer(), 12)
	zb.add("ok2.txt", "two".to_utf8_buffer(), 0)
	var zf := _open(zb.write(_p("u.zip")))
	assert_eq(zf.names(), PackedStringArray(["ok1.txt", "enc.txt", "bz.txt", "ok2.txt"]))
	assert_eq(zf.size(1), 6)
	assert_eq(zf.read(1), PackedByteArray())
	assert_ne(zf.last_error, "", "加密")
	assert_eq(zf.read(2), PackedByteArray())
	assert_ne(zf.last_error, "", "bzip2")
	assert_eq(zf.read(0).get_string_from_utf8(), "one")
	assert_eq(zf.last_error, "", "成功時清空")
	assert_eq(zf.read(3).get_string_from_utf8(), "two")


# ---- 壞檔 ----

func _open_fails(path: String) -> void:
	var zf := ZipFile.new()
	assert_ne(zf.open(path), OK, path.get_file())
	assert_ne(zf.last_error, "")
	assert_eq(zf.count(), 0)
	assert_eq(zf.read(0), PackedByteArray(), "沒開成也不可崩")


func _good_bytes() -> PackedByteArray:
	var zb := ZipBytes.new()
	zb.add("a.txt", _text(100, "aaaa"))
	zb.add("b.txt", _text(100, "bbbb"))
	return zb.bytes()


func test_bad_files_fail_open() -> void:
	_open_fails(_put(_p("empty.zip"), PackedByteArray()))
	_open_fails(_put(_p("html.zip"), "<html>404 not found</html>".to_utf8_buffer()))
	var good := _good_bytes()
	_open_fails(_put(_p("half.zip"), good.slice(0, good.size() / 2)))
	var zb := ZipBytes.new()
	zb.add("a.txt", "A".to_utf8_buffer())
	zb.eocd_cd_offset = 1_000_000
	_open_fails(zb.write(_p("cdout.zip")))
	_open_fails(_p("nope.zip"))   # 不存在


func test_entry_count_larger_than_actual_uses_parsed() -> void:
	var zb := ZipBytes.new()
	zb.add("a.txt", "A".to_utf8_buffer())
	zb.add("b.txt", "B".to_utf8_buffer())
	zb.eocd_count = 500
	var zf := _open(zb.write(_p("cnt.zip")))
	assert_eq(zf.names(), PackedStringArray(["a.txt", "b.txt"]))
	assert_eq(zf.read(1).get_string_from_utf8(), "B")


func test_bad_entries_fail_read_others_ok() -> void:
	var zb := ZipBytes.new()
	zb.add("ok.txt", "fine".to_utf8_buffer())
	zb.add("off.txt", "X".to_utf8_buffer())["cd_offset"] = 9_000_000          # local header 位移在檔外
	zb.add("csz.txt", "Y".to_utf8_buffer())["cd_csize"] = 50_000_000          # 壓縮後大小超出檔尾
	zb.add("2gb.txt", "Z".to_utf8_buffer(), 0)["cd_usize"] = 2_000_000_000    # 未壓縮大小 2GB
	zb.add("crc.txt", _text(50, "crc "))["cd_crc"] = 12345                    # CRC 錯的 deflate
	zb.add("big.txt", "W".to_utf8_buffer())["cd_usize"] = 3_000_000_000       # deflate 宣稱 3GB
	zb.add("end.txt", "end".to_utf8_buffer(), 0)
	var zf := _open(zb.write(_p("bad.zip")))
	assert_eq(zf.count(), 7)
	zf.read(3)
	assert_string_contains(zf.last_error, "太大", "未壓縮 2GB：上限擋下")
	assert_eq(zf.size(3), 2_000_000_000)
	for i in [1, 2, 3, 4, 5]:
		assert_eq(zf.read(i), PackedByteArray(), "entry %d 讀不到" % i)
		assert_ne(zf.last_error, "", "entry %d 有原因" % i)
	assert_engine_error("err != 1")   # CRC 錯：引擎的 decompress 失敗訊息
	assert_eq(zf.read(0).get_string_from_utf8(), "fine")
	assert_eq(zf.read(6).get_string_from_utf8(), "end")
	assert_eq(zf.read(-1), PackedByteArray(), "索引越界")
	assert_eq(zf.read(7), PackedByteArray(), "索引越界")
	assert_eq(zf.size(99), 0)


## 未壓縮大小宣稱 2GB 的 deflate entry（資料 2.1MB，壓縮比在理論上限內）：MAX_ENTRY 擋下，不配置 2GB 去解
func test_2gb_deflate_entry_rejected_by_max_entry() -> void:
	var zb := ZipBytes.new()
	var e := zb.add("2gb.ogg", Crypto.new().generate_random_bytes(2_100_000), 0)
	e["method"] = 8
	e["cd_usize"] = 2_000_000_000
	zb.add("ok.txt", "ok".to_utf8_buffer())
	var zf := _open(zb.write(_p("2gb.zip")))
	assert_eq(zf.size(0), 2_000_000_000)
	assert_eq(zf.read(0), PackedByteArray())
	assert_string_contains(zf.last_error, "太大")
	assert_eq(zf.read(1).get_string_from_utf8(), "ok")


## 宣稱的未壓縮大小超過 deflate 的理論壓縮比：不先配置那麼大的緩衝區
func test_impossible_deflate_ratio_rejected_before_decompress() -> void:
	var zb := ZipBytes.new()
	zb.add("r.txt", "tiny".to_utf8_buffer())["cd_usize"] = 100_000_000
	var zf := _open(zb.write(_p("r.zip")))
	assert_eq(zf.read(0), PackedByteArray())
	assert_string_contains(zf.last_error, "不可能")


func test_truncated_central_records_stop_parsing() -> void:
	var good := _good_bytes()
	# 把第二筆 central 的名字長度改成很大：解析到越界就停，只留第一筆
	var cd := good.size() - 22 - 2 * (46 + 5)
	assert_eq(good.decode_u32(cd + 46 + 5), 0x02014b50)
	good.encode_u16(cd + 46 + 5 + 28, 60000)
	var zf := _open(_put(_p("n.zip"), good))
	assert_eq(zf.names(), PackedStringArray(["a.txt"]))
	assert_eq(zf.read(0), _text(100, "aaaa"))


func test_every_truncation_and_bitflip_is_safe() -> void:   # 不可崩、不可卡：每個截斷長度、每個位元組翻轉都跑一次 open＋read
	_fuzz(_good_bytes())
	var zb := ZipBytes.new()   # zip64 的路徑（zip64 EOCD＋locator、zip64 extra）也翻一遍
	zb.add("a.txt", _text(40, "aaaa"))["zip64"] = true
	zb.add("b.txt", "B".to_utf8_buffer(), 0)
	zb.zip64_eocd = true
	_fuzz(zb.bytes())
	# 翻到 deflate 資料或 CRC 的那些會解壓失敗：引擎印 decompress 的 ERROR（預期）；不可有別種錯誤
	var other := 0
	for err in get_errors():
		if err.contains_text("err != 1"):
			err.handled = true
		else:
			other += 1
	assert_eq(other, 0, "除了解壓失敗沒有別的引擎錯誤")


func _fuzz(good: PackedByteArray) -> void:
	for n in good.size():
		var zf := ZipFile.new()
		if zf.open(_put(_p("t.zip"), good.slice(0, n))) == OK:
			for i in zf.count():
				zf.read(i)
		zf.close()
	for k in good.size():
		var b := good.duplicate()
		b[k] = b[k] ^ 0xFF
		var zf := ZipFile.new()
		if zf.open(_put(_p("f.zip"), b)) == OK:
			for i in zf.count():
				zf.read(i)
		zf.close()


## central directory 宣稱 > MAX_CD：open 失敗、只讀了檔尾（稀疏檔：前面是洞，不佔磁碟）
func test_central_directory_over_max_cd_fails_open() -> void:
	var p := _p("bigcd.zip")
	DirAccess.make_dir_recursive_absolute(_tmp)
	var eocd := ZipBytes.le(0x06054b50, 4) + ZipBytes.le(0, 4) + ZipBytes.le(1, 2) + ZipBytes.le(1, 2)
	eocd += ZipBytes.le(ZipFile.MAX_CD + 1, 4) + ZipBytes.le(0, 4) + ZipBytes.le(0, 2)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.seek(ZipFile.MAX_CD + 1)
	f.store_buffer(eocd)
	f.close()
	assert_eq(FileAccess.get_size(p), ZipFile.MAX_CD + 1 + 22)
	var zf := Counting.new()
	assert_ne(zf.open(p), OK)
	assert_string_contains(zf.last_error, "太大")
	assert_eq(zf.calls, 2, "只讀了檔尾")
	DirAccess.remove_absolute(p)


# ---- 規模與讀檔次數 ----

func _many(path: String, n: int) -> String:
	var zb := ZipBytes.new()
	for i in n:
		zb.add("s%05d/s.tja" % i, ("TITLE:%d\n" % i).to_utf8_buffer(), 0 if i % 2 else 8)
	return zb.write(path)


func test_5000_entries_open_and_read_all_fast() -> void:
	var p := _many(_p("many.zip"), 5000)
	var t0 := Time.get_ticks_msec()
	var zf := _open(p)
	var ok := 0
	for i in zf.count():
		if zf.read(i).get_string_from_utf8() == "TITLE:%d\n" % i:
			ok += 1
	var ms := Time.get_ticks_msec() - t0
	gut.p("5000 entries open+read: %d ms" % ms)
	assert_eq(ok, 5000)
	assert_lt(ms, 3000)


func test_file_calls_constant_in_entry_count_and_index() -> void:
	var small := Counting.new()
	assert_eq(small.open(_many(_p("s.zip"), 10)), OK)
	var big := Counting.new()
	assert_eq(big.open(_many(_p("b.zip"), 2000)), OK)
	assert_eq(big.calls, small.calls, "open 的讀檔次數不隨 entry 數變")
	assert_lte(small.calls, 4)
	var per: Array[int] = []
	for pair in [[small, 0], [small, 9], [big, 0], [big, 1999], [big, 1000]]:
		var zf: Counting = pair[0]
		zf.calls = 0
		assert_ne(zf.read(pair[1]), PackedByteArray())
		per.append(zf.calls)
	assert_eq(per, [4, 4, 4, 4, 4] as Array[int], "read(i) 的讀檔次數是常數")


func test_length_falls_back_to_seek_end() -> void:
	var zb := ZipBytes.new()
	zb.add("a.txt", "AAA".to_utf8_buffer())
	var p := zb.write(_p("len.zip"))
	var zf := Length.new()
	zf.length_zero = true
	assert_eq(zf.open(p), OK, "get_length 回 0：退到 seek_end＋get_position")
	assert_eq(zf.read(0).get_string_from_utf8(), "AAA")
	var both := Length.new()
	both.length_zero = true
	both.end_zero = true
	assert_ne(both.open(p), OK, "兩條都回 0：開不了")
	assert_ne(both.last_error, "")
	var normal := Length.new()
	normal.end_zero = true
	assert_eq(normal.open(p), OK, "get_length 正常時不靠 seek_end")


## 壓縮後大小超出檔尾：配置前就擋（只讀了 local header，沒有去 get_buffer 那個大小）
func test_csize_beyond_file_end_never_allocates() -> void:
	var zb := ZipBytes.new()
	zb.add("big.ogg", "x".to_utf8_buffer())["cd_csize"] = 50_000_000   # deflate；壓縮比與上限都過得了
	var zf := Counting.new()
	assert_eq(zf.open(zb.write(_p("cs.zip"))), OK)
	zf.calls = 0
	assert_eq(zf.read(0), PackedByteArray())
	assert_string_contains(zf.last_error, "越界")
	assert_eq(zf.calls, 2, "只有 local header 的 seek＋get_buffer")


## zip64 extra 只放寫滿的欄位（順序固定 未壓縮／壓縮後／位移）：只有 offset、usize＋offset
func test_zip64_extra_with_field_subsets() -> void:
	var a := _text(200, "usize+offset ")
	var b := _text(100, "offset only ")
	var zb := ZipBytes.new()
	zb.add("a.txt", a)["z64_fields"] = ["usize", "offset"]
	zb.add("b.txt", b, 0)["z64_fields"] = ["offset"]
	zb.add("c.txt", "csize".to_utf8_buffer())["z64_fields"] = ["csize"]
	var bytes := zb.bytes()
	var cd := bytes.size() - 22 - (46 + 5 + 20) - (46 + 5 + 12) - (46 + 5 + 12)
	assert_eq(bytes.decode_u32(cd), 0x02014b50)
	assert_eq([bytes.decode_u32(cd + 24), bytes.decode_u32(cd + 42)], [0xFFFFFFFF, 0xFFFFFFFF], "a：usize 與 offset 寫滿")
	assert_ne(bytes.decode_u32(cd + 20), 0xFFFFFFFF, "a：csize 不寫滿")
	var p := _put(_p("z64sub.zip"), bytes)
	var zf := _open(p)
	assert_eq(zf.size(0), a.size())
	assert_eq(zf.read(0), a)
	assert_eq(zf.size(1), b.size())
	assert_eq(zf.read(1), b)
	assert_eq(zf.read(2).get_string_from_utf8(), "csize")
	_same_as_zipreader(p)


# ---- 名字編碼：UTF-8 → UTF-8；不合法且沒設 bit 11 → CP932；不合法且設了 bit 11 → 照舊（U+FFFD） ----

func _hex(h: String) -> PackedByteArray:
	var out := PackedByteArray()
	for x in h.split(" ", false):
		out.append(x.hex_to_int())
	return out


func _names_of(name_bytes: Array, flags := 0) -> PackedStringArray:
	var zb := ZipBytes.new()
	for nb: PackedByteArray in name_bytes:
		var e := zb.add(nb, "x".to_utf8_buffer(), 0)
		e["flags"] = flags
	return _open(zb.write(_p("n.zip"))).names()


func test_cp932_name_without_utf8_flag_is_decoded() -> void:
	var n := _names_of([_hex("8B C8 83 5C 2F 8B C8 83 5C 2E 74 6A 61")])
	assert_eq(n[0], "曲ソ/曲ソ.tja")


func test_invalid_utf8_name_with_utf8_flag_keeps_replacement() -> void:
	var n := _names_of([_hex("8B C8 83 5C 2F 8B C8 83 5C 2E 74 6A 61")], 0x800)
	assert_eq(n[0], _hex("8B C8 83 5C 2F 8B C8 83 5C 2E 74 6A 61").get_string_from_utf8())
	assert_true(n[0].contains("�"))
	assert_false(n[0].contains("曲"))


func test_utf8_name_without_flag_stays_utf8() -> void:
	assert_eq(_names_of(["太鼓/a.tja".to_utf8_buffer()])[0], "太鼓/a.tja")


func test_cp932_names_with_5c_trail_stay_distinct() -> void:
	var n := _names_of([_hex("95 5C 2E 74 6A 61"), _hex("94 5C 2E 74 6A 61")])
	assert_eq(n[0], "表.tja")
	assert_eq(n[1], "能.tja")
	assert_ne(n[0], n[1])


func test_utf8_name_with_bom_without_flag_is_not_cp932() -> void:
	var raw := _hex("EF BB BF") + "太鼓/a.tja".to_utf8_buffer()
	assert_eq(_names_of([raw])[0], "太鼓/a.tja")


func test_utf8_name_with_nul_without_flag_is_not_cp932() -> void:
	var raw := "太鼓/a.tja".to_utf8_buffer() + _hex("00 41")
	assert_eq(raw.get_string_from_utf8(), "太鼓/a.tja", "引擎在 NUL 截斷")
	assert_eq(_names_of([raw])[0], "太鼓/a.tja")
