class_name FxComboBanner
extends FxComponent
## 連段橫幅：連段到 50、100、200…時，畫面上緣展開一張捲軸（Popup/Combo_Base.png 1080×690 ＝ 2 欄 × 3 列，
## 格子 540×230），上面是連段數（Combo_Number，橫幅自己的數字素材）與「コンボ!」（Combo_Text）。吃 &"combo"。
## 時鐘：FxClock.real（年齡一律 clock.age_of）。皮膚設定檔沒有橫幅的時長欄位（`comboCutMotionBeat` 是角色的），
## 照實際時間（60fps 幀）演。
##
## 動作（60fps，到達門檻那一下的判定字出現幀＝第 0 幀）：
## - 捲軸格子左上 (433,10)，每一幀都在這裡（layout.json 的 combo_banner）。只用紅色第 0 欄
##   （第 1 欄藍色，推測是 2P）。
##   第 0–2 幀 第 0 列（捲起）淡入 OPEN_A；第 3–8 幀 第 1 列（展開中）；第 9–96 幀 第 2 列（展開）；
##   第 97–102 幀 第 1 列；第 103–106 幀 第 0 列淡出 CLOSE_A；第 107 幀起消失（共 107 幀 ≈1.78s）。
##   捲軸的不透明度：開場第 0／1 幀 1/3、2/3，收合第 104–106 幀見 CLOSE_A。
## - 數字：紅色第 0 列，原尺寸，整串以 x 617 置中、上緣 y 75、位距 64（50：547／611；100、200、300、500：515／579／643）。
##   「コンボ!」左上 (719,124)，跟位數無關。四位數照同樣外推的話最右一格（675–751）會壓到「コンボ!」。
## - 數字與字一起淡入 TEXT_IN_A（第 5–8 幀，在第 1 列上、整組右移 ROW1_TEXT_DX）、第 9 幀起不透明在定位，
##   第 93–96 幀淡出 TEXT_OUT_A；收合（第 97 幀起）不畫。
## - 哪些連段數會出（shows()）：50、100、200、300、400、500 出；150、250、350、450、550 不出。
##   600 以上照每 100 外推（皮膚的連段語音
##   `Sound/EnsoGame/Combo/1P/` 也是 50、100、200…1400）。
## - 橫幅顯示中又到下一個門檻：新的直接從頭演、舊的不留。
## - 圖層：橫幅蓋在飛行音符上面（音符本體被捲軸邊框切掉），
##   EnsoView.Layer 的 FLYING 在 POPUP 之下。

## 第 0–2 幀第 0 列（捲起）的不透明度
const OPEN_A: Array[float] = [0.33, 0.67, 1.0]
## 第 1 列（展開中）畫到第幾幀（不含）；之後換第 2 列
const OPEN_ROW1_TO := 9
## 從第幾幀起收合：第 1 列 → CLOSE_ROW0_FROM 起第 0 列
const CLOSE_ROW1_FROM := 97
const CLOSE_ROW0_FROM := 103
## 第 103–106 幀第 0 列的不透明度；表跑完就消失
const CLOSE_A: Array[float] = [1.0, 0.8, 0.5, 0.23]
## 數字與字：第 5–8 幀淡入、第 93–96 幀淡出，中間不透明
const TEXT_IN_FROM := 5
const TEXT_IN_A: Array[float] = [0.07, 0.31, 0.59, 0.82]
const TEXT_OUT_FROM := 93
const TEXT_OUT_A: Array[float] = [0.81, 0.58, 0.38, 0.19]
## 第 1 列（展開中）時數字與字的 x 位移（px）
const ROW1_TEXT_DX := 10.0
## 用哪一欄（Combo_Base）、哪一列（Combo_Number）：紅色
const COL := 0
const NUM_ROW := 0

const BASE := SkinLoader.IMG + "Popup/Combo_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Combo_Number.png"
const TEXT := SkinLoader.IMG + "Popup/Combo_Text.png"

var _n: int = 0  # 正在顯示的連段數；0 ＝ 沒有
var _t0: float = 0.0  # 到達門檻那一下的譜面秒


## 連段到 n 時出不出橫幅：50，之後每 100
static func shows(n: int) -> bool:
	return n == 50 or (n >= 100 and n % 100 == 0)


func layer() -> int:
	return EnsoView.Layer.POPUP


## 到得了 50 連段的譜在 setup 就載三張圖（Combo_Base 1080×690 約 3MB），不要等到演奏中才解碼
func setup(c: FxContext) -> void:
	super(c)
	if c.can_reach_combo(50):
		for p in textures():
			tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"combo" and shows(int(ev["n"])):
		_n = int(ev["n"])
		_t0 = float(ev["t"])


func reset() -> void:
	_n = 0


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _n == 0:
		return out
	var f := anim_frame(clock.age_of(_t0))
	if f >= CLOSE_ROW0_FROM + CLOSE_A.size():
		return out
	var row := 2
	var a := 1.0
	if f < OPEN_A.size():
		row = 0
		a = OPEN_A[f]
	elif f < OPEN_ROW1_TO:
		row = 1
	elif f >= CLOSE_ROW0_FROM:
		row = 0
		a = CLOSE_A[f - CLOSE_ROW0_FROM]
	elif f >= CLOSE_ROW1_FROM:
		row = 1
	var base := tex(BASE)
	if base != null:
		var cell := Vector2(base.get_width() / 2.0, base.get_height() / 3.0)
		out.append({"tex": BASE, "dst": Rect2(ctx.layout.point("combo_banner"), cell),
				"src": Rect2(Vector2(COL * cell.x, row * cell.y), cell), "mod": Color(1, 1, 1, a)})
	var ta := _text_alpha(f)
	if ta <= 0.0:
		return out
	var dx := ROW1_TEXT_DX if row == 1 else 0.0
	var num := tex(NUMBER)
	if num != null:
		var cw := num.get_width() / 10.0
		var ch := num.get_height() / 2.0
		var adv := ctx.layout.number("combo_banner_advance")
		var anchor := ctx.layout.point("combo_banner_number")
		var s := str(_n)
		var left := anchor.x - ((s.length() - 1) * adv + cw) / 2.0 + dx
		for i in s.length():
			var d := s.unicode_at(i) - 48
			out.append({"tex": NUMBER, "dst": Rect2(left + i * adv, anchor.y, cw, ch),
					"src": Rect2(d * cw, NUM_ROW * ch, cw, ch), "mod": Color(1, 1, 1, ta)})
	var txt := tex(TEXT)
	if txt != null:
		out.append({"tex": TEXT, "dst": Rect2(ctx.layout.point("combo_banner_text") + Vector2(dx, 0), txt.get_size()),
				"mod": Color(1, 1, 1, ta)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BASE, NUMBER, TEXT])


## 第 f 幀數字與字的不透明度（0 ＝ 不畫）
func _text_alpha(f: int) -> float:
	if f < TEXT_IN_FROM:
		return 0.0
	if f < TEXT_IN_FROM + TEXT_IN_A.size():
		return TEXT_IN_A[f - TEXT_IN_FROM]
	if f < TEXT_OUT_FROM:
		return 1.0
	if f < TEXT_OUT_FROM + TEXT_OUT_A.size():
		return TEXT_OUT_A[f - TEXT_OUT_FROM]
	return 0.0
