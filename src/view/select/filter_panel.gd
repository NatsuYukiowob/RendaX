class_name FilterPanel
extends Control
## 選曲的篩選／排序面板。SongSelect 的 _ui（1920×1080 基準座標、照 layout 縮放）底下的一個子節點。
##
## - 輸入：引擎不送任何指標事件給這些控制項（全部 MOUSE_FILTER_IGNORE、Button 不拿焦點）；SongSelect.feed() 判定「點」之後
##   呼叫 tap_at(基準座標)：面板外＝不套用、關閉（closed）；面板裡的按鈕＝動作；面板裡的空白處＝什麼都不做。
## - 版面：所有按鈕都是這個節點的直接子節點，位置與大小照 _layout() 的表（面板內座標），點擊判定用同一張表（rect_of）。
## - 「OK」：發 applied(filter, sort) 並關閉（不發 closed）。filter 一律從 SongFilter.default_filter() 建、逐鍵填（等級是 int），
##   text 照 open() 給的那份帶回去（SelectModel.set_filter 本來就不改 text）。
## - closed＝沒有套用就關了（面板外點一下、dismiss()／返回鍵）。
## - ★：下限、上限各 1–10，下限調到比上限大時上限跟著拉齊，反之亦然。

signal applied(filter: Dictionary, sort: String)
signal closed

const TEX := "Image/02.SongSelect/SongSearch/Panel.png"
## 面板在基準座標的位置（Panel.png 1066×904、沒有上框 → 從遊戲區頂端垂下、水平置中）
const RECT := Rect2(427, 0, 1066, 904)
const COURSE_OPTS: Array[String] = ["", "easy", "normal", "hard", "oni", "ura"]
const COURSE_LABEL := {"": "すべて", "easy": "かんたん", "normal": "ふつう", "hard": "むずかしい", "oni": "おに", "ura": "裏"}
const PLAYED_LABEL := {"all": "すべて", "played": "プレイ済み", "unplayed": "未プレイ"}
const SORT_LABEL := {"name": "名前順", "no_fc": "フルコンボ未達成を先に", "no_perfect": "全良未達成を先に"}
## 條件列用的短名（name 不顯示）
const SORT_SHORT := {"no_fc": "フルコンボ未達成順", "no_perfect": "全良未達成順"}

const INK := Color("2b1d12")
const PAPER := Color("fff6e0")
const PICK := Color("f08a24")
const EMPHASIS := Color("d0331f")
const BUTTON_FONT := 30
const HEADER_FONT := 32
const VALUE_FONT := 44
const BUTTON_H := 96.0
const MARGIN := 48.0   ## 面板內左右留白
const GAP := 14.0

var _font: Font = null
var _tex: Texture2D = null
var _buttons: Dictionary = {}   # 鍵（"course:oni"、"lo:+"、"ok"…）→ Button
var _values: Dictionary = {}    # "lo"／"hi" → Label
var _headers: Dictionary = {}   # "course"／"level"／"played"／"sort" → Label
var _course := ""
var _lo := SongFilter.LEVEL_LO
var _hi := SongFilter.LEVEL_HI
var _played := "all"
var _sort := "name"
var _text := ""


## 條件列的字（純函式）：難度、★範圍、プレイ、排序（name 以外）、「搜尋字」，空白隔開；全是預設＝""
static func summary(f: Dictionary, sort: String) -> String:
	var parts := PackedStringArray()
	var c: String = f["course"]
	if c != "":
		parts.append(SelectDraw.COURSE_NAME.get(c, c))
	var lo := int(f["level_min"])
	var hi := int(f["level_max"])
	if lo != SongFilter.LEVEL_LO or hi != SongFilter.LEVEL_HI:
		parts.append("★%d" % lo if lo == hi else "★%d–%d" % [lo, hi])
	if f["played"] != "all":
		parts.append(PLAYED_LABEL.get(f["played"], f["played"]))
	if SORT_SHORT.has(sort):
		parts.append(SORT_SHORT[sort])
	var t := String(f["text"]).strip_edges()
	if t != "":
		parts.append("「%s」" % t)
	return " ".join(parts)


## 字放得進 max_w 的最大字級（從 size 往下找，最小 16）
static func fit_size(font: Font, text: String, size: int, max_w: float) -> int:
	var s := size
	while s > 16 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	return s


## 選曲畫面控制項共用的外觀：字型、按鈕（一般／選取中）、輸入欄、字色
static func make_theme(font: Font) -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = BUTTON_FONT
	var normal := _box(PAPER, INK)
	var picked := _box(PICK, INK)
	for s in ["normal", "hover", "focus", "disabled"]:
		t.set_stylebox(s, "Button", normal)
	for s in ["pressed", "hover_pressed"]:
		t.set_stylebox(s, "Button", picked)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_disabled_color"]:
		t.set_color(c, "Button", INK)
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", Color.WHITE)
	t.set_stylebox("normal", "LineEdit", _box(Color.WHITE, INK))
	var ring := _box(Color.WHITE, PICK)
	ring.draw_center = false   # 焦點框只畫外框：不管引擎在字的前或後畫它都不蓋字
	t.set_stylebox("focus", "LineEdit", ring)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("font_color", "Label", INK)
	return t


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(4)
	b.set_corner_radius_all(18)
	b.content_margin_left = 12
	b.content_margin_right = 12
	return b


## 只畫不收輸入的按鈕（SongSelect.feed() 決定按下）
static func make_button(text: String, toggle: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.clip_text = true
	return b


func setup(font: Font, tex: Texture2D = null) -> void:
	_font = font
	_tex = tex
	theme = make_theme(font)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = RECT.position
	size = RECT.size
	visible = false
	if _buttons.is_empty():
		_build()
	queue_redraw()


func set_background(tex: Texture2D) -> void:
	_tex = tex
	queue_redraw()


## focus＝要強調（標題轉紅）的段："course"／"level"／"played"／"sort"；其他值不強調
func open(filter: Dictionary, sort: String, focus := "") -> void:
	_course = filter["course"]
	_lo = clampi(int(filter["level_min"]), SongFilter.LEVEL_LO, SongFilter.LEVEL_HI)
	_hi = clampi(int(filter["level_max"]), _lo, SongFilter.LEVEL_HI)
	_played = filter["played"]
	_text = filter["text"]
	_sort = sort
	for k: String in _headers:
		_headers[k].add_theme_color_override("font_color", EMPHASIS if k == focus else INK)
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


## 某個按鈕在基準座標的範圍（測試與 SongSelect 用）
func rect_of(key: String) -> Rect2:
	var b: Button = _buttons[key]
	return Rect2(position + b.position, b.size)


func keys() -> Array:
	return _buttons.keys()


func button(key: String) -> Button:
	return _buttons[key]


func value_label(which: String) -> Label:
	return _values[which]


func _press(key: String) -> void:
	var parts := key.split(":")
	match parts[0]:
		"ok":
			visible = false
			applied.emit(_result(), _sort)
			return
		"course":
			_course = parts[1]
		"played":
			_played = parts[1]
		"sort":
			_sort = parts[1]
		"lo":
			_lo = clampi(_lo + (1 if parts[1] == "+" else -1), SongFilter.LEVEL_LO, SongFilter.LEVEL_HI)
			_hi = maxi(_hi, _lo)
		"hi":
			_hi = clampi(_hi + (1 if parts[1] == "+" else -1), SongFilter.LEVEL_LO, SongFilter.LEVEL_HI)
			_lo = mini(_lo, _hi)
	_sync()


func _result() -> Dictionary:
	var f := SongFilter.default_filter()
	f["course"] = _course
	f["level_min"] = _lo
	f["level_max"] = _hi
	f["played"] = _played
	f["text"] = _text
	return f


func _sync() -> void:
	for key: String in _buttons:
		var b: Button = _buttons[key]
		if not b.toggle_mode:
			continue
		var parts := key.split(":")
		var cur: String = {"course": _course, "played": _played, "sort": _sort}[parts[0]]
		b.set_pressed_no_signal(parts[1] == cur)
	_values["lo"].text = str(_lo)
	_values["hi"].text = str(_hi)


## 版面表：面板內座標。四段（標題一行＋一排 96 高的鈕），最後是 OK
func _build() -> void:
	var w := RECT.size.x - MARGIN * 2.0
	var y := 24.0
	# 難易度：6 顆
	y = _header("course", "難易度", y)
	_row("course", COURSE_OPTS, COURSE_LABEL, y, w)
	y += BUTTON_H + 20.0
	# ★：下限 −  n  ＋　　上限 −  n  ＋
	y = _header("level", "★（むずかしさ）", y)
	var x := MARGIN
	for which in ["lo", "hi"]:
		var cap := Label.new()
		cap.text = "下限" if which == "lo" else "上限"
		_place_label(cap, Rect2(x, y, 110, BUTTON_H), HEADER_FONT)
		_add_button(which + ":-", "−", false, Rect2(x + 110, y, BUTTON_H, BUTTON_H), VALUE_FONT)
		var v := Label.new()
		_place_label(v, Rect2(x + 110 + BUTTON_H, y, BUTTON_H, BUTTON_H), VALUE_FONT)
		_values[which] = v
		_add_button(which + ":+", "＋", false, Rect2(x + 110 + BUTTON_H * 2.0, y, BUTTON_H, BUTTON_H), VALUE_FONT)
		x += 500.0
	y += BUTTON_H + 20.0
	y = _header("played", "プレイ", y)
	_row("played", SongFilter.PLAYED, PLAYED_LABEL, y, w)
	y += BUTTON_H + 20.0
	y = _header("sort", "並び替え", y)
	_row("sort", SongFilter.SORTS, SORT_LABEL, y, w)
	y += BUTTON_H + 40.0
	_add_button("ok", "OK", false, Rect2((RECT.size.x - 300.0) * 0.5, y, 300, BUTTON_H), HEADER_FONT + 4)


func _header(key: String, text: String, y: float) -> float:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place_label(l, Rect2(MARGIN, y, RECT.size.x - MARGIN * 2.0, 44), HEADER_FONT)
	_headers[key] = l
	return y + 48.0


func _row(group: String, opts: Array[String], labels: Dictionary, y: float, w: float) -> void:
	var n := opts.size()
	var bw := (w - GAP * (n - 1)) / n
	for i in n:
		_add_button("%s:%s" % [group, opts[i]], labels[opts[i]], true, Rect2(MARGIN + i * (bw + GAP), y, bw, BUTTON_H), BUTTON_FONT)


func _add_button(key: String, text: String, toggle: bool, r: Rect2, font_size: int) -> void:
	var b := make_button(text, toggle)
	b.add_theme_font_size_override("font_size", fit_size(_font, text, font_size, r.size.x - 28.0))
	add_child(b)
	b.position = r.position
	b.size = r.size
	_buttons[key] = b


func _place_label(l: Label, r: Rect2, font_size: int) -> void:
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if r.size.x <= 110.0:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	add_child(l)
	l.position = r.position
	l.size = r.size


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _tex != null:
		draw_texture_rect(_tex, r, false)
	else:
		draw_style_box(_box(Color.WHITE, Color.BLACK), r)
