extends GutTest

# FxLane 的繪製清單（把現在的行為釘住）。
# 期望值：lane [494,276,1426,264]、judge_frame [619,388]、note_canvas 195
# （判定框中心 (619.0,388.0)）
# Go-Go 底：Lane/GoGo.png 原尺寸 1426×219、左上角對齊 lane (494,276)（跟閃色同一張畫布；
# Go-Go 色在 y 288–481）；**加算、不透明度 0.5**；開始的小節線後 9.3 幀（實際時間）才一下子出現、結束的小節線起 4.8 幀線性淡掉。

const BG := SkinLoader.IMG + "Lane/Background_1P.png"
const GOGO := SkinLoader.IMG + "Lane/GoGo.png"
const FRAME := SkinLoader.IMG + "Notes/JudgementFrame.png"
const GOGO_DST := Rect2(494, 276, 1426, 219)
## BPM 120 → 一小節 2 秒；Go-Go 是第 2–3 小節（2.0–6.0 秒）
const CHART := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n1111,\n#GOGOEND\n1111,\n#END\n"
const NO_GOGO := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n1111,\n1111,\n#END\n"
const START := 2.0
const END := 6.0


func _lane(chart := "") -> FxLane:
	var c := FxContext.new()
	c.skin = FakeSkin.new({BG: Vector2i(1426, 264), GOGO: Vector2i(1426, 219), FRAME: Vector2i(195, 195)})
	c.layout = Layout.load_default()
	if not chart.is_empty():
		var parsed := TjaParser.parse(chart)
		assert_eq(parsed.error, "")
		c.judge = Judge.new(parsed.courses["oni"])
	var l := FxLane.new()
	l.setup(c)
	return l


func _clock(gogo: bool) -> FxClock:
	var c := FxClock.make(null, 1.0, 1.0)
	c.gogo = gogo
	return c


## 從 t0（譜面秒）起實際時間第 f 幀的清單
func _at(l: FxLane, t0: float, f: float, speed := 1.0) -> Array[Dictionary]:
	return l.draw_list(FxClock.make(l.ctx.judge, t0 + f / 60.0 * speed, speed))


## 清單裡 Go-Go 底的不透明度；沒有 Go-Go 底回 0
func _gogo_alpha(items: Array[Dictionary]) -> float:
	for it in items:
		if it["tex"] == GOGO:
			return (it["mod"] as Color).a
	return 0.0


func test_plain_lane() -> void:
	var items := _lane().draw_list(_clock(false))
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]), [BG, FRAME])
	assert_eq(items[0]["dst"], Rect2(494, 276, 1426, 264))
	assert_eq(items[1]["dst"], Rect2(521.5, 290.5, 195, 195), "判定框置中在 judge_frame")


func test_gogo_adds_one_layer_between() -> void:
	var items := _lane().draw_list(_clock(true))
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]), [BG, GOGO, FRAME],
			"Go-Go 底疊在軌道底上、判定框下")
	assert_eq(items[1]["dst"], GOGO_DST, "原尺寸、左上角對齊軌道底（不壓扁成音符帶）")
	assert_eq(items[1]["blend"], "add", "加算：G、B 不被壓暗（(92,38,40) ＝ 底 39＋0.5×(110,0,2)）")
	assert_eq(items[1]["mod"], Color(1, 1, 1, 0.5))
	assert_eq(items[0]["dst"], Rect2(494, 276, 1426, 264))
	assert_eq(items[2]["dst"], Rect2(521.5, 290.5, 195, 195))


func test_gogo_base_appears_9_3_frames_after_the_start() -> void:
	var l := _lane(CHART)
	for f in [0, 1, 5, 9]:
		assert_eq(_gogo_alpha(_at(l, START, f)), 0.0, "開始後第 %d 幀還沒有" % f)
	for f in [10, 11, 60]:
		assert_eq(_gogo_alpha(_at(l, START, f)), 0.5, "第 %d 幀起一下子全亮（不淡入）" % f)


func test_onset_is_pinned_between_9_29_and_9_31_frames() -> void:
	# 區間 (9.20, 9.38] 幀、取 9.3：整數幀的取樣擋不住 9.05／9.9 幀，所以取 ±0.01 幀（實際時間）
	var l := _lane(CHART)
	assert_eq(_gogo_alpha(_at(l, START, 9.29)), 0.0, "9.29 幀還沒有")
	assert_eq(_gogo_alpha(_at(l, START, 9.31)), 0.5, "9.31 幀已一下子全亮")


func test_gogo_base_fades_out_linearly_after_the_end() -> void:
	var l := _lane(CHART)
	assert_eq(_gogo_alpha(l.draw_list(FxClock.make(l.ctx.judge, END - 0.001, 1.0))), 0.5, "結束前")
	# 0.5 × (1 − f／4.8)
	var table := {0: 0.5, 1: 0.395833, 2: 0.291667, 3: 0.1875, 4: 0.083333, 5: 0.0, 8: 0.0}
	for f: int in table:
		assert_almost_eq(_gogo_alpha(_at(l, END, f)), table[f], 1e-5, "結束後第 %d 幀" % f)


func test_seek_into_the_middle_is_steady() -> void:
	# seek／A-B：沒有事件、reset 過，直接是穩態（不補播開場的 9.3 幀空白）
	var l := _lane(CHART)
	l.reset()
	assert_eq(_gogo_alpha(l.draw_list(FxClock.make(l.ctx.judge, 4.5, 1.0))), 0.5)


func test_seek_to_3_frames_after_the_end_is_mid_fade() -> void:
	var l := _lane(CHART)
	l.reset()
	assert_almost_eq(_gogo_alpha(_at(l, END, 3)), 0.1875, 1e-5, "照時間算出淡出中的值")


func test_time_going_back_leaves_nothing() -> void:
	var l := _lane(CHART)
	_at(l, END, 2)
	assert_eq(_gogo_alpha(l.draw_list(FxClock.make(l.ctx.judge, 4.0, 1.0))), 0.5, "倒回 Go-Go 中：穩態")
	assert_eq(_gogo_alpha(l.draw_list(FxClock.make(l.ctx.judge, 1.0, 1.0))), 0.0, "倒回 Go-Go 前：沒有")
	assert_eq(_gogo_alpha(_at(l, START, 3)), 0.0, "倒回開始後 3 幀：還沒出現")


func test_half_speed_keeps_real_time() -> void:
	# 照實際時間。照譜面秒的話 0.5 倍速第 10 幀（譜面 5 幀）會還沒出現
	var l := _lane(CHART)
	assert_eq(_gogo_alpha(_at(l, START, 9, 0.5)), 0.0)
	assert_eq(_gogo_alpha(_at(l, START, 10, 0.5)), 0.5)
	assert_almost_eq(_gogo_alpha(_at(l, END, 3, 0.5)), 0.1875, 1e-5)
	assert_eq(_gogo_alpha(_at(l, END, 5, 0.5)), 0.0)


func test_no_gogo_chart_never_draws_gogo() -> void:
	var l := _lane(NO_GOGO)
	var t := 0.0
	while t < 8.0:
		assert_eq(_gogo_alpha(l.draw_list(FxClock.make(l.ctx.judge, t, 1.0))), 0.0, "%.2f 秒" % t)
		t += 0.25
	assert_false((l.ctx.skin as FakeSkin).asked.has(GOGO), "沒有 Go-Go 的譜：連 GoGo.png 都不要")


func test_draw_list_is_pure() -> void:
	var l := _lane(CHART)
	var clock := FxClock.make(l.ctx.judge, END + 2.0 / 60.0, 1.0)
	assert_eq(l.draw_list(clock), l.draw_list(clock))


## 手組時鐘（不靠譜面，才造得出極短的 Go-Go）：開始 start、結束 end（譜面秒）、距開始 f 實際幀、練習速度 speed
func _manual(start: float, end: float, f: float, speed := 1.0) -> FxClock:
	var c := FxClock.new()
	c.speed = speed
	c.now = start + f / 60.0 * speed
	c.real = c.now / speed
	c.gogo_start = start
	c.gogo_end = end
	c.gogo = c.now < end
	if c.gogo:
		c.gogo_end = -INF  # 在 Go-Go 中：結束時間還不知道
	return c


func test_gogo_shorter_than_the_onset_never_draws() -> void:
	# 段長 6 幀（< 9.3）：沒有東西可淡，結束後也不能冒出一段淡出
	var l := _lane()
	for f in [0.0, 3.0, 5.99, 6.0, 7.0, 9.0, 12.0]:
		assert_eq(_gogo_alpha(l.draw_list(_manual(2.0, 2.0 + 6.0 / 60.0, f))), 0.0, "段長 6 幀：第 %.2f 幀沒有底" % f)


func test_gogo_just_longer_than_the_onset_fades_from_full() -> void:
	# 段長 12 幀：9.2 幀沒有、9.4 幀有；結束那一刻 0.5、結束後 1 幀 0.5×(1−1／4.8)
	var l := _lane()
	var end := 2.0 + 12.0 / 60.0
	assert_eq(_gogo_alpha(l.draw_list(_manual(2.0, end, 9.19))), 0.0)
	assert_eq(_gogo_alpha(l.draw_list(_manual(2.0, end, 9.39))), 0.5)
	assert_almost_eq(_gogo_alpha(l.draw_list(_manual(2.0, end, 12.0))), 0.5, 1e-5, "結束那一刻連續")
	assert_almost_eq(_gogo_alpha(l.draw_list(_manual(2.0, end, 13.0))), 0.5 * (1.0 - 1.0 / 4.8), 1e-5)


func test_short_gogo_guard_uses_real_time_at_half_speed() -> void:
	# 譜面長 0.1 秒、0.5 倍速＝實際 12 幀（≥ 9.3）→ 沒被當成短段，結束後 1 幀在淡出中。照譜面秒比的話 0.1 < 0.155 會整段不畫
	var l := _lane()
	assert_almost_eq(_gogo_alpha(l.draw_list(_manual(2.0, 2.1, 12.0 + 1.0, 0.5))), 0.5 * (1.0 - 1.0 / 4.8), 1e-5)
