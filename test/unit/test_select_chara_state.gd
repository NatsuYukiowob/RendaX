extends GutTest
# 選曲咚醬的動作狀態（純邏輯）。時間點都取浮點算得剛好的值。

const COUNTS := {"songselect_loop": 236, "10combomax": 255}


func _state(conf: Dictionary = {}) -> SelectCharaState:
	var s := SelectCharaState.new()
	s.setup(conf)
	return s


func test_loop_phase_and_wrap() -> void:
	var s := _state()
	assert_eq(s.pose(0.0, COUNTS), {"motion": "songselect_loop", "frame": 0})
	assert_eq(s.pose(0.5, COUNTS)["frame"], 118)
	assert_eq(s.pose(1.0, COUNTS)["frame"], 0, "繞回")
	assert_eq(s.pose(1.25, COUNTS)["frame"], 59)


func test_decide_plays_once_then_loop_restarts() -> void:
	var s := _state()
	s.decide(2.0)
	assert_eq(s.pose(2.0, COUNTS), {"motion": "10combomax", "frame": 0})
	assert_eq(s.pose(2.5, COUNTS)["frame"], 127)
	assert_eq(s.pose(2.999, COUNTS), {"motion": "10combomax", "frame": 254})
	assert_eq(s.pose(3.0, COUNTS), {"motion": "songselect_loop", "frame": 0})
	assert_eq(s.pose(3.5, COUNTS), {"motion": "songselect_loop", "frame": 118}, "loop 從決定結束那刻重新起算")


func test_decide_again_restarts_from_zero() -> void:
	var s := _state()
	s.decide(2.0)
	s.decide(2.5)
	assert_eq(s.pose(2.5, COUNTS), {"motion": "10combomax", "frame": 0})
	assert_eq(s.pose(3.0, COUNTS), {"motion": "10combomax", "frame": 127})
	assert_eq(s.pose(3.5, COUNTS), {"motion": "songselect_loop", "frame": 0})


func test_config_overrides_times() -> void:
	var s := _state({"songSelectLoopTime": 2000, "songSelectDecideTime": 500})
	assert_eq(s.pose(1.0, COUNTS)["frame"], 118)
	s.decide(0.0)
	assert_eq(s.pose(0.25, COUNTS), {"motion": "10combomax", "frame": 127})
	assert_eq(s.pose(0.5, COUNTS), {"motion": "songselect_loop", "frame": 0})


func test_missing_motions_fall_back() -> void:
	var s := _state()
	s.decide(2.0)
	assert_eq(s.pose(2.5, {"songselect_loop": 236}), {"motion": "songselect_loop", "frame": 118})
	assert_eq(s.pose(2.5, {}), {"motion": "", "frame": 0})
	assert_eq(s.pose(2.5, {"songselect_loop": 0, "10combomax": 0}), {"motion": "", "frame": 0})


func test_loop_origin_is_decide_end_even_if_never_polled_there() -> void:
	var s := _state()
	s.decide(2.0)
	assert_eq(s.pose(3.5, COUNTS), {"motion": "songselect_loop", "frame": 118})


func test_loop_origin_not_set_by_first_late_pose() -> void:
	var s := _state()
	s.decide(2.0)
	assert_eq(s.pose(3.25, COUNTS), {"motion": "songselect_loop", "frame": 59})
	assert_eq(s.pose(3.5, COUNTS)["frame"], 118, "不可從 3.25 才發現結束就起算")


func test_bad_config_values_fall_back_to_1000ms() -> void:
	for conf: Dictionary in [{"songSelectLoopTime": 0}, {"songSelectLoopTime": "abc"}, {"songSelectLoopTime": -5}]:
		assert_eq(_state(conf).pose(0.5, COUNTS)["frame"], 118, str(conf))
	var s := _state({"songSelectDecideTime": -5})
	s.decide(0.0)
	assert_eq(s.pose(0.5, COUNTS), {"motion": "10combomax", "frame": 127})


func test_float_counts_work_and_frame_is_int() -> void:
	var p := _state().pose(0.5, {"songselect_loop": 236.0, "10combomax": 255.0})
	assert_eq(p["frame"], 118)
	assert_eq(typeof(p["frame"]), TYPE_INT)


func test_no_decide_motion_keeps_loop_phase_through_decide() -> void:
	# 沒有決定動作（手機 core 包不可用時跳過）：decide() 前後同一個 now 要同一格；決定時刻刻意不在整圈上（2.0 會讓起點的平移剛好是整圈而看不出來）
	var counts := {"songselect_loop": 236}
	var plain := _state()
	var s := _state()
	s.decide(2.3)
	for now: float in [2.75, 3.75, 5.6]:   # 決定窗內一點、窗後兩點
		assert_eq(s.pose(now, counts), plain.pose(now, counts), "now=%s" % now)
	var zero := {"songselect_loop": 236, "10combomax": 0}
	assert_eq(s.pose(3.75, zero), plain.pose(3.75, zero), "counts 有鍵但 ≤0 也一樣")


# ---- 開打：10combo 0→66 停住 ----

func test_start_runs_to_66_and_holds() -> void:
	var counts := {"songselect_loop": 30, "10combomax": 60, "10combo": 175}
	var s := _state()
	s.start(10.0, 0.3333)
	assert_eq(s.pose(10.0, counts), {"motion": "10combo", "frame": 0})
	assert_eq(s.pose(10.1667, counts)["frame"], 33)
	assert_eq(s.pose(10.3333, counts), {"motion": "10combo", "frame": SelectCharaState.START_LAST})
	assert_eq(s.pose(99.0, counts), {"motion": "10combo", "frame": 66}, "停在 66、不回 loop")
	s.decide(20.0)
	assert_eq(s.pose(20.5, counts), {"motion": "10combo", "frame": 66}, "開打之後 decide 也不換回去")


func test_start_without_motion_keeps_loop() -> void:
	var counts := {"songselect_loop": 30, "10combomax": 60}
	var plain := _state()
	var s := _state()
	s.start(10.0, 0.3333)
	for now: float in [10.0, 10.2, 10.5, 13.7]:
		assert_eq(s.pose(now, counts), plain.pose(now, counts), "now=%s" % now)
	assert_eq(s.pose(10.2, {"songselect_loop": 30, "10combo": 0}), plain.pose(10.2, counts), "count 0 也一樣")
