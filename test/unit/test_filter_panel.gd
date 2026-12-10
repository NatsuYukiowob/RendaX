extends GutTest

# FilterPanel（選曲的篩選／排序面板）：開啟時顯示目前值、點選、OK 發出完整而且等級是 int 的篩選、點面板外不套用、條件列的字。
# 這裡直接叫 tap_at(基準座標)——SongSelect.feed() 也是叫它；經過 feed() 的觸控路徑在 test_song_select.gd。


func _panel() -> FilterPanel:
	var p := FilterPanel.new()
	add_child_autofree(p)
	p.setup(ThemeDB.fallback_font)
	watch_signals(p)
	return p


func _tap(p: FilterPanel, key: String, times := 1) -> void:
	for i in times:
		p.tap_at(p.rect_of(key).get_center())


func _filter(course: String, lo: int, hi: int, played: String, text := "") -> Dictionary:
	var f := SongFilter.default_filter()
	f["course"] = course
	f["level_min"] = lo
	f["level_max"] = hi
	f["played"] = played
	f["text"] = text
	return f


func _pressed(p: FilterPanel, group: String) -> Array:
	var out := []
	for key: String in p.keys():
		if key.begins_with(group + ":") and p.button(key).button_pressed:
			out.append(key)
	return out


func test_open_shows_current_values() -> void:
	var p := _panel()
	assert_false(p.visible, "還沒開")
	p.open(_filter("hard", 3, 7, "played", "x"), "no_perfect")
	assert_true(p.visible)
	assert_eq(_pressed(p, "course"), ["course:hard"])
	assert_eq(p.value_label("lo").text, "3")
	assert_eq(p.value_label("hi").text, "7")
	assert_eq(_pressed(p, "played"), ["played:played"])
	assert_eq(_pressed(p, "sort"), ["sort:no_perfect"])
	# 預設值：すべて、1–10、すべて、名前順
	p.open(SongFilter.default_filter(), "name")
	assert_eq(_pressed(p, "course"), ["course:"])
	assert_eq(p.button("course:").text, "すべて")
	assert_eq(p.value_label("lo").text, "1")
	assert_eq(p.value_label("hi").text, "10")
	assert_eq(_pressed(p, "played"), ["played:all"])
	assert_eq(_pressed(p, "sort"), ["sort:name"])


func test_ok_emits_exact_filter() -> void:
	var p := _panel()
	p.open(SongFilter.default_filter(), "name")
	# 選 おに、下限 8、上限 10、未プレイ、フルコンボ未達成を先に → OK
	_tap(p, "course:oni")
	_tap(p, "lo:+", 7)
	_tap(p, "played:unplayed")
	_tap(p, "sort:no_fc")
	assert_eq(_pressed(p, "course"), ["course:oni"], "點了就換選取")
	assert_signal_emit_count(p, "applied", 0, "OK 之前不發")
	_tap(p, "ok")
	assert_signal_emitted_with_parameters(p, "applied", [{"course": "oni", "level_min": 8, "level_max": 10, "played": "unplayed", "text": ""}, "no_fc"])
	var f: Dictionary = get_signal_parameters(p, "applied")[0]
	assert_eq(typeof(f["level_min"]), TYPE_INT, "等級要是 int（is_default 比字典）")
	assert_eq(typeof(f["level_max"]), TYPE_INT)
	assert_eq(f.size(), SongFilter.default_filter().size(), "完整的字典（每個鍵都在）")
	assert_false(p.visible, "OK 後關閉")
	assert_signal_emit_count(p, "closed", 0, "closed 只在不套用的關閉時發")


func test_ok_keeps_text_of_opened_filter() -> void:
	var p := _panel()
	p.open(_filter("", 1, 10, "all", "abc"), "name")
	_tap(p, "ok")
	assert_signal_emitted_with_parameters(p, "applied", [_filter("", 1, 10, "all", "abc"), "name"])
	assert_true(SongFilter.is_default(get_signal_parameters(p, "applied")[0].merged({"text": ""}, true)),
		"沒改任何值就 OK：等級型別跟預設一樣（is_default 成立）")


func test_min_above_max_is_pulled_together() -> void:
	var p := _panel()
	p.open(_filter("", 3, 5, "all"), "name")
	_tap(p, "lo:+", 3)   # 下限 6 > 上限 5 → 上限拉到 6
	assert_eq(p.value_label("lo").text, "6")
	assert_eq(p.value_label("hi").text, "6")
	_tap(p, "hi:-")      # 上限 5 < 下限 6 → 下限拉到 5
	assert_eq(p.value_label("lo").text, "5")
	assert_eq(p.value_label("hi").text, "5")
	_tap(p, "hi:+", 9)   # 上限頂到 10
	assert_eq(p.value_label("hi").text, "10")
	_tap(p, "lo:-", 9)   # 下限底到 1
	assert_eq(p.value_label("lo").text, "1")
	_tap(p, "lo:+", 20)  # 下限頂到 10，上限跟著
	_tap(p, "ok")
	var f: Dictionary = get_signal_parameters(p, "applied")[0]
	assert_eq([f["level_min"], f["level_max"]], [10, 10])


func test_dismiss_does_not_apply() -> void:
	var p := _panel()
	var r := p.get_rect()
	p.open(SongFilter.default_filter(), "name")
	_tap(p, "course:oni")
	# 面板裡、不在任何按鈕上：什麼都不做
	p.tap_at(Vector2(r.position.x + 12, r.end.y - 12))
	assert_true(p.visible, "面板裡的空白處不關")
	assert_eq(_pressed(p, "course"), ["course:oni"])
	# 面板外：不套用、關閉
	p.tap_at(Vector2(r.end.x + 20, r.end.y + 20))
	assert_false(p.visible)
	assert_signal_emit_count(p, "applied", 0)
	assert_signal_emit_count(p, "closed", 1)
	# 再開：顯示傳進來的值，不是上次沒套用的選取
	p.open(SongFilter.default_filter(), "name")
	assert_eq(_pressed(p, "course"), ["course:"])
	# dismiss()（返回鍵走這個）一樣
	_tap(p, "sort:no_perfect")
	p.dismiss()
	assert_false(p.visible)
	assert_signal_emit_count(p, "applied", 0)
	assert_signal_emit_count(p, "closed", 2)
	p.dismiss()
	assert_signal_emit_count(p, "closed", 2, "已經關著就不再發")


func test_every_tappable_is_at_least_96_high() -> void:
	var p := _panel()
	p.open(SongFilter.default_filter(), "name")
	assert_eq(p.keys().size(), 6 + 4 + 3 + 3 + 1, "難易度 6、★ 4、プレイ 3、並び替え 3、OK")
	for key: String in p.keys():
		assert_gte(p.rect_of(key).size.y, 96.0, key)
		assert_true(p.get_rect().encloses(p.rect_of(key)), "按鈕在面板裡：" + key)


func test_summary_text() -> void:
	assert_eq(FilterPanel.summary(SongFilter.default_filter(), "name"), "")
	assert_eq(FilterPanel.summary(_filter("oni", 8, 10, "unplayed", "abc"), "name"), "おに ★8–10 未プレイ 「abc」")
	assert_eq(FilterPanel.summary(_filter("oni", 8, 10, "unplayed", "abc"), "no_fc"), "おに ★8–10 未プレイ フルコンボ未達成順 「abc」")
	assert_eq(FilterPanel.summary(_filter("ura", 5, 5, "played"), "no_perfect"), "おに（裏） ★5 プレイ済み 全良未達成順")
	assert_eq(FilterPanel.summary(_filter("", 1, 9, "all"), "name"), "★1–9")
	assert_eq(FilterPanel.summary(_filter("", 1, 10, "all", "  "), "name"), "", "只有空白的字不算")
