extends GutTest

# FxNotes.draw_list() 的貼圖清單（把現在的行為釘住）。
# track() 的幾何另見 test_enso_view.gd；這裡驗的是換成貼圖之後的順序、哪張圖、貼在哪。
# 期望值：judge_circle [618,388.5]、note_canvas 195（→ 音符框 y 291～486）、lane_band [494,288,1426,195]、bar_top 289；
# 音符中心 y 388.5、小節線 289–486 列；
# BPM 120、SCROLL 1 → 710.5 px/s（每拍 355.25px，見 test_scroll_model.gd）。沒有 gogo、連段 < 10 → 表情 0（Notes/Normal/0/；規則見 test_fx_notes_face.gd）。

const IMG := SkinLoader.IMG
const Y := 291.0  # 388.5 − 195 / 2（音符框上緣 291.0）


func _notes(body: String, head := "") -> FxNotes:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n" + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var sizes := {IMG + "Bar.png": Vector2i(3, 198)}
	for face in 3:
		for i in 11:
			sizes[IMG + "Notes/Normal/%d/%d.png" % [face, i]] = Vector2i(390 if i == 10 else 195, 195)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var n := FxNotes.new()
	n.setup(c)
	return n


func _list(n: FxNotes, now: float) -> Array[Dictionary]:
	return n.draw_list(FxClock.make(n.ctx.judge, now, 1.0))


## 不含小節線
func _no_bars(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] != IMG + "Bar.png")


func _assert_rect(got: Rect2, want: Rect2, msg: String) -> void:
	assert_true(got.is_equal_approx(want), "%s：%s，應為 %s" % [msg, got, want])


func test_roll_body_then_cap_then_head() -> void:
	# 黃條 0～1.5 秒，now 0：頭在 618、尾在 618 + 1.5 × 710.5 = 1683.75
	var items := _no_bars(_list(_notes("5008,\n"), 0.0))
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]),
			[IMG + "Notes/Normal/0/5.png", IMG + "Notes/Normal/0/6.png", IMG + "Notes/Normal/0/4.png"],
			"身體（5）→ 尾端（6）→ 頭（4），頭在最上面")
	_assert_rect(items[0]["dst"], Rect2(618, Y, 1065.75, 195), "身體從頭拉到尾")
	_assert_rect(items[1]["dst"], Rect2(1683.75, Y, 195, 195), "尾端圖左緣對齊 tail")
	_assert_rect(items[2]["dst"], Rect2(520.5, Y, 195, 195), "頭置中在 618")


func test_bar_line_native_size_below_band_top() -> void:
	# 小節線佔第 289–486 列＝ Bar.png 3×198 原尺寸、上緣 289。
	# 以前是拉成音符帶的 195 高、從 288 起（288–482 列），下緣差 4px
	var bars := _list(_notes("1,\n1,\n"), 0.0).filter(func(it: Dictionary) -> bool: return it["tex"] == IMG + "Bar.png")
	assert_gt(bars.size(), 0, "now 0 有一條小節線在判定圈")
	_assert_rect(bars[0]["dst"], Rect2(618 - 1.5, 289, 3, 198), "第一條：置中在 618、上緣 289、原尺寸")


func test_big_roll_uses_big_sheets() -> void:
	var items := _no_bars(_list(_notes("6008,\n"), 0.0))
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]),
			[IMG + "Notes/Normal/0/8.png", IMG + "Notes/Normal/0/9.png", IMG + "Notes/Normal/0/7.png"])


func test_balloon_before_and_during() -> void:
	# 氣球 0～1.5 秒：還沒到時跟著捲（−0.5 秒：618 + 355.25），進行中停在判定圈；390 寬、圓頭中心對齊 x
	var n := _notes("7008,\n", "BALLOON:5\n")
	var before := _no_bars(_list(n, -0.5))
	assert_eq(before.size(), 1)
	assert_eq(before[0]["tex"], IMG + "Notes/Normal/0/10.png")
	_assert_rect(before[0]["dst"], Rect2(973.25 - 97.5, Y, 390, 195), "還沒到：跟著捲")
	var during := _no_bars(_list(n, 0.5))
	_assert_rect(during[0]["dst"], Rect2(520.5, Y, 390, 195), "進行中：停在判定圈")
	for i in 5:
		n.ctx.judge.hit(0.5, Judge.DON)
	assert_eq(_no_bars(_list(n, 0.5)).size(), 0, "打滿就不畫")


func test_balloon_gone_from_lane_on_first_hit() -> void:
	# 第一下打中（分數 +100）那幀軌道上的氣球就不見，換成上方的彈出物；結束後也不回來
	var n := _notes("7008,\n", "BALLOON:5\n")
	n.ctx.judge.hit(0.5, Judge.DON)
	assert_eq(_no_bars(_list(n, 0.5)).size(), 0, "打了一下就不畫")
	assert_eq(_no_bars(_list(n, 2.0)).size(), 0, "沒打破、結束後也不畫")


func test_balloon_without_count_needs_one_hit() -> void:
	# balloon == 0（#BALLOON 數量不足）當成需要 1 下：打之前照常畫（need 1），第一下打破就換成彈出物
	var n := _notes("7008,\n")
	assert_eq(_no_bars(_list(n, 0.4)).size(), 1)
	var tracked := n.track(0.4).filter(func(it: Dictionary) -> bool: return it["kind"] == FxNotes.Kind.BALLOON)
	assert_eq(tracked.size(), 1)
	assert_eq(int(tracked[0]["need"]), 1)
	n.ctx.judge.hit(0.5, Judge.DON)
	assert_eq(_no_bars(_list(n, 0.5)).size(), 0)


func test_note_sheets_follow_type() -> void:
	# 1 咚 2 咔 3 大咚 4 大咔 → 第 0～3 張；時間晚的先畫（在下層）
	var items := _no_bars(_list(_notes("1234,\n"), 0.0))
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]), [
		IMG + "Notes/Normal/0/3.png", IMG + "Notes/Normal/0/2.png",
		IMG + "Notes/Normal/0/1.png", IMG + "Notes/Normal/0/0.png"])
	var xs := [618.0 + 1.5 * 710.5, 618.0 + 710.5, 618.0 + 355.25, 618.0]
	for i in 4:
		_assert_rect(items[i]["dst"], Rect2(xs[i] - 97.5, Y, 195, 195), "第 %d 筆" % i)


func test_hit_notes_vanish_missed_notes_keep_scrolling() -> void:
	var n := _notes("1111,\n")
	var first := IMG + "Notes/Normal/0/0.png"
	assert_eq(_no_bars(_list(n, 0.0)).size(), 4)
	n.ctx.judge.hit(0.5, Judge.DON)  # 第二顆良
	n.ctx.judge.update(0.3)  # 第一顆過了不可窗（108ms）→ 不可
	var items := _no_bars(_list(n, 0.3))
	assert_eq(items.size(), 3, "良的那顆不畫（飛走了）")
	# 剩：1.5、1.0（晚的先）與不可的 0.0（x＝618 − 0.3 × 710.5 ＝ 404.85）
	_assert_rect(items[2]["dst"], Rect2(404.85 - 97.5, Y, 195, 195), "不可的繼續往左捲")
	assert_eq(items[2]["tex"], first)
	_assert_rect(items[1]["dst"], Rect2(618 + 0.7 * 710.5 - 97.5, Y, 195, 195), "1.0 秒那顆")


func test_order_bars_rolls_balloons_notes() -> void:
	# 同一畫面有小節線、黃條、氣球、音符：小節線 → 黃條 → 氣球 → 音符（音符在最上面）
	# 一小節 16 格（每格 0.125 秒）：黃條 0～0.25、氣球 0.5～0.875、咚 1.0
	var n := _notes("5080700810000000,\n", "BALLOON:3\n")
	var items := _list(n, 0.0)
	var kinds := items.map(func(it: Dictionary) -> String:
		var t: String = it["tex"]
		if t.ends_with("Bar.png"):
			return "bar"
		if t.ends_with("/10.png"):
			return "balloon"
		if t.ends_with("/4.png") or t.ends_with("/5.png") or t.ends_with("/6.png"):
			return "roll"
		return "note")
	var last_rank := -1
	var rank := {"bar": 0, "roll": 1, "balloon": 2, "note": 3}
	for k: String in kinds:
		assert_true(rank[k] >= last_rank, "順序：%s" % [kinds])
		last_rank = rank[k]
	assert_true(kinds.has("bar") and kinds.has("roll") and kinds.has("balloon") and kinds.has("note"),
			"四種都要出現，測試才有意義：%s" % [kinds])
	var bar: Dictionary = items[0]
	assert_eq(bar["tex"], IMG + "Bar.png")
	assert_eq((bar["dst"] as Rect2).size, Vector2(3, 198), "小節線原尺寸 3×198（以前是拉成音符帶的 195 高）")
	assert_eq((bar["dst"] as Rect2).position.y, 289.0, "上緣 bar_top 289（以前 288）")


# 黃條本體變紅：身與尾照這條黃條的打數疊 mod (1, g, g)，g ＝ 1 − 0.2 × 打數，第 5 下起 0（全紅）、
# 之後不恢復；頭不變。尾端綠色比 0.79／0.59／0.39／0.20／0，外框的綠與藍一起降
# （打數 2 時外框 RGB (28,17,17)）。

func _mod(it: Dictionary) -> Color:
	return it.get("mod", Color.WHITE)


func _assert_roll_mod(n: FxNotes, now: float, g: float, msg: String) -> void:
	var items := _no_bars(_list(n, now))
	assert_eq(items.size(), 3, "%s：身、尾、頭" % msg)
	if items.size() != 3:
		return
	assert_true(_mod(items[0]).is_equal_approx(Color(1, g, g)), "%s：身 %s，應為 g=%.1f" % [msg, _mod(items[0]), g])
	assert_true(_mod(items[1]).is_equal_approx(Color(1, g, g)), "%s：尾 %s，應為 g=%.1f" % [msg, _mod(items[1]), g])
	assert_eq(_mod(items[2]), Color.WHITE, "%s：頭不變色" % msg)


func test_roll_reddens_per_hit_and_head_stays() -> void:
	for body: String in ["5008,\n", "6008,\n"]:
		var n := _notes(body)
		for hits in 7:
			_assert_roll_mod(n, 0.5, maxf(1.0 - 0.2 * hits, 0.0), "%s打 %d 下" % [body.strip_edges(), hits])
			n.ctx.judge.hit(0.5, Judge.DON)


func test_roll_red_does_not_recover() -> void:
	# 最後一下之後到尾端捲出畫面都是全紅；打 2 下停住也一直是 0.6
	var n := _notes("5008,\n")
	n.ctx.judge.hit(0.2, Judge.DON)
	n.ctx.judge.hit(0.3, Judge.DON)
	for now in [0.3, 0.8, 1.4, 1.6]:
		_assert_roll_mod(n, now, 0.6, "打 2 下後 %.1f 秒" % now)


func test_roll_red_resets_on_seek() -> void:
	# Judge.seek 清掉打數 → 回到黃色（黃條 0 秒在小節起點上，不會被跳過）
	var n := _notes("5008,\n")
	for i in 5:
		n.ctx.judge.hit(0.2, Judge.DON)
	_assert_roll_mod(n, 0.5, 0.0, "前提：全紅")
	n.ctx.judge.seek(0.0)
	n.reset()
	_assert_roll_mod(n, 0.5, 1.0, "seek 後")
