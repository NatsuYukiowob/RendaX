class_name FxSongTitle
extends FxComponent
## 曲名：演奏畫面右上、白字黑邊、靠右，整局不動（不吃事件、不看時鐘）。曲名來自這一局的資訊（ctx.song_title ＝ chart.title，
## TjaParser 已經 TITLEJA 優先）。曲名下面的牌（曲種、「1曲目｜3曲」）不做（2026-11-14）。
## 時鐘：不用（靜態）。
##
## 數值：
## - 字型：皮膚的 Font/Default.otf。
## - 字級 53、OpenType palt（假名用比例寬）、字距 −3（Godot spacing_glyph，只加在字與字之間）。
## - 描邊：Godot 的 outline_size 24。
## - 位置：layout.json 的 song_title ＝ [右緣, 基線]：字串 advance 的終點 x 1865、基線 y 86（白字墨跡 x 1546–1862、y 41–89）。
##   FontAdjustment.json 的 EnsoGame.SongTitle（OffsetY −10）已經含在這個基線裡，不另外套。
## - 長曲名：字串寬超過 MAX_WIDTH 就以右緣、基線為軸橫向壓到 MAX_WIDTH。
##
## 演奏中不點陣化字形：第一次畫一串新字會點陣化字形並上傳字形貼圖（桌面 GL 實測沒預熱 ≈4.9ms），
## 只量字串寬只會點陣化填色那份、描邊那份照樣在第一次畫時做（≈3.5ms）→ setup 時把整串（描邊＋填色）畫到一個暫時的 canvas item（≈20µs）。

const FONT := "Font/Default.otf"
const SIZE := 53
const OUTLINE := 24
const SPACING := -3
## 長曲名的寬度上限（px；取畫面一半）
const MAX_WIDTH := 960.0

var _items: Array[Dictionary] = []


func layer() -> int:
	return EnsoView.Layer.SONG_INFO


func setup(c: FxContext) -> void:
	super(c)
	_items = []
	var title := c.song_title.strip_edges()
	if title.is_empty() or c.skin == null or c.layout == null:
		return
	var base := c.skin.font(FONT)
	if base == null:
		return
	var font := FontVariation.new()
	font.base_font = base
	font.opentype_features = {"palt": 1}
	font.spacing_glyph = SPACING
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	var at := c.layout.point("song_title")
	var it := {"text": title, "font": font, "size": SIZE, "pos": Vector2(at.x - w, at.y), "color": Color.WHITE,
			"outline": OUTLINE, "outline_color": Color.BLACK}
	if w > MAX_WIDTH:
		it["scale_x"] = MAX_WIDTH / w
		it["pivot"] = at
	_items = [it]
	prewarm(font, title)


## 把這串字的描邊與填色字形先畫一次（點陣化＋上傳），丟掉畫的結果
static func prewarm(font: Font, text: String) -> void:
	var ci := RenderingServer.canvas_item_create()
	font.draw_string_outline(ci, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, OUTLINE)
	font.draw_string(ci, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE)
	RenderingServer.free_rid(ci)


func draw_list(_clock: FxClock) -> Array[Dictionary]:
	return _items
