class_name FxJudgeText
extends FxComponent
## 判定字（良／可／不可）。吃 &"hit"／&"bad" 事件。時鐘：FxClock.real（年齡一律 clock.age_of）。
##
## 動作（60fps，Judge.png 格子；打擊幀＝第 0 幀）：
## - y 序列是格子中心 251／256／260／265／269（定位 269）→ DROP。
## - 沒被取代時：第 0–13 幀不透明，第 14 幀 ≈0.88、15–16 幀 ≈0.55、17 幀 ≈0.19，第 18 幀消失 → FADE。
##   淡出時 y 不動。
## - 同時只有一個字：新的一下打進來，舊的直接被取代（新的從頭落）。
## - 漏打（&"bad" 且 passed）不畫，也不蓋掉正在顯示的字。
## - 按了但時機太差的不可（passed == false）：照良／可的動作畫第三列。

## 第 0–3 幀相對定位的 y 位移（px）；第 4 幀起在定位
const DROP: Array[float] = [-18.0, -13.0, -9.0, -4.0]
## 從第幾幀開始淡出
const FADE_FROM := 14
## 第 14–17 幀的不透明度；之後消失
const FADE: Array[float] = [0.88, 0.55, 0.55, 0.19]
## 總幀數（60fps）與壽命（實際秒）
const FRAMES := FADE_FROM + 4
const LIFE := FRAMES / 60.0
## 最多留幾筆紀錄（on_event 拿不到時鐘，沒辦法在那裡依年齡丟）
const MAX_KEPT := 32

const JUDGE := SkinLoader.IMG + "Judge.png"

## 判定紀錄 [{res: Judge.Res, big: bool, passed: bool, t0: 譜面秒}]（含漏打），EnsoView.effects 就是這一份。
## 畫面上只畫最後一筆不是漏打的
var effects: Array[Dictionary] = []


func layer() -> int:
	return EnsoView.Layer.JUDGE_TEXT


func setup(c: FxContext) -> void:
	super(c)
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	match ev["type"]:
		&"hit":
			_add(int(ev["res"]), bool(ev["big"]), false, float(ev["t"]))
		&"bad":
			var n: TjaChart.Note = ev["note"]
			_add(Judge.Res.BAD, n != null and (n.type == 3 or n.type == 4), bool(ev["passed"]), float(ev["t"]))


func reset() -> void:
	effects.clear()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := tex(JUDGE)
	if t == null:
		return out
	var fx := _shown()
	if fx.is_empty():
		return out
	var f := anim_frame(clock.age_of(float(fx["t0"])))
	if f >= FRAMES:
		return out
	var w := float(t.get_width())
	var h := t.get_height() / 3.0
	var at := ctx.layout.point("judge_text")
	var dy: float = DROP[f] if f < DROP.size() else 0.0
	var a: float = FADE[f - FADE_FROM] if f >= FADE_FROM else 1.0
	var row := clampi(int(fx["res"]) - 1, 0, 2)  # GOOD→良、OK→可、BAD→不可
	out.append({"tex": JUDGE, "dst": Rect2(at.x - w * 0.5, at.y - h * 0.5 + dy, w, h),
			"src": Rect2(0, row * h, w, h), "mod": Color(1, 1, 1, a)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([JUDGE])


func _shown() -> Dictionary:
	for i in range(effects.size() - 1, -1, -1):
		if not bool(effects[i]["passed"]):
			return effects[i]
	return {}


func _add(res: int, big: bool, passed: bool, t0: float) -> void:
	effects.append({"res": res, "big": big, "passed": passed, "t0": t0})
	if effects.size() > MAX_KEPT:
		effects.pop_front()
