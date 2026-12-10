class_name FxWhite
extends RefCounted
## 閃白（過關「クリア成功」的字在演出起點後 1.0 秒白一下）：rgb ＝ lerp(素材 rgb, 白, w)、alpha 不變。
##
## 畫的時候由 shader（fx_white.gdshader）做：清單項目帶 "fx": FX，**w 放在 "mod" 的 rgb**（三個通道都放 w；shader 讀 r），
## mod 的 alpha 照常是不透明度。所以帶 FX 的項目 mod＝Color(w, w, w, α)；不閃的時候（w＝0）不要帶 FX，照一般項目畫 mod＝Color(1, 1, 1, α)
## （沒帶 FX 卻放了 w 的 mod 會被當成乘色、畫成黑的）。apply() 是同一個公式的 GDScript 版（給測試；改公式要兩邊一起改）。

## "fx" 的值（FxComponent 清單項目）：這一筆用閃白畫，w＝mod.r
const FX := "white"

const SHADER := preload("res://src/view/fx_white.gdshader")


## 閃白的材質（每次新建；EnsoView 一局建一個、第一次要畫才建）
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	return m


## GDScript 版（同 shader）：素材色 c、白度 w（0–1）→ 畫出來的顏色；alpha 不動
static func apply(c: Color, w: float) -> Color:
	var o := Color(c.r, c.g, c.b).lerp(Color.WHITE, w)
	return Color(o.r, o.g, o.b, c.a)
