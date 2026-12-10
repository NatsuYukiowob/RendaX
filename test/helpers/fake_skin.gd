class_name FakeSkin
extends SkinLoader
## 測試用假皮膚：照「相對路徑 → 尺寸」表回傳空白貼圖，表裡沒有的回 null。
## 皮膚素材不進 repo，元件又要靠貼圖尺寸算格子與位置 → 幾何測試用這個。

var _sizes: Dictionary
## 被要過的相對路徑（含表裡沒有的）；測「setup 預熱了什麼」「演奏中沒再要新的」用
var asked: Dictionary = {}
## 相對路徑 → FontFile（測試自己給，例：ThemeDB.fallback_font 的複本）；沒給的回 null。被要過的也記進 asked
var fonts: Dictionary = {}
## release() 收到的相對路徑（依呼叫順序攤平）；測「換了什麼就放掉什麼」用
var released: Array = []


## sizes：相對路徑 → Vector2i
func _init(sizes: Dictionary) -> void:
	super("/nonexistent-fake-skin", "")  # 不讀任何皮膚包（不受 TAIKO_SKIN_PACK_DIR 影響）
	_sizes = sizes


func texture(rel: String) -> Texture2D:
	asked[rel] = true
	if not _sizes.has(rel):
		return null
	if not _tex.has(rel):
		var s: Vector2i = _sizes[rel]
		_tex[rel] = ImageTexture.create_from_image(Image.create_empty(s.x, s.y, false, Image.FORMAT_RGBA8))
	return _tex[rel]


func font(rel: String) -> Font:
	asked[rel] = true
	return fonts.get(rel)


func release(paths: PackedStringArray) -> void:
	released.append_array(Array(paths))
	super(paths)
