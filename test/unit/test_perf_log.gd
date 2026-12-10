extends GutTest

# PerfLog：App 內的逐幀時間紀錄（手機的 dumpsys gfxinfo 看不到 Godot 的幀）。


const T120 := 1000000.0 / 120.0


func _fed(deltas: Array, period_usec: float = T120) -> PerfLog:
	var p := PerfLog.new(period_usec)
	for d: int in deltas:
		p.add(d)
	return p


## n 個 120Hz 的正常幀（8333µs）
func _steady(n: int) -> Array:
	var a: Array = []
	for i in n:
		a.append(8333)
	return a


func _dropped(deltas: Array, period_usec: float = T120) -> int:
	return int(_fed(deltas, period_usec).summary()["dropped"])


## 97 個正常幀（8333µs，120Hz 一格）、2 個掉一幀（13000）、1 個掉兩幀以上（20000）
func _sample() -> PerfLog:
	var deltas: Array = []
	for i in 97:
		deltas.append(8333)
	deltas.append_array([13000, 20000, 13000])
	return _fed(deltas)


func test_counts_frames_over_each_threshold() -> void:
	var s := _sample().summary()
	assert_eq(s["frames"], 100)
	assert_eq(s["over_8_3ms"], 3, "8333µs 是剛好一格 120Hz，不算超過")
	assert_eq(s["over_12ms"], 3)
	assert_eq(s["over_16_7ms"], 1)
	assert_almost_eq(float(s["janky_ratio"]), 0.03, 1e-9, "janky_ratio ＝ over_12ms ÷ frames")


func test_distribution_in_milliseconds() -> void:
	var s := _sample().summary()
	assert_almost_eq(float(s["max_ms"]), 20.0, 1e-9)
	assert_almost_eq(float(s["p50_ms"]), 8.333, 1e-9)
	assert_almost_eq(float(s["p99_ms"]), 13.0, 1e-9, "100 幀的 p99 是第 99 小的那一幀")
	assert_almost_eq(float(s["mean_ms"]), (97 * 8333 + 2 * 13000 + 20000) / 100.0 / 1000.0, 1e-9)


func test_percentile_ignores_feed_order() -> void:
	# 餵進來的順序不是大小順序：summary 不能拿沒排序的陣列取中位數與最大值
	var s := _fed([8333, 8333, 20000, 13000, 13000]).summary()
	assert_almost_eq(float(s["p50_ms"]), 13.0, 1e-9)
	assert_almost_eq(float(s["max_ms"]), 20.0, 1e-9)


func test_empty_summary_is_all_zero() -> void:
	var s := PerfLog.new(T120).summary()
	for key in ["frames", "mean_ms", "p50_ms", "p99_ms", "max_ms", "over_8_3ms", "over_12ms", "over_16_7ms", "janky_ratio",
			"dropped", "dropped_ratio"]:
		assert_true(s.has(key), "缺欄位 %s" % key)
		assert_eq(float(s.get(key, -1)), 0.0, "空的時候 %s 要是 0" % key)
	assert_eq(s["worst"], [], "空的時候沒有掉幀段")
	assert_almost_eq(float(s["period_ms"]), T120 / 1000.0, 1e-9)


func test_reset_clears_everything() -> void:
	var p := _sample()
	p.reset()
	var s := p.summary()
	for key in ["frames", "max_ms", "over_8_3ms", "over_12ms", "over_16_7ms", "janky_ratio", "dropped"]:
		assert_eq(float(s[key]), 0.0, "reset 後 %s 要歸零" % key)
	assert_eq(s["worst"], [])
	p.add(9000)
	s = p.summary()
	assert_eq(s["frames"], 1, "reset 之後照常累計")
	assert_almost_eq(float(s["max_ms"]), 9.0, 1e-9)
	assert_almost_eq(float(s["mean_ms"]), 9.0, 1e-9, "reset 前的總和不能留著")
	assert_eq(s["over_8_3ms"], 1)


# ---- 掉幀（dropped）：以刷新週期 T 為格，只算「落後了而且補不回來」的格數（定義見 perf_log.gd 檔頭）----


func test_jitter_long_then_short_is_not_dropped() -> void:
	# 手機實測：一幀 11～13ms 後面緊跟一幀 4～6ms，合計 ≈ 2T，畫面沒少一格
	var seq: Array = []
	for i in 200:
		seq.append_array([11000, 5600, 8300, 13000, 3700, 8333])
	var s := _fed(seq).summary()
	assert_gt(int(s["over_12ms"]), 0, "舊的 >12ms 會把它算成卡頓")
	assert_eq(s["dropped"], 0, "一長一短不算掉幀")


func test_one_missed_refresh_is_one_drop() -> void:
	assert_eq(_dropped(_steady(20) + [8333, 16667, 8333] + _steady(20)), 1)


func test_three_missed_refreshes() -> void:
	assert_eq(_dropped(_steady(20) + [33333] + _steady(20)), 3, "33.3ms ＝ 4 格裡只有 1 格是新畫面")


func test_queue_refill_after_stall_counts_only_what_was_not_recovered() -> void:
	# 卡 57ms 之後 App 連出幾幀短的把佇列補回來（手機實測）：落後 48.7ms 裡補回 ~21ms，畫面真的重複的是 3 格
	assert_eq(_dropped(_steady(20) + [57000, 3000, 3000, 3000, 3000, 6600] + _steady(20)), 3)


func test_long_stall_counted_in_full() -> void:
	# 113.4ms（手機開演前實測的最大一幀）：基準線在待確認期間凍住，不會吃掉一部分
	assert_eq(_dropped(_steady(20) + [113400] + _steady(20)), 13)


func test_60hz_on_120hz_period_drops_every_other_refresh() -> void:
	# 定義：T 是螢幕的刷新週期。60fps 跑在 120Hz 螢幕上 ＝ 每一格新畫面後面都重複一格 → 每幀掉 1 格、
	# dropped_ratio ＝ dropped ÷（frames ＋ dropped）≈ 50%。最後 CONFIRM_FRAMES 幀還在等確認，不算。
	var s := _fed(_repeat(16667, 1000)).summary()
	assert_eq(s["dropped"], 1000 - PerfLog.CONFIRM_FRAMES)
	assert_almost_eq(float(s["dropped_ratio"]), 992.0 / 1992.0, 1e-9)


func test_period_comes_from_caller() -> void:
	# 同一串 60fps，螢幕真的是 60Hz（T=16.67ms）時一格都沒掉
	assert_eq(_dropped(_repeat(16667, 1000), 1000000.0 / 60.0), 0)
	assert_almost_eq(float(PerfLog.new(20000.0).summary()["period_ms"]), 20.0, 1e-9)


func test_free_running_slower_than_refresh_is_counted() -> void:
	# App 跟不上、自己跑 10ms 一幀（不被 vsync 卡住）：每 5 格新畫面要多 1 格 → 每幀約 0.2 格
	var n := _dropped(_repeat(10000, 15000))
	assert_between(n, 2990, 3000)


func _zero_net_jitter() -> Array:
	# 兩兩一組 8333±e（e 最大 3ms），淨落後 0；中間夾三個 3ms／13.67ms 的組
	var seed_state := 12345
	var seq: Array = []
	for i in 7500:
		seed_state = (seed_state * 1103515245 + 12345) % 2147483648
		var e := int(seed_state % 6001) - 3000
		seq.append_array([8333 + e, 8333 - e])
	for i: int in [1000, 5000, 9000]:
		seq[i] = 3000
		seq[i + 1] = 13666
	return seq


func test_long_zero_net_jitter_has_no_drop() -> void:
	assert_eq(_dropped(_zero_net_jitter()), 0)


func test_period_slightly_off_does_not_invent_drops() -> void:
	# S22+ 的「120Hz」實測是 8.351ms（SurfaceFlinger present 時間戳），比 1/120 秒長 0.21%：
	# T 估錯這麼多，基準線要跟著漂，不能每隔幾秒冒一個假掉幀
	var seq := _zero_net_jitter()
	assert_eq(_dropped(seq, T120 * 1.002), 0)
	assert_eq(_dropped(seq, T120 * 0.998), 0)


func test_worst_segments_with_time_and_merge() -> void:
	# 第 1 秒卡 33.3ms（3 格）、0.2 秒後再掉 1 格（同一段，合併）；第 3 秒附近掉 2 格
	var seq := _steady(120) + [33333] + _steady(24) + [16667] + _steady(240) + [25000] + _steady(40)
	var s := _fed(seq).summary()
	assert_eq(s["dropped"], 6)
	var w: Array = s["worst"]
	assert_eq(w.size(), 2)
	assert_eq(w[0]["dropped"], 4, "最多的那段排第一")
	assert_almost_eq(float(w[0]["at_s"]), 120 * 8333 / 1e6, 1e-6, "段落時間 ＝ 開始落後的那一幀的起點（從第一幀算）")
	assert_eq(w[1]["dropped"], 2)
	assert_almost_eq(float(w[1]["at_s"]), (120 * 8333 + 33333 + 24 * 8333 + 16667 + 240 * 8333) / 1e6, 1e-6)


func test_worst_keeps_only_n() -> void:
	var seq: Array = []
	for i in PerfLog.WORST_N + 3:
		seq += _steady(120) + [16667]
	seq += _steady(20)
	var s := _fed(seq).summary()
	assert_eq(s["dropped"], PerfLog.WORST_N + 3)
	assert_eq((s["worst"] as Array).size(), PerfLog.WORST_N)


func _repeat(v: int, n: int) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(v)
	return a


# ---- 釘住已知邊界（記錄現況，不是想要的行為；改演算法導致這些變紅時要回頭改 perf_log.gd 檔頭）----

func test_known_limit_sustained_small_lag_is_absorbed_by_baseline() -> void:
	# 每幀慢 0.3%（8358µs，T＝8333.3）：基準線每幀吃掉差距的 1/BASELINE_FRAMES，lag 追不上 → 算 0 格。
	# 已知的低估範圍是持續落後 < 約 0.42%（T/2/BASELINE_FRAMES ÷ T）。
	# 這條會紅 ＝ 基準線不再吞持續落後（例如 BASELINE_FRAMES 變大／基準線拿掉）：那是改善，要同步改檔頭。
	assert_eq(_dropped(_repeat(8358, 3000)), 0)
	# 對照：慢 1%（8417µs）超過上限，偵測得到（約每 100 幀 1 格）→ 證明上一條是被吞掉，不是偵測壞了。
	assert_between(_dropped(_repeat(8417, 3000)), 20, 30)


func test_known_limit_drop_in_last_confirm_frames_is_not_counted() -> void:
	# 要看到後面 CONFIRM_FRAMES 幀都還落後才確認：序列少於 CONFIRM_FRAMES＋1 幀、或掉幀後不足 CONFIRM_FRAMES 幀就結束，一格都不算。
	# 這條會紅 ＝ 曲末／短序列開始補算未確認的掉幀（改成結尾沖洗 flush）：那是改善，要同步改檔頭。
	assert_eq(_dropped(_repeat(16667, PerfLog.CONFIRM_FRAMES)), 0, "少於 9 幀：視窗沒滿")
	assert_eq(_dropped(_repeat(16667, PerfLog.CONFIRM_FRAMES + 1)), 1, "對照：9 幀視窗滿了就算")
	var tail := PerfLog.CONFIRM_FRAMES - 1
	assert_eq(_dropped(_steady(20) + [16667] + _steady(tail)), 0, "掉幀後只剩 7 幀")
	assert_eq(_dropped(_steady(20) + [16667] + _steady(tail + 1)), 1, "對照：掉幀後 8 幀就確認")
