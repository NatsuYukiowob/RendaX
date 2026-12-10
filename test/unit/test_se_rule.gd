extends GutTest

# 音符名稱列的規則（SeRule.kinds()）。
# 每條規則各釘一例。
# 期望值用測試自己的一份列號，不讀 SeRule 的常數。

## SENotes.png 的列（130×440 ＝ 11 列 × 40）
const DON := 0
const DO := 1
const KO := 2
const KA := 3
const KATSU := 4
const DON_BIG := 5
const KATSU_BIG := 6
const ROLL := 7
const BALLOON := 9
const KUSUDAMA := 10


## 一個小節一行；head 放在 #START 之前（例如 BALLOON:）
func _kinds(measures: String, bpm := 220.0, head := "") -> Array:
	var chart := TjaParser.parse("BPM:%s\nCOURSE:Oni\nLEVEL:9\n%s#START\n%s#END\n" % [bpm, head, measures])
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var pl := Playlist.new(chart.courses["oni"])
	return Array(SeRule.kinds(pl.notes))


func test_empty_chart() -> void:
	assert_eq(SeRule.kinds([] as Array[TjaChart.Note]).size(), 0)


func test_single_note_is_long() -> void:
	# 後面沒有音符 → 長形
	assert_eq(_kinds("1,\n"), [DON])
	assert_eq(_kinds("2,\n"), [KATSU])


func test_quarter_notes_are_long() -> void:
	# 下一顆隔 1 拍（16 分 ×4，> 3）→ 一律長形
	assert_eq(_kinds("1212,\n"), [DON, KATSU, DON, KATSU])


func test_even_eighths_short_until_last() -> void:
	# 均勻的 8 分：前後一樣密 → 短形，最後一顆長形
	assert_eq(_kinds("12121212,\n"), [DO, KA, DO, KA, DO, KA, DO, KATSU])


func test_doko_don_three_dons() -> void:
	# 前後都隔開的 16 分三連咚 → ドコドン
	assert_eq(_kinds("1110000000000000,\n"), [DO, KO, DON])


func test_doko_doko_don_five_dons() -> void:
	# 五連咚 → ドコドコドン
	assert_eq(_kinds("1111100000000000,\n"), [DO, KO, DO, KO, DON])


func test_sixteenth_run_ending_in_ka_has_no_ko() -> void:
	# 16 分連打裡夾了咔（或前面緊接咔）→ 不換コ（「ド ド カッ」、「カ ド ド ドン」）
	assert_eq(_kinds("1112000000000000,\n"), [DO, DO, DO, KATSU])
	assert_eq(_kinds("2111000000000000,\n"), [KA, DO, DO, DON])


func test_end_of_sixteenth_run_before_eighth_is_long() -> void:
	# 下一顆隔 8 分以上、前一顆隔 16 分 → 長形（「前 1/4 拍、後 1/2 拍」的咚）
	assert_eq(_kinds("1101000000000000,\n"), [DO, DON, DON])


func test_eighth_before_denser_group_is_long() -> void:
	# 下一顆隔 8 分、再下一顆更密（16 分）→ 長形；兩邊都是 8 分則短（「1/2、1/2、1/4」的咚）
	assert_eq(_kinds("1010110000000000,\n"), [DO, DON, DO, DON])


func test_eighth_before_triplets_is_long() -> void:
	# 下一顆隔 8 分、之後是 3 連（1/3 拍）→ 長形
	# 24 格一小節 ＝ 1 格 1/6 拍：0、3、6、8、10、12
	assert_eq(_kinds("100100202020200000000000,\n"), [DO, DON, KA, KA, KA, KATSU])


func test_dotted_eighth_after_long_gap_is_short() -> void:
	# 前隔 1 拍、後隔 3/4 拍、再後也 3/4 拍 → 短形；下一顆前後都 3/4 拍但之後變密 → 長形（カ カッ カ ドン）
	assert_eq(_kinds("1000200200201000,\n"), [DON, KA, KATSU, KA, DON])


func test_big_note_next_does_not_force_long() -> void:
	# 後一顆是大音符不影響長短（「カ ドン(大)」）
	assert_eq(_kinds("2020300200000000,\n"), [KA, KA, DON_BIG, KATSU])


## 一串咔（type 2，避開咚的ドコドン分支），位置以 16 分音符為單位。一小節切 96 格（1 格 ＝ 1/6 個 16 分），
## 3 連（4/3）、附點 16 分（1.5）都落在整格上
func _ka_at(pos16: Array) -> Array:
	var cells := PackedStringArray()
	cells.resize((int(round(float(pos16[-1]) * 6.0)) / 96 + 1) * 96)
	cells.fill("0")
	for p in pos16:
		cells[int(round(float(p) * 6.0))] = "2"
	var body := ""
	for m in cells.size() / 96:
		body += "".join(cells.slice(m * 96, m * 96 + 96)) + ",\n"
	return _kinds(body)


# ── 門檻兩側──
# 下面每條註明它擋掉哪個寫錯的門檻。b1／a1／g2 ＝ 這顆到前一顆／到下一顆／下一顆到下下一顆的距離（16 分音符數）。
# 標「釘住目前的選擇」的條目：期望值只是現行規則的選擇。


func test_rule2_long_when_next_gap_between_1_4_and_2() -> void:
	# 規則 2 的 a1 ≥ 1.4（擋「a1 ≥ 2」；釘住目前的選擇）
	# 16 分後隔附點 16 分（b1 1、a1 1.5）→ 長形
	assert_eq(_ka_at([0, 1, 2.5, 6.5]), [KA, KATSU, KATSU, KATSU])
	# 3 連的最後一顆後隔 1.67（b1 1.33、a1 1.67，兩個都落在候選門檻之間）→ 長形
	assert_eq(_ka_at([0, 4.0 / 3, 3, 7]), [KA, KATSU, KATSU, KATSU])


func test_rule2_long_after_triplet_run() -> void:
	# 規則 2 的 b1 ≤ 1.4（擋「b1 ≤ 1」）：3 連之後隔 8 分 → 長形。
	# b1 ＝ 1.33 這一側（3 連最後一顆；釘住目前的選擇）：後隔都是 8（2 拍），規則 1 已經給長形，定不出規則 2 的 b1 門檻。
	# 3 連中間那顆（b1 1.33、a1 1.33）是短形（擋「a1 ≥ 1.3」）
	assert_eq(_ka_at([0, 4.0 / 3, 8.0 / 3, 14.0 / 3, 20.0 / 3]), [KA, KA, KATSU, KA, KATSU])


func test_rule2_short_when_prev_gap_dotted_sixteenth() -> void:
	# 規則 2 的 b1 ≤ 1.4 另一側（擋「b1 ≤ 1.5」）：前隔附點 16 分、後面均勻 8 分 → 短形（釘住目前的選擇）。
	# b1 ＝ 2 的短形：均勻 8 分（test_even_eighths_short_until_last）
	assert_eq(_ka_at([0, 1.5, 3.5, 5.5]), [KA, KA, KA, KATSU])


func test_rule3_needs_eighth_gap() -> void:
	# 規則 3 的 a1 ≥ 2 下側（擋「a1 ≥ 1.5」）：前隔 8 分、後隔附點 16 分、再後 16 分 → 第二顆短形（釘住目前的選擇）。
	# 門檻在資料裡可以是 0–2 的任何值
	assert_eq(_ka_at([0, 2, 3.5, 4.5]), [KATSU, KA, KA, KATSU])


func test_rule3_applies_above_eighth_gap() -> void:
	# 規則 3 的 a1 ≥ 2 上側（擋「a1 == 2」）：前隔 8 分、後隔附點 8 分（3）、再後 16 分 → 長形。
	# 「2／3／1」的咚（SCROLL 1.0）都是ドン
	assert_eq(_ka_at([0, 2, 5, 6]), [KA, KATSU, KA, KATSU])


func test_rule3_next_pair_denser_than_dotted_sixteenth() -> void:
	# 規則 3 的「g2 < a1」（擋「g2 < 0.7 × a1」）：前後都 8 分、再後附點 16 分（g2/a1 ＝ 0.75）→ 長形（釘住目前的選擇）。
	assert_eq(_ka_at([0, 2, 4, 5.5]), [KA, KATSU, KA, KATSU])


func test_rule1_long_between_dotted_eighth_and_quarter() -> void:
	# 規則 1 的 a1 > 3（擋「a1 ≥ 4」）：後隔 3.5（介於附點 8 分與 4 分之間）→ 長形（釘住目前的選擇）。
	# a1 ＝ 3 那一側（短形，擋「a1 > 2」）：test_dotted_eighth_after_long_gap_is_short
	assert_eq(_ka_at([0, 2, 5.5, 9.5]), [KA, KATSU, KATSU, KATSU])


func test_fixed_rows_for_big_roll_balloon() -> void:
	assert_eq(_kinds("3400,\n"), [DON_BIG, KATSU_BIG])
	assert_eq(_kinds("5008,\n"), [ROLL])
	assert_eq(_kinds("6008,\n"), [ROLL], "大黃條也是「連打」")
	assert_eq(_kinds("7008,\n", 220.0, "BALLOON:5\n"), [BALLOON])
	assert_eq(_kinds("9008,\n", 220.0, "BALLOON:5\n"), [KUSUDAMA], "くすだま")


func test_roll_head_counts_as_neighbour() -> void:
	# 黃條頭也算一顆：咚後 1/2 拍接黃條、黃條後 1/2 拍再一顆 → 前一顆的「下一顆」是黃條頭
	# （「ド コ ドン 連打」）
	assert_eq(_kinds("1110500800000000,\n"), [DO, KO, DON, ROLL])


func test_scroll_does_not_matter() -> void:
	# 畫面距離不是依據：同樣的拍子在 #SCROLL 0.5 給一樣的字
	assert_eq(_kinds("#SCROLL 0.5\n1010110000000000,\n"), [DO, DON, DO, DON])
	assert_eq(_kinds("#SCROLL 2\n1110000000000000,\n"), [DO, KO, DON])


func test_counts_beats_not_seconds_above_120() -> void:
	# 用拍數算：BPM 140 與 220 同一個拍型給同樣的字
	assert_eq(_kinds("12121212,\n", 140.0), [DO, KA, DO, KA, DO, KA, DO, KATSU])
	assert_eq(_kinds("1000200200201000,\n", 140.0), [DON, KA, KATSU, KA, DON])


func test_bpm_change_inside_pattern() -> void:
	# 間隔用前一顆的 BPM 換成拍數：#BPMCHANGE 140 之後的 8 分仍是 8 分 → 第三顆還是短形
	# （用秒數算的話第三顆後隔 0.214 秒，超過 BPM 220 的 3 個 16 分（0.205 秒）→ 會變長形）
	assert_eq(_kinds("1010\n#BPMCHANGE 140\n101000000000,\n", 220.0), [DO, DO, DO, DON])


func test_slow_eighths_are_long() -> void:
	# BPM < 120 的 8 分，咚一律ドン、前後都 8 分的咔給カッ
	assert_eq(_kinds("12121212,\n", 100.0), [DON, KATSU, DON, KATSU, DON, KATSU, DON, KATSU])


func test_eighth_doko_don_slow_variant() -> void:
	# 前後隔開的 8 分三連咚 → ド コ ドン；BPM < 120 → ドン ドン ドン
	assert_eq(_kinds("2000101010002000,\n"), [KATSU, DO, KO, DON, KATSU])
	assert_eq(_kinds("2000101010002000,\n", 100.0), [KATSU, DON, DON, DON, KATSU])
