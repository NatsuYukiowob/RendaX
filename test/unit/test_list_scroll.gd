extends GutTest

const DT := 1.0 / 120.0

func _run_until_settled(s: ListScroll, max_frames: int = 1200) -> int:
	var n := 0
	while not s.settled() and n < max_frames:
		s.advance(DT)
		n += 1
	return n

func test_drag_one_pitch_moves_one_bar() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(500.0); s.drag(500.0 - ListScroll.PITCH)
	assert_almost_eq(s.pos, 6.0, 0.01)

func test_clamped_at_both_ends() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(2000.0); s.drag(0.0)
	assert_eq(s.pos, 9.0)
	s.drag(5000.0)
	assert_eq(s.pos, 0.0)
	s.drag(-9000.0)
	assert_eq(s.pos, 9.0)
	assert_eq(s.center(), 9)

func test_small_move_is_a_tap_large_is_not() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(300.0); s.drag(290.0)
	assert_true(s.release(), "moved 10 is a tap")
	var t := ListScroll.new(); t.reset(10, 5)
	t.press(300.0); t.drag(260.0)
	assert_false(t.release(), "moved 40 is not a tap")
	var u := ListScroll.new(); u.reset(10, 5)
	u.press(300.0); u.drag(200.0); u.drag(295.0)
	assert_false(u.release(), "moved far then came back is still a drag")

func test_fling_settles_on_an_integer_in_range() -> void:
	var s := ListScroll.new(); s.reset(10, 2)
	var y := 800.0
	s.press(y)
	for i in 3:
		y -= 30.0
		s.drag(y)
	s.release()
	assert_false(s.settled(), "inertia still running right after a fling")
	_run_until_settled(s)
	assert_true(s.settled())
	assert_eq(s.pos, roundf(s.pos))
	assert_true(s.pos >= 0.0 and s.pos <= 9.0)
	assert_gt(s.pos, 2.0, "fling moved the list forward")

func test_fling_crosses_many_bars_in_a_long_list() -> void:
	var s := ListScroll.new(); s.reset(600, 0)
	var y := 1500.0
	s.press(y)
	for i in 4:
		y -= 60.0
		s.drag(y)
		s.advance(DT)
	s.release()
	var frames := _run_until_settled(s)
	assert_true(s.settled())
	assert_lt(frames, 1200)
	assert_gt(s.pos, 10.0)
	assert_eq(s.pos, roundf(s.pos))

func test_stepped_once_per_index_change() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	var got: Array = []
	s.stepped.connect(func(i: int) -> void: got.append(i))
	s.press(900.0); s.drag(900.0 - 2.2 * ListScroll.PITCH)
	assert_eq(got, [6, 7])

func test_reset_does_not_emit_stepped() -> void:
	var s := ListScroll.new()
	var got: Array = []
	s.stepped.connect(func(i: int) -> void: got.append(i))
	s.reset(10, 5)
	s.reset(4, 3)
	assert_eq(got, [])

func test_stepped_going_back_down() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	var got: Array = []
	s.stepped.connect(func(i: int) -> void: got.append(i))
	s.press(100.0); s.drag(100.0 + 2.0 * ListScroll.PITCH)
	assert_eq(got, [4, 3])

func test_scroll_to_reaches_target() -> void:
	var s := ListScroll.new(); s.reset(600, 0)
	var got: Array = []
	s.stepped.connect(func(i: int) -> void: got.append(i))
	s.scroll_to(300)
	assert_false(s.settled())
	_run_until_settled(s)
	assert_true(s.settled())
	assert_eq(s.pos, 300.0)
	assert_eq(s.center(), 300)
	assert_eq(got.size(), 300)

func test_scroll_to_out_of_range_is_clamped() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.scroll_to(99)
	_run_until_settled(s)
	assert_eq(s.pos, 9.0)

func test_empty_list_is_safe() -> void:
	var s := ListScroll.new(); s.reset(0, 0)
	s.press(100.0); s.drag(0.0); s.advance(DT)
	s.release()
	s.scroll_to(3)
	s.advance(DT)
	assert_eq(s.center(), -1)
	assert_true(s.settled())
	assert_eq(s.pos, 0.0)

func test_huge_delta_stays_in_range() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(900.0); s.drag(700.0); s.advance(DT); s.drag(500.0); s.advance(DT)
	s.release()
	s.advance(5.0)
	assert_true(s.pos >= 0.0 and s.pos <= 9.0)
	s.scroll_to(0)
	s.advance(5.0)
	assert_true(s.pos >= 0.0 and s.pos <= 9.0)

func test_holding_still_before_release_does_not_fling() -> void:
	var s := ListScroll.new(); s.reset(10, 2)
	s.press(800.0); s.drag(600.0); s.advance(DT)
	for i in 30:
		s.advance(DT)
	s.release()
	_run_until_settled(s)
	assert_eq(s.pos, roundf(s.pos))
	assert_lt(absf(s.pos - 3.5), 1.01, "stays near where it was let go")

func test_press_stops_a_running_scroll() -> void:
	var s := ListScroll.new(); s.reset(600, 0)
	s.scroll_to(300)
	for i in 10:
		s.advance(DT)
	var p := s.pos
	s.press(500.0)
	s.advance(DT)
	assert_almost_eq(s.pos, p, 0.0001)
	assert_false(s.settled())

func test_fast_drags_with_no_advance_before_release_still_fling() -> void:
	var s := ListScroll.new(); s.reset(600, 0)
	var y := 1500.0
	s.press(y)
	for i in 3:
		y -= 60.0
		s.drag(y)
	assert_false(s.release(), "not a tap")
	var landed := s.pos
	assert_false(s.settled())
	var start_pos := s.pos
	_run_until_settled(s)
	assert_true(s.settled())
	assert_eq(s.pos, roundf(s.pos))
	assert_gt(s.pos, roundf(start_pos) + 0.5, "coasted past the nearest integer")

func test_tap_jitter_does_not_coast() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(500.0); s.drag(480.0); s.advance(DT)
	assert_true(s.release(), "20 px is a tap")
	_run_until_settled(s)
	assert_true(s.settled())
	assert_eq(s.pos, 5.0)
	assert_eq(s.center(), 5)

func test_tap_jitter_without_advance_does_not_coast() -> void:
	var s := ListScroll.new(); s.reset(10, 5)
	s.press(500.0); s.drag(480.0)
	assert_true(s.release())
	_run_until_settled(s)
	assert_eq(s.pos, 5.0)

func test_moving_only_while_coasting_or_far_from_snap_target() -> void:
	var s := ListScroll.new(); s.reset(40, 5)
	assert_false(s.moving(), "停著")
	s.press(800.0)
	assert_false(s.moving(), "拖曳中不算在動（手指按著）")
	for i in 4:
		s.drag(800.0 - 60.0 * (i + 1))
		s.advance(DT)
	s.release()
	assert_true(s.moving(), "甩出去在滑")
	# 吸附：離目標超過半條＝在動；最後半條＝不算
	var t := ListScroll.new(); t.reset(40, 0)
	t.scroll_to(5)
	assert_true(t.moving(), "還差 5 條")
	var n := 0
	while absf(5.0 - t.pos) > 0.5 and n < 1200:
		assert_true(t.moving())
		t.advance(DT)
		n += 1
	assert_false(t.settled(), "前提：還沒停")
	assert_false(t.moving(), "最後半條不算在動")
	_run_until_settled(t)
	assert_false(t.moving())
