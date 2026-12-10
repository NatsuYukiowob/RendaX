extends GutTest


func _clock() -> SongClock:
	var c := SongClock.new()
	c.offset = -2.0
	return c


func test_extrapolates_with_ticks() -> void:
	var c := _clock()
	c.start(1.0, 1_000_000)
	assert_almost_eq(c.time(1_500_000), 1.5, 1e-9)


func test_speed_scales_extrapolation_without_jump() -> void:
	var c := _clock()
	c.start(0.0, 0)
	c.set_speed(0.5, 2_000_000)
	assert_almost_eq(c.time(2_000_000), 2.0, 1e-9)
	assert_almost_eq(c.time(4_000_000), 3.0, 1e-9)


const FRAME_USEC := 8333  # 120Hz（S22+）


func test_sync_small_error_is_corrected_gradually() -> void:
	# S22+ 實測（2026-11-11）：音訊位置每幀抖 −36～+22ms，舊版超過 5ms 就跳 → 每秒跳 27 次、音符抖。
	# 小誤差只修一點點，不跳
	var c := _clock()
	c.start(0.0, 0)
	c.sync(2.030, 0.0, 0)   # measured = 0.030
	assert_gt(c.time(0), 0.0, "要往音訊那邊修")
	assert_lt(c.time(0), 0.002, "但一幀只修一點點，不能直接跳 30ms")


func test_sync_converges_to_a_constant_error() -> void:
	# 音訊穩定比時鐘快 30ms（例如剛換速度）：一秒內要收斂到 1ms 以內
	var c := _clock()
	c.start(0.0, 0)
	var now := 0
	for i in 120:
		now += FRAME_USEC
		c.sync(now / 1e6 + 0.030 + 2.0, 0.0, now)
	assert_almost_eq(c.time(now), now / 1e6 + 0.030, 0.001)


func test_sync_jitter_neither_shakes_nor_reverses_the_clock() -> void:
	# 量到的位置圍著真實時間抖 ±25ms：時鐘每幀都要往前走，而且離真實時間不超過 3ms
	var c := _clock()
	c.start(0.0, 0)
	var now := 0
	var last := c.time(0)
	var worst := 0.0
	for i in 1200:
		now += FRAME_USEC
		var noise := 0.025 * sin(i * 2.1) * cos(i * 0.7)
		c.sync(now / 1e6 + noise + 2.0, 0.0, now)
		var t := c.time(now)
		assert_gt(t, last, "第 %d 幀倒退" % i)
		if t <= last:
			return
		last = t
		worst = maxf(worst, absf(t - now / 1e6))
	assert_lt(worst, 0.003, "最大偏差")


func test_sync_snaps_large_error() -> void:
	# 大誤差（音訊卡住、讀數跳掉）照樣直接跳
	var c := _clock()
	c.start(0.0, 0)
	c.sync(2.200, 0.0, 0)
	assert_almost_eq(c.time(0), 0.200, 1e-9)


func test_sync_formula_with_latency_and_speed() -> void:
	var c := _clock()
	c.output_latency = 0.040
	c.user_offset = 0.010
	c.start(0.0, 0)
	c.set_speed(0.5, 0)
	c.sync(3.0, 0.020, 0)   # 3.0 + 0.010 - 0.025 - 2.0 = 0.985
	assert_almost_eq(c.time(0), 0.985, 1e-9)


func test_stop_freezes_time() -> void:
	var c := _clock()
	c.start(5.0, 0)
	c.stop(1_000_000)
	assert_false(c.running)
	assert_almost_eq(c.time(9_000_000), 6.0, 1e-9)


func test_audio_pos_applies_offset() -> void:
	assert_almost_eq(_clock().audio_pos(1.0), 3.0, 1e-9)
