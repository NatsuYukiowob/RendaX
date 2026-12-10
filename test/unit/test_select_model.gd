extends GutTest

# 選曲狀態機（純邏輯）。假曲庫直接填 boxes／songs；設定檔一律指向暫存檔。

const SONG_KEY := "select_song"
const COURSE_KEY := "select_course"

var _path := ""
var lib: SongLibrary
var settings: Settings
var m: SelectModel


func before_each() -> void:
	_path = OS.get_user_data_dir().path_join("test_select_model_%d.json" % Time.get_ticks_usec())
	Settings.path = _path
	settings = Settings.load_default()
	lib = _fake_lib()
	m = SelectModel.new()


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


func _song(path: String, box: int, courses: Dictionary, search := "", audio := true) -> Dictionary:
	var cs := {}
	for c: String in courses:
		cs[c] = {"level": courses[c], "branch": false}
	return {"path": path, "hash": "h_" + path, "title": path, "subtitle": "", "search": search,
		"wave": "x.ogg", "has_audio": audio, "demostart": 0.0, "courses": cs, "box": box}


# 箱 A(0,1)、B(2,3)、C(4,5)、D(空)。song 4 沒音檔、song 5 只有 ura
func _fake_lib() -> SongLibrary:
	var l := SongLibrary.new()
	l.songs = [
		_song("A/a1.tja", 0, {"easy": 2, "normal": 4, "hard": 6, "oni": 8}, "alpha"),
		_song("A/a2.tja", 0, {"oni": 9, "ura": 10}, "kappa star"),
		_song("B/b1.tja", 1, {"easy": 3, "oni": 5}, "kappa night"),
		_song("B/b2.tja", 1, {"hard": 7, "oni": 10, "ura": 10}, "beta"),
		_song("C/c1.tja", 2, {"normal": 1}, "gamma", false),
		_song("C/c2.tja", 2, {"ura": 9}, "delta"),
	]
	var layout := [[0, 1], [2, 3], [4, 5], []]
	for i in layout.size():
		var ids: Array[int] = []
		ids.assign(layout[i])
		l.boxes.append({"dir": "d%d" % i, "title": "box%d" % i, "genre": "", "bar": 0,
			"explain": PackedStringArray(), "songs": ids})
	for i in l.songs.size():
		l._index[l.songs[i]["path"]] = i
	return l


func _setup(records := {}) -> void:
	m.setup(lib, records, settings)


func _rec(song_id: int, c: String, plays: int, crown := "") -> Dictionary:
	return {SongLibrary.chart_key(lib.songs[song_id], c): {"plays": plays, "crown": crown}}


func test_setup_returns_to_last_song() -> void:
	settings.set_value(SONG_KEY, "B/b2.tja")
	_setup()
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, 1)
	assert_eq(m.song, lib.find("B/b2.tja"))


func test_setup_without_memory_starts_at_genres() -> void:
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.song, -1)


func test_setup_survives_wrong_types_in_settings() -> void:
	settings.set_value(SONG_KEY, 12.0)
	settings.set_value("select_filter", "oops")
	settings.set_value("select_sort", 3.0)
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.filter, SongFilter.default_filter())
	assert_eq(m.sort, "name")


func test_unknown_sort_falls_back_to_name() -> void:
	settings.set_value("select_sort", "bogus")
	_setup()
	assert_eq(m.sort, "name")
	settings.set_value("select_sort", "no_fc")
	m = SelectModel.new()
	_setup()
	assert_eq(m.sort, "no_fc")


func test_last_song_missing_falls_to_first_of_box_then_genres() -> void:
	# 檔案不在曲庫 → 沒有箱可回 → GENRES
	settings.set_value(SONG_KEY, "Z/none.tja")
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	# 歌在、箱裡沒有任何符合的歌 → GENRES
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	settings.set_value("select_filter", f)
	settings.set_value(SONG_KEY, "C/c1.tja")
	m = SelectModel.new()
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.song, -1)


func _name_boxes() -> void:
	# 假曲庫的箱資料夾改成跟歌的路徑一致（A／B／C／D）
	for i in lib.boxes.size():
		lib.boxes[i]["dir"] = ["A", "B", "C", "D"][i]


func test_last_song_gone_but_box_remains_lands_on_first_of_box() -> void:
	# 上次那首不在了、它的箱還在 → 那個箱符合條件、排好序的第一首
	_name_boxes()
	settings.set_value(SONG_KEY, "B/gone.tja")
	_setup()
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, 1)
	assert_eq(m.song, lib.find("B/b1.tja"))
	# 條件濾掉 b1（oni 5）→ 第一首是 b2
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 9
	settings.set_value("select_filter", f)
	m = SelectModel.new()
	_setup()
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, 1)
	assert_eq(m.song, lib.find("B/b2.tja"))


func test_last_song_gone_matches_box_by_folder_not_prefix_text() -> void:
	# 「Bx/」不屬於箱「B」；也沒有未分類箱 → 曲種層
	_name_boxes()
	settings.set_value(SONG_KEY, "Bx/gone.tja")
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.song, -1)


func test_last_song_gone_falls_into_unsorted_box() -> void:
	# 未分類箱（dir ""）接住所有不屬於任何曲種資料夾的路徑
	_name_boxes()
	lib.boxes[3]["dir"] = ""
	var ids: Array[int] = [4]
	lib.boxes[3]["songs"] = ids
	settings.set_value(SONG_KEY, "loose/gone.tja")
	_setup()
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, 3)
	assert_eq(m.song, 4)


func test_no_memory_with_unsorted_box_starts_at_genres() -> void:
	# 沒有記憶（空字串）不是「不見的歌」：不可被未分類箱（dir ""）接走
	_name_boxes()
	lib.boxes[3]["dir"] = ""
	var ids: Array[int] = [4]
	lib.boxes[3]["songs"] = ids
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.box, -1)
	assert_eq(m.song, -1)


func test_last_song_gone_and_box_has_no_match_stays_on_genres() -> void:
	_name_boxes()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	settings.set_value("select_filter", f)
	settings.set_value(SONG_KEY, "C/gone.tja")   # 箱 C 沒有 oni
	_setup()
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(m.box, 2, "游標停在那個箱")
	assert_eq(m.song, -1)


func test_last_song_filtered_out_falls_to_first_match() -> void:
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 9
	settings.set_value("select_filter", f)
	settings.set_value(SONG_KEY, "B/b1.tja")   # oni 5 被濾掉；箱 B 還有 b2（oni 10）
	_setup()
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, 1)
	assert_eq(m.song, lib.find("B/b2.tja"))


func test_box_count_follows_filter() -> void:
	_setup()
	assert_eq(m.box_count(0), 2)
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 8
	f["level_max"] = 10
	m.set_filter(f)
	assert_eq([m.box_count(0), m.box_count(1), m.box_count(2), m.box_count(3)], [2, 1, 0, 0])


func test_box_ids_lists_every_box_even_empty() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	m.set_filter(f)
	assert_eq(m.box_ids(), [0, 1, 2, 3] as Array[int])


func test_empty_box_cannot_be_opened() -> void:
	_setup()
	assert_false(m.open_box(3))
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	m.set_filter(f)
	assert_false(m.open_box(2))
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_false(m.open_box(99))
	assert_true(m.open_box(1))
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 2)


func test_song_without_audio_cannot_be_opened() -> void:
	_setup()
	assert_true(m.open_box(2))
	assert_false(m.open_song(4))
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_true(m.open_song(5))


func test_can_open_song_matches_open_song() -> void:
	_setup()
	assert_false(m.can_open_song(0), "曲種層：不能開")
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	m.open_box(2)
	var before := [m.layer, m.box, m.song, m.course]
	assert_false(m.can_open_song(4), "沒音檔")
	assert_false(m.can_open_song(0), "不在清單（別的箱）")
	assert_false(m.can_open_song(99), "越界")
	assert_true(m.can_open_song(5), "有音檔")
	assert_eq([m.layer, m.box, m.song, m.course], before, "can_open_song 不改狀態")
	assert_false(m.open_song(4))
	assert_false(m.open_song(0))
	assert_true(m.open_song(5), "與 open_song 一致")
	assert_eq(m.layer, SelectModel.Layer.COURSES)


func test_open_song_outside_current_list_is_refused() -> void:
	_setup()
	m.open_box(0)
	assert_false(m.open_song(2))   # 在別的箱
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 0)


func test_search_box_appears_first_and_is_entered() -> void:
	_setup()
	m.set_text("kappa")
	assert_eq(m.box_ids()[0], SelectModel.SEARCH_BOX)
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song_ids(), [1, 2] as Array[int])
	assert_eq(m.box_count(SelectModel.SEARCH_BOX), 2)
	assert_eq(m.box_count(0), 1)


func test_search_with_no_hits_still_enters_empty_search_box() -> void:
	_setup()
	m.set_text("zzzz")
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song, -1)
	assert_eq(m.song_ids().size(), 0)
	assert_false(m.open_box(SelectModel.SEARCH_BOX))


func test_search_box_respects_difficulty_conditions() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 8
	m.set_filter(f)
	m.set_text("kappa")
	assert_eq(m.song_ids(), [1] as Array[int])   # b1 的 oni 只有 5 星


func test_search_box_absent_without_text() -> void:
	_setup()
	assert_false(m.box_ids().has(SelectModel.SEARCH_BOX))
	assert_false(m.open_box(SelectModel.SEARCH_BOX))


func test_clearing_text_inside_search_box_returns_to_genres() -> void:
	_setup()
	m.set_text("kappa")
	m.set_text("")
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_false(m.box_ids().has(SelectModel.SEARCH_BOX))
	assert_eq(m.song, -1)


func test_set_text_from_a_box_keeps_song_if_it_matches() -> void:
	_setup()
	m.open_box(1)
	m.open_song(2)
	m.back()
	m.set_text("kappa")
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song, 2)
	m.set_text("beta")
	assert_eq(m.song, 3)


func test_cursor_default_priority() -> void:
	_setup()
	var id := 0   # a1：easy..oni
	# 沒有任何線索 → 最高難度
	m.open_box(0)
	m.open_song(id)
	assert_eq(m.course, "oni")
	m.close_song()
	# 設定檔記的難度（歌有）
	settings.set_value(COURSE_KEY, "normal")
	m.open_song(id)
	assert_eq(m.course, "normal")
	m.close_song()
	# 設定檔記的難度歌沒有 → 最高
	settings.set_value(COURSE_KEY, "ura")
	m.open_song(id)
	assert_eq(m.course, "oni")
	m.close_song()
	# 篩選指定的難度優先於設定檔
	var f := SongFilter.default_filter()
	f["course"] = "hard"
	m.set_filter(f)
	settings.set_value(COURSE_KEY, "normal")
	m.open_song(id)
	assert_eq(m.course, "hard")


func test_cursor_on_ura_shows_ura() -> void:
	_setup()
	settings.set_value(COURSE_KEY, "ura")
	m.open_box(1)
	m.open_song(3)
	assert_eq(m.course, "ura")
	assert_eq(m.cards()[1], "ura")


func test_cards_only_list_courses_the_song_has() -> void:
	_setup()
	m.open_box(1)
	m.open_song(2)   # easy、oni
	assert_eq(m.cards(), PackedStringArray(["easy", "oni"]))
	m.close_song()
	m.open_song(3)   # hard、oni+ura：最高難度是 ura，第四格顯示 ura
	assert_eq(m.cards(), PackedStringArray(["hard", "ura"]))


func test_tap_course_is_two_step_and_saves_on_start() -> void:
	_setup()
	m.open_box(0)
	m.open_song(0)
	assert_eq(m.course, "oni")
	assert_false(m.tap_course("hard"))
	assert_eq(m.course, "hard")
	assert_eq(settings.get_value(SONG_KEY, ""), "")
	assert_true(m.tap_course("hard"))
	assert_eq(settings.get_value(SONG_KEY, ""), "A/a1.tja")
	assert_eq(settings.get_value(COURSE_KEY, ""), "hard")
	assert_eq(Settings.load_default().get_value(COURSE_KEY, ""), "hard")


func test_tap_course_start_writes_settings_once() -> void:
	# 開始時歌與難度一起寫、只寫一次檔
	_setup()
	m.open_box(0)
	m.open_song(0)
	var n := settings.writes
	assert_true(m.tap_course("oni"))
	assert_eq(settings.writes - n, 1)
	var again := Settings.load_default()
	assert_eq(again.get_value(SONG_KEY, ""), "A/a1.tja")
	assert_eq(again.get_value(COURSE_KEY, ""), "oni")


func test_tap_course_the_song_lacks_changes_nothing() -> void:
	_setup()
	m.open_box(1)
	m.open_song(2)   # easy、oni
	assert_false(m.tap_course("hard"))
	assert_eq(m.course, "oni")
	assert_false(m.tap_course("hard"))   # 連點也不能開打
	assert_eq(settings.get_value(SONG_KEY, ""), "")
	assert_eq(m.layer, SelectModel.Layer.COURSES)


func test_tap_course_outside_courses_layer_is_refused() -> void:
	_setup()
	m.open_box(0)
	assert_false(m.tap_course("oni"))
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.course, "")
	assert_eq(settings.get_value(SONG_KEY, ""), "")


func test_flip_swaps_fourth_card() -> void:
	_setup()
	m.open_box(1)
	m.open_song(3)   # oni + ura；游標預設在最高的 ura
	assert_true(m.can_flip())
	assert_eq(m.cards()[1], "ura")
	assert_eq(m.course, "ura")
	m.flip()
	assert_eq(m.cards()[1], "oni")
	assert_eq(m.course, "oni")   # 游標原本在第四格，跟著走
	m.flip()
	assert_eq(m.cards()[1], "ura")
	assert_eq(m.course, "ura")


func test_flip_leaves_cursor_on_other_cards() -> void:
	_setup()
	m.open_box(1)
	m.open_song(3)
	m.tap_course("hard")
	m.flip()
	assert_eq(m.course, "hard")
	assert_eq(m.cards()[1], "oni")
	assert_false(m.tap_course("ura"))   # 第四格目前是 oni：點 ura 也能移過去並換顯示
	assert_eq(m.course, "ura")
	assert_eq(m.cards()[1], "ura")


func test_flip_does_nothing_without_both() -> void:
	_setup()
	m.open_box(0)
	m.open_song(0)   # 只有 oni
	assert_false(m.can_flip())
	m.flip()
	assert_eq(m.cards()[3], "oni")
	assert_eq(m.course, "oni")


func test_only_ura_shows_ura() -> void:
	_setup()
	m.open_box(2)
	m.open_song(5)
	assert_eq(m.cards(), PackedStringArray(["ura"]))
	assert_false(m.can_flip())
	assert_eq(m.course, "ura")


func test_back_chain() -> void:
	_setup()
	m.open_box(0)
	m.open_song(0)
	assert_eq(m.layer, SelectModel.Layer.COURSES)
	assert_true(m.back())
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 0)
	assert_true(m.back())
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_false(m.back())
	assert_eq(m.layer, SelectModel.Layer.GENRES)


func test_filter_and_sort_are_saved_but_text_is_not() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 8
	m.set_filter(f)
	m.set_sort("no_fc")
	m.set_text("kappa")
	var again := Settings.load_default()
	assert_false(again.get_value("select_filter", {}).has("text"))
	var m2 := SelectModel.new()
	m2.setup(lib, {}, again)
	assert_eq(m2.filter["course"], "oni")
	assert_eq(m2.filter["level_min"], 8)
	assert_true(m2.filter["level_min"] is int)
	assert_eq(m2.filter["text"], "")
	assert_eq(m2.sort, "no_fc")
	assert_eq(m2.layer, SelectModel.Layer.GENRES)


func test_set_sort_rejects_unknown_mode() -> void:
	_setup()
	m.set_sort("no_fc")
	m.set_sort("bogus")
	assert_eq(m.sort, "name")


func test_changing_filter_in_songs_keeps_song_or_falls_back() -> void:
	_setup()
	m.open_box(1)
	m.open_song(3)
	m.back()
	assert_eq(m.song, 3)
	var f := SongFilter.default_filter()
	f["level_min"] = 6   # b1：easy3、oni5 → 掉；b2 留
	m.set_filter(f)
	assert_eq(m.song, 3)
	f["course"] = "easy"
	f["level_min"] = 1
	m.set_filter(f)   # 只剩 b1 → 退到第一首
	assert_eq(m.song, 2)
	f["course"] = "ura"
	m.set_filter(f)   # 箱 B 只有 b2 有 ura
	assert_eq(m.song, 3)
	f["level_min"] = 10
	f["level_max"] = 10
	f["course"] = "easy"
	m.set_filter(f)   # 清單空
	assert_eq(m.song, -1)
	assert_eq(m.song_ids().size(), 0)
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	m.clear_conditions()
	assert_eq(m.song, 2)


func test_set_sort_in_songs_keeps_song() -> void:
	_setup(_rec(3, "oni", 1, "fc"))
	m.open_box(1)
	m.open_song(2)   # b1：排序後會落到第二位
	m.back()
	assert_eq(m.song, 2)
	m.set_sort("no_perfect")   # b2 有 fc → 排前面
	assert_eq(m.song_ids(), [3, 2] as Array[int])
	assert_eq(m.song, 2, "排序後仍停在原本那首，不是第一首")


func test_sort_orders_song_ids() -> void:
	var recs := _rec(1, "oni", 1, "clear")
	_setup(recs)
	m.open_box(0)
	assert_eq(m.song_ids(), [0, 1] as Array[int])
	m.set_sort("no_fc")   # a2 玩過沒 FC → 前
	assert_eq(m.song_ids(), [1, 0] as Array[int])


func test_clear_conditions_resets_filter_and_text() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	m.set_filter(f)
	m.set_text("kappa")
	m.clear_conditions()
	assert_eq(m.filter, SongFilter.default_filter())
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	assert_eq(Settings.load_default().get_value("select_filter", {}), {"course": "", "level_min": 1.0, "level_max": 10.0, "played": "all"})


func test_refresh_records_updates_what_record_of_returns() -> void:
	_setup()
	m.open_box(0)
	m.open_song(0)
	assert_eq(m.record_of(0, "oni"), {})
	m.refresh_records(_rec(0, "oni", 3, "fc"))
	assert_eq(m.record_of(0, "oni")["plays"], 3)
	assert_eq(m.record_of(0, "hard"), {})
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 0)


func test_refresh_records_falls_back_when_song_filtered_out() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["played"] = "unplayed"
	m.set_filter(f)
	m.open_box(0)
	m.open_song(0)
	# 打了 a1 全部難度之後它不再是「沒玩過」
	var recs := {}
	for c in ["easy", "normal", "hard", "oni"]:
		recs.merge(_rec(0, c, 1))
	m.refresh_records(recs)
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 1)


func test_bar_course_follows_filter() -> void:
	_setup()
	assert_eq(m.bar_course(0), "oni")
	var f := SongFilter.default_filter()
	f["course"] = "easy"
	m.set_filter(f)
	assert_eq(m.bar_course(0), "easy")
	assert_eq(m.bar_course(1), "ura")   # 沒有 easy → 最高


func test_set_text_after_backing_out_of_search_reenters_search_box() -> void:
	_setup()
	m.set_text("kappa")
	assert_true(m.back())
	assert_eq(m.layer, SelectModel.Layer.GENRES)
	m.set_text("beta")
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song_ids(), [3] as Array[int])
	assert_eq(m.song, 3)


func test_set_text_from_genres_with_text_already_set_enters_search_box() -> void:
	_setup()
	m.set_text("kappa")
	m.back()
	m.set_text("kappa")
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song, 1)


func test_set_text_from_courses_closes_panel() -> void:
	_setup()
	m.open_box(1)
	m.open_song(2)
	assert_eq(m.layer, SelectModel.Layer.COURSES)
	m.set_text("kappa")
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.box, SelectModel.SEARCH_BOX)
	assert_eq(m.song, 2)
	m.open_song(2)
	m.set_text("alpha")   # 面板開著、搜尋箱裡再改字
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_eq(m.song, 0)


func test_song_ids_is_cached_until_something_changes() -> void:
	_setup()
	m.open_box(0)
	var a := m.song_ids()
	var n := m.recompute_count
	assert_true(is_same(a, m.song_ids()), "沒變動時回同一個陣列")
	for b in m.box_ids():
		m.box_count(b)
	var n2 := m.recompute_count
	for i in 5:
		m.song_ids()
		for b in m.box_ids():
			m.box_count(b)
	assert_eq(m.recompute_count, n2, "沒變動時不重算")
	assert_gt(n2, n)


func test_cache_invalidated_by_refresh_records() -> void:
	_setup()
	var f := SongFilter.default_filter()
	f["played"] = "played"
	m.set_filter(f)
	assert_eq(m.box_count(0), 0)
	assert_eq(m.box_count(1), 0)
	m.refresh_records(_rec(1, "oni", 2))
	assert_eq(m.box_count(0), 1)
	assert_eq(m.box_count(1), 0)
	m.set_text("kappa")
	assert_eq(m.song_ids(), [1] as Array[int])
	m.refresh_records({})
	assert_eq(m.song_ids().size(), 0)


func test_cache_invalidated_by_filter_sort_text() -> void:
	_setup(_rec(1, "oni", 1, "clear"))
	m.open_box(0)
	assert_eq(m.song_ids(), [0, 1] as Array[int])
	assert_eq(m.box_count(0), 2)
	var f := SongFilter.default_filter()
	f["course"] = "ura"
	m.set_filter(f)
	assert_eq(m.song_ids(), [1] as Array[int])
	assert_eq(m.box_count(0), 1)
	m.clear_conditions()
	assert_eq(m.song_ids(), [0, 1] as Array[int])
	m.set_sort("no_fc")
	assert_eq(m.song_ids(), [1, 0] as Array[int])
	m.set_text("alpha")
	assert_eq(m.box_count(SelectModel.SEARCH_BOX), 1)
	assert_eq(m.box_count(0), 1)
	m.set_text("")
	assert_eq(m.box_count(0), 2)


func test_score_stats_computed_on_setup_and_refresh_only() -> void:
	var recs := {"k1:oni": {"score": 980000, "kiwami": 1000000, "crown": "fc"}}
	m.setup(lib, recs, settings)
	assert_eq(m.score_stats(), ScoreStore.course_stats(recs))
	assert_eq(m.score_stats()["rank"][5], 1)
	recs["k2:ura"] = {"score": 980000, "kiwami": 1000000, "crown": "fc"}   # 改了傳進去的字典、沒呼叫 refresh_records
	assert_eq(m.score_stats()["rank"][5], 1, "不重算")
	var fresh := {"k1:oni": {"score": 980000, "kiwami": 1000000, "crown": "fc"}, "k2:ura": {"score": 980000, "kiwami": 1000000, "crown": "fc"}}
	m.refresh_records(fresh)
	assert_eq(m.score_stats(), ScoreStore.course_stats(fresh))
	assert_eq(m.score_stats()["rank"][5], 2)


## 先問 can_open_box（不可改狀態），再真的 open_box：兩個回傳一致、而且是 want（open_box 共用 can_open_box 的條件，只比一致守不住條件本身）。
## 每次從曲種層、游標停在箱 0 開始
func _assert_can_open_matches(box_id: int, want: bool, what: String) -> void:
	m.close_box()
	m.box = 0
	var before := [m.layer, m.box, m.song]
	var can := m.can_open_box(box_id)
	assert_eq([m.layer, m.box, m.song], before, "%s：can_open_box 不改 layer／box／song" % what)
	assert_eq(can, want, what)
	assert_eq(m.open_box(box_id), can, "%s：與 open_box 一致" % what)


func test_can_open_box_matches_open_box() -> void:
	_setup()
	_assert_can_open_matches(1, true, "普通箱")
	assert_true(m.can_open_box(0) and m.layer == SelectModel.Layer.SONGS and m.box == 1, "曲名層問別的箱也不改狀態")
	_assert_can_open_matches(3, false, "本來就空的箱")
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	m.set_filter(f)
	_assert_can_open_matches(2, false, "篩選後 0 首的箱")
	_assert_can_open_matches(SelectModel.SEARCH_BOX, false, "沒有搜尋字的搜尋箱")
	m.set_text("kappa")
	_assert_can_open_matches(SelectModel.SEARCH_BOX, true, "有搜尋字的搜尋箱")
	m.set_text("zzzz")
	_assert_can_open_matches(SelectModel.SEARCH_BOX, false, "搜尋 0 筆")
	_assert_can_open_matches(99, false, "越界")
	_assert_can_open_matches(-5, false, "負的")
