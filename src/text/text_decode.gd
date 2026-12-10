class_name TextDecode
extends RefCounted
## 譜面文字解碼：UTF-8 或 CP932（Shift-JIS）。表在 Cp932Table（產生檔）。

const REPLACEMENT := 0xFFFD
const TRAILS := 188
## 預檢只看開頭這麼多位元組（CP932 的日文幾乎一定在檔頭）
const SNIFF := 1024

## 載入時就建好（背景執行緒會呼叫 cp932，不能在第一次呼叫時才賦值）
static var _table: PackedByteArray = Marshalls.base64_to_raw(Cp932Table.B64)
## 走到引擎 round-trip 的次數（測試用，證明預檢真的擋掉非 UTF-8）
## 只給測試用的計數器，沒有同步
static var native_checks := 0


## 整串的 UTF-8 結構檢查（給短字串如 zip 名字用）：不呼叫引擎，NUL 與 BOM 都算合法。
static func looks_utf8(bytes: PackedByteArray) -> bool:
	return not _sniff_invalid(bytes, bytes.size())


static func is_utf8(bytes: PackedByteArray) -> bool:
	# 預檢先靜靜地擋掉明顯不是 UTF-8 的（CP932）：get_string_from_utf8 遇壞位元組會每處印一行引擎錯誤
	if _sniff_invalid(bytes):
		return false
	native_checks += 1
	return bytes.get_string_from_utf8().to_utf8_buffer() == bytes


## 只看前 limit（預設 SNIFF）個位元組的 UTF-8 結構（不檢查過長編碼／代理）：有壞的 → true。
## 多位元組序列被視窗截斷不算壞（視窗當乾淨）；被輸入真正的結尾截斷才算壞。
static func _sniff_invalid(bytes: PackedByteArray, limit := SNIFF) -> bool:
	var n := bytes.size()
	var end := mini(n, limit)
	var i := 0
	while i < end:
		var b := bytes[i]
		i += 1
		if b < 0x80:
			continue
		var need := 0
		if b >= 0xC2 and b <= 0xDF:
			need = 1
		elif b >= 0xE0 and b <= 0xEF:
			need = 2
		elif b >= 0xF0 and b <= 0xF4:
			need = 3
		else:
			return true
		for _k in need:
			if i >= end:
				return end == n   # 視窗截斷：不算壞；真的到輸入結尾：壞
			if bytes[i] < 0x80 or bytes[i] > 0xBF:
				return true
			i += 1
	return false


## UTF-16 帶 BOM → 照 BOM 解。其餘：去 BOM、去 NUL。有 BOM → 一律 UTF-8（壞位元組變 U+FFFD，不退 CP932）；
## 沒有 BOM：合法 UTF-8 就照 UTF-8 解，否則當 CP932。
static func text(bytes: PackedByteArray) -> String:
	# UTF-16 帶 BOM（FF FE＝LE、FE FF＝BE）：引擎的 get_string_from_utf16 認 BOM 與位元組序（4.7.2 實測），尾端落單的位元組丟掉
	if bytes.size() >= 2 and ((bytes[0] == 0xFF and bytes[1] == 0xFE) or (bytes[0] == 0xFE and bytes[1] == 0xFF)):
		return bytes.slice(0, bytes.size() - (bytes.size() & 1)).get_string_from_utf16()
	var bom := bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF
	if bom:
		bytes = bytes.slice(3)
	if bytes.has(0):
		var kept := PackedByteArray()
		for b in bytes:
			if b != 0:
				kept.append(b)
		bytes = kept
	if bom or is_utf8(bytes):
		return bytes.get_string_from_utf8()
	return cp932(bytes)


static func cp932(bytes: PackedByteArray) -> String:
	var cps := PackedInt32Array()
	var n := bytes.size()
	cps.resize(n)
	var out := 0
	var i := 0
	while i < n:
		var b := bytes[i]
		i += 1
		var cp := REPLACEMENT
		if b < 0x80:
			cp = b
		elif b >= 0xA1 and b <= 0xDF:
			cp = 0xFF61 + (b - 0xA1)
		elif (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC):
			if i < n:
				var t := bytes[i]
				if (t >= 0x40 and t <= 0x7E) or (t >= 0x80 and t <= 0xFC):
					i += 1
					var li := b - 0x81 if b <= 0x9F else b - 0xE0 + 31
					var ti := t - 0x40 if t <= 0x7E else t - 0x41
					var at := (li * TRAILS + ti) * 2
					var v := _table[at] | (_table[at + 1] << 8)
					if v != 0:
						cp = v
		cps[out] = cp
		out += 1
	cps.resize(out)
	return cps.to_byte_array().get_string_from_utf32()
