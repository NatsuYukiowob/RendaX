class_name ZipFile
extends RefCounted

## 唯讀的 zip：open 時一次把 central directory 整塊讀進記憶體解析；之後以「索引」取 entry，每個 entry 的讀檔次數是常數。
##
## 為什麼不用引擎的 ZIPReader：read_file(name) 每次都從第一個 entry 線性找（minizip unzLocateFile），整包逐一讀是 O(n²)。
## 桌面實測 1000／2000／4000 個 entry 逐一讀 1.7／6.7／26.4 秒；真的曲包（9079 個 entry）匯入 162 秒。
## 手機上經 content:// 讀，每次讀檔都過 JNI（101 個 entry 開檔 76ms），所以這裡也把讀檔「次數」壓到最少：
## open＝檔尾 1 次＋central directory 1 次（zip64 多 1～2 次）；read(i)＝local header 1 次＋資料 1 次（各配一次 seek）。
##
## 支援：stored（0）、deflate（8）；data descriptor（bit 3，大小一律以 central 為準）；zip64（zip64 EOCD 與 zip64 extra）；
##       檔尾註解與 EOCD 後面多接的資料（從檔尾往前找簽名；候選要「位置＋22＋註解長度 ≤ 檔長」且
##       「central directory 的位移＋大小 ≤ 這個 EOCD 的位置」才算數，不然繼續往前找——註解裡的假簽名多半過不了）。
## 不支援（read 回空、last_error 說明，names／size 照常列出）：加密（bit 0）、其他壓縮法、分卷。
## 名字：位元組是合法 UTF-8 → UTF-8；不合法且 general purpose bit 11（UTF-8 旗標）有設 → 照 UTF-8 解（壞位元組變 U+FFFD，與 ZIPReader 相同）；
##       不合法且沒設 → 當 CP932（日本 Windows 做的 zip）。名字可能撞在一起，所以以索引取。
## 前面接了其他資料的 zip（自解壓檔）不支援：位移照字面用、越界就讀不到。
##
## deflate 的解法：zip 裡是 raw DEFLATE；引擎的 COMPRESSION_DEFLATE 要 zlib 包裝（缺 adler32 會失敗），
## 所以包成 gzip（10 bytes 檔頭＋raw＋central 的 CRC32＋未壓縮大小 mod 2³²）用 COMPRESSION_GZIP 解——引擎順便驗 CRC 與長度。
## stored 的 entry 也驗 CRC（ZIPReader 兩種都驗）：GDScript 沒有內建 crc32，所以把資料切成 deflate 的 stored block
## （BTYPE=00，每塊 ≤65535 bytes：1 byte 檔頭＋LEN＋NLEN＋原資料）同樣包成 gzip 交給引擎解。
## 檔長先用 get_length()（引擎 ZIPReader 的 minizip 取檔長就是它：core/io/zip_io.cpp 的 SEEK_END＝get_length()＋offset，
## 手機 content:// 上走過）；≤0 才退到 seek_end(0)＋get_position()；兩個都 ≤0 → open 失敗。
##
## 不可信輸入：每個位移與長度先驗邊界再取值／配置；所有迴圈以緩衝區長度為界。
## 上限：單一 entry 的壓縮前或後大小 > MAX_ENTRY → read 回空（防炸彈；音檔不會這麼大）；
##       deflate 宣稱的未壓縮大小超過壓縮後大小的理論上限（1032 倍）也當壞檔，不先配置那麼大的緩衝區；
##       central directory > MAX_CD → open 失敗。
## 檔案在 open 時開、close 時關；read 可在背景執行緒呼叫（同一個實例不會被兩條執行緒同時用）。

const MAX_ENTRY := 512 * 1024 * 1024
const MAX_CD := 256 * 1024 * 1024
const _EOCD_SIZE := 22
const _MAX_COMMENT := 65535
const _MAX_DEFLATE_RATIO := 1032

## 最近一次 open／read 失敗的原因（給 log 用）；成功時清成 ""
var last_error := ""

var _f: FileAccess
var _len := 0
var _names := PackedStringArray()
var _flags := PackedInt32Array()
var _method := PackedInt32Array()
var _crc := PackedInt64Array()
var _csize := PackedInt64Array()   # -1＝壞欄位
var _usize := PackedInt64Array()
var _off := PackedInt64Array()


func open(path: String) -> Error:
	close()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		last_error = "開不了：%s" % error_string(FileAccess.get_open_error())
		return ERR_CANT_OPEN
	_f = f
	_len = _io_length()
	if _len <= 0:
		_len = _io_end_position()
	if _len <= 0:
		close()
		last_error = "取不到檔長（或是空檔）"
		return ERR_FILE_CORRUPT
	var err := _read_directory()
	if err != "":
		close()
		last_error = err
		return ERR_FILE_CORRUPT
	last_error = ""
	return OK


func close() -> void:
	if _f != null:
		_f.close()
	_f = null
	_len = 0
	_names = PackedStringArray()
	_flags = PackedInt32Array()
	_method = PackedInt32Array()
	_crc = PackedInt64Array()
	_csize = PackedInt64Array()
	_usize = PackedInt64Array()
	_off = PackedInt64Array()


func count() -> int:
	return _names.size()


## central directory 順序；含資料夾 entry（以 "/" 結尾）
func names() -> PackedStringArray:
	return _names


## 未壓縮大小（以 central directory 為準）；索引越界回 0；zip64 欄位壞掉回 -1
func size(i: int) -> int:
	return _usize[i] if i >= 0 and i < _usize.size() else 0


## 失敗回空陣列並設 last_error
func read(i: int) -> PackedByteArray:
	if _f == null:
		return _fail("zip 沒有開")
	if i < 0 or i >= _names.size():
		return _fail("索引 %d 越界" % i)
	var csize := _csize[i]
	var usize := _usize[i]
	var off := _off[i]
	var method := _method[i]
	if csize < 0 or usize < 0 or off < 0:
		return _fail("%s：zip64 欄位壞掉" % _names[i])
	if (_flags[i] & 1) != 0:
		return _fail("%s：不支援加密" % _names[i])
	if method != 0 and method != 8:
		return _fail("%s：不支援壓縮法 %d" % [_names[i], method])
	if csize > MAX_ENTRY or usize > MAX_ENTRY:
		return _fail("%s：太大（壓縮後 %d／未壓縮 %d bytes）" % [_names[i], csize, usize])
	if method == 0 and csize != usize:
		return _fail("%s：stored 但兩個大小不同" % _names[i])
	if method == 8 and usize > csize * _MAX_DEFLATE_RATIO + 258:
		return _fail("%s：未壓縮大小不可能這麼大" % _names[i])
	if off > _len - 30:
		return _fail("%s：local header 越界" % _names[i])
	_io_seek(off)
	var h := _io_get(30)
	if h.size() != 30 or h.decode_u32(0) != 0x04034b50:
		return _fail("%s：local header 壞掉" % _names[i])
	var start := off + 30 + h.decode_u16(26) + h.decode_u16(28)   # local 自己的名字與 extra 長度
	if csize > _len - start:
		return _fail("%s：資料越界" % _names[i])
	if usize == 0:
		last_error = ""
		return PackedByteArray()
	_io_seek(start)
	var raw := _io_get(csize)
	if raw.size() != csize:
		return _fail("%s：讀不滿" % _names[i])
	var g := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 0xff])
	if method == 8:
		g.append_array(raw)
	else:
		_append_stored_blocks(g, raw)
	var trailer := PackedByteArray()
	trailer.resize(8)
	trailer.encode_u32(0, _crc[i])
	trailer.encode_u32(4, usize & 0xFFFFFFFF)
	g.append_array(trailer)
	var out := g.decompress(usize, FileAccess.COMPRESSION_GZIP)
	if out.size() != usize:
		return _fail("%s：解壓失敗（CRC 不符等）" % _names[i])
	last_error = ""
	return out


## stored 的資料切成 deflate stored block（BTYPE=00，每塊 ≤65535 bytes）接在 g 後面；data 非空
static func _append_stored_blocks(g: PackedByteArray, data: PackedByteArray) -> void:
	var p := 0
	while p < data.size():
		var n := mini(65535, data.size() - p)
		var last := p + n >= data.size()
		g.append_array(PackedByteArray([1 if last else 0, n & 0xFF, n >> 8, ~n & 0xFF, (~n >> 8) & 0xFF]))
		g.append_array(data.slice(p, p + n))
		p += n


# ---- 讀檔的縫（測試用子類別數呼叫次數） ----

func _io_length() -> int:
	return _f.get_length()


func _io_end_position() -> int:
	_f.seek_end(0)
	return _f.get_position()


func _io_seek(pos: int) -> void:
	_f.seek(pos)


func _io_get(n: int) -> PackedByteArray:
	return _f.get_buffer(n)


## seek＋get_buffer；越界或讀不滿回空
func _read_at(pos: int, n: int) -> PackedByteArray:
	if pos < 0 or n < 0 or pos > _len - n:
		return PackedByteArray()
	_io_seek(pos)
	var b := _io_get(n)
	return b if b.size() == n else PackedByteArray()


func _fail(why: String) -> PackedByteArray:
	last_error = why
	return PackedByteArray()


## 回錯誤原因（""＝成功）
func _read_directory() -> String:
	if _len < _EOCD_SIZE:
		return "不是 zip（太短）"
	var tail_len := mini(_len, _EOCD_SIZE + _MAX_COMMENT)
	var tail_pos := _len - tail_len
	var tail := _read_at(tail_pos, tail_len)
	if tail.is_empty():
		return "讀不到檔尾"
	# EOCD：從後往前找簽名；候選要「位置＋22＋註解長度 ≤ 檔長」且「central 落在這個 EOCD 之前」才算數
	var e := tail_len - _EOCD_SIZE
	var cd := PackedInt64Array()   # [位移, 大小]
	while e >= 0:
		if tail.decode_u32(e) == 0x06054b50 and e + _EOCD_SIZE + tail.decode_u16(e + 20) <= tail_len:
			cd = _central_of(tail, tail_pos, e)
			if cd.size() == 2 and cd[0] >= 0 and cd[1] >= 0 and cd[1] <= tail_pos + e and cd[0] <= tail_pos + e - cd[1]:
				break
		e -= 1
	if e < 0:
		return "不是 zip（找不到 EOCD）"
	var cd_off := cd[0]
	var cd_size := cd[1]
	if cd_size > MAX_CD:
		return "central directory 太大（%d bytes）" % cd_size
	var buf := _read_at(cd_off, cd_size) if cd_size > 0 else PackedByteArray()
	if buf.size() != cd_size:
		return "讀不到 central directory"
	_parse_central(buf)
	return ""


## tail[e] 的 EOCD 所指的 central directory [位移, 大小]（zip64 時用 zip64 EOCD 的值）；zip64 記錄壞掉回空
func _central_of(tail: PackedByteArray, tail_pos: int, e: int) -> PackedInt64Array:
	var cd_size: int = tail.decode_u32(e + 12)
	var cd_off: int = tail.decode_u32(e + 16)
	if tail.decode_u16(e + 10) == 0xFFFF or cd_size == 0xFFFFFFFF or cd_off == 0xFFFFFFFF:
		# zip64：EOCD 正前方 20 bytes 是 zip64 EOCD locator，它指向 zip64 EOCD（56 bytes）
		var loc := tail.slice(e - 20, e) if e >= 20 else _read_at(tail_pos + e - 20, 20)
		if loc.size() == 20 and loc.decode_u32(0) == 0x07064b50:
			var z := _read_at(loc.decode_u64(8), 56)
			if z.size() != 56 or z.decode_u32(0) != 0x06064b50:
				return PackedInt64Array()
			cd_size = z.decode_u64(40)
			cd_off = z.decode_u64(48)
	return PackedInt64Array([cd_off, cd_size])


## entry 數不看 EOCD：照實際解析到的；簽名不對或越界就停
func _parse_central(cd: PackedByteArray) -> void:
	var p := 0
	while p <= cd.size() - 46 and cd.decode_u32(p) == 0x02014b50:
		var nlen := cd.decode_u16(p + 28)
		var xlen := cd.decode_u16(p + 30)
		var clen := cd.decode_u16(p + 32)
		var name_at := p + 46
		var next := name_at + nlen + xlen + clen
		if next > cd.size():
			break
		var usize: int = cd.decode_u32(p + 24)
		var csize: int = cd.decode_u32(p + 20)
		var off: int = cd.decode_u32(p + 42)
		# zip64 extra（id 0x0001）：只放 32 位元欄位寫滿的那幾個，順序固定是 未壓縮／壓縮後／位移
		if usize == 0xFFFFFFFF or csize == 0xFFFFFFFF or off == 0xFFFFFFFF:
			var z64 := _zip64_extra(cd, name_at + nlen, name_at + nlen + xlen)
			var k := 0
			if usize == 0xFFFFFFFF:
				usize = z64[k] if k < z64.size() else -1
				k += 1
			if csize == 0xFFFFFFFF:
				csize = z64[k] if k < z64.size() else -1
				k += 1
			if off == 0xFFFFFFFF:
				off = z64[k] if k < z64.size() else -1
		var flags := cd.decode_u16(p + 8)
		_names.append(_decode_name(cd.slice(name_at, name_at + nlen), flags))
		_flags.append(flags)
		_method.append(cd.decode_u16(p + 10))
		_crc.append(cd.decode_u32(p + 16))
		_usize.append(maxi(usize, -1))   # decode_u64 超過 2⁶³ 會是負數 → 壞欄位
		_csize.append(maxi(csize, -1))
		_off.append(maxi(off, -1))
		p = next


## 名字不走 TextDecode.text（名字不該去 BOM／NUL）；只用 looks_utf8（純結構，不經引擎：引擎會吃掉開頭 BOM、在 NUL 截斷）判斷，再分三支。
static func _decode_name(raw: PackedByteArray, flags: int) -> String:
	if (flags & 0x800) != 0 or TextDecode.looks_utf8(raw):
		return raw.get_string_from_utf8()
	return TextDecode.cp932(raw)


## extra 區 [from, to) 裡 id 0x0001 的 64 位元值（依序）；沒有就回空
static func _zip64_extra(cd: PackedByteArray, from: int, to: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	var q := from
	while q <= to - 4:
		var id := cd.decode_u16(q)
		var n := cd.decode_u16(q + 2)
		if q + 4 + n > to:
			break
		if id == 0x0001:
			var r := q + 4
			while r <= q + 4 + n - 8:
				out.append(cd.decode_u64(r))
				r += 8
			return out
		q += 4 + n
	return out
