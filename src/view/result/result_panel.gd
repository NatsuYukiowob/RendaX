class_name ResultPanel
extends RefCounted
## 成績畫面的面板：Panel.png、頁首、難度牌、魂槽、最佳牌與差額、分數、判定數、段位徽章、王冠與兩次射線。
## 形狀同 ResultBg：setup()（缺素材那個元素不畫、其餘照畫）、draw_list(f)（f 的純函式）、textures()。
## 時鐘 f＝ResultScreen.frame()（R0 起算的 60fps 幀，小數）。所有表都用 g＝floor(f + EPS)：
## set_frame() 來回會把 77 算成 76.99999（同 ResultBg／FxComponent.anim_frame）。
## 皮膚相對路徑的根是 Image/05.Result/（魂槽用演奏畫面的 Image/04.EnsoGame/Gauge/）。
##
## 層序（星效以後由 ResultScreen 接）：Panel → Header → 難度牌 → 魂槽（底與格 → 彩虹 → 刻度 → 魂火 → 魂字 → クリア字）
## → 最佳牌（牌 → 黃閃 → 牌上的字 → 掃光）→ 差額數字 → 分數 → 判定數 → 射線（徽章後）→ 徽章（彈出段 4 份）→ 白暈 → 射線（王冠後）→ 王冠。
##
## 近似：
## - 魂槽格子、彩虹、刻度、クリア字的位置只是演奏畫面的版面整組 0.7 倍、左上對到底圖 (77,208)；彩虹的捲動
##   用演奏畫面 FxGauge 的循環（一格 RB_FRAME_SEC、相鄰兩格交叉淡變），相位從 f 73 起算；彩虹淡入 86 取 0.985。
## - 徽章 126（1.0–1.1）取 1.05、131（0.95–1.0）取 0.975；白暈是近似；射線的強度表只有隔 2 幀的點，之間線性內插，
##   176–182 的範圍取 0.18。
## - 王冠 145 起的 alpha 取 1.0。
## - 最佳牌 74–88 不縮放；牌上的字 86–89 的淡入端點是自定（86 起 1/4 一步）。
## - 分數畫成「全部的邊、再全部的字」。

const DIR := "Image/05.Result/"
const GDIR := "Image/04.EnsoGame/Gauge/"
const PANEL := DIR + "Panel.png"
const HEADER := DIR + "Header.png"
const COURSE := DIR + "CourseSymbol.png"
const SCORE := DIR + "Score_Number.png"
const JUDGE := DIR + "Judge_Number.png"
const PLATE := DIR + "BestScore_Plate.png"
const PLATE_NUM := DIR + "BestScore_Number.png"
const PLATE_FLASH := DIR + "BestScore_Effect.png"
const PLATE_SLASH := DIR + "BestScore_SlashEffect.png"
const RANK := DIR + "ScoreRank.png"
const CROWN := DIR + "Crown.png"
const RAY := DIR + "Crown_Effect.png"
const FONT := "Font/Default.otf"

const COURSE_COLS := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 4}
const CROWN_COLS := {"clear": 0, "fc": 1, "perfect": 2}
const COURSE_AT := Vector2(31, 153)
const COURSE_SIZE := Vector2(272, 95)

## 魂槽：演奏畫面的版面整組 0.7 倍，底圖左上對到 (77,208)
const GAUGE_SCALE := 0.7
const GAUGE_AT := Vector2(77, 208)
const GAUGE_PLAY_AT := Vector2(725, 204)  # layout.json 的 gauge 左上
const GAUGE_BASE_SIZE := Vector2(1195, 84)
const GAUGE_CELL_SRC := Vector2(21, 33)
## 魂字中心與魂火左上
const SOUL_CENTER := Vector2(860, 240)
const SOUL_SIZE := 85.0
const FIRE_AT := Vector2(810, 132)
const FIRE_SIZE := Vector2(212, 224)
const CLEAR_TEXT_SIZE := Vector2(90, 40)  # Gauge_Clear_Text 90×80＝2 列（暗／亮）
## 魂槽跳滿、數字出現的幀
const T_SCORE := 73
## 彩虹淡入 74..86 的 alpha
const RAINBOW_A: Array[float] = [0.15, 0.35, 0.46, 0.61, 0.68, 0.77, 0.82, 0.85, 0.89, 0.89, 0.95, 0.97, 0.985]
const RAINBOW_FROM := 74
## 魂火格起點：f 75 是第 0 格，每 3 幀一格、24 幀一圈
const FIRE_ORIGIN := 75

## 分數：最後一位格子左上 (389, 321.5)、格距 46、每格 70×85（上列邊、下列字）
const SCORE_LAST_X := 389.0
const SCORE_Y := 321.5
const SCORE_PITCH := 46.0
const SCORE_CELL := Vector2(70, 85)
## 分數逐位縮放 73..91
const SCORE_SCALE: Array[float] = [1.08, 1.12, 1.20, 1.24, 1.28, 1.28, 1.28, 1.28, 1.22, 1.16, 1.16, 1.04, 0.96, 0.92, 0.90, 0.92, 0.94, 0.96, 1.00]
## 判定數：最後一位 x＝840、格距 29.5、每格 39×50，五行 y
const JUDGE_LAST_X := 840.0
const JUDGE_PITCH := 29.5
const JUDGE_CELL := Vector2(39, 50)
const JUDGE_YS: Array[float] = [286.0, 348.0, 410.0, 472.0, 534.0]
## 差額數字：最後一位 x＝449、格距 13.75、y＝286、每格 15×18
const DIFF_LAST_X := 449.0
const DIFF_PITCH := 13.75
const DIFF_Y := 286.0
const DIFF_CELL := Vector2(15, 18)

## 最佳牌
const PLATE_AT := Vector2(71, 272)
const PLATE_SIZE := Vector2(437, 54)
const PLATE_FROM := 74
## 74..77 的 alpha（75–77 為 0.65／0.80／0.95，78 起 1.0；74 取 0.25）與上下位移（74 取 −10、84 取 0、87 起 0）
const PLATE_A: Array[float] = [0.25, 0.65, 0.80, 0.95]
const PLATE_DY: Array[float] = [-10, -12, -16, -20, -20, -20, -16, -12, -5, -5, 0, 1, 1]
## 牌上的字：左端與基線相對牌左上；86–89 淡入（端點自定）
const PLATE_TEXT := "ベストスコア更新!"
## 字級、字距、描邊、位置：
## Font/Default.otf、palt 開、字級 22、spacing_glyph +1、outline_size 16；左端 (124,304)＝牌左上 + (53,32)
const PLATE_TEXT_AT := Vector2(53, 32)
const PLATE_TEXT_SIZE := 22
const PLATE_TEXT_SPACING := 1
const PLATE_TEXT_OUTLINE := 16
const PLATE_TEXT_FADE_FROM := 85
## 黃閃 92..100
const FLASH_A: Array[float] = [0.57, 0.53, 0.50, 0.43, 0.38, 0.31, 0.21, 0.17, 0.06]
const FLASH_FROM := 92
## 掃光 102..119：x（相對牌左緣）與 alpha
const SLASH_X: Array[float] = [-56, -38, -8, 16, 46, 64, 88, 118, 148, 166, 196, 226, 250, 268, 298, 328, 352, 364]
const SLASH_A: Array[float] = [0.57, 0.73, 0.79, 0.83, 0.83, 0.83, 0.78, 0.78, 0.73, 0.75, 0.78, 0.81, 0.83, 0.81, 0.79, 0.65, 0.32, 0.10]
const SLASH_FROM := 102

## 徽章：格 326×276、定位 (50,372)、中心 (213,510)
const RANK_AT := Vector2(50, 372)
const RANK_CELL := Vector2(326, 276)
const RANK_C0 := Vector2(213, 510)
## 118..131 的縮放（132 起 1.0）
const RANK_S: Array[float] = [2.9, 2.85, 2.74, 2.55, 2.34, 2.13, 1.81, 1.41, 1.05, 0.8, 0.85, 0.9, 0.95, 0.975]
## 彈出段 118..126 是同一個縮放的 4 份，中心 C0 ± RANK_SPLIT·(s − 0.8)（兩軸各 ±），每份同一個 alpha（下表）；127 起 1 份、不透明。
## 中心 C0＋93·(s−0.8) 是右下那份；「殘影」是另外 3 份。
const RANK_A: Array[float] = [0.01, 0.04, 0.10, 0.18, 0.28, 0.38, 0.53, 0.69, 0.83]
const RANK_FROM := 118
const RANK_SPLIT := 93.0
const RANK_MIN_FRAME := 127
const RANK_SPLIT_DIRS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]  # 右下最後畫
## 白暈：f 127–140 強度 0.2、縮放 s+0.2→s+0.45，141–150 線性淡到 0
const HALO_FROM := 127
const HALO_GROW_END := 140
const HALO_END := 150
const HALO_A := 0.2

## 王冠：格 170×160、定位 (307,433)、中心 (392,513)
const CROWN_AT := Vector2(307, 433)
const CROWN_CELL := Vector2(170, 160)
const CROWN_C0 := Vector2(392, 513)
const CROWN_FROM := 135
## 135..144 的縮放與 alpha；145..150 的縮放（145 欠衝）；151 起 1.0
const CROWN_S: Array[float] = [3.0, 2.9, 2.75, 2.6, 2.45, 2.25, 2.0, 1.75, 1.4, 1.2, 0.83, 0.85, 0.85, 0.90, 0.92, 0.95]
const CROWN_A: Array[float] = [0.03, 0.07, 0.12, 0.19, 0.26, 0.36, 0.48, 0.58, 0.72, 0.80]
## 射線（Crown_Effect 單格 300×300）：[f, 強度] 的折線，之間線性內插、範圍外沒有
const RAY_SIZE := 300.0
const RANK_RAY_S := 1.15
const RANK_RAY: Array[Vector2] = [Vector2(143, 0), Vector2(144, 0.17), Vector2(146, 0.18), Vector2(148, 0.25), Vector2(150, 0.28),
		Vector2(152, 0.29), Vector2(154, 0.27), Vector2(156, 0.19), Vector2(158, 0.24), Vector2(160, 0.21), Vector2(162, 0.18),
		Vector2(164, 0.14), Vector2(166, 0.11), Vector2(168, 0.07), Vector2(170, 0)]
const CROWN_RAY_FROM := 166
const CROWN_RAY: Array[Vector2] = [Vector2(166, 0.11), Vector2(168, 0.11), Vector2(170, 0.12), Vector2(172, 0.19), Vector2(174, 0.18),
		Vector2(176, 0.18), Vector2(182, 0.18), Vector2(184, 0.16), Vector2(186, 0.14), Vector2(188, 0.12), Vector2(190, 0.09),
		Vector2(192, 0.04), Vector2(194, 0)]
const CROWN_RAY_S0 := 0.7
const CROWN_RAY_S_STEP := 0.8 / 24.0  # 0.7 → 1.5（166 → 190）
const CROWN_RAY_S1 := 1.5
## 徽章與王冠的閃光列：f 210 起每 180 幀一輪，第 k 列在 [210 + 6(k−1), 210 + 6k)
const FLASH_ROW_FROM := 210
const FLASH_ROW_PERIOD := 180
const FLASH_ROW_STEP := 6
const EPS := 1e-3

var _skin: SkinLoader = null
var _course_col := -1
var _digits_score := 0
var _judge: Array[int] = []
var _rank_col := -1
var _crown_col := -1
var _best := false
var _best_diff := 0
var _gauge := 0.0
var _norma := 80.0
var _full := false
var _cleared := false
var _layout: Layout = null
var _font: FontVariation = null


func setup(data: ResultData, skin: SkinLoader) -> void:
	_skin = skin
	_course_col = COURSE_COLS.get(data.course, -1)
	_digits_score = data.score
	_judge = [data.good, data.ok, data.bad, data.roll_hits, data.max_combo]
	_rank_col = data.rank - 1 if data.rank > 0 else -1
	_crown_col = CROWN_COLS.get(data.crown, -1)
	_best = data.best_shown
	_best_diff = data.best_diff
	_gauge = clampf(data.gauge, 0.0, 100.0)
	_norma = data.norma
	_full = _gauge >= 100.0
	_cleared = _gauge >= _norma
	_layout = Layout.load_default()
	_font = null
	var base: Font = skin.font(FONT) if skin != null else null
	if _best and base != null:
		_font = FontVariation.new()
		_font.base_font = base
		_font.spacing_glyph = PLATE_TEXT_SPACING
		_font.opentype_features = {"palt": 1}
		# 先畫一次：第一次畫一串新字會點陣化並上傳（FxSongTitle.prewarm 同理）
		var ci := RenderingServer.canvas_item_create()
		_font.draw_string_outline(ci, Vector2.ZERO, PLATE_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, PLATE_TEXT_SIZE, PLATE_TEXT_OUTLINE)
		_font.draw_string(ci, Vector2.ZERO, PLATE_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, PLATE_TEXT_SIZE)
		RenderingServer.free_rid(ci)


## 會用到的貼圖（皮膚相對路徑）；ResultScreen.setup() 預熱
func textures() -> PackedStringArray:
	var out := PackedStringArray([PANEL, HEADER, COURSE, SCORE, JUDGE, GDIR + "Gauge_Base.png", GDIR + "Gauge_Light.png",
			GDIR + "Soul_Text.png", GDIR + "Gauge_Clear_Text.png"])
	if _full:
		out.append_array([GDIR + "Rainbow.png", GDIR + "Soul_Anime.png"])
	if _best:
		out.append_array([PLATE, PLATE_NUM, PLATE_FLASH, PLATE_SLASH])
	if _rank_col >= 0:
		out.append_array([RANK, RAY])
	if _crown_col >= 0:
		out.append_array([CROWN, RAY])
	var seen := PackedStringArray()
	for p in out:
		if not seen.has(p):
			seen.append(p)
	return seen


func draw_list(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _skin == null:
		return out
	var g := int(floor(f + EPS))
	# Panel.png 左半 1P、右半 2P：只畫左半（右半是背景）。Header.png 整張（右半是頁首白帶）
	_put(out, PANEL, Rect2(0, 0, 960, 1080), Rect2(0, 0, 960, 1080))
	_put(out, HEADER, Rect2(0, 0, 1920, 172))
	if _course_col >= 0:
		_put(out, COURSE, Rect2(COURSE_AT, COURSE_SIZE), Rect2(_course_col * COURSE_SIZE.x, 0, COURSE_SIZE.x, COURSE_SIZE.y))
	_gauge_list(out, g)
	_plate_list(out, g)
	_score_list(out, g)
	_judge_list(out, g)
	_rank_list(out, g)
	_crown_list(out, g)
	return out


## 各位數格子的左緣 x（高位在前，靠右對齊；n 的位數＝十進位字串長度，0 是一位、不補零）
static func digits_right(n: int, last_x: float, pitch: float) -> PackedFloat32Array:
	var count := str(maxi(n, 0)).length()
	var out := PackedFloat32Array()
	for i in count:
		out.append(last_x - (count - 1 - i) * pitch)
	return out


# ---- 魂槽 ----

func _gauge_list(out: Array[Dictionary], g: int) -> void:
	var row := FxGauge.gauge_row(_norma)
	var base_rel := GDIR + "Gauge_Base.png"
	var live := g >= T_SCORE
	_put(out, base_rel, Rect2(GAUGE_AT, GAUGE_BASE_SIZE * GAUGE_SCALE), Rect2(0, row * GAUGE_BASE_SIZE.y, GAUGE_BASE_SIZE.x, GAUGE_BASE_SIZE.y))
	var rb_a := _rainbow_alpha(g) if (live and _full) else 0.0
	if rb_a > 0.0 and not _ok(GDIR + "Rainbow.png"):
		rb_a = 0.0
	if live and rb_a < 1.0:
		_cells(out)
	if rb_a > 0.0:
		_rainbow(out, g, rb_a, row)
	_put(out, base_rel, Rect2(GAUGE_AT, GAUGE_BASE_SIZE * GAUGE_SCALE), Rect2(0, (6 + row) * GAUGE_BASE_SIZE.y, GAUGE_BASE_SIZE.x, GAUGE_BASE_SIZE.y),
			Color(1, 1, 1, FxGauge.GAUGE_TICK_ALPHA))
	if live and _full:
		var cell := floori(posmod(g - FIRE_ORIGIN, 24) / 3.0)
		_put(out, GDIR + "Soul_Anime.png", Rect2(FIRE_AT, FIRE_SIZE * GAUGE_SCALE), Rect2(cell * FIRE_SIZE.x, 0, FIRE_SIZE.x, FIRE_SIZE.y))
	var soul_row := 1 if (live and _full) else 0
	var soul := Vector2(SOUL_SIZE, SOUL_SIZE)
	_put(out, GDIR + "Soul_Text.png", Rect2(SOUL_CENTER - soul * GAUGE_SCALE / 2.0, soul * GAUGE_SCALE), Rect2(0, soul_row * SOUL_SIZE, SOUL_SIZE, SOUL_SIZE))
	var clear_row := 1 if (live and _cleared) else 0
	_put(out, GDIR + "Gauge_Clear_Text.png", _gauge_map(Rect2(_layout.point("clear_text"), CLEAR_TEXT_SIZE)),
			Rect2(0, clear_row * CLEAR_TEXT_SIZE.y, CLEAR_TEXT_SIZE.x, CLEAR_TEXT_SIZE.y))


## 演奏畫面座標（layout.json）→ 成績畫面：0.7 倍、gauge 左上對到 GAUGE_AT
func _gauge_map(r: Rect2) -> Rect2:
	return Rect2(GAUGE_AT + (r.position - GAUGE_PLAY_AT) * GAUGE_SCALE, r.size * GAUGE_SCALE)


func _cells(out: Array[Dictionary]) -> void:
	var rel := GDIR + "Gauge_Light.png"
	if not _ok(rel):
		return
	var fill := _layout.rect("gauge_fill")
	var clear_cell := FxGauge.gauge_clear_cell(_norma)
	for i in FxGauge.lit_cells(_gauge):
		var c := FxGauge.gauge_cell(i, clear_cell, fill, GAUGE_CELL_SRC)
		out.append({"tex": rel, "dst": _gauge_map(c[0]), "src": c[1]})


func _rainbow_alpha(g: int) -> float:
	if g < RAINBOW_FROM:
		return 0.0
	var i := g - RAINBOW_FROM
	return RAINBOW_A[i] if i < RAINBOW_A.size() else 1.0


## 同 FxGauge._rainbow：第 i 格與第 i+1 格照相位小數交叉淡變，整體不透明度 a（先 i 再 i+1，疊完是 a·((1−fr)·i ＋ fr·(i+1))）
func _rainbow(out: Array[Dictionary], g: int, a: float, group: int) -> void:
	var rel := GDIR + "Rainbow.png"
	var fh := 77.0
	var p := (g - T_SCORE) / 60.0 / FxGauge.RB_FRAME_SEC
	var i := floori(p) % FxGauge.RB_FRAMES
	var fr := p - floorf(p)
	var dst := _gauge_map(Rect2(_layout.point("gauge_rainbow"), Vector2(1056, fh)))
	var a0 := 1.0 if a >= 1.0 else a * (1.0 - fr) / (1.0 - a * fr)
	for k in 2:
		var cell := group * FxGauge.RB_FRAMES + (i + k) % FxGauge.RB_FRAMES
		out.append({"tex": rel, "dst": dst, "src": Rect2(0, cell * fh, 1056, fh), "mod": Color(1, 1, 1, a0 if k == 0 else a * fr)})


# ---- 最佳牌 ----

func _plate_list(out: Array[Dictionary], g: int) -> void:
	if not _best:
		return
	if g >= PLATE_FROM:
		var dy := _plate_dy(g)
		_put(out, PLATE, Rect2(PLATE_AT + Vector2(0, dy), PLATE_SIZE), Rect2(), Color(1, 1, 1, _plate_alpha(g)))
		var mid := PLATE_AT + PLATE_SIZE / 2.0
		var fi := g - FLASH_FROM
		if fi >= 0 and fi < FLASH_A.size():
			var fsz := Vector2(444, 72)  # 黃閃單格，比牌每邊多 3.5／9px
			_put(out, PLATE_FLASH, Rect2(mid - fsz / 2.0, fsz), Rect2(), Color(1, 1, 1, FLASH_A[fi]))
		var ta := clampf((g - PLATE_TEXT_FADE_FROM) / 4.0, 0.0, 1.0)
		if ta > 0.0 and _font != null:
			out.append({"text": PLATE_TEXT, "font": _font, "size": PLATE_TEXT_SIZE, "pos": PLATE_AT + Vector2(0, dy) + PLATE_TEXT_AT,
					"color": Color(1, 1, 1, ta), "outline": PLATE_TEXT_OUTLINE, "outline_color": Color(0, 0, 0, ta)})
		# 掃光蓋在牌上的字之上（掃光會把字洗白）
		var si := g - SLASH_FROM
		if si >= 0 and si < SLASH_X.size():
			var ssz := Vector2(185, 56)
			_put(out, PLATE_SLASH, Rect2(Vector2(PLATE_AT.x + SLASH_X[si], mid.y - ssz.y / 2.0), ssz), Rect2(), Color(1, 1, 1, SLASH_A[si]))
	if g >= T_SCORE:
		_number(out, PLATE_NUM, _best_diff, DIFF_LAST_X, DIFF_PITCH, DIFF_Y, DIFF_CELL, 0, 1.0)


static func _plate_alpha(g: int) -> float:
	var i := g - PLATE_FROM
	return PLATE_A[i] if i < PLATE_A.size() else 1.0


static func _plate_dy(g: int) -> float:
	var i := g - PLATE_FROM
	return PLATE_DY[i] if i < PLATE_DY.size() else 0.0


# ---- 分數、判定數 ----

func _score_list(out: Array[Dictionary], g: int) -> void:
	if g < T_SCORE:
		return
	var i := g - T_SCORE
	var s: float = SCORE_SCALE[i] if i < SCORE_SCALE.size() else 1.0
	_number(out, SCORE, _digits_score, SCORE_LAST_X, SCORE_PITCH, SCORE_Y, SCORE_CELL, 2, s)


func _judge_list(out: Array[Dictionary], g: int) -> void:
	if g < T_SCORE:
		return
	var s := maxf(1.25 - 0.05 * (g - T_SCORE), 1.0)
	for k in JUDGE_YS.size():
		_number(out, JUDGE, _judge[k], JUDGE_LAST_X, JUDGE_PITCH, JUDGE_YS[k], JUDGE_CELL, 1, s)


## 一串靠右的數字。layers：1＝單層；2＝上下兩列（先全部的邊、再全部的字）。每格以自己的中心縮放 s
func _number(out: Array[Dictionary], rel: String, n: int, last_x: float, pitch: float, y: float, cell: Vector2, layers: int, s: float) -> void:
	if not _ok(rel):
		return
	var xs := digits_right(n, last_x, pitch)
	var text := str(maxi(n, 0))
	for layer in maxi(layers, 1):
		for i in xs.size():
			var d := text.unicode_at(i) - 48
			var r := Rect2(xs[i], y, cell.x, cell.y)
			out.append({"tex": rel, "dst": _scaled(r, s), "src": Rect2(d * cell.x, layer * cell.y, cell.x, cell.y)})


# ---- 徽章 ----

func _rank_list(out: Array[Dictionary], g: int) -> void:
	if _rank_col < 0:
		return
	var rank_ok := _ok(RANK)
	var ray_a := _poly(RANK_RAY, g)
	if ray_a > 0.0:
		_ray(out, RANK_C0, RANK_RAY_S, ray_a)
	if g < RANK_FROM:
		return
	var row := _flash_row(g)
	var src := Rect2(_rank_col * RANK_CELL.x, row * RANK_CELL.y, RANK_CELL.x, RANK_CELL.y)
	if rank_ok:
		if g < RANK_MIN_FRAME:
			for dir in RANK_SPLIT_DIRS:
				out.append(_rank_item(g, src, _rank_alpha(g), dir))
		else:
			out.append(_rank_item(g, src, 1.0))
		if g >= HALO_FROM and g < HALO_END:
			var a := HALO_A if g <= HALO_GROW_END else HALO_A * (1.0 - float(g - HALO_GROW_END) / (HALO_END - HALO_GROW_END))
			var s := _rank_s(g) + 0.2 + 0.25 * clampf(float(g - HALO_FROM) / (HALO_GROW_END - HALO_FROM), 0.0, 1.0)
			var it := _rank_item(g, Rect2(_rank_col * RANK_CELL.x, 0, RANK_CELL.x, RANK_CELL.y), a)
			it["dst"] = _scaled(Rect2(RANK_AT, RANK_CELL), s)
			it["blend"] = "add"
			out.append(it)


func _rank_item(g: int, src: Rect2, a: float, dir := Vector2.ZERO) -> Dictionary:
	var s := _rank_s(g)
	var c := RANK_C0 + dir * RANK_SPLIT * maxf(s - 0.8, 0.0)
	return {"tex": RANK, "dst": Rect2(c - RANK_CELL * s / 2.0, RANK_CELL * s), "src": src, "mod": Color(1, 1, 1, a)}


static func _rank_s(g: int) -> float:
	var i := g - RANK_FROM
	return RANK_S[i] if i < RANK_S.size() else 1.0


static func _rank_alpha(g: int) -> float:
	var i := g - RANK_FROM
	return RANK_A[i] if i < RANK_A.size() else 1.0


# ---- 王冠 ----

func _crown_list(out: Array[Dictionary], g: int) -> void:
	if _crown_col < 0:
		return
	var ray_a := _poly(CROWN_RAY, g)
	if ray_a > 0.0:
		_ray(out, CROWN_C0, minf(CROWN_RAY_S0 + CROWN_RAY_S_STEP * (g - CROWN_RAY_FROM), CROWN_RAY_S1), ray_a)
	if g < CROWN_FROM or not _ok(CROWN):
		return
	var i := g - CROWN_FROM
	var s: float = CROWN_S[i] if i < CROWN_S.size() else 1.0
	var a: float = CROWN_A[i] if i < CROWN_A.size() else 1.0
	var row := _flash_row(g)
	out.append({"tex": CROWN, "dst": Rect2(CROWN_C0 - CROWN_CELL * s / 2.0, CROWN_CELL * s),
			"src": Rect2(_crown_col * CROWN_CELL.x, row * CROWN_CELL.y, CROWN_CELL.x, CROWN_CELL.y), "mod": Color(1, 1, 1, a)})


func _ray(out: Array[Dictionary], center: Vector2, s: float, a: float) -> void:
	if not _ok(RAY):
		return
	var sz := Vector2.ONE * RAY_SIZE * s
	out.append({"tex": RAY, "dst": Rect2(center - sz / 2.0, sz), "mod": Color(1, 1, 1, a), "blend": "add"})


# ---- 共用 ----

## 閃光列：徽章與王冠的第 0–3 列（四種結果同一套）
static func _flash_row(g: int) -> int:
	if g < FLASH_ROW_FROM:
		return 0
	var m := (g - FLASH_ROW_FROM) % FLASH_ROW_PERIOD
	var k := m / FLASH_ROW_STEP + 1
	return k if k <= 3 else 0


## 折線 [f, 值]：兩點之間線性內插、第一點之前與最後一點起是 0
static func _poly(pts: Array[Vector2], g: int) -> float:
	if g < pts[0].x or g >= pts[-1].x:
		return 0.0
	for i in pts.size() - 1:
		if g < pts[i + 1].x:
			return lerpf(pts[i].y, pts[i + 1].y, (g - pts[i].x) / (pts[i + 1].x - pts[i].x))
	return 0.0


static func _scaled(r: Rect2, s: float) -> Rect2:
	return Rect2(r.get_center() - r.size * s / 2.0, r.size * s)


func _ok(rel: String) -> bool:
	return _skin != null and _skin.texture(rel) != null


## 貼圖項目；src 是空 Rect2 ＝ 整張；mod 預設白
func _put(out: Array[Dictionary], rel: String, dst: Rect2, src := Rect2(), mod := Color.WHITE) -> void:
	if not _ok(rel):
		return
	var it := {"tex": rel, "dst": dst}
	if src.size != Vector2.ZERO:
		it["src"] = src
	if mod != Color.WHITE:
		it["mod"] = mod
	out.append(it)
