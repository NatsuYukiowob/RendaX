class_name FxGauge
extends FxComponent
## 魂槽：底、填充格、達標後的閃黃、滿魂的彩虹、刻度、魂火、「魂」與「クリア」字。
## 狀態（亮幾格、達標、滿）一律讀 ctx.judge 的現況；&"gauge" 事件只用來取「達標／滿／掉下來」那一刻的譜面秒。
## 時鐘：全部照實際時間（clock.age_of／clock.real），不跟拍子：閃黃週期 31.81 幀 ≠ 2 拍（BPM 220 時 32.73 幀）、
## 彩虹一圈 40.80 幀 ≠ 2.5 拍（BPM 220 時 40.91 幀；照拍的話累積差 0.27 格）；皮膚設定檔沒有魂槽的 Beat 欄位。
##
## 數值（60fps）：
## - 亮幾格 ＝ floor(值 ÷ 2)、第一格沒有特例。值由 Judge 給（良步長截兩位、照登記順序累加），這裡不補。
## - 達標後紅段（第 0 格到 クリア 段之前）每 PULSE_PERIOD 閃一次黃：疊 Gauge_Light 的黃短格，9 幀 PULSE_A。
##   第一次從達標那一幀起；沒有事件（seek 進來）時從實際時間 0 起算。
## - 滿魂：填充換成 Gauge/Rainbow.png（1056×1848 ＝ 24 格 1056×77，norma 80／70／60 各 8 格，跟 Gauge_Base 列同序），
##   貼在 layout 的 gauge_rainbow。一格 RB_FRAME_SEC、相鄰兩格交叉淡變。
##   相位從**第一次滿魂**起算，掉下來再滿不重設。
##   淡入 FADE_IN、掉下來淡出 FADE_OUT。norma 70／60 的那兩組只有素材結構的依據。
## - 魂火 Gauge/Soul_Anime.png（8 格 212×224）貼在 layout 的 soul_fire，一格 FIRE_FRAMES 幀，每次滿魂從第 0 格起。
##   出現與消失照「立刻」做。
## - 「魂」字：沒滿用第 1 列（白），滿魂時白上疊第 2 列（金），α ＝ 0.5 ＋ SOUL_FLICKER_AMP·sin(2π·age／SOUL_FLICKER_SEC)
##   （週期 3.92–3.96 幀、振幅 0.37–0.42；相位從滿魂那一刻起算）。灰（第 0 列）沒看到被用。
## - 新亮一格的光暈：格數變多的那一下，每一個新亮的格子
##   疊 Gauge_Light_Glow 的同色那一欄（4 欄 30×83：紅／青／クリア 段第一格黃／其餘黃，同 Gauge_Light 的欄序）整欄，
##   貼在 (格左緣 + GLOW_OFFSET.x, Gauge_Light 高格上緣 + GLOW_OFFSET.y)，一般混色，35 幀 GLOW_A 淡掉。
##   從格子亮的那一幀起（光暈與格子同一幀出現；不是飛行音符到魂那一刻），掉格不亮、重亮再亮。
##   畫在格子之上、**刻度層之下**（刻度壓暗的格內像素被光暈拉亮不到 4，蓋在上面的話會 +45 以上）。
##   新亮的格子由 &"hit"／&"bad" 事件時讀 ctx.judge 的格數、跟上次的比；基準在 setup／reset 取現況 → seek 不補播。

## 魂槽的格數（測試用的皮膚的 Gauge_Light 亮塊剛好 21px 寬 × 50 格＝ gauge_fill 的寬度）
const GAUGE_CELLS := 50
## 刻度層疊上去的不透明度（底色只被壓暗約三成）
const GAUGE_TICK_ALPHA := 0.28

## 達標後閃黃的週期（實際秒）：31.812 幀
const PULSE_PERIOD := 0.5302
## 閃黃第 0–8 幀疊黃短格的不透明度（R、B 不變、只有 G 漲 → 紅往 Gauge_Light 黃格混）
const PULSE_A: Array[float] = [0.15, 0.37, 0.57, 0.81, 0.95, 0.79, 0.57, 0.38, 0.17]
## 彩虹一格幾秒（一圈 8 格 40.80 幀 ＝ 0.680s）
const RB_FRAME_SEC := 0.085
const RB_FRAMES := 8
## 彩虹淡入第 0–4 幀的不透明度，第 5 幀起不透明
const FADE_IN: Array[float] = [0.15, 0.41, 0.68, 0.71, 0.90]
## 掉下來那一幀起彩虹淡出第 0–5 幀的不透明度，第 6 幀起沒有
const FADE_OUT: Array[float] = [0.98, 0.78, 0.65, 0.50, 0.28, 0.10]
## 魂火一格幾幀（60fps）
const FIRE_FRAMES := 3
const FIRE_CELLS := 8
## 魂字白金閃爍的週期（秒）與振幅
const SOUL_FLICKER_SEC := 3.94 / 60.0
const SOUL_FLICKER_AMP := 0.4
## 新亮一格的光暈：第 0–34 幀的不透明度，第 35 幀起沒有（從各自出現那一幀起算）
const GLOW_A: Array[float] = [0.87, 0.87, 0.86, 0.84, 0.83, 0.81, 0.79, 0.77, 0.75, 0.71, 0.70, 0.68, 0.65, 0.63, 0.60,
		0.57, 0.55, 0.52, 0.49, 0.48, 0.44, 0.41, 0.40, 0.37, 0.34, 0.32, 0.29, 0.25, 0.24, 0.19, 0.17, 0.13, 0.11, 0.08, 0.05]
## 光暈一欄的左上，相對 Gauge_Light 高格的左上 (格左緣, gauge_fill.y − gauge_fill.h)
const GLOW_OFFSET := Vector2(-5, -8)

const BASE := SkinLoader.IMG + "Gauge/Gauge_Base.png"
const LIGHT := SkinLoader.IMG + "Gauge/Gauge_Light.png"
const SOUL := SkinLoader.IMG + "Gauge/Soul_Text.png"
const CLEAR := SkinLoader.IMG + "Gauge/Gauge_Clear_Text.png"
const RAINBOW := SkinLoader.IMG + "Gauge/Rainbow.png"
const FIRE := SkinLoader.IMG + "Gauge/Soul_Anime.png"
const GLOW := SkinLoader.IMG + "Gauge/Gauge_Light_Glow.png"

## 事件取得的時刻（譜面秒）；-INF ＝ reset 之後還沒發生
var _clear_t: float = -INF  # 最近一次達標
var _full_t: float = -INF  # 最近一次滿魂（魂火、魂字從這裡起算）
var _first_full_t: float = -INF  # reset 後第一次滿魂（彩虹相位從這裡起算）
var _drop_t: float = -INF  # 最近一次從滿掉下來
var _lit_seen: int = 0  # 上一次看到的亮格數（新亮一格的基準）
var _glows := {}  # 格子 index → 亮起那一刻（譜面秒）


func layer() -> int:
	return EnsoView.Layer.GAUGE


## 底、格子、字每張譜都用，直接載；有音符的譜（魂槽會動、就可能滿）在 setup 就解碼 Rainbow（1056×1848×4 ＝ 7.8MB）、
## Soul_Anime 與光暈，不要等到滿魂那一幀（新亮一格那一幀）才讀檔解碼。沒有音符的譜不載這三張。
func setup(c: FxContext) -> void:
	super(c)
	for p in [BASE, LIGHT, SOUL, CLEAR]:
		tex(p)
	if _can_fill():
		tex(RAINBOW)
		tex(FIRE)
		tex(GLOW)
	_lit_seen = _lit_now()


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"hit" or ev["type"] == &"bad":
		_note_lit(float(ev["t"]))
		return
	if ev["type"] != &"gauge":
		return
	var t := float(ev["t"])
	if bool(ev["clear"]) and _clear_t == -INF:
		_clear_t = t
	elif not bool(ev["clear"]):
		_clear_t = -INF
	if bool(ev["full"]):
		if _full_t == -INF or _drop_t > _full_t:
			_full_t = t
		if _first_full_t == -INF:
			_first_full_t = t
	elif _full_t > _drop_t:
		_drop_t = t


func reset() -> void:
	_clear_t = -INF
	_full_t = -INF
	_first_full_t = -INF
	_drop_t = -INF
	_glows.clear()
	_lit_seen = _lit_now()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var box := ctx.layout.rect("gauge")
	var base := tex(BASE)
	var norma := 100.0
	var gauge := 0.0
	var judge := ctx.judge
	if judge != null:
		gauge = clampf(judge.summary().gauge, 0.0, 100.0)
		if judge.course != null:
			norma = Rules.norma(judge.course.name)
	var full := gauge >= 100.0
	var cleared := gauge >= norma
	var row := gauge_row(norma)
	var h := 0.0 if base == null else base.get_height() / 9.0
	if base != null:
		out.append({"tex": BASE, "dst": box, "src": Rect2(0, row * h, base.get_width(), h)})
	var rb_a := _rainbow_alpha(clock, full)
	if rb_a > 0.0 and tex(RAINBOW) == null:  # 先看要不要畫才碰貼圖：沒滿的譜不要在這裡把 7.8MB 解碼
		rb_a = 0.0
	var lit := lit_cells(gauge)
	var clear_cell := gauge_clear_cell(norma)
	if rb_a < 1.0:
		_cells(out, lit, clear_cell)
		if cleared:
			_pulse(out, clock, mini(lit, clear_cell))
		_glow(out, clock, lit, clear_cell)
	if rb_a > 0.0:
		_rainbow(out, clock, rb_a, row)
	# 刻度層的格線在素材裡是不透明的黑，疊上去只把底下壓暗約三成
	# （已填 #FA3409 → #B92004、未填 #660000 → #480000，都是 ×0.7；彩虹上也有同樣的暗條）
	if base != null:
		out.append({"tex": BASE, "dst": box, "src": Rect2(0, (6 + row) * h, base.get_width(), h),
				"mod": Color(1, 1, 1, GAUGE_TICK_ALPHA)})
	if full:
		_fire(out, clock)
	_text(out, clock, full, cleared)
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BASE, LIGHT, SOUL, CLEAR, RAINBOW, FIRE, GLOW])


## 亮幾格：floor(值 ÷ 2)。不要寫成 值/100×50：58.0/100×50 ＝ 28.999… 會少一格（÷2 在二進位是精確的）
static func lit_cells(gauge: float) -> int:
	return clampi(floori(gauge / (100.0 / GAUGE_CELLS)), 0, GAUGE_CELLS)


## Gauge_Base 9 列裡，這個クリア門檻該用哪一列（0~2＝1P 紅槽，+6＝對應的刻度層）。
## 黃色達標段起點 832／727／622 ↔ norma 80／70／60%。Rainbow 的三組（每組 8 格）也是這個順序。
static func gauge_row(norma: float) -> int:
	if norma >= 80.0:
		return 0
	return 1 if norma >= 70.0 else 2


## 第幾格（0 起）開始換成クリア 的黃色亮塊。おに（norma 80）是 index 39。
static func gauge_clear_cell(norma: float) -> int:
	return int(roundf(norma / 100.0 * GAUGE_CELLS)) - 1


## 「魂」字用 Soul_Text 的哪一列（85×255＝3 列：灰／白／金）。沒滿用第 1 列（白）；
## 滿魂時是白上疊金在閃（見檔頭），這裡回疊上去的那一列。第 0 列的灰沒看到被用到。
static func soul_row(ratio: float) -> int:
	return 2 if ratio >= 1.0 else 1


## 第 i 格的 [畫面位置, Gauge_Light 來源區]。紅格用下半的 21×33 短格；クリア 段的底圖內框比紅段
## 高一倍（Gauge_Base 第 0 列 y 12..77），用上半的 21×66 高格：第 3 欄＝第一格（左上圓角）、
## 第 4 欄＝其餘。第 5 欄圓角在左下，看起來是 2P（上下翻轉）用的。
static func gauge_cell(i: int, clear_cell: int, fill: Rect2, src: Vector2) -> Array[Rect2]:
	var cw := fill.size.x / float(GAUGE_CELLS)
	var x := fill.position.x + i * cw
	if i < clear_cell:
		return [Rect2(x, fill.position.y, cw, fill.size.y), Rect2(0, src.y, src.x, src.y)]
	var col := 3.0 if i == clear_cell else 4.0
	return [Rect2(x, fill.position.y - fill.size.y, cw, fill.size.y * 2.0),
			Rect2(src.x * col, 0, src.x, src.y * 2.0)]


## 任一路線有音符（魂槽會動）
func _can_fill() -> bool:
	if ctx.judge == null:
		return false
	for path: TjaChart.Path in ctx.judge.course.paths.values():
		for n in path.notes:
			if n.type >= 1 and n.type <= 4:
				return true
	return false


## ctx.judge 現在亮幾格（沒有 Judge 是 0）
func _lit_now() -> int:
	if ctx == null or ctx.judge == null:
		return 0
	return lit_cells(ctx.judge.summary().gauge)


## 判定事件：格數變多 → 每個新亮的格子從 t 起亮光暈；變少只更新基準（掉格不亮）
func _note_lit(t: float) -> void:
	var lit := _lit_now()
	for i in range(_lit_seen, lit):
		_glows[i] = t
	_lit_seen = lit


## 新亮格子的光暈（只畫現在還亮著的格子；第 i 格的欄：紅段 0、クリア 段第一格 2、其餘 3）
func _glow(out: Array[Dictionary], clock: FxClock, lit: int, clear_cell: int) -> void:
	if _glows.is_empty():
		return
	var glow := tex(GLOW)
	if glow == null:
		return
	var fill := ctx.layout.rect("gauge_fill")
	var size := Vector2(glow.get_width() / 4.0, glow.get_height())  # 120×83 → 30×83
	var cw := fill.size.x / float(GAUGE_CELLS)
	var keys := _glows.keys()
	keys.sort()
	for i: int in keys:
		if i >= lit:
			continue
		var f := anim_frame(clock.age_of(_glows[i]))
		if f >= GLOW_A.size():
			continue
		var col := 0.0 if i < clear_cell else (2.0 if i == clear_cell else 3.0)
		var at := Vector2(fill.position.x + i * cw, fill.position.y - fill.size.y) + GLOW_OFFSET
		out.append({"tex": GLOW, "dst": Rect2(at, size), "src": Rect2(Vector2(col * size.x, 0), size),
				"mod": Color(1, 1, 1, GLOW_A[f])})


## 從譜面秒 t 起的實際秒（夾 0）；t 是 -INF（沒有事件，seek 進來）時從實際時間 0 起算
static func _age(clock: FxClock, t: float) -> float:
	return maxf(clock.real if t == -INF else clock.age_of(t), 0.0)


## 彩虹整體的不透明度：滿 → 淡入表（沒有事件＝seek 進來就直接不透明）；剛掉下來 → 淡出表；其餘 0
func _rainbow_alpha(clock: FxClock, full: bool) -> float:
	if full:
		if _full_t == -INF:
			return 1.0
		var f := anim_frame(clock.age_of(_full_t))
		return FADE_IN[f] if f < FADE_IN.size() else 1.0
	if _drop_t == -INF:
		return 0.0
	var g := anim_frame(clock.age_of(_drop_t))
	return FADE_OUT[g] if g < FADE_OUT.size() else 0.0


## 已填的格子。測試用的皮膚的 Gauge_Light（126×66）下半是三種 21×33 的亮塊：
## x0 紅（1P 未達標）、x21 青（2P）、x42 黃（達標後）。格子起點就是 gauge_fill.x、
## 間距 21，おに 的黃格從 index 39 開始，跟 norma 80% × 50 格算出來的一致。
## 沒有 Rainbow 素材時滿魂也停在這裡（50 格，紅＋黃）。
func _cells(out: Array[Dictionary], lit: int, clear_cell: int) -> void:
	if lit <= 0:
		return
	var light := tex(LIGHT)
	if light == null:
		return
	var fill := ctx.layout.rect("gauge_fill")
	var src := Vector2(light.get_width() / 6.0, light.get_height() / 2.0)  # 126×66 → 21×33
	for i in lit:
		var c := gauge_cell(i, clear_cell, fill, src)
		out.append({"tex": LIGHT, "dst": c[0], "src": c[1]})


## 達標後的閃黃：紅段已亮的 red 格（0..red-1）上疊黃短格（Gauge_Light 下半第 2 欄）
func _pulse(out: Array[Dictionary], clock: FxClock, red: int) -> void:
	var light := tex(LIGHT)
	if light == null or red <= 0:
		return
	var f := anim_frame(fposmod(_age(clock, _clear_t), PULSE_PERIOD))
	if f >= PULSE_A.size():
		return
	var fill := ctx.layout.rect("gauge_fill")
	var src := Vector2(light.get_width() / 6.0, light.get_height() / 2.0)
	var mod := Color(1, 1, 1, PULSE_A[f])
	for i in red:
		var c := gauge_cell(i, red, fill, src)
		out.append({"tex": LIGHT, "dst": c[0], "src": Rect2(src.x * 2.0, src.y, src.x, src.y), "mod": mod})


## 彩虹：第 i 格與第 i+1 格照相位的小數部分交叉淡變，整體不透明度 a。
## 先畫 i（α＝a(1−f)/(1−af)）再疊 i+1（α＝af），疊完剛好是 a·((1−f)·第 i 格 ＋ f·第 i+1 格) ＋ (1−a)·底下。
func _rainbow(out: Array[Dictionary], clock: FxClock, a: float, group: int) -> void:
	var rb := tex(RAINBOW)
	var fh := rb.get_height() / float(RB_FRAMES * 3)  # 1848 ／ 24 ＝ 77
	var p := _age(clock, _first_full_t) / RB_FRAME_SEC
	var i := floori(p) % RB_FRAMES
	var f := p - floorf(p)
	var dst := Rect2(ctx.layout.point("gauge_rainbow"), Vector2(rb.get_width(), fh))
	var a0 := 1.0 if a >= 1.0 else a * (1.0 - f) / (1.0 - a * f)
	for k in 2:
		var cell := group * RB_FRAMES + (i + k) % RB_FRAMES
		out.append({"tex": RAINBOW, "dst": dst, "src": Rect2(0, cell * fh, rb.get_width(), fh),
				"mod": Color(1, 1, 1, a0 if k == 0 else a * f)})


## 「魂」後面的火（只在滿魂時）
func _fire(out: Array[Dictionary], clock: FxClock) -> void:
	var fire := tex(FIRE)
	if fire == null:
		return
	var w := fire.get_width() / float(FIRE_CELLS)  # 1696 ／ 8 ＝ 212
	var i := floori(anim_frame(_age(clock, _full_t)) / float(FIRE_FRAMES)) % FIRE_CELLS
	out.append({"tex": FIRE, "dst": Rect2(ctx.layout.point("soul_fire"), Vector2(w, fire.get_height())),
			"src": Rect2(i * w, 0, w, fire.get_height())})


## 魂槽右端的「魂」與達標段上的「クリア」。クリア 在達標那一幀換亮（沒有過渡）。
func _text(out: Array[Dictionary], clock: FxClock, full: bool, cleared: bool) -> void:
	var soul := tex(SOUL)
	if soul != null:
		var w := float(soul.get_width())
		var sh := soul.get_height() / 3.0  # 85×255＝3 列
		var dst := Rect2(ctx.layout.point("soul_text"), Vector2(w, sh))
		out.append({"tex": SOUL, "dst": dst, "src": Rect2(0, sh, w, sh)})
		if full:
			var age := _age(clock, _full_t)
			out.append({"tex": SOUL, "dst": dst, "src": Rect2(0, soul_row(1.0) * sh, w, sh),
					"mod": Color(1, 1, 1, 0.5 + SOUL_FLICKER_AMP * sin(TAU * age / SOUL_FLICKER_SEC))})
	var clear := tex(CLEAR)
	if clear != null:
		var w := float(clear.get_width())
		var ch := clear.get_height() / 2.0  # 90×80＝2 列：0 暗、1 亮
		out.append({"tex": CLEAR, "dst": Rect2(ctx.layout.point("clear_text"), Vector2(w, ch)),
				"src": Rect2(0, (1.0 if cleared else 0.0) * ch, w, ch)})
