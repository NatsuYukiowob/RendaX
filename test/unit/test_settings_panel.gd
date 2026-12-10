extends GutTest

# SettingsPanel（選曲的設定面板）：open 清洗後顯示、點選、延遲步進（整數、夾邊界）、OK 發 applied、面板外不套用、字與版面。
# 直接叫 tap_at(基準座標)——SongSelect.feed() 也是叫它。面板不讀寫設定檔，所以不需要 Settings.path。


func _panel() -> SettingsPanel:
	var p := SettingsPanel.new()
	add_child_autofree(p)
	p.setup(ThemeDB.fallback_font)
	watch_signals(p)
	return p


func _tap(p: SettingsPanel, key: String, times := 1) -> void:
	for i in times:
		p.tap_at(p.rect_of(key).get_center())


func test_open_shows_cleaned_values() -> void:
	var p := _panel()
	p.open({"drum_mode": "opaque", "chara": "don", "scoreboard": false, "audio_offset_ms": 12.34})
	assert_true(p.button("drum:opaque").button_pressed)
	assert_false(p.button("drum:outline").button_pressed)
	assert_true(p.button("chara:don").button_pressed)
	assert_true(p.button("board:off").button_pressed)
	assert_eq(p.offset_label().text, "+12.34 ms")

func test_open_with_garbage_shows_defaults() -> void:
	var p := _panel()
	p.open({"drum_mode": 5, "chara": null, "scoreboard": "yes", "audio_offset_ms": "abc"})
	assert_eq(p.result(), {"drum_mode": "outline", "chara": "katsu", "scoreboard": true, "audio_offset_ms": 0.0})
	assert_eq(p.offset_label().text, "0.00 ms")

func test_ok_emits_result_and_closes() -> void:
	var p := _panel()
	p.open({})
	_tap(p, "drum:translucent"); _tap(p, "chara:don"); _tap(p, "board:off"); _tap(p, "off:+1000"); _tap(p, "off:-1", 3)
	_tap(p, "ok")
	assert_signal_emitted_with_parameters(p, "applied", [{"drum_mode": "translucent", "chara": "don", "scoreboard": false, "audio_offset_ms": 9.97}])
	assert_false(p.visible)
	assert_signal_not_emitted(p, "closed")

func test_steps_do_not_drift_and_stop_at_limits() -> void:
	var p := _panel()
	p.open({})
	_tap(p, "off:+1", 100); _tap(p, "off:-1", 100)
	assert_eq(p.offset_label().text, "0.00 ms")
	_tap(p, "off:+1000", 25)
	assert_eq(p.offset_label().text, "+200.00 ms")
	_tap(p, "off:+1")
	assert_eq(p.result()["audio_offset_ms"], 200.0)
	_tap(p, "off:-1000", 50)
	assert_eq(p.offset_label().text, "-200.00 ms")

func test_outside_tap_dismisses_without_applying() -> void:
	var p := _panel()
	p.open({})
	_tap(p, "chara:don")
	p.tap_at(Vector2(10, 1000))   # 面板外
	assert_false(p.visible)
	assert_signal_emitted(p, "closed")
	assert_signal_not_emitted(p, "applied")
	p.open({})   # 再開：是傳進來的值，不是剛剛放棄的
	assert_true(p.button("chara:katsu").button_pressed)

func test_labels_and_layout() -> void:
	var p := _panel()
	p.open({})
	assert_eq(p.button("drum:outline").text, "枠")
	assert_eq(p.button("chara:katsu").text, "かっちゃん")
	assert_eq(p.button("board:off").text, "非表示")
	assert_eq(p.button("off:-1").text, "-0.01")
	assert_eq(p.button("off:+1000").text, "+10")
	for a: String in p.keys():   # 鈕都在面板裡、互不重疊
		assert_true(Rect2(Vector2.ZERO, FilterPanel.RECT.size).encloses(Rect2(p.button(a).position, p.button(a).size)), a)
		for b: String in p.keys():
			if a < b:
				assert_false(p.rect_of(a).intersects(p.rect_of(b)), "%s × %s" % [a, b])

func test_noop_taps_leave_result_unchanged() -> void:
	# 呼叫端靠比較 result() 前後決定要不要出聲
	var p := _panel()
	p.open({"audio_offset_ms": -200.0})
	var before := p.result()
	_tap(p, "off:-1000"); _tap(p, "off:-1")
	assert_eq(p.result(), before, "已在下限")
	_tap(p, "drum:outline"); _tap(p, "chara:katsu"); _tap(p, "board:on")
	assert_eq(p.result(), before, "點已選中的選項")
	p.tap_at(p.position + Vector2(2, 2))   # 面板裡的空白處
	assert_true(p.visible)
	assert_eq(p.result(), before)

func test_all_widgets_fit_inside_panel_and_sections_do_not_overlap() -> void:
	var p := _panel()
	p.open({})
	var bottom := 0.0
	for k: String in p.keys():
		bottom = maxf(bottom, p.button(k).position.y + p.button(k).size.y)
	assert_lte(bottom, FilterPanel.RECT.size.y)
	assert_lte(bottom, SettingsPanel.INNER_BOTTOM, "元件不壓到面板底框")
	var ks: Array = p.keys()
	for i in ks.size():
		for j in range(i + 1, ks.size()):
			assert_false(p.button(ks[i]).get_rect().intersects(p.button(ks[j]).get_rect()), "%s 與 %s 不重疊" % [ks[i], ks[j]])
	var lab := Rect2(p.offset_label().position, p.offset_label().size)
	assert_true(Rect2(Vector2.ZERO, FilterPanel.RECT.size).encloses(lab))
	for k: String in p.keys():
		assert_false(Rect2(p.button(k).position, p.button(k).size).intersects(lab), k)
	assert_eq(p.offset_label().text, "0.00 ms")
	p.open({"audio_offset_ms": -0.01})
	assert_eq(p.offset_label().text, "-0.01 ms")

func test_result_types_when_values_are_zero() -> void:
	var p := _panel()
	p.open({})
	assert_typeof(p.result()["audio_offset_ms"], TYPE_FLOAT)
	assert_typeof(p.result()["scoreboard"], TYPE_BOOL)

func test_closed_panel_ignores_tap_and_dismiss() -> void:
	var p := _panel()   # setup 之後還沒 open
	p.tap_at(p.rect_of("ok").get_center())
	p.tap_at(Vector2(5, 5))
	p.dismiss()
	assert_signal_not_emitted(p, "applied")
	assert_signal_not_emitted(p, "closed")
	p.open({})
	_tap(p, "ok")
	assert_signal_emit_count(p, "applied", 1)
	p.tap_at(p.rect_of("ok").get_center())   # OK 之後已關
	p.tap_at(Vector2(5, 5))
	p.dismiss()
	assert_signal_emit_count(p, "applied", 1)
	assert_signal_not_emitted(p, "closed")
	p.open({})
	p.dismiss()
	assert_signal_emit_count(p, "closed", 1)
	p.dismiss()
	p.tap_at(Vector2(5, 5))
	assert_signal_emit_count(p, "closed", 1)
	assert_signal_emit_count(p, "applied", 1)
