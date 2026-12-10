extends GutTest
# CharaMotion 的契約：
# 幀號一律是原始幀號；隔幀只留 i % every == 0；包與 PNG 兩條路徑回同一串幀（位移、尺寸、像素都一樣：咚醬的包區域＝不透明範圍本身、RGBA8 無損）。
# fixture 由測試自己產生（皮膚素材不進 repo）。

const Bake := preload("res://tools/skin_bake.gd")
const DIR := "Image/99.Common/Chara/01.DonChan/normal"

var _root := ""


func before_each() -> void:
	_root = OS.get_user_data_dir().path_join("test_chara_motion_%d" % Time.get_ticks_usec())
	var dir := _root.path_join(DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	# 12 幀 40×30，第 i 幀在 (i, 2) 放一個 3×4 的方塊（顏色依 i 不同，比得出是哪一張）
	for i in 12:
		var img := Image.create_empty(40, 30, false, Image.FORMAT_RGBA8)
		img.fill_rect(Rect2i(i, 2, 3, 4), Color8(10 * i, 200, 255 - 10 * i))
		img.save_png(dir.path_join("%d.png" % i))


func after_each() -> void:
	WavFixture.rm_rf(_root)


func _png(every := 1) -> CharaMotion:
	return CharaMotion.load(SkinLoader.new(_root, ""), DIR, every)


func test_frames_load_in_numeric_order() -> void:
	# 檔名是 0..N.png：字串排序會把 10、11 排在 1 後面
	var m := _png()
	assert_eq(m.count(), 12)
	assert_eq(m.offset_at(10), Vector2(10, 2))
	assert_eq(m.offset_at(2), Vector2(2, 2))


func test_frames_are_trimmed_to_their_content() -> void:
	# 角色圖是 820×599，咚醬只佔中間一塊 → 每幀裁到不透明範圍，省八成記憶體
	var m := _png()
	assert_eq(m.texture_at(0).get_size(), Vector2(3, 4))
	assert_eq(m.canvas, Vector2(40, 30), "原始畫布尺寸要留著，定位用")


func test_missing_dir_is_empty() -> void:
	var m := CharaMotion.load(SkinLoader.new(_root, ""), DIR + "_nope", 3)
	assert_eq(m.count(), 0)
	assert_null(m.texture_at(0))


func test_index_at_loops_over_duration() -> void:
	var m := _png(3)
	assert_eq(m.index_at(0.0, 1.2), 0)
	assert_eq(m.index_at(0.65, 1.2), 6, "原始幀號（12 張），不是留下來的 4 張")
	assert_eq(m.index_at(1.25, 1.2), 0, "超過一輪從頭")
	assert_eq(m.index_at(-0.1, 1.2), 0, "負的時間不能變負索引")


func test_every_keeps_only_multiples_and_uses_original_numbers() -> void:
	var m := _png(3)
	assert_eq(m.count(), 12, "count 是原始張數")
	assert_eq(m.frames.size(), 4, "只讀 0、3、6、9")
	assert_same(m.texture_at(5), m.texture_at(3), "第 5 張 → 第 3 張")
	assert_eq(m.offset_at(5), Vector2(3, 2))
	assert_eq(m.offset_at(11), Vector2(9, 2))
	assert_null(m.texture_at(12), "超出原始張數")


func test_cached_per_dir_and_every() -> void:
	var skin := SkinLoader.new(_root, "")
	assert_same(CharaMotion.load(skin, DIR, 3), CharaMotion.load(skin, DIR, 3), "同一個皮膚、同一個隔幀共用一份")
	assert_ne(CharaMotion.load(skin, DIR, 1), CharaMotion.load(skin, DIR, 3))


func test_pack_and_png_give_the_same_frames() -> void:
	var packs := _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := {"group": "chara/01.DonChan/core", "pack": "chara-test.tpk", "exact": true,
		"items": PackedStringArray([DIR + "/0.png", DIR + "/3.png", DIR + "/6.png", DIR + "/9.png"]),
		"every": {"default": 3}, "counts": {DIR: 12}}
	var r := Bake.bake_group(_root, spec, packs, "rgba8", "atlas")
	assert_eq(Bake.write_manifest(packs, "rgba8", [r["entry"]]), OK)
	var skin := SkinLoader.new(_root, packs)
	assert_true(skin.load_group("chara/01.DonChan/core"), "走包")
	var packed := CharaMotion.load(skin, DIR, 3)
	var png := _png(3)
	assert_true(packed.texture_at(0) is AtlasTexture, "包路徑：圖集頁上的一塊")
	assert_eq((packed.texture_at(0) as AtlasTexture).margin, Rect2(), "不帶 margin（位移只加一次）")
	assert_eq(packed.count(), png.count())
	for i in 12:
		assert_eq(packed.offset_at(i), png.offset_at(i), "第 %d 張的位移" % i)
		assert_eq(packed.texture_at(i).get_size(), png.texture_at(i).get_size(), "第 %d 張的尺寸" % i)
		var a := packed.texture_at(i).get_image()
		var b := png.texture_at(i).get_image()
		a.convert(Image.FORMAT_RGBA8)
		b.convert(Image.FORMAT_RGBA8)
		assert_eq(a.get_data(), b.get_data(), "第 %d 張的像素（RGBA8 無損）" % i)
	assert_eq(skin.frame_count(DIR), 12, "frame_count 讀 manifest 的原始張數")


func test_pack_with_other_every_falls_back_to_png() -> void:
	var packs := _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := {"group": "chara/01.DonChan/core", "pack": "chara-test.tpk", "exact": true,
		"items": PackedStringArray([DIR + "/0.png", DIR + "/3.png", DIR + "/6.png", DIR + "/9.png"]),
		"every": {"default": 3}, "counts": {DIR: 12}}
	var r := Bake.bake_group(_root, spec, packs, "rgba8", "atlas")
	Bake.write_manifest(packs, "rgba8", [r["entry"]])
	var m := CharaMotion.load(SkinLoader.new(_root, packs), DIR, 1)
	assert_eq(m.frames.size(), 12, "包是隔 3、要的是隔 1 → 讀 PNG")
	assert_not_null(m.texture_at(1), "包裡沒有的第 1 張也讀得到")
	assert_false(m.texture_at(1) is AtlasTexture)
	assert_eq(m.offset_at(1), Vector2(1, 2))


func test_truncated_pack_gives_the_png_frames_and_warns_once() -> void:
	# 索引完好、頁資料被截掉（adb 推到一半）：這個動作目錄整個讀 PNG（不是整組 null），警告一次
	var packs := _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := {"group": "chara/01.DonChan/core", "pack": "chara-test.tpk", "exact": true,
		"items": PackedStringArray([DIR + "/0.png", DIR + "/3.png", DIR + "/6.png", DIR + "/9.png"]),
		"every": {"default": 3}, "counts": {DIR: 12}}
	Bake.write_manifest(packs, "rgba8", [Bake.bake_group(_root, spec, packs, "rgba8", "atlas")["entry"]])
	var path := packs.path_join("chara-test.tpk")
	var f := FileAccess.open(path, FileAccess.READ)
	var head := f.get_buffer(f.get_length() - 64)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(head)
	f.close()
	var skin := SkinLoader.new(_root, packs)
	var m := CharaMotion.load(skin, DIR, 3)
	var png := _png(3)
	assert_eq(m.count(), 12)
	for i in 12:
		assert_not_null(m.texture_at(i), "第 %d 張讀得到（PNG）" % i)
		assert_eq(m.offset_at(i), png.offset_at(i), "第 %d 張的位移跟 PNG 一樣" % i)
	assert_false(m.texture_at(0) is AtlasTexture, "不是包的圖")
	assert_not_null(skin.texture(DIR + "/0.png"), "同一包的 texture() 路徑也退回 PNG")
	assert_false(skin.texture(DIR + "/0.png") is AtlasTexture)
	assert_push_warning_count(1, "同一個包只警告一次")


func test_pack_truncated_after_mounting_gives_the_png_frames_and_warns_once() -> void:
	# 掛包（_usable 已判可用）之後檔案才被截短：繞過 _usable 的整包擋，pack_motion 讀頁時缺頁 → 回 {}、整個動作讀 PNG，警告一次
	var packs := _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := {"group": "chara/01.DonChan/core", "pack": "chara-test.tpk", "exact": true,
		"items": PackedStringArray([DIR + "/0.png", DIR + "/3.png", DIR + "/6.png", DIR + "/9.png"]),
		"every": {"default": 3}, "counts": {DIR: 12}}
	Bake.write_manifest(packs, "rgba8", [Bake.bake_group(_root, spec, packs, "rgba8", "atlas")["entry"]])
	var skin := SkinLoader.new(_root, packs)
	assert_true(skin.has_group_pack("chara/01.DonChan/core"), "前提：包可用（_usable 判過了）")
	var path := packs.path_join("chara-test.tpk")
	var f := FileAccess.open(path, FileAccess.READ)
	var head := f.get_buffer(f.get_length() - 64)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(head)
	f.close()
	assert_eq(skin.pack_motion(DIR, 3), {}, "缺頁：回 {}（呼叫端讀 PNG）")
	var m := CharaMotion.load(skin, DIR, 3)
	var png := _png(3)
	assert_eq(m.count(), 12)
	for i in 12:
		assert_not_null(m.texture_at(i), "第 %d 張讀得到（PNG）" % i)
		assert_eq(m.offset_at(i), png.offset_at(i), "第 %d 張的位移跟 PNG 一樣" % i)
	assert_false(m.texture_at(0) is AtlasTexture, "不是包的圖")
	assert_push_warning_count(1, "同一個包只警告一次")


## 真素材：吹氣球的咚醬不隔幀 → 畫出來的第 22、38 張（FxBalloonChara 的 BREAK_FRAMES／BREAK_REST）就是原始的第 22、38 張。
## 包與 PNG 兩條路都驗；期望值（目錄、組名、隔幀 1、幀號 22／38）都是字面值，不 import 元件的常數。隔 3 的話會變成第 21、36 張。
func test_real_balloon_breaking_draws_the_original_frames() -> void:
	var skin_env := OS.get_environment("TAIKO_REF_SKIN")
	if skin_env == "":
		pending("沒有設 TAIKO_REF_SKIN（參考皮膚資料夾；見 tools/local.env.example），略過")
		return
	var root := skin_env
	var dir := "Image/99.Common/Chara/01.DonChan/balloon_breaking"
	if not FileAccess.file_exists(root.path_join(dir).path_join("38.png")):
		pending("沒有皮膚（%s），略過" % root.path_join(dir))
		return
	var every := 1
	var packs := _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := Bake.chara_spec(root, "01.DonChan", "balloon", PackedStringArray(["balloon_breaking"]))
	var r := Bake.bake_group(root, spec, packs, "rgba8", "atlas")
	Bake.write_manifest(packs, "rgba8", [r["entry"]])
	var packed_skin := SkinLoader.new(root, packs)
	assert_true(packed_skin.load_group("chara/01.DonChan/balloon"), "走包")
	var packed := CharaMotion.load(packed_skin, dir, every)
	assert_true(packed.texture_at(22) is AtlasTexture, "包烘的是不隔幀（隔 3 的包會退回 PNG，這條就紅）")
	var paths := {"包": packed, "PNG": CharaMotion.load(SkinLoader.new(root, ""), dir, every)}
	for i: int in [22, 38]:
		var want := Image.load_from_file(root.path_join(dir).path_join("%d.png" % i))
		want.convert(Image.FORMAT_RGBA8)
		var used := want.get_used_rect()
		var want_data := want.get_region(used).get_data()
		for name: String in paths:
			var m: CharaMotion = paths[name]
			var got := m.texture_at(i).get_image()
			got.convert(Image.FORMAT_RGBA8)
			assert_eq(m.offset_at(i), Vector2(used.position), "%s：第 %d 張的位移" % [name, i])
			assert_true(got.get_data() == want_data, "%s：畫的第 %d 張就是原始第 %d 張" % [name, i, i])
