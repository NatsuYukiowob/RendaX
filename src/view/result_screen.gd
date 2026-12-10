class_name ResultScreen
extends Control
## 成績畫面：時間線＋背景；面板與角色由 ResultPanel／ResultCast 畫（各自的檔，不改這裡）。
## 時鐘 f＝R0 起算的 60fps 幀（小數）＝age × 60 − LEAD_FRAMES；age＝進成績畫面後的實際秒（_process 累加，**setup() 之後第一次的 delta 不算**：
## 進場那一幀的載入卡住不能把開頭跳過）。
##
## - 每幀的清單（draw_list）＝背景疊＋面板＋星效＋花環＋角色＋黑蓋板（一筆色塊；cover_alpha）。DrawSurface 畫。
## - 輸入：動畫中（age < length）點一下＝跳到時間線尾（f＝LENGTH_*），發 skipped，被跳過的 cue 不補發；
##   BGM 例外：f < 0 時點一下、BGM 還沒發 → 在那一刻發。
##   最終畫面點一下＝開始離場：發 leaving，黑蓋板 FADE_OUT_FRAMES 幀蓋滿後發 closed（只一次）；離場中再點不作用。
##   「點一下」＝觸控按下、滑鼠左鍵按下、ui_accept 按下；放開不算。在 _input 收（早於 GUI 與 _unhandled_input），收到就標成已處理。
##   mouse_filter 維持預設 STOP：底下的演奏畫面不收觸控。
## - 聲音不在這裡播：到時刻發 cue(rel)（cues() 的表，一局一次）；點一下的 don.ogg 與離場硬切由接 skipped／leaving 的人做。
## - 皮膚缺 Image/05.Result/Panel.png（或沒有皮膚）→ 退回文字外殼（describe() 的 Label，黑底）；時鐘、cue、輸入規則、離場淡出都相同，只是不畫素材。

signal cue(rel: String)
signal skipped
signal leaving
signal closed

## 進成績畫面那一刻起，前 18 個 60fps 幀全黑
const LEAD_FRAMES := 18
## 黑蓋板淡入：alpha＝1 − clamp((f − 1) / 22, 0, 1)
const FADE_IN_FRAMES := 22
## 時間線長度（f）：過關／全連／全良 231、失敗 157
const LENGTH_CLEAR := 231
const LENGTH_FAIL := 157
## 離場：黑蓋板線性蓋滿的幀數
const FADE_OUT_FRAMES := 30
const PANEL := "Image/05.Result/Panel.png"
const BGM := "Sound/BGM/Result.ogg"
const SCREEN := Rect2(0, 0, 1920, 1080)
## 每一幀的 delta 上限（秒）：App 從背景回前景時 delta 可能有好幾秒，不夾的話時間線一口氣跳過去、沒發的 cue 在同一幀全部疊在一起響；
## 夾住＝從離開的地方接著走（0.1 秒＝6 幀）
const MAX_DELTA := 0.1
## 幀數比較的容許量（小數累加的誤差；同 FxComponent.anim_frame）
const EPS := 1e-3

## 時間線長度（實際秒，含前 LEAD_FRAMES 幀）
var length: float = 0.0
## 顯示了幾秒（實際秒，_process 累加）
var age: float = 0.0
## cue 的提前量（秒）：cue 在 f ≥ cue.f − cue_lead × 60 時發（呼叫端填輸出延遲）
var cue_lead: float = 0.0

var _data: ResultData = null
var _bg := ResultBg.new()
var _panel := ResultPanel.new()
var _cast := ResultCast.new()
var _surface: DrawSurface = null
var _clip: Control = null  # clip_contents 的裁切框（遊戲區）；_surface 在它裡面、全域原點仍是 (0,0)
var _layout: Layout = null
var _label: Label = null
var _shell := false  # 退回文字外殼
var _cues: Array[Dictionary] = []
var _cue_done: Array[bool] = []
var _first_process := true
var _leave_age := -1.0  # 離場開始後的實際秒；-1＝沒在離場
var _closed := false


func setup(data: ResultData, skin: SkinLoader) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_data = data
	length = length_of(data)
	age = 0.0
	_first_process = true
	_leave_age = -1.0
	_closed = false
	_cues = cues(data)
	_cue_done.clear()
	_cue_done.resize(_cues.size())
	_cue_done.fill(false)
	_shell = skin == null or skin.texture(PANEL) == null
	if _shell:
		if _label == null:
			_label = Label.new()
			_label.set_anchors_preset(Control.PRESET_FULL_RECT)
			_label.add_theme_font_size_override("font_size", 36)
			_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_label)
		_label.text = describe(data)
		_bg = ResultBg.new()
		_panel = ResultPanel.new()
		_cast = ResultCast.new()
	else:
		_bg.setup(data, skin)
		_panel.setup(data, skin)
		_cast.setup(data, skin)
		for p in _bg.textures() + _panel.textures() + _cast.textures():
			skin.texture(p)
	if _surface == null:
		_layout = Layout.load_default()  # 裁切框與 DrawSurface 用同一份
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_clip)  # 在 Label 之後：黑蓋板也蓋在外殼的字上
		_surface = DrawSurface.new()
		_clip.add_child(_surface)
		resized.connect(_fit)
	_surface.setup(skin, _layout)
	_fit()
	_refresh()


## 畫面只畫在遊戲區（1920×1080 基準畫面在視窗裡的位置；做法同 LoadCard）：寬螢幕的黑邊不可以被徽章彈出、白暈溢出的部分畫到。
## 黑邊本身由這個 Control 自己的 _draw（全螢幕黑底）保持全黑
## 不在樹上量不到視窗（LoadCard 踩過）→ 先不排；進樹時大小由 0 變成視窗大小，resized 會再叫一次
func _fit() -> void:
	if _clip == null or not is_inside_tree():
		return
	_fit_to(get_viewport_rect().size)


## DrawSurface 反向位移回視窗原點、大小＝整個視窗（DrawPainter 照 viewport 大小自己加 base 變換）
func _fit_to(vp: Vector2) -> void:
	var r := LoadCard.clip_rect(_layout, vp)
	_clip.position = r.position - global_position
	_clip.size = r.size
	_surface.set_anchors_preset(Control.PRESET_TOP_LEFT)  # DrawSurface.setup() 設的是鋪滿父節點；這裡父節點是裁切框，改成手動
	_surface.position = -r.position
	_surface.size = vp


static func describe(d: ResultData) -> String:
	return "\n".join(PackedStringArray([
		"%s  %s" % [d.title, d.subtitle],
		"%s ★%d  [%s] %s" % [d.course, d.level, d.kind, d.result],
		"score %d  rank %d  crown %s" % [d.score, d.rank, d.crown],
		"good %d  ok %d  bad %d  roll %d  max combo %d" % [d.good, d.ok, d.bad, d.roll_hits, d.max_combo],
		"gauge %.2f%% / norma %.0f%%" % [d.gauge, d.norma],
		("best +%d" % d.best_diff) if d.best_shown else "",
		"",
		"tap to leave",
	]))


## 時間線長度（實際秒，含前 LEAD_FRAMES 幀）：有王冠＝過關類 231，否則 157
static func length_of(d: ResultData) -> float:
	return ((LENGTH_CLEAR if d.crown != "" else LENGTH_FAIL) + LEAD_FRAMES) / 60.0


## 黑蓋板的 alpha。leave_f＝離場開始後幾幀（沒在離場是 −1）
static func cover_alpha(f: float, leave_f: float) -> float:
	var a := 1.0 - clampf((f - 1.0) / FADE_IN_FRAMES, 0.0, 1.0)
	if leave_f >= 0.0:
		a = maxf(a, clampf(leave_f / FADE_OUT_FRAMES, 0.0, 1.0))
	return a


## 聲音的時刻表：[{"f": 觸發的 f, "rel": 皮膚相對路徑}]，依 f 排序。
## 沒有成績段位（rank 0）不播 ScoreRank；王冠音依王冠、失敗播 Sad；Glad_1 只有全連、全良。Gauge／Pon／Glad_2 不播
static func cues(d: ResultData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"f": 0.0, "rel": BGM})
	out.append({"f": 73.0, "rel": "Sound/Result/ScoreDon.ogg"})
	if d.best_shown:
		out.append({"f": 73.0, "rel": "Sound/Result/BestScore_1P.ogg"})
	if d.rank > 0:
		out.append({"f": 118.0, "rel": "Sound/Result/ScoreRank.ogg"})
	var crown_sound := {"clear": "Crown_Clear", "fc": "Crown_FullCombo", "perfect": "Crown_DondaFullCombo"}
	out.append({"f": 134.0, "rel": "Sound/Result/%s.ogg" % crown_sound.get(d.crown, "Sad")})
	if d.crown == "fc" or d.crown == "perfect":
		out.append({"f": 209.0, "rel": "Sound/Result/Glad_1.ogg"})
	return out


## 時間線的時鐘：R0 起算的 60fps 幀（小數）。age ＝ 0 時是 −LEAD_FRAMES
func frame() -> float:
	return age * 60.0 - LEAD_FRAMES


## 把時鐘設到 f 並重畫（渲染工具用；不發 cue）。之後 _process 照常從這裡往後推
func set_frame(f: float) -> void:
	age = (f + LEAD_FRAMES) / 60.0
	_refresh()


## 這一刻的整份清單（由下到上）。純函式：同一個 f／leave_f 回同樣的內容
func draw_list(f: float, leave_f := -1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(_bg.draw_list(f))
	out.append_array(_panel.draw_list(f))
	out.append_array(_bg.star_list(f))
	out.append_array(_bg.bloom_list(f))
	out.append_array(_cast.draw_list(f))
	out.append({"rect": SCREEN, "color": Color(0, 0, 0, cover_alpha(f, leave_f))})
	return out


## 現在這一刻的清單（時鐘與離場狀態）
func current_list() -> Array[Dictionary]:
	return draw_list(frame(), _leave_age * 60.0 if _leave_age >= 0.0 else -1.0)


func _process(delta: float) -> void:
	if _first_process:
		_first_process = false  # 第一幀的 delta 含進場的載入，不算
	else:
		var dt := minf(delta, MAX_DELTA)
		age += dt
		if _leave_age >= 0.0:
			_leave_age += dt
	_emit_cues()
	if _leave_age >= 0.0 and not _closed and _leave_age * 60.0 + EPS >= FADE_OUT_FRAMES:
		_closed = true
		closed.emit()
	_refresh()


func _emit_cues() -> void:
	var f := frame()
	for i in _cues.size():
		if not _cue_done[i] and f + EPS >= float(_cues[i]["f"]) - cue_lead * 60.0:
			_cue_done[i] = true
			cue.emit(_cues[i]["rel"])


func _refresh() -> void:
	if _surface != null:
		_surface.show_list(current_list())
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)


func _input(event: InputEvent) -> void:
	if feed(event):
		get_viewport().set_input_as_handled()


## 這個事件算不算一下；算就 tap() 並回 true
## 第二根以後的手指（index != 0）按下：回 true（標成已處理、不漏到底下）但不算一下——
## 兩指同時落下不然會第一下跳到尾、第二下立刻開始離場，玩家看不到成績
func feed(event: InputEvent) -> bool:
	if event is InputEventScreenTouch and event.pressed and event.index != 0:
		return true
	var press: bool = (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or event.is_action_pressed(&"ui_accept")
	if press:
		tap()
	return press


func tap() -> void:
	if _leave_age >= 0.0:
		return  # 離場中再點不作用
	if age < length:
		age = length
		# 被跳過的音效不補播；BGM 例外：還沒發（f < 0 就點）就在這一刻發
		for i in _cues.size():
			if not _cue_done[i]:
				_cue_done[i] = true
				if _cues[i]["rel"] == BGM:
					cue.emit(BGM)
		skipped.emit()
		_refresh()
		return
	_leave_age = 0.0
	leaving.emit()
	_refresh()
