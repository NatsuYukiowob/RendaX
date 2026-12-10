extends GutTest

# ImportPanel（匯入用的面板）：選箱（分頁）／進度／結果三種模式的顯示、點擊、返回鍵與版面。
# 輔助同 test_settings_panel.gd：直接叫 tap_at(基準座標)——SongSelect.feed() 也是叫它。


func _panel() -> ImportPanel:
	var p := ImportPanel.new()
	add_child_autofree(p)
	p.setup(ThemeDB.fallback_font)
	watch_signals(p)
	return p


func _tap(p: ImportPanel, key: String) -> void:
	p.tap_at(p.rect_of(key).get_center())


## n 個 {dir: D<i>, title: T<i>} 再加最後一項未分類
func _boxes(n: int) -> Array:
	var a: Array = []
	for i in n:
		a.append({"dir": "D%d" % i, "title": "T%d" % i})
	a.append({"dir": "", "title": "未分類"})
	return a


func test_boxes_mode_shows_titles_and_emits_dir() -> void:
	var p := _panel()
	p.show_view({"mode": "boxes", "boxes": _boxes(2)})
	assert_true(p.visible)
	assert_eq(p.button("box:0").text, "T0")
	assert_eq(p.button("box:2").text, "未分類")
	_tap(p, "box:2")
	assert_signal_emitted_with_parameters(p, "box_chosen", [""])
	assert_false(p.keys().has("page:+"), "18 項以內沒有翻頁")

func test_boxes_outside_tap_and_back_cancel() -> void:
	var p := _panel()
	p.show_view({"mode": "boxes", "boxes": _boxes(2)})
	p.tap_at(Vector2(10, 1000))
	assert_signal_emit_count(p, "cancel_pressed", 1)
	p.back()
	assert_signal_emit_count(p, "cancel_pressed", 2)

func test_many_boxes_page() -> void:
	var p := _panel()
	p.show_view({"mode": "boxes", "boxes": _boxes(25)})   # 26 項 → 2 頁
	assert_true(p.keys().has("box:17") and not p.keys().has("box:18"))
	_tap(p, "page:+")
	assert_eq(p.page(), 1)
	assert_true(p.keys().has("box:25"))
	_tap(p, "box:25")
	assert_signal_emitted_with_parameters(p, "box_chosen", [""])

func test_progress_cancel_and_modal() -> void:
	var p := _panel()
	p.show_view({"mode": "progress", "text": "取り込み中… 1 / 9", "cancel": true})
	assert_eq(p.button("cancel").text, "キャンセル")
	assert_eq(p.text_label().text, "取り込み中… 1 / 9")
	p.tap_at(Vector2(10, 1000))
	assert_signal_not_emitted(p, "cancel_pressed")
	_tap(p, "cancel")
	assert_signal_emit_count(p, "cancel_pressed", 1)
	p.show_view({"mode": "progress", "text": "取り込み中… 3 / 9", "cancel": false})   # 按過取消之後
	assert_false(p.keys().has("cancel"))
	p.back()
	assert_signal_emit_count(p, "cancel_pressed", 1, "沒有取消鈕時返回不動作")

func test_progress_back_with_cancel_button() -> void:
	var p := _panel()
	p.show_view({"mode": "progress", "text": "x", "cancel": true})
	p.back()
	assert_signal_emit_count(p, "cancel_pressed", 1)

func test_result_ok_and_back() -> void:
	var p := _panel()
	p.show_view({"mode": "result", "text": "12 曲を追加しました\nzip を開けませんでした"})
	assert_eq(p.button("ok").text, "OK")
	_tap(p, "ok")
	p.back()
	assert_signal_emit_count(p, "ok_pressed", 2)

func test_result_outside_tap_does_nothing() -> void:
	var p := _panel()
	p.show_view({"mode": "result", "text": "x"})
	p.tap_at(Vector2(10, 1000))
	assert_signal_not_emitted(p, "ok_pressed")
	assert_signal_not_emitted(p, "cancel_pressed")
	assert_signal_not_emitted(p, "box_chosen")

func test_hide_and_layout_inside_panel() -> void:
	var p := _panel()
	for v in [{"mode": "boxes", "boxes": _boxes(25)}, {"mode": "progress", "text": "x", "cancel": true}, {"mode": "result", "text": "x"}]:
		p.show_view(v)
		for k: String in p.keys():
			var r := p.rect_of(k)
			assert_true(Rect2(FilterPanel.RECT.position, Vector2(FilterPanel.RECT.size.x, SettingsPanel.INNER_BOTTOM)).encloses(r), k)
	p.show_view({})
	assert_false(p.visible)
	assert_eq(p.mode(), "")

func test_empty_mode_string_hides() -> void:
	var p := _panel()
	p.show_view({"mode": "result", "text": "x"})
	p.show_view({"mode": ""})
	assert_false(p.visible)
	p.tap_at(p.position + Vector2(10, 10))
	p.back()
	assert_signal_not_emitted(p, "ok_pressed")

func test_page_resets_on_reentry_but_not_on_repeat() -> void:
	var p := _panel()
	var v := {"mode": "boxes", "boxes": _boxes(25)}
	p.show_view(v)
	_tap(p, "page:+")
	assert_eq(p.page(), 1)
	var b := p.button("box:25")
	p.show_view(v)   # 同一模式重複：不改頁、不重建
	assert_eq(p.page(), 1)
	assert_same(p.button("box:25"), b)
	p.show_view({"mode": "progress", "text": "x", "cancel": false})
	p.show_view(v)
	assert_eq(p.page(), 0)
	_tap(p, "page:+")
	p.show_view({})
	p.show_view(v)
	assert_eq(p.page(), 0)

func test_page_minus() -> void:
	var p := _panel()
	p.show_view({"mode": "boxes", "boxes": _boxes(25)})
	assert_true(p.keys().has("page:-"), "超過 18 項：第 1 頁也放著 page:-")
	_tap(p, "page:-")
	assert_eq(p.page(), 0, "第 1 頁按 page:- 不動")
	_tap(p, "page:+")
	_tap(p, "page:+")
	assert_eq(p.page(), 1, "最後一頁按 page:+ 不動")
	_tap(p, "page:-")
	assert_eq(p.page(), 0)
	assert_true(p.keys().has("box:0"))
	assert_signal_not_emitted(p, "cancel_pressed")

func test_progress_text_updates_without_rebuilding() -> void:
	var p := _panel()
	p.show_view({"mode": "progress", "text": "a", "cancel": true})
	var b := p.button("cancel")
	p.show_view({"mode": "progress", "text": "b", "cancel": true})
	assert_same(p.button("cancel"), b)
	assert_eq(p.text_label().text, "b")

func test_box_tap_emits_its_dir_on_any_page() -> void:   # 不能永遠 emit ""：第 0 個與第 2 頁上的箱各自的 dir
	var p := _panel()
	p.show_view({"mode": "boxes", "boxes": _boxes(25)})
	_tap(p, "box:0")
	assert_signal_emitted_with_parameters(p, "box_chosen", ["D0"])
	_tap(p, "page:+")
	_tap(p, "box:18")
	assert_signal_emitted_with_parameters(p, "box_chosen", ["D18"])
	assert_signal_emit_count(p, "box_chosen", 2)
