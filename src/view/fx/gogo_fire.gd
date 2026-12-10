class_name FxGogoFire
extends FxComponent
## Go-Go 中判定圈的火焰循環（Lane/GoGoSoul.png 3840×600 ＝ 8 格 480×600）。持續狀態用 FxClock.gogo／gogo_start／gogo_end，相位用譜面的小節線，不吃事件。
## 時鐘：實際時間（一格 CELL_SEC，跟 BPM 無關；1 拍＝16.36 幀 ≠ 一圈 17.98 幀）。
##
## 數值（60fps）：
## - **加算**：軌道上緣黑框（底色 0）裡 G 83–89 ＝ 素材 alpha 0.70 × G 122；球內 (253,123,48) ＝ 底 (95,38,38)＋0.70×素材（一般混色會是 (207,97,21)）。
##   不透明度照素材 alpha，不另調。
## - **轉 15°（順時針）、原尺寸**，轉軸是素材的球心（格子內 PIVOT_IN_CELL），放在 layout 的 gogo_soul (622,388)：
##   旋轉 15°、位置 (622,388)、縮放 1.0。
##   三個判定圈錨點都不是：judge_frame (619,388) 差 3px，所以用自己的點。
## - **一格 CELL_SEC**：2.247 幀／格。
##   **每段 Go-Go 從第 0 格起，零點＝這段 Go-Go 開始的小節線** → seek 進中段也照算，不需要事件。
## - 上下：在軌道底、Go-Go 底、判定框之上；在音符之下；
##   黃盤在火之上。上段背景上也照畫（尾巴伸出軌道上緣）、
##   被魂槽框蓋住 → LANE 層、COMPONENTS 裡緊接在 lane.gd 之後。
## - **開場**：Go-Go 開始後判定圈那團很大的火光就是這張火焰本身，放大著淡入：
##   縮放 1 → PEAK_SCALE（GROW_SEC）→ 1（SETTLE_SEC），不透明度 0 → 1（FADE_IN_SEC），都是線性。
##   格子照常從小節線起算。回到 1 的那一段是照前面的斜率外插。
##   軌道的 Go-Go 底在開場第 9.3 幀才出現（FxLane）。
## - **結束**：小節線起 FADE_OUT_SEC 線性淡掉、縮放停在結束那一刻的值；比 Go-Go 底（4.8 幀）快。
## - 球邊緣有約 σ4px 的柔化，原因沒查，沒做。

## 一格幾秒（2.25 幀；一圈 8 格 0.300 秒）
const CELL_SEC := 2.25 / 60.0
const CELLS := 8
## 順時針轉幾度
const ROT_DEG := 15.0
## 轉軸在格子裡的位置（皮膚素材的球心：球左右 151–335、球最寬的列 y≈300）
const PIVOT_IN_CELL := Vector2(243, 300)

## 開場：縮放從 1 放大到 PEAK_SCALE 花 GROW_SEC、再縮回 1 到 SETTLE_SEC（從開始的小節線起算，實際秒）
const PEAK_SCALE := 2.5
const GROW_SEC := 5.1 / 60.0
const SETTLE_SEC := 20.6 / 60.0
## 開場的不透明度 0 → 1（實際秒）
const FADE_IN_SEC := 5.5 / 60.0
## 結束的小節線起淡掉（實際秒）
const FADE_OUT_SEC := 2.0 / 60.0

const SOUL := SkinLoader.IMG + "Lane/GoGoSoul.png"


func layer() -> int:
	return EnsoView.Layer.LANE


## 有 Go-Go 的譜（任一路線）才在 setup 載 GoGoSoul（3840×600，RGBA 9.2MB）
func setup(c: FxContext) -> void:
	super(c)
	if c.has_gogo():
		tex(SOUL)


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var age := 0.0  # 這段 Go-Go 開始後的實際秒（格子）
	var open_age := 0.0  # 開場走到哪（Go-Go 中＝age；結束後停在結束那一刻）
	var gain := 0.0
	if clock.gogo:
		age = maxf(clock.age_of(clock.gogo_start), 0.0)
		open_age = age
		gain = minf(age / FADE_IN_SEC, 1.0)
	elif clock.gogo_end != -INF:
		var out_age := maxf(clock.age_of(clock.gogo_end), 0.0)
		if out_age >= FADE_OUT_SEC:
			return out
		age = clock.age_of(clock.gogo_start)
		open_age = (clock.gogo_end - clock.gogo_start) / clock.speed
		gain = minf(open_age / FADE_IN_SEC, 1.0) * (1.0 - out_age / FADE_OUT_SEC)
	if gain < 1e-3:  # 剛好在淡完那一幀，(now − t)／speed 可能算成差一點點、留下 alpha 1e-15 的一筆
		return out
	var t := tex(SOUL)
	if t == null:
		return out
	if is_inf(age):
		age = 0.0  # 沒有譜（gogo 是手動設的）：開始時間不知道，從第 0 格
	var cell := int(floor(age / CELL_SEC + 1e-3)) % CELLS
	var size := Vector2(t.get_width() / float(CELLS), t.get_height())
	var s := open_scale(open_age)
	var pivot := ctx.layout.point("gogo_soul")
	var it := {"tex": SOUL, "src": Rect2(Vector2(cell * size.x, 0), size), "dst": Rect2(pivot - PIVOT_IN_CELL * s, size * s),
			"rot": deg_to_rad(ROT_DEG), "pivot": pivot, "blend": "add"}
	if gain < 1.0:
		it["mod"] = Color(1, 1, 1, gain)
	out.append(it)
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([SOUL])


## 開場第 age 秒（實際）的縮放：線性放大到 PEAK_SCALE 再線性縮回 1
static func open_scale(age: float) -> float:
	if age < GROW_SEC:
		return 1.0 + (PEAK_SCALE - 1.0) * age / GROW_SEC
	if age < SETTLE_SEC:
		return PEAK_SCALE - (PEAK_SCALE - 1.0) * (age - GROW_SEC) / (SETTLE_SEC - GROW_SEC)
	return 1.0
