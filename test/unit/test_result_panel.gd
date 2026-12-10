extends GutTest

# ResultPanel：成績畫面左上的面板。期望值自己抄（不 import 被測檔的常數）。
# 貼圖用 FakeSkin（尺寸隨便給 8×8：格子尺寸是常數、貼圖只用來判斷「在不在」），字型用 ThemeDB.fallback_font 的複本。

const R := "Image/05.Result/"
const G := "Image/04.EnsoGame/Gauge/"
const FONT := "Font/Default.otf"
const ASSETS: Array[String] = [
	"Image/05.Result/Panel.png", "Image/05.Result/Header.png", "Image/05.Result/CourseSymbol.png",
	"Image/05.Result/Score_Number.png", "Image/05.Result/Judge_Number.png",
	"Image/05.Result/BestScore_Plate.png", "Image/05.Result/BestScore_Number.png",
	"Image/05.Result/BestScore_Effect.png", "Image/05.Result/BestScore_SlashEffect.png",
	"Image/05.Result/ScoreRank.png", "Image/05.Result/Crown.png", "Image/05.Result/Crown_Effect.png",
	"Image/04.EnsoGame/Gauge/Gauge_Base.png", "Image/04.EnsoGame/Gauge/Gauge_Light.png",
	"Image/04.EnsoGame/Gauge/Rainbow.png", "Image/04.EnsoGame/Gauge/Soul_Text.png",
	"Image/04.EnsoGame/Gauge/Soul_Anime.png", "Image/04.EnsoGame/Gauge/Gauge_Clear_Text.png",
]


func _skin(without := "", with_font := true) -> FakeSkin:
	var sizes := {}
	for a in ASSETS:
		if without == "" or not a.ends_with(without):
			sizes[a] = Vector2i(8, 8)
	var s := FakeSkin.new(sizes)
	if with_font:
		var f := FontFile.new()
		f.data = (ThemeDB.fallback_font as FontFile).data
		s.fonts[FONT] = f
	return s


## kind＝公開成績夾具（fail／fc／clear／auto）。over 給了就是合成輸入（以該局真實成績為底只覆寫 over 的欄位），不是遊玩紀錄
func _panel(kind: String, over := {}, skin: SkinLoader = null) -> ResultPanel:
	var d := ResultFixtures.data(kind) if over.is_empty() else ResultFixtures.synth(kind, over)
	var p := ResultPanel.new()
	p.setup(d, skin if skin != null else _skin())
	return p


func _with(items: Array[Dictionary], part: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("tex") and str(it["tex"]).contains(part):
			out.append(it)
	return out


func _plain(items: Array[Dictionary], part: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in _with(items, part):
		if not it.has("blend"):
			out.append(it)
	return out


func _added(items: Array[Dictionary], part: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in _with(items, part):
		if it.get("blend", "") == "add":
			out.append(it)
	return out


func _mid(it: Dictionary) -> Vector2:
	var r: Rect2 = it["dst"]
	return r.position + r.size / 2.0


func _alpha(it: Dictionary) -> float:
	return (it["mod"] as Color).a if it.has("mod") else 1.0


func _assert_rect(it: Dictionary, x: float, y: float, w: float, h: float, msg := "") -> void:
	var r: Rect2 = it["dst"]
	assert_almost_eq(r.position.x, x, 0.01, msg + " x")
	assert_almost_eq(r.position.y, y, 0.01, msg + " y")
	assert_almost_eq(r.size.x, w, 0.01, msg + " w")
	assert_almost_eq(r.size.y, h, 0.01, msg + " h")


## 清單的先後：貼圖取檔名、文字項目寫 text，連續重複的合成一個
func _order(items: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for it in items:
		var n := "text" if it.has("text") else str(it["tex"]).get_file()
		if it.get("blend", "") == "add":
			n += "+"
		if out.is_empty() or out[-1] != n:
			out.append(n)
	return out


# ---- digits_right ----

func test_digits_right() -> void:
	assert_eq(ResultPanel.digits_right(413572, 389, 46), PackedFloat32Array([159, 205, 251, 297, 343, 389]))
	assert_eq(ResultPanel.digits_right(1234567, 389, 46)[0], 113.0, "7 位首位 113＝389 − 6 × 46，與值無關")
	assert_eq(ResultPanel.digits_right(0, 840, 29.5), PackedFloat32Array([840]), "0 只有一格、不補零")
	assert_eq(ResultPanel.digits_right(1234, 840, 29.5), PackedFloat32Array([751.5, 781, 810.5, 840]))


# ---- f = 72、73：出現之前與那一幀 ----

func test_before_73_only_static_parts() -> void:
	var items := _panel("fc").draw_list(72)
	for part in ["Score_Number", "Judge_Number", "BestScore_", "ScoreRank", "Crown", "Gauge_Light", "Rainbow", "Soul_Anime"]:
		assert_eq(_with(items, part).size(), 0, part)
	assert_eq(_with(items, "Panel.png").size(), 1, "對照：面板在")
	assert_eq(_with(items, "Gauge_Base").size(), 2, "對照：魂槽的底（＋刻度）在")
	var soul := _with(items, "Soul_Text")
	assert_eq(soul.size(), 1, "魂字只有灰的一層")
	assert_eq((soul[0]["src"] as Rect2).position.y, 0.0, "灰列")
	assert_eq(_with(items, "Gauge_Clear_Text")[0]["src"], Rect2(0, 0, 90, 40), "クリア字 72 還是暗的（即使最後過關）")
	assert_eq(_with(_panel("fc").draw_list(-18), "Panel.png").size(), 1, "f＝−18 不出錯")


func test_at_73_score_judge_diff_appear_scaled() -> void:
	# clear 那局：良／可／不可／連打／最大連段五個值兩兩不同（逐行比對才分得出行與欄位對調）、分數 6 位；
	# 它沒有更新最佳，差額與牌的斷言要有東西可測；真實分數有重複數字，分不出位數對調 → 合成輸入：
	# best_shown＝true、任意 5 位差額、六位數字各不相同的任意分數
	var over := {"best_shown": true, "best_diff": 31415, "score": 407893}
	var rec := ResultFixtures.synth("clear", over).to_dict()
	assert_eq(str(int(rec["score"])).length(), 6, "前提：分數 6 位（下面寫死 6 格）")
	var seen := {}
	for ch in str(int(rec["score"])):
		seen[ch] = true
	assert_eq(seen.size(), 6, "前提：六位數字各不相同（位數對調才抓得到）")
	var vals_of := [int(rec["good"]), int(rec["ok"]), int(rec["bad"]), int(rec["roll_hits"]), int(rec["max_combo"])]
	assert_eq(vals_of.size(), 5)
	for a in 5:
		for b in range(a + 1, 5):
			assert_ne(vals_of[a], vals_of[b], "前提：判定數第 %d、%d 行的值不同" % [a, b])
	var items := _panel("clear", over).draw_list(73)
	var score := _with(items, "/Score_Number.png")
	assert_eq(score.size(), 12, "6 位 × 邊＋字")
	var xs := [159, 205, 251, 297, 343, 389]
	for k in 12:
		var i := k % 6
		var it := score[k]
		assert_almost_eq(_mid(it).x, xs[i] + 35.0, 0.01, "第 %d 筆中心 x" % k)
		assert_almost_eq(_mid(it).y, 321.5 + 42.5, 0.01, "中心 y")
		assert_almost_eq((it["dst"] as Rect2).size.x, 70 * 1.08, 0.01, "縮放 1.08")
		assert_almost_eq((it["dst"] as Rect2).size.y, 85 * 1.08, 0.01)
		assert_eq((it["src"] as Rect2).position.y, 0.0 if k < 6 else 85.0, "前 6 筆是邊（上列）、後 6 筆是字（下列）")
	# 分數的各位數字（上面合成的 score）
	var want := str(int(rec["score"]))
	for i in 6:
		assert_eq((score[6 + i]["src"] as Rect2).position.x, int(want[i]) * 70.0, "數字 %d" % i)
	var judge := _with(items, "Judge_Number")
	var judge_digits := ""  # 良、可、不可、連打、最大連段 依序接起來的各位數字
	for k in ["good", "ok", "bad", "roll_hits", "max_combo"]:
		judge_digits += str(int(rec[k]))
	assert_eq(judge.size(), judge_digits.length(), "良／可／不可／連打／最大連段的位數合計")
	var vals: Array[int] = []
	for it in judge:
		vals.append(roundi((it["src"] as Rect2).position.x / 39.0))
		assert_almost_eq((it["dst"] as Rect2).size.x, 39 * 1.25, 0.01, "判定數縮放 1.25")
		assert_almost_eq((it["dst"] as Rect2).size.y, 50 * 1.25, 0.01)
	var want_vals: Array[int] = []
	for ch in judge_digits:
		want_vals.append(int(ch))
	assert_eq(vals, want_vals)
	var rows: Array[float] = []
	for it in judge:
		if not rows.has(_mid(it).y):
			rows.append(_mid(it).y)
	assert_eq(rows, [311.0, 373.0, 435.0, 497.0, 559.0] as Array[float], "五行 y＝286／348／410／472／534 ＋ 半高 25")
	# 逐行：每一行（y 同上，每行間距 62＝判定數行距）只該是自己那個欄位的各位數字，由左到右
	var keys := ["good", "ok", "bad", "roll_hits", "max_combo"]
	for k in 5:
		var digits := ""
		for it in judge:
			if absf(_mid(it).y - rows[k]) < 0.01:
				digits += str(roundi((it["src"] as Rect2).position.x / 39.0))
		assert_eq(digits, str(int(rec[keys[k]])), "第 %d 行（y＝%s）＝%s" % [k, rows[k], keys[k]])
	assert_eq(_with(items, "BestScore_Number").size(), str(int(rec["best_diff"])).length(), "差額的位數")
	assert_eq(_with(items, "BestScore_Plate").size(), 0, "牌 74 才出現")


# ---- 縮放表 ----

func test_score_scale_table() -> void:
	var p := _panel("fc")
	var want := {73: 1.08, 74: 1.12, 75: 1.20, 76: 1.24, 77: 1.28, 80: 1.28, 81: 1.22, 82: 1.16, 83: 1.16, 84: 1.04,
			85: 0.96, 86: 0.92, 87: 0.90, 88: 0.92, 89: 0.94, 90: 0.96, 91: 1.00, 92: 1.00, 300: 1.00}
	for f: int in want:
		var it := _with(p.draw_list(f), "/Score_Number.png")[-1]
		assert_almost_eq((it["dst"] as Rect2).size.x / 70.0, want[f], 1e-4, "f=%d" % f)


func test_judge_scale_steps_down() -> void:
	var p := _panel("fc")
	var want := {73: 1.25, 74: 1.20, 75: 1.15, 76: 1.10, 77: 1.05, 78: 1.00, 79: 1.00, 300: 1.00}
	for f: int in want:
		var it := _with(p.draw_list(f), "Judge_Number")[-1]
		assert_almost_eq((it["dst"] as Rect2).size.x / 39.0, want[f], 1e-4, "f=%d" % f)


func test_integer_f_survives_float_noise() -> void:
	# set_frame() 來回會把 77 算成 76.99999999：不能掉一格
	var p := _panel("fc")
	assert_eq(p.draw_list(77.0 - 1e-9), p.draw_list(77.0))


# ---- f = 300 的最終畫面 ----

func test_final_positions() -> void:
	# 合成輸入（以 clear 那局為底）：要「銀王冠」（crown＝clear）同時有「更新最佳」牌與差額，真實夾具沒有這個組合；
	# 良＝恰 3 位、best_diff＝恰 5 位才測得到下面寫死的右緣座標（840、449）；數值是任意值
	var over := {"good": 123, "best_shown": true, "best_diff": 31415}
	var d := ResultFixtures.synth("clear", over)
	assert_eq(str(d.good).length(), 3, "前提：良 3 位")
	assert_eq(str(d.best_diff).length(), 5, "前提：差額 5 位")
	var items := _panel("clear", over).draw_list(300)
	var score := _with(items, "/Score_Number.png")
	_assert_rect(score[-1], 389, 321.5, 70, 85, "分數最後一位白字")
	assert_eq((score[-1]["src"] as Rect2).position.y, 85.0)
	var judge := _with(items, "Judge_Number")
	_assert_rect(judge[2], 840, 286, 39, 50, "良那一行最後一位")
	_assert_rect(judge[-1], 840, 534, 39, 50, "最大コンボ最後一位")
	var plate := _with(items, "BestScore_Plate")
	assert_eq(plate.size(), 1)
	assert_eq((plate[0]["dst"] as Rect2).position, Vector2(71, 272))
	assert_eq(_alpha(plate[0]), 1.0)
	var diff := _with(items, "BestScore_Number")
	var best_diff := str(d.best_diff)
	assert_eq(diff.size(), best_diff.length())
	_assert_rect(diff[0], 394, 286, 15, 18, "差額首位")
	_assert_rect(diff[4], 449, 286, 15, 18, "差額末位")
	assert_eq((diff[0]["src"] as Rect2).position.x, int(best_diff[0]) * 15.0, "首位數字在對應的欄（欄寬 15）")
	var badge := _with(items, "ScoreRank")
	assert_eq(badge.size(), 1)
	assert_eq(badge[0]["src"], Rect2((d.rank - 1) * 326, 0, 326, 276), "第 rank−1 欄第 0 列（欄寬 326＝RANK_CELL.x，下面 dst 也是 326）")
	assert_eq(badge[0]["dst"], Rect2(50, 372, 326, 276))
	var crown := _with(items, "/Crown.png")
	assert_eq(crown.size(), 1)
	assert_eq(crown[0]["src"], Rect2(0, 0, 170, 160), "銀王冠＝第 0 欄")
	assert_eq(crown[0]["dst"], Rect2(307, 433, 170, 160))
	var course := _with(items, "CourseSymbol")
	assert_eq(course[0]["src"], Rect2(3 * 272, 0, 272, 95), "おに＝第 3 格")
	assert_eq(course[0]["dst"], Rect2(31, 153, 272, 95))
	# Panel.png 的左半是 1P、右半是 2P：只畫左半。Header.png 整張（右半是頁首的白帶）
	assert_eq(_with(items, "Panel.png")[0]["dst"], Rect2(0, 0, 960, 1080))
	assert_eq(_with(items, "Panel.png")[0]["src"], Rect2(0, 0, 960, 1080))
	assert_eq(_with(items, "Header.png")[0]["dst"], Rect2(0, 0, 1920, 172))


func test_course_symbol_cells() -> void:
	var want := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 4}
	for c: String in want:
		var it := _with(_panel("clear", {"course": c}).draw_list(300), "CourseSymbol")
		assert_eq(it.size(), 1, c)
		assert_eq((it[0]["src"] as Rect2).position.x, want[c] * 272.0, c)
	assert_eq(_with(_panel("clear", {"course": "???"}).draw_list(300), "CourseSymbol").size(), 0, "不認得的難度不畫")


func test_digit_counts_right_aligned() -> void:
	# auto 夾具的分數是 7 位、可＝不可＝0（0 只有一格）；良、連打、最大連段合成成任意 3 位數（合成輸入，不是遊玩紀錄）
	var over := {"good": 321, "roll_hits": 105, "max_combo": 321}
	var d := ResultFixtures.synth("auto", over)
	assert_eq(str(d.score).length(), 7, "前提：auto 的分數 7 位")
	assert_eq([d.ok, d.bad], [0, 0], "前提：可、不可＝0")
	var items := _panel("auto", over).draw_list(300)
	var score := _with(items, "/Score_Number.png")
	assert_eq(score.size(), 14, "7 位 × 2")
	assert_eq((score[0]["dst"] as Rect2).position.x, 389.0 - 6 * 46.0, "首位＝右緣 389 − (位數 − 1) × 字寬 46（同 test_digits_right）")
	var judge := _with(items, "Judge_Number")
	assert_eq(judge.size(), 3 + 1 + 1 + 3 + 3, "良 3 位／可 0／不可 0／連打 3 位／最大連段 3 位：0 只有一格")
	var zero := judge[3]
	assert_eq((zero["src"] as Rect2).position.x, 0.0)
	assert_eq((zero["dst"] as Rect2).position.x, 840.0)
	var big := _panel("fc", {"score": 12345678, "best_diff": 123456}).draw_list(300)  # 合成：8 位分數、6 位差額（fc 有 best_shown）
	assert_eq(_with(big, "/Score_Number.png").size(), 16, "8 位")
	assert_eq((_with(big, "/Score_Number.png")[0]["dst"] as Rect2).position.x, 389.0 - 7 * 46.0)
	assert_eq(_with(big, "BestScore_Number").size(), 6)
	assert_almost_eq((_with(big, "BestScore_Number")[0]["dst"] as Rect2).position.x, 449.0 - 5 * 13.75, 0.01)


# ---- 魂槽 ----

func test_gauge_geometry_at_final() -> void:
	var items := _panel("fc").draw_list(300)
	var base := _with(items, "Gauge_Base")
	assert_eq(base.size(), 2, "底＋刻度")
	_assert_rect(base[0], 77, 208, 836.5, 58.8, "底（0.7 倍）")
	assert_eq(base[0]["src"], Rect2(0, 0, 1195, 84), "norma 80＝第 0 列")
	assert_eq(base[1]["src"], Rect2(0, 6 * 84, 1195, 84), "刻度列")
	assert_almost_eq(_alpha(base[1]), 0.28, 1e-6)
	var soul := _with(items, "Soul_Text")
	assert_eq(soul[-1]["src"], Rect2(0, 85, 85, 85), "滿魂白字")
	assert_eq(_mid(soul[-1]), Vector2(860, 240), "魂字中心")
	assert_almost_eq((soul[-1]["dst"] as Rect2).size.x, 59.5, 0.01, "0.7 倍")
	var fire := _with(items, "Soul_Anime")
	assert_eq(fire.size(), 1)
	assert_eq((fire[0]["dst"] as Rect2).position, Vector2(810, 132), "魂火格左上")
	assert_almost_eq((fire[0]["dst"] as Rect2).size.x, 212 * 0.7, 0.01)
	assert_eq(_with(items, "Gauge_Clear_Text")[0]["src"], Rect2(0, 40, 90, 40), "過了門檻＝亮的那列")


func test_gauge_cells_at_73() -> void:
	var items := _panel("fc").draw_list(73)
	var cells := _with(items, "Gauge_Light")
	assert_eq(cells.size(), FxGauge.GAUGE_CELLS, "一幀跳滿（魂槽總格數 50＝FxGauge.GAUGE_CELLS）")
	assert_eq(cells.size(), 50, "字面：魂槽 50 格，滿魂全亮（不靠常數）")
	_assert_rect(cells[0], 86.1, 239.5, 14.7, 23.1, "第 0 格")
	assert_eq(cells[0]["src"], Rect2(0, 33, 21, 33))
	_assert_rect(cells[39], 86.1 + 39 * 14.7, 239.5 - 23.1, 14.7, 46.2, "クリア段第一格用高格")
	# 字面錨點（不靠 FxGauge.GAUGE_CELLS）：魂槽 50 格，最後一格是第 49 格，x＝86.1＋49×14.7、同樣是高格
	_assert_rect(cells[49], 86.1 + 49 * 14.7, 239.5 - 23.1, 14.7, 46.2, "最後一格（第 49 格）")
	assert_eq(cells[39]["src"], Rect2(63, 0, 21, 66))
	assert_eq(cells[40]["src"], Rect2(84, 0, 21, 66))
	assert_eq(_with(items, "Rainbow").size(), 0, "彩虹 74 起")
	assert_eq(_with(items, "Soul_Text")[-1]["src"], Rect2(0, 85, 85, 85), "魂字 73 起白")


func test_rainbow_fade_in_table() -> void:
	var p := _panel("fc")
	var want := {74: 0.15, 75: 0.35, 76: 0.46, 77: 0.61, 78: 0.68, 79: 0.77, 80: 0.82, 81: 0.85, 82: 0.89, 83: 0.89, 84: 0.95, 85: 0.97}
	for f: int in want:
		var rb := _with(p.draw_list(f), "Rainbow")
		assert_eq(rb.size(), 2, "f=%d 相鄰兩格交叉淡變" % f)
		# 疊完的總不透明度 ＝ 1 − (1−a0)(1−a1) ＝ 表值
		var total := 1.0 - (1.0 - _alpha(rb[0])) * (1.0 - _alpha(rb[1]))
		assert_almost_eq(total, want[f], 1e-4, "f=%d" % f)
		assert_gt(_with(p.draw_list(f), "Gauge_Light").size(), 0, "沒滿之前底下的格子還在")
	var done := p.draw_list(90)
	assert_eq(_with(done, "Rainbow").size(), 2)
	assert_eq(_alpha(_with(done, "Rainbow")[0]), 1.0)
	assert_eq(_with(done, "Gauge_Light").size(), 0, "不透明後不再畫格子")


func test_rainbow_crossfade_phase_cells_and_per_layer_alpha() -> void:
	# 總 alpha 之外要驗：每格 5.1 幀（0.085 秒）換一格，兩層各自的格號與 alpha（先 i 再 i+1；i+1 的 alpha＝a·fr，i 的補成疊完剛好 a）。
	# 期望值自己從 g 推，不用被測檔的常數；表值 a（74 起）：80→0.82、100 起 1.0
	var p := _panel("fc")
	var cases := {74: 0.15, 80: 0.82, 83: 0.89, 90: 1.0, 100: 1.0, 130: 1.0, 150: 1.0}  # 150：i＝7 → i+1 繞回第 0 格
	for g: int in cases:
		var a: float = cases[g]
		var ph := (g - 73) / 60.0 / 0.085
		var i := floori(ph) % 8
		var fr := ph - floorf(ph)
		var rb := _with(p.draw_list(g), "Rainbow")
		assert_eq(rb.size(), 2, "g=%d" % g)
		if rb.size() != 2:
			continue
		var cells := rb.map(func(it: Dictionary) -> int: return roundi((it["src"] as Rect2).position.y / 77.0) % 8)
		assert_eq(cells, [i, (i + 1) % 8], "g=%d 第 i 格與第 i+1 格（i＝%d）" % [g, i])
		var a0 := 1.0 if a >= 1.0 else a * (1.0 - fr) / (1.0 - a * fr)
		assert_almost_eq(_alpha(rb[0]), a0, 1e-4, "g=%d 第 i 層 alpha" % g)
		assert_almost_eq(_alpha(rb[1]), a * fr, 1e-4, "g=%d 第 i+1 層 alpha（fr＝%.3f）" % [g, fr])


func test_rainbow_cells_follow_norma_group() -> void:
	# 彩虹 1848 高＝24 格 × 77，norma 80 的那組是第 0–7 格
	var rb := _with(_panel("fc").draw_list(90), "Rainbow")
	for it in rb:
		var row := roundi((it["src"] as Rect2).position.y / 77.0)
		assert_true(row >= 0 and row < 8, "row %d" % row)
		assert_eq((it["src"] as Rect2).size, Vector2(1056, 77))
	assert_almost_eq((rb[0]["dst"] as Rect2).position.x, 77 + 7 * 0.7, 0.01, "彩虹左上＝(732,210) 的 0.7 倍")
	assert_almost_eq((rb[0]["dst"] as Rect2).position.y, 208 + 6 * 0.7, 0.01)


func test_soul_fire_cell_every_3_frames() -> void:
	var p := _panel("fc")
	var want := {73: 7, 74: 7, 75: 0, 77: 0, 78: 1, 80: 1, 81: 2, 96: 7, 98: 7, 99: 0, 300: 3}
	for f: int in want:
		var fire := _with(p.draw_list(f), "Soul_Anime")
		assert_eq(fire.size(), 1, "f=%d" % f)
		assert_eq((fire[0]["src"] as Rect2).position.x, want[f] * 212.0, "f=%d 魂火格" % f)


func test_fail_gauge() -> void:
	var items := _panel("fail").draw_list(300)
	var gauge := ResultFixtures.data("fail").gauge
	assert_lt(gauge, ResultFixtures.data("fail").norma, "前提：沒過門檻")
	assert_eq(_with(items, "Gauge_Light").size(), FxGauge.lit_cells(gauge), "亮的格數同演奏畫面的算法")
	assert_eq(_with(items, "Gauge_Light").size(), floori(gauge / 2.0), "每格 2%（同下面 floor(85/2)＝42 那條）")
	assert_eq(_with(items, "Rainbow").size(), 0, "失敗沒有彩虹")
	assert_eq(_with(items, "Soul_Anime").size(), 0, "沒有魂火")
	var soul := _with(items, "Soul_Text")
	assert_eq(soul.size(), 1, "只有灰魂，沒有白魂")
	assert_eq((soul[0]["src"] as Rect2).position.y, 0.0)
	assert_eq(_with(items, "Gauge_Clear_Text")[0]["src"], Rect2(0, 0, 90, 40), "沒過門檻＝暗的那列")


func test_cleared_but_not_full_gauge() -> void:
	# 魂槽 85、過關線 80：過關未滿。亮 floor(85/2)＝42 格；灰魂（白魂與魂火只在滿魂）、クリア字亮、沒有彩虹與魂火
	for f in [73.0, 90.0, 300.0]:
		var items := _panel("clear", {"gauge": 85.0, "norma": 80.0}).draw_list(f)
		assert_eq(_with(items, "Gauge_Light").size(), 42, "f=%d 亮格" % f)
		assert_eq(_with(items, "Rainbow").size(), 0, "沒滿魂沒有彩虹")
		assert_eq(_with(items, "Soul_Anime").size(), 0, "沒滿魂沒有魂火")
		var soul := _with(items, "Soul_Text")
		assert_eq(soul.size(), 1)
		assert_eq((soul[0]["src"] as Rect2).position.y, 0.0, "過關未滿＝灰魂")
		assert_eq(_with(items, "Gauge_Clear_Text")[0]["src"], Rect2(0, 40, 90, 40), "過了線＝クリア字亮")
	assert_eq(_with(_panel("clear", {"gauge": 85.0}).draw_list(72), "Gauge_Clear_Text")[0]["src"], Rect2(0, 0, 90, 40), "72 還沒亮")
	# 沒過線（79）：クリア字暗
	assert_eq(_with(_panel("clear", {"gauge": 79.0, "norma": 80.0}).draw_list(300), "Gauge_Clear_Text")[0]["src"], Rect2(0, 0, 90, 40))
	assert_eq(_with(_panel("clear", {"gauge": 79.0, "norma": 80.0}).draw_list(300), "Gauge_Light").size(), 39)


func test_gauge_rows_follow_norma() -> void:
	# 過關線 70／60（魂槽取剛過線的值）：底圖第 1／2 列、刻度第 7／8 列、クリア分界格 34／29（round(norma/2)−1）、亮格 35／30
	var want := {70.0: [1, 7, 34, 35], 60.0: [2, 8, 29, 30]}
	for norma: float in want:
		var w: Array = want[norma]
		var items := _panel("clear", {"gauge": norma, "norma": norma}).draw_list(300)
		var base := _with(items, "Gauge_Base")
		assert_eq((base[0]["src"] as Rect2).position.y, w[0] * 84.0, "norma %d 底圖列" % norma)
		assert_eq((base[1]["src"] as Rect2).position.y, w[1] * 84.0, "norma %d 刻度列" % norma)
		var cells := _with(items, "Gauge_Light")
		assert_eq(cells.size(), w[3], "norma %d 亮格" % norma)
		var c: int = w[2]
		assert_eq(cells[c - 1]["src"], Rect2(0, 33, 21, 33), "分界格之前是紅短格")
		assert_eq(cells[c]["src"], Rect2(63, 0, 21, 66), "分界格是クリア段第一格")
		assert_eq(_with(items, "Gauge_Clear_Text")[0]["src"], Rect2(0, 40, 90, 40), "剛過線＝亮")
		# 滿魂：彩虹取 norma 對應的那一組（70＝第 8–15 格、60＝第 16–23 格）
		var rb := _with(_panel("clear", {"gauge": 100.0, "norma": norma}).draw_list(90), "Rainbow")
		for it in rb:
			var row := roundi((it["src"] as Rect2).position.y / 77.0)
			assert_true(row >= w[0] * 8 and row < w[0] * 8 + 8, "norma %d 彩虹第 %d 格" % [norma, row])


# ---- 最佳牌 ----

func test_plate_alpha_and_offset_tables() -> void:
	var p := _panel("fc")
	assert_eq(_with(p.draw_list(73), "BestScore_Plate").size(), 0)
	var a := {74: 0.25, 75: 0.65, 76: 0.80, 77: 0.95, 78: 1.0, 81: 1.0, 82: 1.0, 300: 1.0}
	var dy := {74: -10, 75: -12, 76: -16, 77: -20, 78: -20, 79: -20, 80: -16, 81: -12, 82: -5, 83: -5, 84: 0, 85: 1, 86: 1, 87: 0, 300: 0}
	for f: int in a:
		var it := _with(p.draw_list(f), "BestScore_Plate")[0]
		assert_almost_eq(_alpha(it), a[f], 1e-4, "f=%d alpha" % f)
	for f: int in dy:
		var it := _with(p.draw_list(f), "BestScore_Plate")[0]
		assert_almost_eq((it["dst"] as Rect2).position.y, 272.0 + dy[f], 1e-4, "f=%d 位移" % f)
		assert_eq((it["dst"] as Rect2).position.x, 71.0)
		assert_eq((it["dst"] as Rect2).size, Vector2(437, 54), "不縮放")


func test_plate_text_fades_in_86_to_89() -> void:
	var p := _panel("fc")
	var text := func(f: float) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for it in p.draw_list(f):
			if it.has("text"):
				out.append(it)
		return out
	assert_eq(text.call(85.0).size(), 0, "85 還沒有")
	assert_eq(text.call(87.0).size(), 1)
	assert_eq(text.call(87.0)[0]["text"], "ベストスコア更新!")
	assert_almost_eq((text.call(87.0)[0]["color"] as Color).a, 0.5, 1e-4, "線性淡入")
	assert_almost_eq((text.call(89.0)[0]["color"] as Color).a, 1.0, 1e-4)
	assert_almost_eq((text.call(300.0)[0]["color"] as Color).a, 1.0, 1e-4)
	assert_eq(text.call(300.0)[0]["outline_color"], Color.BLACK)
	assert_gt(int(text.call(300.0)[0]["outline"]), 0, "黑邊")
	var none := _panel("fc", {}, _skin("", false))
	assert_eq(none.draw_list(300).filter(func(it: Dictionary) -> bool: return it.has("text")).size(), 0, "沒有字型：不畫字、其餘照畫")
	assert_gt(_with(none.draw_list(300), "BestScore_Plate").size(), 0)


func test_plate_text_size_position_outline_and_font_are_pinned() -> void:
	# 牌上字：Default.otf、palt、字級 22、spacing +1、描邊 16，左端＝牌左上 (71,272)＋(53,32)＝(124,304)，跟著牌的位移走
	var p := _panel("fc")
	var at := func(f: float) -> Dictionary:
		return p.draw_list(f).filter(func(it: Dictionary) -> bool: return it.has("text"))[0]
	var t: Dictionary = at.call(300.0)
	assert_eq(t["size"], 22)
	assert_eq(t["outline"], 16)
	assert_eq(t["pos"], Vector2(124, 304))
	var font := t["font"] as FontVariation
	assert_eq(font.spacing_glyph, 1)
	assert_eq(font.opentype_features, {"palt": 1})
	assert_eq(at.call(86.0)["pos"], Vector2(124, 305), "f=86 牌下移 1（dy 表），字跟著（字從 86 才開始出現）")


func test_diff_without_best_shown_draws_nothing() -> void:
	# 第一次玩（best_shown＝false）：即使 best_diff≠0 也不畫牌、黃閃、掃光、牌上的字與差額（2026-11-20）
	var p := _panel("fc", {"best_shown": false, "best_diff": 5000})
	for f in [73.0, 80.0, 92.0, 110.0, 300.0]:
		var items := p.draw_list(f)
		assert_eq(_with(items, "BestScore_").size(), 0, "f=%d" % f)
		assert_eq(items.filter(func(it: Dictionary) -> bool: return it.has("text")).size(), 0, "沒有牌上的字")
	assert_gt(_with(_panel("fc", {"best_shown": true, "best_diff": 5000}).draw_list(300), "BestScore_Number").size(), 0, "對照：顯示時有差額")


func test_yellow_flash() -> void:
	var p := _panel("fc")
	assert_eq(_with(p.draw_list(91), "BestScore_Effect").size(), 0)
	var want := {92: 0.57, 93: 0.53, 94: 0.50, 95: 0.43, 96: 0.38, 97: 0.31, 98: 0.21, 99: 0.17, 100: 0.06}
	for f: int in want:
		var it := _with(p.draw_list(f), "BestScore_Effect")
		assert_eq(it.size(), 1, "f=%d" % f)
		assert_almost_eq(_alpha(it[0]), want[f], 1e-4, "f=%d" % f)
		assert_eq(_mid(it[0]), Vector2(289.5, 299), "中心＝牌中心")
	assert_eq(_with(p.draw_list(101), "BestScore_Effect").size(), 0, "101 沒有")


func test_slash_sweep() -> void:
	var p := _panel("fc")
	assert_eq(_with(p.draw_list(101), "SlashEffect").size(), 0)
	var it := _with(p.draw_list(110), "SlashEffect")
	assert_eq(it.size(), 1)
	assert_almost_eq((it[0]["dst"] as Rect2).position.x, 71.0 + 148.0, 1e-4)
	assert_almost_eq(_alpha(it[0]), 0.73, 1e-4)
	assert_eq((it[0]["dst"] as Rect2).size, Vector2(185, 56))
	assert_almost_eq((_with(p.draw_list(102), "SlashEffect")[0]["dst"] as Rect2).position.x, 71.0 - 56.0, 1e-4)
	assert_almost_eq(_alpha(_with(p.draw_list(102), "SlashEffect")[0]), 0.57, 1e-4)
	assert_almost_eq((_with(p.draw_list(119), "SlashEffect")[0]["dst"] as Rect2).position.x, 71.0 + 364.0, 1e-4)
	assert_almost_eq(_alpha(_with(p.draw_list(119), "SlashEffect")[0]), 0.10, 1e-4)
	assert_eq(_with(p.draw_list(120), "SlashEffect").size(), 0, "120 沒有掃光")


func test_fail_and_dfc_have_no_plate_or_effects() -> void:
	for fx in ["fail", "auto"]:  # auto＝全良（crown perfect）那一局，沒有更新最佳
		var p := _panel(fx)
		for f in [73, 80, 92, 110, 300]:
			assert_eq(_with(p.draw_list(f), "BestScore_").size(), 0, "%s f=%d" % [fx, f])
	assert_gt(_with(_panel("fc").draw_list(300), "BestScore_Plate").size(), 0, "對照：fc 有牌")


# ---- 徽章 ----

func _badge(items: Array[Dictionary]) -> Dictionary:
	var b := _plain(items, "ScoreRank")
	return b[-1] if not b.is_empty() else {}


func test_badge_curve() -> void:
	var p := _panel("fc")
	assert_true(_badge(p.draw_list(117)).is_empty(), "117 還沒有")
	var at127 := _badge(p.draw_list(127))
	assert_almost_eq((at127["dst"] as Rect2).size.x / 326.0, 0.8, 1e-4, "127 欠衝 0.8")
	assert_almost_eq(_mid(at127).x, 213.0, 1e-3)
	assert_almost_eq(_mid(at127).y, 510.0, 1e-3)
	var at124 := _badge(p.draw_list(124))
	assert_almost_eq((at124["dst"] as Rect2).size.x / 326.0, 1.81, 1e-4)
	assert_almost_eq(_mid(at124).x, 213.0 + 93.0 * 1.01, 1e-3, "中心＝C0＋93·(s−0.8)")
	assert_almost_eq(_mid(at124).y, 510.0 + 93.0 * 1.01, 1e-3)
	assert_almost_eq(_alpha(at124), 0.53, 1e-4, "每份的 alpha（4 份疊起來）")
	var a := {118: 0.01, 119: 0.04, 120: 0.10, 121: 0.18, 122: 0.28, 123: 0.38, 125: 0.69, 126: 0.83}
	for f: int in a:
		assert_almost_eq(_alpha(_badge(p.draw_list(f))), a[f], 1e-4, "f=%d alpha" % f)
	assert_almost_eq((_badge(p.draw_list(132))["dst"] as Rect2).size.x / 326.0, 1.0, 1e-4, "132 定住")
	assert_almost_eq((_badge(p.draw_list(129))["dst"] as Rect2).size.x / 326.0, 0.90, 1e-4)
	var s := {119: 2.85, 120: 2.74, 121: 2.55, 122: 2.34, 123: 2.13, 125: 1.41, 127: 0.8, 128: 0.85, 130: 0.95}
	for f: int in s:
		var b := _badge(p.draw_list(f))
		assert_almost_eq((b["dst"] as Rect2).size.x / 326.0, s[f], 1e-4, "f=%d" % f)
		var off := 93.0 * (maxf(s[f], 0.8) - 0.8) if f <= 127 else 0.0
		assert_almost_eq(_mid(b).x, 213.0 + off, 1e-3, "f=%d 中心" % f)
	assert_almost_eq(_alpha(_badge(p.draw_list(128))), 1.0, 1e-4, "127 起不透明")


func test_badge_split() -> void:
	# 彈出段（118–126）是同一個縮放的 4 份，中心 C0 ± 93·(s − 0.8)（兩軸），每份 alpha 相同；左上、右上、左下、右下的順序
	var p := _panel("fc")
	var at124 := _plain(p.draw_list(124), "ScoreRank")
	assert_eq(at124.size(), 4, "4 份")
	var e := 93.0 * (1.81 - 0.8)
	var want := [Vector2(213 - e, 510 - e), Vector2(213 + e, 510 - e), Vector2(213 - e, 510 + e), Vector2(213 + e, 510 + e)]
	for i in 4:
		assert_almost_eq(_mid(at124[i]).x, want[i].x, 1e-3, "第 %d 份 x" % i)
		assert_almost_eq(_mid(at124[i]).y, want[i].y, 1e-3, "第 %d 份 y" % i)
		assert_almost_eq((at124[i]["dst"] as Rect2).size.x / 326.0, 1.81, 1e-4, "同一個縮放")
		assert_almost_eq(_alpha(at124[i]), 0.53, 1e-4, "同一個 alpha")
	assert_eq(_plain(p.draw_list(118), "ScoreRank").size(), 4, "118 起就是 4 份")
	assert_eq(_plain(p.draw_list(126), "ScoreRank").size(), 4)
	assert_almost_eq(_mid(_plain(p.draw_list(122), "ScoreRank")[0]).x, 213.0 - 93.0 * (2.34 - 0.8), 1e-3, "122 左上那份")
	assert_eq(_plain(p.draw_list(127), "ScoreRank").size(), 1, "127 起只有 1 份")
	assert_eq(_plain(p.draw_list(300), "ScoreRank").size(), 1)


func test_badge_pop_four_copies_share_scale_and_alpha_every_frame() -> void:
	# 彈出段每一幀的 4 份：同一個縮放、同一個 alpha（表值），中心對稱於 C0（原本只在 f124 驗全部 4 份，其他幀只驗最後那份）
	var p := _panel("fc")
	var want := {118: 0.01, 119: 0.04, 120: 0.10, 121: 0.18, 122: 0.28, 123: 0.38, 124: 0.53, 125: 0.69, 126: 0.83}
	for f: int in want:
		var four := _plain(p.draw_list(f), "ScoreRank")
		assert_eq(four.size(), 4, "f=%d 4 份" % f)
		if four.size() != 4:
			continue
		var sx := (four[0]["dst"] as Rect2).size.x
		var mean := Vector2.ZERO
		for it in four:
			assert_almost_eq(_alpha(it), want[f], 1e-4, "f=%d alpha" % f)
			assert_almost_eq((it["dst"] as Rect2).size.x, sx, 1e-4, "f=%d 同一個縮放" % f)
			assert_eq((it["src"] as Rect2), (four[0]["src"] as Rect2), "f=%d 同一格素材" % f)
			mean += _mid(it) / 4.0
		assert_almost_eq(mean.x, 213.0, 1e-3, "f=%d 4 份的中心平均＝C0 x" % f)
		assert_almost_eq(mean.y, 510.0, 1e-3, "f=%d 4 份的中心平均＝C0 y" % f)


func test_badge_halo() -> void:
	var p := _panel("fc")
	assert_eq(_added(p.draw_list(126), "ScoreRank").size(), 0)
	var h127 := _added(p.draw_list(127), "ScoreRank")
	assert_eq(h127.size(), 1)
	assert_almost_eq((h127[0]["dst"] as Rect2).size.x / 326.0, 0.8 + 0.2, 1e-4, "s＋0.2")
	assert_almost_eq(_alpha(h127[0]), 0.2, 1e-4)
	assert_almost_eq(_mid(h127[0]).x, 213.0, 1e-3)
	var h140 := _added(p.draw_list(140), "ScoreRank")[0]
	assert_almost_eq((h140["dst"] as Rect2).size.x / 326.0, 1.0 + 0.45, 1e-4, "s＋0.45")
	assert_almost_eq(_alpha(h140), 0.2, 1e-4)
	var h145 := _added(p.draw_list(145), "ScoreRank")[0]
	assert_almost_eq(_alpha(h145), 0.1, 1e-4, "141–150 線性淡到 0")
	# 白暈的邊界：141 是淡出第一格（0.2×(1−1/10)）、149 是最後一格（0.2×(1−9/10)）、s 在 140 之後停在 s＋0.45
	var h141 := _added(p.draw_list(141), "ScoreRank")
	assert_eq(h141.size(), 1)
	assert_almost_eq(_alpha(h141[0]), 0.18, 1e-4, "141")
	assert_almost_eq((h141[0]["dst"] as Rect2).size.x / 326.0, 1.0 + 0.45, 1e-4)
	var h149 := _added(p.draw_list(149), "ScoreRank")
	assert_eq(h149.size(), 1, "149 還有")
	assert_almost_eq(_alpha(h149[0]), 0.02, 1e-4, "149")
	assert_eq(_added(p.draw_list(150), "ScoreRank").size(), 0)
	assert_eq(_added(p.draw_list(300), "ScoreRank").size(), 0)


func test_rank_zero_has_no_badge_effects() -> void:
	var p := _panel("fc", {"rank": 0})
	for f in [118, 124, 127, 135, 150, 300]:
		assert_eq(_with(p.draw_list(f), "ScoreRank").size(), 0, "f=%d 沒有徽章、殘影、白暈" % f)
	assert_eq(_added(p.draw_list(150), "Crown_Effect").size(), 0, "沒有徽章後的射線")
	assert_gt(_plain(p.draw_list(300), "/Crown.png").size(), 0, "對照：王冠不受影響")
	assert_gt(_added(_panel("fc").draw_list(150), "Crown_Effect").size(), 0, "對照：有段位就有射線")


# ---- 王冠與射線 ----

func test_crown_curve() -> void:
	var p := _panel("fc")
	assert_eq(_with(p.draw_list(134), "/Crown.png").size(), 0)
	var s := {135: 3.0, 136: 2.9, 140: 2.25, 144: 1.2, 145: 0.83, 146: 0.85, 148: 0.90, 150: 0.95, 151: 1.0, 300: 1.0}
	for f: int in s:
		var c := _with(p.draw_list(f), "/Crown.png")
		assert_eq(c.size(), 1, "f=%d" % f)
		assert_almost_eq((c[0]["dst"] as Rect2).size.x / 170.0, s[f], 1e-4, "f=%d 縮放" % f)
		assert_almost_eq(_mid(c[0]).x, 392.0, 1e-3, "中心固定")
		assert_almost_eq(_mid(c[0]).y, 513.0, 1e-3)
	assert_almost_eq(_alpha(_with(p.draw_list(140), "/Crown.png")[0]), 0.36, 1e-4)
	assert_almost_eq(_alpha(_with(p.draw_list(151), "/Crown.png")[0]), 1.0, 1e-4)


func test_crown_columns_per_result() -> void:
	assert_eq(_with(_panel("fc").draw_list(300), "/Crown.png")[0]["src"], Rect2(170, 0, 170, 160), "全連＝金")
	assert_eq(_with(_panel("auto").draw_list(300), "/Crown.png")[0]["src"], Rect2(340, 0, 170, 160), "全良＝彩虹（auto 夾具 crown＝perfect）")
	assert_eq(_with(_panel("fail").draw_list(300), "/Crown.png").size(), 0, "失敗沒有王冠")
	assert_eq(_with(_panel("fail").draw_list(150), "/Crown.png").size(), 0)
	# 徽章欄＝(rank − 1) × 326（RANK_CELL.x）；rank 來自各夾具檔
	for kind in ["auto", "fc", "fail"]:
		var rank := ResultFixtures.data(kind).rank
		assert_gt(rank, 0, "前提：%s 有段位" % kind)
		assert_eq(_badge(_panel(kind).draw_list(300))["src"], Rect2((rank - 1) * 326, 0, 326, 276), "%s 徽章第 %d 欄" % [kind, rank - 1])
	# 中間段位：合成輸入（以 fc 為底只改 rank）；欄＝(rank − 1) × 326（RANK_CELL.x），rank 1 那腿（欄 0）分不出乘了 0，所以掃 2–5
	for r in range(2, 6):
		assert_eq(_badge(_panel("fc", {"rank": r}).draw_list(300))["src"], Rect2((r - 1) * 326, 0, 326, 276), "rank %d 徽章第 %d 欄" % [r, r - 1])
	# 最高段位（rank 7）的欄：夾具裡沒有，合成輸入（以 auto 為底只改 rank）
	assert_eq(_badge(_panel("auto", {"rank": 7}).draw_list(300))["src"], Rect2(6 * 326, 0, 326, 276), "rank 7 徽章第 6 欄")


func test_rays() -> void:
	var p := _panel("fc")
	# 徽章後（143–169）：中心 (213,510)、s 1.15、強度放 mod.a；兩點之間線性內插
	assert_eq(_added(p.draw_list(142), "Crown_Effect").size(), 0)
	var b := {144: 0.17, 148: 0.25, 150: 0.28, 152: 0.29, 156: 0.19, 157: 0.215, 168: 0.07}
	for f: int in b:
		var ray := _added(p.draw_list(f), "Crown_Effect")
		var mine := ray.filter(func(it: Dictionary) -> bool: return absf(_mid(it).x - 213.0) < 1.0)
		assert_eq(mine.size(), 1, "f=%d 徽章射線" % f)
		assert_almost_eq(_alpha(mine[0]), b[f], 1e-4, "f=%d 強度" % f)
		assert_almost_eq((mine[0]["dst"] as Rect2).size.x, 300 * 1.15, 1e-3, "s＝1.15")
		assert_almost_eq(_mid(mine[0]).y, 510.0, 1e-3)
	var at170 := _added(p.draw_list(170), "Crown_Effect")
	assert_eq(at170.size(), 1, "170 只剩王冠那次（徽章那次 170 收到 0）")
	assert_almost_eq(_mid(at170[0]).x, 392.0, 1e-3)
	# 王冠後（166–193）：中心 (392,513)、s 0.7→1.5（+0.8/24 每幀）
	var c := {166: 0.11, 172: 0.19, 178: 0.18, 188: 0.12, 190: 0.09, 192: 0.04}
	for f: int in c:
		var ray := _added(p.draw_list(f), "Crown_Effect").filter(func(it: Dictionary) -> bool: return absf(_mid(it).x - 392.0) < 1.0)
		assert_eq(ray.size(), 1, "f=%d 王冠射線" % f)
		assert_almost_eq(_alpha(ray[0]), c[f], 1e-4, "f=%d 強度" % f)
		assert_almost_eq((ray[0]["dst"] as Rect2).size.x, 300 * (0.7 + 0.8 / 24.0 * (f - 166)) if f <= 190 else 300 * 1.5, 1e-2, "f=%d 縮放" % f)
		assert_almost_eq(_mid(ray[0]).y, 513.0, 1e-3)
	assert_eq(_added(p.draw_list(194), "Crown_Effect").size(), 0, "194 沒有")
	assert_eq(_added(p.draw_list(300), "Crown_Effect").size(), 0)
	assert_eq(_added(_panel("fail").draw_list(180), "Crown_Effect").size(), 0, "失敗沒有王冠的射線")
	assert_eq(_added(_panel("fail").draw_list(150), "Crown_Effect").size(), 1, "失敗仍有徽章後的射線")


# ---- 閃光列 ----

func test_flash_rows() -> void:
	var p := _panel("fc")
	var want := {209: 0, 212: 1, 215: 1, 216: 2, 217: 2, 223: 3, 227: 3, 228: 0, 229: 0, 300: 0, 389: 0, 390: 1, 391: 1, 396: 2, 402: 3, 408: 0, 570: 1}
	for f: int in want:
		var items := p.draw_list(f)
		assert_eq((_badge(items)["src"] as Rect2).position.y, want[f] * 276.0, "徽章 f=%d" % f)
		assert_eq((_with(items, "/Crown.png")[0]["src"] as Rect2).position.y, want[f] * 160.0, "王冠 f=%d" % f)
	assert_eq((_badge(_panel("fail").draw_list(212))["src"] as Rect2).position.y, 276.0, "四種結果同一套")


# ---- 層序、純函式、缺素材 ----

func test_layer_order_final() -> void:
	var order := _order(_panel("fc").draw_list(300))
	assert_eq(order, ["Panel.png", "Header.png", "CourseSymbol.png", "Gauge_Base.png", "Rainbow.png",
			"Gauge_Base.png", "Soul_Anime.png", "Soul_Text.png", "Gauge_Clear_Text.png", "BestScore_Plate.png", "text",
			"BestScore_Number.png", "Score_Number.png", "Judge_Number.png", "ScoreRank.png", "Crown.png"])


func test_layer_order_during_animations() -> void:
	var p := _panel("fc")
	var tail := func(f: float, from: String) -> Array[String]:
		var o := _order(p.draw_list(f))
		return o.slice(o.find(from))
	assert_eq(tail.call(92.0, "BestScore_Plate.png"), ["BestScore_Plate.png", "BestScore_Effect.png", "text", "BestScore_Number.png",
			"Score_Number.png", "Judge_Number.png"], "牌 → 黃閃 → 字 → 差額 → 分數 → 判定數")
	# 掃光蓋在牌上的字之上（f 110 掃光把字洗白）
	assert_eq(tail.call(110.0, "BestScore_Plate.png").slice(0, 4), ["BestScore_Plate.png", "text", "BestScore_SlashEffect.png", "BestScore_Number.png"],
			"牌 → 字 → 掃光 → 差額")
	assert_eq(tail.call(146.0, "Judge_Number.png"), ["Judge_Number.png", "Crown_Effect.png+", "ScoreRank.png", "ScoreRank.png+", "Crown.png"],
			"判定數 → 射線 → 殘影／徽章 → 白暈 → 王冠")
	assert_eq(tail.call(168.0, "Judge_Number.png"), ["Judge_Number.png", "Crown_Effect.png+", "ScoreRank.png", "Crown_Effect.png+", "Crown.png"],
			"徽章 → 王冠的射線 → 王冠")


func test_draw_list_is_pure() -> void:
	var p := _panel("fc")
	var a := p.draw_list(124.5)
	p.draw_list(300)
	p.draw_list(-18)
	assert_eq(p.draw_list(124.5), a)
	assert_eq(_order(_panel("fc").draw_list(124.5)), _order(a), "跟有沒有先畫過別的無關")
	assert_gt(p.draw_list(1.0e6).size(), 0, "很大的 f 不出錯")
	assert_eq(_with(p.draw_list(1.0e6), "Panel.png").size(), 1)


func test_missing_assets_skip_only_that_element() -> void:
	for part in ["/Crown.png", "/ScoreRank.png", "/Score_Number.png", "/BestScore_Plate.png", "/Panel.png", "/Rainbow.png", "/Soul_Anime.png", "/Crown_Effect.png"]:
		var p := _panel("fc", {}, _skin(part))
		for f in [73.0, 100.0, 124.0, 146.0, 168.0, 300.0]:
			var items := p.draw_list(f)
			assert_eq(_with(items, part).size(), 0, "缺 %s：不畫它（f=%d）" % [part, f])
			assert_gt(_with(items, "Judge_Number").size(), 0, "缺 %s：其餘照畫" % part)
	var none := ResultPanel.new()
	none.setup(ResultData.new(), null)
	assert_eq(none.draw_list(300).size(), 0, "沒有皮膚：空清單")


func test_textures_follow_data() -> void:
	var full := _panel("fc").textures()
	for part in ["Panel.png", "Score_Number.png", "ScoreRank.png", "Crown.png", "BestScore_Plate.png", "Rainbow.png", "Soul_Anime.png"]:
		assert_true(full.has(R + part) or full.has(G + part), "fc 用到 %s" % part)
	var fail := _panel("fail").textures()
	for part in ["Crown.png", "BestScore_Plate.png", "Rainbow.png", "Soul_Anime.png"]:
		assert_false(fail.has(R + part) or fail.has(G + part), "fail 用不到 %s" % part)
	assert_true(fail.has(R + "ScoreRank.png"))
