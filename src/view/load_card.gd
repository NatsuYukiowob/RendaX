class_name LoadCard
extends Control
## 開曲的讀取卡：PlayMain 先把它畫出一幀、再同步載入；session.start() 成功就 start_exit()，
## 退場在演奏畫面上面播（預備段照常走），播完發 finished、呼叫端 queue_free()。
## 不做進場動畫（簾幕合攏、各層淡入），一出來就是停住的樣子；沒有聲音。
##
## - 素材：Image/03.SongLoading/ 的 Background／Background_Light（**不是** Background_Light..png，那張多一段提示文字）／
##   Plate／Chara／Background_Fade（簾幕）。全是 1920×1080 原生，只有 Plate 是 1600×270、停住時左上 (160,265)＝中心 (960,400)。
## - 層序：Background → Light → Plate → Chara → 曲名／副標；退場後段只剩簾幕。
## - 退場時間 e＝退場開始後的 60fps 幀數：
##   曲名與副標 e ≥ 0 就不畫；e < 19 卡片底 Background 滿版；光層、板子、角色照表（表與表之間線性內插，比照 FxEndShow._at）；
##   e ≥ 19 卡片不畫、只剩簾幕兩半各以 32px／幀往外（左半 x＝−32(e−19)、右半 x＝960＋32(e−19)）；e ≥ 49 結束。
## - 退場的時鐘：start_exit() 之後**第一個畫出來的幀**是 e＝0。start_exit() 緊接在同步載入之後，下一幀的 delta 是整段載入時間，
##   拿它算會一出來就播完。

signal finished

const DIR := "Image/03.SongLoading/"
const BG := DIR + "Background.png"
const LIGHT := DIR + "Background_Light.png"
const PLATE := DIR + "Plate.png"
const CHARA := DIR + "Chara.png"
const FADE := DIR + "Background_Fade.png"
## is_available() 要的五個檔
const FILES: PackedStringArray = [BG, LIGHT, PLATE, CHARA, FADE]

## 卡片退場的幀數（e ≥ 19 卡片不畫）與簾幕拉開的幀數（960px ÷ 32px／幀）
const EXIT_CARD_FRAMES := 19
const CURTAIN_FRAMES := 30
const CURTAIN_SPEED := 32.0

const SCREEN := Vector2(1920, 1080)
## 板子：1600×270，停住時中心 (960,400)，退場以這一點為縮放中心
const PLATE_SIZE := Vector2(1600, 270)
const PLATE_CENTER := Vector2(960, 400)

## 退場表，第 j 筆是 e＝j（第 0 筆＝停住的值，表從 e＝1 起）。
## 光層：表是讀數，a＝1.0 讀到約 0.955 → a＝讀數 ÷ 0.955、夾在 0–1
##   （e＝1 的 0.956 → 1.0、e＝5 的 0.505 → 0.529、e＝9 的 0.039 → 0.041；e＝10 起 −0.045 → 0，不畫）。
## **換算用 ÷0.955，不要再改**：
##   另一種是「讀數＝a − 0.045 → a＝讀數＋0.045」（另一個錨點：純 Background 讀到 −0.045），不採用。
const LIGHT_READ := [0.955, 0.956, 0.838, 0.712, 0.576, 0.505, 0.377, 0.244, 0.117, 0.039, -0.045]
const LIGHT_FULL := 0.955
## 板子 sy、sx、不透明度。e＝1 的不透明度表上沒有 → 用停住的 1.0；
## sx 的 e＝9 讀到 1.65，板子已薄到 sx 不可靠，照抄（那一幀不透明度 0.076）；e＝10 起板子沒了 → 最後一筆 sy／不透明度 0。
const PLATE_SY := [1.0, 0.99, 0.87, 0.75, 0.63, 0.55, 0.42, 0.29, 0.17, 0.08, 0.0]
const PLATE_SX := [1.0, 1.00, 1.12, 1.24, 1.37, 1.45, 1.57, 1.70, 1.79, 1.65]
const PLATE_A := [1.0, 1.0, 0.863, 0.745, 0.608, 0.534, 0.408, 0.278, 0.153, 0.076, 0.0]
## 角色（整張 Chara.png 一起動，dx＝0）：dy 與不透明度 e＝0–13；表之後每幀 dy −45px、不透明度 −0.055 到 0
const CHARA_DY := [0.0, 0.0, 2.0, 8.0, 16.0, -2.0, -48.0, -96.0, -144.0, -174.0, -222.0, -266.0, -312.0, -342.0]
const CHARA_A := [1.0, 0.97, 0.91, 0.86, 0.77, 0.74, 0.69, 0.62, 0.56, 0.53, 0.45, 0.41, 0.34, 0.31]
const CHARA_DY_STEP := -45.0
const CHARA_A_STEP := -0.055

## 曲名與副標：皮膚的 Font/Default.otf、OpenType palt、置中 x＝960。FontAdjustment.json 的 SongLoading.* 已含在基線裡。
## 曲名：字級 64、spacing_glyph −4、outline_size 28。
const FONT := "Font/Default.otf"
const CENTER_X := 960.0
const TITLE_BASE := 417.0
const TITLE_SIZE := 64
const TITLE_SPACING := -4
const TITLE_OUTLINE := 28
## 副標：黑字、無外框，基線 y≈491。字級 40、spacing_glyph −1。
const SUB_BASE := 491.0
const SUB_SIZE := 40
const SUB_SPACING := -1
## 長曲名：字寬超過板子帶體（約 1440）就以 (960, 基線) 為軸橫向壓到這個寬
const MAX_WIDTH := 1440.0

var _surface: DrawSurface = null
var _black: ColorRect = null  # 停住期間的全螢幕黑底（裁切框底下）
var _clip: Control = null  # clip_contents 的裁切框（遊戲區）；_surface 在它裡面、全域原點仍是 (0,0)
var _layout: Layout = null
var _texts: Array[Dictionary] = []
var _e := -1.0  # 目前畫的退場幀；< 0 ＝停住
var _exiting := false
var _exit_usec := -1  # 退場第一個畫出來的幀的時刻；-1 ＝還沒到
var _done := false


## 這套皮膚有讀取卡的五個素材（缺任何一個：不出讀取卡，PlayMain 照沒有卡片的流程）。順便把它們讀進皮膚快取
static func is_available(skin: SkinLoader) -> bool:
	if skin == null:
		return false
	for rel in FILES:
		if skin.texture(rel) == null:
			return false
	return true


## 副標開頭的 "--"／"++"（tja 的 SUBTITLE 慣例：是否在選曲畫面顯示）不顯示
static func clean_subtitle(s: String) -> String:
	if s.begins_with("--") or s.begins_with("++"):
		return s.substr(2)
	return s


## 卡片只畫在這塊（螢幕座標）：1920×1080 基準畫面在視窗裡的位置。版面是 contain，黑邊屬於 HUD；
## 超出基準畫面的部分（退場時拉寬的板子、往外拉開的簾幕）本來就被螢幕邊切掉。
## 與 DrawPainter 的 base 變換同一個來源（Layout.scale_for／margins_for ＝ transform_for 的兩個分量）
static func clip_rect(layout: Layout, viewport: Vector2) -> Rect2:
	var s := layout.scale_for(viewport)
	return Rect2(layout.margins_for(viewport) * s, layout.base() * s)


## 停住的樣子：卡片四層＋字（texts＝text_list() 的結果）
static func hold_list(texts: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"tex": BG, "dst": Rect2(Vector2.ZERO, SCREEN)},
		{"tex": LIGHT, "dst": Rect2(Vector2.ZERO, SCREEN), "mod": Color(1, 1, 1, 1)},
		{"tex": PLATE, "dst": Rect2(PLATE_CENTER - PLATE_SIZE / 2.0, PLATE_SIZE)},
		{"tex": CHARA, "dst": Rect2(Vector2.ZERO, SCREEN)},
	]
	out.append_array(texts)
	return out


## 退場第 e 幀（e ≥ 0）；e ≥ 49 回空清單
static func exit_list(e: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if e >= EXIT_CARD_FRAMES + CURTAIN_FRAMES:
		return out
	if e >= EXIT_CARD_FRAMES:
		var dx := CURTAIN_SPEED * (e - EXIT_CARD_FRAMES)
		var half := Vector2(SCREEN.x / 2.0, SCREEN.y)
		out.append({"tex": FADE, "src": Rect2(Vector2.ZERO, half), "dst": Rect2(Vector2(-dx, 0), half)})
		out.append({"tex": FADE, "src": Rect2(Vector2(half.x, 0), half), "dst": Rect2(Vector2(half.x + dx, 0), half)})
		return out
	out.append({"tex": BG, "dst": Rect2(Vector2.ZERO, SCREEN)})
	var la := clampf(_at(LIGHT_READ, e) / LIGHT_FULL, 0.0, 1.0)
	if la > 0.0:
		out.append({"tex": LIGHT, "dst": Rect2(Vector2.ZERO, SCREEN), "mod": Color(1, 1, 1, la)})
	var sy := _at(PLATE_SY, e)
	var pa := _at(PLATE_A, e)
	if sy > 0.0 and pa > 0.0:
		var size := PLATE_SIZE * Vector2(_at(PLATE_SX, e), sy)
		out.append({"tex": PLATE, "dst": Rect2(PLATE_CENTER - size / 2.0, size), "mod": Color(1, 1, 1, pa)})
	var last := CHARA_DY.size() - 1
	var dy := _at(CHARA_DY, e) + CHARA_DY_STEP * maxf(e - last, 0.0)
	var ca := _at(CHARA_A, e) + CHARA_A_STEP * maxf(e - last, 0.0)
	if ca > 0.0:
		out.append({"tex": CHARA, "dst": Rect2(Vector2(0, dy), SCREEN), "mod": Color(1, 1, 1, ca)})
	return out


## 表 vals 的第 j 筆是 e＝j，中間線性內插、表外夾住頭尾
static func _at(vals: Array, e: float) -> float:
	if e <= 0.0:
		return float(vals[0])
	var j := int(floor(e))
	if j >= vals.size() - 1:
		return float(vals[-1])
	return lerpf(float(vals[j]), float(vals[j + 1]), e - j)


## 曲名與副標的文字項目（base＝皮膚的 Default.otf；null 或字串是空的就不畫那一筆）。副標過 clean_subtitle()
static func text_list(base: Font, title: String, subtitle: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if base == null:
		return out
	var t := title.strip_edges()
	if not t.is_empty():
		out.append(_text_item(base, t, TITLE_SIZE, TITLE_SPACING, TITLE_BASE, Color.WHITE, TITLE_OUTLINE))
	var s := clean_subtitle(subtitle.strip_edges())
	if not s.is_empty():
		out.append(_text_item(base, s, SUB_SIZE, SUB_SPACING, SUB_BASE, Color.BLACK, 0))
	return out


## 置中 x＝960（字串 advance 的中點）；超過 MAX_WIDTH 以 (960, 基線) 為軸橫向壓扁（比照 FxSongTitle）
static func _text_item(base: Font, text: String, size: int, spacing: int, baseline: float, color: Color, outline: int) -> Dictionary:
	var font := FontVariation.new()
	font.base_font = base
	font.opentype_features = {"palt": 1}
	font.spacing_glyph = spacing
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var it := {"text": text, "font": font, "size": size, "pos": Vector2(CENTER_X - w / 2.0, baseline), "color": color}
	if outline > 0:
		it["outline"] = outline
		it["outline_color"] = Color.BLACK
	if w > MAX_WIDTH:
		it["scale_x"] = MAX_WIDTH / w
		it["pivot"] = Vector2(CENTER_X, baseline)
	return it


## 鋪滿、不收輸入、畫停住的樣子。可以重複呼叫（換一首的曲名）
func setup(skin: SkinLoader, title: String, subtitle: String) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _surface == null:
		_layout = Layout.load_default()  # 裁切框與 DrawSurface 用同一份（DrawSurface 省略 layout 時也是這樣載）
		# 停住期間兩側的黑（寬螢幕）：沒有演奏畫面，PlayHud 的黑邊還不存在，不鋪的話是引擎預設的灰。start_exit() 就拿掉（退場蓋在演奏畫面上面，側欄要看得到）
		_black = ColorRect.new()
		_black.color = Color.BLACK
		_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_black)
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 預設 STOP 會吃掉底下演奏畫面的觸控
		add_child(_clip)
		_surface = DrawSurface.new()
		_clip.add_child(_surface)
		resized.connect(_fit)
	_surface.setup(skin, _layout)
	_fit()
	_texts = text_list(skin.font(FONT) if skin != null else null, title, subtitle)
	set_process(false)
	set_exit_frame(-1.0)


## 裁切框對齊遊戲區；DrawSurface 反向位移回視窗原點、大小＝整個視窗（DrawPainter 照 viewport 大小自己加 base 變換）
## 不在樹上（setup() 早於進樹）量不到視窗 → 先不排；進樹時大小由 0 變成視窗大小，resized 會再叫一次
func _fit() -> void:
	if _clip == null or not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	var r := clip_rect(_layout, vp)
	_black.position = -global_position  # 整個視窗（不靠錨點：clip 也是手動排）
	_black.size = vp
	_clip.position = r.position - global_position
	_clip.size = r.size
	_surface.set_anchors_preset(Control.PRESET_TOP_LEFT)  # DrawSurface.setup() 設的是鋪滿父節點；這裡父節點是裁切框，改成手動
	_surface.position = -r.position
	_surface.size = vp


## 開始退場（session.start() 成功之後）。e＝0 是之後第一個畫出來的幀
func start_exit() -> void:
	if _exiting:
		return
	_exiting = true
	_exit_usec = -1
	if _black != null:
		_black.visible = false
	set_process(true)


## 畫退場第 e 幀（e < 0 ＝停住的樣子）。桌面渲染工具用合成時鐘直接叫
func set_exit_frame(e: float) -> void:
	_e = e
	if _surface != null:
		_surface.show_list(hold_list(_texts) if e < 0.0 else exit_list(e))


## 目前畫的退場幀（< 0 ＝停住）
func exit_frame() -> float:
	return _e


func _process(_delta: float) -> void:
	advance(Time.get_ticks_usec())


## 真實時鐘的一幀（_process 給 ticks；測試直接叫）。退場播完發一次 finished
func advance(now_usec: int) -> void:
	if not _exiting or _done:
		return
	if _exit_usec < 0:
		_exit_usec = now_usec
	var e := (now_usec - _exit_usec) / 1_000_000.0 * 60.0
	set_exit_frame(e)
	if e >= EXIT_CARD_FRAMES + CURTAIN_FRAMES:
		_done = true
		set_process(false)
		finished.emit()
