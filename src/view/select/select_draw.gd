class_name SelectDraw
extends RefCounted
## 選曲畫面三層的繪製清單與點擊判定（全是 static 純函式；清單格式見 fx_component.gd 檔頭，座標 1920×1080 基準）。
## SongSelect 每幀（有變才）呼叫 genre_items／song_items／course_items 交給 DrawSurface；點擊用 hit()，跟畫法同一套幾何。
## 三個 *_items 吃動畫參數包 p（SelectAnim.params；缺的鍵用 SelectAnim.REST 補）。背景不在這三個清單裡（background_items，SongSelect 的背景層）。
##
## 幾何（data/layout.json 的 select_*）：
## - 條 938×133（Bar/N.png 原尺寸）。第 k 條（k＝條的索引 − scroll_pos，可小數）中心 y＝select_center_y＋center_offset(k)：
##   |k| ≤ 1 時線性到 ±select_center_gap，再往外每條 ListScroll.PITCH；左緣＝select_bar_x＋（|k| ≤ 1：select_center_dx×k；再往外每條 select_bar_dx）。
##   槽位只跟 k 有關，不吃展開量 e（e 只決定中間條身體的高度）。
## - 中間那條（round(scroll_pos)）的身體＝open_rect(k, p["e"])：展開量由時間決定（SelectAnim 的開闔），不跟捲動距離連動；e＝0 畫成一般的條。
##   身體上的內容：曲名／箱名 title_a（字級與基線隨 e 從條的樣子變到展開的樣子）、難度格與「音源なし」chip_a、副標 sub_a；
##   內面淡色板不淡（跟身體縮放）、左側王冠段位不淡、矩形隨 e 從閉合條的 60×60 內插到 80×80（_side_icons；閉合的曲名條也畫）；曲種箱的說明字與「全 N 曲」牌 chip_a×box_a，Box 角色圖 e×box_a（左右兩隻、pop_dx 往外滑），內面板不淡（換層中跟身體寬等比縮）。曲名層的「とじる」（第 0 條）不展開。
## - 換層（SelectAnim 的進箱／返回）：中間條（箱、曲名條或とじる）的身體寬＝BAR_W×box_w、以身體中心 x 為中心（_narrow；
##   寬 0 不畫）；鄰條（|i−中間|＝1 用 away_inner、≥2 用 away_outer）沿階梯方向往畫面外移 away×D（D＝從槽位完全出畫面的最小距離：
##   上方的條＝它的下緣 y、下方的＝1080−上緣 y；dx＝dy×select_bar_dx／PITCH；_away）。box_w＝1、away＝0 時幾何與沒有這些鍵時相同。
##   曲名條的左側王冠段位多乘 title_a、中間是とじる時它的字乘 title_a（換層中跟曲名一起淡；開闔時 title_a 恆為 1）。
## - 只算 center ± WINDOW 條（不論清單多長，項目數固定）；字寬量過的串存在 _widths（同一串不每幀重量）。
##
## 素材（Image/02.SongSelect/，皮膚模式）：
## - Bar/N（N＝曲種色 0–13，SongLibrary.bar_index）＋Bar/Overlay（淡色內框）；展開的身體＝Bar/N 上中下三段（中段拉高），
##   外框光暈＝Bar/Selected.png 的第 1 格（這張是 3 格 1008×210 直排：0 實心黃、1 黃光暈、2 白底）的九宮格（柔邊 18／22px 露在黃框外），帶 "glow": true（SongSelect 搬到光暈層，
##   脈動只改那一層的透明度 glow_a，不重建清單）；黃框＝第 0 格的九宮格（_frame9），alpha frame_a，frame_white＞0 時帶 FxWhite.FX 閃白。
##   「全 N 曲」牌不用素材：白／黑／灰色塊膠囊（"poly"，_pill）。
## - Box_Pop/N 只有左右兩隻角色（不是箱子本身）；Background/N 960 寬＝tile 鋪滿。
## - 難度面板：Difficulty_Select/Background/N、Difficulty_Select/Difficulty_Panel.png（↩ 鈕＋扳手＋5 張卡，卡寬 196、間距 215）。
## - 「自己ベスト」牌＝BestScorePanel/（Panel＋CourseSymbol＋Number 數字；難度面板的大牌加 Overlay 與四列數字、段位徽章與王冠，見 BEST_* 常數）。
##   左上的紫色統計牌是 ScorePanel.png 第 4 列＋ScorePanel_Number.png（_stat_panel，三層都畫）；難度面板背後有難度大徽章（_course_badge）。
## plain（皮膚沒有選曲素材）：同一套版面，條與卡改色塊、沒有任何 "tex"（光暈＝body.grow(PLAIN_GLOW) 的黃色塊；黃框＝body.grow(PLAIN_FRAME) 的色塊，
## 黃→白以 frame_white 插值）。
## 蓋在選曲咚醬上面的項目（統計牌、自己ベスト牌的全部項目、曲種層箱上的 Box 角色圖）帶 "front": true：SongSelect 把它們搬到咚醬層之上。
## 它們都在清單最後一段，搬上去不改變跟其他項目的相對順序（關掉咚醬時畫面逐像素相同）。

const DIR := "Image/02.SongSelect/"
const BAR_W := 938.0
const BAR_H := 133.0
## 中間那條上下各算幾條（第 ±4 條已在畫面外，幾何判斷會再略過）
const WINDOW := 4
## plain 模式的黃框：身體往外擴幾 px；光暈色塊再比它多 18（同皮膚的柔邊寬），露在框外才看得到脈動
const PLAIN_FRAME := 6.0
const PLAIN_GLOW := 24.0
const PLAIN_YELLOW := Color(1, 0.9, 0)

const MSG_EMPTY_LIST := "条件に合う曲がありません"
const MSG_EMPTY_LIB := "曲がありません。右下の「曲を追加」から zip を取り込めます"
const SEARCH_TITLE := "検索結果"
const CLOSE_TITLE := "とじる"
const NO_AUDIO := "音源なし"

const COURSES: Array[String] = ["easy", "normal", "hard", "oni", "ura"]
## 卡的格位（裏與おに共用第四格）
const COURSE_SLOT := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 3}
const COURSE_NAME := {"easy": "かんたん", "normal": "ふつう", "hard": "むずかしい", "oni": "おに", "ura": "おに（裏）"}
const COURSE_COLOR := {"easy": Color("e2412b"), "normal": Color("86b91e"), "hard": Color("3d8fa8"), "oni": Color("d0338f"), "ura": Color("6a45d8")}
## Bar/N.png 中央的顏色（plain 模式的色塊；0–13）與「とじる」
const BAR_COLORS: Array[Color] = [
	Color("e9e4dd"), Color("65d1d8"), Color("f7cb00"), Color("f38fd6"), Color("d2d4e2"), Color("cb8ceb"), Color("ee7431"),
	Color("cfd000"), Color("26cb00"), Color("7cdfc3"), Color("fcf200"), Color("3c64b6"), Color("fcf200"), Color("fcf200")]
const BACK_COLOR := Color("aa7e30")
## plain 模式的王冠字（ScoreStore.CROWNS 的順序）
const PLAIN_CROWN: Array[String] = ["", "クリア", "全連", "全良"]
const DIM := Color(0.5, 0.5, 0.5)
const INK := Color("2b1d12")
const PAPER := Color.WHITE
## 條、箱名、展開條曲名與副標、曲種說明的填色 (254,252,242)
const CREAM := Color8(254, 252, 242)

# 字級、描邊、基線
const BAR_TITLE_SIZE := 40
const BAR_TITLE_OUTLINE := 20           ## 曲名層的曲名（閉合與展開同一個）：描邊 6px
const BAR_TITLE_MAX := 720.0
const CLOSE_TITLE_OUTLINE := 10         ## とじる
const OPEN_TITLE_SIZE := 41             ## 展開條的曲名：填色高 38（閉合條也是 38）
const OPEN_TITLE_BASE := 102.0          ## 它的基線（身體上緣起算）：字頂 y 449
const OPEN_SUB_SIZE := 28
const OPEN_SUB_OUTLINE := 18            ## 副標：描邊 5.5px
const BOX_TITLE_SIZE := 54              ## 曲種層閉合箱的箱名：填色高約 48
const BOX_TITLE_BASE := 86.0            ## 它的基線（條上緣起算）
const BOX_OPEN_SIZE := 52               ## 曲種層中間箱（全開）的箱名：填色高 48
const BOX_TITLE_OUTLINE := 28           ## 曲種層箱名（閉合與中間同一個）：描邊 8.5px（出圖量到 8.0）
const EXPLAIN_OUTLINE := 18             ## 曲種層中間箱的說明字：描邊 5.5px
const PANEL_TITLE_SIZE := 56
const PANEL_SUB_SIZE := 30

# 素材格（皮膚內的像素，原尺寸）
const SEL_FRAME_H := 210.0          ## Bar/Selected.png 一格的高
const SEL_FRAME_SRC := Rect2(18, 22, 972, 166)   ## 第 0 格（實心黃）的不透明範圍
const SEL_CORNER := 44.0                         ## 它的圓角半徑（量過：上緣從 x＝44 起、左緣到第 43 列才貼邊）
## 第 1 格（黃＋柔邊光暈）整格：黃色核心和第 0 格同一個範圍（SEL_FRAME_SRC），外面是柔邊（左右 18、上下 22 的留白，alpha 3→184）。
## 九宮格四角＝柔邊＋圓角（左右 62、上下 66）1:1，核心貼齊黃框、柔邊 1:1 長在黃框外（框外約 18px 的亮暗帶）
const SEL_GLOW_SRC := Rect2(0, SEL_FRAME_H, 1008, SEL_FRAME_H)
const SEL_GLOW_PAD := Vector4(18, 22, 18, 22)    ## 左、上、右、下：柔邊比黃色核心多出的量
const OVERLAY_SRC := Rect2(70, 23, 794, 84)
const CHIP_SRC_W := 182.0           ## Difficulty_Panel.png 一格（曲名條上的難度小牌）
const CHIP_SRC_H := 90.0
const CARD_SRC_X := 265.0           ## Difficulty_Select/Difficulty_Panel.png：第一張卡的左緣、卡寬、間距
const CARD_SRC_W := 196.0
const CARD_SRC_DX := 215.0
const CARD_SRC_H := 354.0
const BACK_BTN_SRC := Rect2(0, 0, 116, 114)
## Difficulty_Level_Number.png：每格 23×28；各數字字形在格內的左緣與寬（alpha>0，量過；上緣都在第 1 列）
const LEVEL_CELL_W := 23.0
const LEVEL_CELL_H := 28.0
const LEVEL_GLYPH_X: Array[float] = [2.0, 3.0, 1.0, 2.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0]
const LEVEL_GLYPH_W: Array[float] = [20.0, 14.0, 21.0, 19.0, 22.0, 20.0, 20.0, 21.0, 21.0, 20.0]

## 自己ベスト牌：難度面板的大牌 340×190、曲名層的小牌 340×105，原點 layout 的 select_best
const BEST_SIZE := Vector2(340, 190)
const BEST_SMALL_SIZE := Vector2(340, 105)
const NUMBER_CELL := Vector2(24, 28)   ## BestScorePanel/Number.png（10 格）
const SCORE_PITCH := 20.0
const SCORE_LAST_X := 252.0            ## 分數最後一位那格的左緣（牌原點起算）
const SCORE_Y := 47.0
const TABLE_SCALE := 0.66
const TABLE_PITCH := 13.0
const TABLE_RIGHT := 153.75            ## 表格數字的字形右緣
const TABLE_Y := 79.5                  ## 第一列的字形上緣；列距 21
## Number.png 各數字字形在 24 寬格內的右緣（alpha>0，量過）。表格靠右要對字形、不是對格
const NUMBER_GLYPH_RIGHT: Array[float] = [23, 20, 24, 22, 24, 23, 23, 23, 23, 23]
## 段位徽章用 04.EnsoGame/ScoreRankSymbol（第 rank−1 格，×0.38）、王冠用 05.Result/Crown（欄 crown−1，×0.42）。這兩張不在 songselect 組：04.EnsoGame 在 enso/core、05.Result 在 result（要進 SelectChara.PREFLIGHT_GROUPS）
const RANK_TEX := "Image/04.EnsoGame/ScoreRankSymbol.png"   ## 7 格 200×200，格＝段位−1
const CROWN_TEX := "Image/05.Result/Crown.png"               ## 欄＝王冠−1（170×160），第 0 列
const BEST_RANK_RECT := Rect2(165, 84, 76, 76)
const BEST_CROWN_RECT := Rect2(239, 88, 71, 67)

## 統計牌（左上紫牌）：ScorePanel.png 第 4 列（おに＋裏）1:1 於 (15,309)；數字 ScorePanel_Number.png（10 格，每格 18×22）。
## 十格的位置：數字**置中**（不是靠右也不是靠左）、
## 位數間距 14（小於格寬 18，字形相疊）。STAT_CELLS＝「一位數時那格的左上」（絕對座標）；n 位數第 i 位的 x＝cell.x + 14·i − 7·(n−1)（三位數是外推）。
## 順序：段位 1–7（粋白銅銀、雅金粉紫、極）、王冠 1–3（clear／fc／perfect＝銀金虹）。
const STAT_SRC := Rect2(0, 800, 340, 200)
const STAT_DST := Rect2(15, 309, 340, 200)
const STAT_CELL := Vector2(18, 22)
const STAT_PITCH := 14.0
const STAT_CELLS: Array[Vector2] = [
	Vector2(100, 413), Vector2(192, 413), Vector2(290, 413),
	Vector2(100, 376), Vector2(192, 376), Vector2(290, 376),
	Vector2(290, 337),
	Vector2(100, 456), Vector2(192, 456), Vector2(290, 456),
]
## 難度 → 難度大徽章 Difficulty_Select/CourseSymbol/N.png 的編號（600×1200，上半是徽章）
const BADGE_INDEX := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 4}
const BADGE_DST := Rect2(-100, 110, 600, 600)

static var _widths: Dictionary = {}


## 第 k 條中心相對 select_center_y 的位移（分段線性、對小數 k 連續）：|k|≤1 → select_center_gap·k；|k|>1 → sign(k)·(gap ＋ PITCH·(|k|−1))
static func center_offset(layout: Layout, k: float) -> float:
	var a := absf(k)
	return signf(k) * (minf(a, 1.0) * layout.number("select_center_gap") + maxf(a - 1.0, 0.0) * ListScroll.PITCH)


## 第 k 條（沒展開）的左上角。槽位只跟 k 有關，不吃展開量。
## x＝select_bar_x ＋（|k|≤1 → select_center_dx·k；|k|>1 → sign(k)·(select_center_dx ＋ select_bar_dx·(|k|−1))）：中間↔±1 的一步比其他步多 10px
static func bar_pos(layout: Layout, k: float) -> Vector2:
	var a := absf(k)
	var dx := signf(k) * (minf(a, 1.0) * layout.number("select_center_dx") + maxf(a - 1.0, 0.0) * layout.number("select_bar_dx"))
	return Vector2(layout.number("select_bar_x") + dx,
		layout.number("select_center_y") + center_offset(layout, k) - BAR_H / 2.0)


static func bar_rect(layout: Layout, k: float) -> Rect2:
	return Rect2(bar_pos(layout, k), Vector2(BAR_W, BAR_H))


## 這首歌「現在顯示哪個難度」：歌同時有 oni 與 ura、而且篩選沒指定難度 → alt_ura 為 true 回 "ura"、否則 "oni"；其餘 → model.bar_course(sid)。
## 曲名層小牌、第四個難度格、難度面板的大小牌用它（alt_ura＝參數包的 alt_ura，SongSelect 放的是有效相）。條左端的王冠／段位不用它（icon_course，不交替）
static func shown_course(model: SelectModel, sid: int, alt_ura: bool = false) -> String:
	if model.has_oni_and_ura(sid) and str(model.filter["course"]) == "":
		return "ura" if alt_ura else "oni"
	return model.bar_course(sid)


## 中間那條展開 e 時的身體（e＝0 就是 bar_rect）：x 與寬同 bar_rect（寬不動畫），高 lerp(BAR_H, select_open.h, e)，以槽位中心上下對稱
static func open_rect(layout: Layout, k: float, e: float) -> Rect2:
	var full := layout.rect("select_open")
	var bar := bar_rect(layout, k)
	var h := lerpf(BAR_H, full.size.y, e)
	return Rect2(bar.position.x, layout.number("select_center_y") + center_offset(layout, k) - h / 2.0, bar.size.x, h)


## 難度卡（slot 0–3）
static func card_rect(layout: Layout, slot: int) -> Rect2:
	var r := layout.rect("select_card0")
	r.position.x += slot * layout.number("select_card_dx")
	return r


## 裏／おに切換鈕：第四張卡正下方
static func flip_rect(layout: Layout) -> Rect2:
	var c := card_rect(layout, 3)
	return Rect2(c.position.x, c.end.y + 10.0, c.size.x, 52.0)


## 曲種層展開的箱上面的「全 N 曲」牌（疊在上一條的下緣上；點它算點中間的箱）：569–1351 × 313–390（含端點）
static func pill_rect(body: Rect2) -> Rect2:
	return Rect2(body.get_center().x - 393.0, body.position.y - 68.0, 783.0, 78.0)


## 圓角膠囊多邊形（兩端半圓，半徑 r.size.y/2，每端 segs 段、segs＋1 個點；頂點不重複）
static func capsule(r: Rect2, segs: int = 12) -> PackedVector2Array:
	var rad := minf(r.size.x, r.size.y) / 2.0
	var cy := r.get_center().y
	var out := PackedVector2Array()
	for side in 2:
		var cx := r.end.x - rad if side == 0 else r.position.x + rad
		var a0 := -PI / 2.0 if side == 0 else PI / 2.0
		for i in segs + 1:
			var a := a0 + PI * float(i) / float(segs)
			out.append(Vector2(cx + cos(a) * rad, cy + sin(a) * rad))
	return out


## 難度大徽章的貼圖路徑；不認得的難度回 ""
static func badge_texture(course: String) -> String:
	return DIR + "Difficulty_Select/CourseSymbol/%d.png" % BADGE_INDEX[course] if BADGE_INDEX.has(course) else ""


static func big_textures(bar: int) -> PackedStringArray:
	return PackedStringArray([DIR + "Background/%d.png" % bar, DIR + "Box_Pop/%d.png" % bar,
		DIR + "Difficulty_Select/Background/%d.png" % bar])


## 曲種層的游標：model.box 不在 box_ids() 裡（-1、舊的箱、已不存在的搜尋箱）＝第一個；沒有箱回 -1
static func cursor_box(model: SelectModel) -> int:
	var ids := model.box_ids()
	if ids.is_empty():
		return -1
	return model.box if ids.has(model.box) else ids[0]


static func box_bar(lib: SongLibrary, b: int) -> int:
	if b < 0 or b >= lib.boxes.size():
		return 0
	return clampi(int(lib.boxes[b]["bar"]), 0, BAR_COLORS.size() - 1)


## 目前的曲種色（背景、角色、難度面板用；只隨模型的游標變，捲動中不換）
static func current_bar(model: SelectModel, lib: SongLibrary) -> int:
	return box_bar(lib, cursor_box(model) if model.layer == SelectModel.Layer.GENRES else model.box)


## 量字寬（同一字型、字級、字串只量一次）
static func text_width(font: Font, text: String, size: int) -> float:
	var key := "%d|%d|%s" % [font.get_instance_id(), size, text]
	var w: Variant = _widths.get(key)
	if w == null:
		if _widths.size() > 4096:
			_widths.clear()
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_widths[key] = w
	return w


## 寬度超過 max_w 時的 scale_x（≤ 1）
static func fit_scale(font: Font, text: String, size: int, max_w: float) -> float:
	var w := text_width(font, text, size)
	return 1.0 if w <= max_w or w <= 0.0 else max_w / w


## 點擊判定（p 是基準座標）。kind：""｜"bar"（捲到 index）｜"center"（進下一層）｜"close"（曲名層的とじる在中間）｜
## "card"（course）｜"flip"｜"back"（難度面板的 ↩）。e＝按下那一刻畫出來的中間條展開量（預設＝靜止）
static func hit(model: SelectModel, scroll_pos: float, layout: Layout, p: Vector2, e: float = 1.0) -> Dictionary:
	if model.layer == SelectModel.Layer.COURSES:
		return _hit_courses(model, layout, p)
	var songs := model.layer == SelectModel.Layer.SONGS
	var count := model.song_ids().size() + 1 if songs else model.box_ids().size()
	if count == 0:
		return _hit_result("", -1)
	var c := clampi(roundi(scroll_pos), 0, count - 1)
	var opens := not (songs and c == 0)
	var ck := float(c) - scroll_pos
	var crect := open_rect(layout, ck, e) if opens else bar_rect(layout, ck)
	# 「全 N 曲」牌只在展開（e＞0）時畫：e＝0 時那塊空白不算點到
	if crect.has_point(p) or (not songs and e > 0.0 and pill_rect(crect).has_point(p)):
		return _hit_result("close" if not opens else "center", c)
	for i in range(maxi(c - WINDOW, 0), mini(c + WINDOW + 1, count)):
		if i != c and bar_rect(layout, float(i) - scroll_pos).has_point(p):
			return _hit_result("bar", i)
	return _hit_result("", -1)


static func _hit_courses(model: SelectModel, layout: Layout, p: Vector2) -> Dictionary:
	if layout.rect("select_back").has_point(p):
		return _hit_result("back", -1)
	for c in model.cards():
		var slot: int = COURSE_SLOT[c]
		if card_rect(layout, slot).has_point(p):
			return _hit_result("card", slot, c)
	if model.can_flip() and flip_rect(layout).has_point(p):
		return _hit_result("flip", -1)
	return _hit_result("", -1)


static func _hit_result(kind: String, index: int, course := "") -> Dictionary:
	return {"kind": kind, "index": index, "course": course}


# ---------------------------------------------------------------- 曲種層

static func genre_items(model: SelectModel, lib: SongLibrary, scroll_pos: float, layout: Layout, font: Font, plain: bool, p: Dictionary = {}) -> Array[Dictionary]:
	var out := _genre_body(model, lib, scroll_pos, layout, font, plain, _params(p))
	_stat_panel(out, model, plain, font)   # front 段最後（Box 角色圖之後）；每條回傳路徑都要有
	return out


static func _genre_body(model: SelectModel, lib: SongLibrary, scroll_pos: float, layout: Layout, font: Font, plain: bool, p: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids := model.box_ids()
	if ids.is_empty():
		out.append_array(_center_text(font, MSG_EMPTY_LIB, Vector2(960, 560)))
		return out
	var c := clampi(roundi(scroll_pos), 0, ids.size() - 1)
	var ck := float(c) - scroll_pos
	var e := float(p["e"])
	var body := _narrow(open_rect(layout, ck, e), float(p["box_w"]))
	if e > 0.0 and body.size.x > 0.0:
		_open_glow(out, body, plain)   # 清單第一項、所有條之前（背景在下面那一層）
	for i in range(maxi(c - WINDOW, 0), mini(c + WINDOW + 1, ids.size())):
		if i == c:
			continue
		var r := _away(layout, bar_rect(layout, float(i) - scroll_pos), i - c, p)
		if _offscreen(r):
			continue
		var nb: int = ids[i]
		_bar(out, r, box_bar(lib, nb), _box_title(lib, nb), model.box_count(nb) == 0, font, plain, BOX_TITLE_SIZE, BOX_TITLE_OUTLINE, BOX_TITLE_BASE)
	if body.size.x <= 0.0:
		return out   # 換層中寬度收成 0 的箱：不畫
	# 中間的箱
	var b: int = ids[c]
	var dim := model.box_count(b) == 0
	var col := box_bar(lib, b)
	if e <= 0.0:
		_bar(out, body, col, _box_title(lib, b), dim, font, plain, BOX_TITLE_SIZE, BOX_TITLE_OUTLINE, BOX_TITLE_BASE)
		return out
	_open_body(out, body, col, dim, plain, p)
	var cx := body.get_center().x
	var a := float(p["box_a"])
	var ta_box := float(p["chip_a"]) * a   # 說明字、「全 N 曲」牌：開闔跟 chip_a、進箱跟 box_a（比身體晚淡入）
	var pill := pill_rect(body)
	if ta_box > 0.0:
		# 「全 N 曲」牌（箱的上緣上面）：色塊多邊形（皮膚裡沒有這張圖；plain 一樣）
		_pill(out, pill, ta_box)
		out.append(_fit_text(font, "全 %d 曲" % model.box_count(b), 34, cx, pill.position.y + 46.0, 700.0, _a(INK, ta_box)))
	var ta := float(p["title_a"])
	if ta > 0.0:
		# 箱名不淡、跟著上緣：字級與基線從條的樣子（e＝0）變到展開的樣子（e＝1）
		out.append(_fit_text(font, _box_title(lib, b), roundi(lerpf(BOX_TITLE_SIZE, BOX_OPEN_SIZE, e)), cx, body.position.y + lerpf(BOX_TITLE_BASE, 92.0, e),
			body.size.x - 120.0, _a(_dim(CREAM, dim), ta), BOX_TITLE_OUTLINE, _a(_dim(ink_of(col), dim), ta)))
	var bw := body.size.x / BAR_W   # 換層中的身體寬比例（box_w）：內面板等比縮（板寬／框寬恆約 0.85）
	var panel := Rect2(cx - 396.0 * bw, body.position.y + 120.0, 792.0 * bw, body.size.y - 150.0)
	if panel.size.y > 0.0:   # 身體還矮（剛開始展開、快收完）時內面板高度 ≤ 0：不畫板與說明字
		# 內面板不乘 box_a：箱子收合／長回時一直看得到
		if plain:
			out.append({"rect": panel, "color": Color(1, 1, 1, 0.45)})
		else:
			out.append({"tex": DIR + "Bar/Overlay.png", "dst": panel, "src": OVERLAY_SRC, "mod": Color(1, 1, 1, 1)})
		var lines := _explain(lib, model, b)
		var y0 := panel.get_center().y - (lines.size() - 1) * 20.0 + 11.0
		for li in lines.size():
			if ta_box <= 0.0:
				break
			out.append(_fit_text(font, lines[li], 30, cx, y0 + li * 40.0, panel.size.x - 40.0, _a(CREAM, ta_box), EXPLAIN_OUTLINE, _a(ink_of(col), ta_box)))
	if not plain and a > 0.0 and b == cursor_box(model):
		# 角色在模型的游標就是這一箱時畫（捲動中不載大圖）；展開一開始就畫、alpha＝e×box_a（alpha ≈ 展開量）。
		# 左右兩隻各畫素材的一半（x 672 切：14 張的兩隻之間都有 455–926 的空欄），pop_dx＝展開時往外滑、衝過頭再回來（右隻 +、左隻 −）
		var box := layout.rect("select_box")
		box.position.y += body.get_center().y - layout.rect("select_open").get_center().y
		var half := box.size.x / 2.0
		var dx := float(p["pop_dx"])
		var m := Color(1, 1, 1, a * e)
		for side in 2:
			var sx := half * side
			out.append({"tex": DIR + "Box_Pop/%d.png" % col, "dst": Rect2(box.position.x + sx + (dx if side == 1 else -dx), box.position.y, half, box.size.y),
				"src": Rect2(sx, 0, half, box.size.y), "mod": m, "front": true})
	return out


## 「全 N 曲」牌的外觀：白邊 → 黑框 → 淺灰 → 內面，下緣中間一個向下的小三角。a＝內容淡入的 alpha
static func _pill(out: Array[Dictionary], r: Rect2, a: float) -> void:
	out.append({"poly": capsule(r), "color": _a(Color.WHITE, a)})
	out.append({"poly": capsule(r.grow(-3.0)), "color": _a(Color.BLACK, a)})
	out.append({"poly": capsule(r.grow(-8.0)), "color": _a(Color8(214, 214, 214), a)})
	out.append({"poly": capsule(r.grow(-9.0)), "color": _a(Color8(244, 244, 244), a)})
	var cx := r.get_center().x
	var by := r.end.y
	out.append({"poly": PackedVector2Array([Vector2(cx - 16.0, by - 3.0), Vector2(cx + 16.0, by - 3.0), Vector2(cx, by + 9.0)]), "color": _a(Color.WHITE, a)})
	out.append({"poly": PackedVector2Array([Vector2(cx - 11.0, by - 3.0), Vector2(cx + 11.0, by - 3.0), Vector2(cx, by + 6.0)]), "color": _a(Color.BLACK, a)})


static func _box_title(lib: SongLibrary, b: int) -> String:
	if b == SelectModel.SEARCH_BOX:
		return SEARCH_TITLE
	return str(lib.boxes[b]["title"]) if b >= 0 and b < lib.boxes.size() else ""


static func _explain(lib: SongLibrary, model: SelectModel, b: int) -> PackedStringArray:
	if b == SelectModel.SEARCH_BOX:
		return PackedStringArray(["「%s」の検索結果" % String(model.filter["text"]).strip_edges()])
	if b < 0 or b >= lib.boxes.size():
		return PackedStringArray()
	var ex: PackedStringArray = lib.boxes[b]["explain"]
	return ex


# ---------------------------------------------------------------- 曲名層

static func song_items(model: SelectModel, lib: SongLibrary, scroll_pos: float, layout: Layout, font: Font, plain: bool, p: Dictionary = {}) -> Array[Dictionary]:
	var q := _params(p)
	var out: Array[Dictionary] = []
	var ids := model.song_ids()
	var count := ids.size() + 1
	var c := clampi(roundi(scroll_pos), 0, count - 1)
	var ck := float(c) - scroll_pos
	var e := float(q["e"])
	var w := float(q["box_w"])
	var body := _narrow(open_rect(layout, ck, e), w)
	if c != 0 and e > 0.0 and body.size.x > 0.0:
		_open_glow(out, body, plain)   # 清單第一項、所有條之前（背景在下面那一層）
	for i in range(maxi(c - WINDOW, 0), mini(c + WINDOW + 1, count)):
		if i == c:
			continue
		var r := _away(layout, bar_rect(layout, float(i) - scroll_pos), i - c, q)
		if not _offscreen(r):
			_song_bar(out, model, lib, ids, i, r, font, plain)
	if c == 0:
		var close := _narrow(bar_rect(layout, ck), w)
		if close.size.x > 0.0:
			_song_bar(out, model, lib, ids, 0, close, font, plain, float(q["title_a"]))
		_stat_panel(out, model, plain, font)
	else:
		if body.size.x <= 0.0:
			pass   # 換層中寬度收成 0：不畫
		elif e <= 0.0:
			_song_bar(out, model, lib, ids, c, body, font, plain)
		else:
			_open_song(out, model, lib, ids[c - 1], body, e, font, plain, q, bool(q["alt_ura"]))
		_stat_panel(out, model, plain, font)
		_best_small(out, model, ids[c - 1], layout, font, plain, bool(q["alt_ura"]), float(q["best_a"]))
	if ids.is_empty():
		out.append_array(_center_text(font, MSG_EMPTY_LIST, Vector2(960, 640)))
	for it in out:
		if not it.get("front", false):
			_fade_item(it, float(q["list_a"]))   # 開難度面板／返回：清單淡出入（統計牌、小牌不跟）
	return out


## close_a：とじる（i＝0）的字的 alpha（中間是とじる時＝title_a）
static func _song_bar(out: Array[Dictionary], model: SelectModel, lib: SongLibrary, ids: Array[int], i: int, r: Rect2, font: Font, plain: bool,
		close_a := 1.0) -> void:
	if i == 0:
		if plain:
			out.append({"rect": r.grow_individual(0, -8, 0, -8), "color": BACK_COLOR})
		else:
			out.append({"tex": DIR + "Bar/Back.png", "dst": r})
			out.append({"tex": DIR + "Bar/Overlay.png", "dst": r})
		if close_a > 0.0:
			out.append(_fit_text(font, CLOSE_TITLE, BAR_TITLE_SIZE, r.get_center().x, r.position.y + 81.0, BAR_TITLE_MAX,
				_a(INK, close_a), CLOSE_TITLE_OUTLINE, _a(PAPER, close_a)))
		return
	var sid: int = ids[i - 1]
	var s: Dictionary = lib.songs[sid]
	_bar(out, r, box_bar(lib, int(s["box"])), _song_title(s), not s["has_audio"], font, plain)
	if s["has_audio"]:
		_side_icons(out, model, sid, r, 0.0, plain, font)


static func _song_title(s: Dictionary) -> String:
	var t: String = s["title"]
	return t if t != "" else String(s["path"]).get_file().get_basename()


## 展開（e＞0）的中間曲名條：p＝參數包（chip_a 難度格・音源なし；sub_a 副標；title_a 曲名）。內面淡色板不淡（跟身體縮放），
## 左側王冠段位不淡、隨 e 縮放（_side_icons），換層中乘 title_a
static func _open_song(out: Array[Dictionary], model: SelectModel, lib: SongLibrary, sid: int, body: Rect2, e: float, font: Font, plain: bool,
		p: Dictionary, alt_ura := false) -> void:
	var s: Dictionary = lib.songs[sid]
	var dim: bool = not s["has_audio"]
	_open_body(out, body, box_bar(lib, int(s["box"])), dim, plain, p)
	var a := float(p["chip_a"])
	var cx := body.get_center().x
	var y := body.position.y
	var bw := body.size.x / BAR_W
	var inner := Rect2(cx - 400.0 * bw, y + 22.0, 800.0 * bw, body.size.y - 44.0)   # 換層中跟身體等比縮（板寬／框寬約 0.85）
	if inner.size.x <= 0.0:
		pass
	elif plain:
		out.append({"rect": inner, "color": Color(1, 1, 1, 0.3)})
	else:
		out.append({"tex": DIR + "Bar/Overlay.png", "dst": inner, "src": OVERLAY_SRC, "mod": _dim(Color.WHITE, dim)})
	var ink := ink_of(box_bar(lib, int(s["box"])))
	var ta := float(p["title_a"])
	if ta > 0.0:
		# 曲名不淡、跟著上緣：字級與基線從條的樣子（e＝0）變到展開的樣子（e＝1）
		out.append(_fit_text(font, _song_title(s), roundi(lerpf(BAR_TITLE_SIZE, OPEN_TITLE_SIZE, e)), cx, y + lerpf(81.0, OPEN_TITLE_BASE, e), body.size.x - 220.0,
			_a(_dim(CREAM, dim), ta), BAR_TITLE_OUTLINE, _a(_dim(ink, dim), ta)))
	var sa := float(p["sub_a"])
	var sub := LoadCard.clean_subtitle(str(s["subtitle"]))
	if sub != "" and sa > 0.0:
		out.append(_fit_text(font, sub, OPEN_SUB_SIZE, cx, y + 136.0, body.size.x - 220.0, _a(_dim(CREAM, dim), sa), OPEN_SUB_OUTLINE, _a(_dim(ink, dim), sa)))
	# 左側：有成績（王冠或段位＞0）的最高難度的王冠與段位（_side_icons：e＝1 時 80×80 1:1 於身體 (+2,+5)／(+2,+77)）；換層中跟曲名一起淡（title_a）。
	# 沒音檔的歌在這一欄標「音源なし」、不畫圖示（曲名置中、最寬到 body.x+110，不會疊到）
	if not dim:
		_side_icons(out, model, sid, body, e, plain, font, ta)
	if a <= 0.0:
		return
	if dim:
		out.append(_fit_text(font, NO_AUDIO, 26, body.position.x + 60.0, y + 52.0, 96.0, _a(Color("c0202a"), a), 8, _a(PAPER, a)))
	# 難度格：固定 4 格（easy／normal／hard／oni；歌沒有 oni 但有 ura 時第四格是 ura）。歌沒有的難度照畫、壓暗
	var cs: Dictionary = s["courses"]
	var shown := shown_course(model, sid, alt_ura)
	var slots: Array[String] = ["easy", "normal", "hard", shown if shown == "oni" or shown == "ura" else ("oni" if cs.has("oni") or not cs.has("ura") else "ura")]
	for j in slots.size():
		var c: String = slots[j]
		var has := cs.has(c)
		var chip := Rect2(body.position.x + 103.0 + CHIP_SRC_W * j, y + 189.0, CHIP_SRC_W, CHIP_SRC_H)
		var m := _a(_dim(Color.WHITE, dim or not has), a)
		if plain:
			out.append({"rect": chip, "color": _a(_dim(COURSE_COLOR[c], dim or not has), a)})
			out.append(_fit_text(font, COURSE_NAME[c], 22, chip.position.x + 54.0, chip.position.y + 77.0, 100.0, m))
		else:
			out.append({"tex": DIR + "Difficulty_Panel.png", "dst": chip, "src": Rect2(CHIP_SRC_W * COURSES.find(c), 0, CHIP_SRC_W, CHIP_SRC_H), "mod": m})
		if not has:
			continue
		out.append(_fit_text(font, "%d" % int(cs[c]["level"]), 34, chip.position.x + 150.0, chip.position.y + 62.0, 54.0, m, 6, _a(INK, a)))
		if cs[c]["branch"]:
			_branch(out, Rect2(chip.end.x - 28.0, chip.position.y - 14.0, 28.0, 28.0), plain, font, a)


## 左側「自己ベスト」小牌（曲名層：shown_course 的最佳分數；沒紀錄畫 0）
## a＝整張小牌的不透明度（best_a；難度面板開關時與大牌交叉淡）
static func _best_small(out: Array[Dictionary], model: SelectModel, sid: int, layout: Layout, font: Font, plain: bool, alt_ura := false, a := 1.0) -> void:
	var start := out.size()
	var c := shown_course(model, sid, alt_ura)
	var rec := model.record_of(sid, c)
	var r := Rect2(layout.point("select_best"), BEST_SMALL_SIZE)
	if plain:
		out.append({"rect": r, "color": Color(1, 0.95, 0.75)})
		out.append(_fit_text(font, "自己ベスト", 22, r.get_center().x, r.position.y + 30.0, 200.0, INK))
	else:
		out.append({"tex": DIR + "BestScorePanel/Panel.png", "dst": r})
	_best_head(out, r, c, int(rec.get("score", 0)), plain, font)
	_fade(out, start, a)
	_mark_front(out, start)


# ---------------------------------------------------------------- 難度面板

## p＝參數包（SelectAnim.params）：panel_a（大框、曲名、副標、卡、↩、おに⇄裏鈕）、badge_a（大徽章，只用它）、badge_white（大徽章上疊的白剪影，
## 決定開打）、card_white（選中卡黃底閃白的量；卡片本體不變）、cursor_a／cursor_dy（選中卡黃底、1P；
## 不再乘 panel_a：返回時兩者同值，乘起來會淡成平方）、best_big／best_a（大牌 best_big·best_a；best_big＜1 時同位置再畫小牌 (1−best_big)·best_a）
static func course_items(model: SelectModel, lib: SongLibrary, layout: Layout, font: Font, plain: bool, p: Dictionary = {}) -> Array[Dictionary]:
	var q := _params(p)
	var pa := float(q["panel_a"])
	var out: Array[Dictionary] = []
	var bar := current_bar(model, lib)
	if model.song < 0:
		_stat_panel(out, model, plain, font)
		return out
	var s: Dictionary = lib.songs[model.song]
	_course_badge(out, model, plain, float(q["badge_a"]), float(q["badge_white"]))   # 背景之後、面板大框之前
	var n0 := out.size()
	var panel := layout.rect("select_panel")
	if plain:
		out.append({"rect": panel, "color": BAR_COLORS[bar].darkened(0.2)})
		out.append({"rect": Rect2(panel.position + Vector2(30, 26), Vector2(panel.size.x - 60, 186)), "color": Color(1, 1, 1, 0.4)})
	else:
		out.append({"tex": DIR + "Difficulty_Select/Background/%d.png" % bar, "dst": panel})
	var tp := layout.point("select_title")
	out.append(_fit_text(font, _song_title(s), PANEL_TITLE_SIZE, tp.x, tp.y, panel.size.x - 160.0, Color.WHITE, 12, Color.BLACK))
	var sub := LoadCard.clean_subtitle(str(s["subtitle"]))
	if sub != "":
		var sp := layout.point("select_subtitle")
		out.append(_fit_text(font, sub, PANEL_SUB_SIZE, sp.x, sp.y, panel.size.x - 160.0, Color.WHITE, 8, Color.BLACK))
	# ↩ 鈕
	var back := layout.rect("select_back")
	if plain:
		out.append({"rect": back, "color": Color("c98a4a")})
		out.append(_fit_text(font, "↩", 60, back.get_center().x, back.position.y + 74.0, back.size.x - 10.0, PAPER))
	else:
		out.append({"tex": DIR + "Difficulty_Select/Difficulty_Panel.png", "dst": back, "src": BACK_BTN_SRC})
	_fade(out, n0, pa)
	# 卡
	var cs: Dictionary = s["courses"]
	for c in model.cards():
		var cr := card_rect(layout, COURSE_SLOT[c])
		var u0 := out.size()
		if c == model.course:
			# 選中卡的黃底：Cursor_Effect 第 0 格的不透明部分，墊在那張卡後面（plain＝同一塊黃色塊）。
			# 決定開打時閃白 card_white（閃的是黃框）：FxWhite 的約定 w 放 mod.rgb、帶 fx；w＝0 不帶 fx。plain＝黃→白插值
			# 216×374＝外框（第 0 格不透明 216×388，縱向壓到 374，刻意的）
			var under := Rect2(cr.position - Vector2(10, 10), Vector2(216, 374))
			var cw := float(q["card_white"])
			if plain:
				out.append({"rect": under, "color": Color("ffe600").lerp(Color.WHITE, cw)})
			elif cw > 0.0:
				out.append({"tex": DIR + "Difficulty_Select/Cursor_Effect.png", "dst": under, "src": Rect2(12, 6, 216, 388),
					"mod": Color(cw, cw, cw, 1.0), "fx": FxWhite.FX})
			else:
				out.append({"tex": DIR + "Difficulty_Select/Cursor_Effect.png", "dst": under, "src": Rect2(12, 6, 216, 388)})
		_fade(out, u0, float(q["cursor_a"]))
		var c0 := out.size()
		_card(out, model, c, int(cs[c]["level"]), bool(cs[c]["branch"]), cr, font, plain)
		_fade(out, c0, pa)
	var f0 := out.size()
	if model.can_flip():
		var fr := flip_rect(layout)
		var ura := model.course == "ura" or (model.cards().size() > 0 and model.cards()[-1] == "ura")
		out.append({"rect": fr, "color": COURSE_COLOR["ura" if ura else "oni"].darkened(0.15)})
		out.append(_fit_text(font, "裏 ⇄ おに" if ura else "おに ⇄ 裏", 30, fr.get_center().x, fr.position.y + 37.0, fr.size.x - 16.0, PAPER, 6, INK))
	_fade(out, f0, pa)
	# 游標（1P 牌；黃底在卡的迴圈裡）
	if COURSE_SLOT.has(model.course) and model.cards().has(model.course):
		var p0 := out.size()
		var cr := card_rect(layout, COURSE_SLOT[model.course])
		var pin := Rect2(cr.get_center().x - 68.0, cr.position.y - 93.0 + float(q["cursor_dy"]), 136.0, 130.0)
		if plain:
			out.append({"rect": Rect2(pin.position + Vector2(28, 30), Vector2(80, 56)), "color": Color("e2412b")})
			out.append(_fit_text(font, "1P", 40, pin.get_center().x, pin.position.y + 74.0, 76.0, PAPER))
		else:
			out.append({"tex": DIR + "Difficulty_Select/Player_Cursor.png", "dst": pin, "src": Rect2(0, 0, 136, 130)})
		_fade(out, p0, float(q["cursor_a"]))
	_stat_panel(out, model, plain, font)
	var bb := float(q["best_big"])
	var ba := float(q["best_a"])
	_best_panel(out, model, layout, font, plain, bb * ba, bool(q["alt_ura"]))
	if bb < 1.0:
		# 同一個位置：進場時小牌淡出、大牌淡入。小牌畫 shown_course（曲名層條上顯示的難度：篩選的或最高的；有おに與裏、沒篩選時照 alt_ura 交替），
		# 不跟游標在かんたん～むずかしい：交叉淡換就是換內容的時刻，換成大牌的（游標的）難度。
		# 吃 alt_ura（有效相）：會交替時同一幀小牌與大牌同一相（2026-12-07 起不再「跟游標所在難度」）
		_best_small(out, model, model.song, layout, font, plain, bool(q["alt_ura"]), (1.0 - bb) * ba)
	return out


static func _card(out: Array[Dictionary], model: SelectModel, c: String, level: int, branch: bool, r: Rect2, font: Font, plain: bool) -> void:
	if plain:
		out.append({"rect": r, "color": COURSE_COLOR[c]})
		out.append(_fit_text(font, COURSE_NAME[c], 30, r.get_center().x, r.position.y + 220.0, r.size.x - 16.0, PAPER, 6, INK))
		out.append(_fit_text(font, "★%d" % level, 34, r.position.x + 100.0, r.position.y + 282.0, 80.0, PAPER, 8, INK))
	else:
		out.append({"tex": DIR + "Difficulty_Select/Difficulty_Panel.png", "dst": r,
			"src": Rect2(CARD_SRC_X + CARD_SRC_DX * COURSES.find(c), 1, CARD_SRC_W, CARD_SRC_H)})
		_level_number(out, level, r.position.x + 113.0, r.position.y + 252.0)
	# 星列：16×16 1:1，中心 (卡.x＋30.5＋15i, 卡.y＋292)
	for i in mini(level, 10):
		var st := Rect2(r.position.x + 22.5 + 15.0 * i, r.position.y + 284.0, 16.0, 16.0)
		if plain:
			out.append({"rect": st, "color": Color("ffe600")})
		else:
			out.append({"tex": DIR + "Difficulty_Select/Difficulty_Level_Star.png", "dst": st})
	var rec := model.record_of(model.song, c)
	var crown := ScoreStore.CROWNS.find(str(rec.get("crown", ""))) if not rec.is_empty() else 0
	if crown > 0 or not plain:
		_cell(out, Rect2(r.position.x + 15.0, r.position.y + 20.0, 50.0, 40.0), "Difficulty_Select/Crown.png", 50.0, 40.0, crown, plain, font)
	var rank := ScoreStore.rank_of(rec) if not rec.is_empty() else 0
	if rank > 0:
		_cell(out, Rect2(r.position.x + 52.0, r.position.y + 20.0, 50.0, 40.0), "Difficulty_Select/ScoreRank.png", 50.0, 40.0, rank - 1, plain, font)
	if branch:
		_branch(out, Rect2(r.end.x - 42.0, r.position.y + 10.0, 32.0, 32.0), plain, font)


## 卡上的 ★ 數字（Difficulty_Level_Number.png：10 格白字，每格 23×28）：整串字形以 cx 置中、字形上緣在 top，相鄰字形之間 1px
static func _level_number(out: Array[Dictionary], level: int, cx: float, top: float) -> void:
	var digits := str(maxi(level, 0))
	var total := float(digits.length() - 1)
	for ch in digits:
		total += LEVEL_GLYPH_W[int(ch)]
	var x := cx - total / 2.0
	for ch in digits:
		var d := int(ch)
		out.append({"tex": DIR + "Difficulty_Select/Difficulty_Level_Number.png", "dst": Rect2(x - LEVEL_GLYPH_X[d], top - 1.0, LEVEL_CELL_W, LEVEL_CELL_H),
			"src": Rect2(LEVEL_CELL_W * d, 0, LEVEL_CELL_W, LEVEL_CELL_H)})
		x += LEVEL_GLYPH_W[d] + 1.0


## 難度大徽章（難度面板背後，游標那個難度）：上半 600×600 1:1、不透明度 a（平時 0.5）。plain＝同範圍的難度色塊。
## white＞0（決定開打）：上面再疊下半格的白剪影，alpha＝white（不乘 a：white 峰值 .99 時徽章本身還是 0.45）；plain＝白色塊
static func _course_badge(out: Array[Dictionary], model: SelectModel, plain: bool, a: float, white := 0.0) -> void:
	var tex := badge_texture(model.course)
	if tex == "":
		return
	if plain:
		out.append({"rect": BADGE_DST, "color": _a(COURSE_COLOR[model.course], a)})
		if white > 0.0:
			out.append({"rect": BADGE_DST, "color": Color(1, 1, 1, white)})
	else:
		out.append({"tex": tex, "dst": BADGE_DST, "src": Rect2(0, 0, 600, 600), "mod": Color(1, 1, 1, a)})
		if white > 0.0:
			out.append({"tex": tex, "dst": BADGE_DST, "src": Rect2(0, 600, 600, 600), "mod": Color(1, 1, 1, white)})


## 左上的統計牌（三層都畫、front）：おに＋裏的段位（粋雅極）與王冠（銀金虹）累計筆數，0 也畫「0」
static func _stat_panel(out: Array[Dictionary], model: SelectModel, plain: bool, font: Font) -> void:
	var start := out.size()
	if plain:
		out.append({"rect": STAT_DST, "color": Color(0.35, 0.2, 0.55, 0.9)})
	else:
		out.append({"tex": DIR + "ScorePanel.png", "dst": STAT_DST, "src": STAT_SRC})
	var st := model.score_stats()
	var counts := PackedInt32Array(st["rank"])
	counts.append_array(st["crown"])
	for i in counts.size():
		var txt := str(counts[i])
		var cell := STAT_CELLS[i]
		if plain:
			out.append(_fit_text(font, txt, 22, cell.x + STAT_CELL.x / 2.0, cell.y + 19.0, 60.0, Color.WHITE, 4, INK))
			continue
		for j in txt.length():
			var x := cell.x + STAT_PITCH * j - STAT_PITCH / 2.0 * (txt.length() - 1)
			out.append({"tex": DIR + "ScorePanel_Number.png", "dst": Rect2(x, cell.y, STAT_CELL.x, STAT_CELL.y),
				"src": Rect2(STAT_CELL.x * txt[j].to_int(), 0, STAT_CELL.x, STAT_CELL.y)})
	_mark_front(out, start)


## 左側成績牌（難度面板）：顯示的難度的紀錄。沒紀錄＝分數與四列都畫 0、沒有徽章王冠。
## 顯示的難度（2026-12-07，交替）：兩相歌（shown_course 兩相不同）而且游標在おに或裏 → shown_course(alt_ura)；其餘 → 游標的難度（model.course）
static func _best_panel(out: Array[Dictionary], model: SelectModel, layout: Layout, font: Font, plain: bool, a := 1.0, alt_ura := false) -> void:
	var start := out.size()
	var c := model.course
	if (c == "oni" or c == "ura") and shown_course(model, model.song, true) != shown_course(model, model.song, false):
		c = shown_course(model, model.song, alt_ura)
	var rec := model.record_of(model.song, c)
	var r := Rect2(layout.point("select_best"), BEST_SIZE)
	if plain:
		out.append({"rect": r, "color": Color(1, 0.95, 0.75)})
		out.append(_fit_text(font, "自己ベスト", 22, r.get_center().x, r.position.y + 30.0, 200.0, INK))
	else:
		# Panel 340×105：上 46 與下 47 行 1:1、中間 12 行拉成 97
		var p := DIR + "BestScorePanel/Panel.png"
		out.append({"tex": p, "dst": Rect2(r.position, Vector2(340, 46)), "src": Rect2(0, 0, 340, 46)})
		out.append({"tex": p, "dst": Rect2(r.position.x, r.position.y + 46.0, 340, 97), "src": Rect2(0, 46, 340, 12)})
		out.append({"tex": p, "dst": Rect2(r.position.x, r.position.y + 143.0, 340, 47), "src": Rect2(0, 58, 340, 47)})
	_best_head(out, r, c, int(rec.get("score", 0)), plain, font)
	var labels := ["良", "可", "不可", "連打数"]
	var keys := ["good", "ok", "bad", "roll"]
	if not plain:
		out.append({"tex": DIR + "BestScorePanel/Overlay.png", "dst": Rect2(r.position + Vector2(30, 78), Vector2(130, 84))})
	for i in labels.size():
		var v := int(rec.get(keys[i], 0))
		if plain:
			var base := r.position.y + 96.0 + 21.0 * i
			out.append(_left_text(font, labels[i], 17, r.position.x + 36.0, base, INK))
			out.append(_right_text(font, "%d" % v, 19, r.position.x + 152.0, base, INK))
		else:
			var last := str(maxi(v, 0))[-1].to_int()
			_digits(out, v, r.position.x + TABLE_RIGHT - NUMBER_GLYPH_RIGHT[last] * TABLE_SCALE, r.position.y + TABLE_Y + 21.0 * i, TABLE_SCALE, TABLE_PITCH)
	_best_badges(out, r, rec, plain, font)
	_fade(out, start, a)
	_mark_front(out, start)


## 大小牌共用：難度圖示與分數（沒紀錄 score＝0 也畫）
static func _best_head(out: Array[Dictionary], r: Rect2, c: String, score: int, plain: bool, font: Font) -> void:
	_course_symbol(out, Rect2(r.position + Vector2(38, 38), Vector2(54, 40)), c, plain, font)
	if plain:
		out.append(_right_text(font, "%d" % score, 32, r.position.x + 276.0, r.position.y + 80.0, INK))
	else:
		_digits(out, score, r.position.x + SCORE_LAST_X, r.position.y + SCORE_Y, 1.0, SCORE_PITCH)


## Number.png 的數字：value 十進位逐位，最後一位那格左緣 last_x、格上緣 y，每位間距 pitch，縮放 scale
static func _digits(out: Array[Dictionary], value: int, last_x: float, y: float, scale: float, pitch: float) -> void:
	var txt := str(maxi(value, 0))
	for i in txt.length():
		var d := txt[i].to_int()
		out.append({"tex": DIR + "BestScorePanel/Number.png", "dst": Rect2(last_x - pitch * (txt.length() - 1 - i), y, NUMBER_CELL.x * scale, NUMBER_CELL.y * scale),
			"src": Rect2(NUMBER_CELL.x * d, 0, NUMBER_CELL.x, NUMBER_CELL.y)})


## 大牌右側的段位徽章與王冠（有紀錄、段位／王冠 > 0 才畫；素材見常數處）
static func _best_badges(out: Array[Dictionary], r: Rect2, rec: Dictionary, plain: bool, font: Font) -> void:
	if rec.is_empty():
		return
	var rank := ScoreStore.rank_of(rec)
	var crown := ScoreStore.CROWNS.find(str(rec.get("crown", "")))
	var rr := Rect2(r.position + BEST_RANK_RECT.position, BEST_RANK_RECT.size)
	var cr := Rect2(r.position + BEST_CROWN_RECT.position, BEST_CROWN_RECT.size)
	if rank > 0:
		if plain:
			out.append(_fit_text(font, "段%d" % rank, 30, rr.get_center().x, rr.get_center().y + 10.0, rr.size.x, Color(1, 0.9, 0.3), 6, INK))
		else:
			out.append({"tex": RANK_TEX, "dst": rr, "src": Rect2(200.0 * (rank - 1), 0, 200, 200)})
	if crown > 0:
		if plain:
			out.append(_fit_text(font, PLAIN_CROWN[crown], 24, cr.get_center().x, cr.get_center().y + 8.0, cr.size.x + 10.0, Color(1, 0.9, 0.3), 6, INK))
		else:
			out.append({"tex": CROWN_TEX, "dst": cr, "src": Rect2(170.0 * (crown - 1), 0, 170, 160)})


## out[start:] 標成蓋在咚醬上面（檔頭）
static func _mark_front(out: Array[Dictionary], start: int) -> void:
	for i in range(start, out.size()):
		out[i]["front"] = true


# ---------------------------------------------------------------- 共用畫法

static func _offscreen(r: Rect2) -> bool:
	return r.end.y < 0.0 or r.position.y > 1080.0


## 背景（SongSelect 的背景層；不在三個 *_items 裡）：Background/N 960 寬 1:1 鋪、往左捲 offset px（0 ≤ offset < 960，鋪 2880 寬蓋滿 1920）；
## plain＝全螢幕色塊（不捲）
static func background_items(bar: int, plain: bool, offset: float) -> Array[Dictionary]:
	if plain:
		return [{"rect": Rect2(0, 0, 1920, 1080), "color": BAR_COLORS[bar].darkened(0.55)}]
	return [{"tex": DIR + "Background/%d.png" % bar, "dst": Rect2(-offset, 0, 2880, 1080), "tile": true}]


## 參數包補齊（缺的鍵＝SelectAnim.REST：靜止、全開）
static func _params(p: Dictionary) -> Dictionary:
	var q := SelectAnim.REST.duplicate()
	q.merge(p, true)
	return q


## 換層：中間條的身體收成寬 BAR_W×w（以身體中心 x 為中心；w ≥ 1 原樣）
static func _narrow(r: Rect2, w: float) -> Rect2:
	if w >= 1.0:
		return r
	var nw := r.size.x * maxf(w, 0.0)
	return Rect2(r.get_center().x - nw / 2.0, r.position.y, nw, r.size.y)


## 換層：離中間 di 條（≠0）的條沿階梯方向往畫面外移（檔頭；away 0 原樣）
static func _away(layout: Layout, r: Rect2, di: int, p: Dictionary) -> Rect2:
	var a := float(p["away_inner"] if absi(di) == 1 else p["away_outer"])
	if a == 0.0:
		return r
	var dy := a * (-r.end.y if di < 0 else 1080.0 - r.position.y)
	return Rect2(r.position + Vector2(dy * layout.number("select_bar_dx") / ListScroll.PITCH, dy), r.size)


## 沒展開的條：底＋淡色內框＋置中的名字（塞進條內）。size／outline／base＝字級、描邊、基線（條上緣起算）：曲名層用預設，曲種層的箱傳 BOX_TITLE_*
static func _bar(out: Array[Dictionary], r: Rect2, bar: int, title: String, dim: bool, font: Font, plain: bool,
		size := BAR_TITLE_SIZE, outline := BAR_TITLE_OUTLINE, base := 81.0) -> void:
	if plain:
		out.append({"rect": r.grow_individual(0, -8, 0, -8), "color": _dim(BAR_COLORS[bar], dim)})
	else:
		var m := _dim(Color.WHITE, dim)
		out.append({"tex": DIR + "Bar/%d.png" % bar, "dst": r, "mod": m})
		out.append({"tex": DIR + "Bar/Overlay.png", "dst": r, "mod": m})
	out.append(_fit_text(font, title, size, r.position.x + BAR_W / 2.0, r.position.y + base, BAR_TITLE_MAX,
		_dim(CREAM, dim), outline, _dim(ink_of(bar), dim)))


## 展開的外光暈：Selected 第 1 格的九宮格（SEL_GLOW_*），黃色核心貼齊黃框、柔邊露在框外；每項帶 "glow"（SongSelect 搬到光暈層；
## 透明度＝那一層的 modulate＝glow_a，項目本身不透明）。清單最前面一段、所有條之前
static func _open_glow(out: Array[Dictionary], body: Rect2, plain: bool) -> void:
	if plain:
		out.append({"rect": body.grow(PLAIN_GLOW), "color": PLAIN_YELLOW, "glow": true})
		return
	var p := SEL_GLOW_PAD
	var c := SEL_CORNER
	_slice9(out, _frame_outer(body).grow_individual(p.x, p.y, p.z, p.w), SEL_GLOW_SRC, Vector4(p.x + c, p.y + c, p.z + c, p.w + c), Color.WHITE, "", true)


## 展開的身體：黃框（Selected 第 0 格九宮格；alpha frame_a、frame_white＞0 閃白）＋Bar/N 上中下三段
static func _open_body(out: Array[Dictionary], body: Rect2, bar: int, dim: bool, plain: bool, p: Dictionary) -> void:
	var m := _dim(Color.WHITE, dim)
	var fa := float(p["frame_a"])
	var w := float(p["frame_white"])
	if plain:
		if fa > 0.0:
			out.append({"rect": body.grow(PLAIN_FRAME), "color": _a(PLAIN_YELLOW.lerp(Color.WHITE, w), fa)})
		out.append({"rect": body, "color": _dim(BAR_COLORS[bar], dim)})
		return
	if fa > 0.0:
		# FxWhite 的約定：閃的時候 w 放 mod.rgb、帶 fx；不閃（w＝0）不帶 fx、mod＝白
		_frame9(out, _frame_outer(body), Color(w, w, w, fa) if w > 0.0 else Color(1, 1, 1, fa), FxWhite.FX if w > 0.0 else "")
	var t := DIR + "Bar/%d.png" % bar
	var cap := 50.0
	out.append({"tex": t, "dst": Rect2(body.position, Vector2(body.size.x, cap)), "src": Rect2(0, 0, BAR_W, cap), "mod": m})
	out.append({"tex": t, "dst": Rect2(body.position.x, body.position.y + cap, body.size.x, body.size.y - cap * 2.0), "src": Rect2(0, cap, BAR_W, BAR_H - cap * 2.0), "mod": m})
	out.append({"tex": t, "dst": Rect2(body.position.x, body.end.y - cap, body.size.x, cap), "src": Rect2(0, BAR_H - cap, BAR_W, cap), "mod": m})


## 黃框的外緣（身體 grow 19／18／15／15）
static func _frame_outer(body: Rect2) -> Rect2:
	return body.grow_individual(19, 18, 15, 15)


## Selected 第 0 格（實心黃）的九宮格：src 用不透明範圍 SEL_FRAME_SRC，四角 SEL_CORNER×SEL_CORNER 1:1，四邊與中央拉伸到 outer。fx 非空＝每格帶 "fx"
static func _frame9(out: Array[Dictionary], outer: Rect2, mod: Color, fx := "") -> void:
	var c := SEL_CORNER
	_slice9(out, outer, SEL_FRAME_SRC, Vector4(c, c, c, c), mod, fx)


## Bar/Selected.png 的九宮格：src 範圍 s、四角（左、上、右、下）k 1:1，四邊與中央拉伸到 outer。fx 非空＝每格帶 "fx"；glow＝每格帶 "glow"
static func _slice9(out: Array[Dictionary], outer: Rect2, s: Rect2, k: Vector4, mod: Color, fx := "", glow := false) -> void:
	var xs := [outer.position.x, outer.position.x + k.x, outer.end.x - k.z, outer.end.x]
	var ys := [outer.position.y, outer.position.y + k.y, outer.end.y - k.w, outer.end.y]
	var sxs := [s.position.x, s.position.x + k.x, s.end.x - k.z, s.end.x]
	var sys := [s.position.y, s.position.y + k.y, s.end.y - k.w, s.end.y]
	for j in 3:
		for i in 3:
			var it := {"tex": DIR + "Bar/Selected.png", "dst": Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]),
				"src": Rect2(sxs[i], sys[j], sxs[i + 1] - sxs[i], sys[j + 1] - sys[j]), "mod": mod}
			if fx != "":
				it["fx"] = fx
			if glow:
				it["glow"] = true
			out.append(it)


## 條左端畫的王冠與段位：依 裏＞おに＞むずかしい＞ふつう＞かんたん，取第一個「王冠＞0 或段位＞0」的難度（有成績的最高難度；
## 失敗的正式局也會留下 crown ""、段位 0 的紀錄，不算）。回 {"course", "crown", "rank"}（crown／rank＝0 表示那一個不畫）；都沒有回 {}。
## 選難度與畫圖示用的是同一次算出的 crown／rank（_side_icons 只讀這個回傳值），兩處不會各算一份。
## 不跟おに／裏交替
static func icon_marks(model: SelectModel, sid: int) -> Dictionary:
	for i in range(COURSES.size() - 1, -1, -1):
		var rec := model.record_of(sid, COURSES[i])
		if rec.is_empty():
			continue
		var crown := ScoreStore.CROWNS.find(str(rec.get("crown", "")))
		var rank := ScoreStore.rank_of(rec)
		if crown > 0 or rank > 0:
			return {"course": COURSES[i], "crown": maxi(crown, 0), "rank": rank}
	return {}


## icon_marks 選到的難度；都沒有回 ""
static func icon_course(model: SelectModel, sid: int) -> String:
	return str(icon_marks(model, sid).get("course", ""))


## 曲名條左端的王冠（上）與段位（下）：閉合（e＝0）60×60 於條 (+12,+8)／(+12,+62)，全開（e＝1）80×80 於身體 (+2,+5)／(+2,+77)，
## 中間以 e 內插位置與大小、不淡；a＝換層用的透明度（title_a）。r＝這條現在的身體（閉合條＝bar_rect）
static func _side_icons(out: Array[Dictionary], model: SelectModel, sid: int, r: Rect2, e: float, plain: bool, font: Font, a := 1.0) -> void:
	var mk := icon_marks(model, sid)
	if mk.is_empty() or a <= 0.0:
		return
	var c: String = mk["course"]
	var crown: int = mk["crown"]
	var rank: int = mk["rank"]
	var x := r.position.x + lerpf(12.0, 2.0, e)
	var sz := Vector2.ONE * lerpf(60.0, 80.0, e)
	if crown > 0:
		_symbol(out, Rect2(x, r.position.y + lerpf(8.0, 5.0, e), sz.x, sz.y), "ClearType_Symbol.png", crown - 1, COURSES.find(c), plain, font, a)
	if rank > 0:
		_symbol(out, Rect2(x, r.position.y + lerpf(62.0, 77.0, e), sz.x, sz.y), "ScoreRank_Symbol.png", rank - 1, COURSES.find(c), plain, font, a)


## 素材表的一格（80×80 格：ClearType_Symbol 欄＝王冠 1–3、ScoreRank_Symbol 欄＝段位 1–7；列＝難度）
static func _symbol(out: Array[Dictionary], dst: Rect2, file: String, col: int, row: int, plain: bool, font: Font, a := 1.0) -> void:
	if plain:
		var label: String = (PLAIN_CROWN[col + 1] if file.begins_with("ClearType") else "段%d" % (col + 1))
		out.append(_fit_text(font, label, 26, dst.get_center().x, dst.get_center().y + 9.0, dst.size.x + 10.0, Color(1, 0.9, 0.3, a), 6, _a(INK, a)))
		return
	out.append({"tex": DIR + file, "dst": dst, "src": Rect2(80.0 * col, 80.0 * maxi(row, 0), 80, 80), "mod": Color(1, 1, 1, a)})


## 橫排素材表的第 i 格（cw×ch）
static func _cell(out: Array[Dictionary], dst: Rect2, file: String, cw: float, ch: float, i: int, plain: bool, font: Font, a := 1.0) -> void:
	if plain:
		var label: String = (PLAIN_CROWN[i] if file.ends_with("Crown.png") else "段%d" % (i + 1))
		if label != "":
			out.append(_fit_text(font, label, 20, dst.get_center().x, dst.get_center().y + 7.0, dst.size.x + 10.0, Color(1, 0.9, 0.3, a), 5, _a(INK, a)))
		return
	out.append({"tex": DIR + file, "dst": dst, "src": Rect2(cw * i, 0, cw, ch), "mod": Color(1, 1, 1, a)})


static func _branch(out: Array[Dictionary], dst: Rect2, plain: bool, font: Font, a := 1.0) -> void:
	if plain:
		out.append({"rect": dst, "color": Color(0.1, 0.1, 0.1, a)})
		out.append(_fit_text(font, "分", 22, dst.get_center().x, dst.position.y + 24.0, dst.size.x, Color(1, 0.85, 0.2, a)))
	else:
		out.append({"tex": DIR + "Branch_Icon.png", "dst": dst, "mod": Color(1, 1, 1, a)})


static func _course_symbol(out: Array[Dictionary], dst: Rect2, c: String, plain: bool, font: Font) -> void:
	var row := COURSES.find(c)
	if row < 0:
		return
	if plain:
		out.append({"rect": dst, "color": COURSE_COLOR[c]})
	else:
		out.append({"tex": DIR + "BestScorePanel/CourseSymbol.png", "dst": dst, "src": Rect2(0, 40.0 * row, 54, 40)})


## 置中、超寬就橫向壓（不帶 width：不然引擎先截成「…」）
static func _fit_text(font: Font, text: String, size: int, cx: float, baseline: float, max_w: float, color: Color,
		outline := 0, outline_color := Color.BLACK) -> Dictionary:
	var w := text_width(font, text, size)
	var room := maxf(max_w - 2.0 * outline, 1.0)
	var it := {"text": text, "font": font, "size": size, "pos": Vector2(cx - w / 2.0, baseline), "color": color}
	if outline > 0:
		it["outline"] = outline
		it["outline_color"] = outline_color
	if w > room:
		it["scale_x"] = room / w
		it["pivot"] = Vector2(cx, baseline)
	return it


static func _right_text(font: Font, text: String, size: int, right: float, baseline: float, color: Color) -> Dictionary:
	return {"text": text, "font": font, "size": size, "pos": Vector2(right - text_width(font, text, size), baseline), "color": color}


static func _left_text(font: Font, text: String, size: int, left: float, baseline: float, color: Color) -> Dictionary:
	return {"text": text, "font": font, "size": size, "pos": Vector2(left, baseline), "color": color}


## 畫面中間的一行說明（空清單、空曲庫、訊息）
static func _center_text(font: Font, text: String, at: Vector2) -> Array[Dictionary]:
	return [_fit_text(font, text, 40, at.x, at.y, 1600.0, PAPER, 10, INK)]


## 畫面下方的訊息列
static func message_items(font: Font, text: String) -> Array[Dictionary]:
	return [{"rect": Rect2(0, 990, 1920, 70), "color": Color(0, 0, 0, 0.6)}, _fit_text(font, text, 34, 960.0, 1038.0, 1800.0, PAPER)]


## 條上字的描邊色：曲種色壓暗；只有 bar 6（ナムコ）是紅棕（字＝奶油白 CREAM，描邊＝這個）
static func ink_of(bar: int) -> Color:
	if bar == 6:
		return Color8(127, 30, 5)   # ナムコ：紅棕
	return BAR_COLORS[clampi(bar, 0, BAR_COLORS.size() - 1)].darkened(0.65)


static func _dim(c: Color, dim: bool) -> Color:
	return Color(c.r * DIM.r, c.g * DIM.g, c.b * DIM.b, c.a) if dim else c


## out[start:] 的每一項不透明度乘 a（rect／poly／text 乘 color 與描邊色；tex 乘 mod，沒有 mod 的補 Color(1,1,1,a)）
static func _fade(out: Array[Dictionary], start: int, a: float) -> void:
	if a >= 1.0:
		return
	for i in range(start, out.size()):
		_fade_item(out[i], a)


static func _fade_item(it: Dictionary, a: float) -> void:
	if a >= 1.0:
		return
	if it.has("tex"):
		it["mod"] = _a(it.get("mod", Color.WHITE), a)
	elif it.has("color"):
		it["color"] = _a(it["color"], a)
	if it.has("outline_color"):
		it["outline_color"] = _a(it["outline_color"], a)


static func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)
