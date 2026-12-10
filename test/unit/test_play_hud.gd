extends GutTest

# 下半 HUD：只測「觸控翻成什麼意圖」，不比對像素。
# 事件帶的是螢幕座標，所以測試先把 1920 基準座標用同一個 transform 換過去
# （headless 下的 viewport 不一定是 1920×1080）。

var _got: Array = []


func before_each() -> void:
	_got.clear()


## S22+ 的視窗（左右各 210 黑邊）
const S22 := Vector2(2340, 1080)


## viewport 給了就把 HUD 放進那個大小的 SubViewport，不然用 headless 的根 viewport
func _hud(viewport := Vector2.ZERO) -> PlayHud:
	var h := PlayHud.new()
	if viewport == Vector2.ZERO:
		add_child_autofree(h)
	else:
		var sv := SubViewport.new()
		sv.size = Vector2i(viewport)
		add_child_autofree(sv)
		sv.add_child(h)
	h.setup(SkinLoader.new("/nonexistent-skin"), Layout.load_default())
	h.drum_pressed.connect(func(side: int, outer: bool) -> void: _got.append([side, outer]))
	return h


func _pad() -> Rect2:
	return Layout.load_default().rect("drum_pad")


## 鼓面圓內、而且在可見範圍裡的一點
func _on_drum(dx := 0.0) -> Vector2:
	return Vector2(_pad().get_center().x + dx, 700.0)


## 1920 基準座標 → 這個 viewport 的螢幕座標
func _screen(hud: PlayHud, pos: Vector2) -> Vector2:
	return Layout.load_default().transform_for(hud.get_viewport_rect().size) * pos


func _touch(hud: PlayHud, index: int, pos: Vector2, pressed := true) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = _screen(hud, pos)
	e.pressed = pressed
	return e


func test_two_fingers_in_one_frame_both_fire() -> void:
	# 雙手同時打：兩個 index 不同的 touch 都要發 signal，不能只認最後一根手指
	var hud := _hud()
	assert_true(hud.feed(_touch(hud, 0, _on_drum(-20.0))))
	assert_true(hud.feed(_touch(hud, 1, _on_drum(20.0))))
	assert_eq(_got.size(), 2)
	assert_eq(int(_got[0][0]), 0)
	assert_eq(int(_got[1][0]), 1)


func test_release_does_not_fire() -> void:
	var hud := _hud()
	assert_false(hud.feed(_touch(hud, 0, _on_drum(), false)))
	assert_eq(_got.size(), 0)


func test_touch_above_the_lane_is_ka() -> void:
	# 2026-11-11：點到軌道以上沒反應 → 觸控區改成整個畫面，橢圓外一律是咔
	var hud := _hud()
	assert_true(hud.feed(_touch(hud, 0, Vector2(400, 200))))
	assert_eq(_got.size(), 1)
	assert_true(bool(_got[0][1]), "軌道上方是咔")


func test_touch_outside_the_circle_is_ka() -> void:
	# 鼓面以外整片都是咔
	var hud := _hud()
	hud.feed(_touch(hud, 0, Vector2(100, 700)))
	assert_eq(_got.size(), 1)
	assert_true(bool(_got[0][1]), "圓外是咔")
	assert_eq(int(_got[0][0]), 0, "左邊的咔還是左手")


func test_disabled_drum_swallows_touches_but_keeps_the_toolbar() -> void:
	# 暫停時鼓面關掉，但工具列還要能按（不然按不到「繼續」）
	var hud := _hud()
	hud.drum_enabled = false
	assert_false(hud.feed(_touch(hud, 0, _on_drum())))
	assert_eq(_got.size(), 0)
	assert_true(hud.feed(_touch(hud, 0, _button(hud, "practice"))), "練習鈕還是要按得到")
	assert_true(hud.expanded)


func test_mouse_click_also_works() -> void:
	# 桌面上手動測試時走滑鼠
	var hud := _hud()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = _screen(hud, _on_drum())
	assert_true(hud.feed(e))
	assert_eq(_got.size(), 1)


func test_centre_touch_is_don() -> void:
	var hud := _hud()
	hud.feed(_touch(hud, 0, _on_drum()))
	assert_eq(_got.size(), 1)
	assert_false(bool(_got[0][1]), "鼓面是咚")



func _vp(hud: PlayHud) -> Vector2:
	return hud.get_viewport_rect().size


## 目前畫面上這顆按鈕的中心（1920 基準）。收起／展開會讓按鈕換位置，所以每次按之前都重新取
func _button(hud: PlayHud, action: String) -> Vector2:
	var r := hud.button_rect(action, _vp(hud))
	assert_true(r.has_area(), "%s 現在應該看得到" % action)
	return r.get_center()


func _bar(hud: PlayHud) -> Rect2:
	return hud.progress_rect(_vp(hud))


func _expand(hud: PlayHud) -> void:
	hud.feed(_touch(hud, 0, _button(hud, "practice")))
	assert_true(hud.expanded)


func test_progress_bar_seeks_on_release_not_while_dragging() -> void:
	# 拖曳中每幀都 seek 會一直重播音訊 → 放開才跳
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)  # 進度條只在練習工具展開時存在
	assert_true(hud.feed(_touch(hud, 0, _bar(hud).get_center())))
	assert_eq(got[0], -1.0, "按下時還不 seek")
	assert_true(hud.feed(_touch(hud, 0, _bar(hud).get_center(), false)))
	assert_almost_eq(got[0], 0.5, 0.01)


func test_progress_bar_is_vertical() -> void:
	# 直向：上端 0%、下端 100%（左黑邊的進度條）
	var hud := _hud(S22)
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)
	var bar := _bar(hud)
	hud.feed(_touch(hud, 0, bar.get_center()))
	hud.feed(_touch(hud, 0, Vector2(bar.get_center().x, bar.position.y + bar.size.y * 0.25), false))
	assert_almost_eq(got[0], 0.25, 0.01, "看的是 y 不是 x")


func test_progress_bar_sits_in_the_left_margin() -> void:
	# 寬 80、置中於左黑邊、上下各留 60
	var hud := _hud(S22)
	_expand(hud)
	assert_eq(_bar(hud), Rect2(-145, 60, 80, 960))


func test_progress_ratio_is_clamped_outside_the_bar() -> void:
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)
	var bar := _bar(hud)
	hud.feed(_touch(hud, 0, bar.get_center()))
	hud.feed(_touch(hud, 0, Vector2(bar.get_center().x, -500), false))
	assert_eq(got[0], 0.0, "拖出上端要夾到 0")


func test_release_outside_a_drag_does_nothing() -> void:
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)
	assert_false(hud.feed(_touch(hud, 3, _bar(hud).get_center(), false)))
	assert_eq(got[0], -1.0)


func test_drum_touch_does_not_start_a_seek() -> void:
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	hud.feed(_touch(hud, 0, _on_drum()))
	hud.feed(_touch(hud, 0, _on_drum(), false))
	assert_eq(got[0], -1.0, "打鼓不該變成 seek")


func test_collapsed_progress_bar_is_part_of_the_drum() -> void:
	# 收起時進度條不出現，原本的位置也算打擊
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)
	var where := _bar(hud).get_center()
	hud.feed(_touch(hud, 0, _button(hud, "practice")))
	assert_false(hud.expanded)
	assert_eq(_bar(hud), Rect2(), "收起時沒有進度條")
	assert_true(hud.feed(_touch(hud, 0, where)))
	assert_eq(got[0], -1.0, "收起時那裡不是進度條")
	assert_eq(_got.size(), 1, "而是鼓")


func test_toolbar_starts_collapsed() -> void:
	assert_false(_hud().expanded, "練習工具列預設收起")


func test_tapping_practice_toggles() -> void:
	var hud := _hud()
	var got := []
	hud.toolbar_action.connect(func(a: String) -> void: got.append(a))
	assert_true(hud.feed(_touch(hud, 0, _button(hud, "practice"))))
	assert_true(hud.expanded)
	hud.feed(_touch(hud, 0, _button(hud, "practice")))
	assert_false(hud.expanded)
	assert_eq(got, ["practice", "practice"])


func test_collapsed_toolbar_area_is_part_of_the_drum() -> void:
	# 收起時練習鈕那幾格不畫也不吃觸控，那裡是鼓面
	var hud := _hud()
	var got := []
	hud.toolbar_action.connect(func(a: String) -> void: got.append(a))
	_expand(hud)
	var where := _button(hud, "speed")
	hud.feed(_touch(hud, 0, _button(hud, "practice")))
	got.clear()
	assert_eq(hud.button_rect("speed", _vp(hud)), Rect2(), "收起時沒有速度鈕")
	hud.feed(_touch(hud, 0, where))
	assert_eq(got.size(), 0, "收起時不該有工具列動作")
	assert_eq(_got.size(), 1, "而是打鼓")


func test_each_button_emits_its_action() -> void:
	var hud := _hud()
	var got := []
	var want := []
	hud.toolbar_action.connect(func(a: String) -> void: got.append(a))
	_expand(hud)
	got.clear()
	for b: Dictionary in PlayHud.BUTTONS:
		if b["action"] == "practice":
			continue  # 按了會收起
		want.append(b["action"])
		assert_true(hud.feed(_touch(hud, 0, _button(hud, b["action"]))), b["action"])
	assert_eq(got, want)


func test_toolbar_tap_is_not_a_seek() -> void:
	var hud := _hud()
	var got := [-1.0]
	hud.seek_requested.connect(func(r: float) -> void: got[0] = r)
	_expand(hud)
	hud.feed(_touch(hud, 0, _button(hud, "pause")))
	hud.feed(_touch(hud, 0, _button(hud, "pause"), false))
	assert_eq(got[0], -1.0)


func test_side_buttons_in_right_margin() -> void:
	# S22+：按鈕全在右黑邊（x ≥ 1920），不佔基準畫面、彼此不重疊；點中心就發該動作
	var hud := _hud(S22)
	var got := []
	hud.toolbar_action.connect(func(a: String) -> void: got.append(a))
	_expand(hud)
	got.clear()
	var rects := []
	for b: Dictionary in PlayHud.BUTTONS:
		var r := hud.button_rect(b["action"], S22)
		assert_true(r.has_area(), b["action"])
		assert_gte(r.position.x, 1920.0, b["action"] + " 在基準畫面右邊")
		assert_lte(r.end.x, 2130.0, b["action"] + " 不超出右黑邊")
		assert_lte(r.end.y, 1080.0, b["action"] + " 不超出畫面底")
		for other: Rect2 in rects:
			assert_false(r.intersects(other), b["action"] + " 不能跟別顆重疊")
		rects.append(r)
	for b: Dictionary in PlayHud.BUTTONS:
		if b["action"] == "practice":
			continue
		assert_true(hud.feed(_touch(hud, 0, hud.button_rect(b["action"], S22).get_center())), b["action"])
		assert_eq(got.back(), b["action"])
	assert_eq(_got.size(), 0, "按按鈕不會打鼓")


func test_side_buttons_fallback_when_no_margin() -> void:
	# 16:9 沒有黑邊 → 側欄疊在基準畫面右緣內側
	var vp := Vector2(1920, 1080)
	var hud := _hud(vp)
	_expand(hud)
	for b: Dictionary in PlayHud.BUTTONS:
		var r := hud.button_rect(b["action"], vp)
		assert_true(r.has_area(), b["action"])
		assert_true(Rect2(0, 0, 1920, 1080).encloses(r), "%s 在畫面內：%s" % [b["action"], r])
	assert_true(Rect2(0, 0, 1920, 1080).encloses(_bar(hud)), "進度條也在畫面內")


func test_touch_in_margin_is_ka() -> void:
	# 黑邊上沒有按鈕的地方也是鼓面觸控區：左黑邊中段 → 左咔
	var hud := _hud(S22)
	assert_true(hud.feed(_touch(hud, 0, Vector2(-105, 540))))
	assert_eq(_got, [[0, true]])


func test_no_drum_mode_button() -> void:
	# 2026-11-14：演奏中不能切換鼓面模式（舞者依模式在開曲載或不載）→ 側欄沒有「鼓面」鈕，等設定畫面
	var hud := _hud(S22)
	for b: Dictionary in PlayHud.BUTTONS:
		assert_ne(b["action"], "drum_mode")
	assert_eq(hud.button_rect("drum_mode", S22), Rect2())
	assert_false(hud.has_signal("drum_mode_changed"), "沒有人換模式，訊號一起拿掉")
	assert_false(hud.has_method("cycle_drum_mode"))


func test_drum_mode_keys_round_trip() -> void:
	for m: int in [PlayHud.DrumMode.OUTLINE, PlayHud.DrumMode.TRANSLUCENT, PlayHud.DrumMode.OPAQUE]:
		assert_eq(PlayHud.drum_mode_from_key(PlayHud.drum_mode_key(m)), m)
	assert_eq(PlayHud.drum_mode_key(PlayHud.DrumMode.OPAQUE), "opaque")
	assert_eq(PlayHud.drum_mode_from_key("garbage"), PlayHud.DrumMode.OUTLINE, "看不懂就回預設")


func test_touch_does_not_also_emulate_a_mouse_click() -> void:
	# 開著的話一次觸控會同時送 touch 與模擬的 mouse，PlayHud 兩個都收 →
	# 每次打擊變兩下、工具列按一下 toggle 兩次（2026-11-11 實機實測，logcat 看到成對的事件）
	assert_false(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)))


func test_timecode_cells_known_values() -> void:
	var want: Array[bool] = []
	for c in "00000010011100010000":
		want.append(c == "1")
	assert_eq(PlayHud.timecode_cells(0), want, "ms+10000 的 20 位元，高位在前")
	assert_eq(PlayHud.timecode_cells(-10000).count(true), 0, "最小值全黑")
	var all := PlayHud.timecode_cells(1038575)
	assert_eq(all.size(), 20)
	assert_eq(all.count(true), 20, "最大值全白")
	assert_eq(PlayHud.timecode_cells(1038576).size(), 0, "超出上界回空陣列")
	assert_eq(PlayHud.timecode_cells(-10001).size(), 0, "超出下界回空陣列")


func test_auto_button_in_right_margin() -> void:
	var hud := _hud(S22)
	var got := []
	hud.toolbar_action.connect(func(a: String) -> void: got.append(a))
	var r := hud.button_rect("auto", S22)
	assert_true(r.has_area())
	assert_gte(r.position.x, 1920.0, "自動演奏鈕在右黑邊")
	assert_true(hud.feed(_touch(hud, 0, r.get_center())))
	assert_eq(got, ["auto"])


func test_auto_button_fits_when_toolbar_collapsed_and_expanded() -> void:
	# 側欄全展開 8 顆 × 130 ＝ 1040 ≤ 1080：auto 不能被擠出畫面
	var hud := _hud(S22)
	assert_lte(hud.button_rect("auto", S22).end.y, 1080.0)
	_expand(hud)
	assert_lte(hud.button_rect("auto", S22).end.y, 1080.0)


func test_timecode_hidden_by_default() -> void:
	var hud := _hud(S22)
	assert_eq(hud.timecode_ms, -1)
	assert_false(hud.auto_on)


func test_timecode_change_requests_redraw_without_progress() -> void:
	# 進度條沒動（set_progress 提早 return）時，時間碼與 AUTO 亮底也要自己要求重畫。
	# 觀察方式：PlayHud.redraw_requests 計數器（_request_redraw 每次 +1）
	var hud := _hud(S22)
	hud.set_progress(0.5)
	var n := hud.redraw_requests
	hud.set_progress(0.5)
	assert_eq(hud.redraw_requests, n, "進度沒變不重畫（對照組）")
	hud.timecode_ms = 1234
	assert_eq(hud.redraw_requests, n + 1, "時間碼變了要重畫")
	hud.timecode_ms = 1234
	assert_eq(hud.redraw_requests, n + 1, "值沒變不重複要求")
	hud.auto_on = true
	assert_eq(hud.redraw_requests, n + 2, "AUTO 亮底變了要重畫")


func test_timecode_layout_geometry() -> void:
	var hud := _hud(S22)
	var tc := hud.timecode_layout(6659, S22)
	assert_eq(tc["plate"], Rect2(-200, 10, 180, 100))
	var cells: Array[Rect2] = tc["cells"]
	assert_eq(cells.size(), 20)
	assert_eq(cells[0], Rect2(-190, 20, 14, 14), "第一格")
	assert_eq(cells[9], Rect2(-190 + 9 * 16, 20, 14, 14), "第一列最後一格")
	assert_eq(cells[10], Rect2(-190, 36, 14, 14), "第二列第一格")
	assert_eq(cells[19], Rect2(-190 + 9 * 16, 36, 14, 14))
	assert_eq(tc["on"], PlayHud.timecode_cells(6659), "亮暗＝timecode_cells，高位在前、列優先")
	for c in cells:
		assert_true(Rect2(-200, 10, 180, 100).encloses(c), "格子在底板內")


func test_timecode_layout_hidden_cases() -> void:
	var hud := _hud(S22)
	assert_true(hud.timecode_layout(-1, S22).is_empty(), "-1 不畫")
	assert_true(hud.timecode_layout(2000000, S22).is_empty(), "超出編碼範圍不畫")
	var wide := _hud(Vector2(1920, 1080))
	assert_true(wide.timecode_layout(6659, Vector2(1920, 1080)).is_empty(), "沒有黑邊不畫")
	assert_false(hud.timecode_layout(6659, S22).is_empty())
	var narrow := Vector2(1920 + 2 * 199, 1080)
	assert_true(hud.timecode_layout(6659, narrow).is_empty(), "左黑邊 <200 不畫")
	var edge := Vector2(1920 + 2 * 200, 1080)
	assert_false(hud.timecode_layout(6659, edge).is_empty(), "剛好 200 要畫")


func test_pad_bounce_goes_down_and_comes_back() -> void:
	# 2026-11-16：打鼓面不顯示咚咔顏色，改成鼓面上下跳一下
	var half := int(PlayHud.BOUNCE_MS * 0.5)
	assert_eq(PlayHud.bounce_offset(0), 0.0, "打到那一刻還沒動")
	# BOUNCE_MS 是調手感的數字，奇數時中點差半毫秒 → 容許 1%
	assert_almost_eq(PlayHud.bounce_offset(half), PlayHud.BOUNCE_PX, PlayHud.BOUNCE_PX * 0.01, "中途沉到最低")
	assert_almost_eq(PlayHud.bounce_offset(PlayHud.BOUNCE_MS), 0.0, 1e-6, "結束回到原位")
	assert_eq(PlayHud.bounce_offset(PlayHud.BOUNCE_MS + 1), 0.0, "過了就不動")
	assert_eq(PlayHud.bounce_offset(-5), 0.0, "時間倒退不動")
	assert_gt(PlayHud.bounce_offset(int(PlayHud.BOUNCE_MS * 0.25)), 0.0, "往下是正值")


func test_only_a_drum_hit_starts_the_bounce() -> void:
	var h := _hud()
	assert_eq(h._hit_ms, -1, "還沒打過")
	h.feed(_touch(h, 0, _button(h, "practice")))
	assert_eq(h._hit_ms, -1, "按工具列不跳")
	h.feed(_touch(h, 1, _bar(h).get_center()))
	assert_eq(h._hit_ms, -1, "按進度條不跳")
	h.feed(_touch(h, 1, _bar(h).get_center(), false))
	h.drum_enabled = false
	h.feed(_touch(h, 0, _on_drum()))
	assert_eq(h._hit_ms, -1, "鼓面停用時不跳")
	h.drum_enabled = true
	var before := Time.get_ticks_msec()
	h.feed(_touch(h, 0, _on_drum()))
	assert_between(h._hit_ms, before, Time.get_ticks_msec(), "打到鼓面記下時刻")


func test_bounce_moves_the_pad_then_puts_it_back() -> void:
	var h := _hud()
	h.feed(_touch(h, 0, _on_drum()))
	h._hit_ms = Time.get_ticks_msec() - int(PlayHud.BOUNCE_MS * 0.5)  # 當作半程前打的
	h._process(0.0)
	assert_gt(h._bounce_y, PlayHud.BOUNCE_PX * 0.5, "半程時鼓面在下面")
	h._hit_ms = Time.get_ticks_msec() - PlayHud.BOUNCE_MS - 1
	h._process(0.0)
	assert_eq(h._bounce_y, 0.0, "跳完回到原位")
	assert_eq(h._hit_ms, -1, "跳完就不再每幀重畫")
