extends GutTest

const FFFD := "�"


func _b(hex: String) -> PackedByteArray:
	var out := PackedByteArray()
	for h in hex.split(" ", false):
		out.append(h.hex_to_int())
	return out


func test_utf8_passes_through() -> void:
	var b := "太鼓 abc".to_utf8_buffer()
	assert_eq(TextDecode.text(b), "太鼓 abc")
	assert_true(TextDecode.is_utf8(b))


func test_bom_is_dropped() -> void:
	assert_eq(TextDecode.text(_b("EF BB BF 61")), "a")


func test_empty() -> void:
	assert_eq(TextDecode.text(PackedByteArray()), "")
	assert_true(TextDecode.is_utf8(PackedByteArray()))


func test_cp932_kanji_kana() -> void:
	assert_eq(TextDecode.cp932(_b("91 BE 8C DB 82 A0 83 41")), "太鼓あア")


func test_cp932_trail_5c() -> void:
	var s := TextDecode.cp932(_b("95 5C 83 5C 94 5C"))
	assert_eq(s, "表ソ能")
	assert_eq(s.length(), 3)
	assert_false(s.contains("\\"))


func test_cp932_halfwidth_kana() -> void:
	assert_eq(TextDecode.cp932(_b("B6 DE")), "ｶﾞ")


func test_cp932_nec_special() -> void:
	assert_eq(TextDecode.cp932(_b("87 40")), "①")


func test_cp932_ibm_ext() -> void:
	assert_eq(TextDecode.cp932(_b("FC 4B")), "黑")


func test_cp932_ascii_mixed() -> void:
	assert_eq(TextDecode.cp932(_b("54 49 54 4C 45 3A 8B C8 83 5C 0A 42 50 4D 3A 31 32 30")), "TITLE:曲ソ\nBPM:120")


func test_undefined_pair_is_replacement() -> void:
	assert_eq(TextDecode.cp932(_b("81 AD 41")), FFFD + "A")


func test_lead_then_newline_keeps_newline() -> void:
	assert_eq(TextDecode.cp932(_b("82 0A 41")), FFFD + "\nA")


func test_lead_then_invalid_trail_rejudges() -> void:
	assert_eq(TextDecode.cp932(_b("81 7F 82 A0")), FFFD + "\u007Fあ")


func test_lone_lead_at_end() -> void:
	assert_eq(TextDecode.cp932(_b("41 82")), "A" + FFFD)


func test_invalid_single_bytes() -> void:
	assert_eq(TextDecode.cp932(_b("80 A0 FD FF")), FFFD.repeat(4))


func test_text_picks_cp932_when_not_utf8() -> void:
	var b := _b("83 65 83 58 83 67 8B C8")
	assert_false(TextDecode.is_utf8(b))
	assert_eq(TextDecode.text(b), "テスト曲")


func test_table_size() -> void:
	assert_eq(Marshalls.base64_to_raw(Cp932Table.B64).size(), 22560)


func test_text_drops_nul_in_utf8() -> void:
	assert_eq(TextDecode.text(_b("E5 A4 AA 00 41")), "太A")


func test_text_drops_nul_in_cp932() -> void:
	assert_eq(TextDecode.text(_b("91 BE 00 8C DB")), "太鼓")


func test_cp932_trail_bounds() -> void:
	assert_eq(TextDecode.cp932(_b("81 80 81 FC")), "÷◯")


func test_cp932_lead_bounds() -> void:
	assert_eq(TextDecode.cp932(_b("9F 40 9F FC E0 40 E0 FC")), "檗滌漾珱")


func test_cp932_last_lead_undefined_pair() -> void:
	assert_eq(TextDecode.cp932(_b("FC FC 41")), FFFD + "A")


func test_lead_then_high_non_trail_rejudges() -> void:
	assert_eq(TextDecode.cp932(_b("82 FD 82 FF 41")), FFFD.repeat(4) + "A")


func test_bom_then_non_utf8_is_lossy_utf8() -> void:
	var t := TextDecode.text(_b("EF BB BF 83 65 83 58 83 67"))
	assert_false(t.contains("テ"))
	assert_true(t.contains("\uFFFD"))
	for c in ["e", "X", "g"]:
		assert_true(t.contains(c), c)


func test_bom_file_with_one_bad_byte_stays_utf8() -> void:
	var b := _b("EF BB BF") + "太鼓".to_utf8_buffer() + _b("FF") + "abc".to_utf8_buffer()
	var t := TextDecode.text(b)
	assert_true(t.begins_with("太鼓"))
	assert_true(t.ends_with("abc"))
	assert_true(t.contains("\uFFFD"))
	for cp in range(0xFF61, 0xFFA0):
		assert_false(t.contains(String.chr(cp)), "半形片假名 %X" % cp)


func test_utf16_le_bom_is_decoded() -> void:
	var raw := _b("FF FE 54 00 49 00 54 00 4C 00 45 00 3A 00 2A 59 13 9F 0A 00 42 00 50 00 4D 00 3A 00 31 00 32 00 30 00")
	assert_eq(TextDecode.text(raw), "TITLE:太鼓\nBPM:120")


func test_utf16_be_bom_is_decoded() -> void:
	var raw := _b("FE FF 00 54 00 49 00 54 00 4C 00 45 00 3A 59 2A 9F 13 00 0A 00 42 00 50 00 4D 00 3A 00 31 00 32 00 30")
	assert_eq(TextDecode.text(raw), "TITLE:太鼓\nBPM:120")


func test_utf16_odd_trailing_byte_dropped() -> void:
	assert_eq(TextDecode.text(_b("FF FE 41 00 42")), "A")


func _ascii(n: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	out.fill(0x41)
	return out


func test_sniff_flags_cp932_and_clean_utf8() -> void:
	assert_true(TextDecode._sniff_invalid(_b("83 65 83 58 83 67 8B C8")))
	assert_false(TextDecode._sniff_invalid("太鼓 abc".to_utf8_buffer()))
	assert_false(TextDecode._sniff_invalid(PackedByteArray()))
	assert_true(TextDecode._sniff_invalid(_b("41 82")), "輸入結尾截斷的 lead")
	assert_true(TextDecode._sniff_invalid(_b("C0 80")), "C0 不是合法 lead")
	assert_true(TextDecode._sniff_invalid(_b("E5 41 41")), "lead 後面不是 continuation")


func test_sniff_window_edges() -> void:
	var cut := _ascii(1023)
	cut.append_array(_b("E5 A4 AA 41"))   # E5 在視窗內、A4 在視窗外
	assert_false(TextDecode._sniff_invalid(cut), "被視窗截斷的序列不算壞")
	var inside := _ascii(1020)
	inside.append_array(_b("83 65"))
	assert_true(TextDecode._sniff_invalid(inside))


func test_cp932_is_rejected_before_native_check() -> void:
	var b := _b("83 65 83 58 83 67 8B C8")
	assert_true(TextDecode._sniff_invalid(b), "走預檢那條")
	var before := TextDecode.native_checks
	assert_false(TextDecode.is_utf8(b))
	assert_eq(TextDecode.native_checks, before, "非 UTF-8 不該碰引擎解碼")


func test_utf8_goes_through_native_check() -> void:
	var before := TextDecode.native_checks
	assert_true(TextDecode.is_utf8("太鼓 abc".to_utf8_buffer()))
	assert_eq(TextDecode.native_checks, before + 1)


func test_cp932_tail_beyond_sniff_window_still_falls_back() -> void:
	var b := _ascii(2000)
	b.append_array(_b("83 65"))
	assert_false(TextDecode._sniff_invalid(b), "預檢乾淨")
	assert_false(TextDecode.is_utf8(b))
	assert_eq(TextDecode.text(b), "A".repeat(2000) + "テ")
