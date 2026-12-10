extends GutTest
## SelectAnim 的時間軸（純邏輯）：中間條開闔、光暈、背景捲動、おに／裏交替


func _anim() -> SelectAnim:
	return SelectAnim.from_layout(Layout.load_default())


func _with_speed(v: Variant) -> SelectAnim:
	var l := Layout.load_default()
	var vals: Dictionary = l.values.duplicate(true)
	if v == null:
		vals.erase("select_anim_speed")
	else:
		vals["select_anim_speed"] = v
	var c := Layout.new()
	c.values = vals
	return SelectAnim.from_layout(c)


func test_keys_exist_in_layout_json() -> void:
	var l := Layout.load_default()
	assert_gt(SelectAnim.KEYS.size(), 0)
	for k in SelectAnim.KEYS:
		assert_true(l.has(k), k)
		if k == "select_anim_glow_min":
			assert_gte(l.number(k), 0.0, k)   # 透明度下限：0＝谷底完全消失
		else:
			assert_gt(l.number(k), 0.0, k)


func test_reset_is_rest() -> void:
	var a := _anim()
	a.reset(10.0)
	var p := a.params(10.0)
	assert_eq(p.size(), SelectAnim.REST.size())
	for k in SelectAnim.REST:
		assert_true(p.has(k), k)
		assert_eq(p[k], SelectAnim.REST[k], k)
	assert_almost_eq(float(p["glow_a"]), 1.0, 1e-6)


func test_close_timeline() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	assert_almost_eq(float(a.params(1.0371)["chip_a"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(1.0742)["chip_a"]), 0.0, 1e-3)
	assert_almost_eq(float(a.params(1.0417)["frame_a"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(1.02915)["sub_a"]), 0.25, 1e-3)
	assert_almost_eq(float(a.params(1.0775)["e"]), 1.0, 1e-3)
	assert_almost_eq(float(a.params(1.10915)["e"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(1.141)["e"]), 0.0, 1e-3)
	for t in [1.0, 1.03, 1.06, 1.1, 1.141, 1.5]:
		assert_eq(a.params(t)["title_a"], 1.0, str(t))


func test_open_after_rest_and_delay() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(2.0, true, 6)
	var w := a.params(2.429)   # 展開＝2.0＋open_delay 0.43
	for k in ["e", "frame_a", "chip_a", "glow_a"]:
		assert_almost_eq(float(w[k]), 0.0, 1e-3, k)
	var o := a.params(2.43)
	assert_almost_eq(float(o["frame_a"]), 1.0, 1e-3)
	assert_almost_eq(float(o["e"]), 0.0, 1e-3)
	assert_almost_eq(float(a.params(2.48)["e"]), 0.75, 1e-3)
	assert_almost_eq(float(a.params(2.53)["e"]), 1.0, 1e-3)
	assert_almost_eq(float(a.params(2.5325)["chip_a"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(2.5467)["sub_a"]), 0.5, 1e-3)


func test_centre_change_closes_at_once() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(0.5, false, 3)
	assert_almost_eq(float(a.params(0.52)["e"]), 1.0, 1e-3)
	a.list_update(0.52, false, 4)
	var p := a.params(0.52)
	for k in ["e", "chip_a", "frame_a"]:
		assert_almost_eq(float(p[k]), 0.0, 1e-3, k)


func test_short_touch_keeps_closing_instead_of_jumping_to_zero() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(1.03, true, 5)
	assert_almost_eq(float(a.params(1.03)["e"]), 1.0, 1e-3)
	assert_gt(float(a.params(1.03 + 1.0 / 120.0)["e"]), 0.5)
	assert_almost_eq(float(a.params(1.10915)["e"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(1.141)["e"]), 0.0, 1e-3)
	assert_almost_eq(float(a.params(1.47)["frame_a"]), 1.0, 1e-3)


func test_reset_forgets_the_centre() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(0.5, true, 3)
	a.reset(1.0)
	a.list_update(1.01, true, 9)
	assert_almost_eq(float(a.params(1.01)["e"]), 1.0, 1e-3)


func test_moving_mid_open_never_grows() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(2.0, true, 6)
	var t0 := 2.48   # 開到 e≈0.75（2.43 開始展開）
	var last := float(a.params(t0)["e"])   # 開始動之前取：開始動那一刻不可以彈回 1
	assert_almost_eq(last, 0.75, 1e-3)
	a.list_update(t0, false, 6)
	var t := t0
	while t < t0 + 0.15:
		t += 1.0 / 240.0
		var e := float(a.params(t)["e"])
		assert_true(e <= last + 1e-9, "e 在 %.4f 變大 %.4f → %.4f" % [t, last, e])
		last = e
	assert_almost_eq(float(a.params(t0 + 0.15)["e"]), 0.0, 1e-6)


func test_glow_is_a_triangle_from_the_top() -> void:
	var a := _anim()
	a.reset(0.0)
	assert_almost_eq(float(a.params(0.0)["glow_a"]), 1.0, 1e-3)
	assert_almost_eq(float(a.params(0.6)["glow_a"]), 0.0, 1e-3)   # 半週期＝谷底：glow_min 0（最暗時光暈完全消失）
	assert_almost_eq(float(a.params(0.3)["glow_a"]), 0.5, 1e-3)
	assert_almost_eq(float(a.params(1.2)["glow_a"]), 1.0, 1e-3)   # 週期 1.2 秒＝72 幀
	a.list_update(3.0, false, 5)
	a.list_update(3.5, true, 6)
	assert_almost_eq(float(a.params(3.7)["glow_a"]), 0.0, 1e-6)   # 等待中
	assert_almost_eq(float(a.params(3.93)["glow_a"]), 1.0, 1e-3)  # 黃框出現（3.5＋0.43）＝相位從最亮起算


func test_list_at_rest() -> void:
	assert_true(SelectAnim.list_at_rest(3.0, 3.0))
	assert_false(SelectAnim.list_at_rest(3.0, 2.99))     # 這一幀動了 1.35px
	assert_true(SelectAnim.list_at_rest(3.006, 3.006))   # 離整數 0.81px
	assert_false(SelectAnim.list_at_rest(3.008, 3.008))  # 離整數 1.08px


func test_bg_offset() -> void:
	var a := _anim()
	a.start_bg(10.0, 137.99)
	assert_almost_eq(a.bg_offset(10.0), 137.99, 1e-3)
	assert_almost_eq(a.bg_offset(11.0), 233.89, 1e-3)
	assert_almost_eq(a.bg_offset(20.0), 136.99, 1e-3)


func test_alt_phase() -> void:
	var a := _anim()
	a.reset(0.0)
	assert_false(a.params(1.4999)["alt_ura"])
	assert_true(a.params(1.5)["alt_ura"])
	assert_true(a.params(2.9999)["alt_ura"])
	assert_false(a.params(3.0)["alt_ura"])
	a.list_update(4.6, false, 5)      # 裏那一相（floor(4.6/1.5)＝3）開始收
	assert_true(a.params(4.6)["alt_ura"])
	assert_false(a.params(4.7)["alt_ura"])   # 收起來（e < 1）
	a.list_update(5.0, true, 6)
	assert_false(a.params(5.3)["alt_ura"])   # 等待中
	assert_false(a.params(5.6)["alt_ura"])   # 5.53 全開，相位從 5.43 重新起算
	assert_false(a.params(5.6 + 1.0)["alt_ura"])   # 全開後從おに那一相起
	assert_true(a.params(5.43 + 1.5 + 0.01)["alt_ura"])


func test_alt_is_false_before_open() -> void:
	var a := _anim()
	a.reset(10.0)
	assert_false(a.params(9.0)["alt_ura"])


## 照 t0 起算的時鐘，now 應該是裏相嗎（展開之前＝おに）
static func _expect_alt(now: float, t0: float) -> bool:
	return now >= t0 and posmod(floori((now - t0) / 1.5), 2) == 1


## 照 SongSelect 每幀的順序推 SelectAnim：advance → list_update（flip 之後 current_scroll 換層，中間索引換成 after）→ params；
## 每幀讀兩次時鐘（t 與晚 0.5ms 的 t，同幀第二讀）。回跟 t0 起算的 1.5 秒時鐘不符的取樣（離換相邊界 2ms 內的不算）
func _walk_alt(a: SelectAnim, from: float, to: float, t0: float, center: int, after: int) -> Array:
	var bad := []
	var t := from
	while t < to:
		t += 1.0 / 60.0
		for ev in a.advance(t):
			if ev == &"flip":
				center = after
		a.list_update(t, true, center)
		for now: float in [t, t + 0.0005]:
			var k := (now - t0) / 1.5
			if absf(k - roundf(k)) * 1.5 < 0.002:
				continue
			if bool(a.params(now)["alt_ura"]) != _expect_alt(now, t0):
				bad.append("%.4f（kind %d）" % [now - t0, a.kind()])
	return bad


## 2026-12-07：おに／裏交替是一條連續的 1.5 秒時鐘，原點＝曲名層中間條展開的那一刻；
## OPEN_COURSES（段內、flip 後、done 後）、停在難度面板、CLOSE_COURSES 回曲名層、DECIDE（含播完停在末值）都照它走，不重設、不凍結。
## 交替不吃 select_anim_speed（speed 2.0 也一樣）
func test_alt_clock_continues_through_courses_segments() -> void:
	for speed: float in [1.0, 2.0]:
		var a := _with_speed(speed)
		a.reset(0.0)
		a.list_update(0.5, false, 1)   # 曲名層：開始捲
		a.list_update(1.0, true, 1)    # 停住 → 停住＋open_delay 展開
		var t0 := 1.0 + a.secs("select_anim_open_delay")
		var bad := []
		bad.append_array(_walk_alt(a, 1.0, t0 + 1.6, t0, 1, 1))
		assert_true(a.params(t0 + 1.6)["alt_ura"], "前提：裏相中點中間那首（speed %s）" % speed)
		assert_true(a.start(SelectAnim.Kind.OPEN_COURSES, t0 + 1.6))
		bad.append_array(_walk_alt(a, t0 + 1.6, t0 + 6.0, t0, 1, -1))   # 翻到難度面板：_taps 的中間索引 −1
		assert_false(a.busy(), "OPEN 播完（speed %s）" % speed)
		assert_true(a.start(SelectAnim.Kind.CLOSE_COURSES, t0 + 6.0))
		bad.append_array(_walk_alt(a, t0 + 6.0, t0 + 9.0, t0, -1, 1))
		assert_false(a.busy(), "CLOSE 播完（speed %s）" % speed)
		assert_true(a.start(SelectAnim.Kind.OPEN_COURSES, t0 + 9.0))
		bad.append_array(_walk_alt(a, t0 + 9.0, t0 + 12.0, t0, 1, -1))
		assert_true(a.start(SelectAnim.Kind.DECIDE, t0 + 12.0))
		bad.append_array(_walk_alt(a, t0 + 12.0, t0 + 16.0, t0, -1, -1))
		assert_false(a.busy(), "DECIDE 播完（speed %s）" % speed)
		assert_eq(bad, [], "speed %s：換相都落在 t0＋1.5k" % speed)


## 換層段中清單動了又停（實際上段中輸入都吃掉，這裡直接餵 list_update）：交替原點不動
func test_alt_clock_ignores_list_motion_during_a_segment() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(0.5, false, 1)
	a.list_update(1.0, true, 1)
	var t0 := 1.0 + a.secs("select_anim_open_delay")
	a.start(SelectAnim.Kind.OPEN_COURSES, t0 + 1.6)
	a.list_update(t0 + 1.7, false, 1)
	a.list_update(t0 + 1.8, true, 1)
	a.advance(t0 + 10.0)
	assert_false(a.busy())
	for now: float in [t0 + 10.1, t0 + 11.0, t0 + 12.0]:
		assert_eq(bool(a.params(now)["alt_ura"]), _expect_alt(now, t0), "since %.3f" % (now - t0))


## 光暈不跟交替共用原點：OPEN_COURSES 播完後光暈從 done 起算（原本的規則），交替照舊
func test_glow_restarts_at_open_courses_done_while_alt_does_not() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(0.5, false, 1)
	a.list_update(1.0, true, 1)
	var t0 := 1.0 + a.secs("select_anim_open_delay")
	a.start(SelectAnim.Kind.OPEN_COURSES, t0 + 1.6)
	a.advance(t0 + 10.0)
	var done: float = a._done_t
	var half := a.secs("select_anim_glow_period") / 2.0
	assert_almost_eq(float(a.params(done)["glow_a"]), 1.0, 1e-6, "done 那一刻光暈在峰")
	assert_almost_eq(float(a.params(done + half)["glow_a"]), a.secs("select_anim_glow_min"), 1e-6, "半週期後在谷")
	for now: float in [done + 0.01, done + 1.0, done + 2.0]:
		assert_eq(bool(a.params(now)["alt_ura"]), _expect_alt(now, t0), "交替仍照 t0（since %.3f）" % (now - t0))


## 進箱、返回曲種層照舊：段內 alt_ura 固定 false，done 時交替原點重設在 done（裏相中開始也一樣）
func test_alt_clock_still_resets_on_enter_and_exit_box() -> void:
	for k: SelectAnim.Kind in [SelectAnim.Kind.ENTER_BOX, SelectAnim.Kind.EXIT_BOX]:
		var a := _anim()
		a.reset(0.0)
		assert_true(a.params(2.0)["alt_ura"], "前提：裏相")
		a.start(k, 2.0)
		var t := 2.0
		while a.busy():
			t += 1.0 / 60.0
			a.advance(t)
			if a.busy():
				assert_false(a.params(t)["alt_ura"], "kind %d 段內 false（%.3f）" % [k, t])
		var done: float = a._done_t
		assert_false(a.params(done + 1.4999)["alt_ura"], "kind %d：done 起おに" % k)
		assert_true(a.params(done + 1.5001)["alt_ura"], "kind %d：done＋1.5 裏" % k)


func test_speed_does_not_scale_these_keys() -> void:
	var a := _with_speed(2.0)
	assert_almost_eq(a.secs("select_anim_open_delay"), 0.43, 1e-6)
	assert_almost_eq(a.secs("select_anim_close_chip"), 0.0742, 1e-6)


func test_bad_speed_falls_back_to_one() -> void:
	for v in [0.0, -1.0, null]:
		var a := _with_speed(v)
		assert_almost_eq(a.secs("select_anim_open_delay"), 0.43, 1e-6, str(v))
		assert_almost_eq(a.secs("select_anim_glow_period"), 1.2, 1e-6, str(v))
		assert_almost_eq(a.secs("select_anim_decide"), 2.5333, 1e-6, str(v))   # 換層與決定的鍵才除以倍率：回退壞了這裡會變
		a.start(SelectAnim.Kind.ENTER_BOX, 0.0)
		assert_eq(a.advance(1.114), [] as Array[StringName], str(v))
		assert_eq(a.advance(1.116), [&"flip"] as Array[StringName], str(v))
	assert_engine_error_count(0)


# ---- 吸附起點：展開時刻＝max(靜止, 吸附起點＋select_anim_move＋select_anim_open_delay) ----

func test_open_waits_for_snap_start_plus_move_and_delay() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.01, false, 5, 1.0)   # 1.0 吸附開始（點相鄰的條）
	a.list_update(1.5, true, 6, 1.0)     # 1.5 靜止
	assert_almost_eq(float(a.params(1.574)["frame_a"]), 0.0, 1e-6, "1.0＋0.145＋0.43＝1.575 之前還在等")
	assert_almost_eq(float(a.params(1.576)["frame_a"]), 1.0, 1e-6, "1.575 之後黃框出現")


func test_open_without_snap_start_is_rest_plus_delay() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5, NAN)
	a.list_update(2.0, true, 6, NAN)   # 沒有吸附起點（手指按著停在整數位置）：照舊
	assert_almost_eq(float(a.params(2.429)["frame_a"]), 0.0, 1e-6)
	assert_almost_eq(float(a.params(2.43)["frame_a"]), 1.0, 1e-6)


func test_long_snap_opens_at_rest() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.01, false, 5, 1.0)
	a.list_update(1.9, true, 6, 1.0)   # 吸附很長：1.9 才靜止，晚於 1.585
	assert_almost_eq(float(a.params(1.899)["frame_a"]), 0.0, 1e-6)
	assert_almost_eq(float(a.params(1.9)["frame_a"]), 1.0, 1e-6, "靜止那一刻就開")



# ---- 補充的測試 ----

func test_short_touch_glow_follows_frame_while_frame_closes() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(1.03, true, 5)   # 短碰停下：黃框還在收（0.0833 秒），相位沿用 reset 的 0
	var p := a.params(1.03)
	assert_almost_eq(float(p["frame_a"]), 0.63986, 1e-3)
	# 光暈＝frame_a ×（1−(1−glow_min 0)×(1−三角波)）＝frame_a × 三角波，三角波＝|2·frac(1.03/1.2)−1|＝0.71667（相位 0＝最亮）→ 0.639856×0.71667
	assert_almost_eq(float(p["glow_a"]), 0.45857, 1e-3)
	assert_gt(float(p["glow_a"]), 0.0)


func test_centre_change_at_rest_closes_then_reopens_after_delay() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(0.5, true, 3)
	a.list_update(1.0, true, 4)   # 靜止中中間索引換了（沒有 reset）
	var p := a.params(1.0)
	assert_almost_eq(float(p["e"]), 0.0, 1e-6)
	assert_almost_eq(float(p["frame_a"]), 0.0, 1e-6)
	assert_almost_eq(float(a.params(1.429)["frame_a"]), 0.0, 1e-6, "open_delay 之前還在等")
	assert_almost_eq(float(a.params(1.431)["frame_a"]), 1.0, 1e-6, "1.0＋0.43 之後重新開")
	assert_almost_eq(float(a.params(1.54)["e"]), 1.0, 1e-3)


func test_params_is_a_pure_read() -> void:
	var a := _anim()
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(1.03, true, 6)
	for t in [1.03, 1.05, 1.3, 1.5, 1.6]:
		assert_eq(a.params(t), a.params(t), str(t))
	var before := []
	for t in [1.05, 1.3, 1.5, 1.6, 3.0]:
		before.append(a.params(t))
	a.list_update(1.05, true, 6)
	a.list_update(1.05, true, 6)   # 同一個 now 再呼一次
	var after := []
	for t in [1.05, 1.3, 1.5, 1.6, 3.0]:
		after.append(a.params(t))
	a.list_update(1.05, true, 6)
	var again := []
	for t in [1.05, 1.3, 1.5, 1.6, 3.0]:
		again.append(a.params(t))
	assert_eq(after, again)
	assert_eq(before, after)


# ---- 換層與決定 ----

func _p(a: SelectAnim, t: float, k: String) -> float:
	return float(a.params(t)[k])


func test_transition_keys_exist_in_layout_json() -> void:
	var l := Layout.load_default()
	assert_eq(SelectAnim.SCALED.size(), 35)
	for k in SelectAnim.SCALED + ["select_anim_cursor_drop"]:
		assert_true(l.has(k), k)
		assert_gt(l.number(k), 0.0, k)
	assert_false(SelectAnim.SCALED.has("select_anim_cursor_drop"))


func test_enter_box_events() -> void:
	var a := _anim()
	assert_true(a.start(SelectAnim.Kind.ENTER_BOX, 10.0))
	assert_true(a.busy())
	assert_eq(a.kind(), SelectAnim.Kind.ENTER_BOX)
	assert_false(a.start(SelectAnim.Kind.OPEN_COURSES, 10.5))
	assert_eq(a.kind(), SelectAnim.Kind.ENTER_BOX)
	assert_eq(a.advance(11.114), [] as Array[StringName])
	assert_eq(a.advance(11.116), [&"flip"] as Array[StringName])
	assert_eq(a.advance(11.733), [] as Array[StringName])
	assert_true(a.busy())
	assert_eq(a.advance(11.734), [&"done"] as Array[StringName])
	assert_false(a.busy())
	assert_eq(a.kind(), SelectAnim.Kind.NONE)
	assert_eq(a.advance(12.0), [] as Array[StringName])


func test_start_none_is_refused() -> void:
	var a := _anim()
	assert_false(a.start(SelectAnim.Kind.NONE, 0.0))
	assert_false(a.busy())


func test_advance_one_big_jump_reports_each_event_once_in_order() -> void:
	for k in [SelectAnim.Kind.ENTER_BOX, SelectAnim.Kind.EXIT_BOX, SelectAnim.Kind.OPEN_COURSES, SelectAnim.Kind.CLOSE_COURSES]:
		var a := _anim()
		assert_true(a.start(k, 0.0), str(k))
		assert_eq(a.advance(5.0), [&"flip", &"done"] as Array[StringName], str(k))
		assert_eq(a.advance(6.0), [] as Array[StringName], str(k))
		assert_false(a.busy(), str(k))
	var d := _anim()
	assert_true(d.start(SelectAnim.Kind.DECIDE, 0.0))
	assert_eq(d.advance(5.0), [&"done"] as Array[StringName])
	assert_eq(d.advance(6.0), [] as Array[StringName])
	assert_false(d.busy())


func test_enter_box_params() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	assert_almost_eq(_p(a, 0.06945, "frame_white"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 0.1389, "frame_white"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 0.58, "frame_white"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 0.69995, "frame_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.7, "box_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.7, "title_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.7, "chip_a"), 1.0, 1e-3, "flip 之前 chip_a 不跟 box_a 一起淡（畫面那邊是 chip_a×box_a）")
	assert_almost_eq(_p(a, 0.682, "away_outer"), 0.125, 1e-3)
	assert_almost_eq(_p(a, 0.8, "away_outer"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 0.88, "away_inner"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 1.00675, "box_w"), 0.25, 1e-3)
	assert_eq(a.advance(1.12), [&"flip"] as Array[StringName], "翻之後的那一邊要 advance 回報過 flip 才畫")
	assert_almost_eq(_p(a, 1.12, "box_w"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 1.267, "box_w"), 0.25, 1e-3)
	assert_almost_eq(_p(a, 1.40, "away_inner"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 1.54305, "away_inner"), 0.125, 1e-3)
	assert_almost_eq(_p(a, 1.68, "away_inner"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 1.52585, "chip_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 1.52585, "sub_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 1.52585, "title_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 1.7, "frame_a"), 0.0, 1e-3)
	var t := 0.0
	while t < 1.7333:
		assert_almost_eq(_p(a, t, "glow_a"), 0.0, 1e-9, str(t))
		assert_almost_eq(_p(a, t, "e"), 1.0, 1e-9, str(t))
		t += 0.05


func test_exit_box_is_enter_reversed() -> void:
	# 翻前／翻後看 advance 回報過 flip 沒有：ex 翻前（t＜0.6263）對的是 en 翻後（1.7665−t＞1.1147），反之亦然
	var en := _anim()
	en.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	assert_eq(en.advance(1.12), [&"flip"] as Array[StringName])
	var ex := _anim()
	ex.start(SelectAnim.Kind.EXIT_BOX, 0.0)
	for t in [0.1, 0.3, 0.5]:
		for k in ["box_w", "away_inner", "away_outer", "box_a", "chip_a", "sub_a", "title_a"]:
			assert_almost_eq(_p(ex, t, k), _p(en, 1.7665 - t, k), 1e-6, "%s %.1f" % [k, t])
	assert_almost_eq(_p(ex, 0.5, "chip_a"), 0.0, 1e-6, "flip 之前還是曲名層（中間條還沒淡入）")
	assert_eq(ex.advance(0.6253), [] as Array[StringName])
	assert_eq(ex.advance(0.6273), [&"flip"] as Array[StringName])
	var en0 := _anim()   # 還沒翻的進箱
	en0.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	for t in [0.7, 0.9, 1.1]:
		for k in ["box_w", "away_inner", "away_outer", "box_a", "chip_a", "sub_a", "title_a"]:
			assert_almost_eq(_p(ex, t, k), _p(en0, 1.7665 - t, k), 1e-6, "%s %.1f" % [k, t])
	for t in [0.1, 0.3, 0.5, 0.7, 0.9, 1.1]:
		assert_almost_eq(_p(ex, t, "frame_a"), 0.0, 1e-9, str(t))
		assert_almost_eq(_p(ex, t, "frame_white"), 0.0, 1e-9, str(t))
	# 絕對值：flip 之後畫曲種層，chip_a 留 1、box_a 照倒著的淡入
	for t in [0.7, 0.9, 1.1]:
		assert_almost_eq(_p(ex, t, "chip_a"), 1.0, 1e-6, str(t))
	assert_almost_eq(_p(ex, 1.1, "box_a"), 0.6675, 1e-3)
	# 翻了之後：t′＝1.7665−0.64＝1.1265 落在 [1.1147, 1.1402)，畫曲種層
	assert_almost_eq(_p(ex, 0.64, "box_a"), 0.0, 1e-6)
	assert_almost_eq(_p(ex, 0.64, "chip_a"), 1.0, 1e-6)
	assert_almost_eq(_p(ex, 0.64, "box_w"), 0.0, 1e-6)
	assert_eq(ex.advance(1.1655), [] as Array[StringName])
	assert_eq(ex.advance(1.1675), [&"done"] as Array[StringName])


func test_open_courses_params() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.OPEN_COURSES, 0.0)
	assert_almost_eq(_p(a, 0.875, "list_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.875, "best_a"), 1.0, 1e-6)
	assert_almost_eq(_p(a, 0.69995, "frame_a"), 0.5, 1e-3)
	assert_eq(a.advance(0.999), [] as Array[StringName])
	assert_eq(a.advance(1.001), [&"flip"] as Array[StringName])
	assert_almost_eq(_p(a, 1.5167, "panel_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 1.5167, "badge_a"), 0.25, 1e-3)
	assert_almost_eq(_p(a, 1.8, "best_big"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 1.7833, "cursor_dy"), -35.0, 1e-3)
	assert_almost_eq(_p(a, 1.7833, "cursor_a"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 1.89995, "cursor_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 2.0166, "cursor_dy"), 0.0, 1e-3)
	assert_eq(a.advance(2.0156), [] as Array[StringName])
	assert_eq(a.advance(2.0176), [&"done"] as Array[StringName])


func test_close_courses_params() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.CLOSE_COURSES, 0.0)
	assert_almost_eq(_p(a, 0.125, "panel_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.125, "best_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.125, "badge_a"), 0.25, 1e-3)
	assert_eq(a.advance(0.249), [] as Array[StringName])
	assert_eq(a.advance(0.251), [&"flip"] as Array[StringName])
	assert_almost_eq(_p(a, 0.375, "list_a"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.375, "best_a"), 0.5, 1e-3)
	for k in ["e", "frame_a", "chip_a", "sub_a"]:
		assert_almost_eq(_p(a, 0.3, k), 1.0, 1e-6, k)
	assert_eq(a.advance(0.499), [] as Array[StringName])
	assert_eq(a.advance(0.501), [&"done"] as Array[StringName])


func test_decide_params() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.DECIDE, 0.0)
	assert_almost_eq(_p(a, 0.06945, "card_white"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 0.1389, "card_white"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 0.6, "card_white"), 0.0, 1e-3)
	assert_almost_eq(_p(a, 0.15, "badge_white"), 1.0, 1e-3)
	assert_almost_eq(_p(a, 0.28335, "badge_white"), 0.5, 1e-3)
	assert_almost_eq(_p(a, 0.43, "badge_a"), 0.5, 1e-6)
	assert_almost_eq(_p(a, 0.44, "badge_a"), 1.0, 1e-6)
	assert_eq(a.advance(2.5323), [] as Array[StringName])
	assert_eq(a.advance(2.5343), [&"done"] as Array[StringName])
	# 發 chosen 之後到畫面換掉之前停在末值（不閃回 0.5）
	assert_almost_eq(_p(a, 2.6, "badge_a"), 1.0, 1e-6)
	assert_almost_eq(_p(a, 2.6, "badge_white"), 0.0, 1e-6)


func test_after_done_is_the_static_open_state() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	a.advance(1.12)   # 翻了（模型翻了才會給 done 之後的值）
	var p := a.params(1.7333)
	for k in ["e", "frame_a", "glow_a"]:
		assert_almost_eq(float(p[k]), 1.0, 1e-6, k)
	# 交替相位從 done 那一刻（1.7333）起算；+1.5 寫成 +1.5001：1.7333+1.5−1.7333 在浮點是 1.4999999999999998
	assert_false(a.params(1.7333 + 1.4999)["alt_ura"])
	assert_true(a.params(1.7333 + 1.5001)["alt_ura"])
	# 延遲一幀才 advance：reset 在 done 那一刻、不是 advance 的那一刻
	a.advance(2.0)
	assert_false(a.busy())
	assert_false(a.params(1.7333 + 1.4999)["alt_ura"])
	assert_true(a.params(1.7333 + 1.5001)["alt_ura"])
	assert_almost_eq(float(a.params(1.7333)["glow_a"]), 1.0, 1e-6)


func test_params_past_done_without_advance() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	var b := _anim()
	b.reset(1.7333)
	# 還沒回報 flip（模型還沒翻）：過了 done 也還是翻前那一邊，不給靜止全開（同一幀晚讀的時鐘可能已過 done）
	assert_eq(_p(a, 2.0, "box_a"), 0.0)
	assert_eq(_p(a, 2.0, "frame_a"), 0.0)
	assert_eq(a.advance(1.12), [&"flip"] as Array[StringName])
	for t in [1.7333, 2.0, 3.0, 3.3]:
		assert_eq(a.params(t), b.params(t), str(t))


func test_speed_scales_transition_times_only() -> void:
	var a := _with_speed(2.0)
	assert_true(a.start(SelectAnim.Kind.ENTER_BOX, 0.0))
	assert_eq(a.advance(0.5565), [] as Array[StringName])
	assert_eq(a.advance(0.5585), [&"flip"] as Array[StringName])
	assert_almost_eq(a.secs("select_anim_decide"), 1.26665, 1e-6)
	assert_almost_eq(a.secs("select_anim_open_delay"), 0.43, 1e-6)
	assert_almost_eq(a.secs("select_anim_cursor_drop"), 35.0, 1e-6)
	assert_eq(a.advance(0.8656), [] as Array[StringName])
	assert_eq(a.advance(0.8676), [&"done"] as Array[StringName], "1.7333÷2＝0.86665")


func test_speed_scales_every_transition_time_and_param() -> void:
	var ex := _with_speed(2.0)
	ex.start(SelectAnim.Kind.EXIT_BOX, 0.0)
	assert_eq(ex.advance(0.3122), [] as Array[StringName])
	assert_eq(ex.advance(0.3142), [&"flip"] as Array[StringName], "0.6263÷2")
	assert_eq(ex.advance(0.5823), [] as Array[StringName])
	assert_eq(ex.advance(0.5843), [&"done"] as Array[StringName], "1.1665÷2")
	var op := _with_speed(2.0)
	op.start(SelectAnim.Kind.OPEN_COURSES, 0.0)
	assert_eq(op.advance(1.0073), [&"flip"] as Array[StringName])
	assert_eq(op.advance(1.0093), [&"done"] as Array[StringName], "2.0166÷2")
	var en := _with_speed(2.0)
	en.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	assert_almost_eq(_p(en, 0.35, "box_a"), 0.5, 1e-3, "speed 1.0 的 0.7")
	assert_eq(en.advance(0.56), [&"flip"] as Array[StringName], "1.1147÷2")
	assert_almost_eq(_p(en, 0.762925, "chip_a"), 0.5, 1e-3, "speed 1.0 的 1.52585")
	assert_almost_eq(_p(en, 0.771525, "away_inner"), 0.125, 1e-3, "speed 1.0 的 1.54305")
	var d := _with_speed(2.0)
	d.start(SelectAnim.Kind.DECIDE, 0.0)
	assert_almost_eq(_p(d, 0.21, "badge_a"), 0.5, 1e-6)
	assert_almost_eq(_p(d, 0.22, "badge_a"), 1.0, 1e-6, "0.4333÷2")
	assert_almost_eq(_p(d, 0.034725, "card_white"), 1.0, 1e-3)


func test_start_locks_the_speed_for_that_segment() -> void:
	var a := _anim()
	a.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	a._speed = 4.0   # 播的途中改倍率：這一段不受影響
	assert_almost_eq(_p(a, 0.7, "box_a"), 0.5, 1e-3)
	assert_eq(a.advance(1.114), [] as Array[StringName])
	assert_eq(a.advance(1.116), [&"flip"] as Array[StringName])
	assert_eq(a.advance(1.733), [] as Array[StringName])
	assert_eq(a.advance(1.734), [&"done"] as Array[StringName])
	assert_true(a.start(SelectAnim.Kind.ENTER_BOX, 2.0))   # 下一段才用新倍率
	assert_eq(a.advance(2.2777), [] as Array[StringName])
	assert_eq(a.advance(2.2797), [&"flip"] as Array[StringName], "1.1147÷4")


## Box 角色圖的位移，展開開始（黃框出現）起每 1/60 秒一格 −40、−11、+3、+10、+3、0，格間線性、之後 0；收的時候 0
func test_pop_dx_keyframes_from_open() -> void:
	var a := _anim()
	a.reset(0.0)
	assert_eq(a.params(0.5)["pop_dx"], 0.0, "靜止（REST）0")
	a.list_update(1.0, false, 5)
	a.list_update(2.0, true, 6)   # 展開＝2.0＋open_delay 0.43
	var t0 := 2.43
	assert_eq(a.params(t0 - 0.01)["pop_dx"], 0.0, "等待中 0")
	for c: Array in [[0.5, -25.5], [1.0, -11.0], [1.5, -4.0], [2.0, 3.0], [3.0, 10.0], [3.5, 6.5], [4.0, 3.0], [5.0, 0.0], [12.0, 0.0], [120.0, 0.0]]:
		assert_almost_eq(float(a.params(t0 + c[0] / 60.0)["pop_dx"]), c[1], 1e-6, "展開後第 %s 幀" % c[0])
	a.list_update(5.0, false, 6)
	for t in [5.0, 5.05, 5.2]:
		assert_eq(a.params(t)["pop_dx"], 0.0, "收的時候 0")


func test_pop_dx_ignores_speed() -> void:
	var a := _with_speed(2.0)
	a.reset(0.0)
	a.list_update(1.0, false, 5)
	a.list_update(2.0, true, 6)
	assert_almost_eq(float(a.params(2.43 + 3.0 / 60.0)["pop_dx"]), 10.0, 1e-6, "倍率 2 也是第 3 幀 +10")


## 工具改倍率（TAIKO_SELECT_ANIM_SPEED）。正在播的那一段不受影響，下一次 start 起生效
func test_set_speed_applies_from_next_start() -> void:
	var a := _anim()
	assert_true(a.start(SelectAnim.Kind.ENTER_BOX, 0.0))
	a.set_anim_speed(2.0)
	assert_almost_eq(_p(a, 0.7, "box_a"), 0.5, 1e-3, "正在播的那段參數仍是 1.0 的時間軸")
	assert_eq(a.advance(1.114), [] as Array[StringName], "正在播的那段仍是 1.0")
	assert_eq(a.advance(1.116), [&"flip"] as Array[StringName], "flip 仍在 1.115")
	assert_eq(a.advance(1.734), [&"done"] as Array[StringName])
	assert_true(a.start(SelectAnim.Kind.ENTER_BOX, 2.0))
	assert_eq(a.advance(2.5565), [] as Array[StringName])
	assert_eq(a.advance(2.5585), [&"flip"] as Array[StringName], "下一段 flip 在 0.5575")
	a.advance(5.0)
	a.set_anim_speed(0.0)
	assert_almost_eq(a.secs("select_anim_decide"), 2.5333, 1e-3, "≤0 → 1.0")
	a.set_anim_speed(-3.0)
	assert_almost_eq(a.secs("select_anim_decide"), 2.5333, 1e-3)
	a.set_anim_speed(NAN)
	assert_almost_eq(a.secs("select_anim_decide"), 2.5333, 1e-3, "非數字 → 1.0")


## SCALED 涵蓋的每一種 Kind：speed 2.0 在 t/2 的參數＝speed 1.0 在 t 的參數
func test_speed_two_at_half_time_equals_speed_one_for_every_kind() -> void:
	var kinds := [SelectAnim.Kind.ENTER_BOX, SelectAnim.Kind.EXIT_BOX, SelectAnim.Kind.OPEN_COURSES,
			SelectAnim.Kind.CLOSE_COURSES, SelectAnim.Kind.DECIDE]
	var times := [0.0, 0.05, 0.2, 0.35, 0.5, 0.7, 0.9, 1.1, 1.3, 1.52, 1.54, 1.7, 2.0, 2.4]
	for k: SelectAnim.Kind in kinds:
		var one := _anim()
		var two := _with_speed(2.0)
		one.start(k, 10.0)
		two.start(k, 10.0)
		var post := []   # 落在「翻後、done 前」的取樣點
		for t: float in times:
			# 先 advance（翻後那一邊要 advance 回報過 flip 才畫）：兩邊在對應時刻翻、播完
			assert_eq(two.advance(10.0 + t / 2.0), one.advance(10.0 + t), "kind %d t=%s 事件" % [k, t])
			if one._sent == 1:
				post.append(t)
			var p1 := one.params(10.0 + t)
			var p2 := two.params(10.0 + t / 2.0)
			assert_eq(p2.keys().size(), p1.keys().size(), "kind %d t=%s 鍵數" % [k, t])
			for key: String in p1:
				if key == "glow_a" or key == "alt_ura":
					continue   # 光暈與交替的週期不吃倍率（test_speed_does_not_scale_these_keys）
				assert_almost_eq(float(p2[key]), float(p1[key]), 1e-6, "kind %d t=%s %s" % [k, t, key])
		if k != SelectAnim.Kind.DECIDE:
			assert_gt(post.size(), 0, "kind %d 至少一個取樣點在翻後、done 前" % k)
		gut.p("kind %d 翻後取樣點 %s" % [k, post])


# ---- select_anim_* 設 0（瞬切）或缺鍵（Layout.number 回 0）不可以算出 NaN ----

func _with_values(over: Dictionary) -> SelectAnim:
	var c := Layout.new()
	c.values = Layout.load_default().values.duplicate(true)
	c.values.merge(over, true)
	return SelectAnim.from_layout(c)


func _assert_finite(p: Dictionary, what: String) -> void:
	for k: String in p:
		if k != "alt_ura":
			assert_true(is_finite(float(p[k])), "%s %s=%s" % [what, k, p[k]])
	assert_true(p["alt_ura"] is bool, what)


## 時長 0＝瞬切：自 at 起就是 1，之前 0；所有值都是有限數
func test_zero_duration_is_a_cut() -> void:
	var zero := {"select_anim_list_fade": 0, "select_anim_panel_in": 0, "select_anim_back_panel_out": 0,
			"select_anim_back_list_in": 0, "select_anim_box_fade": 0, "select_anim_open_height": 0, "select_anim_close_chip": 0}
	var op := _with_values(zero)
	op.start(SelectAnim.Kind.OPEN_COURSES, 0.0)
	assert_eq(_p(op, 0.7499, "list_a"), 1.0, "清單淡出之前")
	assert_eq(_p(op, 0.75, "list_a"), 0.0, "list_fade 0：0.75 那一刻就淡完（不是 0/0）")
	_assert_finite(op.params(0.75), "OPEN 0.75")
	assert_eq(op.advance(0.75), [&"flip"] as Array[StringName], "flip＝0.75＋0")
	assert_eq(_p(op, 1.2666, "panel_a"), 0.0)
	assert_eq(_p(op, 1.2667, "panel_a"), 1.0, "panel_in 0：1.2667 那一刻全不透明")
	var cl := _with_values(zero)
	cl.start(SelectAnim.Kind.CLOSE_COURSES, 0.0)
	assert_eq(_p(cl, 0.0, "panel_a"), 0.0, "back_panel_out 0：開始那一刻就淡完")
	_assert_finite(cl.params(0.0), "CLOSE 0")
	var en := _with_values(zero)
	en.start(SelectAnim.Kind.ENTER_BOX, 0.0)
	assert_eq(_p(en, 0.5999, "box_a"), 1.0)
	assert_eq(_p(en, 0.6, "box_a"), 0.0, "box_fade 0：0.6 那一刻就淡完")
	_assert_finite(en.params(0.6), "ENTER 0.6")
	var li := _with_values(zero)
	li.reset(0.0)
	li.list_update(1.0, false, 3)
	_assert_finite(li.params(1.0), "收 1.0")
	assert_eq(_p(li, 1.0, "chip_a"), 0.0, "close_chip 0：開始收那一刻就淡完")
	li.list_update(2.0, true, 3)
	_assert_finite(li.params(2.43), "開 2.43")
	assert_eq(_p(li, 2.43, "e"), 1.0, "open_height 0：展開那一刻全開")


## 週期 0（或缺鍵）：光暈、交替、黃框閃不算出 NaN
func test_zero_period_has_no_nan() -> void:
	var a := _with_values({"select_anim_glow_period": 0, "select_anim_alt_period": 0, "select_anim_blink_period": 0})
	a.reset(0.0)
	for t: float in [0.0, 0.3, 1.0]:
		_assert_finite(a.params(t), "靜止 %s" % t)
	a.start(SelectAnim.Kind.ENTER_BOX, 2.0)
	for t: float in [2.0, 2.1, 2.6]:
		_assert_finite(a.params(t), "ENTER %s" % t)
	var b := _with_values({"select_anim_glow_period": 0, "select_anim_alt_period": 0, "select_anim_blink_period": 0})
	b.start(SelectAnim.Kind.OPEN_COURSES, 0.0)
	_assert_finite(b.params(0.0), "OPEN 0")
