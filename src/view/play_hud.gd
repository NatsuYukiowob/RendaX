class_name PlayHud
extends Control
## 演奏畫面最上層：觸控鼓面、黑邊、兩側的按鈕欄與進度條。
## 只負責「畫」與「把觸控翻成意圖」，實際改時鐘／音訊的是 PlaySession。
## 座標跟 EnsoView 一樣是 1920 基準，縮放自己套 Layout.transform_for()（contain，多出來的是黑邊）。
## 黑邊也用基準座標表示（x < 0 或 > 1920），寬度看 Layout.margins_for()。

signal drum_pressed(side: int, outer: bool)
## 放開進度條時才發（拖曳中每幀 seek 會一直重播音訊）
signal seek_requested(ratio: float)
## 側欄按鈕，值是 BUTTONS 的 action
signal toolbar_action(action: String)

## 觸控鼓面的畫法：輪廓線與半透明看得到後面的舞者，不透明＝無舞者模式。
## 演奏中不能換（2026-11-14：舞者依模式在開曲載或不載）；設定畫面做好之前改 user://settings.json 的 "drum_mode"
enum DrumMode { OUTLINE, TRANSLUCENT, OPAQUE }
## DrumMode 存進 Settings 的字串，順序跟 enum 一樣
const DRUM_MODE_KEYS := ["outline", "translucent", "opaque"]

## 打擊回饋：鼓面往下沉 BOUNCE_PX（1920 基準 px）再彈回來，整段 BOUNCE_MS 毫秒（2026-11-16：不顯示咚咔顏色，
## 改成上下跳動）。只動畫法，判定範圍（layout 的 drum_pad／drum_zone）不跟著動。手感用這兩個數字調
const BOUNCE_PX := 14.0
const BOUNCE_MS := 110
## 輪廓線：白線寬 6、alpha 0.8，外加 2px 深色描邊
const OUTLINE_WIDTH := 6.0
const OUTLINE_ALPHA := 0.8
const OUTLINE_STROKE := 2.0
## 半透明模式的白色填滿
const TRANSLUCENT_ALPHA := 0.28
## 鼓緣的粗細（1920 基準）與顏色
const RIM_WIDTH := 10.0
const RIM_COLOR := Color(0.12, 0.12, 0.12)
## 沒有手指在拖進度條（滑鼠用 -1，所以不能拿 -1 當哨兵）
const NO_TOUCH := -999
## 右側欄由上往下一列一顆，新增按鈕只要加一列。PlaySession 照 action 接。
## practice_only：只在練習工具展開時顯示、吃觸控；收起時後面的按鈕往上補位。
const BUTTONS: Array[Dictionary] = [
	{"action": "pause", "label": "⏸", "practice_only": false},
	{"action": "practice", "label": "練習", "practice_only": false},
	{"action": "auto", "label": "AUTO", "practice_only": false},
	{"action": "speed", "label": "速度", "practice_only": true},
	{"action": "set_a", "label": "A", "practice_only": true},
	{"action": "set_b", "label": "B", "practice_only": true},
	{"action": "clear_ab", "label": "✕", "practice_only": true},
]
## 機器可讀時間碼（左黑邊內，基準座標）：灰底板＋20 格（2 列 × 10 欄）＋十進位數字。
const TIMECODE_PLATE := Rect2(-200, 10, 180, 100)
const TIMECODE_PLATE_COLOR := Color(0.5, 0.5, 0.5)
const TIMECODE_ORIGIN := Vector2(-190, 20)
const TIMECODE_CELL := 14.0
const TIMECODE_GAP := 2.0
const TIMECODE_COLS := 10
const TIMECODE_BITS := 20
## 編碼的偏移：負的譜面時間（前奏）也能編成非負整數
const TIMECODE_BIAS := 10000
const TIMECODE_FONT_SIZE := 28
## 左黑邊比這個窄就整個不畫
const TIMECODE_MIN_MARGIN := 200.0
## 側欄每格高
const BUTTON_HEIGHT := 130.0
## 左側欄的直向進度條：寬、上下留白
const PROGRESS_WIDTH := 80.0
const PROGRESS_INSET := 60.0
## 黑邊比這個窄就放不下側欄 → 改疊在基準畫面左右緣內側這個寬度，墊半透明底
const MIN_SIDE_WIDTH := 150.0
const OVERLAY_ALPHA := 0.55

var skin: SkinLoader = null
var layout: Layout = null
## 暫停時關掉：只擋鼓面，側欄與進度條照常（不然暫停後就按不到「繼續」了）
var drum_enabled: bool = true
## DrumMode。setup() 不重設：PlaySession 在 start() 從 Settings 讀（一局一次）
var drum_mode: int = DrumMode.OUTLINE

var _hit_ms: int = -1  # 最後一次打到鼓面的 ticks_msec；-1＝沒有在跳
var _bounce_y: float = 0.0  # 鼓面現在往下的位移；_process 每幀算，_draw_pad 只讀它
var _progress: float = 0.0  # PlaySession 餵進來的播放進度
var _seek_touch: int = NO_TOUCH
var _seek_ratio: float = 0.0  # 拖曳中的位置，蓋過 _progress
## 練習工具展開中（預設收起）
var expanded: bool = false
## 速度鈕上顯示的倍率，由 PlayMain 餵
var speed: float = 1.0
## 自動演奏中（PlaySession 每幀餵）：自動鈕畫成亮底
var auto_on: bool = false:
	set(v):
		if v != auto_on:
			auto_on = v
			_request_redraw()
## 時間碼顯示的毫秒（譜面時間）。-1 ＝ 不畫；PlaySession 只在自動演奏時餵
var timecode_ms: int = -1:
	set(v):
		if v != timecode_ms:
			timecode_ms = v
			_request_redraw()
## 重畫被要求的次數（測試用）：時間碼與 AUTO 亮底的更新不能靠進度條順便重畫
var redraw_requests: int = 0


func _request_redraw() -> void:
	redraw_requests += 1
	queue_redraw()


static func drum_mode_key(mode: int) -> String:
	return DRUM_MODE_KEYS[mode] if mode >= 0 and mode < DRUM_MODE_KEYS.size() else DRUM_MODE_KEYS[DrumMode.OUTLINE]


## 看不懂的字串（舊版、手改壞的設定檔）回預設輪廓線
static func drum_mode_from_key(key: String) -> int:
	var i := DRUM_MODE_KEYS.find(key)
	return i if i >= 0 else DrumMode.OUTLINE


## ms + 10000 編成 20 位元、高位在前（true ＝ 1）；超出 0…1048575 回空陣列
static func timecode_cells(ms: int) -> Array[bool]:
	var v := ms + TIMECODE_BIAS
	var out: Array[bool] = []
	if v < 0 or v >= (1 << TIMECODE_BITS):
		return out
	for k in TIMECODE_BITS:
		out.append(((v >> (TIMECODE_BITS - 1 - k)) & 1) == 1)
	return out


func setup(s: SkinLoader, l: Layout) -> void:
	skin = s
	layout = l
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # 不然滑鼠事件到不了 _unhandled_input
	_hit_ms = -1
	_bounce_y = 0.0
	expanded = false
	_seek_touch = NO_TOUCH
	_progress = 0.0
	queue_redraw()


## 把一個輸入事件翻成意圖。吃掉了回 true。測試直接呼叫這個，不經 viewport。
func feed(event: InputEvent) -> bool:
	if layout == null:
		return false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var p := _to_base(t.position)
		return _press(t.index, p) if t.pressed else _release(t.index, p)
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		return _drag(d.index, _to_base(d.position))
	if event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.button_index != MOUSE_BUTTON_LEFT:
			return false
		var p := _to_base(m.position)
		return _press(-1, p) if m.pressed else _release(-1, p)
	if event is InputEventMouseMotion:
		return _drag(-1, _to_base((event as InputEventMouseMotion).position))
	return false


## PlaySession 每幀餵進來；拖曳中以手指位置為準
func set_progress(ratio: float) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	if is_equal_approx(r, _progress):
		return
	_progress = r
	if _seek_touch == NO_TOUCH:
		queue_redraw()


## 這顆按鈕目前在畫面上的矩形（1920 基準）；現在沒顯示（收起時的練習鈕、不存在的 action）回空 Rect2
func button_rect(action: String, viewport: Vector2) -> Rect2:
	var col := _side_column(viewport, true)
	var row := 0
	for b: Dictionary in BUTTONS:
		if bool(b["practice_only"]) and not expanded:
			continue
		if b["action"] == action:
			return Rect2(col.position.x, col.position.y + row * BUTTON_HEIGHT, col.size.x, BUTTON_HEIGHT)
		row += 1
	return Rect2()


## 進度條目前在畫面上的矩形（1920 基準）；收起時回空 Rect2
func progress_rect(viewport: Vector2) -> Rect2:
	return _progress_bar(viewport) if expanded else Rect2()


## 側欄的範圍：黑邊夠寬就是整條黑邊，不夠就疊在基準畫面左右緣內側
func _side_column(viewport: Vector2, right: bool) -> Rect2:
	var m := layout.margins_for(viewport)
	var b := layout.base()
	var w := m.x if m.x >= MIN_SIDE_WIDTH else MIN_SIDE_WIDTH
	var x: float
	if m.x >= MIN_SIDE_WIDTH:
		x = b.x if right else -m.x
	else:
		x = b.x - w if right else 0.0
	return Rect2(x, -m.y, w, b.y + m.y * 2.0)


## 進度條的幾何（不管有沒有顯示）：左側欄置中、上下留白
func _progress_bar(viewport: Vector2) -> Rect2:
	var col := _side_column(viewport, false)
	return Rect2(col.get_center().x - PROGRESS_WIDTH * 0.5, col.position.y + PROGRESS_INSET,
			PROGRESS_WIDTH, col.size.y - PROGRESS_INSET * 2.0)


## 目前有顯示的按鈕與進度條優先，其餘位置（含黑邊）都是鼓面觸控區
func _press(index: int, pos: Vector2) -> bool:
	var vp := _viewport_size()
	for b: Dictionary in BUTTONS:
		var action: String = b["action"]
		if not button_rect(action, vp).has_point(pos):
			continue
		match action:
			"practice": expanded = not expanded  # 預設收起，點一下展開
		queue_redraw()
		toolbar_action.emit(action)
		return true
	if progress_rect(vp).has_point(pos):
		_seek_touch = index
		_seek_ratio = _ratio_at(pos)
		queue_redraw()
		return true
	var r := DrumPad.hit(pos, layout.rect("drum_pad"), layout.rect("drum_zone"))
	if drum_enabled and bool(r["hit"]):
		var side := int(r["side"])
		var outer := bool(r["outer"])
		_hit_ms = Time.get_ticks_msec()
		queue_redraw()
		drum_pressed.emit(side, outer)
		return true
	return false


func _drag(index: int, pos: Vector2) -> bool:
	if index != _seek_touch:
		return false
	_seek_ratio = _ratio_at(pos)
	queue_redraw()
	return true


func _release(index: int, pos: Vector2) -> bool:
	if index != _seek_touch:
		return false
	_seek_touch = NO_TOUCH
	var ratio := _ratio_at(pos)
	_progress = ratio
	queue_redraw()
	seek_requested.emit(ratio)
	return true


## 進度條上的 y → 0~1（上端 0%、下端 100%；手指拖出條外就夾住）
func _ratio_at(pos: Vector2) -> float:
	var bar := _progress_bar(_viewport_size())
	if bar.size.y <= 0.0:
		return 0.0
	return clampf((pos.y - bar.position.y) / bar.size.y, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if feed(event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _hit_ms < 0:
		return
	var age := Time.get_ticks_msec() - _hit_ms
	_bounce_y = bounce_offset(age)
	if age > BOUNCE_MS:
		_hit_ms = -1  # 最後再畫一次，鼓面回到原位
	queue_redraw()


## 打到之後 age_ms 毫秒時鼓面往下的位移（1920 基準 px）：半個正弦，沉下去再回來
static func bounce_offset(age_ms: int) -> float:
	if age_ms <= 0 or age_ms >= BOUNCE_MS:
		return 0.0
	return BOUNCE_PX * sin(PI * float(age_ms) / float(BOUNCE_MS))


func _viewport_size() -> Vector2:
	return get_viewport_rect().size


## 螢幕座標 → 1920 基準座標
func _to_base(pos: Vector2) -> Vector2:
	return layout.transform_for(_viewport_size()).affine_inverse() * pos


func _draw() -> void:
	if skin == null or layout == null:
		return
	var vp := _viewport_size()
	draw_set_transform_matrix(layout.transform_for(vp))
	_draw_side_bars(vp)
	_draw_pad()
	_draw_buttons(vp)
	if expanded:  # 收起時進度條不出現也不吃觸控
		_draw_progress(vp)
	_draw_timecode(vp)  # 最後畫：蓋在進度條等東西上面，格子才不會被遮


## 基準畫面以外塗不透明黑：蓋掉 EnsoView 超出去的平鋪背景與飛行音符。
## 往外多塗 1px，縮放後的小數邊界才不會漏出一條。
func _draw_side_bars(viewport: Vector2) -> void:
	var m := layout.margins_for(viewport)
	var b := layout.base()
	if m.x > 0.0:
		draw_rect(Rect2(-m.x - 1.0, -m.y - 1.0, m.x + 1.0, b.y + m.y * 2.0 + 2.0), Color.BLACK)
		draw_rect(Rect2(b.x, -m.y - 1.0, m.x + 1.0, b.y + m.y * 2.0 + 2.0), Color.BLACK)
	if m.y > 0.0:
		draw_rect(Rect2(-m.x - 1.0, -m.y - 1.0, b.x + m.x * 2.0 + 2.0, m.y + 1.0), Color.BLACK)
		draw_rect(Rect2(-m.x - 1.0, b.y, b.x + m.x * 2.0 + 2.0, m.y + 1.0), Color.BLACK)


## 鼓面：畫正圓（2026-11-11 選的）。不用 MiniTaiko 素材——180px 的圖
## 放到 1121px 會糊，而且不靠素材也就不怕皮膚缺圖。打擊時整個鼓面上下跳一下（bounce_offset），不分咚咔、不上色。
func _draw_pad() -> void:
	var pad := layout.rect("drum_pad")
	var c := pad.get_center()
	c.y += _bounce_y
	var r := pad.size.x * 0.5
	match drum_mode:
		DrumMode.OUTLINE:
			draw_arc(c, r, 0.0, TAU, 256, RIM_COLOR, OUTLINE_WIDTH + OUTLINE_STROKE * 2.0)
			draw_arc(c, r, 0.0, TAU, 256, Color(1, 1, 1, OUTLINE_ALPHA), OUTLINE_WIDTH)
		DrumMode.TRANSLUCENT:
			draw_circle(c, r, Color(1, 1, 1, TRANSLUCENT_ALPHA))
			draw_arc(c, r + RIM_WIDTH * 0.5, 0.0, TAU, 256, RIM_COLOR, RIM_WIDTH)
		_:
			draw_circle(c, r + RIM_WIDTH, RIM_COLOR)
			draw_circle(c, r, Color.WHITE)


## 右側欄按鈕。皮膚沒有這組素材 → 自己畫方塊＋字。
func _draw_buttons(viewport: Vector2) -> void:
	var font := skin.font("Font/Default.otf")
	var overlay := layout.margins_for(viewport).x < MIN_SIDE_WIDTH
	for b: Dictionary in BUTTONS:
		var cell := button_rect(b["action"], viewport)
		if not cell.has_area():
			continue
		if overlay:  # 疊在演奏畫面上：墊半透明底才看得清
			draw_rect(cell, Color(0, 0, 0, OVERLAY_ALPHA))
		var on: bool = b["action"] == "auto" and auto_on
		draw_rect(cell.grow(-4.0), Color(1.0, 0.72, 0.2, 0.8) if on else Color(1, 1, 1, 0.12))
		if font != null:
			draw_string(font, cell.position + Vector2(0, cell.size.y * 0.6), _label(b),
					HORIZONTAL_ALIGNMENT_CENTER, cell.size.x, 34, Color(1, 1, 1, 0.95))


func _label(b: Dictionary) -> String:
	match b["action"]:
		"speed": return "%.2fx" % speed
		"practice": return "收起" if expanded else "練習"
	return b["label"]


## 直向進度條（上端 0%）。皮膚沒有這個元件 → 畫純色條。
func _draw_progress(viewport: Vector2) -> void:
	var bar := _progress_bar(viewport)
	var ratio := _seek_ratio if _seek_touch != NO_TOUCH else _progress
	draw_rect(bar, Color(0, 0, 0, OVERLAY_ALPHA))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x, bar.size.y * ratio)), Color(1.0, 0.72, 0.2, 0.85))
	# 拖曳中的把手：放開才會真的跳，先讓玩家看到要跳去哪
	var y := bar.position.y + bar.size.y * ratio
	draw_rect(Rect2(bar.position.x - 6.0, y - 4.0, bar.size.x + 12.0, 8.0), Color(1, 1, 1, 0.9))


## 時間碼要畫什麼（基準座標）：{plate: Rect2, cells: Array[Rect2], on: Array[bool]}。
## 不顯示（ms ＝ -1、超出編碼範圍、左黑邊 <200）回空 Dictionary。_draw 照它畫。
func timecode_layout(ms: int, viewport: Vector2) -> Dictionary:
	if ms == -1 or layout.margins_for(viewport).x < TIMECODE_MIN_MARGIN:
		return {}
	var on := timecode_cells(ms)
	if on.is_empty():
		return {}
	var cells: Array[Rect2] = []
	var step := TIMECODE_CELL + TIMECODE_GAP
	for k in on.size():
		var pos := TIMECODE_ORIGIN + Vector2((k % TIMECODE_COLS) * step, (k / TIMECODE_COLS) * step)
		cells.append(Rect2(pos, Vector2(TIMECODE_CELL, TIMECODE_CELL)))
	return {"plate": TIMECODE_PLATE, "cells": cells, "on": on}


## 左黑邊的時間碼。底板灰、格子純黑白，壓縮後仍分得開；底板四角是解碼時的定位檢查。
func _draw_timecode(viewport: Vector2) -> void:
	var tc := timecode_layout(timecode_ms, viewport)
	if tc.is_empty():
		return
	var plate: Rect2 = tc["plate"]
	draw_rect(plate, TIMECODE_PLATE_COLOR)
	var cells: Array[Rect2] = tc["cells"]
	var on: Array[bool] = tc["on"]
	for k in cells.size():
		draw_rect(cells[k], Color.WHITE if on[k] else Color.BLACK)
	var font := skin.font("Font/Default.otf")
	if font != null:
		draw_string(font, Vector2(plate.position.x, plate.end.y - 12.0), str(timecode_ms),
				HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, TIMECODE_FONT_SIZE, Color.WHITE)
