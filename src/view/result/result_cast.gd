class_name ResultCast
extends RefCounted
## 成績畫面的角色、對話框、名牌、曲名、頁尾。時鐘 f＝ResultScreen.frame()（R0 起算的 60fps 幀，小數）；
## draw_list(f) 是 f 的純函式（循環動作用 f 算格、不累加時間；對話框的欄在 setup 擲一次）。
## 清單由下到上：角色 → 對話框 → 對話框的字 → 名牌（白膠囊、金條、1P 圓、一或兩行字）→ 曲名 → 頁尾（花環以下是 ResultBg／ResultPanel 的）。
##
## - 角色（Config 的 resultX[0]／resultY／resultScale＝左上 (−70,538)、×0.75）：過關類 result_loop（f 0 起）→ f 209 換 result_clear_loop；
##   失敗 result_loop → f 136 換 result_failed_in（一次性，整段＝resultFailedInTime）→ 接 result_failed_loop。
##   Config 毫秒＝整圈長度（不是每格）。格＝CharaMotion.index_at(t, 整圈秒)；failed_in 只播一次（t 到 dur 之前就換 failed_loop，不會繞回）。
##   換動作的時刻（過關 209、失敗 136）：failed_in 的 cell 0 在 133.7、136 是 cell 1，136 才換動作、格從 t＝(f − 133.7) 取（見 FAIL_IN_T0）。
##   素材是咚醬（紅臉青身），項目帶 "fx": CharaTint.FX 換色（跟演奏畫面一樣；"chara" 設定是 don 時不換色，setup 讀一次）。只載這個結果用得到的動作。
##   手機沒有包（lite_png 且沒有 chara/01.DonChan/result 這一組的包）→ 只畫 normal 第 0 格、不載 result_*。缺動作→那個時段不畫角色。
## - 對話框（Image/05.Result/Speech_Balloon[_Text].png，格 536×350 疊在同一處，縮放原點＝中心 (654,788.5)）：過關類 f 210 起、失敗 f 135 起，
##   曲線 balloon_scale；列＝balloon_row（滿魂 0／過關未滿 1／失敗且魂槽 ≥ 過關線一半 2／更低 3）；
##   欄＝ResultData.balloon_col，−1 時 setup 隨機 0–2。框與字各自乘 alpha（與群組合成後的 alpha 在兩層重疊處略有差：近似）。
## - 名牌：素材與字沿用演奏畫面（FxTaikoPanel.nameplate_*）；白膠囊 (37,933)、1P 圓 (37,934)、縮放 1.0。字的位置沿用演奏畫面的相對位置。
## - 曲名：Default.otf、白字黑邊、palt、置中 x＝959.5；頁尾「フリープレイ」同樣置中。
##   長曲名超過 TITLE_MAX_WIDTH 以置中 x 與基線為軸橫向壓扁（上限比照 FxSongTitle 的 960）。
## 皮膚相對路徑的根是 Image/05.Result/（角色與名牌在 Image/99.Common/）。缺素材：那個元素不畫，其餘照畫。

const DIR := "Image/05.Result/"
const BALLOON := DIR + "Speech_Balloon.png"
const BALLOON_TEXT := DIR + "Speech_Balloon_Text.png"
## 對話框一格的大小與中心（dst 固定是它乘縮放，來源格由貼圖尺寸算）
const BALLOON_CELL := Vector2(536, 350)
const BALLOON_CENTER := Vector2(654, 788.5)
const BALLOON_ROWS := 4
const BALLOON_TEXT_COLS := 3
## 對話框第一幀（f）：過關類 210、失敗 135
const BALLOON_START_CLEAR := 210.0
const BALLOON_START_FAIL := 135.0
## 逐幀表（k＝起點後幾幀；alpha 用「正規化後」那一列）。k ≥ 9 起 (1.0, 1.0)
const BALLOON_S: Array[float] = [0.58, 0.82, 0.98, 1.10, 1.17, 1.20, 1.18, 1.13, 1.03, 1.00]
const BALLOON_A: Array[float] = [0.10, 0.40, 0.67, 0.78, 0.87, 0.88, 0.88, 0.90, 0.95, 1.00]

const CHARA_DIR := "Image/99.Common/Chara/01.DonChan"
const CHARA_RESULT_GROUP := "chara/01.DonChan/result"
## 換動作的 f
const CLEAR_SWITCH := 209.0
const FAIL_SWITCH := 136.0
## failed_in 的時間原點：cell 0 在 133.7，failed_loop 的起點是 133.7＋12；
## 動畫時鐘照實際時間走：原點 133.7，前約 2 幀停在同一格，136 才換動作（那時是 cell 1）、格從 t＝(f − 133.7) 取
const FAIL_IN_T0 := 133.7
## Config.json 讀不到時的值
const DEFAULT_POS := Vector2(-70, 538)
const DEFAULT_SCALE := 0.75
const DEFAULT_MS := {"loop": 500, "clear": 700, "failed_in": 200, "failed_loop": 500}

const FONT := "Font/Default.otf"
## 曲名
const TITLE_SIZE := 55
const TITLE_SPACING := -3
const TITLE_OUTLINE := 24
const TITLE_BASELINE := 122.0
const TITLE_MAX_WIDTH := 960.0
## 頁尾「フリープレイ」
const FOOTER_TEXT := "フリープレイ"
const FOOTER_SIZE := 40
const FOOTER_SPACING := -2
const FOOTER_OUTLINE := 21
const FOOTER_BASELINE := 1071.0
const CENTER_X := 959.5
## 置中用的框寬（字比這個窄就好；壓扁的長曲名另用 pivot）
const TEXT_BOX := 1600.0
## 名牌
const NAME_PLATE_AT := Vector2(37, 933)
const NAME_PLATE_1P_OFFSET := Vector2(0, 1)
## 幀數比較的容許量（同 ResultScreen.EPS／FxComponent.anim_frame）
const EPS := 1e-3

## 手機上走 PNG（沒有包涵蓋）放不下全部動作：只畫 normal 第 0 格。旗標開在元件上，測試可改（同 FxChara.lite_png）
var lite_png := OS.has_feature("mobile")

var _skin: SkinLoader = null
var _cleared := false
var _tint_fx := CharaTint.FX  # 咚醬貼圖的 "fx"（setup 讀 chara 設定：katsu 換色、don ""）
var _row := 0
var _col := 0
var _start := BALLOON_START_FAIL
var _lite := false
var _motions := {}  # 動作名 → CharaMotion
var _pos := DEFAULT_POS
var _scale := DEFAULT_SCALE
var _ms := DEFAULT_MS.duplicate()
var _plate_texts: Array[Dictionary] = []
var _title: Array[Dictionary] = []
var _footer: Array[Dictionary] = []


func setup(data: ResultData, skin: SkinLoader) -> void:
	_skin = skin
	_tint_fx = CharaTint.fx_from_settings()
	_cleared = data.crown != ""
	_row = balloon_row(data)
	# 欄只在這裡擲一次：之後 draw_list 同一個 f 回同樣內容
	_col = data.balloon_col if data.balloon_col >= 0 and data.balloon_col < BALLOON_TEXT_COLS else randi_range(0, BALLOON_TEXT_COLS - 1)
	_start = BALLOON_START_CLEAR if _cleared else BALLOON_START_FAIL
	_motions = {}
	_lite = false
	_pos = DEFAULT_POS
	_scale = DEFAULT_SCALE
	_ms = DEFAULT_MS.duplicate()
	_plate_texts = []
	_title = []
	_footer = []
	if skin == null:
		return
	_load_chara(skin)
	_plate_texts = FxTaikoPanel.nameplate_texts(NAME_PLATE_AT, FxTaikoPanel.load_player())
	var font := _font(skin, TITLE_SPACING)
	if font != null:
		_title = [_text_item(font, data.title, TITLE_SIZE, TITLE_BASELINE, TITLE_OUTLINE, true)]
		_prewarm(font, data.title, TITLE_SIZE, TITLE_OUTLINE)
	var ffont := _font(skin, FOOTER_SPACING)
	if ffont != null:
		_footer = [_text_item(ffont, FOOTER_TEXT, FOOTER_SIZE, FOOTER_BASELINE, FOOTER_OUTLINE, false)]
		_prewarm(ffont, FOOTER_TEXT, FOOTER_SIZE, FOOTER_OUTLINE)


func _load_chara(skin: SkinLoader) -> void:
	var conf := skin.config(CHARA_DIR)
	_pos = Vector2(_num(conf.get("resultX"), DEFAULT_POS.x), _num(conf.get("resultY"), DEFAULT_POS.y))
	_scale = float(conf.get("resultScale", DEFAULT_SCALE))
	for pair: Array in [["loop", "resultLoopTime"], ["clear", "resultClearLoopTime"], ["failed_in", "resultFailedInTime"], ["failed_loop", "resultFailedLoopTime"]]:
		_ms[pair[0]] = float(conf.get(pair[1], DEFAULT_MS[pair[0]]))
	_lite = lite_png and not skin.has_group_pack(CHARA_RESULT_GROUP)
	var names: Array[String] = ["normal"]
	if not _lite and _cleared:
		names = ["result_loop", "result_clear_loop"]
	elif not _lite:
		names = ["result_loop", "result_failed_in", "result_failed_loop"]
	for m in names:
		_motions[m] = CharaMotion.load(skin, CHARA_DIR.path_join(m), SkinPack.chara_every(m))


## Config 的數字：陣列取第 0 個（resultX[0]），純數字照用，其他用預設
static func _num(v: Variant, default: float) -> float:
	if v is Array and not (v as Array).is_empty():
		return float(v[0])
	if v is float or v is int:
		return float(v)
	return default


func _font(skin: SkinLoader, spacing: int) -> Font:
	var base := skin.font(FONT)
	if base == null:
		return null
	var font := FontVariation.new()
	font.base_font = base
	font.opentype_features = {"palt": 1}
	font.spacing_glyph = spacing
	return font


## 置中的白字黑邊。squeeze＝長曲名超過 TITLE_MAX_WIDTH 就橫向壓扁（軸＝置中 x 與基線）。
## 壓扁的字**不帶 width**：帶了 Godot 會在套 scale_x 之前就把超過框寬（TEXT_BOX）的字串修剪成「…」；
## 改成自己算置中的 pos.x（比照 LoadCard._text_item），整串畫出來再壓。沒壓的（短曲名、頁尾）維持原本的框寬置中，畫面不變
func _text_item(font: Font, text: String, size: int, baseline: float, outline: int, squeeze: bool) -> Dictionary:
	var it := {"text": text, "font": font, "size": size, "pos": Vector2(CENTER_X - TEXT_BOX * 0.5, baseline), "color": Color.WHITE,
			"align": HORIZONTAL_ALIGNMENT_CENTER, "width": TEXT_BOX, "outline": outline, "outline_color": Color.BLACK}
	if squeeze:
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if w > TITLE_MAX_WIDTH:
			it.erase("width")
			it.erase("align")
			it["pos"] = Vector2(CENTER_X - w / 2.0, baseline)
			it["scale_x"] = TITLE_MAX_WIDTH / w
			it["pivot"] = Vector2(CENTER_X, baseline)
	return it


## 第一次畫一串新字會點陣化並上傳字形（演奏中的卡頓）：setup 時畫一次丟掉（同 FxSongTitle.prewarm，字級／描邊用這裡的）
static func _prewarm(font: Font, text: String, size: int, outline: int) -> void:
	var ci := RenderingServer.canvas_item_create()
	font.draw_string_outline(ci, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
	font.draw_string(ci, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	RenderingServer.free_rid(ci)


## 角色這一刻演哪個動作（純函式）：{"motion", "t"（該動作起算的秒，≥ 0）, "dur"（整圈秒）, "once"（一次性：不取餘）}。
## ms＝{"loop", "clear", "failed_in", "failed_loop"}（Config 毫秒＝整圈長度）。換動作的 f：過關 209、失敗 136；失敗的 failed_in 從 133.7 起算（136 才看得到），播完（133.7＋整段）接 failed_loop
static func chara_phase(cleared: bool, f: float, ms: Dictionary) -> Dictionary:
	var loop := float(ms["loop"]) / 1000.0
	if cleared:
		if f + EPS >= CLEAR_SWITCH:
			return {"motion": "result_clear_loop", "t": maxf(f - CLEAR_SWITCH, 0.0) / 60.0, "dur": float(ms["clear"]) / 1000.0, "once": false}
		return {"motion": "result_loop", "t": maxf(f, 0.0) / 60.0, "dur": loop, "once": false}
	if f + EPS < FAIL_SWITCH:
		return {"motion": "result_loop", "t": maxf(f, 0.0) / 60.0, "dur": loop, "once": false}
	var in_dur := float(ms["failed_in"]) / 1000.0
	var loop_from := maxf(FAIL_IN_T0 + in_dur * 60.0, FAIL_SWITCH)
	if f + EPS < loop_from:
		return {"motion": "result_failed_in", "t": maxf(f - FAIL_IN_T0, 0.0) / 60.0, "dur": in_dur, "once": true}
	return {"motion": "result_failed_loop", "t": maxf(f - loop_from, 0.0) / 60.0, "dur": float(ms["failed_loop"]) / 1000.0, "once": false}


## 對話框用第幾列（0 粉／1 黃／2 藍／3 灰）。過關類：滿魂 0、否則 1；失敗：魂槽 ≥ 過關線的一半 2、更低 3
static func balloon_row(d: ResultData) -> int:
	if d.crown != "":
		return 0 if d.gauge >= 100.0 else 1
	return 2 if d.gauge >= d.norma * 0.5 else 3


## 對話框的縮放與 alpha：x＝縮放、y＝alpha；k＝起點之後的幀（小數取該幀）。k < 0 → alpha 0（不畫）；k ≥ 9 → (1, 1)
static func balloon_scale(k: float) -> Vector2:
	if k + EPS < 0.0:
		return Vector2(BALLOON_S[0], 0.0)
	var i := int(floor(k + EPS))
	if i >= BALLOON_S.size() - 1:
		return Vector2(1.0, 1.0)
	return Vector2(BALLOON_S[i], BALLOON_A[i])


func draw_list(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _skin == null:
		return out
	_chara(out, f)
	_balloon(out, f)
	out.append_array(FxTaikoPanel.nameplate_items(_skin.texture(FxTaikoPanel.NP_BASE) != null, _plate_size(),
			NAME_PLATE_AT, _plate_texts, NAME_PLATE_1P_OFFSET))
	out.append_array(_title)
	out.append_array(_footer)
	return out


func _plate_size() -> Vector2:
	var t := _skin.texture(FxTaikoPanel.NP_PLATE)
	return Vector2(t.get_size()) if t != null else Vector2.ZERO


func _chara(out: Array[Dictionary], f: float) -> void:
	var m: CharaMotion = _motions.get("normal")
	var i := 0
	if not _lite:
		var p := chara_phase(_cleared, f, _ms)
		m = _motions.get(p["motion"])
		if m == null or m.count() <= 0:
			return
		i = m.index_at(p["t"], p["dur"])  # failed_in（once）在 t ≥ dur 之前就換成 failed_loop，所以不會取到餘數
	if m == null or m.count() <= 0:
		return
	var t := m.texture_at(i)
	if t != null:
		out.append({"tex": t, "dst": Rect2(_pos + m.offset_at(i) * _scale, Vector2(t.get_size()) * _scale), "fx": _tint_fx})


func _balloon(out: Array[Dictionary], f: float) -> void:
	var sc := balloon_scale(f - _start)
	if sc.y <= 0.0:
		return
	var size := BALLOON_CELL * sc.x
	var dst := Rect2(BALLOON_CENTER - size * 0.5, size)
	var mod := Color(1, 1, 1, sc.y)
	var box := _skin.texture(BALLOON)
	if box != null:
		var cell := Vector2(box.get_width(), box.get_height() / float(BALLOON_ROWS))
		out.append({"tex": BALLOON, "dst": dst, "src": Rect2(Vector2(0, _row * cell.y), cell), "mod": mod})
	var txt := _skin.texture(BALLOON_TEXT)
	if txt != null:
		var cell := Vector2(txt.get_width() / float(BALLOON_TEXT_COLS), txt.get_height() / float(BALLOON_ROWS))
		out.append({"tex": BALLOON_TEXT, "dst": dst, "src": Rect2(Vector2(_col * cell.x, _row * cell.y), cell), "mod": mod})


## 會用到的貼圖（皮膚相對路徑）；ResultScreen.setup() 預熱。角色貼圖與字型不在皮膚快取裡，不列
func textures() -> PackedStringArray:
	return PackedStringArray([BALLOON, BALLOON_TEXT, FxTaikoPanel.NP_BASE, FxTaikoPanel.NP_PLATE])
