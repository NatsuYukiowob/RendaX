class_name FxLaneFlash
extends FxComponent
## 軌道閃色：每按一下整條軌道閃一下（咚 Lane/Red、咔 Lane/Blue）；那一下有打到東西（音符、黃條、氣球）
## 另疊 Lane/Yellow。**跟輸入不跟判定**：吃 &"input"（空打也閃），&"hit"／&"roll_hit"／&"balloon_hit"
## 只是把最後一下標成「打到了」。時鐘：FxClock.real（年齡一律 clock.age_of）。
## 畫在 LANE 層：判定框之上、黃盤與音符之下（EnsoView.COMPONENTS 的順序）。
##
## 數值（60fps，打擊幀＝判定字出現那一幀＝第 0 幀）：
## - 紅、藍共用 ENV：咚的 ΔR（紅＋黃）f6–8 是 0.75／0.49／0.23，咔的 ΔB（只有藍）0.75／0.43／0.20。
## - 素材 1426×219，整片單色、只有 alpha 由左 255 漸到右 4（第 12–206 列）。
## - 混色是加算：紅閃只加 R、藍閃只加 B 與 G（160/255 的比例）、黃加 R 與 G（225/255）；Go-Go 底色不同但增量一樣。
##   增益（素材顏色 × α × 這個值）紅 0.151、藍 0.149、黃 0.146 → GAIN。
## - 黃（Lane/Yellow）只在那一下有打到東西時出現：打中音符（良、可、大音符都一樣）、黃條、氣球；
##   空打沒有黃。黃跟紅／藍同一個包絡。
## - 同時只有一片：新的一下（不管顏色）把舊的換掉、從滿值重新起算；空打也會把上一下的黃一起換掉。
## - 位置：閃色上下緣在 y 288、482 → 素材原尺寸、左上角對齊軌道底 lane 的左上角（兩張素材上方都留 12 列透明）。
## - 判定框之上：判定框內（框 α 0.70）與框外的增量比約 1；在框下面的話會是 0.30。
## - 新的一片在事件那一幀（k）從滿值畫；前一幀（k−1）還是舊的一片。

## 加算增益（紅 0.151、藍 0.149、黃 0.146 取整）
const GAIN := 0.15
## 第 f 幀的包絡（相對 GAIN）：f0–5 滿值、f6–8 淡出，第 9 幀消失。f5 的值在 0.85–1
const ENV: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.75, 0.48, 0.23]

const RED := SkinLoader.IMG + "Lane/Red.png"
const BLUE := SkinLoader.IMG + "Lane/Blue.png"
const YELLOW := SkinLoader.IMG + "Lane/Yellow.png"

var _press: Dictionary = {}  # 最後一下 {t0: 譜面秒, outer, counted}；空＝沒有


func layer() -> int:
	return EnsoView.Layer.LANE


## 每張譜都會按，三張都小 → 直接預熱
func setup(c: FxContext) -> void:
	super(c)
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	match ev["type"]:
		&"input":
			_press = {"t0": float(ev["t"]), "outer": bool(ev["outer"]), "counted": false}
		&"hit", &"roll_hit", &"balloon_hit":
			# 判定事件在同一幀的 advance() 裡才偵測到，那一下的 &"input" 已經先派過了 → 標在最後一下上
			if not _press.is_empty():
				_press["counted"] = true


func reset() -> void:
	_press = {}


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _press.is_empty():
		return out
	var f := anim_frame(clock.age_of(float(_press["t0"])))
	if f >= ENV.size():
		return out
	var mod := Color(1, 1, 1, GAIN * ENV[f])
	var top_left := ctx.layout.rect("lane").position
	var rels: Array[String] = [BLUE if bool(_press["outer"]) else RED]
	if bool(_press["counted"]):
		rels.append(YELLOW)
	for rel in rels:
		var t := tex(rel)
		if t != null:
			out.append({"tex": rel, "dst": Rect2(top_left, Vector2(t.get_width(), t.get_height())),
					"mod": mod, "blend": "add"})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([RED, BLUE, YELLOW])
