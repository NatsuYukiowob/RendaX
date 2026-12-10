extends GutTest

# ResultData.settle：先比再寫；practice 不出成績、auto 只比不寫、formal 才寫；key "" 不寫。
# 多半用 ScoreStore.new()（只在記憶體）；看 saved 的幾條把 ScoreStore.path 指到 user://test-result-data/，不碰 user://scores.json。

const KEY := "abc:oni"
const DATE := "2026-11-20"
const DIR := "user://test-result-data"


func after_each() -> void:
	ScoreStore.path = ScoreStore.DEFAULT_PATH
	WavFixture.rm_rf(DIR)


## 連檔案的 store（暫存目錄、空的）
func _file_store() -> ScoreStore:
	WavFixture.rm_rf(DIR)
	DirAccess.make_dir_recursive_absolute(DIR)
	ScoreStore.path = DIR.path_join("scores.json")
	return ScoreStore.load_default()


func _sum(score: int, crown := "clear") -> Judge.Summary:
	var s := Judge.Summary.new()
	s.score = score
	s.good = 10
	s.ok = 2
	s.bad = 1
	s.roll_hits = 5
	s.max_combo = 7
	s.gauge = 82.5
	s.crown = crown
	return s


func _store_with(score: int) -> ScoreStore:
	var st := ScoreStore.new()
	st.submit(KEY, _sum(score), "2026-11-01")
	return st


func test_practice_returns_null_and_does_not_touch_store() -> void:
	var st := ScoreStore.new()
	var d := ResultData.settle(st, KEY, &"practice", &"clear", _sum(5000), 10000, DATE)
	assert_null(d)
	assert_eq(st.all_records().size(), 0)


func test_formal_first_play_is_saved_without_best_banner() -> void:
	var st := ScoreStore.new()
	var d := ResultData.settle(st, KEY, &"formal", &"clear", _sum(5000), 10000, DATE)
	assert_not_null(d)
	assert_false(d.best_shown, "沒有舊紀錄不顯示ベストスコア更新")
	assert_eq(d.best_diff, 0)
	assert_eq(d.kind, &"formal")
	assert_eq(d.result, &"clear")
	assert_eq(d.score, 5000)
	assert_eq(d.good, 10)
	assert_eq(d.ok, 2)
	assert_eq(d.bad, 1)
	assert_eq(d.roll_hits, 5)
	assert_eq(d.max_combo, 7)
	assert_almost_eq(d.gauge, 82.5, 0.0001)
	assert_eq(d.crown, "clear")
	var r := st.get_record(KEY)
	assert_eq(int(r.get("score", -1)), 5000)
	assert_eq(int(r.get("plays", -1)), 1)
	assert_eq(str(r.get("last", "")), DATE)


func test_formal_beating_old_record_shows_diff_and_saves() -> void:
	var st := _store_with(1000)
	var d := ResultData.settle(st, KEY, &"formal", &"clear", _sum(1500), 10000, DATE)
	assert_true(d.best_shown)
	assert_eq(d.best_diff, 500, "先比再寫：差額是對舊紀錄 1000")
	assert_eq(int(st.get_record(KEY)["score"]), 1500)
	assert_eq(int(st.get_record(KEY)["plays"]), 2)


func test_formal_equal_score_no_banner() -> void:
	var st := _store_with(1000)
	var d := ResultData.settle(st, KEY, &"formal", &"clear", _sum(1000), 10000, DATE)
	assert_false(d.best_shown)
	assert_eq(d.best_diff, 0)
	assert_eq(int(st.get_record(KEY)["plays"]), 2)


func test_formal_lower_score_no_banner() -> void:
	var st := _store_with(1000)
	var d := ResultData.settle(st, KEY, &"formal", &"fail", _sum(900, ""), 10000, DATE)
	assert_false(d.best_shown)
	assert_eq(d.best_diff, 0)
	assert_eq(int(st.get_record(KEY)["score"]), 1000)
	assert_eq(int(st.get_record(KEY)["plays"]), 2)


func test_auto_compares_but_does_not_save() -> void:
	var st := _store_with(1000)
	var d := ResultData.settle(st, KEY, &"auto", &"dfc", _sum(1500, "perfect"), 10000, DATE)
	assert_true(d.best_shown)
	assert_eq(d.best_diff, 500)
	assert_eq(d.kind, &"auto")
	assert_eq(int(st.get_record(KEY)["score"]), 1000, "auto 不寫入")
	assert_eq(int(st.get_record(KEY)["plays"]), 1, "auto 不算 plays")
	assert_eq(str(st.get_record(KEY)["crown"]), "clear", "auto 不改王冠")


func test_auto_prev_best_from_play_json_only_affects_display() -> void:
	var st := ScoreStore.new()
	var d := ResultData.settle(st, KEY, &"auto", &"dfc", _sum(971800, "perfect"), 1000000, DATE, 913500)
	assert_true(d.best_shown)
	# 971800 − 913500 = 58300
	assert_eq(d.best_diff, 58300)
	assert_eq(st.all_records().size(), 0, "prev_best 只影響顯示、不寫檔")


func test_prev_best_overrides_stored_record() -> void:
	# play.json 的 prev_best 視同舊紀錄是這個值，即使 store 裡有別的分數
	var st := _store_with(1400)
	var d := ResultData.settle(st, KEY, &"formal", &"clear", _sum(1500), 10000, DATE, 1000)
	assert_true(d.best_shown)
	assert_eq(d.best_diff, 500)


func test_formal_with_empty_key_does_not_save() -> void:
	var st := ScoreStore.new()
	var d := ResultData.settle(st, "", &"formal", &"clear", _sum(5000), 10000, DATE)
	assert_not_null(d)
	assert_eq(d.score, 5000)
	assert_eq(st.all_records().size(), 0, "tja 讀不到（鍵是空字串）不寫")


func test_rank_from_score_and_kiwami() -> void:
	# 850000 / 1000000 ＝ 85%：過了 50／60／70／80，沒過 90 → 第 4 級
	var d := ResultData.settle(ScoreStore.new(), KEY, &"auto", &"clear", _sum(850000), 1000000, DATE)
	assert_eq(d.rank, 4)
	# 950000 / 1000000 ＝ 95%：剛好到第 6 級
	d = ResultData.settle(ScoreStore.new(), KEY, &"auto", &"clear", _sum(950000), 1000000, DATE)
	assert_eq(d.rank, 6)


# ---- from_dict（渲染工具的 fixture 用）----

func test_from_dict_converts_numbers_and_keeps_given_fields() -> void:
	var d := ResultData.from_dict({"score": 971800.0, "crown": "clear", "balloon_col": 2})
	assert_typeof(d.score, TYPE_INT)
	assert_eq(d.score, 971800)
	assert_eq(d.crown, "clear")
	assert_eq(d.balloon_col, 2)
	assert_false(d.best_shown, "沒給的用預設值")
	assert_eq(d.title, "")
	assert_eq(d.kind, &"formal")


func test_from_dict_empty_gives_defaults_and_balloon_col_unset() -> void:
	var d := ResultData.from_dict({})
	assert_eq(d.balloon_col, -1, "沒指定 ＝ -1")
	assert_eq(d.score, 0)
	assert_eq(d.result, &"")


func test_from_dict_all_fields_from_json_numbers() -> void:
	var j: Variant = JSON.parse_string('{"title":"T","subtitle":"S","course":"oni","level":9,"kind":"formal","result":"fail","score":123400,"good":1,"ok":2,"bad":3,"roll_hits":4,"max_combo":5,"gauge":37.5,"norma":65.0,"crown":"fc","rank":2,"best_shown":true,"best_diff":5600,"balloon_col":2}')
	var d := ResultData.from_dict(j)
	assert_eq([d.title, d.subtitle, d.course, d.level, d.kind, d.result], ["T", "S", "oni", 9, &"formal", &"fail"])
	assert_eq([d.score, d.good, d.ok, d.bad, d.roll_hits, d.max_combo], [123400, 1, 2, 3, 4, 5])
	assert_eq([d.gauge, d.norma, d.crown, d.rank], [37.5, 65.0, "fc", 2])
	assert_eq([d.best_shown, d.best_diff, d.balloon_col], [true, 5600, 2])
	for v: Variant in [d.level, d.good, d.ok, d.bad, d.roll_hits, d.max_combo, d.rank, d.best_diff, d.balloon_col]:
		assert_typeof(v, TYPE_INT)


# ---- saved：submit() 真的寫進磁碟才 true（還沒有這個欄位時 get() 回 null → 斷言失敗，不是 parse error）----

func test_settle_formal_saved_when_written() -> void:
	var d := ResultData.settle(_file_store(), KEY, &"formal", &"clear", _sum(5000), 10000, DATE)
	assert_eq(d.get("saved"), true)


func test_settle_formal_not_saved_when_write_fails() -> void:
	var st := _file_store()
	st._write_tmp = func(_p: String, _t: String) -> bool: return false
	var d := ResultData.settle(st, KEY, &"formal", &"clear", _sum(5000), 10000, DATE)
	assert_eq(int(st.get_record(KEY)["plays"]), 1, "記憶體的 plays 有 +1（舊的 saved 算法就是看這個）")
	assert_eq(d.get("saved"), false, "磁碟沒寫進去")


func test_settle_auto_not_saved() -> void:
	var d := ResultData.settle(_file_store(), KEY, &"auto", &"clear", _sum(5000), 10000, DATE)
	assert_eq(d.get("saved"), false)


func test_settle_empty_key_not_saved() -> void:
	var d := ResultData.settle(_file_store(), "", &"formal", &"clear", _sum(5000), 10000, DATE)
	assert_eq(d.get("saved"), false)


func test_settle_formal_passes_kiwami() -> void:
	var st := _file_store()
	ResultData.settle(st, KEY, &"formal", &"clear", _sum(5000), 1003500, DATE)
	assert_eq(st.get_record(KEY)["kiwami"], 1003500)


func test_to_dict_round_trips_through_from_dict() -> void:
	var d := ResultData.new()
	d.title = "合成曲名"
	d.subtitle = "合成副標"
	d.course = "oni"
	d.level = 9
	d.kind = &"auto"
	d.result = &"fc"
	d.score = 123400
	d.good = 321
	d.ok = 12
	d.bad = 3
	d.roll_hits = 45
	d.max_combo = 222
	d.gauge = 87.5
	d.norma = 70.0
	d.crown = "fc"
	d.rank = 4
	d.best_shown = true
	d.best_diff = 5600
	d.balloon_col = 2
	var back := ResultData.from_dict(d.to_dict())
	assert_eq(back.title, d.title)
	assert_eq(back.subtitle, d.subtitle)
	assert_eq(back.course, d.course)
	assert_eq(back.level, d.level)
	assert_eq(back.kind, d.kind)
	assert_eq(back.result, d.result)
	assert_eq(back.score, d.score)
	assert_eq(back.good, d.good)
	assert_eq(back.ok, d.ok)
	assert_eq(back.bad, d.bad)
	assert_eq(back.roll_hits, d.roll_hits)
	assert_eq(back.max_combo, d.max_combo)
	assert_almost_eq(back.gauge, d.gauge, 0.0001)
	assert_almost_eq(back.norma, d.norma, 0.0001)
	assert_eq(back.crown, d.crown)
	assert_eq(back.rank, d.rank)
	assert_eq(back.best_shown, d.best_shown)
	assert_eq(back.best_diff, d.best_diff)
	assert_eq(back.balloon_col, d.balloon_col)
	assert_true(d.to_dict()["kind"] is String, "StringName 欄位輸出成字串")
	assert_true(d.to_dict()["result"] is String)
