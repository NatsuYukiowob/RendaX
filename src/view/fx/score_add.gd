class_name FxScoreAdd
extends FxComponent
## 加分字：每一下得分在咚醬腳下出一個橘色數字（MiniTaiko/Score.png 第 1 列）。吃 &"hit"（良／可）、
## &"roll_hit"、&"balloon_hit"。時鐘：FxClock.real（年齡一律 clock.age_of）。
##
## 動作（60fps，打擊幀＝判定字出現那一幀＝第 0 幀；偏移校正後用預設 SHIFT 0）：
## - 位置：1400 四位的格子左上在 x 143／173／203／233、y 229（Score.png 39×50 格子，原尺寸）→
##   layout.json 的 score_add 是**最後一位**格子的左上（靠右對齊；700、100 的最後一位也在 233），位距沿用 score_advance（30）。
## - 滑入：整串從右邊 +70px、不透明度 0.33 起，4 幀到定位
##   （SLIDE_DX／SLIDE_A），之後往右漂 1／4／6px、第 8 幀跳回定位。
##   第 −1 幀（判定字前一幀）不畫 → 跟判定字同一幀算第 0 幀。
## - 消失：第 16 幀起每一位各自往上浮、到 −11～−12px 後往下掉並淡出；**從右數第幾位**決定時間
##   （三位數的 700、100 跟四位數的右三位同表）。最右一位第 22 幀不見，最左（第 4 位）第 26 幀不見（DIGIT_DY／DIGIT_A）。
##   往下掉的那 1–2 幀不透明度 0.1–0.85。五位數以上：
##   第 5 位起沿用第 4 位的表、每多一位晚 1 幀。
## - 疊加：下一下早到時舊的照自己的時間演完、新的畫在上面。
## - 數值：這一下的得分。Judge 的分數是 summary() 重算的總和，同一幀判到好幾下時事件派出來時總分已經全加上了，
##   用「事件前後的差」第一個事件會拿到全部、其他拿到 0 → 改照真打的規則逐下算（良／可＝Rules.shinuchi_good／ok，
##   黃條與氣球一下＝Rules.ROLL_POINTS），測試用 summary().score 的差當對照。

## 第 0–8 幀整串的 x 位移（px，往右為正）；第 9 幀起 0
const SLIDE_DX: Array[float] = [70.0, 50.0, 34.0, 19.0, 0.0, 1.0, 4.0, 6.0, 0.0]
## 第 0–4 幀的不透明度；第 5 幀起 1
const SLIDE_A: Array[float] = [0.33, 0.52, 0.66, 0.81, 0.95]
## 從第幾幀起每一位各自上浮、掉落
const RISE_FROM := 16
## 從右數第 r 位，第 RISE_FROM 幀起的 y 位移（px，往下為正）與不透明度；表跑完那一位就消失
const DIGIT_DY: Array = [
	[0.0, -4.0, -7.0, -10.0, -3.0, 20.0],
	[0.0, -3.0, -5.0, -8.0, -11.0, -4.0, 13.0],
	[0.0, -2.0, -4.0, -7.0, -9.0, -11.0, -8.0, 8.0],
	[0.0, -2.0, -3.0, -5.0, -7.0, -9.0, -11.0, -12.0, 5.0, 22.0],
]
const DIGIT_A: Array = [
	[1.0, 1.0, 1.0, 1.0, 0.75, 0.2],
	[1.0, 1.0, 1.0, 1.0, 1.0, 0.75, 0.3],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.85, 0.45],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.1],
]
## Score.png 的列：0 白、1 橘、2 青
const ROW := 1
## 最多留幾筆（on_event 拿不到時鐘，沒辦法在那裡依年齡丟；過期的 draw_list 會略過）
const MAX_KEPT := 32

const SCORE := SkinLoader.IMG + "MiniTaiko/Score.png"

var _nums: Array[Dictionary] = []  # [{value: int, t0: 譜面秒}]，舊的在前
var _pts_judge: Judge = null  # 下面兩個分數是哪個 Judge 的
var _good_pts: int = 0
var _ok_pts: int = 0


func layer() -> int:
	return EnsoView.Layer.CHARA


func setup(c: FxContext) -> void:
	super(c)
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	var value := _points(ev)
	if value <= 0:
		return
	_nums.append({"value": value, "t0": float(ev["t"])})
	if _nums.size() > MAX_KEPT:
		_nums.pop_front()


func reset() -> void:
	_nums.clear()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := tex(SCORE)
	if t == null:
		return out
	var cw := t.get_width() / 10.0
	var ch := t.get_height() / 3.0
	var anchor := ctx.layout.point("score_add")
	var adv := ctx.layout.number("score_advance")
	for num in _nums:
		var f := anim_frame(clock.age_of(float(num["t0"])))
		var v := int(num["value"])
		if v < 10000 and f >= RISE_FROM + DIGIT_DY[3].size():
			continue  # 四位以內的已經全部演完：不用轉字串
		var s := str(v)
		var n := s.length()
		var dx: float = SLIDE_DX[f] if f < SLIDE_DX.size() else 0.0
		var a0: float = SLIDE_A[f] if f < SLIDE_A.size() else 1.0
		for i in n:
			var r := n - 1 - i
			var dy := 0.0
			var a := a0
			var g := f - RISE_FROM - maxi(r - 3, 0)  # 第 5 位起每多一位晚 1 幀
			if g >= 0:
				var row := mini(r, 3)
				if g >= DIGIT_DY[row].size():
					continue
				dy = DIGIT_DY[row][g]
				a *= DIGIT_A[row][g]
			var d := s.unicode_at(i) - 48
			out.append({"tex": SCORE, "dst": Rect2(anchor.x - r * adv + dx, anchor.y + dy, cw, ch),
					"src": Rect2(d * cw, ROW * ch, cw, ch), "mod": Color(1, 1, 1, a)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([SCORE])


## 這一下的得分（不是得分的事件回 0）
func _points(ev: Dictionary) -> int:
	match ev["type"]:
		&"hit":
			if not _ensure_points():
				return 0
			return _good_pts if int(ev["res"]) == Judge.Res.GOOD else _ok_pts
		&"roll_hit", &"balloon_hit":
			return Rules.ROLL_POINTS if ctx != null and ctx.judge != null else 0
	return 0


## 良／可一下的分照 Judge 的算法（真打，用 master 路線）；換了 Judge 就重算
func _ensure_points() -> bool:
	if ctx == null or ctx.judge == null:
		return false
	if _pts_judge != ctx.judge:
		_pts_judge = ctx.judge
		_good_pts = Rules.shinuchi_good(ctx.judge.course.master())
		_ok_pts = Rules.shinuchi_ok(_good_pts)
	return true
