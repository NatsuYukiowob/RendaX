class_name FxFooter
extends FxComponent
## 畫面最下面的 footer 帶（靜態，不用時鐘）。照這一局的組（ctx.sets 的 footer）取 Footer/<n>/0.png：
## 測試用的皮膚每組只有 0.png（1920×66）＋Config.json（x／y／referencePoint 全 0，沒有動畫）。
## 位置照 layout 的 footer（[0,1014,1920,66]）。上下：在舞者之上、觀眾與火柱之下。
## 預熱靠自己：setup() 就取選中那組的圖（不在 SkinLoader.REQUIRED；test_fx_prewarm 擋住「沒預熱」）。

var _path := ""


func layer() -> int:
	return EnsoView.Layer.LOWER


func uses_sets() -> bool:
	return true


func setup(c: FxContext) -> void:
	super(c)
	_path = SkinLoader.IMG + "Footer/%d/0.png" % int(c.sets.get("footer", 0))
	tex(_path)


func draw_list(_clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if tex(_path) != null:
		out.append({"tex": _path, "dst": ctx.layout.rect("footer")})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([_path])
