extends GutTest
# 釋放：經過 EnsoView 與元件，換組／換曲之後上一組的貼圖「真的」被釋放（WeakRef 取不到：不只是從字典拿掉），
# 而且演奏中不會再讀新的貼圖。皮膚是測試自己建的 PNG 小樹（PNG 路徑；包路徑的頁釋放見 test_skin_pack.gd）。

const IMG := "Image/04.EnsoGame/"
const UP := IMG + "Background/Upper/"
const CHARA := "Image/99.Common/Chara/01.DonChan/"
const PLAIN := "BPM:120\nCOURSE:Oni\nLEVEL:5\n#START\n1111,\n1111,\n#END\n"
const BALLOON := "BPM:120\nCOURSE:Oni\nLEVEL:5\nBALLOON:5\n#START\n7008,\n1111,\n#END\n"

var _root := ""


func before_each() -> void:
	_root = OS.get_user_data_dir().path_join("test_skin_release_%d" % Time.get_ticks_usec())
	for u in 2:  # 上段兩組（沒有 aup2 → FxBackground 的靜態退路：Normal_1P 的第一張）
		_png(UP + "%d/Normal_1P/0/0.png" % u, 8 + u, 8)
	for m in ["balloon_breaking", "balloon_broke", "balloon_miss"]:
		for i in 3:
			_png(CHARA + m + "/%d.png" % i, 6, 6)


func after_each() -> void:
	WavFixture.rm_rf(_root)


func _png(rel: String, w: int, h: int) -> void:
	var path := _root.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(1, 1, 3, 3), Color.WHITE)
	img.save_png(path)


func _view(skin: SkinLoader, tja: String, sets: Dictionary) -> EnsoView:
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(skin, Layout.load_default(), Judge.new(TjaParser.parse(tja).courses["oni"]), {"sets": sets})
	return v


func _keys_under(skin: SkinLoader, prefix: String) -> Array:
	return skin._tex.keys().filter(func(k: String) -> bool: return k.begins_with(prefix))


func test_apply_sets_releases_the_previous_set() -> void:
	var skin := SkinLoader.new(_root, "")
	var v := _view(skin, PLAIN, {"upper": 0})
	v.advance(0.0)
	var old_rel := UP + "0/Normal_1P/0/0.png"
	assert_not_null(skin._tex.get(old_rel), "前提：第 0 組在 setup 讀進來了")
	var old: WeakRef = weakref(skin._tex[old_rel])
	v.apply_sets({"upper": 1})
	v.advance(0.0)
	assert_eq(_keys_under(skin, UP + "0/"), [], "上一組從快取拿掉")
	assert_null(old.get_ref(), "沒有人握著 → 真的釋放")
	assert_false(_keys_under(skin, UP + "1/").is_empty(), "這一組在")
	var keys := skin._tex.keys()
	for f in 60:
		v.advance(f / 60.0)
	assert_eq(skin._tex.keys(), keys, "換組之後演奏中不再讀新的貼圖")


func test_next_round_releases_the_previous_rounds_set() -> void:
	var skin := SkinLoader.new(_root, "")
	var v := _view(skin, PLAIN, {"upper": 0})
	v.advance(0.0)
	v.setup(skin, Layout.load_default(), Judge.new(TjaParser.parse(PLAIN).courses["oni"]), {"sets": {"upper": 1}})
	assert_eq(_keys_under(skin, UP + "0/"), [], "下一局抽到別組 → 上一局那組放掉")
	v.setup(skin, Layout.load_default(), Judge.new(TjaParser.parse(PLAIN).courses["oni"]), {"sets": {"upper": 1}})
	assert_false(_keys_under(skin, UP + "1/").is_empty(), "同一組不放")


func test_balloon_chara_is_freed_after_a_song_without_balloons() -> void:
	var skin := SkinLoader.new(_root, "")
	var v := _view(skin, BALLOON, {})
	v.advance(0.0)
	v.judge.hit(0.1, Judge.DON)
	v.advance(0.1)  # 吹氣的咚醬畫出來了：EnsoView 的這一幀清單也握著它
	var m := skin.cached_motion(CHARA + "balloon_breaking", 1)
	assert_not_null(m, "前提：氣球的譜載了動作")
	var drawn: WeakRef = weakref(m.texture_at(0))
	m = null
	v.setup(skin, Layout.load_default(), Judge.new(TjaParser.parse(PLAIN).courses["oni"]))
	v.advance(0.0)  # 下一幀的清單換掉上一幀的
	assert_null(skin.cached_motion(CHARA + "balloon_breaking", 1), "SkinLoader 放掉")
	assert_null(drawn.get_ref(), "元件、EnsoView 都不握著 → 真的釋放")


func test_mul_on_a_trimmed_pack_texture_reports_once() -> void:
	var v := EnsoView.new()
	add_child_autofree(v)
	v.skin = SkinLoader.new(_root, "")
	v.layout = Layout.load_default()
	var page := ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	var trimmed := AtlasTexture.new()
	trimmed.atlas = page
	trimmed.region = Rect2(0, 0, 4, 4)
	trimmed.margin = Rect2(2, 2, 6, 6)
	var plain: Array[Dictionary] = [{"tex": page, "dst": Rect2(0, 0, 8, 8), "blend": "mul"}]
	v._assign(EnsoView.Layer.BG, EnsoView.blend_runs(plain))
	assert_push_error_count(0, "沒裁過的貼圖用 mul 不報")
	var items: Array[Dictionary] = [{"tex": trimmed, "dst": Rect2(0, 0, 10, 10), "blend": "mul"}]
	v._assign(EnsoView.Layer.BG, EnsoView.blend_runs(items))
	v._assign(EnsoView.Layer.BG, EnsoView.blend_runs(items))
	assert_push_error_count(1, "裁過的包貼圖用 mul：報一次")


func test_every_release_kind_drops_its_previous_set() -> void:
	# RELEASE_KINDS 的每一類（上段、下段、下段 Clear、舞者、觀眾）換組時放掉上一組；沒換的類別不動。
	# 目錄名是測試自己的一份（不 import StageSets.DIRS）
	var dirs := {"upper": "Image/04.EnsoGame/Background/Upper", "lower": "Image/04.EnsoGame/Background/Lower/Normal",
		"lower_clear": "Image/04.EnsoGame/Background/Lower/Clear", "dancer": "Image/04.EnsoGame/Dancer", "mob": "Image/04.EnsoGame/Mob"}
	for kind: String in dirs:
		for n in 2:
			_png("%s/%d/x.png" % [dirs[kind], n], 4, 4)
	var skin := SkinLoader.new(_root, "")
	var v := _view(skin, PLAIN, {})
	for kind: String in dirs:
		var old_rel: String = "%s/0/x.png" % dirs[kind]
		var other_rel: String = "%s/0/x.png" % dirs["mob" if kind != "mob" else "dancer"]
		assert_not_null(skin.texture(old_rel))
		assert_not_null(skin.texture(other_rel))
		v.apply_sets({kind: 1})
		assert_false(skin._tex.has(old_rel), "%s：上一組放掉" % kind)
		assert_true(skin._tex.has(other_rel), "%s：別類的不動" % kind)
		v.apply_sets({})  # 回到全 0，下一類從乾淨的狀態開始
