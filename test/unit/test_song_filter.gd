extends GutTest

func _song(path: String, courses: Dictionary, search: String = "") -> Dictionary:
	var c := {}
	for k in courses:
		c[k] = {"level": courses[k], "branch": false}
	return {"path": path, "hash": "h_" + path, "search": search, "courses": c}

func _key(song: Dictionary, course: String) -> String:
	return "%s:%s" % [song["hash"], course]

func _rec(song: Dictionary, course: String, crown: String, plays: int = 1) -> Dictionary:
	return {_key(song, course): {"score": 1, "crown": crown, "plays": plays}}

func _merge(parts: Array) -> Dictionary:
	var r := {}
	for p in parts:
		r.merge(p)
	return r

func _f(over: Dictionary = {}) -> Dictionary:
	var f := SongFilter.default_filter()
	f.merge(over, true)
	return f

func test_conditions_must_hold_on_the_same_course() -> void:
	var a := _song("a", {"oni": 9, "hard": 7})
	var b := _song("b", {"oni": 9})
	var c := _song("c", {"oni": 7, "hard": 9})
	var rec := _merge([_rec(a, "hard", "clear"), _rec(b, "oni", "clear")])
	var f := {"course": "oni", "level_min": 8, "level_max": 10, "played": "unplayed", "text": ""}
	assert_true(SongFilter.matches(a, f, rec))
	assert_false(SongFilter.matches(b, f, rec))
	assert_false(SongFilter.matches(c, f, rec))
	f["course"] = ""
	assert_eq(SongFilter.matching_courses(c, f, rec), PackedStringArray(["hard"]))

func test_default_filter_matches_level_0_and_11() -> void:
	var s := _song("s", {"easy": 0, "ura": 11})
	var f := SongFilter.default_filter()
	assert_true(SongFilter.is_default(f))
	assert_eq(SongFilter.matching_courses(s, f, {}), PackedStringArray(["easy", "ura"]))
	f["level_min"] = 2
	assert_eq(SongFilter.matching_courses(s, f, {}), PackedStringArray(["ura"]))
	f["level_min"] = 1
	f["level_max"] = 9
	assert_eq(SongFilter.matching_courses(s, f, {}), PackedStringArray(["easy"]))
	assert_false(SongFilter.is_default(f))

func test_text_matches_romaji_and_japanese_case_insensitive() -> void:
	var s := _song("s", {"oni": 8}, "test song\nテスト曲")
	assert_true(SongFilter.matches(s, _f({"text": "TEST"}), {}))
	assert_true(SongFilter.matches(s, _f({"text": " テスト "}), {}))
	assert_true(SongFilter.matches(s, _f({"text": "   "}), {}))
	assert_false(SongFilter.matches(s, _f({"text": "xyz"}), {}))

func test_text_and_course_conditions_are_anded() -> void:
	var s := _song("s", {"oni": 8}, "test")
	assert_true(SongFilter.matches(s, _f({"text": "test", "course": "oni"}), {}))
	assert_false(SongFilter.matches(s, _f({"text": "test", "course": "hard"}), {}))
	assert_false(SongFilter.matches(s, _f({"text": "nope", "course": "oni"}), {}))

func test_sort_name_uses_path_not_title() -> void:
	var s: Array[Dictionary] = [
		_song("b/x.tja", {"oni": 5}, "aaa"),
		_song("a/y.tja", {"oni": 5}, "zzz"),
		_song("a/z10.tja", {"oni": 5}),
		_song("a/z9.tja", {"oni": 5}),
	]
	var ids: Array[int] = [0, 1, 2, 3]
	assert_eq(SongFilter.sort_ids(ids, s, "name", SongFilter.default_filter(), {}), [1, 3, 2, 0] as Array[int])

func test_sort_no_fc_puts_played_without_fc_first() -> void:
	var s: Array[Dictionary] = [
		_song("a", {"oni": 5}), _song("b", {"oni": 5}), _song("c", {"oni": 5}),
		_song("d", {"oni": 5}), _song("e", {"oni": 5}), _song("f", {"oni": 5}),
	]
	var rec := _merge([
		_rec(s[5], "oni", "clear"), _rec(s[4], "oni", "", 2),
		_rec(s[3], "oni", "fc"), _rec(s[2], "oni", "perfect"),
		_rec(s[1], "oni", "", 0),
	])
	var ids: Array[int] = [0, 1, 2, 3, 4, 5]
	assert_eq(SongFilter.sort_ids(ids, s, "no_fc", SongFilter.default_filter(), rec), [4, 5, 0, 1, 2, 3] as Array[int])

func test_sort_no_perfect_puts_fc_first() -> void:
	var s: Array[Dictionary] = [_song("a", {"oni": 5}), _song("b", {"oni": 5}), _song("c", {"oni": 5}), _song("d", {"oni": 5})]
	var rec := _merge([_rec(s[3], "oni", "fc"), _rec(s[2], "oni", "fc"), _rec(s[1], "oni", "perfect"), _rec(s[0], "oni", "clear")])
	var ids: Array[int] = [0, 1, 2, 3]
	assert_eq(SongFilter.sort_ids(ids, s, "no_perfect", SongFilter.default_filter(), rec), [2, 3, 0, 1] as Array[int])

func test_sort_only_looks_at_matching_courses() -> void:
	var s: Array[Dictionary] = [_song("a", {"hard": 5, "oni": 5}), _song("b", {"oni": 5})]
	var rec := _merge([_rec(s[0], "hard", "clear"), _rec(s[0], "oni", "perfect"), _rec(s[1], "oni", "clear")])
	var ids: Array[int] = [0, 1]
	assert_eq(SongFilter.sort_ids(ids, s, "no_fc", _f({"course": "oni"}), rec), [1, 0] as Array[int])
	assert_eq(SongFilter.sort_ids(ids, s, "no_fc", _f(), rec), [0, 1] as Array[int])

func test_sort_does_not_mutate_input_and_unknown_mode_is_name() -> void:
	var s: Array[Dictionary] = [_song("b", {"oni": 5}), _song("a", {"oni": 5})]
	var ids: Array[int] = [0, 1]
	assert_eq(SongFilter.sort_ids(ids, s, "bogus", SongFilter.default_filter(), {}), [1, 0] as Array[int])
	assert_eq(ids, [0, 1] as Array[int])

func test_focus_course() -> void:
	var s := _song("s", {"easy": 1, "hard": 5, "oni": 8})
	assert_eq(SongFilter.focus_course(s, _f({"course": "hard"})), "hard")
	assert_eq(SongFilter.focus_course(s, _f({"course": "ura"})), "oni")
	assert_eq(SongFilter.focus_course(s, _f()), "oni")
	s["courses"]["ura"] = {"level": 10, "branch": false}
	assert_eq(SongFilter.focus_course(s, _f()), "ura")
	assert_eq(SongFilter.focus_course(_song("e", {"easy": 1}), _f({"course": "oni"})), "easy")

func test_from_settings_garbage() -> void:
	var d := SongFilter.default_filter()
	assert_eq(SongFilter.from_settings(null), d)
	assert_eq(SongFilter.from_settings("x"), d)
	assert_eq(SongFilter.from_settings([1]), d)
	assert_eq(SongFilter.from_settings({"course": 3, "level_min": "a", "played": "maybe", "text": "abc"}), d)
	assert_eq(SongFilter.from_settings({"course": "nope", "level_min": 8.5, "level_max": INF}), d)
	assert_eq(SongFilter.from_settings({"level_min": 9, "level_max": 3}), d)

func test_from_settings_accepts_json_floats() -> void:
	var f := SongFilter.from_settings({"course": "oni", "level_min": 8.0, "level_max": 10.0, "played": "played", "text": "zzz"})
	assert_eq(f, {"course": "oni", "level_min": 8, "level_max": 10, "played": "played", "text": ""})
	assert_eq(typeof(f["level_min"]), TYPE_INT)
	assert_eq(typeof(f["level_max"]), TYPE_INT)

func test_unreadable_song_never_matches_a_record() -> void:
	# 讀不到的歌 hash 是 ""：成績鍵跟 ChartKey.of_hash 一樣是空字串，不可湊成「:oni」去撞別的紀錄
	var s := _song("x", {"oni": 9})
	s["hash"] = ""
	var rec := {":oni": {"score": 1, "crown": "fc", "plays": 3}}
	assert_true(SongFilter.matches(s, _f({"played": "unplayed"}), rec), "沒有紀錄＝未プレイ")
	assert_false(SongFilter.matches(s, _f({"played": "played"}), rec))
	assert_eq(SongFilter._key(s, "oni"), ChartKey.of_hash("", "oni"))
