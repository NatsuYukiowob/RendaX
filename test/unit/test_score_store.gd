extends GutTest

# 成績檔（user://scores.json）。ScoreStore.path 一律指到 user://test-scores/，不碰真的成績檔。

const DIR := "user://test-scores"
const FILE := "user://test-scores/scores.json"
const K1 := "k1:oni"
const K2 := "k2:oni"
const PREV := "user://test-scores/scores.json.prev"


func before_each() -> void:
	WavFixture.rm_rf(DIR)
	DirAccess.make_dir_recursive_absolute(DIR)
	ScoreStore.path = FILE


func after_each() -> void:
	ScoreStore.path = ScoreStore.DEFAULT_PATH
	WavFixture.rm_rf(DIR)


func _sum(score: int, crown := "", good := 10, ok := 2, bad := 1, roll := 5, mc := 7) -> Judge.Summary:
	var s := Judge.Summary.new()
	s.score = score
	s.crown = crown
	s.good = good
	s.ok = ok
	s.bad = bad
	s.roll_hits = roll
	s.max_combo = mc
	return s


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _files() -> PackedStringArray:
	return DirAccess.get_files_at(DIR)


func _bad_files() -> Array[String]:
	var out: Array[String] = []
	for f in _files():
		if f.begins_with("scores.json.bad-"):
			out.append(f)
	return out


# ---- best_update ----

func test_best_update_no_prev() -> void:
	assert_false(ScoreStore.best_update({}, 5000)["shown"])


func test_best_update_higher() -> void:
	var r := ScoreStore.best_update({"score": 1000}, 1500)
	assert_true(r["shown"])
	assert_eq(r["diff"], 500)


func test_best_update_equal_and_lower() -> void:
	assert_false(ScoreStore.best_update({"score": 1000}, 1000)["shown"])
	assert_false(ScoreStore.best_update({"score": 1000}, 900)["shown"])


# ---- submit / reload ----

func test_first_submit_and_reload() -> void:
	ScoreStore.load_default().submit(K1, _sum(1000), "2026-11-20")
	var r: Dictionary = ScoreStore.load_default().get_record(K1)
	assert_eq(r["score"], 1000)
	assert_eq(r["crown"], "")
	assert_eq(r["plays"], 1)
	assert_eq(r["last"], "2026-11-20")
	assert_eq(r["good"], 10)
	assert_eq(r["ok"], 2)
	assert_eq(r["bad"], 1)
	assert_eq(r["roll"], 5)
	assert_eq(r["max_combo"], 7)
	for k in ["score", "good", "ok", "bad", "roll", "max_combo", "plays"]:
		assert_eq(typeof(r[k]), TYPE_INT, "%s 要是 int（JSON 讀回是 float，要轉）" % k)


func test_missing_key_is_empty() -> void:
	assert_eq(ScoreStore.load_default().get_record("nope"), {})


func test_get_record_returns_a_copy() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-20")
	var r := st.get_record(K1)
	r["score"] = 1
	assert_eq(st.get_record(K1)["score"], 1000, "改回傳值不能動到店裡的紀錄")


func test_all_records_returns_a_deep_copy() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-20")
	var all := st.all_records()
	all[K1]["score"] = 1
	all["extra"] = {}
	assert_eq(st.get_record(K1)["score"], 1000, "內層字典也是複本")
	assert_eq(st.all_records().keys(), [K1], "外層也是複本")


func test_default_path_is_user_scores_json() -> void:
	# 成績檔放哪是對使用者資料的承諾：改了就等於舊成績全部看不到
	assert_eq(ScoreStore.DEFAULT_PATH, "user://scores.json")


func test_higher_score_replaces_whole_set() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000, "", 10, 2, 1, 5, 7), "2026-11-01")
	st.submit(K1, _sum(2000, "", 20, 4, 3, 9, 15), "2026-11-02")
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq([r["score"], r["good"], r["ok"], r["bad"], r["roll"], r["max_combo"]], [2000, 20, 4, 3, 9, 15])
	assert_eq(r["plays"], 2)
	assert_eq(r["last"], "2026-11-02")


func test_lower_or_equal_keeps_set_but_counts_play() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(2000, "", 20, 4, 3, 9, 15), "2026-11-01")
	st.submit(K1, _sum(1000, "", 1, 1, 1, 1, 1), "2026-11-02")
	st.submit(K1, _sum(2000, "", 2, 2, 2, 2, 2), "2026-11-03")
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq([r["score"], r["good"], r["ok"], r["bad"], r["roll"], r["max_combo"]], [2000, 20, 4, 3, 9, 15])
	assert_eq(r["plays"], 3)
	assert_eq(r["last"], "2026-11-03")


func test_crown_independent_of_score() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(900, "perfect", 30, 0, 0, 0, 30), "2026-11-01")
	st.submit(K1, _sum(950, "clear", 11, 12, 13, 14, 15), "2026-11-02")
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq(r["score"], 950)
	assert_eq(r["good"], 11, "分數那組用第二局的")
	assert_eq(r["crown"], "perfect")


func test_crown_only_goes_up() -> void:
	var st := ScoreStore.new()
	var seq := ["", "clear", "fc", "perfect", "fc", "", "clear"]
	var want := ["", "clear", "fc", "perfect", "perfect", "perfect", "perfect"]
	for i in seq.size():
		st.submit(K1, _sum(100 + i, seq[i]), "2026-11-20")
		assert_eq(st.get_record(K1)["crown"], want[i], "第 %d 局" % i)


func test_two_keys_independent() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	st.submit(K2, _sum(500, "clear"), "2026-11-02")
	var again := ScoreStore.load_default()
	assert_eq(again.get_record(K1)["score"], 1000)
	assert_eq(again.get_record(K2)["score"], 500)
	assert_eq(again.get_record(K1)["plays"], 1)
	assert_eq(again.all_records().size(), 2)
	assert_true(again.all_records().has(K1) and again.all_records().has(K2))


func test_atomic_write_leaves_no_tmp() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	st.submit(K1, _sum(3000), "2026-11-02")
	var files := Array(_files())
	files.sort()
	assert_eq(files, ["scores.json", "scores.json.prev"], "只剩 scores.json 與上一份備份、沒有 .tmp")
	var data: Dictionary = JSON.parse_string(_read(FILE))
	assert_eq(int(data["version"]), 1)
	assert_eq(int(data["records"][K1]["score"]), 3000)
	assert_eq(int(data["records"][K1]["plays"]), 2)


# ---- submit 的回傳值（＝真的寫進磁碟）----
# 還沒有回傳值時 submit() 回 null：用 call() 取值，紅的時候是斷言失敗而不是 parse error

func test_submit_returns_true_when_written() -> void:
	var st := ScoreStore.load_default()
	assert_eq(st.call("submit", K1, _sum(1000), "2026-11-20"), true)
	assert_eq(int(JSON.parse_string(_read(FILE))["records"][K1]["plays"]), 1)


func test_submit_returns_false_when_memory_only() -> void:
	var st := ScoreStore.new()
	assert_eq(st.call("submit", K1, _sum(1000), "2026-11-20"), false)
	assert_eq(st.get_record(K1)["plays"], 1, "記憶體照常更新")


func test_submit_returns_false_when_tmp_write_fails() -> void:
	var st := ScoreStore.load_default()
	st._write_tmp = func(_p: String, _t: String) -> bool: return false
	assert_eq(st.call("submit", K1, _sum(1000), "2026-11-20"), false)
	assert_eq(st.get_record(K1)["plays"], 1, "記憶體照常更新")
	assert_false(FileAccess.file_exists(FILE))


func test_submit_returns_false_when_rename_fails() -> void:
	var st := ScoreStore.load_default()
	st._rename = func(a: String, b: String) -> int: return ERR_FILE_NO_PERMISSION if a.ends_with(".tmp") else DirAccess.rename_absolute(a, b)
	assert_eq(st.call("submit", K1, _sum(1000), "2026-11-20"), false)
	assert_eq(st.get_record(K1)["plays"], 1, "記憶體照常更新")
	assert_eq(Array(_files()), [], "改名失敗的 tmp 要刪")


func test_submit_returns_false_when_bad_file_unmovable() -> void:
	_write(FILE, "{not json")
	var st := _store_with_failing_rename()
	assert_eq(st.call("submit", K1, _sum(1000), "2026-11-20"), false)
	assert_eq(_read(FILE), "{not json")


# ---- 壞檔 ----

func test_corrupt_file_set_aside() -> void:
	_write(FILE, "{not json")
	var st := ScoreStore.load_default()
	assert_eq(st.all_records(), {})
	var bad := _bad_files()
	assert_eq(bad.size(), 1)
	assert_eq(_read(DIR.path_join(bad[0])), "{not json")
	assert_false(FileAccess.file_exists(FILE))
	st.submit(K1, _sum(1000), "2026-11-20")
	assert_eq(ScoreStore.load_default().get_record(K1)["score"], 1000)
	assert_eq(_bad_files().size(), 1, "合法新檔讀回來不會再產生 .bad")


func test_second_bad_file_in_same_second_gets_suffix_and_keeps_first() -> void:
	# 兩次壞檔的 unix 秒相同：後來的要加 -n 後綴，不能蓋掉前一份
	_write(FILE, "{first")
	ScoreStore.load_default()
	_write(FILE, "{second")
	ScoreStore.load_default()
	var bad := _bad_files()
	assert_eq(bad.size(), 2, "兩份壞檔都留著")
	var texts: Array[String] = []
	for f in bad:
		texts.append(_read(DIR.path_join(f)))
	texts.sort()
	assert_eq(texts, ["{first", "{second"])


func test_newer_version_set_aside() -> void:
	var txt := '{"version": 2, "records": {"k1:oni": {"score": 99}}}'
	_write(FILE, txt)
	var st := ScoreStore.load_default()
	assert_eq(st.all_records(), {})
	var bad := _bad_files()
	assert_eq(bad.size(), 1)
	assert_eq(_read(DIR.path_join(bad[0])), txt)
	st.submit(K1, _sum(1000), "2026-11-20")
	assert_eq(int(JSON.parse_string(_read(FILE))["version"]), 1)


func test_missing_version_set_aside() -> void:
	_write(FILE, '{"records": {}}')
	assert_eq(ScoreStore.load_default().all_records(), {})
	assert_eq(_bad_files().size(), 1)


func test_top_level_not_object_set_aside() -> void:
	_write(FILE, "[1, 2]")
	assert_eq(ScoreStore.load_default().all_records(), {})
	assert_eq(_bad_files().size(), 1)


func test_records_not_object_set_aside() -> void:
	_write(FILE, '{"version": 1, "records": [1]}')
	assert_eq(ScoreStore.load_default().all_records(), {})
	assert_eq(_bad_files().size(), 1)


func test_one_bad_record_skipped_others_kept() -> void:
	var txt := '{"version": 1, "records": {"bad:oni": 5, "k1:oni": {"score": 700, "good": 1, "ok": 2, "bad": 3, "roll": 4, "max_combo": 5, "crown": "fc", "plays": 6, "last": "2026-01-02"}}}'
	_write(FILE, txt)
	var st := ScoreStore.load_default()
	assert_eq(st.get_record("bad:oni"), {})
	assert_eq(st.get_record(K1)["score"], 700)
	assert_eq(st.get_record(K1)["crown"], "fc")
	assert_eq(st.get_record(K1)["plays"], 6)
	assert_eq(_bad_files().size(), 0, "單筆壞的不搬走整個檔")


# ---- 寫不進去／記憶體 ----

func test_unwritable_path_keeps_memory_record() -> void:
	_write(DIR.path_join("a-file"), "x")
	ScoreStore.path = DIR.path_join("a-file/scores.json")
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-20")
	assert_eq(st.get_record(K1)["score"], 1000)
	assert_eq(_read(DIR.path_join("a-file")), "x", "原本那個檔不受影響")


func test_new_store_is_memory_only() -> void:
	var st := ScoreStore.new()
	st.submit(K1, _sum(1000), "2026-11-20")
	assert_eq(st.get_record(K1)["score"], 1000)
	assert_eq(_files().size(), 0)


func test_lower_score_higher_crown_upgrades_crown_only() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000, "", 10, 2, 1, 5, 7), "2026-11-01")
	st.submit(K1, _sum(500, "perfect", 1, 1, 1, 1, 1), "2026-11-02")
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq(r["score"], 1000)
	assert_eq([r["good"], r["ok"], r["bad"], r["roll"], r["max_combo"]], [10, 2, 1, 5, 7], "分數沒贏、計數不動")
	assert_eq(r["crown"], "perfect", "王冠與分數獨立")
	assert_eq(r["plays"], 2)


# 手造一個「讀不懂的檔搬不開」的 store（_rename 換成永遠失敗）
func _store_with_failing_rename() -> ScoreStore:
	var st := ScoreStore.new()
	st._path = FILE
	st._rename = func(a: String, b: String) -> int: return ERR_FILE_NO_PERMISSION if ".bad-" in b else DirAccess.rename_absolute(a, b)
	st._load()
	return st


func test_unmovable_bad_file_is_never_overwritten() -> void:
	_write(FILE, "{not json")
	var st := _store_with_failing_rename()
	st.submit(K1, _sum(1000), "2026-11-20")
	assert_eq(st.get_record(K1)["score"], 1000, "記憶體照常更新")
	assert_eq(_read(FILE), "{not json", "搬不開就不寫磁碟、原檔不動")
	assert_eq(Array(_files()), ["scores.json"], "沒有 tmp、沒有 .bad")


func test_write_failure_keeps_old_file_and_no_tmp() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	var good := _read(FILE)
	st._write_tmp = func(p: String, _t: String) -> bool:
		_write(p, "{trunc")  # 寫到一半失敗：留下截斷的 tmp
		return false
	st.submit(K1, _sum(2000), "2026-11-02")
	assert_eq(_read(FILE), good, "寫 tmp 失敗不可改名蓋過好檔")
	assert_eq(Array(_files()), ["scores.json"], "殘留 tmp 要刪")
	assert_eq(st.get_record(K1)["score"], 2000, "記憶體照常更新")


# ---- 上一份備份（<path>.prev）----

## 合法的成績檔內容：K1 一筆、分數 score（帶 crown：缺 crown 時 _clean() 的 `in CROWNS` 會印引擎 ERROR，既有行為）
func _good(score: int) -> String:
	return JSON.stringify({"version": 1, "records": {K1: {"score": score, "plays": 1, "crown": "", "last": "2026-11-01"}}})


func test_backup_not_made_by_first_save() -> void:
	ScoreStore.load_default().submit(K1, _sum(1000), "2026-11-01")
	assert_false(FileAccess.file_exists(PREV))


func test_backup_holds_previous_save() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	var first := _read(FILE)
	st.submit(K1, _sum(2000), "2026-11-02")
	assert_eq(_read(PREV), first, ".prev＝第一次存檔的內容")
	assert_eq(int(JSON.parse_string(_read(FILE))["records"][K1]["score"]), 2000)


func test_backup_used_when_main_is_empty() -> void:
	_write(PREV, _good(700))
	_write(FILE, "")  # 改名後斷電：主檔 0 位元組
	var st := ScoreStore.load_default()
	assert_eq(st.get_record(K1).get("score"), 700, "讀到 .prev 的紀錄")
	var bad := _bad_files()
	assert_eq(bad.size(), 1, "0 位元組的主檔照舊搬開")
	assert_eq(_read(DIR.path_join(bad[0])), "")
	assert_false(FileAccess.file_exists(FILE))


func test_backup_used_when_main_missing() -> void:
	_write(PREV, _good(700))
	assert_eq(ScoreStore.load_default().get_record(K1).get("score"), 700)
	assert_eq(_bad_files().size(), 0)


func test_backup_unreadable_too_starts_empty_and_keeps_it() -> void:
	_write(FILE, "{not json")
	_write(PREV, "[1")
	assert_eq(ScoreStore.load_default().all_records(), {})
	assert_eq(_read(PREV), "[1", ".prev 不搬也不刪")
	assert_eq(_bad_files().size(), 1)


func test_backup_ignored_when_main_is_good() -> void:
	_write(FILE, _good(900))
	_write(PREV, _good(700))
	assert_eq(ScoreStore.load_default().get_record(K1).get("score"), 900, "主檔讀得懂就用主檔")
	assert_eq(_read(PREV), _good(700))
	assert_eq(_bad_files().size(), 0)


func test_backup_rename_failure_still_saves_main() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	st._rename = func(a: String, b: String) -> int: return ERR_FILE_NO_PERMISSION if b.ends_with(".prev") else DirAccess.rename_absolute(a, b)
	assert_true(st.submit(K1, _sum(2000), "2026-11-02"), "主檔 → .prev 失敗只警告，新的主檔照寫")
	assert_eq(int(JSON.parse_string(_read(FILE))["records"][K1]["score"]), 2000)
	assert_false(FileAccess.file_exists(PREV))


# ---- 最後一步（tmp → 主檔）改名失敗：主檔從 .prev 搬回來 ----

func test_final_rename_failure_restores_main() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	var first := _read(FILE)
	st._rename = func(a: String, b: String) -> int: return ERR_FILE_NO_PERMISSION if a.ends_with(".tmp") else DirAccess.rename_absolute(a, b)
	assert_false(st.submit(K1, _sum(2000), "2026-11-02"))
	assert_true(FileAccess.file_exists(FILE), "主檔要搬回來")
	if FileAccess.file_exists(FILE):
		assert_eq(_read(FILE), first, "主檔是第一次存的內容")
	assert_false(FileAccess.file_exists(FILE + ".tmp"))


func test_final_rename_and_restore_failure_keeps_data_in_prev() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	var first := _read(FILE)
	st._rename = func(a: String, b: String) -> int:
		return ERR_FILE_NO_PERMISSION if a.ends_with(".tmp") or a.ends_with(".prev") else DirAccess.rename_absolute(a, b)
	assert_false(st.submit(K1, _sum(2000), "2026-11-02"))
	assert_true(FileAccess.file_exists(PREV), "搬回失敗：資料留在 .prev")
	if FileAccess.file_exists(PREV):
		assert_eq(_read(PREV), first)
	assert_false(FileAccess.file_exists(FILE + ".tmp"))



func test_final_rename_failure_without_backup_keeps_main() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(1000), "2026-11-01")
	st.submit(K1, _sum(1500), "2026-11-02")  # .prev＝第一次、主檔＝第二次
	var second := _read(FILE)
	st._rename = func(a: String, b: String) -> int:
		return ERR_FILE_NO_PERMISSION if a.ends_with(".tmp") or b.ends_with(".prev") else DirAccess.rename_absolute(a, b)
	assert_false(st.submit(K1, _sum(2000), "2026-11-03"))
	assert_eq(_read(FILE), second, "這次沒搬成 .prev 就不搬回：舊的 .prev 不可蓋掉主檔")

# ---- 缺 crown 欄位的紀錄 ----

func test_record_without_crown_reads_as_empty_crown() -> void:
	_write(FILE, '{"version": 1, "records": {"k1:oni": {"score": 700, "good": 4, "plays": 3, "last": "2026-01-02"}}}')
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq(r.get("crown"), "")
	assert_eq([r.get("score"), r.get("good"), r.get("plays"), r.get("last")], [700, 4, 3, "2026-01-02"])
	assert_engine_error_count(0, "缺 crown 不可印引擎 ERROR")


# ---- kiwami（極スコア） ----

func test_submit_stores_kiwami_and_reload_keeps_it() -> void:
	ScoreStore.load_default().submit(K1, _sum(900000), "2026-11-30", 1003500)
	assert_eq(ScoreStore.load_default().get_record(K1)["kiwami"], 1003500)


func test_kiwami_kept_when_lower_score_has_other_kiwami() -> void:
	# 分岐譜的 kiwami 依路線而不同：分數沒換就不換 kiwami，score 與 kiwami 來自同一局
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(900000), "2026-11-30", 1000000)
	st.submit(K1, _sum(800000), "2026-11-30", 1003500)
	assert_eq(st.get_record(K1)["score"], 900000)
	assert_eq(st.get_record(K1)["kiwami"], 1000000)
	assert_eq(ScoreStore.load_default().get_record(K1)["kiwami"], 1000000)


func test_kiwami_filled_into_old_record_even_with_lower_score() -> void:
	# 這個欄位出現前的舊紀錄 kiwami 是 0：分數沒換也要補上
	_write(FILE, '{"version": 1, "records": {"k1:oni": {"score": 900000, "good": 1, "ok": 0, "bad": 0, "roll": 0, "max_combo": 1, "crown": "", "plays": 2, "last": "2026-11-01"}}}')
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(800000), "2026-11-30", 1003500)
	assert_eq(st.get_record(K1)["score"], 900000)
	assert_eq(st.get_record(K1)["kiwami"], 1003500)


func test_kiwami_replaced_with_higher_score() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(800000), "2026-11-30", 1000000)
	st.submit(K1, _sum(900000), "2026-11-30", 1003500)
	assert_eq(st.get_record(K1)["score"], 900000)
	assert_eq(st.get_record(K1)["kiwami"], 1003500)


func test_submit_without_kiwami_keeps_old() -> void:
	var st := ScoreStore.load_default()
	st.submit(K1, _sum(900000), "2026-11-30", 1003500)
	st.submit(K1, _sum(950000), "2026-11-30")
	assert_eq(st.get_record(K1)["score"], 950000)
	assert_eq(st.get_record(K1)["kiwami"], 1003500)


func test_old_record_without_kiwami_reads_zero() -> void:
	_write(FILE, '{"version": 1, "records": {"k1:oni": {"score": 5000, "good": 1, "ok": 0, "bad": 0, "roll": 0, "max_combo": 1, "crown": "fc", "plays": 2, "last": "2026-11-01"}}}')
	var r := ScoreStore.load_default().get_record(K1)
	assert_eq(r["kiwami"], 0)
	assert_eq(r["crown"], "fc")
	assert_eq(ScoreStore.rank_of(r), 0)
	assert_engine_error_count(0)


func test_rank_of_uses_kiwami() -> void:
	assert_eq(ScoreStore.rank_of({"score": 1003500, "kiwami": 1003500}), 7)
	assert_eq(ScoreStore.rank_of({"score": 500000, "kiwami": 1000000}), 1)
	assert_eq(ScoreStore.rank_of({"score": 500000, "kiwami": 0}), 0)
	assert_eq(ScoreStore.rank_of({"score": 500000}), 0)


# ---- course_stats（統計牌的資料） ----

func test_course_stats_counts_oni_and_ura_only() -> void:
	var recs := {
		"a:oni": {"score": 980000, "kiwami": 1000000, "crown": "perfect"},   # 98% → 段位 6
		"b:ura": {"score": 700000, "kiwami": 1000000, "crown": "clear"},     # 70% → 段位 3
		"c:hard": {"score": 990000, "kiwami": 1000000, "crown": "fc"},       # 不是おに／裏：不算
		"d:oni": {"score": 900000, "kiwami": 0, "crown": "fc"},              # 沒有極スコア → 段位 0
		"e:oni": {"score": 100, "kiwami": 1000000, "crown": ""},             # 段位 0、沒王冠
	}
	var st := ScoreStore.course_stats(recs)
	assert_eq(st["rank"], PackedInt32Array([0, 0, 1, 0, 0, 1, 0]))
	assert_eq(st["crown"], PackedInt32Array([1, 1, 1]))


func test_course_stats_counts_records_of_songs_not_in_library() -> void:
	# course_stats 只看 records：鍵的雜湊不在任何曲庫裡也算
	var st := ScoreStore.course_stats({"0123456789abcdef-not-in-any-library:ura": {"score": 1000000, "kiwami": 1000000, "crown": "perfect"}})
	assert_eq(st["rank"], PackedInt32Array([0, 0, 0, 0, 0, 0, 1]))
	assert_eq(st["crown"], PackedInt32Array([0, 0, 1]))
	assert_eq(ScoreStore.course_stats({})["rank"], PackedInt32Array([0, 0, 0, 0, 0, 0, 0]), "空的成績檔：全 0")
