extends GutTest

# 畫面可見範圍：判定點 621（layout.json），左界多留一個大音符半徑、右界多留一個畫布寬
const JX := 621.0
const LEFT := 621.0 - 80.0
const RIGHT := 1920.0 + 195.0


## Culler 只讀 time／bpm／scroll／end_time，所以測試自備最小項目，不綁 TjaChart
class Item:
	var time: float
	var bpm: float
	var scroll: float
	var end_time: float

	func _init(t: float, b := 120.0, s := 1.0, e := -1.0) -> void:
		time = t
		bpm = b
		scroll = s
		end_time = e


func _culler(items: Array) -> ScrollModel.Culler:
	return ScrollModel.Culler.new(items, JX, LEFT, RIGHT, 1.0)


func test_x_at_judge_point() -> void:
	assert_almost_eq(ScrollModel.x_at(JX, 10.0, 10.0, 160.0, 1.0, 1.0), JX, 1e-6)


func test_x_one_beat_ahead_is_px_per_beat() -> void:
	# BPM 120：一拍 0.5 秒 → 提前 0.5 秒的音符離判定點剛好 PX_PER_BEAT
	var x := ScrollModel.x_at(JX, 10.5, 10.0, 120.0, 1.0, 1.0)
	assert_almost_eq(x - JX, ScrollModel.PX_PER_BEAT, 1e-4)


func test_one_beat_ahead_position() -> void:
	# 每拍 355.25px（SCROLL 0.5：355.249、1.0：355.247）。期望值照抄一份，不引用常數
	var x := ScrollModel.x_at(JX, 10.5, 10.0, 120.0, 1.0, 1.0)
	assert_almost_eq(x - JX, 355.25, 1e-4)
	# BPM 220、SCROLL 0.5：每秒 651.29px
	assert_almost_eq(ScrollModel.speed_of(220.0, 0.5, 1.0), 651.2917, 1e-3)


func test_x_uses_per_note_bpm_scroll() -> void:
	var a := ScrollModel.x_at(JX, 11.0, 10.0, 160.0, 1.0, 1.0) - JX
	var b := ScrollModel.x_at(JX, 11.0, 10.0, 160.0, 2.0, 1.0) - JX
	assert_almost_eq(b, a * 2.0, 1e-6)
	var c := ScrollModel.x_at(JX, 11.0, 10.0, 320.0, 1.0, 1.0) - JX
	assert_almost_eq(c, a * 2.0, 1e-6)


func test_speed_mult_scales_distance() -> void:
	var a := ScrollModel.x_at(JX, 11.0, 10.0, 160.0, 1.0, 1.0) - JX
	var b := ScrollModel.x_at(JX, 11.0, 10.0, 160.0, 1.0, 1.5) - JX
	assert_almost_eq(b, a * 1.5, 1e-6)


func test_lead_time() -> void:
	# BPM 160 scroll 1 → 947.33 px/s（每拍 355.25）；從 x=1920 到判定點
	assert_almost_eq(ScrollModel.lead_time(JX, 1920.0, 160.0, 1.0, 1.0), (1920.0 - JX) / (160.0 / 60.0 * 355.25), 1e-6)
	assert_eq(ScrollModel.lead_time(JX, 1920.0, 160.0, 0.0, 1.0), INF)


func test_visible_notes_uniform() -> void:
	# 1000 顆間隔 0.1 秒、BPM 160 等速 → 可見窗約 1.64 秒，只該有十幾顆
	var items: Array = []
	for i in 1000:
		items.append(Item.new(i * 0.1, 160.0))
	var c := _culler(items)
	c.rebuild(0.0)
	var vis := c.at(0.0)
	assert_gt(vis.size(), 0)
	assert_lt(vis.size(), 60)
	for idx in vis:
		var x := ScrollModel.x_at(JX, items[idx].time, 0.0, 160.0, 1.0, 1.0)
		assert_between(x, LEFT, RIGHT, "可見音符的 x 要在範圍內")


func test_visible_returns_sorted_indices() -> void:
	var items: Array = []
	for i in 50:
		items.append(Item.new(i * 0.2, 160.0))
	var c := _culler(items)
	c.rebuild(0.0)
	var vis := c.at(0.0)
	for i in range(1, vis.size()):
		assert_lt(vis[i - 1], vis[i], "索引要遞增，EnsoView 才能反向畫")


func test_visible_scroll_zero() -> void:
	# #SCROLL 0 的音符永遠停在畫面上
	var c := _culler([Item.new(10.0, 120.0, 0.0)])
	c.rebuild(0.0)
	assert_eq(c.at(0.0), PackedInt32Array([0]))
	assert_eq(c.at(500.0), PackedInt32Array([0]))


func test_visible_mixed_scroll() -> void:
	# notes[0] SCROLL 2（快、晚進場）、notes[1] SCROLL 0.25（慢、早進場）
	# → now=7 時只有 1 可見。可見集合不是連續區間，不可用二分。
	var items := [Item.new(10.0, 120.0, 2.0), Item.new(12.0, 120.0, 0.25)]
	var c := _culler(items)
	c.rebuild(7.0)
	var vis := c.at(7.0)
	assert_has(vis, 1)
	assert_does_not_have(vis, 0)


func test_visible_negative_scroll() -> void:
	# SCROLL 為負 → 音符從判定點左邊進場，仍要算可見
	var c := _culler([Item.new(10.0, 120.0, -1.0)])
	c.rebuild(10.5)
	assert_eq(c.at(10.5), PackedInt32Array([0]))
	assert_lt(ScrollModel.x_at(JX, 10.0, 9.0, 120.0, -1.0, 1.0), JX)


func test_visible_long_roll() -> void:
	# 30 秒的黃條：now 在中間，頭已出左界、尾還在右界外 → 仍要畫
	var c := _culler([Item.new(10.0, 120.0, 1.0, 40.0)])
	c.rebuild(25.0)
	assert_eq(c.at(25.0), PackedInt32Array([0]))
	assert_lt(ScrollModel.x_at(JX, 10.0, 25.0, 120.0, 1.0, 1.0), LEFT)
	assert_gt(ScrollModel.x_at(JX, 40.0, 25.0, 120.0, 1.0, 1.0), RIGHT)


func test_barlines_time_going_backwards() -> void:
	# 負 #DELAY 會讓小節時間倒退→ Culler 不假設輸入有序
	var items := [Item.new(10.0), Item.new(12.0), Item.new(11.5), Item.new(14.0)]
	var c := _culler(items)
	c.rebuild(11.5)
	assert_eq(c.at(11.5), PackedInt32Array([1, 2]), "倒退的第 3 項與第 2 項都要在")


func test_at_advances_without_rebuild() -> void:
	# 每幀只呼叫 at()：游標往前推、過期的要掉出來
	var items: Array = []
	for i in 100:
		items.append(Item.new(i * 0.5, 120.0))
	var c := _culler(items)
	c.rebuild(0.0)
	var first := c.at(0.0)
	var later := c.at(20.0)
	assert_does_not_have(later, first[0])
	assert_gt(later.size(), 0)
	for idx in later:
		assert_between(ScrollModel.x_at(JX, items[idx].time, 20.0, 120.0, 1.0, 1.0), LEFT, RIGHT)


func test_rebuild_after_seek_backwards() -> void:
	var items: Array = []
	for i in 100:
		items.append(Item.new(i * 0.5, 120.0))
	var c := _culler(items)
	c.rebuild(0.0)
	var _advance := c.at(20.0)
	c.rebuild(0.0)
	assert_eq(c.at(0.0), PackedInt32Array([0, 1, 2, 3, 4]))


func test_culler_accepts_chart_notes_and_bars() -> void:
	# TjaChart.Bar 沒有 end_time、Note 有 → 兩種都要吃得下
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\n#START\n1111,\n5008,\n#END\n")
	var path: TjaChart.Path = chart.courses["oni"].paths["N"]
	var bars := _culler(path.bars)
	bars.rebuild(0.0)
	assert_gt(bars.at(0.0).size(), 0, "小節線")
	var notes := _culler(path.notes)
	notes.rebuild(0.0)
	assert_gt(notes.at(0.0).size(), 0, "音符")


func test_span_covers_head_and_tail() -> void:
	# 黃條：t_in 由頭決定、t_out 由尾決定（尾用頭的 bpm／scroll）
	var sp := ScrollModel.span(10.0, 40.0, 120.0, 1.0, 1.0, JX, LEFT, RIGHT)
	var head := ScrollModel.span(10.0, -1.0, 120.0, 1.0, 1.0, JX, LEFT, RIGHT)
	var tail := ScrollModel.span(40.0, -1.0, 120.0, 1.0, 1.0, JX, LEFT, RIGHT)
	assert_almost_eq(sp.x, head.x, 1e-6)
	assert_almost_eq(sp.y, tail.y, 1e-6)


func test_span_zero_speed_is_infinite() -> void:
	var sp := ScrollModel.span(10.0, -1.0, 120.0, 0.0, 1.0, JX, LEFT, RIGHT)
	assert_eq(sp.x, -INF)
	assert_eq(sp.y, INF)
