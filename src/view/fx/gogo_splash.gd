class_name FxGogoSplash
extends FxComponent
## Go-Go 開始那一刻下段噴的一排火柱（Effects/GoGoSplash.png 2800×1632 ＝ 10 欄 × 3 列 ＝ 30 格 280×544，黑底）。
## 吃 &"gogo"{on}（只取開始那一刻）；seek 進 Go-Go 中段沒有事件 → 不補播。
## 時鐘：實際時間（一格 2 幀；30 格 60 幀＝1.0 秒，4 拍是 65.5 幀）。
##
## 數值（60fps）：
## - 時間：開始的小節線後第一幀（＝事件幀）出第 0 格，
##   之後每 2 幀換一格，第 60 幀起不再變 → FRAMES_PER_CELL。
## - 位置：6 根，每根同一格、同時開始；格子**放大 SCALE**、底貼畫面底（y 1080）；中心 x 在 layout 的 gogo_splash。
##   底 y 1079.4。左右不對稱、間距不等。
## - **加算**（素材整張 alpha 255、黑底）。不透明度 ALPHA（增益 0.82–0.88）。
## - 上下：在下段背景與 footer 之上（footer 的紅白帶 y 1020–1075 也變亮 +30–57），也在舞者與觀眾之上（舞者在 Go-Go 中
##   變亮 +14～+28）→ LOWER 層、COMPONENTS 裡在 mob.gd 之後。

## 一格幾幀（60fps）
const FRAMES_PER_CELL := 2
const CELLS := 30
const COLS := 10
## 格子放大倍數（底緣貼 lower_bg 的下緣）
const SCALE := 1.2
## 加算的不透明度
const ALPHA := 0.85

const SPLASH := SkinLoader.IMG + "Effects/GoGoSplash.png"

var _t0: float = -INF  # 最近一次 Go-Go 開始的譜面秒；-INF ＝ 沒有


func layer() -> int:
	return EnsoView.Layer.LOWER


## 有 Go-Go 的譜（任一路線）才在 setup 載 GoGoSplash（2800×1632，RGBA 18.3MB）
func setup(c: FxContext) -> void:
	super(c)
	if c.has_gogo():
		tex(SPLASH)


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"gogo" and bool(ev["on"]):
		_t0 = float(ev["t"])


func reset() -> void:
	_t0 = -INF


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _t0 == -INF:
		return out
	var cell := anim_frame(clock.age_of(_t0)) / FRAMES_PER_CELL
	if cell >= CELLS:
		return out
	var t := tex(SPLASH)
	if t == null:
		return out
	var size := Vector2(t.get_width() / float(COLS), t.get_height() / float(CELLS / COLS))
	var src := Rect2(Vector2((cell % COLS) * size.x, (cell / COLS) * size.y), size)
	var big := size * SCALE
	var bottom := ctx.layout.rect("lower_bg").end.y
	for x: float in _columns():
		out.append({"tex": SPLASH, "src": src, "dst": Rect2(Vector2(x - big.x / 2.0, bottom - big.y), big),
				"blend": "add", "mod": Color(1, 1, 1, ALPHA)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([SPLASH])


## 每根柱子的中心 x（layout 的 gogo_splash，一串數字）
func _columns() -> Array:
	var v: Variant = ctx.layout.values.get("gogo_splash")
	return v if v is Array else []
