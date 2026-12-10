extends GutTest

# 選組（StageSets）。規則見 src/view/stage_sets.gd 檔頭。
# 皮膚目錄是測試自己在 user:// 下建的假樹（只有目錄與設定檔），不依賴測試用的皮膚。

const IMG := "Image/04.EnsoGame/"
var _root := ""


func before_each() -> void:
	_root = "user://test_stage_sets_%d" % Time.get_ticks_usec()


func after_each() -> void:
	_rm(_root)


## 建一組：rel＝相對皮膚根的目錄；genre＝null 不寫設定檔
func _set_dir(rel: String, genre: Variant = "default", file := "Config.json") -> void:
	var dir := _root.path_join(rel)
	DirAccess.make_dir_recursive_absolute(dir)
	if genre != null:
		var f := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
		f.store_string("﻿{\r\n  \"songGenreID\": \"%s\"\r\n}" % genre)
		f.close()


func _rm(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	DirAccess.remove_absolute(path)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func test_pick_skips_sets_of_other_genres() -> void:
	# 沒有曲種資訊（""）→ 只從 "default" 挑；"anime" 那組永遠不選
	var cands := {0: "default", 1: "anime", 2: "default"}
	var seen := {}
	var r := _rng(1)
	for i in 200:
		seen[StageSets.pick(cands, "", r)] = true
	var got := seen.keys()
	got.sort()
	assert_eq(got, [0, 2], "200 次只會抽到 default 的兩組、而且兩組都抽得到")


func test_pick_prefers_matching_genre() -> void:
	var cands := {0: "default", 1: "anime", 2: "default", 3: "anime"}
	var seen := {}
	var r := _rng(2)
	for i in 200:
		seen[StageSets.pick(cands, "anime", r)] = true
	var got := seen.keys()
	got.sort()
	assert_eq(got, [1, 3], "曲種相符的組優先")


func test_pick_unmatched_genre_falls_back_to_default() -> void:
	assert_eq(StageSets.pick({0: "anime", 4: "default"}, "jpop", _rng(3)), 4)


func test_pick_without_candidates_is_zero() -> void:
	assert_eq(StageSets.pick({}, "", _rng(4)), 0)
	assert_eq(StageSets.pick({2: "anime"}, "", _rng(4)), 0, "沒有 default 也沒有相符的 → 0")


func test_scan_reads_genre_and_dancer_main_config() -> void:
	_set_dir(IMG + "Background/Upper/0")
	_set_dir(IMG + "Background/Upper/1", "anime")
	_set_dir(IMG + "Background/Upper/2", null)  # 沒有設定檔 → 當 default
	_set_dir(IMG + "Background/Upper/Clear")  # 不是數字的目錄不算
	_set_dir(IMG + "Dancer/3", "anime", "MainConfig.json")
	assert_eq(StageSets.scan(_root, "upper"), {0: "default", 1: "anime", 2: "default"})
	assert_eq(StageSets.scan(_root, "dancer"), {3: "anime"}, "舞者的曲種在 MainConfig.json")
	assert_eq(StageSets.scan(_root, "mob"), {}, "沒有這類目錄 → 空")


func test_roll_covers_every_kind() -> void:
	_set_dir(IMG + "Background/Upper/5")
	_set_dir(IMG + "Background/Lower/Normal/3")
	_set_dir(IMG + "Background/Lower/Clear/1")
	_set_dir(IMG + "Dancer/2", "default", "MainConfig.json")
	_set_dir(IMG + "Mob/1")
	_set_dir(IMG + "Footer/2")
	var got := StageSets.roll(_root, "", _rng(5))
	assert_eq(got, {"upper": 5, "lower": 3, "lower_clear": 1, "dancer": 2, "mob": 1, "footer": 2},
			"每類只有一組時一定抽到它")


func test_roll_on_missing_skin_is_all_zero() -> void:
	assert_eq(StageSets.roll("/nonexistent-stage-sets", "", _rng(6)),
			{"upper": 0, "lower": 0, "lower_clear": 0, "dancer": 0, "mob": 0, "footer": 0})


func test_resolve_injected_sets_win_and_missing_fall_back_to_zero() -> void:
	for n in [0, 5]:
		_set_dir(IMG + "Background/Upper/%d" % n)
	for n in [0, 3]:
		_set_dir(IMG + "Background/Lower/Normal/%d" % n)
	for n in [0, 1]:
		_set_dir(IMG + "Background/Lower/Clear/%d" % n)
	_set_dir(IMG + "Footer/0")
	# 指定的組：{"upper":5,"lower":3,"dancer":3,"footer":2}（沒有 lower_clear、mob）
	var got := StageSets.resolve(_root, {"upper": 5, "lower": 3, "dancer": 3, "footer": 2})
	assert_eq(got, {"upper": 5, "lower": 3, "lower_clear": 0, "dancer": 0, "mob": 0, "footer": 0},
			"給了而且有的照用；沒給的、皮膚沒有那一組的（dancer 3、footer 2）退到 0")
