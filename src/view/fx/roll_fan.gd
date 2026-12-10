class_name FxRollFan
extends FxComponent
## 連打扇子：黃條打第一下時畫面上緣展開一把扇子（Popup/Roll_Base.png 380×1200 ＝ 1 欄 × 5 列，格子 380×240），
## 上面是這條黃條的打數（Roll_Number 900×108 ＝ 10 欄）與「連打!!」（Roll_Text 89×35）。吃 &"roll_hit"。
## 時鐘：FxClock.real（年齡一律 clock.age_of）。皮膚設定檔沒有連打的時長欄位（角色 Config.json 的 *MotionBeat 沒有連打），
## 所以照實際時間（60fps 幀）演。
##
## 動作（60fps 幀）：
## - 觸發是**第一下**、不是黃條開始（一下都沒打的黃條照「第一下才出」）。
## - 收合跟**最後一下**：最後一下後第 88 幀開始收。
## - 格子左上 (428,26)（layout.json 的 roll_fan）。
##   展開（第一下起）：第 0–2 幀第 0 列（收起）淡入 OPEN_A；第 3–4 幀第 1 列；第 5 幀第 2 列；第 6–7 幀第 3 列；第 8 幀起第 4 列。
##   收合（最後一下起）：第 88 幀第 2 列；第 89–90 幀第 1 列；第 91–95 幀第 0 列淡出 CLOSE_A；第 96 幀起不畫（沒有第 3 列）。
## - 數字：整串以 x 618 置中、平常上緣 y 58（layout.json 的 roll_fan_number）、位距 80（一位數左上 573，兩位數 533／613）。
##   三位數以上照位距外推。「連打!!」左上 (572,170)（roll_fan_text）。
##   數字與字從展開第 5 幀起一起淡入 TEXT_IN_A、第 10 幀起不透明；最後一下後第 84–86 幀淡出 TEXT_OUT_A、第 87 幀起不畫。
##   數字每一下從頭彈一次：只往上拉高、下緣 y 166 不動、寬不變，倍率 BOUNCE_SY。
## - 圖層：扇子蓋在連段橫幅上→ EnsoView.COMPONENTS 排在 combo_banner 之後。
##
## 另外照下面的規則演：
## - 兩下相隔（實際時間）超過停住的長度（扇子已經在收）→ 下一下從第 0 列重新展開；沒超過就只換數字、重算停住。
##   不分是不是同一條黃條：上一條的扇子還停著就打到下一條，扇子不重開，數字換成新黃條的打數（從 1 起）。
## - reset 之後（seek 或變速）第一個 roll_hit 的打數 > 1：Judge 的打數留著（變速不 seek），開場動畫不補播、直接畫展開好的扇子。
##   seek 會清掉 Judge 的打數、小節起點前開始的黃條被跳過（打不到）→ seek 進黃條中段不會有扇子。

## 展開第 0–2 幀第 0 列的不透明度
const OPEN_A: Array[float] = [0.25, 0.5, 0.82]
## 展開時各列從第幾幀起（第 0 列從 0 起）
const OPEN_ROW_FROM: Array[int] = [0, 3, 5, 6, 8]
## 最後一下後第幾幀起收合：第 2 列 → CLOSE_ROW1_FROM 起第 1 列 → CLOSE_ROW0_FROM 起第 0 列淡出
const CLOSE_FROM := 88
const CLOSE_ROW1_FROM := 89
const CLOSE_ROW0_FROM := 91
## 收合第 0 列的不透明度；表跑完就消失
const CLOSE_A: Array[float] = [0.9, 0.68, 0.5, 0.3, 0.07]
## 數字與字：展開第 5–9 幀淡入、最後一下後第 84–86 幀淡出，中間不透明
const TEXT_IN_FROM := 5
const TEXT_IN_A: Array[float] = [0.14, 0.3, 0.47, 0.63, 0.79]
const TEXT_OUT_FROM := 84
const TEXT_OUT_A: Array[float] = [0.82, 0.52, 0.31]
## 數字每一下的縱向倍率（那一下的幀起；之後 1.0）
const BOUNCE_SY: Array[float] = [1.02, 1.05, 1.08, 1.08, 1.07, 1.06, 1.04, 1.02]
## reset 之後接著打（打數 > 1）時當成展開了多少幀
const OPENED_FRAME := 1000
## 相隔譜面秒數超過這個，前面幾下就用不到了（譜面秒＝實際秒×練習速度：停住的 88 幀 ≈ 1.47 秒 × 最快速度 1.0 ＝ 1.47 譜面秒，4.0 有餘裕）
const PRUNE_GAP := 4.0
## 最多留幾下：draw_list() 每幀往回找重開點，長串連打（一直沒停到收合）不要讓它越找越久。
## 留最近 64 下時最舊那下至少是 10 幾幀前（一幀頂多打兩三下），已經展開完、字也不透明，丟掉前面的不影響畫面
const MAX_HITS := 64

const BASE := SkinLoader.IMG + "Popup/Roll_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Roll_Number.png"
const TEXT := SkinLoader.IMG + "Popup/Roll_Text.png"

## 這一串的每一下（譜面秒，依序）。相隔夠久的會在 draw_list() 照練習速度切開（那時才知道速度）；
## 相隔 PRUNE_GAP 以上的前面幾下 on_event 時就丟掉
var _hits := PackedFloat64Array()
var _count: int = 0  # 最近一下的打數（這條黃條第幾下）
var _resumed: bool = false  # 這一串的第一下是 reset 後接著打的（打數 > 1）


func layer() -> int:
	return EnsoView.Layer.POPUP


## 有黃條的譜在 setup 就載三張圖（Roll_Base 380×1200 約 1.8MB），不要等到演奏中才解碼
func setup(c: FxContext) -> void:
	super(c)
	if _has_roll():
		for p in textures():
			tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] != &"roll_hit":
		return
	var t := float(ev["t"])
	if _hits.is_empty():
		_resumed = int(ev["count"]) > 1
	elif t - _hits[_hits.size() - 1] >= PRUNE_GAP:
		_hits.clear()
		_resumed = false
	_hits.append(t)
	if _hits.size() > MAX_HITS:
		_hits = _hits.slice(_hits.size() - MAX_HITS)
		_resumed = false
	_count = int(ev["count"])


func reset() -> void:
	_hits.clear()
	_count = 0
	_resumed = false


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _hits.is_empty():
		return out
	var last := _hits.size() - 1
	var fl := anim_frame(clock.age_of(_hits[last]))
	if fl >= CLOSE_ROW0_FROM + CLOSE_A.size():
		return out
	# 這一次展開是哪一下：往回找第一個「跟前一下相隔（實際時間）已經到收合」的
	var open := 0
	for i in range(last, 0, -1):
		if anim_frame((_hits[i] - _hits[i - 1]) / clock.speed) >= CLOSE_FROM:
			open = i
			break
	var fo := OPENED_FRAME if _resumed and open == 0 else anim_frame(clock.age_of(_hits[open]))
	var row := 4
	var a := 1.0
	if fl >= CLOSE_ROW0_FROM:
		row = 0
		a = CLOSE_A[fl - CLOSE_ROW0_FROM]
	elif fl >= CLOSE_ROW1_FROM:
		row = 1
	elif fl >= CLOSE_FROM:
		row = 2
	else:
		while fo < OPEN_ROW_FROM[row]:
			row -= 1
		if row == 0:
			a = OPEN_A[fo]
	var base := tex(BASE)
	if base != null:
		var cell := Vector2(base.get_width(), base.get_height() / 5.0)
		out.append({"tex": BASE, "dst": Rect2(ctx.layout.point("roll_fan"), cell),
				"src": Rect2(Vector2(0, row * cell.y), cell), "mod": Color(1, 1, 1, a)})
	var ta := _text_alpha(fo, fl)
	if ta <= 0.0:
		return out
	var num := tex(NUMBER)
	if num != null:
		var cw := num.get_width() / 10.0
		var ch := float(num.get_height())
		var sy: float = BOUNCE_SY[fl] if fl < BOUNCE_SY.size() else 1.0
		var adv := ctx.layout.number("roll_fan_advance")
		var anchor := ctx.layout.point("roll_fan_number")
		var bottom := anchor.y + ch
		var s := str(_count)
		var left := anchor.x - ((s.length() - 1) * adv + cw) / 2.0
		for i in s.length():
			var d := s.unicode_at(i) - 48
			out.append({"tex": NUMBER, "dst": Rect2(left + i * adv, bottom - ch * sy, cw, ch * sy),
					"src": Rect2(d * cw, 0, cw, ch), "mod": Color(1, 1, 1, ta)})
	var txt := tex(TEXT)
	if txt != null:
		out.append({"tex": TEXT, "dst": Rect2(ctx.layout.point("roll_fan_text"), txt.get_size()),
				"mod": Color(1, 1, 1, ta)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BASE, NUMBER, TEXT])


## 數字與字的不透明度（0 ＝ 不畫）：fo 是展開起第幾幀、fl 是最近一下起第幾幀
func _text_alpha(fo: int, fl: int) -> float:
	if fo < TEXT_IN_FROM or fl >= TEXT_OUT_FROM + TEXT_OUT_A.size():
		return 0.0
	var a := 1.0
	if fo < TEXT_IN_FROM + TEXT_IN_A.size():
		a = TEXT_IN_A[fo - TEXT_IN_FROM]
	if fl >= TEXT_OUT_FROM:
		a = minf(a, TEXT_OUT_A[fl - TEXT_OUT_FROM])
	return a


## 任一路線有黃條（大小都算；氣球不算）
func _has_roll() -> bool:
	if ctx.judge == null:
		return false
	for path: TjaChart.Path in ctx.judge.course.paths.values():
		for n in path.notes:
			if n.type == 5 or n.type == 6:
				return true
	return false
