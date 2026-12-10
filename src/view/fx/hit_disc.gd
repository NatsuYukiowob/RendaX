class_name FxHitDisc
extends FxComponent
## 判定圈上的黃盤（Effects/Hit_Effects.png 的笑臉圓盤）。吃 &"hit" 事件。時鐘：FxClock.real（年齡一律 clock.age_of）。
## 畫在 LANE 層：判定框與軌道閃色之上、小節線與音符之下（EnsoView.COMPONENTS 的順序）。
##
## 數值（60fps，打擊幀＝判定字出現那一幀＝第 0 幀）：
## - 素材 810×195：195 格線上四格（小良黃、小可白、大良、大可），右邊多 30px 空白 → 格子邊長取素材高度。
## - 位置與大小：格子中心 (617,386)＝ layout.json 的 hit_effect
##   （從 judge_circle 拆出來；音符的 judge_circle 是 (618,388.5)）；
##   縮放每一幀都是 1.0（不放大、不縮小）。
## - 混色：一般混色（不是加算）。
## - 不透明度：四種共用 ALPHA 這張表。
## - 同時只有一張：新的取代舊的。
## - 黃條、氣球的打擊不出黃盤；氣球被氣球本體蓋住。
## - 大音符第 0 幀判定圈內另有加算的光芒與點（不是黃盤，FxExplosion 目前那一幀不畫），那一幀的 α 照小音符畫 1。
## - Go-Go 中判定圈後面有 GoGoSoul 火焰，照平常畫。

## 第 f 幀的不透明度（f0–7 不透明，f8 起淡出，第 20 幀消失）
const ALPHA: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		0.97, 0.88, 0.79, 0.71, 0.63, 0.54, 0.46, 0.39, 0.30, 0.23, 0.15, 0.06]

const DISC := SkinLoader.IMG + "Effects/Hit_Effects.png"

var _hit: Dictionary = {}  # 最後一下 {res, big, t0: 譜面秒}；空＝沒有


func layer() -> int:
	return EnsoView.Layer.LANE


func setup(c: FxContext) -> void:
	super(c)
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"hit":
		_hit = {"res": int(ev["res"]), "big": bool(ev["big"]), "t0": float(ev["t"])}


func reset() -> void:
	_hit = {}


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := tex(DISC)
	if t == null or _hit.is_empty():
		return out
	var f := anim_frame(clock.age_of(float(_hit["t0"])))
	if f >= ALPHA.size():
		return out
	var cell := float(t.get_height())
	var col := (1 if int(_hit["res"]) != Judge.Res.GOOD else 0) + (2 if bool(_hit["big"]) else 0)
	var center := ctx.layout.point("hit_effect")
	out.append({"tex": DISC, "dst": Rect2(center - Vector2(cell, cell) * 0.5, Vector2(cell, cell)),
			"src": Rect2(col * cell, 0, cell, cell), "mod": Color(1, 1, 1, ALPHA[f])})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([DISC])
