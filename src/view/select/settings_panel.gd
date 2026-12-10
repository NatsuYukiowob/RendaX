class_name SettingsPanel
extends Control
## 選曲的設定面板。SongSelect 的 _ui（1920×1080 基準座標、照 layout 縮放）底下的一個子節點，位置與大小同 FilterPanel.RECT。
##
## - 輸入：同 FilterPanel——全部 MOUSE_FILTER_IGNORE、Button 不拿焦點；SongSelect.feed() 判定「點」之後呼叫 tap_at(基準座標)：
##   面板外＝dismiss()；面板裡的按鈕＝動作；面板裡的空白處＝什麼都不做。點擊判定與版面用同一張表（rect_of）。
## - 值只在 open(values) 時讀進來（values 是設定檔原始內容，鍵缺或壞都行，先過 Settings.cleaned()）；面板自己不讀也不寫設定檔，
##   result() 是面板上目前的值（格式同 Settings.cleaned()）。
## - 「OK」：發 applied(result()) 並關閉（不發 closed）。closed＝沒有套用就關了（面板外點一下、dismiss()／返回鍵）。
## - 按鈕鍵：drum:<outline|translucent|opaque>、chara:<katsu|don>、board:<on|off>、
##   off:<-1000|-100|-10|-1|+1|+10|+100|+1000>（單位 0.01ms，夾在 ±Settings.OFFSET_LIMIT_CMS）、ok。
## - 延遲內部用整數（0.01ms）累加，不會有浮點誤差；對外（result()／applied）是 float＝整數 ÷ 100.0。

signal applied(values: Dictionary)
signal closed

const DRUM_LABEL := {"outline": "枠", "translucent": "半透明", "opaque": "不透明"}
const CHARA_LABEL := {"katsu": "かっちゃん", "don": "どんちゃん"}
const BOARD_LABEL := {"on": "表示", "off": "非表示"}
## 步進鈕（單位 0.01ms），由小到大
const STEPS: Array[int] = [-1000, -100, -10, -1, 1, 10, 100, 1000]
const STEP_LABEL := {-1000: "-10", -100: "-1", -10: "-0.1", -1: "-0.01", 1: "+0.01", 10: "+0.1", 100: "+1", 1000: "+10"}

const BUTTON_H := FilterPanel.BUTTON_H
const MARGIN := FilterPanel.MARGIN
const GAP := FilterPanel.GAP
const VALUE_H := 72.0
## 面板底圖（SongSearch/Panel.png）的白底到 y≈879（880–889 是黑框）；元件下緣不可超過這裡（留一點邊）
const INNER_BOTTOM := 860.0
## 各段之間的垂直間距
const SECTION_GAP := 12.0

var _font: Font = null
var _tex: Texture2D = null
var _buttons: Dictionary = {}   # 鍵 → Button
var _offset_label: Label = null
var _drum := "outline"
var _chara := "katsu"
var _board := true
var _cms := 0


func setup(font: Font, tex: Texture2D = null) -> void:
	_font = font
	_tex = tex
	theme = FilterPanel.make_theme(font)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = FilterPanel.RECT.position
	size = FilterPanel.RECT.size
	visible = false
	if _buttons.is_empty():
		_build()
	queue_redraw()


func set_background(tex: Texture2D) -> void:
	_tex = tex
	queue_redraw()


## values＝設定檔的原始內容（任何鍵都可能缺或壞）
func open(values: Dictionary) -> void:
	var c := Settings.cleaned(values)
	_drum = c[Settings.KEY_DRUM_MODE]
	_chara = c[Settings.KEY_CHARA]
	_board = c[Settings.KEY_SCOREBOARD]
	_cms = Settings.offset_cms(c[Settings.KEY_AUDIO_OFFSET])
	_sync()
	visible = true


## 不套用、關閉（返回鍵、面板外點一下）
func dismiss() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## 一次「點」（基準座標，＝這個節點的父座標）
func tap_at(p: Vector2) -> void:
	if not visible:
		return
	if not get_rect().has_point(p):
		dismiss()
		return
	var local := p - position
	for key: String in _buttons:
		var b: Button = _buttons[key]
		if Rect2(b.position, b.size).has_point(local):
			_press(key)
			return


## 面板上目前的值（格式同 Settings.cleaned()）
func result() -> Dictionary:
	return {
		Settings.KEY_DRUM_MODE: _drum,
		Settings.KEY_CHARA: _chara,
		Settings.KEY_SCOREBOARD: _board,
		Settings.KEY_AUDIO_OFFSET: _cms / 100.0,
	}


## 某個按鈕在基準座標的範圍（測試與 SongSelect 用）
func rect_of(key: String) -> Rect2:
	var b: Button = _buttons[key]
	return Rect2(position + b.position, b.size)


func keys() -> Array:
	return _buttons.keys()


func button(key: String) -> Button:
	return _buttons[key]


func offset_label() -> Label:
	return _offset_label


func _press(key: String) -> void:
	var parts := key.split(":")
	match parts[0]:
		"ok":
			visible = false
			applied.emit(result())
			return
		"drum":
			_drum = parts[1]
		"chara":
			_chara = parts[1]
		"board":
			_board = parts[1] == "on"
		"off":
			_cms = clampi(_cms + int(parts[1]), -Settings.OFFSET_LIMIT_CMS, Settings.OFFSET_LIMIT_CMS)
	_sync()


func _sync() -> void:
	var cur := {"drum": _drum, "chara": _chara, "board": "on" if _board else "off"}
	for key: String in _buttons:
		var b: Button = _buttons[key]
		if not b.toggle_mode:
			continue
		var parts := key.split(":")
		b.set_pressed_no_signal(parts[1] == cur[parts[0]])
	_offset_label.text = offset_text(_cms)


## 延遲的顯示字：非 0 帶正負號、兩位小數；0 沒有正負號
static func offset_text(cms: int) -> String:
	return "%+.2f ms" % (cms / 100.0) if cms != 0 else "0.00 ms"


## 版面表：面板內座標。四段（標題一行＋一排 96 高的鈕；遅延調整是數值一行＋一排八顆步進鈕），最後是 OK
func _build() -> void:
	var w := FilterPanel.RECT.size.x - MARGIN * 2.0
	var y := 24.0
	y = _header("太鼓", y)
	_row("drum", ["outline", "translucent", "opaque"], DRUM_LABEL, y, w)
	y += BUTTON_H + SECTION_GAP
	y = _header("キャラクター", y)
	_row("chara", ["katsu", "don"], CHARA_LABEL, y, w)
	y += BUTTON_H + SECTION_GAP
	y = _header("判定数", y)
	_row("board", ["on", "off"], BOARD_LABEL, y, w)
	y += BUTTON_H + SECTION_GAP
	y = _header("遅延調整", y)
	_offset_label = Label.new()
	_place_label(_offset_label, Rect2(MARGIN, y, w, VALUE_H), FilterPanel.VALUE_FONT)
	_offset_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	y += VALUE_H + 10.0
	var bw := (w - GAP * (STEPS.size() - 1)) / STEPS.size()
	for i in STEPS.size():
		var s: int = STEPS[i]
		_add_button("off:%+d" % s, STEP_LABEL[s], false, Rect2(MARGIN + i * (bw + GAP), y, bw, BUTTON_H), FilterPanel.BUTTON_FONT)
	y += BUTTON_H + 32.0
	_add_button("ok", "OK", false, Rect2((FilterPanel.RECT.size.x - 300.0) * 0.5, y, 300, BUTTON_H), FilterPanel.HEADER_FONT + 4)


func _header(text: String, y: float) -> float:
	var l := Label.new()
	l.text = text
	_place_label(l, Rect2(MARGIN, y, FilterPanel.RECT.size.x - MARGIN * 2.0, 44), FilterPanel.HEADER_FONT)
	return y + 48.0


func _row(group: String, opts: Array, labels: Dictionary, y: float, w: float) -> void:
	var n := opts.size()
	var bw := (w - GAP * (n - 1)) / n
	for i in n:
		_add_button("%s:%s" % [group, opts[i]], labels[opts[i]], true, Rect2(MARGIN + i * (bw + GAP), y, bw, BUTTON_H), FilterPanel.BUTTON_FONT)


func _add_button(key: String, text: String, toggle: bool, r: Rect2, font_size: int) -> void:
	var b := FilterPanel.make_button(text, toggle)
	b.add_theme_font_size_override("font_size", FilterPanel.fit_size(_font, text, font_size, r.size.x - 28.0))
	add_child(b)
	b.position = r.position
	b.size = r.size
	_buttons[key] = b


func _place_label(l: Label, r: Rect2, font_size: int) -> void:
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	add_child(l)
	l.position = r.position
	l.size = r.size


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _tex != null:
		draw_texture_rect(_tex, r, false)
	else:
		draw_style_box(FilterPanel._box(Color.WHITE, Color.BLACK), r)
