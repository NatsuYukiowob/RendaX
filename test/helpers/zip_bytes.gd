class_name ZipBytes
extends RefCounted

# 測試用：手工組 zip 位元組（小端欄位、raw DEFLATE、CRC32），用來做 ZIPPacker 寫不出來的 zip：
# data descriptor、檔尾註解、local／central extra 不同、zip64、非 UTF-8 名、加密旗標、其他壓縮法、各種壞欄位。
# 用法：var zb := ZipBytes.new(); var e := zb.add("a.txt", data); e["cd_usize"] = ...; zb.bytes()
# entry 欄位（add 回傳的 Dictionary，可直接改）：
#   name（PackedByteArray）、payload（實際寫進去的資料）、method、flags、crc、csize、usize、
#   descriptor（bit 3：local 的 crc／大小寫 0，資料後接 50 4b 07 08 描述）、zip64（大小與位移走 zip64 extra）、
#   z64_fields（只讓這幾個欄位走 zip64：["usize","csize","offset"] 的子集；空＝zip64 為 true 時三個都走）、
#   local_extra／central_extra（額外的 extra 欄位）、cd_csize／cd_usize／cd_crc／cd_offset（≥0 時蓋掉 central 的值）。

var entries: Array[Dictionary] = []
var comment := PackedByteArray()
var zip64_eocd := false   # EOCD 的數量／大小／位移寫滿 0xFFFF／0xFFFFFFFF，真值放 zip64 EOCD
var eocd_count := -1      # ≥0 時蓋掉 EOCD 的 entry 數
var eocd_cd_offset := -1  # ≥0 時蓋掉 EOCD 的 central directory 位移


static func le(v: int, n: int) -> PackedByteArray:
	var b := PackedByteArray()
	for i in n:
		b.append((v >> (8 * i)) & 0xFF)
	return b


## raw DEFLATE：引擎的 COMPRESSION_DEFLATE 是 zlib 包裝（2 bytes 檔頭＋4 bytes adler32），去頭去尾。
static func raw_deflate(data: PackedByteArray) -> PackedByteArray:
	var z := data.compress(FileAccess.COMPRESSION_DEFLATE)
	return z.slice(2, z.size() - 4)


## CRC32：借 gzip 檔尾（倒數 8～5 bytes），不自己寫表。
static func crc32(data: PackedByteArray) -> int:
	if data.is_empty():
		return 0   # 引擎壓空陣列回空陣列
	var g := data.compress(FileAccess.COMPRESSION_GZIP)
	return g.decode_u32(g.size() - 8)


## name：String（UTF-8）或 PackedByteArray（原樣）；method 0＝stored、8＝deflate、其他＝payload 原樣（不壓）。
func add(name: Variant, data: PackedByteArray, method := 8) -> Dictionary:
	var payload := raw_deflate(data) if method == 8 else data
	var e := {
		"name": name if name is PackedByteArray else String(name).to_utf8_buffer(),
		"payload": payload, "method": method, "flags": 0,
		"crc": crc32(data), "csize": payload.size(), "usize": data.size(),
		"descriptor": false, "zip64": false, "z64_fields": [],
		"local_extra": PackedByteArray(), "central_extra": PackedByteArray(),
		"cd_csize": -1, "cd_usize": -1, "cd_crc": -1, "cd_offset": -1,
	}
	entries.append(e)
	return e


func bytes() -> PackedByteArray:
	var out := PackedByteArray()
	var offsets: Array[int] = []
	for e in entries:
		offsets.append(out.size())
		var desc: bool = e["descriptor"]
		var f64 := _z64_fields(e)
		var z64 := not f64.is_empty()
		var lu := f64.has("usize")
		var lc := f64.has("csize")
		var lextra := PackedByteArray()
		var lvals := ([e["usize"]] if lu else []) + ([e["csize"]] if lc else [])
		if not lvals.is_empty():
			lextra.append_array(_z64_extra(lvals))
		lextra.append_array(e["local_extra"])
		out.append_array(le(0x04034b50, 4))
		out.append_array(le(45 if z64 else 20, 2))
		out.append_array(le(e["flags"] | (8 if desc else 0), 2))
		out.append_array(le(e["method"], 2))
		out.append_array(le(0, 2))        # 時間
		out.append_array(le(0x21, 2))     # 日期 1980-01-01
		out.append_array(le(0 if desc else e["crc"], 4))
		out.append_array(le(0 if desc else (0xFFFFFFFF if lc else e["csize"]), 4))
		out.append_array(le(0 if desc else (0xFFFFFFFF if lu else e["usize"]), 4))
		out.append_array(le(e["name"].size(), 2))
		out.append_array(le(lextra.size(), 2))
		out.append_array(e["name"])
		out.append_array(lextra)
		out.append_array(e["payload"])
		if desc:
			out.append_array(le(0x08074b50, 4))
			out.append_array(le(e["crc"], 4))
			out.append_array(le(e["csize"], 4))
			out.append_array(le(e["usize"], 4))
	var cd_start := out.size()
	for i in entries.size():
		var e := entries[i]
		var f64 := _z64_fields(e)
		var z64 := not f64.is_empty()
		var crc: int = e["cd_crc"] if e["cd_crc"] >= 0 else e["crc"]
		var cs: int = e["cd_csize"] if e["cd_csize"] >= 0 else e["csize"]
		var us: int = e["cd_usize"] if e["cd_usize"] >= 0 else e["usize"]
		var off: int = e["cd_offset"] if e["cd_offset"] >= 0 else offsets[i]
		var cextra := PackedByteArray()
		if z64:
			var vals := ([us] if f64.has("usize") else []) + ([cs] if f64.has("csize") else []) + ([off] if f64.has("offset") else [])
			cextra.append_array(_z64_extra(vals))
		cextra.append_array(e["central_extra"])
		out.append_array(le(0x02014b50, 4))
		out.append_array(le(45 if z64 else 20, 2))   # made by
		out.append_array(le(45 if z64 else 20, 2))   # 需要的版本
		out.append_array(le(e["flags"] | (8 if e["descriptor"] else 0), 2))
		out.append_array(le(e["method"], 2))
		out.append_array(le(0, 2))
		out.append_array(le(0x21, 2))
		out.append_array(le(crc, 4))
		out.append_array(le(0xFFFFFFFF if f64.has("csize") else cs, 4))
		out.append_array(le(0xFFFFFFFF if f64.has("usize") else us, 4))
		out.append_array(le(e["name"].size(), 2))
		out.append_array(le(cextra.size(), 2))
		out.append_array(le(0, 2))   # 註解長度
		out.append_array(le(0, 2))   # disk
		out.append_array(le(0, 2))   # 內部屬性
		out.append_array(le(0, 4))   # 外部屬性
		out.append_array(le(0xFFFFFFFF if f64.has("offset") else off, 4))
		out.append_array(e["name"])
		out.append_array(cextra)
	var cd_size := out.size() - cd_start
	var count := eocd_count if eocd_count >= 0 else entries.size()
	var cd_off := eocd_cd_offset if eocd_cd_offset >= 0 else cd_start
	if zip64_eocd:
		var z := out.size()
		out.append_array(le(0x06064b50, 4))
		out.append_array(le(44, 8))
		out.append_array(le(45, 2))
		out.append_array(le(45, 2))
		out.append_array(le(0, 4))
		out.append_array(le(0, 4))
		out.append_array(le(count, 8))
		out.append_array(le(count, 8))
		out.append_array(le(cd_size, 8))
		out.append_array(le(cd_off, 8))
		out.append_array(le(0x07064b50, 4))
		out.append_array(le(0, 4))
		out.append_array(le(z, 8))
		out.append_array(le(1, 4))
	out.append_array(le(0x06054b50, 4))
	out.append_array(le(0, 2))
	out.append_array(le(0, 2))
	out.append_array(le(0xFFFF if zip64_eocd else count, 2))
	out.append_array(le(0xFFFF if zip64_eocd else count, 2))
	out.append_array(le(0xFFFFFFFF if zip64_eocd else cd_size, 4))
	out.append_array(le(0xFFFFFFFF if zip64_eocd else cd_off, 4))
	out.append_array(le(comment.size(), 2))
	out.append_array(comment)
	return out


func write(path: String) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes())
	f.close()
	return path


static func _z64_fields(e: Dictionary) -> Array:
	var f: Array = e["z64_fields"]
	if f.is_empty() and e["zip64"]:
		return ["usize", "csize", "offset"]
	return f


static func _z64_extra(vals: Array) -> PackedByteArray:
	var b := le(0x0001, 2)
	b.append_array(le(8 * vals.size(), 2))
	for v: int in vals:
		b.append_array(le(v, 8))
	return b
