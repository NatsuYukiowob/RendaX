class_name Aup2Tree
extends RefCounted
## 測試用：在 user:// 下建一棵假皮膚（目錄、Anime.aup2、Config.json、真的小 PNG），給要讀皮膚目錄的元件（背景、選組）用。
## PNG 是真的檔案（Aup2.load_file 只讀檔頭拿尺寸）；貼圖仍由 FakeSkin 的尺寸表給，root 指到這棵樹。

var root := ""
## 寫過的 PNG：皮膚相對路徑 → Vector2i（給 FakeSkin.new()）
var sizes := {}


func _init() -> void:
	root = "user://test_aup2_tree_%d_%d" % [Time.get_ticks_usec(), randi()]
	DirAccess.make_dir_recursive_absolute(root)


## 一個物件：{"file", "w", "h", "frames": [起, 迄], "x": "值或 起,迄,直線移動,0", "y", "rot"（度）, "flip_h": bool}
static func obj(file: String, w: int, h: int, frames: Array, x := "0.00", y := "0.00") -> Dictionary:
	return {"file": file, "w": w, "h": h, "frames": frames, "x": x, "y": y}


## rel_dir/Anime.aup2（場景 w×h、60fps；file 換檔名），物件依序放在 layer 0, 1, 2…；順便寫每張 PNG
func scene(rel_dir: String, w: int, h: int, objs: Array, file := "Anime.aup2") -> void:
	var dir := root.path_join(rel_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var txt := "[project]\r\nversion=2002100\r\n[scene.0]\r\nscene=0\r\nvideo.width=%d\r\nvideo.height=%d\r\nvideo.rate=60\r\n" % [w, h]
	for i in objs.size():
		var o: Dictionary = objs[i]
		var fr: Array = o["frames"]
		txt += "[%d]\r\nlayer=%d\r\nframe=%d,%d\r\n" % [i, i, fr[0], fr[1]]
		txt += "[%d.0]\r\neffect.name=画像ファイル\r\nファイル=D:\\skin\\%s\r\n" % [i, o["file"]]
		txt += "[%d.1]\r\neffect.name=標準描画\r\nX=%s\r\nY=%s\r\nZ軸回転=%s\r\n拡大率=100.000\r\n透明度=0.00\r\n合成モード=通常\r\n" % [
				i, o["x"], o["y"], str(o.get("rot", "0.00"))]
		if o.get("flip_h", false):
			txt += "[%d.2]\r\neffect.name=反転\r\n左右反転=1\r\n" % i
		png(rel_dir.path_join(o["file"]), o["w"], o["h"])
	var f := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
	f.store_string("\uFEFF" + txt)
	f.close()


func png(rel: String, w: int, h: int) -> void:
	var path := root.path_join(rel)
	sizes[rel] = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if not FileAccess.file_exists(path):
		Image.create_empty(w, h, false, Image.FORMAT_RGBA8).save_png(path)


## 掛在這棵樹上的 FakeSkin（貼圖照寫過的 PNG 尺寸給）
func skin() -> FakeSkin:
	var s := FakeSkin.new(sizes)
	s.root = root
	return s


## rel_dir/Config.json（UTF-8 BOM，跟實際的皮膚一樣）
func config(rel_dir: String, data: Dictionary) -> void:
	var dir := root.path_join(rel_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("Config.json"), FileAccess.WRITE)
	f.store_string("\uFEFF" + JSON.stringify(data))
	f.close()


func remove() -> void:
	_rm(root)


static func _rm(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	DirAccess.remove_absolute(path)
