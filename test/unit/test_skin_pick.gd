extends GutTest

# SkinPick：Skins/ 底下有玩家皮膚就用它（完全不碰內建）；沒有才退到內建 Default；內建也展不開就回空根。
# builtin_enabled／builtin_parent 是 static，會跨測試檔殘留：一律在 before_each 記住、after_each 還原；
# builtin_parent 一律指到測試自己的暫存資料夾，不在真的 user:// 底下留東西。

var _tmp := ""
var _skins := ""
var _parent := ""
var _was_enabled := true
var _was_parent := ""
var _was_warned: Dictionary = {}
const Bake := preload("res://tools/skin_bake.gd")
const BAR := "Image/04.EnsoGame/Bar.png"  # SkinLoader.REQUIRED 的一項


func before_each() -> void:
	_was_enabled = SkinPick.builtin_enabled
	_was_parent = SkinPick.builtin_parent
	_was_warned = SkinPick._warned_skipped.duplicate()
	SkinPick._warned_skipped.clear()
	_tmp = OS.get_user_data_dir().path_join("test_skin_pick_%d" % Time.get_ticks_usec())
	_skins = _tmp.path_join("Skins")
	_parent = _tmp.path_join("builtin")
	DirAccess.make_dir_recursive_absolute(_skins)
	SkinPick.builtin_enabled = true
	SkinPick.builtin_parent = _parent


func after_each() -> void:
	SkinPick.builtin_enabled = _was_enabled
	SkinPick.builtin_parent = _was_parent
	SkinPick._warned_skipped = _was_warned
	WavFixture.rm_rf(_tmp)


func test_player_skin_wins_and_builtin_is_untouched() -> void:
	_put_png(_skins.path_join("B"), BAR)
	_put_png(_skins.path_join("A"), BAR)
	var r := SkinPick.pick(_skins)
	assert_eq(r["root"], _skins.path_join("A"), "排序後第一個合格的")
	assert_false(r["builtin"])
	assert_false(DirAccess.dir_exists_absolute(_parent), "有玩家皮膚：內建的資料夾連建都不建")
	assert_push_warning_count(0)


func test_no_player_skin_uses_builtin() -> void:
	var r := SkinPick.pick(_skins)
	assert_true(r["builtin"])
	assert_eq(r["root"], _parent.path_join("Default"))
	assert_true(DirAccess.dir_exists_absolute(r["root"]))
	assert_true(FileAccess.file_exists(r["root"].path_join("Sound/Taiko/0.Taiko/don.ogg")), "是整套展開的皮膚")


func test_missing_skins_root_uses_builtin_without_engine_errors() -> void:
	var r := SkinPick.pick(_tmp.path_join("nope"))
	assert_true(r["builtin"])
	assert_eq(r["root"], _parent.path_join("Default"))
	assert_engine_error_count(0)
	assert_push_warning_count(0)


func test_files_but_no_subfolders_counts_as_no_player_skin() -> void:
	var f := FileAccess.open(_skins.path_join("readme.txt"), FileAccess.WRITE)
	f.store_string("x")
	f.close()
	var r := SkinPick.pick(_skins)
	assert_true(r["builtin"])
	assert_eq(r["root"], _parent.path_join("Default"))


func test_builtin_disabled_returns_empty_root() -> void:
	SkinPick.builtin_enabled = false
	assert_eq(SkinPick.pick(_skins), {"root": "", "builtin": false})
	assert_eq(SkinPick.pick(_tmp.path_join("nope")), {"root": "", "builtin": false}, "Skins 根不存在也一樣")
	assert_false(DirAccess.dir_exists_absolute(_parent), "關著：不展開")


func test_builtin_that_cannot_extract_returns_empty_root() -> void:
	var blocker := _tmp.path_join("blocker")
	var f := FileAccess.open(blocker, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	SkinPick.builtin_parent = blocker  # 上層是個檔案：建不出資料夾
	assert_eq(SkinPick.pick(_skins), {"root": "", "builtin": false})
	assert_engine_error_count(1)  # DirAccess.make_dir_recursive 自己印的失敗（BuiltinSkin 的測試同樣不比對文字）
	assert_push_warning_count(1)


func test_second_pick_reuses_the_extracted_tree() -> void:
	var a := SkinPick.pick(_skins)
	var marker: String = a["root"].path_join("Sound/Taiko/0.Taiko/don.ogg")
	var f := FileAccess.open(marker, FileAccess.WRITE)
	f.store_string("edited")
	f.close()
	var b := SkinPick.pick(_skins)
	assert_eq(b["root"], a["root"])
	assert_eq(FileAccess.get_file_as_string(marker), "edited", "stamp 相符：不重展開")


func test_unreadable_skins_root_warns_once_and_uses_builtin() -> void:
	OS.execute("chmod", ["000", _skins])
	if DirAccess.open(_skins) != null:
		OS.execute("chmod", ["755", _skins])
		pending("這個環境擋不住讀取（例如 root 身分），造不出「存在但開不了」")
		return
	var r := SkinPick.pick(_skins)
	OS.execute("chmod", ["755", _skins])
	assert_true(r["builtin"], "行為不變：退回內建")
	assert_push_warning("皮膚資料夾 %s 讀不到，改用內建皮膚" % _skins)
	assert_push_warning_count(1)


func test_missing_skins_root_does_not_warn() -> void:
	SkinPick.pick(_tmp.path_join("nope"))
	assert_push_warning_count(0)


func test_env_disables_only_for_a_non_empty_value() -> void:
	assert_false(SkinPick._env_disables(""), "空字串＝沒設")
	assert_true(SkinPick._env_disables("1"))
	assert_true(SkinPick._env_disables("0"), "非空就算（與 Paths 的讀法一致）")


## 在 dir 底下放一張 REQUIRED 裡的散裝 PNG
func _put_png(dir: String, rel: String) -> void:
	var path := dir.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	img.save_png(path)


func test_empty_folder_is_skipped_for_builtin_with_warning() -> void:
	DirAccess.make_dir_recursive_absolute(_skins.path_join("Empty"))
	var r := SkinPick.pick(_skins)
	assert_true(r["builtin"], "空資料夾不算玩家皮膚")
	assert_eq(r["root"], _parent.path_join("Default"))
	assert_push_warning("皮膚資料夾 Empty 裡沒有任何必要素材，略過、改用內建皮膚")
	assert_push_warning_count(1)


func test_wrapped_folder_is_skipped_for_builtin() -> void:
	# 多包一層：Skins/X/X/<素材>，外層 X 自己沒有素材
	_put_png(_skins.path_join("X/X"), BAR)
	var r := SkinPick.pick(_skins)
	assert_true(r["builtin"])
	assert_eq(r["root"], _parent.path_join("Default"))
	assert_push_warning_count(1)


func test_empty_first_folder_falls_through_to_next_player_skin_without_touching_builtin() -> void:
	DirAccess.make_dir_recursive_absolute(_skins.path_join("A-Empty"))
	_put_png(_skins.path_join("B-Real"), BAR)
	var r := SkinPick.pick(_skins)
	assert_eq(r["root"], _skins.path_join("B-Real"))
	assert_false(r["builtin"])
	assert_false(DirAccess.dir_exists_absolute(_parent), "有合格的玩家皮膚：內建的資料夾連建都不建")
	assert_push_warning("皮膚資料夾 A-Empty 裡沒有任何必要素材，略過、改用 B-Real")
	assert_push_warning_count(1)


func test_pack_only_folder_is_qualified() -> void:
	# 皮膚包形式：只有 .pack/（manifest＋.tpk），沒有散裝 PNG
	var dir := _skins.path_join("Packed")
	_put_png(dir, BAR)
	var packs := dir.path_join(".pack")
	DirAccess.make_dir_recursive_absolute(packs)
	var spec := {"group": "enso/core", "pack": "enso-core.tpk", "items": PackedStringArray([BAR])}
	var entry: Dictionary = Bake.bake_group(dir, spec, packs, "rgba8", "atlas")["entry"]
	assert_eq(Bake.write_manifest(packs, "rgba8", [entry]), OK)
	DirAccess.remove_absolute(dir.path_join(BAR))
	assert_false(FileAccess.file_exists(dir.path_join(BAR)), "前提：沒有散裝 PNG")
	var r := SkinPick.pick(_skins)
	assert_eq(r["root"], dir)
	assert_false(r["builtin"])
	assert_false(DirAccess.dir_exists_absolute(_parent))
	assert_push_warning_count(0)


func test_one_required_item_is_enough() -> void:
	_put_png(_skins.path_join("Partial"), BAR)
	var r := SkinPick.pick(_skins)
	assert_eq(r["root"], _skins.path_join("Partial"))
	assert_false(r["builtin"])
	assert_push_warning_count(0)


func test_empty_folder_with_builtin_disabled_returns_it_without_skip_warning() -> void:
	SkinPick.builtin_enabled = false
	DirAccess.make_dir_recursive_absolute(_skins.path_join("Empty"))
	assert_eq(SkinPick.pick(_skins), {"root": _skins.path_join("Empty"), "builtin": false})
	assert_push_warning_count(0)
	assert_false(DirAccess.dir_exists_absolute(_parent))


func test_empty_folder_with_unextractable_builtin_returns_first_folder_without_skip_warning() -> void:
	DirAccess.make_dir_recursive_absolute(_skins.path_join("Empty"))
	var blocker := _tmp.path_join("blocker")
	var f := FileAccess.open(blocker, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	SkinPick.builtin_parent = blocker
	assert_eq(SkinPick.pick(_skins), {"root": _skins.path_join("Empty"), "builtin": false})
	assert_engine_error_count(1)
	assert_push_warning_count(1)  # 只有 BuiltinSkin 展不開那一條，沒有「略過」


func test_unreadable_manifest_is_qualified_without_pick_parsing_it() -> void:
	# pick() 只查 manifest.json 在不在，不解析它（解析會印「讀不懂」警告；真的 manifest 約 0.5MB）
	var packs := _skins.path_join("Packed/.pack")
	DirAccess.make_dir_recursive_absolute(packs)
	var f := FileAccess.open(packs.path_join("manifest.json"), FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	var r := SkinPick.pick(_skins)
	assert_eq(r["root"], _skins.path_join("Packed"))
	assert_false(r["builtin"])
	assert_push_warning_count(0)


func test_skipped_folder_warns_once_per_process() -> void:
	DirAccess.make_dir_recursive_absolute(_skins.path_join("Empty"))
	assert_true(SkinPick.pick(_skins)["builtin"])
	assert_true(SkinPick.pick(_skins)["builtin"])
	assert_push_warning_count(1)


func test_disabled_pack_dir_does_not_qualify_an_empty_folder() -> void:
	# TAIKO_SKIN_PACK_DIR=""＝停用皮膚包：不能拿相對路徑 manifest.json 去查（守門；紅的版本要在工作目錄放 manifest.json，不污染檔案系統就不做）
	var old := OS.get_environment(SkinLoader.PACK_ENV)
	var had := OS.has_environment(SkinLoader.PACK_ENV)
	OS.set_environment(SkinLoader.PACK_ENV, "")
	DirAccess.make_dir_recursive_absolute(_skins.path_join("Empty"))
	var r := SkinPick.pick(_skins)
	if had:
		OS.set_environment(SkinLoader.PACK_ENV, old)
	else:
		OS.unset_environment(SkinLoader.PACK_ENV)
	assert_eq(SkinLoader.pack_dir_of(_skins), _skins.path_join(".pack") if not had else old)
	assert_true(r["builtin"], "停用包＋空資料夾：不合格")
