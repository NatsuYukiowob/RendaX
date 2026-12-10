class_name ImportPanel
extends Control
## 匯入歌曲（zip）的面板：選曲種箱／進度／結果三種模式。位置與大小同 FilterPanel.RECT，SongSelect 的 _ui 底下的子節點。
##
## - 內容全由 show_view(view) 決定，面板自己不藏自己、不記狀態以外的事。view 的形狀（AppMain 產生、SongSelect 原樣轉交）：
##     {} 或 {"mode": ""}                                        藏起來
##     {"mode": "boxes", "boxes": [{"dir": String, "title": String}, …]}   選箱（最後一項是 dir ""＝未分類）
##     {"mode": "progress", "text": String, "cancel": bool}      進度（cancel＝看不看得到取消鈕）
##     {"mode": "result", "text": String}                        結果（text 可多行）
##   進入 boxes 模式時頁數歸 0；同一模式重複 show_view（進度每幀更新）不重建按鈕、不改頁（只有取消鈕有無改變時才重建）。
## - 輸入同 FilterPanel：全部 MOUSE_FILTER_IGNORE、Button 不拿焦點；SongSelect.feed() 判定「點」後呼叫 tap_at(基準座標)，back() 是返回鍵。
##     boxes：點箱→box_chosen(dir)；page:±→換頁；面板外與 back()→cancel_pressed。
##     progress：cancel 鈕→cancel_pressed；面板外不動作；back() 有取消鈕時→cancel_pressed，沒有時不動作。
##     result：ok→ok_pressed；面板外不動作；back()→ok_pressed。
## - 按鈕鍵：box:<i>（i＝boxes 的索引）、page:-、page:+（超過 PER_PAGE 項才有）、cancel、ok。

signal box_chosen(dir: String)
signal cancel_pressed
signal ok_pressed

const TITLE := "どのジャンルに入れますか？"
const CANCEL := "キャンセル"
const OK := "OK"
const COLS := 3
const PER_PAGE := 18

const ROWS := 6
const BOX_Y := 84.0
const ROW_STEP := 110.0
const PAGER_Y := 744.0

var _font: Font = null
var _tex: Texture2D = null
var _mode := ""
var _boxes: Array = []
var _page := 0
var _cancel := false
var _buttons: Dictionary = {}   # 鍵 → Button
var _text_label: Label = null
var _page_label: Label = null


func setup(font: Font, tex: Texture2D = null) -> void:
	_font = font
	_tex = tex
	theme = FilterPanel.make_theme(font)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = FilterPanel.RECT.position
	size = FilterPanel.RECT.size
	visible = false
	queue_redraw()


func set_background(tex: Texture2D) -> void:
	_tex = tex
	queue_redraw()


func show_view(view: Dictionary) -> void:
	var m: String = view.get("mode", "")
	if m != "boxes" and m != "progress" and m != "result":
		_mode = ""
		_clear()
		visible = false
		return
	var rebuild := m != _mode
	_mode = m
	match m:
		"boxes":
			if rebuild:
				_page = 0
			_boxes = view.get("boxes", [])
		"progress":
			var c: bool = view.get("cancel", false)
			rebuild = rebuild or c != _cancel
			_cancel = c
	if rebuild:
		_build()
	if _text_label != null:
		_text_label.text = view.get("text", "")
	visible = true


func mode() -> String:
	return _mode


func page() -> int:
	return _page


## 一次「點」（基準座標，＝這個節點的父座標）
func tap_at(p: Vector2) -> void:
	if not visible:
		return
	if not get_rect().has_point(p):
		if _mode == "boxes":
			cancel_pressed.emit()
		return
	var local := p - position
	for key: String in _buttons:
		var b: Button = _buttons[key]
		if Rect2(b.position, b.size).has_point(local):
			_press(key)
			return


func back() -> void:
	if not visible:
		return
	match _mode:
		"boxes":
			cancel_pressed.emit()
		"progress":
			if _cancel:
				cancel_pressed.emit()
		"result":
			ok_pressed.emit()


## 某個按鈕在基準座標的範圍（測試與 SongSelect 用）
func rect_of(key: String) -> Rect2:
	var b: Button = _buttons[key]
	return Rect2(position + b.position, b.size)


func keys() -> Array:
	return _buttons.keys()


func button(key: String) -> Button:
	return _buttons[key]


func text_label() -> Label:
	return _text_label


func _pages() -> int:
	return maxi(1, ceili(_boxes.size() / float(PER_PAGE)))


func _press(key: String) -> void:
	var parts := key.split(":")
	match parts[0]:
		"box":
			box_chosen.emit(_boxes[int(parts[1])]["dir"])
		"page":
			var np := clampi(_page + (1 if parts[1] == "+" else -1), 0, _pages() - 1)
			if np != _page:
				_page = np
				_build()
		"cancel":
			cancel_pressed.emit()
		"ok":
			ok_pressed.emit()


func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	_buttons.clear()
	_text_label = null
	_page_label = null


func _build() -> void:
	_clear()
	var w := FilterPanel.RECT.size.x - FilterPanel.MARGIN * 2.0
	match _mode:
		"boxes":
			var t := _label(Rect2(FilterPanel.MARGIN, 24, w, 44), FilterPanel.HEADER_FONT)
			t.text = TITLE
			var bw := (w - FilterPanel.GAP * (COLS - 1)) / COLS
			var first := _page * PER_PAGE
			for n in mini(PER_PAGE, _boxes.size() - first):
				var i := first + n
				var r := Rect2(FilterPanel.MARGIN + (n % COLS) * (bw + FilterPanel.GAP), BOX_Y + (n / COLS) * ROW_STEP, bw, FilterPanel.BUTTON_H)
				_add_button("box:%d" % i, _boxes[i]["title"], r, FilterPanel.BUTTON_FONT)
			if _boxes.size() > PER_PAGE:
				_add_button("page:-", "<", Rect2(FilterPanel.MARGIN, PAGER_Y, bw, FilterPanel.BUTTON_H), FilterPanel.HEADER_FONT)
				_page_label = _label(Rect2(FilterPanel.MARGIN + bw + FilterPanel.GAP, PAGER_Y, bw, FilterPanel.BUTTON_H), FilterPanel.VALUE_FONT)
				_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				_page_label.text = "%d / %d" % [_page + 1, _pages()]
				_add_button("page:+", ">", Rect2(FilterPanel.MARGIN + 2.0 * (bw + FilterPanel.GAP), PAGER_Y, bw, FilterPanel.BUTTON_H), FilterPanel.HEADER_FONT)
		"progress", "result":
			_text_label = _label(Rect2(48, 120, 970, 560), FilterPanel.VALUE_FONT)
			_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_text_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			if _mode == "result":
				_add_button("ok", OK, Rect2(383, PAGER_Y, 300, FilterPanel.BUTTON_H), FilterPanel.HEADER_FONT + 4)
			elif _cancel:
				_add_button("cancel", CANCEL, Rect2(383, PAGER_Y, 300, FilterPanel.BUTTON_H), FilterPanel.HEADER_FONT + 4)


func _add_button(key: String, text: String, r: Rect2, font_size: int) -> void:
	var b := FilterPanel.make_button(text, false)
	b.add_theme_font_size_override("font_size", FilterPanel.fit_size(_font, text, font_size, r.size.x - 28.0))
	add_child(b)
	b.position = r.position
	b.size = r.size
	_buttons[key] = b


func _label(r: Rect2, font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	add_child(l)
	l.position = r.position
	l.size = r.size
	return l


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _tex != null:
		draw_texture_rect(_tex, r, false)
	else:
		draw_style_box(FilterPanel._box(Color.WHITE, Color.BLACK), r)
