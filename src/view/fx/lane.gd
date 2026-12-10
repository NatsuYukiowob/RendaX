class_name FxLane
extends FxComponent
## 軌道底、Go-Go 底、判定框。
## 判定框的中心是 layout.json 的 judge_frame (619,388)，不是音符的 judge_circle (618,388.5)。
##
## Go-Go 底。持續狀態用 FxClock.gogo／gogo_start／gogo_end，不吃事件。
## 時鐘：實際時間（clock.age_of；照魂槽、火焰的慣例）。
## - **加算、不透明度 GOGO_ALPHA**：「底＋g×素材 alpha×素材色」，
##   g＝0.495–0.500；一般混色會把 G、B 壓暗（x 800 (92,38,40)，舊畫法 (108,1,3)）。
## - **原尺寸、左上角對齊 lane**（跟閃色同一張 1426×219 畫布）：Go-Go 色在 y 288–481；舊畫法塞進 lane_band 會壓扁成 y 299–472。
## - 開始：小節線後 ONSET_SEC 才一下子全亮（不淡入；第一幀就是 g 0.488–0.500）。
##   這段空白裡是火焰的開場（FxGogoFire）。
## - 結束：小節線起 FADE_OUT_SEC 線性淡掉（斜率 −0.207／幀、起點 −0.09 幀）。
## seek 進 Go-Go 中段直接是穩態；跳到結束後幾幀內照時間算出淡出中的值。

## Go-Go 底的不透明度（加算）
const GOGO_ALPHA := 0.5
## 開始的小節線之後多久才出現（實際秒；9.3 幀）
const ONSET_SEC := 9.3 / 60.0
## 結束的小節線起淡出的長度（實際秒；4.8 幀）
const FADE_OUT_SEC := 4.8 / 60.0

const BG := SkinLoader.IMG + "Lane/Background_1P.png"
const GOGO := SkinLoader.IMG + "Lane/GoGo.png"
const FRAME := SkinLoader.IMG + "Notes/JudgementFrame.png"


func layer() -> int:
	return EnsoView.Layer.LANE


## 軌道底與判定框每張譜都用；GoGo.png 只有 Go-Go 的譜（任一路線）才載（三張也都在 SkinLoader.REQUIRED，開曲前已進快取）
func setup(c: FxContext) -> void:
	super(c)
	tex(BG)
	tex(FRAME)
	if c.has_gogo():
		tex(GOGO)


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var l := ctx.layout
	if tex(BG) != null:
		out.append({"tex": BG, "dst": l.rect("lane")})
	var level := gogo_level(clock)
	if level > 0.0:
		var t := tex(GOGO)
		if t != null:
			out.append({"tex": GOGO, "dst": Rect2(l.rect("lane").position, Vector2(t.get_width(), t.get_height())),
					"blend": "add", "mod": Color(1, 1, 1, GOGO_ALPHA * level)})
	if tex(FRAME) != null:
		var size := maxf(l.number("note_canvas"), 1.0)
		var dst := Rect2(l.point("judge_frame") - Vector2(size, size) * 0.5, Vector2(size, size))
		out.append({"tex": FRAME, "dst": dst})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BG, GOGO, FRAME])


## Go-Go 底這一刻的強度 0–1（純函式）。結束時還沒過開場延遲的（很短的 Go-Go）就沒有東西可淡
static func gogo_level(clock: FxClock) -> float:
	if clock.gogo:
		return 1.0 if clock.age_of(clock.gogo_start) >= ONSET_SEC else 0.0
	if clock.gogo_end == -INF or (clock.gogo_end - clock.gogo_start) / clock.speed < ONSET_SEC:
		return 0.0
	return clampf(1.0 - clock.age_of(clock.gogo_end) / FADE_OUT_SEC, 0.0, 1.0)
