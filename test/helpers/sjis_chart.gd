class_name SjisChart
extends RefCounted
## 測試用的最小譜面：同一份內容的 CP932 與 UTF-8 兩種位元組。日文部分用十六進位寫，其餘 ASCII。
## 曲名＝テスト曲、副題＝--表ソ能（表／能的第二位元組是 0x5C）、WAVE＝曲ソ.ogg。

const TITLE := "テスト曲"
const SUBTITLE := "--表ソ能"
const WAVE := "曲ソ.ogg"
const BOX_TITLE := "太鼓"   # box.def 的 #TITLE
const NOTES := 8             # 譜面裡的音符數（1 與 2 各算一個）

const _T := "83 65 83 58 83 67 8B C8"
const _S := "2D 2D 95 5C 83 5C 94 5C"
const _W := "8B C8 83 5C 2E 6F 67 67"
const _BOX := "91 BE 8C DB"


## 譜面拆成片段：String＝ASCII（兩種編碼相同）、[十六進位, 原文]＝日文
static func _chart_parts() -> Array:
	return [
		"TITLE:", [_T, TITLE], "\nSUBTITLE:", [_S, SUBTITLE], "\nWAVE:", [_W, WAVE],
		"\nBPM:120\nOFFSET:0\nCOURSE:Oni\nLEVEL:8\n#START\n1020,\n1111,\n2020,\n0,\n#END\n",
	]


static func _box_parts() -> Array:
	return ["#TITLE:", [_BOX, BOX_TITLE], "\n#GENRE:J-POP\n"]


static func _hex(hex: String) -> PackedByteArray:
	var out := PackedByteArray()
	for h in hex.split(" ", false):
		out.append(h.hex_to_int())
	return out


static func _join(parts: Array, as_cp932: bool) -> PackedByteArray:
	var out := PackedByteArray()
	for p: Variant in parts:
		if p is String:
			out.append_array(p.to_utf8_buffer())
		elif as_cp932:
			out.append_array(_hex(p[0]))
		else:
			out.append_array(p[1].to_utf8_buffer())
	return out


static func cp932() -> PackedByteArray:
	return _join(_chart_parts(), true)


static func utf8() -> PackedByteArray:
	return _join(_chart_parts(), false)


static func box_def_cp932() -> PackedByteArray:
	return _join(_box_parts(), true)


static func box_def_utf8() -> PackedByteArray:
	return _join(_box_parts(), false)
