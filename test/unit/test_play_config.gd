extends GutTest

# PlayMain 的啟動設定檔 play.json 只能用一次（手機自動化腳本推上來的；PC 斷線沒刪掉，
# 手機主人下一次正常啟動也不能被它帶去自動演奏）。

const PlayMainScript := preload("res://src/play/play_main.gd")

var _dir := ""
var _cfg := ""
var _marker := ""


func before_each() -> void:
	_dir = OS.get_user_data_dir().path_join("test_play_config_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)
	_cfg = _dir.path_join("play.json")
	_marker = OS.get_user_data_dir().path_join("test_play_config_marker_%d.txt" % Time.get_ticks_usec())


func after_each() -> void:
	OS.execute("chmod", ["755", _dir])
	for p in [_cfg, _marker]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(_dir)


func _write(text: String) -> void:
	var f := FileAccess.open(_cfg, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_missing_file_is_empty() -> void:
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker), {})


func test_read_once_then_gone() -> void:
	_write('{"song": "~harness-x", "auto": true}')
	var cfg: Dictionary = PlayMainScript.take_play_config(_cfg, _marker)
	assert_eq(cfg.get("song"), "~harness-x")
	assert_eq(cfg.get("auto"), true)
	assert_false(FileAccess.file_exists(_cfg), "讀完就刪")
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker), {}, "第二次啟動是正常啟動")


func test_broken_file_is_consumed_too() -> void:
	_write("{not json")
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker), {})
	assert_false(FileAccess.file_exists(_cfg), "壞掉的也刪，不然每次啟動都會再讀一次")


func test_undeletable_file_is_ignored_the_second_time() -> void:
	if OS.get_environment("USER") == "root":
		pending("root 的 chmod 擋不住刪檔")
		return
	_write('{"auto": true}')
	OS.execute("chmod", ["555", _dir])  # 刪不掉
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker).get("auto"), true, "第一次照用")
	assert_true(FileAccess.file_exists(_cfg), "前提：真的刪不掉")
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker), {}, "同一份第二次要忽略")
	# 換一份新的（下一次比對）要照用
	OS.execute("chmod", ["755", _dir])
	_write('{"auto": true, "perf": true}')
	assert_eq(PlayMainScript.take_play_config(_cfg, _marker).get("perf"), true, "新的一份照用")


## 曲庫：A/{s.tja, t.TJA, readme.txt}、B/u.tja
func _songs() -> String:
	var root := _dir.path_join("songs")
	for rel in ["A/s.tja", "A/t.TJA", "A/readme.txt", "B/u.tja"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(rel).get_base_dir())
		var f := FileAccess.open(root.path_join(rel), FileAccess.WRITE)
		f.store_string("TITLE:x\n")
		f.close()
	_songs_root = root
	return root


var _songs_root := ""


func _rm_songs() -> void:
	if _songs_root.is_empty():
		return
	for rel in ["A/s.tja", "A/t.TJA", "A/readme.txt", "B/u.tja"]:
		DirAccess.remove_absolute(_songs_root.path_join(rel))
	for d in ["A", "B", ""]:
		DirAccess.remove_absolute(_songs_root.path_join(d))
	_songs_root = ""


func test_candidates_with_request_is_exactly_that_chart() -> void:
	var root := _songs()
	var c := PlayMainScript.candidates(root, {"song": "other", "course": "easy"}, {"tja": root.path_join("A/s.tja"), "course": "hard"})
	assert_eq(c, [{"dir": root.path_join("A"), "file": "s.tja", "course": "hard"}])
	assert_eq(get_errors().size(), 0, "request 優先：不看 cfg.song（不警告找不到 other）")
	_rm_songs()


func test_candidates_without_request_keeps_old_rules() -> void:
	var root := _songs()
	var a := root.path_join("A")
	var b := root.path_join("B")
	assert_eq(PlayMainScript.candidates(root, {"song": "A"}, {}),
		[{"dir": a, "file": "s.tja", "course": ""}, {"dir": a, "file": "t.TJA", "course": ""}],
		"cfg.song 有 → 只有那個資料夾的 tja（副檔名不分大小寫、不是 tja 的略過）")
	assert_eq(PlayMainScript.candidates(root, {"course": "oni"}, {}),
		[{"dir": a, "file": "s.tja", "course": "oni"}, {"dir": a, "file": "t.TJA", "course": "oni"},
			{"dir": b, "file": "u.tja", "course": "oni"}],
		"沒有 song → 每個資料夾每個 tja，course＝cfg.course")
	assert_eq(PlayMainScript.candidates(root, {}, {}).map(func(d: Dictionary) -> String: return d["course"]), ["", "", ""],
		"沒有 course → 空字串（照 COURSE_ORDER 挑）")
	assert_eq(get_errors().size(), 0, "前提：上面都沒有警告")
	assert_eq(PlayMainScript.candidates(root, {"song": "nope"}, {}).size(), 3, "song 找不到 → 照原本規則（全部）")
	assert_eq(get_errors().size(), 1, "並且警告一次")
	_rm_songs()
