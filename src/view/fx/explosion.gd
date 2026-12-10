class_name FxExplosion
extends FxComponent
## 判定圈上的打擊爆炸（加算混色）。吃 &"hit" 事件。時鐘：FxClock.real（年齡一律 clock.age_of）。
## Hit_Explosion 5 欄 × 4 列（列＝良／可／大良／大可），黑底不透明、加算；大音符另疊 Hit_Explosion_Big
## （390×780＝2 列：良／可）的長光芒。黃條與氣球（&"roll_hit"／&"balloon_hit"）不爆炸。
##
## 數值（60fps，打擊幀＝判定字出現那一幀＝第 0 幀）。
## - 欄號：外圈點扣局部背景的 G、R，跟各欄素材比（≈ 0.9 × 素材，各通道上限 255−背景）。
## - 小可、大可的欄號沿用良的表（近似），時間跟良一致。
## - 中心：(617,386)＝ layout.json 的 hit_effect（跟黃盤同一點；
##   從 judge_circle 拆出來——音符的 judge_circle 是 (618,388.5)）。
## - 疊加：連打三下間隔 4 幀，第二下第 0 幀的點是飽和的 → 各自演完、不取代。
## - Hit_Explosion_Big：「縮放 s × 增益 g」，第 4–7 幀與第 12–19 幀有，第 20 幀起沒有。
##   第 8–11 幀被判定圈的黃盤與飽和的點環蓋住：由第 7、12 幀線性內插（黃盤現在由 FxHitDisc 畫；
##   不內插的話會閃一下）。不透明度是由增益換算的近似值（灰帶上的加算會飽和，增益不等於不透明度）。
##   大可的長光芒（灰色）同表。

## 小音符第 f 幀用的欄：f0–1 欄 0、f2–3 欄 1、f4–5 欄 2、f6–7 欄 3、f8 欄 4；f9 起沒有（留一點殘影）
const SMALL_COLS: Array[int] = [0, 0, 1, 1, 2, 2, 3, 3, 4]
## 大音符第 f 幀用的欄（-1＝這一幀不畫點環）：f0 沒有（順序是小鼓 → 判定字與黃盤 → 下一幀點環）、
## f1–4 欄 0、f5–6 欄 1、f7–9 欄 2、f10 欄 3、f11–12 欄 4；f13 起沒有（留一點欄 4 的殘影）
const BIG_COLS: Array[int] = [-1, 0, 0, 0, 0, 1, 1, 2, 2, 2, 3, 4, 4]
## 大音符長光芒第 f 幀的縮放（0＝不畫）與不透明度。第 8–11 幀是第 7、12 幀的內插
const BIG_RAY_SCALE: Array[float] = [0, 0, 0, 0, 0.75, 0.85, 0.9, 0.9, 0.88, 0.86, 0.84, 0.82,
		0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.05, 1.1]
const BIG_RAY_ALPHA: Array[float] = [0, 0, 0, 0, 1.0, 1.0, 0.7, 0.25, 0.4, 0.55, 0.7, 0.85,
		1.0, 1.0, 1.0, 0.85, 0.75, 0.55, 0.4, 0.25]
## 最長的一種（大音符 20 幀）的壽命（實際秒）
const LIFE := 20 / 60.0
## 最多留幾筆（on_event 拿不到時鐘，沒辦法在那裡依年齡丟；過期的 draw_list 會略過）
const MAX_KEPT := 32

const EXPLOSION := SkinLoader.IMG + "Effects/Hit_Explosion.png"
const EXPLOSION_BIG := SkinLoader.IMG + "Effects/Hit_Explosion_Big.png"

var _hits: Array[Dictionary] = []  # [{res, big, t0: 譜面秒}]


func layer() -> int:
	return EnsoView.Layer.EXPLOSION


## 每張譜都用 Hit_Explosion；Hit_Explosion_Big（390×780）draw_list 每幀都要，不值得依譜面分 → 兩張都直接預熱
func setup(c: FxContext) -> void:
	super(c)
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] != &"hit":
		return
	_hits.append({"res": int(ev["res"]), "big": bool(ev["big"]), "t0": float(ev["t"])})
	if _hits.size() > MAX_KEPT:
		_hits.pop_front()


func reset() -> void:
	_hits.clear()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := tex(EXPLOSION)
	if t == null:
		return out
	var w := t.get_width() / 5.0
	var h := t.get_height() / 4.0
	var rays := tex(EXPLOSION_BIG)
	var center := ctx.layout.point("hit_effect")
	for fx in _hits:
		var f := anim_frame(clock.age_of(float(fx["t0"])))
		var big := bool(fx["big"])
		var ok := int(fx["res"]) != Judge.Res.GOOD
		var cols := BIG_COLS if big else SMALL_COLS
		if f < cols.size() and cols[f] >= 0:
			var row := (1 if ok else 0) + (2 if big else 0)
			out.append({"tex": EXPLOSION, "dst": Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h),
					"src": Rect2(cols[f] * w, row * h, w, h), "blend": "add"})
		if big and rays != null and f < BIG_RAY_SCALE.size() and BIG_RAY_SCALE[f] > 0.0:
			var rw := float(rays.get_width())
			var rh := rays.get_height() / 2.0
			var s := BIG_RAY_SCALE[f]
			out.append({"tex": EXPLOSION_BIG,
					"dst": Rect2(center.x - rw * s * 0.5, center.y - rh * s * 0.5, rw * s, rh * s),
					"src": Rect2(0, (1 if ok else 0) * rh, rw, rh),
					"mod": Color(1, 1, 1, BIG_RAY_ALPHA[f]), "blend": "add"})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([EXPLOSION, EXPLOSION_BIG])
