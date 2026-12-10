extends GutTest

# FxTaikoPanel 的繪製清單。期望值是測試自己抄的一份（data/layout.json ＋ 皮膚素材尺寸 ＋ 逐幀表），
# 不呼叫元件的 static 函式、不讀元件的常數。
#   taiko_panel [0,276,499,264]、mini_taiko [310,308]、combo [400,332]（置中錨點；由 336 改）、
#   combo_advance 51、combo_text [338,401]（同上，原本 337,403）、score [233,287]（靠右錨點＝最後一格左上）、score_advance 30、
#   course_symbol [27,351]、nameplate [-8,448]
#   MiniTaiko 180×1000（5 格 × 200）、Combo_Number 660×234（10×3 → 66×78）、Combo_MiniText 134×47、Score 390×150（10×3 → 39×50）、
#   CourseSymbol 133×450（5 列 × 90）、NamePlate_Base 338×560、Plates/00/Base.png 338×41、Star 24×24

const PANEL := SkinLoader.IMG + "MiniTaiko/Background_1P.png"
const SCORE_BG := SkinLoader.IMG + "MiniTaiko/Background_Score.png"
const MINI := SkinLoader.IMG + "MiniTaiko/MiniTaiko.png"
const COMBO := SkinLoader.IMG + "MiniTaiko/Combo_Number.png"
const COMBO_TEXT := SkinLoader.IMG + "MiniTaiko/Combo_MiniText.png"
const SCORE := SkinLoader.IMG + "MiniTaiko/Score.png"
const COURSE := SkinLoader.IMG + "MiniTaiko/CourseSymbol.png"
const STAR := SkinLoader.IMG + "MiniTaiko/Star.png"
const NP_BASE := "Image/99.Common/NamePlate/NamePlate_Base.png"
const NP_PLATE := "Image/99.Common/NamePlate/Plates/00/Base.png"
const FONT := "Font/Default.otf"
const DRUM := Rect2(310, 308, 180, 200)
const DT := 1.0 / 60.0

# 逐幀表（測試自己的一份）
## 連段數字：打擊幀起每幀的垂直縮放（錨點＝格子下緣 y 410），第 8 幀起 1
const COMBO_SY := [1.04, 1.12, 1.20, 1.18, 1.14, 1.10, 1.06, 1.04, 1.0]
## 分數：同上（錨點＝格子下緣 y 337）
const SCORE_SY := [1.04, 1.08, 1.14, 1.12, 1.10, 1.08, 1.06, 1.03, 1.0]
## 小鼓亮面：按下那幀起每幀的不透明度，第 9 幀起不畫
const FLASH_A := [0.9, 0.9, 0.9, 0.9, 0.9, 0.9, 0.62, 0.42, 0.21]
## 閃光：週期 0.5470 秒、第一道在譜面 38.1252 秒（實際秒）；三道各 9 幀
const GLINT_T0 := 38.1252
const GLINT_P := 0.5470
const GLINT_DY := [26, 25, 24, 22, 21, 20, 19, 18, 17]
## 閃光的位距：52（連段數字的位距是 51），從第一位的格子左緣起算
const GLINT_PITCH := 52.0
## 名牌字：Default.otf 24px、置中框寬 300、標題描邊 12；
## pos＝置中框的左端與基線 ＝ nameplate (−8,448) ＋ (192.5 − 150, 30)／(191 − 150, 62)
const NAME_POS := Vector2(34.5, 478)
const TITLE_POS := Vector2(33, 510)
## 沒有稱號時：名字置中在白底上，基線 ＝ nameplate (−8,448) ＋ (192.5 − 150, NAME_ONLY_AT.y)
const NAME_ONLY_POS := Vector2(34.5, 448 + 45.0)


## summary() 回固定值的 Judge（面板只讀 combo 與 score）
class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


const SIZES := {
	PANEL: Vector2i(499, 264), SCORE_BG: Vector2i(499, 264), MINI: Vector2i(180, 1000),
	COMBO: Vector2i(660, 234), COMBO_TEXT: Vector2i(134, 47), SCORE: Vector2i(390, 150),
	COURSE: Vector2i(133, 450), STAR: Vector2i(24, 24), NP_BASE: Vector2i(338, 560), NP_PLATE: Vector2i(338, 41),
}


func _panel(combo := 0, score := 0, sizes := SIZES, course := "oni") -> FxTaikoPanel:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	var j := FixedJudge.new(chart.courses["oni"])
	j.course.name = course
	j.fixed.combo = combo
	j.fixed.score = score
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = j
	var p := FxTaikoPanel.new()
	p.setup(c)
	return p


func _list(p: FxTaikoPanel, now := 0.0, speed := 1.0) -> Array[Dictionary]:
	return p.draw_list(FxClock.make(null, now, speed))


func _of(items: Array[Dictionary], tex: String) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == tex)


func _texts(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.has("text"))


## 連段 >=50 時閃光不在的時間（週期裡第 30 幀附近）：只看靜態排版的測試用
const QUIET := GLINT_T0 + 30.0 * DT


func test_layers_in_order() -> void:
	var items := _list(_panel(12, 3400), QUIET)
	assert_eq(items.map(func(it: Dictionary) -> String: return it.get("tex", "text")),
			[PANEL, SCORE_BG, COURSE, NP_BASE, NP_BASE, "text", MINI,
			COMBO, COMBO, COMBO_TEXT, SCORE, SCORE, SCORE, SCORE],
			"面板 → 分數底板 → 難度圖示 → 名牌（預設沒有稱號：白底、1P、名字）→ 小鼓 → 連段數字 → コンボ → 分數")
	assert_eq(items[0]["dst"], Rect2(0, 276, 499, 264))
	assert_eq(items[1]["dst"], Rect2(0, 276, 499, 264), "分數底板跟面板同尺寸")
	var drum := _of(items, MINI)[0]
	assert_eq(drum["dst"], DRUM)
	assert_eq(drum["src"], Rect2(0, 0, 180, 200), "鼓身＝第 0 格")
	assert_eq(_of(items, COMBO_TEXT)[0]["dst"], Rect2(338, 401, 134, 47), "コンボ (338,401)")


func test_score_is_right_aligned() -> void:
	# 最後一格固定在 x 233，往左每位 30
	var one := _of(_list(_panel(0, 0)), SCORE)
	assert_eq(one.size(), 1)
	assert_eq(one[0]["dst"], Rect2(233, 287, 39, 50))
	assert_eq(one[0]["src"], Rect2(0, 0, 39, 50))
	var six := _of(_list(_panel(0, 123450)), SCORE)
	assert_eq(six.map(func(it: Dictionary) -> float: return (it["dst"] as Rect2).position.x),
			[83.0, 113.0, 143.0, 173.0, 203.0, 233.0])
	assert_eq(six.map(func(it: Dictionary) -> float: return (it["src"] as Rect2).position.x),
			[39.0, 78.0, 117.0, 156.0, 195.0, 0.0], "1 2 3 4 5 0")
	for it in six:
		assert_eq((it["src"] as Rect2).position.y, 0.0, "分數只用第 0 列（白）")


func test_combo_is_centered() -> void:
	# 兩位數：寬 51＋66 → 起點 400 − 58.5；三位數：寬 102＋66 → 起點 400 − 84；格子上緣 y 332
	var two := _of(_list(_panel(10)), COMBO)
	assert_eq(two.map(func(it: Dictionary) -> Rect2: return it["dst"]),
			[Rect2(341.5, 332, 66, 78), Rect2(392.5, 332, 66, 78)])
	assert_eq(two.map(func(it: Dictionary) -> float: return (it["src"] as Rect2).position.x), [66.0, 0.0])
	var three := _of(_list(_panel(100), QUIET), COMBO)
	assert_eq(three.map(func(it: Dictionary) -> float: return (it["dst"] as Rect2).position.x), [316.0, 367.0, 418.0])


func test_combo_colour_thresholds() -> void:
	# 10~49 白（第 0 列）、50~99 銀（第 1 列）、100＋ 金（第 2 列）；9 以下不顯示
	assert_eq(_of(_list(_panel(9)), COMBO).size(), 0, "9 不顯示連段")
	assert_eq(_of(_list(_panel(9)), COMBO_TEXT).size(), 0, "コンボ 字也不顯示")
	var rows := {10: 0.0, 49: 0.0, 50: 78.0, 99: 78.0, 100: 156.0, 999: 156.0}
	for combo: int in rows:
		for it in _of(_list(_panel(combo)), COMBO):
			assert_eq((it["src"] as Rect2).position.y, rows[combo], "連段 %d 的列" % combo)


# ---- 彈跳 ----

func _hit(p: FxTaikoPanel, t: float) -> void:
	p.on_event({"type": &"hit", "t": t, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null})


func test_combo_bounce_per_frame() -> void:
	# 打擊幀（事件那幀）起：只拉高、不拉寬，下緣釘在格子下緣 y 410
	var p := _panel(12)
	_hit(p, 1.0)
	for f in COMBO_SY.size() + 2:
		var sy: float = COMBO_SY[mini(f, COMBO_SY.size() - 1)]
		var digits := _of(_list(p, 1.0 + f * DT), COMBO)
		assert_eq(digits.size(), 2)
		for it in digits:
			var d: Rect2 = it["dst"]
			assert_almost_eq(d.size.y, 78.0 * sy, 1e-4, "第 %d 幀 連段高" % f)
			assert_almost_eq(d.end.y, 410.0, 1e-4, "第 %d 幀 下緣不動" % f)
			assert_eq(d.size.x, 66.0, "寬不變")
		assert_eq(digits[0]["dst"].position.x, 341.5, "x 不變")


func test_score_bounce_per_frame() -> void:
	var p := _panel(12, 16800)
	_hit(p, 1.0)
	for f in SCORE_SY.size() + 2:
		var sy: float = SCORE_SY[mini(f, SCORE_SY.size() - 1)]
		var digits := _of(_list(p, 1.0 + f * DT), SCORE)
		assert_eq(digits.size(), 5)
		for it in digits:
			var d: Rect2 = it["dst"]
			assert_almost_eq(d.size.y, 50.0 * sy, 1e-4, "第 %d 幀 分數高" % f)
			assert_almost_eq(d.end.y, 337.0, 1e-4, "第 %d 幀 下緣不動" % f)
			assert_eq(d.size.x, 39.0)
		assert_eq(digits[-1]["dst"].position.x, 233.0)


func test_roll_hits_bounce_score_not_combo() -> void:
	# 黃條、氣球的每一下只加分：分數彈、連段不彈
	for type in [&"roll_hit", &"balloon_hit"]:
		var p := _panel(12, 16800)
		p.on_event({"type": type, "t": 1.0, "kind": Judge.DON, "count": 1, "need": 4, "note": null})
		var items := _list(p, 1.0 + 2 * DT)
		assert_almost_eq((_of(items, SCORE)[0]["dst"] as Rect2).size.y, 50.0 * 1.14, 1e-4, "%s：分數第 2 幀" % type)
		assert_eq((_of(items, COMBO)[0]["dst"] as Rect2).size.y, 78.0, "%s：連段不彈" % type)


func test_new_hit_restarts_bounce() -> void:
	var p := _panel(12, 16800)
	_hit(p, 1.0)
	_hit(p, 1.0 + 3 * DT)
	assert_almost_eq((_of(_list(p, 1.0 + 3 * DT), COMBO)[0]["dst"] as Rect2).size.y, 78.0 * 1.04, 1e-4, "從第 0 幀重來")


# ---- 小鼓亮面 ----

func _flash_items(p: FxTaikoPanel, now: float, speed := 1.0) -> Array[Dictionary]:
	return _of(_list(p, now, speed), MINI).slice(1)


func test_drum_flash_fades_per_frame() -> void:
	# 左咔＝MiniTaiko 第 4 格；按下那幀起 0.9 不透明 6 幀，再 3 幀淡掉，第 9 幀起不畫
	var p := _panel()
	p.on_event({"type": &"input", "side": 0, "outer": true, "t": 1.0})
	for f in FLASH_A.size():
		var lit := _flash_items(p, 1.0 + f * DT)
		assert_eq(lit.size(), 1, "第 %d 幀亮" % f)
		assert_eq(lit[0]["src"], Rect2(0, 4 * 200, 180, 200))
		assert_eq(lit[0]["dst"], DRUM, "亮面跟鼓身同位置")
		assert_almost_eq((lit[0]["mod"] as Color).a, FLASH_A[f], 1e-4, "第 %d 幀不透明度" % f)
	assert_eq(_flash_items(p, 1.0 + FLASH_A.size() * DT).size(), 0, "第 9 幀起熄")
	# 四個區各自一格：右面 1、左面 2、右邊 3
	for e in [[1, false, 1], [0, false, 2], [1, true, 3]]:
		var q := _panel()
		q.on_event({"type": &"input", "side": e[0], "outer": e[1], "t": 1.0})
		assert_eq(_flash_items(q, 1.0)[0]["src"], Rect2(0, e[2] * 200, 180, 200), "side %d outer %s" % [e[0], e[1]])


func test_drum_flash_clamps_small_negative_age() -> void:
	# 音訊收斂把時鐘往回拉幾毫秒：當成第 0 幀，不要整個消失
	var p := _panel()
	p.on_event({"type": &"input", "side": 1, "outer": false, "t": 1.0})
	var lit := _flash_items(p, 1.0 - 0.005)
	assert_eq(lit.size(), 1)
	assert_almost_eq((lit[0]["mod"] as Color).a, 0.9, 1e-4)


# ---- 難度圖示 ----

func test_course_symbol_row_per_course() -> void:
	# CourseSymbol 五列：かんたん、ふつう、むずかしい、おに、おに（紫＝裏）；おに＝第 3 列
	var rows := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 4}
	for name: String in rows:
		var it := _of(_list(_panel(0, 0, SIZES, name)), COURSE)
		assert_eq(it.size(), 1, name)
		assert_eq(it[0]["dst"], Rect2(27, 351, 133, 90), name)
		assert_eq(it[0]["src"], Rect2(0, rows[name] * 90, 133, 90), name)
	assert_eq(_of(_list(_panel(0, 0, SIZES, "tower")), COURSE).size(), 0, "不認得的難度不畫")


# ---- 名牌 ----

func test_nameplate_with_title_keeps_two_rows() -> void:
	var texts := FxTaikoPanel.nameplate_texts(Vector2(10, 20), {"name": "Aki", "title": "Tester"})
	assert_eq(texts.size(), 2)
	assert_eq(texts[0]["pos"], Vector2(10, 20) + FxTaikoPanel.NAME_AT - Vector2(FxTaikoPanel.TEXT_BOX * 0.5, 0))
	assert_eq(texts[1]["pos"], Vector2(10, 20) + FxTaikoPanel.TITLE_AT - Vector2(FxTaikoPanel.TEXT_BOX * 0.5, 0))
	assert_eq(texts[1]["text"], "Tester")
	var items := FxTaikoPanel.nameplate_items(true, Vector2(338, 41), Vector2(10, 20), texts)
	assert_eq(items.size(), 5)  # 白底、金條、1P 圈、兩行字
	assert_eq(items[0]["src"], FxTaikoPanel.NP_WHITE)
	assert_eq(items[1]["tex"], FxTaikoPanel.NP_PLATE)
	assert_eq(items[1]["dst"], Rect2(Vector2(10, 20), Vector2(338, 41)))
	assert_eq(items[2]["src"], FxTaikoPanel.NP_1P)


func test_nameplate_without_title_is_white_base_and_centered_name() -> void:
	var at := Vector2(10, 20)
	var texts := FxTaikoPanel.nameplate_texts(at, {"name": "Player", "title": ""})
	assert_eq(texts.size(), 1)
	assert_eq(texts[0]["text"], "Player")
	assert_eq(texts[0]["pos"], at + FxTaikoPanel.NAME_ONLY_AT - Vector2(FxTaikoPanel.TEXT_BOX * 0.5, 0))
	assert_eq(texts[0]["color"], Color.BLACK)
	var items := FxTaikoPanel.nameplate_items(true, Vector2(338, 41), at, texts)
	assert_eq(items.size(), 3)  # 白底、1P 圈、名字
	assert_eq(items[0]["dst"], Rect2(at, FxTaikoPanel.NP_WHITE.size))
	assert_eq(items[1]["src"], FxTaikoPanel.NP_1P)
	for it in items:
		assert_ne(it.get("tex", ""), FxTaikoPanel.NP_PLATE)


func test_nameplate_title_of_only_spaces_counts_as_empty() -> void:
	assert_eq(FxTaikoPanel.nameplate_texts(Vector2.ZERO, {"name": "Player", "title": "  "}).size(), 1)


func test_nameplate_empty_name_with_title_keeps_two_rows() -> void:
	assert_eq(FxTaikoPanel.nameplate_texts(Vector2.ZERO, {"name": "", "title": "Tester"}).size(), 2)


func test_nameplate_items_without_title_is_white_base_and_name() -> void:
	var items := _list(_panel())
	var base := _of(items, NP_BASE)
	assert_eq(base.size(), 2)
	assert_eq(base[0]["src"], Rect2(0, 0, 338, 82), "白底")
	assert_eq(base[0]["dst"], Rect2(-8, 448, 338, 82))
	assert_eq(base[1]["src"], Rect2(0, 82, 82, 82), "1P 紅圈那一格")
	assert_eq(base[1]["dst"], Rect2(-8, 448, 82, 82))
	assert_eq(_of(items, NP_PLATE).size(), 0, "沒有稱號：不畫金條")
	var texts := _texts(items)
	# data/player.json 的預設值
	assert_eq(texts.size(), 1)
	assert_eq(texts[0]["text"], "Player", "白底上：黑字")
	assert_eq(texts[0]["font"], FONT)
	assert_eq(texts[0]["color"], Color.BLACK)
	assert_eq(int(texts[0].get("outline", 0)), 0)
	assert_eq(texts[0]["pos"], NAME_ONLY_POS)
	assert_eq(texts[0]["align"], HORIZONTAL_ALIGNMENT_CENTER)
	assert_eq(texts[0]["size"], 24)
	assert_eq(texts[0]["width"], 300.0)
	assert_true(texts[0] == _texts(_list(_panel()))[0], "文字項目內容不隨幀改變")


func test_nameplate_with_title_draws_plate_and_two_rows() -> void:
	# 有稱號時維持兩行版：金條、黑字名字、白字黑邊稱號
	var p := _panel()
	p._texts = FxTaikoPanel.nameplate_texts(Vector2(-8, 448), {"name": "Aki", "title": "Tester"})
	var items := _list(p)
	assert_eq(_of(items, NP_PLATE).size(), 1)
	assert_eq(_of(items, NP_PLATE)[0]["dst"], Rect2(-8, 448, 338, 41), "金條跟白底同一個原點")
	var texts := _texts(items)
	assert_eq(texts.map(func(t: Dictionary) -> String: return t["text"]), ["Aki", "Tester"])
	assert_eq(texts[0]["pos"], NAME_POS)
	assert_eq(texts[1]["pos"], TITLE_POS)
	assert_eq(texts[1]["color"], Color.WHITE)
	assert_eq(int(texts[1]["outline"]), 12)
	assert_eq(texts[1]["outline_color"], Color.BLACK)
	assert_eq(NAME_POS, Vector2(34.5, 478), "前提：兩行版的名字基線（金條上）")
	assert_eq(TITLE_POS, Vector2(33, 510), "前提：兩行版的稱號基線")
	assert_eq(texts[0]["font"], FONT)
	assert_eq(texts[0]["color"], Color.BLACK, "名字：金條上的黑字")
	assert_eq(int(texts[0].get("outline", 0)), 0, "名字不描邊")
	assert_eq(texts[1]["font"], FONT)
	for t in texts:
		assert_eq(t["align"], HORIZONTAL_ALIGNMENT_CENTER)
		assert_eq(t["size"], 24)
		assert_eq(t["width"], 300.0)


func test_nameplate_text_needs_the_plate() -> void:
	# 皮膚有字型、缺名牌底圖時，字不要浮在面板上
	var sizes := SIZES.duplicate()
	sizes.erase(NP_BASE)
	assert_eq(_texts(_list(_panel(0, 0, sizes))).size(), 0)


func test_load_player_falls_back_to_defaults() -> void:
	var dir := "user://test_player_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var cases := {
		"missing.json": [null, {"name": "Player", "title": ""}],
		"broken.json": ["{name: ", {"name": "Player", "title": ""}],
		"array.json": ["[1, 2]", {"name": "Player", "title": ""}],
		"partial.json": ['{"name": "どん", "title": 3}', {"name": "どん", "title": ""}],
		"full.json": ['{"name": "どん", "title": "かっ"}', {"name": "どん", "title": "かっ"}],
	}
	for f: String in cases:
		var path := dir + "/" + f
		if cases[f][0] != null:
			var fa := FileAccess.open(path, FileAccess.WRITE)
			fa.store_string(cases[f][0])
			fa.close()
		assert_eq(FxTaikoPanel.load_player(path), cases[f][1], f)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)


func test_nameplate_text_is_cached() -> void:
	# 每幀不重新組字串：同一個元件兩次 draw_list 拿到的是同一個 Dictionary
	var p := _panel()
	assert_true(is_same(_texts(_list(p, 1.0))[0], _texts(_list(p, 2.0))[0]))


# ---- 連段 >=50 的閃光 ----

## 第 n 個週期第 f 幀的實際秒
func _glint_t(f: int, n := 3) -> float:
	return GLINT_T0 + n * GLINT_P + f * DT


func test_glint_passes_on_each_digit() -> void:
	# 三道：第 0 幀起在第一位格子左緣 +32、第 7 幀起 +49、第 16 幀起 +21；每道 9 幀從格子上緣 +26 升到 +17
	var p := _panel(100)
	var lefts := [316.0, 367.0, 418.0]
	for pass_ in [[0, 32.0], [7, 49.0], [16, 21.0]]:
		for g in GLINT_DY.size():
			var stars := _of(_list(p, _glint_t(pass_[0] + g)), STAR).filter(func(it: Dictionary) -> bool:
				return is_equal_approx((it["dst"] as Rect2).get_center().x - lefts[0], pass_[1]))
			assert_eq(stars.size(), 1, "第 %d 幀那一道" % (pass_[0] + g))
			if stars.size() != 1:
				continue
			var c := (stars[0]["dst"] as Rect2).get_center()
			assert_eq(c.y, 332.0 + GLINT_DY[g], "第 %d 道第 %d 幀 y" % [pass_[0], g])
			assert_eq((stars[0]["dst"] as Rect2).size, Vector2(24, 24), "原尺寸")
	var all := _of(_list(p, _glint_t(2)), STAR)
	assert_eq(all.map(func(it: Dictionary) -> float: return (it["dst"] as Rect2).get_center().x),
			[lefts[0] + 32.0, lefts[0] + 32.0 + GLINT_PITCH, lefts[0] + 32.0 + 2 * GLINT_PITCH],
			"每一位同時各一顆，位距 52（不是數字的 51）")
	assert_eq(_of(_list(p, _glint_t(26)), STAR).size(), 0, "第 25–32 幀沒有")


func test_glint_threshold() -> void:
	# 50–99（銀）與 100＋（金）都有、同一個週期；10–49 沒有
	for combo in [10, 49]:
		assert_eq(_of(_list(_panel(combo), _glint_t(2)), STAR).size(), 0, "連段 %d 沒有" % combo)
	assert_eq(_of(_list(_panel(99), _glint_t(2)), STAR).size(), 2, "連段 99（銀，兩位）有")
	assert_eq(_of(_list(_panel(100), _glint_t(2)), STAR).size(), 3, "連段 100（金，三位）有")


func test_glint_runs_in_real_time() -> void:
	# 0.5 倍速：譜面秒 ＝ 實際秒 × 0.5，閃光照實際秒走
	var p := _panel(100)
	var real := _glint_t(3)
	var a := _of(_list(p, real), STAR).map(func(it: Dictionary) -> Rect2: return it["dst"])
	var b := _of(_list(p, real * 0.5, 0.5), STAR).map(func(it: Dictionary) -> Rect2: return it["dst"])
	assert_eq(b, a)


# ---- 共通 ----

func test_practice_speed_keeps_real_durations() -> void:
	# 0.5 倍速：事件後實際第 f 幀（譜面只走 f/2 幀）的彈跳與亮面跟 1.0 倍一樣
	for f in [0, 2, 5, 7, 8]:
		var normal := _panel(12, 16800)
		var slow := _panel(12, 16800)
		for p in [normal, slow]:
			_hit(p, 1.0)
			p.on_event({"type": &"input", "side": 1, "outer": true, "t": 1.0})
		var a := _list(normal, 1.0 + f * DT, 1.0)
		var b := _list(slow, 1.0 + f * DT * 0.5, 0.5)
		for tex in [COMBO, SCORE, MINI]:
			assert_eq(_of(b, tex).map(func(it: Dictionary) -> Rect2: return it["dst"]),
					_of(a, tex).map(func(it: Dictionary) -> Rect2: return it["dst"]), "第 %d 幀 %s" % [f, tex])
		assert_eq(_of(b, MINI).map(func(it: Dictionary) -> Color: return it.get("mod", Color.WHITE)),
				_of(a, MINI).map(func(it: Dictionary) -> Color: return it.get("mod", Color.WHITE)), "第 %d 幀亮面" % f)
	var gone := _panel()
	gone.on_event({"type": &"input", "side": 1, "outer": true, "t": 1.0})
	assert_eq(_flash_items(gone, 1.0 + 9 * DT * 0.5, 0.5).size(), 0, "0.5 倍：實際 9 幀後熄（譜面只走 4.5 幀）")


func test_reset_clears_bounce_and_flash() -> void:
	var p := _panel(12, 16800)
	_hit(p, 1.0)
	p.on_event({"type": &"input", "side": 0, "outer": true, "t": 1.0})
	p.reset()
	var items := _list(p, 1.0 + 2 * DT)
	assert_eq(_of(items, MINI).size(), 1, "reset 清掉亮面")
	assert_eq((_of(items, COMBO)[0]["dst"] as Rect2).size.y, 78.0, "reset 清掉連段彈跳")
	assert_eq((_of(items, SCORE)[0]["dst"] as Rect2).size.y, 50.0, "reset 清掉分數彈跳")


func test_missing_skin_draws_nothing_without_error() -> void:
	var p := _panel(120, 16800, {})
	_hit(p, 1.0)
	p.on_event({"type": &"input", "side": 0, "outer": true, "t": 1.0})
	var items := _list(p, _glint_t(2))
	assert_eq(items.filter(func(it: Dictionary) -> bool: return it.has("tex")).size(), 0, "缺圖：沒有貼圖項目")
	assert_eq(_texts(items).size(), 0, "名牌底圖讀不到：字也不畫")
	var bare := FxTaikoPanel.new()
	assert_eq(bare.draw_list(FxClock.make(null, 1.0, 1.0)).size(), 0, "沒 setup 也不崩")


func test_same_clock_twice_is_identical() -> void:
	var p := _panel(120, 16800)
	_hit(p, 1.0)
	p.on_event({"type": &"input", "side": 0, "outer": false, "t": 1.0})
	for now in [1.0 + 3 * DT, _glint_t(4)]:
		var c := FxClock.make(null, now, 1.0)
		assert_eq(p.draw_list(c), p.draw_list(c), "同一個 now 兩次")
