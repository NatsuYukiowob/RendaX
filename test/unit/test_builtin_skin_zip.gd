extends GutTest

# 包在 APK 裡的 Default Skin（skins/default.zip）：路徑相對於皮膚根，內容要涵蓋 SkinLoader 的必要清單。

const ZIP_PATH := "res://skins/default.zip"
## 刻意不提供的必要項：缺它們時 SkinLoader 走各自的備援（程式畫的魂、無爆炸圖、系統字型）
const INTENTIONAL_GAPS: Array[String] = [
	"Image/04.EnsoGame/Gauge/Soul_Anime.png",
	"Image/04.EnsoGame/Effects/Hit_Explosion.png",
	"Font/Default.otf",
]

var _zip: ZipFile


func before_each() -> void:
	_zip = ZipFile.new()


func after_each() -> void:
	_zip.close()


func _names() -> Dictionary:
	assert_eq(_zip.open(ZIP_PATH), OK, "zip 要能開")
	var set := {}
	for n in _zip.names():
		set[n] = true
	return set


func _index_of(name: String) -> int:
	var all := _zip.names()
	for i in all.size():
		if all[i] == name:
			return i
	return -1


func test_zip_opens_and_has_no_unsafe_names() -> void:
	assert_eq(_zip.open(ZIP_PATH), OK)
	assert_gt(_zip.count(), 100)
	for n in _zip.names():
		assert_true(BuiltinSkin._safe(n), "展開時會被擋的項目名：" + n)


func test_zip_covers_required_assets_except_the_intentional_gaps() -> void:
	var have := _names()
	var missing: Array[String] = []
	for rel in SkinLoader.REQUIRED:
		if rel in INTENTIONAL_GAPS:
			continue
		if not have.has(rel):
			missing.append(rel)
	assert_eq(missing, [] as Array[String], "必要素材缺在 zip 外")
	for gap in INTENTIONAL_GAPS:
		assert_true(gap in SkinLoader.REQUIRED, "清單裡的刻意缺項要真的是必要項：" + gap)
		assert_false(have.has(gap), "刻意不提供卻在 zip 裡：" + gap)


func test_rainbow_gauge_has_the_size_the_code_expects() -> void:
	_names()
	var i := _index_of("Image/04.EnsoGame/Gauge/Rainbow.png")
	assert_gt(i, -1, "Rainbow.png 在 zip 裡")
	var img := Image.new()
	assert_eq(img.load_png_from_buffer(_zip.read(i)), OK)
	assert_eq(Vector2i(img.get_width(), img.get_height()), Vector2i(1056, 1848))


func test_select_and_result_switch_files_are_present() -> void:
	var have := _names()
	assert_true(have.has("Image/02.SongSelect/Bar/0.png"))
	assert_true(have.has("Image/05.Result/Panel.png"))


func test_zip_has_no_stray_entries() -> void:
	var allowed := ["png", "ogg"]
	for n in _names():
		assert_true(n.get_extension() in allowed, "允許清單以外的副檔名：" + n)
		for bad in [".import", ".tmp", ".uid"]:
			assert_false(n.ends_with(bad), "不該進 zip：" + n)
