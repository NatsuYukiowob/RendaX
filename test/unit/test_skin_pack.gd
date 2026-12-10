extends GutTest
# 皮膚包：SkinPack 讀寫、SkinLoader 的包後端（對呼叫端跟 PNG 一樣）、過期／缺檔／格式不支援退回 PNG、釋放。
# fixture 皮膚與包都由測試自己產生（RGBA8：headless 沒有 ASTC）；SkinLoader 一律明給包的資料夾，不吃外面的 TAIKO_SKIN_PACK_DIR。

const Bake := preload("res://tools/skin_bake.gd")
const Main := preload("res://src/play/play_main.gd")
const IMG := "Image/04.EnsoGame/"
const A := IMG + "Effects/Hit_Effects.png"  # 40×30，內容 (5,3)–(14,9)
const B := IMG + "Judge.png"  # 20×20，貼左上兩邊
const C := IMG + "Mob/1/0_0.png"  # 另一組
const ENV := "TAIKO_SKIN_PACK_DIR"

var _root := ""
var _packs := ""
var _checks: Array[GatedCheck] = []
var _jobs: Array[SkinLoader.Preflight] = []


## 背景預檢的替身 check（簽名同 SkinLoader.check_pack）：先等閘門、再 delay_msec、再交給真的 check_pack；
## stale 有給時改回這個結果（測「主執行緒先檢查過 → 收的時候不覆寫」用：結果跟同步路徑不同才看得出有沒有覆寫）
class GatedCheck extends RefCounted:
	var gate := Semaphore.new()
	var mutex := Mutex.new()
	var done := 0
	var delay := 0
	var stale := ""

	func check(file: String, root: String, bytes: int, sources: PackedStringArray, sizes: PackedInt64Array) -> Dictionary:
		gate.wait()
		if delay > 0:
			OS.delay_msec(delay)
		var r := SkinLoader.check_pack(file, root, bytes, sources, sizes)
		if not stale.is_empty():
			r = {"index": [], "why": stale}
		mutex.lock()
		done += 1
		mutex.unlock()
		return r

	func n_done() -> int:
		mutex.lock()
		var n := done
		mutex.unlock()
		return n


func before_each() -> void:
	_root = OS.get_user_data_dir().path_join("test_skin_pack_%d" % Time.get_ticks_usec())
	_packs = _root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(_packs)
	var a := Image.create_empty(40, 30, false, Image.FORMAT_RGBA8)
	a.fill_rect(Rect2i(5, 3, 10, 7), Color8(200, 40, 90, 255))
	a.set_pixel(5, 3, Color8(10, 20, 30, 128))
	_save(A, a)
	var b := Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
	b.fill_rect(Rect2i(0, 0, 12, 9), Color8(30, 160, 60, 255))
	_save(B, b)
	var c := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	c.fill_rect(Rect2i(4, 4, 4, 4), Color.WHITE)
	_save(C, c)


func after_each() -> void:
	# 紅的測試也不可以讓 worker 卡在號誌上、或留下沒人 wait 的工作（整套會掛住／引擎結束時 abort）
	for c in _checks:
		for i in 8:
			c.gate.post()
	_checks.clear()
	for job in _jobs:
		SkinLoader.preflight_wait(job)
	_jobs.clear()
	WavFixture.rm_rf(_root)


func _save(rel: String, img: Image) -> void:
	var path := _root.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)


## 烘 enso/core（A、B）與 mob/1（C）兩包
func _bake(fmt := "rgba8") -> void:
	var entries := []
	for spec: Dictionary in [{"group": "enso/core", "pack": "enso-core.tpk", "items": PackedStringArray([A, B])},
			{"group": "mob/1", "pack": "mob-1.tpk", "items": PackedStringArray([C])}]:
		entries.append(Bake.bake_group(_root, spec, _packs, "rgba8", "atlas")["entry"])
	assert_eq(Bake.write_manifest(_packs, fmt, entries), OK)


func _loader() -> SkinLoader:
	return SkinLoader.new(_root, _packs)


func test_pack_file_roundtrip() -> void:
	var data := PackedByteArray()
	for i in 4 * 4 * 4:
		data.append(i)
	var path := _packs.path_join("rt.tpk")
	assert_eq(SkinPack.write(path, [{"name": "page/0", "fmt": SkinPack.Fmt.RGBA8, "w": 4, "h": 4, "data": data}]), OK)
	var index := SkinPack.read_index(path)
	assert_eq(index.size(), 1)
	assert_eq([index[0]["name"], index[0]["w"], index[0]["h"]], ["page/0", 4, 4])
	var pages := SkinPack.load_pages(path, index, [0])
	assert_eq((pages[0] as Texture2D).get_image().get_data(), data, "RGBA8 原樣讀回")


func test_not_a_pack_reads_empty_index() -> void:
	var path := _packs.path_join("junk.tpk")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("not a pack at all")
	f.close()
	assert_eq(SkinPack.read_index(path).size(), 0)


func test_pack_texture_is_trimmed_but_reports_the_canvas() -> void:
	_bake()
	var skin := _loader()
	var png := SkinLoader.new(_root, "")
	var t := skin.texture(A)
	assert_true(t is AtlasTexture, "走包：圖集頁上的一塊")
	assert_eq(t.get_size(), Vector2(40, 30), "get_size()＝原畫布")
	assert_eq([t.get_width(), t.get_height()], [40, 30])
	assert_true((t as AtlasTexture).filter_clip, "filter_clip 開（跟 ImageTexture 的 clip_uv 一樣）")
	assert_eq((t as AtlasTexture).region.size, Vector2(12, 9), "區域＝不透明範圍往外 1px")
	assert_eq((t as AtlasTexture).margin, Rect2(4, 2, 28, 21))
	assert_eq(skin.region(A, 5, 3, 2, 1), png.region(A, 5, 3, 2, 1), "region() 的格子跟 PNG 一樣")
	# 區域的像素＝原圖同一塊
	var at := t as AtlasTexture
	var got := at.atlas.get_image().get_region(Rect2i(at.region))
	var want := Image.load_from_file(_root.path_join(A)).get_region(Rect2i(4, 2, 12, 9))
	got.convert(Image.FORMAT_RGBA8)
	want.convert(Image.FORMAT_RGBA8)
	assert_eq(got.get_data(), want.get_data())
	# 貼左上兩邊的圖：往外 1px 夾在畫布內
	assert_eq((skin.texture(B) as AtlasTexture).margin, Rect2(0, 0, 7, 10))
	assert_same(skin.texture(A), t, "命中快取")


func test_canvas_size_and_pack_without_png() -> void:
	_bake()
	DirAccess.remove_absolute(_root.path_join(A))  # 手機上可以只有包
	var skin := _loader()
	assert_eq(skin.canvas_size(A), Vector2i(40, 30), "原畫布從 manifest 取")
	assert_eq(skin.canvas_size(IMG + "Bar.png"), Vector2i.ZERO, "包裡沒有")
	assert_true(skin.texture(A) is AtlasTexture, "PNG 不存在不算過期")


func test_stale_pack_falls_back_to_png() -> void:
	_bake()
	var big := Image.create_empty(40, 30, false, Image.FORMAT_RGBA8)
	big.fill(Color(0.3, 0.6, 0.9, 1.0))
	_save(B, big)  # 同名、大小不同
	var skin := _loader()
	var t := skin.texture(A)
	assert_false(t is AtlasTexture, "同一包的任一來源改過 → 整包不用")
	assert_eq(t.get_size(), Vector2(40, 30))
	assert_eq(skin.texture(B).get_size(), Vector2(40, 30), "讀到改過的 PNG")
	assert_true(skin.texture(C) is AtlasTexture, "別包不受影響")


func test_missing_pack_file_falls_back_to_png() -> void:
	_bake()
	DirAccess.remove_absolute(_packs.path_join("enso-core.tpk"))
	var t := _loader().texture(A)
	assert_not_null(t)
	assert_false(t is AtlasTexture)


func test_unknown_or_unsupported_format_falls_back_to_png() -> void:
	_bake("astc12")
	assert_false(_loader().texture(A) is AtlasTexture, "不認得的格式 → 不用包")
	if SkinPack.supported(SkinPack.Fmt.ASTC_4x4):
		pending("這台支援 ASTC（不是 headless），不支援的那一半測不到")
		return
	_bake("astc4")
	assert_false(_loader().texture(A) is AtlasTexture, "這台不支援 ASTC → 整個不用包、讀 PNG")


func test_release_reloads_next_time() -> void:
	_bake()
	var skin := _loader()
	var t := skin.texture(A)
	skin.release(PackedStringArray([A]))
	var again := skin.texture(A)
	assert_not_same(again, t, "放掉之後重讀")
	assert_eq(again.get_size(), Vector2(40, 30))


func test_released_page_is_really_freed() -> void:
	# 只從字典拿掉、別處（頁的快取、load_group）還握著 → WeakRef 會留著；沒有人握著才是 null
	_bake()
	var skin := _loader()
	var a := skin.texture(A) as AtlasTexture
	var b := skin.texture(B) as AtlasTexture
	assert_same(a.atlas, b.atlas, "前提：同一頁")
	var page: WeakRef = weakref(a.atlas)
	var ta: WeakRef = weakref(a)
	a = null
	skin.release(PackedStringArray([A]))
	assert_null(ta.get_ref(), "那張 AtlasTexture 沒人握著了")
	assert_not_null(page.get_ref(), "同一頁還有 B 在用 → 頁留著")
	b = null
	skin.release(PackedStringArray([B]))
	assert_null(page.get_ref(), "最後一張也放掉 → 頁真的被釋放")


func test_load_group_holds_pages_until_release_group() -> void:
	_bake()
	var skin := _loader()
	assert_true(skin.load_group("enso/core"))
	assert_false(skin.load_group("nope"), "沒有這組 → false")
	var page: WeakRef = weakref((skin.texture(A) as AtlasTexture).atlas)
	skin.release(PackedStringArray([A]))
	assert_not_null(page.get_ref(), "load_group 握著頁")
	skin.texture(B)
	skin.release_group("enso/core")
	assert_false(skin._tex.has(B), "組裡的貼圖從快取拿掉")
	assert_null(page.get_ref(), "release_group 之後沒人握著 → 釋放")
	assert_true(skin.texture(A) is AtlasTexture, "再要就重讀")


func test_release_dirs_drops_only_that_set() -> void:
	_bake()
	var skin := _loader()
	skin.texture(A)
	skin.texture(C)
	skin.release_dirs(PackedStringArray([IMG + "Mob/1/"]))
	assert_false(skin._tex.has(C))
	assert_true(skin._tex.has(A))


func test_pack_dir_from_env_or_default() -> void:
	_packs = _root.path_join(".pack")  # 預設位置也有包：空字串必須真的停用，不是剛好找不到
	DirAccess.make_dir_recursive_absolute(_packs)
	_bake()
	var had := OS.has_environment(ENV)
	var old := OS.get_environment(ENV)
	OS.set_environment(ENV, _packs)
	assert_true(SkinLoader.new(_root).texture(A) is AtlasTexture, "環境變數指到包")
	OS.set_environment(ENV, "")
	assert_false(SkinLoader.new(_root).texture(A) is AtlasTexture, "空字串＝停用包")
	OS.unset_environment(ENV)
	assert_eq(SkinLoader.new(_root).pack_dir, _root.path_join(".pack"), "沒設＝<皮膚>/.pack")
	if had:
		OS.set_environment(ENV, old)


func test_aup2_sizes_come_from_the_manifest() -> void:
	var tree := Aup2Tree.new()
	var rel := IMG + "Background/Upper/1/Normal_1P/0"
	tree.scene(rel, 1920, 276, [Aup2Tree.obj("a.png", 100, 50, [0, 9])])
	var packs := tree.root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var r := Bake.bake_group(tree.root, {"group": "bg/upper/1", "pack": "bg.tpk", "items": PackedStringArray([rel + "/a.png"])},
			packs, "rgba8", "atlas")
	Bake.write_manifest(packs, "rgba8", [r["entry"]])
	DirAccess.remove_absolute(tree.root.path_join(rel + "/a.png"))  # 只剩包
	var st := Aup2Stack.from_dir(SkinLoader.new(tree.root, packs), rel)
	assert_eq(st.scenes[0].image_sizes.get("a.png"), Vector2(100, 50), "PNG 不在也拿得到原畫布")
	assert_eq(st.files(), PackedStringArray([rel + "/a.png"]))
	tree.remove()


func test_skin_specs_one_pack_per_set() -> void:
	# 舞者每組各一包（只載抽到的那一組）；選組的組名跟著 StageSets.DIRS 的目錄；End 自己一包；其餘在 enso/core
	var px := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	for rel in [IMG + "Dancer/0/1/0.png", IMG + "Dancer/2/0.png", IMG + "End/x.png", "Image/99.Common/NamePlate/n.png"]:
		_save(rel, px)
	var groups := {}
	for spec: Dictionary in Bake.skin_specs(_root):
		groups[spec["group"]] = Array(spec["items"])
	assert_eq(groups.get("dancer/0"), [IMG + "Dancer/0/1/0.png"])
	assert_eq(groups.get("dancer/2"), [IMG + "Dancer/2/0.png"])
	assert_eq(groups.get("mob/1"), [C])
	assert_eq(groups.get("enso/end"), [IMG + "End/x.png"])
	assert_eq(groups.get("enso/core"), [A, B, "Image/99.Common/NamePlate/n.png"])


func _t10_fixture() -> void:
	var px := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	px.fill(Color.WHITE)
	var chara := "Image/99.Common/Chara/01.DonChan/"
	for rel in ["Image/03.SongLoading/Background.png", "Image/03.SongLoading/Background_Light.png", "Image/03.SongLoading/Background_Light..png",
			"Image/05.Result/Panel.png", "Image/05.Result/StarEffect/Crown/0.png", "Image/99.Common/NamePlate/n.png"]:
		_save(rel, px)
	for m in ["result_loop", "result_clear_loop", "result_failed_in", "result_failed_loop", "normal", "gogo"]:
		for i in 7:
			_save(chara + m + "/%d.png" % i, px)


func test_skin_specs_without_song_loading_and_result_dirs_have_no_such_groups() -> void:
	# 沒有 Image/03.SongLoading/、Image/05.Result/ 的皮膚：不能寫出 0 頁的 songloading／result 包
	# （執行期 has_group_pack("songloading") 會印誤導的警告）。before_each 的 A、B 兩張在 Image/04.EnsoGame/ 底下
	var groups := []
	for spec: Dictionary in Bake.skin_specs(_root):
		groups.append(spec["group"])
		assert_false((spec["items"] as PackedStringArray).is_empty(), "%s 不是空包" % spec["group"])
	assert_false("songloading" in groups)
	assert_false("result" in groups)
	assert_true("enso/core" in groups, "前提：其他組照出")


func test_skin_specs_song_loading_and_result_groups() -> void:
	# 讀取卡與成績畫面各自一包：songloading 扣掉 Background_Light..png（沒用的那張，不在任何組）、result 是 05.Result 全部；
	# 兩邊都不再落在 enso/core。咚醬成績畫面的四個動作是 chara/01.DonChan/result，隔 3 幀。期望值自己抄
	_t10_fixture()
	var groups := {}
	var specs := {}
	for spec: Dictionary in Bake.skin_specs(_root):
		groups[spec["group"]] = Array(spec["items"])
		specs[spec["group"]] = spec
	assert_eq(groups.get("songloading"), ["Image/03.SongLoading/Background.png", "Image/03.SongLoading/Background_Light.png"])
	assert_eq(groups.get("result"), ["Image/05.Result/Panel.png", "Image/05.Result/StarEffect/Crown/0.png"])
	for g in groups:
		assert_false("Image/03.SongLoading/Background_Light..png" in groups[g], "Background_Light..png 不在任何組（%s）" % g)
	assert_eq(groups.get("enso/core"), [A, B, "Image/99.Common/NamePlate/n.png"], "讀取卡與成績畫面的圖不在 enso/core")
	var c := "Image/99.Common/Chara/01.DonChan/"
	var want := []
	for m in ["result_loop", "result_clear_loop", "result_failed_in", "result_failed_loop"]:
		for i in [0, 3, 6]:
			want.append(c + m + "/%d.png" % i)
	var got: Array = Array(groups.get("chara/01.DonChan/result", []))
	got.sort()
	want.sort()
	assert_eq(got, want, "成績畫面的四個動作隔 3 幀、exact")
	assert_eq(specs["chara/01.DonChan/result"]["exact"], true)
	assert_false(groups.get("chara/01.DonChan/core", []).any(func(r: String) -> bool: return "result_" in r), "result_* 不在 core")
	assert_eq(SkinPack.group_dirs("chara/01.DonChan/result"), PackedStringArray([c + "result_loop", c + "result_clear_loop",
			c + "result_failed_in", c + "result_failed_loop"]))


func test_song_select_pngs_get_their_own_group() -> void:
	# Image/02.SongSelect/ 的 PNG 歸 songselect 組（包檔 songselect.tpk），不落進 enso/core、也不重複進別組
	var px := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	var bar := "Image/02.SongSelect/Bar/0.png"
	var deep := "Image/02.SongSelect/Difficulty/Panel/a.png"
	for rel in [bar, deep, "Image/99.Common/NamePlate/n.png"]:
		_save(rel, px)
	var groups := {}
	var specs := {}
	for spec: Dictionary in Bake.skin_specs(_root):
		groups[spec["group"]] = Array(spec["items"])
		specs[spec["group"]] = spec
	assert_eq(SkinPack.GROUP_SONGSELECT, "songselect")
	assert_eq(SkinPack.DIR_SONGSELECT, "Image/02.SongSelect/")
	assert_eq(groups.get("songselect"), [bar, deep])
	assert_eq(specs["songselect"]["pack"], "songselect.tpk")
	assert_eq(groups.get("enso/core"), [A, B, "Image/99.Common/NamePlate/n.png"], "選曲的圖不在 enso/core")
	for g in groups:
		if g != "songselect":
			assert_false(bar in groups[g] or deep in groups[g], "選曲的圖不在 %s" % g)


func test_no_song_select_folder_no_group() -> void:
	# 皮膚沒有 Image/02.SongSelect/：不出 songselect 組（不寫 0 頁的包）
	var groups := []
	for spec: Dictionary in Bake.skin_specs(_root):
		groups.append(spec["group"])
	assert_false("songselect" in groups)
	assert_true("enso/core" in groups, "前提：其他組照出")


## 記錄 release_dirs／release_group 呼叫的假 SkinLoader
class RecLoader extends SkinLoader:
	var calls: Array = []

	func release_dirs(prefixes: PackedStringArray) -> void:
		calls.append(["dirs", Array(prefixes)])

	func release_group(group: String) -> void:
		calls.append(["group", group])


class FakeSession extends Node:
	var view: Node = null


func test_release_play_view_frees_view_and_releases_dirs_and_groups() -> void:
	# 成績畫面出現前放掉演奏畫面。期望值自己抄
	var session := FakeSession.new()
	add_child_autofree(session)
	var view := Node.new()
	session.view = view
	session.add_child(view)
	var skin := RecLoader.new(_root, "")
	Main.release_play_view(session, skin)
	assert_false(is_instance_valid(view), "view 已釋放")
	assert_null(session.view, "session.view＝null（_process 的守衛靠它）")
	assert_eq(session.get_child_count(), 0)
	assert_eq(skin.calls.filter(func(c: Array) -> bool: return c[0] == "dirs"), [["dirs", ["Image/04.EnsoGame/", "Image/99.Common/"]]])
	var groups := skin.calls.filter(func(c: Array) -> bool: return c[0] == "group").map(func(c: Array) -> String: return c[1])
	groups.sort()
	assert_eq(groups, ["chara/01.DonChan/balloon", "chara/01.DonChan/core", "chara/01.DonChan/gogo"], "三個咚醬組各放一次")
	# 第二次（view 已是 null）不再放
	skin.calls.clear()
	Main.release_play_view(session, skin)
	assert_eq(skin.calls.size(), 0)


func test_release_view_then_releases_before_setup() -> void:
	var session := FakeSession.new()
	add_child_autofree(session)
	session.view = Node.new()
	session.add_child(session.view)
	var skin := RecLoader.new(_root, "")
	var log: Array = []
	Main.release_view_then(session, skin, func() -> void: log.append(skin.calls.size()))
	assert_eq(log, [4], "setup 被呼叫時，一次 release_dirs＋三次 release_group 都已經做完")
	assert_null(session.view)


func _card_fixture() -> Array:
	# 讀取卡的五個檔＋組裡多一張不在 LoadCard.FILES 的（有包時整組放才放得掉它）
	var px := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	px.fill(Color.WHITE)
	var rels := ["Image/03.SongLoading/Background.png", "Image/03.SongLoading/Background_Light.png", "Image/03.SongLoading/Plate.png",
			"Image/03.SongLoading/Chara.png", "Image/03.SongLoading/Background_Fade.png"]
	for r in rels:
		_save(r, px)
	_save("Image/03.SongLoading/Extra.png", px)
	return rels


func test_release_card_textures_with_pack_releases_the_group() -> void:
	# 有包：放整個 songloading 組（含不在 FILES 裡的那張）；包是 rgba8，讀取卡自己的 PNG 也在
	var rels := _card_fixture()
	var spec := {"group": "songloading", "pack": "songloading.tpk", "items": PackedStringArray(rels + ["Image/03.SongLoading/Extra.png"])}
	assert_eq(Bake.write_manifest(_packs, "rgba8", [Bake.bake_group(_root, spec, _packs, "rgba8", "atlas")["entry"]]), OK)
	var skin := _loader()
	for r in rels + ["Image/03.SongLoading/Extra.png"]:
		assert_not_null(skin.texture(r))
	assert_eq(skin.pack_stats()["hit"], 6, "前提：六張都走包、在快取裡")
	Main.release_card_textures(skin)
	assert_eq(skin.pack_stats()["hit"], 0, "整組都放掉（含 Extra.png）")


func test_release_card_textures_without_pack_releases_the_five_files() -> void:
	# 沒包：照舊放五個 PNG 路徑；別的目錄的圖留著
	var rels := _card_fixture()
	var skin := SkinLoader.new(_root, "")
	for r in rels + [A]:
		assert_not_null(skin.texture(r))
	assert_eq(skin.pack_stats()["png"], 6, "前提")
	Main.release_card_textures(skin)
	assert_eq(skin.pack_stats()["png"], 1, "五個讀取卡的路徑放掉、A 留著")


func test_result_cast_takes_the_result_group_from_the_pack_even_in_lite_mode() -> void:
	# 成績畫面的角色三條路：有包（手機也完整載 result_*、from_pack）／手機沒包（lite：只 normal）／桌面沒包（讀 PNG）
	_t10_fixture()
	var chara := "Image/99.Common/Chara/01.DonChan/"
	var data := ResultFixtures.data("clear")  # 過關才載 result_clear_loop；公開夾具 clear 局（crown＝clear）
	var entry: Dictionary = Bake.bake_group(_root, Bake.chara_spec(_root, "01.DonChan", "result"), _packs, "rgba8", "atlas")["entry"]
	assert_eq(Bake.write_manifest(_packs, "rgba8", [entry]), OK)
	var packed := _loader()
	var cast := ResultCast.new()
	cast.lite_png = true
	cast.setup(data, packed)
	var m := packed.cached_motion(chara + "result_loop", 3)
	assert_not_null(m, "手機＋有包：載 result_loop")
	assert_true(m.from_pack, "走包")
	assert_not_null(packed.cached_motion(chara + "result_clear_loop", 3))
	assert_null(packed.cached_motion(chara + "normal", 3), "有包就不是 lite：不載 normal")
	var lite := SkinLoader.new(_root, "")
	var cast2 := ResultCast.new()
	cast2.lite_png = true
	cast2.setup(data, lite)
	assert_null(lite.cached_motion(chara + "result_loop", 3), "手機沒包：lite，不載 result_*")
	assert_not_null(lite.cached_motion(chara + "normal", 3))
	var desktop := SkinLoader.new(_root, "")
	var cast3 := ResultCast.new()
	cast3.lite_png = false
	cast3.setup(data, desktop)
	var m3 := desktop.cached_motion(chara + "result_loop", 3)
	assert_not_null(m3, "桌面沒包：讀 PNG")
	assert_false(m3.from_pack)


func test_only_result_merges_into_an_existing_manifest() -> void:
	# --only result：只烘符合前綴的組、併進既有 manifest，其他組（含 songloading）不動
	_t10_fixture()
	var entries := []
	for spec: Dictionary in Bake.skin_specs(_root):
		entries.append(Bake.bake_group(_root, spec, _packs, "rgba8", "atlas")["entry"])
	assert_eq(Bake.write_manifest(_packs, "rgba8", entries), OK)
	var before := _manifest_groups()
	assert_true("songloading" in before and "result" in before and "chara/01.DonChan/result" in before, "前提：三組都在 manifest")
	var fresh := []
	for spec: Dictionary in Bake.skin_specs(_root):
		if String(spec["group"]).begins_with("result"):
			fresh.append(Bake.bake_group(_root, spec, _packs, "rgba8", "atlas")["entry"])
	assert_eq(fresh.size(), 1, "result 前綴只符合 result 一組（chara/…/result 不是以 result 開頭）")
	assert_eq(Bake.merge_manifest(_packs, "rgba8", fresh), OK)
	assert_eq(_manifest_groups(), before, "組的順序與數量不變")
	var skin := _loader()
	assert_true(skin.has_group_pack("songloading") and skin.has_group_pack("chara/01.DonChan/result"), "其他組照用")
	assert_not_null(skin.texture("Image/05.Result/Panel.png"))
	assert_true(skin.pack_stats()["hit"] == 1, "走包")


func test_truncated_pack_falls_back_to_png() -> void:
	# 推到一半的包（檔尾被截掉）：索引讀得到、頁的資料不夠 → 那張讀 PNG，不噴引擎錯誤
	_bake()
	var path := _packs.path_join("enso-core.tpk")
	var f := FileAccess.open(path, FileAccess.READ)
	var head := f.get_buffer(f.get_length() - 64)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(head)
	f.close()
	var t := _loader().texture(A)
	assert_not_null(t)
	assert_false(t is AtlasTexture)
	assert_eq(t.get_size(), Vector2(40, 30))


func test_corrupt_header_reads_empty_index() -> void:
	# 檔頭對、頁數跟索引長度對不上（例：寫到一半、位元翻轉）：不能照頁數讀（亂數頁數會配置到記憶體爆掉，
	# 2026-11-14 突變測試把 magic 檢查拿掉時真的吃到 12.6GB 被 OOM 殺掉），讀成空索引 → 退回 PNG。
	# 這裡只給 1000 頁、8 bytes 索引：修正前會讀出 1000 筆垃圾，不會吃記憶體
	var path := _packs.path_join("bad.tpk")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("TPK2".to_ascii_buffer())
	f.store_32(SkinPack.VERSION)
	f.store_32(1000)
	f.store_32(8)
	f.store_buffer(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]))
	f.close()
	assert_eq(SkinPack.read_index(path).size(), 0)


## 手工的包檔：檔頭＋一頁的索引（名稱 "page/0"、RGBA8），資料段只給 data_len 個 bytes
func _hand_pack(name: String, w: int, h: int, declared: int, data_len: int, offset := -1) -> String:
	var path := _packs.path_join(name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("TPK2".to_ascii_buffer())
	f.store_32(SkinPack.VERSION)
	f.store_32(1)
	f.store_32(2 + 6 + 2 + 8 + 8 + 4)
	f.store_16(6)
	f.store_buffer("page/0".to_ascii_buffer())
	f.store_8(SkinPack.Fmt.RGBA8)
	f.store_8(0)
	f.store_32(w)
	f.store_32(h)
	f.store_64(offset if offset >= 0 else 16 + 2 + 6 + 2 + 8 + 8 + 4)
	f.store_32(declared)
	f.store_buffer(_zeros(data_len))
	f.close()
	return path


func _zeros(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	return b


func test_load_pages_checks_the_declared_size_against_the_file() -> void:
	# 索引自洽（w*h*4 == size）但資料段遠比檔案長：get_buffer(size) 之前就要擋掉（不能把宣告的長度拿去配置）。
	# 宣告 1.6e9 bytes（20000×20000）、檔案只有幾十 bytes
	var path := _hand_pack("huge.tpk", 20000, 20000, 1_600_000_000, 8)
	var index := SkinPack.read_index(path)
	assert_eq(index.size(), 1, "前提：索引讀得到")
	var before := OS.get_static_memory_peak_usage()
	assert_eq(SkinPack.load_pages(path, index, [0]), {}, "壞頁不回貼圖")
	assert_lt(OS.get_static_memory_peak_usage() - before, 100_000_000, "也沒有照宣告的長度配置記憶體")


func test_load_pages_rejects_offsets_outside_the_file() -> void:
	var path := _hand_pack("off.tpk", 2, 2, 16, 16)
	var index := SkinPack.read_index(path)
	assert_eq(SkinPack.load_pages(path, index, [0]).size(), 1, "前提：正常的頁讀得到")
	index[0]["offset"] = 50  # 檔案 62 bytes：從 50 起 16 bytes 超出檔尾
	assert_eq(SkinPack.load_pages(path, index, [0]), {}, "offset＋size 超出檔案")


func test_load_pages_offset_near_2_pow_63_does_not_overflow_the_length_check() -> void:
	# offset＋size 在 offset 接近 2^63 時溢位成負數 → 舊的「offset + size > 檔長」放行、照宣告的 1.6e9 bytes 配置。改成 offset > 檔長 − size
	var path := _hand_pack("ovf.tpk", 20000, 20000, 1_600_000_000, 8, 0x7FFFFFFFFFFFFF00)
	var index := SkinPack.read_index(path)
	assert_eq(index.size(), 1, "前提：索引讀得到")
	assert_eq(int(index[0]["offset"]), 0x7FFFFFFFFFFFFF00, "前提：offset 讀回來就是那個大數")
	var before := OS.get_static_memory_peak_usage()
	assert_eq(SkinPack.load_pages(path, index, [0]), {}, "壞頁不回貼圖")
	assert_lt(OS.get_static_memory_peak_usage() - before, 100_000_000, "也沒有照宣告的長度配置記憶體")


func test_usable_rejects_an_offset_near_2_pow_63() -> void:
	# _usable 的截斷檢查有同一個溢位：offset＋size 變負數就被當成「在檔案裡」→ 包被掛上
	var dir := _packs.path_join("ovf2")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := _hand_pack("ovf2.tpk", 2, 2, 16, 16, 0x7FFFFFFFFFFFFFF8)
	DirAccess.rename_absolute(path, dir.path_join("ovf2.tpk"))
	var f := FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "format": "rgba8", "packs": [
		{"group": "test/ovf", "pack": "ovf2.tpk", "frames": {}, "sources": {}, "counts": {}, "every": {}}]}))
	f.close()
	var skin := SkinLoader.new(_root, dir)
	assert_false(skin.has_group_pack("test/ovf"), "offset 在檔案外：整包不用")
	assert_push_warning_count(1, "走了截斷的那條警告")


func _manifest_groups() -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_packs.path_join(SkinPack.MANIFEST)))
	return (data["packs"] as Array).map(func(e: Dictionary) -> String: return e["group"])


func test_merge_manifest_replaces_the_group_and_keeps_the_others() -> void:
	# --only 只重烘一組 → 併進既有 manifest（同組取代、位置不變、其餘保留、新的接在後面），不是整個覆寫成只剩那一組
	_bake()
	assert_eq(_manifest_groups(), ["enso/core", "mob/1"], "前提")
	var again := Bake.bake_group(_root, {"group": "mob/1", "pack": "mob-1.tpk", "items": PackedStringArray([C, A])}, _packs, "rgba8", "atlas")
	assert_eq(Bake.merge_manifest(_packs, "rgba8", [again["entry"]]), OK)
	assert_eq(_manifest_groups(), ["enso/core", "mob/1"], "其他組還在、同組沒有變兩筆")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_packs.path_join(SkinPack.MANIFEST)))
	assert_true((data["packs"][1]["frames"] as Dictionary).has(A), "mob/1 是新烘的那份（多了 A）")
	assert_false((data["packs"][0]["frames"] as Dictionary).has(C), "enso/core 沒動")
	var extra := Bake.bake_group(_root, {"group": "mob/2", "pack": "mob-2.tpk", "items": PackedStringArray([C])}, _packs, "rgba8", "atlas")
	assert_eq(Bake.merge_manifest(_packs, "rgba8", [extra["entry"]]), OK)
	assert_eq(_manifest_groups(), ["enso/core", "mob/1", "mob/2"], "新的組接在後面")
	assert_true(_loader().has_group_pack("enso/core"), "合併後的 manifest 載得起來、沒被烘的那包照用")
	assert_eq(DirAccess.remove_absolute(_packs.path_join(SkinPack.MANIFEST)), OK)
	assert_eq(Bake.merge_manifest(_packs, "rgba8", [extra["entry"]]), OK)
	assert_eq(_manifest_groups(), ["mob/2"], "沒有既有 manifest：就是寫一份新的")


## tools/bake_skin.gd 的命令列（--only 的接線）：真的起一個 godot 子行程跑，回傳 [結束碼, 輸出]
func _run_bake_cli(extra: Array[String]) -> Array:
	var args: Array[String] = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/bake_skin.gd", "--", _root, "--out", _packs]
	args.append_array(extra)
	var out := []
	args.push_front(OS.get_executable_path())
	args.push_front("90")  # 子行程卡住也不能拖住整套：GNU timeout 90 秒後殺掉、結束碼 124
	var code := OS.execute("timeout", args, out, true)
	return [code, "\n".join(out)]


func _manifest_entry(group: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_packs.path_join(SkinPack.MANIFEST)))
	for e: Dictionary in data["packs"]:
		if e["group"] == group:
			return e
	return {}


func test_bake_cli_only_merges_into_the_existing_manifest() -> void:
	# --only mob：只重烘 mob/* 的組、其餘組留在 manifest 裡（不接 merge_manifest 的話 manifest 會只剩 mob/1，其他組全部退回 PNG）
	_bake()
	var core_before := _manifest_entry("enso/core")
	var mob_before := _manifest_entry("mob/1")
	assert_false(core_before.is_empty(), "前提：兩組都在")
	var c2 := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)  # 換掉 C 的內容與尺寸：重烘後 mob/1 的紀錄會變
	c2.fill_rect(Rect2i(2, 2, 6, 6), Color.WHITE)
	_save(C, c2)
	var r := _run_bake_cli(["--format", "rgba8", "--only", "mob"])
	assert_eq(r[0], 0, "--only 成功（輸出：%s）" % r[1])
	assert_eq(_manifest_groups(), ["enso/core", "mob/1"], "沒烘的組還在、烘的組沒有變兩筆")
	assert_eq(_manifest_entry("enso/core"), core_before, "enso/core 一個字沒動")
	assert_ne(_manifest_entry("mob/1"), mob_before, "mob/1 是新烘的那份")
	assert_true(_loader().has_group_pack("enso/core"), "合併後的包載得起來")


func test_bake_cli_only_refuses_a_different_format_and_changes_nothing() -> void:
	_bake()
	var path := _packs.path_join(SkinPack.MANIFEST)
	var before := FileAccess.get_file_as_string(path)
	var files_before := Array(DirAccess.get_files_at(_packs))
	var r := _run_bake_cli(["--format", "astc4", "--only", "mob"])
	assert_eq(r[0], 1, "格式跟既有 manifest 不同：結束碼 1（輸出：%s）" % r[1])
	assert_string_contains(r[1], "--only")
	assert_eq(FileAccess.get_file_as_string(path), before, "manifest 不動")
	assert_eq(Array(DirAccess.get_files_at(_packs)), files_before, "也沒有烘出新的包檔")


func test_bake_cli_only_does_not_compare_layout() -> void:
	# 暫釘現狀、不是承諾的規格：manifest_conflict 目前只比格式與頁尺寸、不比 layout，換 --layout 不算衝突、照樣併進去。
	# 之後若判定這是產品疏漏，修產品碼時這條要一起改
	_bake()
	var r := _run_bake_cli(["--format", "rgba8", "--layout", "single", "--only", "mob"])
	assert_eq(r[0], 0, "layout 不同不擋（輸出：%s）" % r[1])
	assert_eq(_manifest_groups(), ["enso/core", "mob/1"])


func test_merge_manifest_refuses_a_different_format_or_page() -> void:
	_bake()
	var path := _packs.path_join(SkinPack.MANIFEST)
	var before := FileAccess.get_file_as_string(path)
	assert_true(Bake.manifest_conflict(_packs, "astc4"))
	assert_eq(Bake.merge_manifest(_packs, "astc4", [{"group": "x", "pack": "x.tpk"}]), ERR_INVALID_DATA, "格式不同：拒絕")
	assert_eq(FileAccess.get_file_as_string(path), before, "拒絕時不動檔案")
	var data: Dictionary = JSON.parse_string(before)
	data["page"] = int(data["page"]) * 2
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	assert_true(Bake.manifest_conflict(_packs, "rgba8"), "頁尺寸不同：拒絕")
	assert_eq(Bake.merge_manifest(_packs, "rgba8", [{"group": "x", "pack": "x.tpk"}]), ERR_INVALID_DATA)
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("not json")
	f.close()
	assert_true(Bake.manifest_conflict(_packs, "rgba8"), "讀不懂的 manifest 也不蓋")
	assert_false(Bake.manifest_conflict(_root.path_join("no-such-dir"), "rgba8"), "沒有 manifest：沒有衝突")


func test_zero_sized_page_is_skipped_quietly() -> void:
	# w=0（size 也是 0）：不要走到 Image.create_from_data（會噴兩行引擎 ERROR）
	var path := _hand_pack("zero.tpk", 0, 16, 0, 0)
	assert_eq(SkinPack.load_pages(path, SkinPack.read_index(path), [0]), {})
	var wrap := _hand_pack("wrap.tpk", 1 << 31, 1 << 31, 0, 0)  # w×h×4＝2^64 溢位成 0，跟宣告的 0 對得上
	assert_eq(SkinPack.load_pages(wrap, SkinPack.read_index(wrap), [0]), {})
	assert_engine_error_count(0)


func test_read_index_rejects_a_name_longer_than_the_index() -> void:
	# 頁數與索引長度都合理，只有名稱長度超出索引剩下的 bytes（唯一一筆，沒有下一輪迴圈接住）
	var path := _packs.path_join("name.tpk")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("TPK2".to_ascii_buffer())
	f.store_32(SkinPack.VERSION)
	f.store_32(1)
	f.store_32(30)
	f.store_16(0xFFFF)
	f.store_buffer(_zeros(28))
	f.close()
	assert_eq(SkinPack.read_index(path).size(), 0)


func _truncate(path: String, bytes: int) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	var head := f.get_buffer(f.get_length() - bytes)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(head)
	f.close()


func test_truncated_pack_warns_once_per_pack() -> void:
	_bake()
	_truncate(_packs.path_join("enso-core.tpk"), 64)
	var skin := _loader()
	assert_false(skin.texture(A) is AtlasTexture)
	assert_false(skin.texture(B) is AtlasTexture)
	assert_push_warning_count(1, "同一個包只警告一次")


const D := IMG + "Bar.png"  # 只在 PNG、不在包裡的圖


func test_pack_report_counts_distinct_paths() -> void:
	_bake()
	_save(D, Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	var skin := _loader()
	assert_eq(skin.pack_report(), "skin pack: 2 包（rgba8），命中 0，退回 PNG 0")
	skin.texture(A)
	for i in 100:
		skin.texture(D)  # 同一張要 100 次只算 1
		skin.texture(A)
	assert_eq(skin.pack_report(), "skin pack: 2 包（rgba8），命中 1，退回 PNG 1：" + D)
	skin.texture(IMG + "NoSuch.png")  # 兩邊都沒有：不算命中也不算退回
	assert_eq(skin.pack_stats()["hit"], 1)
	assert_eq(skin.pack_stats()["png"], 1)


func test_pack_report_keeps_the_first_ten_fallback_paths_only() -> void:
	_bake()
	var skin := _loader()
	var want := PackedStringArray()
	for i in 12:
		var rel := IMG + "Extra/%d.png" % i
		_save(rel, Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
		skin.texture(rel)
		if i < 10:
			want.append(rel)
	assert_eq(skin.pack_stats()["png"], 12, "張數是全部的")
	assert_eq(skin.pack_stats()["png_paths"], want, "路徑只留前 10 個")
	assert_eq(skin.pack_report(), "skin pack: 2 包（rgba8），命中 0，退回 PNG 12：" + ", ".join(want))


func test_pack_report_without_a_pack() -> void:
	assert_eq(SkinLoader.new(_root, "").pack_report(), "skin pack: 無（PNG 路徑）")
	assert_eq(SkinLoader.new(_root, "").motion_report(), "")
	assert_eq(SkinLoader.new(_root, _root.path_join("nonexistent")).pack_report(), "skin pack: 無（PNG 路徑）")


func test_stats_survive_reset_and_forget_released_images() -> void:
	# PlayMain 在 EnsoView.setup() 之前先 missing() 預熱 → reset_pack_stats()（setup 開頭）不能把它們清掉；放掉的才不算
	_bake()
	_save(D, Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	var skin := _loader()
	skin.texture(A)
	skin.texture(D)
	skin.reset_pack_stats()
	assert_eq([skin.pack_stats()["hit"], skin.pack_stats()["png"]], [1, 1], "預熱的在快取裡，照算")
	skin.release(PackedStringArray([D]))
	skin.reset_pack_stats()
	assert_eq([skin.pack_stats()["hit"], skin.pack_stats()["png"]], [1, 0], "放掉的不算")
	skin.texture(D)
	skin.texture(D)
	assert_eq(skin.pack_stats()["png"], 1, "放掉重讀還是 1 張")


func test_stale_pack_counts_everything_as_png() -> void:
	_bake()
	_save(B, Image.create_empty(40, 30, false, Image.FORMAT_RGBA8))  # 大小不同 → 整包過期
	var skin := _loader()
	skin.texture(A)
	skin.texture(B)
	assert_eq([skin.pack_stats()["hit"], skin.pack_stats()["png"]], [0, 2], "包不用 → 全是退回")


func test_motion_report_counts_pack_and_png_directories() -> void:
	var m := "Image/99.Common/Chara/01.DonChan/"
	for dir in ["normal", "gogo"]:
		for i in 6:
			var img := Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(i, 2, 3, 3), Color.WHITE)
			_save(m + "%s/%d.png" % [dir, i], img)
	var spec := {"group": "chara/01.DonChan/core", "pack": "c.tpk", "exact": true,
		"items": PackedStringArray([m + "normal/0.png", m + "normal/3.png"]), "every": {"default": 3}, "counts": {m + "normal": 6}}
	Bake.write_manifest(_packs, "rgba8", [Bake.bake_group(_root, spec, _packs, "rgba8", "atlas")["entry"]])
	var skin := _loader()
	CharaMotion.load(skin, m + "normal", 3)  # 包裡有
	CharaMotion.load(skin, m + "gogo", 3)  # 包沒有這個目錄 → PNG
	CharaMotion.load(skin, m + "none", 3)  # 哪裡都沒有 → 不算
	assert_eq(skin.motion_report(), "skin pack: 動作目錄：包 1／PNG 1")


func test_truncated_pack_is_not_mounted() -> void:
	# 索引完好、檔案比索引宣告的短（adb push 中斷）：整包不用（has_group_pack 假），警告一次，其他包不受影響
	_bake()
	var path := _packs.path_join("enso-core.tpk")
	var full := FileAccess.get_size(path)
	_truncate(path, 64)
	var skin := _loader()
	assert_false(skin.has_group_pack("enso/core"))
	assert_true(skin.has_group_pack("mob/1"), "別包照常")
	assert_false(skin.texture(A) is AtlasTexture)
	assert_false(skin.texture(B) is AtlasTexture)
	assert_eq(skin.canvas_size(A), Vector2i.ZERO, "整包不用：連 manifest 的畫布尺寸都不走包")
	assert_true(skin.texture(C) is AtlasTexture)
	assert_push_warning_count(1, "同一個包只警告一次")
	assert_eq([full, FileAccess.get_size(path)], [full, full - 64], "前提：檔真的短了 64 bytes")


func test_pack_truncated_after_mounting_still_falls_back_per_page() -> void:
	# 掛包（讀過索引）之後檔案才被改短：讀頁時才發現 → 退回 PNG、警告一次
	_bake()
	var skin := _loader()
	assert_true(skin.has_group_pack("enso/core"))
	_truncate(_packs.path_join("enso-core.tpk"), 64)
	assert_false(skin.texture(A) is AtlasTexture)
	assert_false(skin.texture(B) is AtlasTexture)
	assert_push_warning_count(1)


func test_select_chara_group_dirs() -> void:
	assert_eq(SkinPack.group_dirs("chara/01.DonChan/select"), PackedStringArray(["Image/99.Common/Chara/01.DonChan/songselect_loop"]))


func test_chara_groups_never_share_a_motion_dir() -> void:
	# SkinLoader._dir_pack 一對一：同一個動作目錄不可在兩組
	var seen := {}
	for g: String in SkinPack.CHARA_GROUPS:
		for m: String in SkinPack.CHARA_GROUPS[g]:
			assert_false(seen.has(m), "%s 同時在 %s 與 %s" % [m, seen.get(m, ""), g])
			seen[m] = g


# ---- 咚醬組的排版依動作目錄：同一動作的圖落在連續幾頁，選曲借 core 的 10combomax 不會散到整包 ----

## 三個鍵各 12 張、面積交錯（舊排法照面積排會把三個鍵混在每一頁）；665–700 的方塊一頁放 2×3 張（右邊留 648 寬的空條）
func _keyed_sizes() -> Array:
	var sizes: Array[Vector2i] = []
	var keys := PackedStringArray()
	for i in 12:
		for k in 3:
			var s := 700 - (i * 3 + k)   # 665–700：一列只放得下 2 張
			sizes.append(Vector2i(s, s))
			keys.append("m%d" % k)
	for i in 20:   # 最後一個動作是小圖：前面每頁右邊都留著 648 寬的空條，它只准接著填 m2 的最後一頁
		sizes.append(Vector2i(300, 300))
		keys.append("m3")
	return [sizes, keys]


func _pages_of(lay: Dictionary, keys: PackedStringArray, key: String) -> Array:
	var ps := {}
	for i in keys.size():
		if keys[i] == key:
			ps[int(lay["at"][i][0])] = true
	var out := ps.keys()
	out.sort()
	return out


## 排版的幾何：每塊佔 ceil4(寬)×ceil4(高)、原點是 4 的倍數、在頁內（頁寬 widths、頁高 pages）、同頁兩兩不相交
func _assert_layout_geometry(lay: Dictionary, sizes: Array[Vector2i], what: String) -> void:
	var by_page := {}
	var bad := []
	for i in sizes.size():
		var a: Array = lay["at"][i]
		var p := int(a[0])
		var r := Rect2i(int(a[1]), int(a[2]), Bake.c4(sizes[i].x), Bake.c4(sizes[i].y))
		if r.position.x % 4 != 0 or r.position.y % 4 != 0:
			bad.append("第 %d 張原點 %s 不是 4 的倍數" % [i, r.position])
		if r.position.x < 0 or r.position.y < 0 or r.end.x > int(lay["widths"][p]) or r.end.y > int(lay["pages"][p]):
			bad.append("第 %d 張 %s 超出第 %d 頁（%d×%d）" % [i, r, p, int(lay["widths"][p]), int(lay["pages"][p])])
		for j: int in by_page.get(p, []):
			var o := Rect2i(int(lay["at"][j][1]), int(lay["at"][j][2]), Bake.c4(sizes[j].x), Bake.c4(sizes[j].y))
			if r.intersects(o):
				bad.append("第 %d 張 %s 與第 %d 張 %s 在第 %d 頁重疊" % [i, r, j, o, p])
		if not by_page.has(p):
			by_page[p] = []
		by_page[p].append(i)
	assert_eq(bad, [], "%s：幾何" % what)


func test_pack_keys_keep_each_motion_on_adjacent_pages() -> void:
	var d := _keyed_sizes()
	var sizes: Array[Vector2i] = d[0]
	var keys: PackedStringArray = d[1]
	var old := Bake.pack(sizes, "atlas")
	assert_gt(_pages_of(old, keys, "m1").size(), 3, "前提：不分鍵時 m1 散在 3 頁以上")
	var lay := Bake.pack(sizes, "atlas", keys)
	assert_lte((lay["pages"] as Array).size(), (old["pages"] as Array).size() + 1, "總頁數最多多一頁")
	_assert_layout_geometry(lay, sizes, "依鍵排")
	_assert_layout_geometry(old, sizes, "不分鍵")
	var prev_last := 0
	for k in ["m0", "m1", "m2", "m3"]:
		var ps := _pages_of(lay, keys, k)
		assert_lte(ps.size(), 3, "%s：最多 3 頁 %s" % [k, str(ps)])
		assert_eq(ps, range(ps[0], ps[0] + ps.size()), "%s：頁是連續的 %s" % [k, str(ps)])
		assert_true(ps[0] == prev_last or ps[0] == prev_last + 1, "%s：接著上一個動作的最後一頁（%d）或下一頁 %s" % [k, prev_last, str(ps)])
		prev_last = ps[-1]


func test_pack_without_keys_or_with_one_key_is_the_old_layout() -> void:
	var d := _keyed_sizes()
	var sizes: Array[Vector2i] = d[0]
	var one := PackedStringArray()
	for i in sizes.size():
		one.append("same")
	assert_eq(Bake.pack(sizes, "atlas", one), Bake.pack(sizes, "atlas"), "只有一個鍵＝照面積排（非咚醬組不帶鍵，排法不變）")
	_assert_layout_geometry(Bake.pack(sizes, "atlas", one), sizes, "一個鍵")


# ---- manifest 綁 .tpk 的檔長：換排版後「新 manifest＋舊 .tpk」頁數、sources、counts 都一樣，只有檔長分得出來 ----

func _pack_warnings_with(text: String) -> int:
	var n := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text(text):
			n += 1
	return n


func test_bake_records_the_tpk_length_in_the_manifest() -> void:
	_bake()
	assert_eq(int(_manifest_entry("enso/core").get("bytes", -1)), FileAccess.get_size(_packs.path_join("enso-core.tpk")), "bytes＝.tpk 檔長")
	assert_true(_loader().has_group_pack("enso/core"), "相符 → 可用")


func test_manifest_bytes_mismatch_falls_back_with_one_warning() -> void:
	_bake()
	var path := _packs.path_join("enso-core.tpk")
	var want := FileAccess.get_size(path)
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_buffer(_zeros(16))  # 索引完好、每頁都在檔內（不算截斷），只有檔長跟 manifest 記的不同
	f.close()
	assert_false(SkinPack.read_index(path).is_empty(), "前提：索引讀得到")
	var skin := _loader()
	assert_false(skin.has_group_pack("enso/core"), "檔長不同 → 不用")
	assert_false(skin.texture(A) is AtlasTexture, "退回 PNG")
	assert_true(skin.has_group_pack("mob/1"), "別包不受影響")
	assert_eq(_pack_warnings_with("manifest 與 .tpk 不是同一次烘的？"), 1, "警告一次")
	assert_eq(_pack_warnings_with("enso-core.tpk"), 1, "訊息帶包名")
	assert_eq(_pack_warnings_with("%d" % want), 1, "訊息帶 manifest 記的位元組數")
	assert_eq(_pack_warnings_with("%d" % (want + 16)), 1, "訊息帶實際位元組數")
	assert_push_warning_count(1)


func test_manifest_without_bytes_is_still_usable() -> void:
	_bake()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_packs.path_join(SkinPack.MANIFEST)))
	for e: Dictionary in m["packs"]:
		e.erase("bytes")
	var f := FileAccess.open(_packs.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var skin := _loader()
	assert_true(skin.has_group_pack("enso/core"), "舊 manifest（沒有 bytes）照舊放行")
	assert_true(skin.texture(A) is AtlasTexture)
	assert_push_warning_count(0)


# ---- 背景預檢：來源檢查在 WorkerThreadPool 做，寫回只在主執行緒、同步路徑先到就以它為準 ----

const G := "enso/core"


func _gated() -> GatedCheck:
	var c := GatedCheck.new()
	_checks.append(c)
	return c


func _track(job: SkinLoader.Preflight) -> SkinLoader.Preflight:
	if job != null:
		_jobs.append(job)
	return job


## 等 WorkerThreadPool 把工作標成完成（不 wait：wait 是 preflight_collect 的事，同一個 id 只能 wait 一次）
func _wait_task(job: SkinLoader.Preflight) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while not WorkerThreadPool.is_task_completed(job.id) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	assert_true(WorkerThreadPool.is_task_completed(job.id), "前提：工作做完了")


func test_preflight_marks_pack_like_the_sync_check() -> void:
	_bake()
	var a := _loader()
	var b := _loader()
	var sync_ok := a.has_group_pack(G)
	var job := _track(b.preflight(PackedStringArray([G])))
	assert_not_null(job)
	if job == null:
		return
	_wait_task(job)
	assert_true(b.preflight_collect(job))
	var k: int = b._group_pack[G]
	assert_eq(b._packs[k]["state"], a._packs[a._group_pack[G]]["state"])
	assert_eq(b._packs[k]["index"], a._packs[a._group_pack[G]]["index"])
	assert_eq(b.has_group_pack(G), sync_ok)
	assert_true(sync_ok, "前提：這包可用")
	assert_true(b.texture(A) is AtlasTexture, "收完之後照常走包")


func test_preflight_stale_source_disables_pack() -> void:
	_bake()
	var big := Image.create_empty(40, 30, false, Image.FORMAT_RGBA8)
	big.fill(Color(0.3, 0.6, 0.9, 1.0))
	_save(B, big)  # 同名、大小不同
	var skin := _loader()
	var job := _track(skin.preflight(PackedStringArray([G])))
	assert_not_null(job)
	if job == null:
		return
	_wait_task(job)
	assert_true(skin.preflight_collect(job))
	assert_false(skin.has_group_pack(G), "來源改過 → 整包不用")
	assert_eq(_pack_warnings_with("不用、退回 PNG"), 1, "恰好一則警告")
	assert_push_warning_count(1)


func test_worker_writes_nothing_until_collect() -> void:
	_bake()
	var skin := _loader()
	var c := _gated()
	var job := _track(skin.preflight(PackedStringArray([G]), c.check))
	assert_not_null(job)
	if job == null:
		return
	var k: int = skin._group_pack[G]
	OS.delay_msec(20)
	assert_eq(skin._packs[k]["state"], 0, "閘門關著：還沒寫")
	assert_eq((skin._packs[k]["index"] as Array).size(), 0)
	c.gate.post()
	_wait_task(job)
	assert_eq(c.n_done(), 1)
	assert_eq(skin._packs[k]["state"], 0, "做完但還沒 collect：仍沒寫")
	assert_eq((skin._packs[k]["index"] as Array).size(), 0)
	assert_true(skin.preflight_collect(job))
	assert_eq(skin._packs[k]["state"], 1, "collect 才寫回")
	assert_gt((skin._packs[k]["index"] as Array).size(), 0)


func test_collect_before_the_worker_finishes_returns_false() -> void:
	_bake()
	var skin := _loader()
	var c := _gated()
	var job := _track(skin.preflight(PackedStringArray([G]), c.check))
	assert_not_null(job)
	if job == null:
		return
	assert_false(skin.preflight_collect(job), "還在跑 → false、不等")
	c.gate.post()
	_wait_task(job)
	assert_true(skin.preflight_collect(job))


func test_sync_check_before_collect_wins() -> void:
	_bake()
	var skin := _loader()
	var c := _gated()
	c.stale = "替身：跟同步路徑不同的結果"
	var job := _track(skin.preflight(PackedStringArray([G]), c.check))
	assert_not_null(job)
	if job == null:
		return
	var k: int = skin._group_pack[G]
	assert_true(skin.has_group_pack(G), "主執行緒先同步檢查")
	assert_eq(skin._packs[k]["state"], 1)
	c.gate.post()
	_wait_task(job)
	assert_true(skin.preflight_collect(job))
	assert_eq(skin._packs[k]["state"], 1, "同步路徑先到就以它為準")
	assert_true(skin.has_group_pack(G))
	assert_push_warning_count(0, "不重警告")


func test_preflight_null_when_nothing_to_check() -> void:
	assert_null(SkinLoader.new(_root, _packs).preflight(PackedStringArray([G])), "沒有 manifest")
	_bake()
	var skin := _loader()
	assert_true(skin.has_group_pack(G))
	assert_null(skin.preflight(PackedStringArray([G])), "檢查過了")
	assert_null(skin.preflight(PackedStringArray(["no/such"])), "組名不存在")
	var job := _track(skin.preflight(PackedStringArray([G, "mob/1", "mob/1"])))
	assert_not_null(job, "還沒檢查的那包照開")
	if job != null:
		assert_eq(job.packs, [skin._group_pack["mob/1"]] as Array[int], "只排還沒檢查的包、不重複")


func test_group_of() -> void:
	_bake()
	var skin := _loader()
	assert_eq(skin.group_of(A), "enso/core")
	assert_eq(skin.group_of(C), "mob/1")
	assert_eq(skin.group_of(IMG + "Bar.png"), "", "不在包裡")
	assert_eq(SkinLoader.new(_root, "").group_of(A), "", "沒有包")


func test_preflight_job_does_not_hold_the_loader() -> void:
	_bake()
	var loader := _loader()
	var wr: WeakRef = weakref(loader)
	var c := _gated()
	var job := _track(loader.preflight(PackedStringArray([G]), c.check))
	assert_not_null(job)
	loader = null  # 測試裡唯一的參考
	assert_null(wr.get_ref(), "工作不握 SkinLoader（畫面 free 後 loader 要能放掉）")
	c.gate.post()
	SkinLoader.preflight_wait(job)
	assert_eq(c.n_done(), 1, "preflight_wait 等它做完")
	SkinLoader.preflight_wait(job)  # 等過了再等：什麼都不做
	SkinLoader.preflight_wait(null)
	assert_engine_error_count(0)
