class_name FxFlyingNotes
extends FxComponent
## 飛行音符：打中的音符從判定圈飛到魂，到達時變黃、變白、背後開花（Soul_Explosion），大音符沿路放煙火（FireWorks）。
## 吃 &"hit"（大小、咚咔照音符）與 &"roll_hit"（黃條每一下飛一顆小的，顏色照 kind ＝ 實際按的咚／咔）。
## 不吃 &"input"：黃條的咚咔已經由 PlayEvents 填進 roll_hit.kind。時鐘：FxClock.real（年齡一律 clock.age_of）。
##
## 動作（60fps）。重點：
## - 幀號 f：事件那一幀（音符從判定圈消失的那幀）＝ 0。起飛跟「音符離開判定圈」綁在一起。
## - 路徑是固定的逐幀表（大小咚咔都一樣），等速約 48.8px／幀的弧；
##   中段最高到中心 y −30（195px 素材約 127px 在畫面外、67px 在內）。第 23、24 步是三次內插。
## - 到達後（第 30＋n 幀）：音符乘黃（藍色分量 0.1→0.8）並蓋上越來越不透明的 Note_Flush 白盤，
##   第 9 幀後拿掉音符、白盤淡出到第 17 幀；花第 1–2 幀小格（8 瓣）白色原尺寸、第 3–18 幀大格（12 瓣）由黃轉紅、
##   放大、最後淡出。大音符的小格被音符本身蓋住（小花外緣半徑 75 < 大音符 89），所以只看得到大格。
## - 煙火只有大音符：一團釘在路徑第 e 步的位置（不跟著音符走），第 e＋3 幀出第 0 格、一幀一格放完 13 格，加算。
##   e 為 2、5、7、10、12、15、17（間隔 3、2 交替）；20 以後照同一個間隔外推。
## 畫的順序：每一顆依事件先後畫 花 → 音符 → 白盤（新的一顆蓋在舊的白盤上），煙火（加算）全部最後畫。

## 第 s 步（s＝0..29）的音符中心，1920×1080 基準。第 f 幀（f＝1..30）在 PATH[f − 1]；f＝0 不畫。
## 第 23、24 步是內插
const PATH: Array[Vector2] = [
	Vector2(641, 339), Vector2(666, 297), Vector2(695, 257), Vector2(726, 220), Vector2(759, 184),
	Vector2(795, 150), Vector2(832, 119), Vector2(871, 90), Vector2(912, 64), Vector2(955, 41),
	Vector2(999, 21), Vector2(1045, 4), Vector2(1092, -9), Vector2(1140, -19), Vector2(1188, -26),
	Vector2(1237, -29), Vector2(1286, -30), Vector2(1334, -28), Vector2(1382, -22), Vector2(1430, -14),
	Vector2(1477, -2), Vector2(1525, 14), Vector2(1570, 32), Vector2(1614, 54), Vector2(1656, 79),
	Vector2(1696, 107), Vector2(1734, 138), Vector2(1770, 171), Vector2(1805, 206), Vector2(1836, 243),
]
## PATH 的判定圈（音符中心，第 −1 步，畫面上不畫）與魂。layout 的 judge_circle／soul_target 跟這兩點不同時，
## 路徑照步數比例線性挪過去（目前兩者相同 → 原樣）。判定圈 (618,388.5)。
const PATH_FROM := Vector2(618, 388.5)
const PATH_TO := Vector2(1836, 243)
## 第幾幀停到魂上（＝ PATH 的步數）
const ARRIVE := 30
## 到達後第 n 幀（n＝1..9）音符的乘色 Color(1, 1, b) 的 b（第 9 幀白盤 α 0.96）
const TINT_B: Array[float] = [0.10, 0.21, 0.31, 0.41, 0.53, 0.60, 0.72, 0.80, 0.81]
## 音符畫到到達後第幾幀（第 10 幀起只剩白盤）
const NOTE_LAST := 9
## 到達後第 n 幀（n＝0..17）Note_Flush 白盤的不透明度（0＝不畫）。第 2–9 幀蓋在音符上、第 10–17 幀單獨淡出；
## 第 10 幀起底下是魂槽的黑底
const FLUSH_A: Array[float] = [0.0, 0.0, 0.11, 0.25, 0.37, 0.48, 0.61, 0.72, 0.84, 0.96,
		0.97, 0.83, 0.71, 0.61, 0.49, 0.37, 0.25, 0.14]
## 小花（Soul_Explosion 第 0 格，8 瓣）：到達後第 1–2 幀，原尺寸、白色（外緣半徑 72）
const SOUL_SMALL_FROM := 1
const SOUL_SMALL_TO := 2
## 大花（第 1 格，12 瓣）：到達後第 3 幀起每幀的縮放（外緣峰半徑÷素材的 107）、乘色的 G（R＝1、B＝0）與不透明度。
## 第 19 幀起沒有
const SOUL_BIG_FROM := 3
const SOUL_BIG_SCALE: Array[float] = [0.81, 0.82, 0.84, 0.86, 0.88, 0.90, 0.93, 0.94, 0.96, 0.98,
		1.02, 1.09, 1.18, 1.27, 1.35, 1.42]
const SOUL_BIG_G: Array[float] = [0.85, 0.78, 0.71, 0.65, 0.56, 0.51, 0.43, 0.36, 0.29, 0.23,
		0.20, 0.20, 0.20, 0.20, 0.20, 0.20]
const SOUL_BIG_A: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		0.93, 0.81, 0.62, 0.44, 0.28, 0.13]
## 煙火：放在第幾步（20 以後外推）、第 e＋FIREWORK_DELAY 幀出第 0 格、格數
const FIREWORK_STEPS: Array[int] = [2, 5, 7, 10, 12, 15, 17, 20, 22, 25, 27]
const FIREWORK_DELAY := 3
const FIREWORK_CELLS := 13
## 壽命（幀）：大花演到到達後第 18 幀
const FRAMES := ARRIVE + SOUL_BIG_FROM + 16
## 最多留幾顆（on_event 拿不到時鐘，沒辦法在那裡依年齡丟；過期的 draw_list 會略過）：
## 壽命 49 幀 ≈0.82 秒 → 每實際秒超過 64 ÷ 0.82 ≈ 78 下才會丟掉還在演的
const MAX_KEPT := 64

const FLY := SkinLoader.IMG + "Notes/Flying/"
const FLUSH := SkinLoader.IMG + "Effects/Note_Flush.png"
const SOUL := SkinLoader.IMG + "Effects/Soul_Explosion.png"
const FIREWORKS := SkinLoader.IMG + "Effects/FireWorks.png"

var _flights: Array[Dictionary] = []  # [{t0: 譜面秒, big: bool, ka: bool}]


func layer() -> int:
	return EnsoView.Layer.FLYING


## layout.json 沒有 soul_target 時報一次錯（不然 Layout 回零值、音符會默默飛向左上角），之後照魂 PATH_TO 畫
func setup(c: FxContext) -> void:
	super(c)
	if c.layout != null and not c.layout.has("soul_target"):
		push_error("FxFlyingNotes：layout.json 沒有 soul_target，改用預設的魂中心 %s" % PATH_TO)
	# 每張譜都用的直接預熱；FireWorks（3328×256）只有大音符被打才用 → 沒有大音符的譜不載
	var big := c.has_note_type([3, 4])
	for p in textures():
		if p != FIREWORKS or big:
			tex(p)


func on_event(ev: Dictionary) -> void:
	match ev["type"]:
		&"hit":
			_add(float(ev["t"]), bool(ev["big"]), int(ev["kind"]) == Judge.KA)
		&"roll_hit":
			_add(float(ev["t"]), false, int(ev["kind"]) == Judge.KA)


func reset() -> void:
	_flights.clear()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sparks: Array[Dictionary] = []
	var from := ctx.layout.point("judge_circle")
	var to := ctx.layout.point("soul_target") if ctx.layout.has("soul_target") else PATH_TO
	for fl in _flights:
		var f := anim_frame(clock.age_of(float(fl["t0"])))
		if f >= FRAMES:
			continue
		var big := bool(fl["big"])
		var cell := 1 if big else 0
		var sprite := FLY + str(cell * 2 + (1 if bool(fl["ka"]) else 0)) + ".png"
		var n := f - ARRIVE  # 到達後第幾幀
		_flower(out, n, to)
		if f >= 1 and n <= NOTE_LAST and tex(sprite) != null:
			var at := to if n >= 0 else _step(f - 1, from, to)
			var item := _centered(sprite, at, Vector2(tex(sprite).get_size()))
			if n >= 1:
				item["mod"] = Color(1, 1, TINT_B[n - 1])
			out.append(item)
		if n >= 0 and n < FLUSH_A.size() and FLUSH_A[n] > 0.0 and tex(FLUSH) != null:
			var w := tex(FLUSH).get_width() / 2.0
			var h := float(tex(FLUSH).get_height())
			var item := _centered(FLUSH, to, Vector2(w, h))
			item["src"] = Rect2(cell * w, 0, w, h)
			item["mod"] = Color(1, 1, 1, FLUSH_A[n])
			out.append(item)
		if big:
			_fireworks(sparks, f, from, to)
	out.append_array(sparks)
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([FLY + "0.png", FLY + "1.png", FLY + "2.png", FLY + "3.png", FLUSH, SOUL, FIREWORKS])


## 第 s 步的位置；layout 的起終點跟 PATH 的端點不同就照步數比例挪
func _step(s: int, from: Vector2, to: Vector2) -> Vector2:
	var w := (s + 1) / float(ARRIVE)
	return PATH[s] + (from - PATH_FROM) * (1.0 - w) + (to - PATH_TO) * w


func _centered(rel: String, at: Vector2, size: Vector2) -> Dictionary:
	return {"tex": rel, "dst": Rect2(at - size * 0.5, size)}


func _flower(out: Array[Dictionary], n: int, at: Vector2) -> void:
	var t := tex(SOUL)
	if t == null:
		return
	var w := t.get_width() / 2.0
	var h := float(t.get_height())
	if n >= SOUL_SMALL_FROM and n <= SOUL_SMALL_TO:
		var item := _centered(SOUL, at, Vector2(w, h))
		item["src"] = Rect2(0, 0, w, h)
		out.append(item)
		return
	var i := n - SOUL_BIG_FROM
	if i < 0 or i >= SOUL_BIG_SCALE.size():
		return
	var item := _centered(SOUL, at, Vector2(w, h) * SOUL_BIG_SCALE[i])
	item["src"] = Rect2(w, 0, w, h)
	item["mod"] = Color(1, SOUL_BIG_G[i], 0, SOUL_BIG_A[i])
	out.append(item)


func _fireworks(out: Array[Dictionary], f: int, from: Vector2, to: Vector2) -> void:
	var t := tex(FIREWORKS)
	if t == null:
		return
	var w := t.get_width() / float(FIREWORK_CELLS)
	var h := float(t.get_height())
	for e in FIREWORK_STEPS:
		var c := f - e - FIREWORK_DELAY
		if c < 0 or c >= FIREWORK_CELLS:
			continue
		var item := _centered(FIREWORKS, _step(e, from, to), Vector2(w, h))
		item["src"] = Rect2(c * w, 0, w, h)
		item["blend"] = "add"
		out.append(item)


func _add(t0: float, big: bool, ka: bool) -> void:
	_flights.append({"t0": t0, "big": big, "ka": ka})
	if _flights.size() > MAX_KEPT:
		_flights.pop_front()
