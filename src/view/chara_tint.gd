class_name CharaTint
extends RefCounted
## 咚醬的換色：皮膚的咚醬素材是紅臉青身，畫出來是青臉紅身——兩個主色互換，
## 米白（鼓框、手腳）、黑框、嘴巴的深紅不變。只看素材像素自己的顏色（不需要遮罩）。
##
## 畫的時候由 shader（chara_tint.gdshader）換：繪製清單的項目帶 "fx": FX，EnsoView 把那一段畫到掛了 material() 的段節點上。
## 包路徑（ASTC）與 PNG 路徑都是同一張素材進 shader → 兩條路徑畫出來一樣；不多存換色後的貼圖、演奏中不在 CPU 上逐像素算。
## apply() 是同一個公式的 GDScript 版（給測試；**改公式要兩邊一起改**）。
##
## 規則（c＝素材的 RGB，0–1、直通 alpha）：
## - 中性軸 n＝米白 NEUTRAL 的方向（黑框與米白混出來的灰都在這條軸上）；c 的色度 x＝c −(c·n)n。
## - 紅臉 FACE 與青身 BODY 的色度幾乎正好相反（0.9°）：p＝x·û（û＝紅臉色度的方向）。p>0 當紅臉族，含量 t＝p／|x_FACE|；
##   p<0 當青身族，t＝−p／|x_BODY|。亮度餘量 s＝(c·n − t·(主色·n))／|NEUTRAL|（「主色×t＋米白×s」，其餘是黑）。
## - 換：c' ＝ c ＋ w·t·(對方 − 自己)，w＝smoothstep(GATE_LO, GATE_HI, s／t)。嘴巴的深紅 (220,20,4) 比紅臉暗，s／t ≈ −0.20 → w＝0 不換；
##   紅臉、青身與它們跟米白／黑的混色 s／t ≈ 0 → w＝1。手機 ASTC 4×4 解回來：嘴 −0.205…−0.196、臉 −0.008…+0.031（p0.1–p99.9），青身 p0.1＝−0.012 離 GATE_HI 0.038、嘴 p99.9＝−0.196 離 GATE_LO 0.046（百分位、不是極值；落進門檻帶只是半換）。
## - 對 c 是一次齊次（c×k → c'×k）、在「主色＋米白＋黑」裡是線性的：同族內（臉／身／米白／黑互相混）跟黑框的反鋸齒、陰影、高光、雙線性取樣、ASTC 的小誤差可以交換。
##   **混色只在同族內可交換**：嘴紅混 ≥7% 米白會翻成青；真素材 6954 萬個不透明像素裡有 50 個（10combomax 的 84.png、111.png，嘴巴暗部約 (98,17,6)）。
## "chara" 設定是 don（どんちゃん）時整個不換色（fx_for）。
## 滿魂的光暈 Max_Effect 不換（換色後的咚醬＋原色光暈）。

## "fx" 的值（FxComponent 清單項目）：這一筆用這個換色畫
const FX := "chara_tint"
## 素材的紅臉、青身（互換）、不動的米白
const FACE := Color8(246, 72, 40)
const BODY := Color8(104, 190, 190)
const NEUTRAL := Color8(246, 238, 222)
## w 的門檻（s／t）：嘴巴 −0.20、臉／身 0 的中間
const GATE_LO := -0.15
const GATE_HI := -0.05

const SHADER := preload("res://src/view/chara_tint.gdshader")


## "chara" 設定 → 清單項目的 "fx"：katsu（かっちゃん，預設）換色；don（どんちゃん）用素材原色，"fx" 為 ""（DrawPainter 當一般混色畫）
static func fx_for(chara: String) -> String:
	return FX if chara == "katsu" else ""


## 讀設定檔的 chara（清洗過，髒值退回 katsu）→ fx_for。三個咚醬元件在 setup 呼叫一次
static func fx_from_settings() -> String:
	return fx_for(Settings.clean_chara(Settings.load_default().get_value(Settings.KEY_CHARA, null)))


## 換色的材質（每次新建；EnsoView 一局建一個、第一次要畫才建）
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("face", _v(FACE))
	m.set_shader_parameter("body", _v(BODY))
	m.set_shader_parameter("neutral", _v(NEUTRAL))
	m.set_shader_parameter("gate", Vector2(GATE_LO, GATE_HI))
	return m


## GDScript 版（同 shader）：素材色 → 畫出來的顏色；alpha 不動
static func apply(c: Color) -> Color:
	var v := _v(c)
	var face := _v(FACE)
	var body := _v(BODY)
	var n := _v(NEUTRAL).normalized()
	var xf := face - face.dot(n) * n
	var xb := body - body.dot(n) * n
	var l := v.dot(n)
	var p := (v - l * n).dot(xf.normalized())
	var red := p > 0.0
	var t := p / xf.length() if red else -p / xb.length()
	var s := (l - t * (face if red else body).dot(n)) / _v(NEUTRAL).length()
	var w := smoothstep(GATE_LO, GATE_HI, s / maxf(t, 1e-6))
	var o := v + w * t * (body - face if red else face - body)
	return Color(o.x, o.y, o.z, c.a)


static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
