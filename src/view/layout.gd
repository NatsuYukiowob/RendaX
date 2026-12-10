class_name Layout
extends RefCounted
## 演奏畫面的版面表。座標一律是 1920×1080 基準，畫的時候用 transform_for() 照視窗等比縮放、置中
## （contain；多出來的是黑邊）。數值放 res://data/layout.json，不屬於皮膚、隨 App 打包，
## 所以不同皮膚要對位時只改這個檔。缺 key 一律回零值，不崩潰。

const PATH := "res://data/layout.json"

var values: Dictionary = {}


static func load_default() -> Layout:
	var l := Layout.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		l.values = data
	else:
		push_error("讀不到 %s，版面全部回零值" % PATH)
	return l


func has(key: String) -> bool:
	return values.has(key)


func rect(key: String) -> Rect2:
	var v: Variant = values.get(key)
	if v is Array and v.size() >= 4:
		return Rect2(v[0], v[1], v[2], v[3])
	return Rect2()


func point(key: String) -> Vector2:
	var v: Variant = values.get(key)
	if v is Array and v.size() >= 2:
		return Vector2(v[0], v[1])
	return Vector2.ZERO


func number(key: String) -> float:
	var v: Variant = values.get(key)
	if v is float or v is int:
		return float(v)
	return 0.0


## 基準解析度；json 的 base 壞掉時退回 1920×1080
func base() -> Vector2:
	var v: Variant = values.get("base")
	if v is Array and v.size() >= 2 and float(v[0]) > 0.0 and float(v[1]) > 0.0:
		return Vector2(v[0], v[1])
	return Vector2(1920, 1080)


## contain 的等比倍率：整個 1920×1080 都要放得進視窗。任一邊無意義時回 1.0
## （不得回 0 或負，否則整個畫面退化、transform 不可逆）
func scale_for(viewport: Vector2) -> float:
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return 1.0
	var b := base()
	return minf(viewport.x / b.x, viewport.y / b.y)


## 基準畫面以外、黑邊各一側的寬（x）與高（y），用基準座標表示。S22+ 2340×1080 ＝ (210, 0)
func margins_for(viewport: Vector2) -> Vector2:
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return Vector2.ZERO
	var b := base()
	var m := (viewport / scale_for(viewport) - b) * 0.5
	return Vector2(maxf(m.x, 0.0), maxf(m.y, 0.0))


## 1920 基準座標 → 螢幕座標。等比縮放、置中；基準畫面以外是黑邊（PlayHud 負責塗黑）
func transform_for(viewport: Vector2) -> Transform2D:
	var s := scale_for(viewport)
	return Transform2D(0.0, Vector2(s, s), 0.0, margins_for(viewport) * s)
