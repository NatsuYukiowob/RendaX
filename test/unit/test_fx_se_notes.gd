extends GutTest

# 軌道下方的音符名稱列（FxSeNotes.draw_list()）：
# - 字是 SENotes.png 的一列（130×40），格子置中在音符 x、上緣 y 489；
# - 打掉的音符，字跟音符同一幀消失；放過去（不可）的字跟著音符繼續往左捲；
# - 黃條：連打在頭、っ!! 在尾、中間拉 SENotes_Rolling.png（1×40）從頭 x 到尾 x，比字低 1px；
# - 氣球：ふうせん 跟著球頭，進行中停在判定圈，第一下打中就消失。
# 期望值：judge_circle [618,388.5]；BPM 120、SCROLL 1 → 710.5 px/s（355.25 px/拍 × 2 拍/秒）。數值是測試自己的一份。

const IMG := SkinLoader.IMG
const SHEET := IMG + "SENotes.png"
const LINE := IMG + "SENotes_Rolling.png"
const ROW_Y := 489.0
const LINE_Y := 490.0
const JX := 618.0
const PX := 710.5


func _se(body: String, head := "", sizes = null) -> FxSeNotes:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n" + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes if sizes != null else {SHEET: Vector2i(130, 440), LINE: Vector2i(1, 40)})
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var se := FxSeNotes.new()
	se.setup(c)
	return se


func _list(se: FxSeNotes, now: float, speed := 1.0) -> Array[Dictionary]:
	return se.draw_list(FxClock.make(se.ctx.judge, now, speed))


## 第 row 列的字置中在 x
func _glyph(row: int, x: float) -> Dictionary:
	return {"tex": SHEET, "src": Rect2(0, row * 40, 130, 40), "dst": Rect2(x - 65, ROW_Y, 130, 40)}


func _assert_item(got: Dictionary, want: Dictionary, msg: String) -> void:
	assert_eq(got["tex"], want["tex"], msg + " 貼圖")
	if want.has("src"):
		assert_true((got["src"] as Rect2).is_equal_approx(want["src"]), "%s src：%s，應為 %s" % [msg, got["src"], want["src"]])
	assert_true((got["dst"] as Rect2).is_equal_approx(want["dst"]), "%s dst：%s，應為 %s" % [msg, got["dst"], want["dst"]])


func test_glyph_row_and_position() -> void:
	# 咚（0 秒）、咔（1 秒，隔 2 拍）→ ドン（第 0 列）在 618、カッ（第 4 列）在 618 + 710.5
	var items := _list(_se("1020,\n"), 0.0)
	assert_eq(items.size(), 2)
	# 時間晚的先畫（在下層），跟音符一樣
	_assert_item(items[0], _glyph(4, JX + PX), "咔")
	_assert_item(items[1], _glyph(0, JX), "咚")


func test_glyph_scrolls_with_note() -> void:
	var se := _se("1020,\n")
	var items := _list(se, -0.5)
	_assert_item(items[1], _glyph(0, JX + 0.5 * PX), "還沒到的咚在右邊 355.25px")


func test_short_form_in_dense_run() -> void:
	# 16 分三連咚 → ド コ ドン（第 1、2、0 列），各自置中在音符 x（16 分 ＝ 0.125 秒 ＝ 88.8125px）
	var items := _list(_se("1110000000000000,\n"), 0.0)
	assert_eq(items.size(), 3)
	_assert_item(items[0], _glyph(0, JX + 177.625), "ドン")
	_assert_item(items[1], _glyph(2, JX + 88.8125), "コ")
	_assert_item(items[2], _glyph(1, JX), "ド")


func test_roll_line_head_and_tail() -> void:
	# 黃條 0～1.5 秒：線從頭 x 618 拉到尾 x 1698、y 490；連打（第 7 列）在頭、っ!!（第 8 列）在尾，字蓋在線上
	var items := _list(_se("5008,\n"), 0.0)
	assert_eq(items.size(), 3)
	_assert_item(items[0], {"tex": LINE, "dst": Rect2(JX, LINE_Y, 1.5 * PX, 40)}, "延伸線")
	_assert_item(items[1], _glyph(7, JX), "連打")
	_assert_item(items[2], _glyph(8, JX + 1.5 * PX), "っ!!")


func test_roll_keeps_scrolling_past_judge() -> void:
	# 黃條進行中「連打」照樣往左捲過判定圈（不停在判定圈）
	var items := _list(_se("5008,\n"), 0.5)
	_assert_item(items[0], {"tex": LINE, "dst": Rect2(JX - 355.25, LINE_Y, 1065.75, 40)}, "延伸線")
	_assert_item(items[1], _glyph(7, JX - 355.25), "連打")
	_assert_item(items[2], _glyph(8, JX + 710.5), "っ!!")


func test_hit_note_glyph_disappears() -> void:
	var se := _se("1020,\n")
	assert_eq(se.ctx.judge.hit(0.0, Judge.DON), Judge.Hit.GOOD)
	var items := _list(se, 0.0)
	assert_eq(items.size(), 1, "打掉的咚，字同一幀消失")
	_assert_item(items[0], _glyph(4, JX + PX), "咔還在")


func test_missed_note_glyph_keeps_scrolling() -> void:
	var se := _se("1020,\n")
	se.ctx.judge.update(0.2)
	assert_eq(se.ctx.judge.result_of(se.ctx.judge.playlist.notes[0]), Judge.Res.BAD)
	var items := _list(se, 0.2)
	assert_eq(items.size(), 2, "放過去的咚字還在")
	_assert_item(items[1], _glyph(0, JX - 0.2 * PX), "跟著音符往左捲")


func test_balloon_glyph_pinned_then_gone_on_first_hit() -> void:
	var se := _se("7008,\n", "BALLOON:5\n")
	_assert_item(_list(se, -0.5)[0], _glyph(9, JX + 355.25), "還沒到：ふうせん（第 9 列）跟著捲")
	_assert_item(_list(se, 0.5)[0], _glyph(9, JX), "進行中：停在判定圈")
	se.ctx.judge.hit(0.6, Judge.DON)
	assert_eq(_list(se, 0.6).size(), 0, "第一下打中就消失（氣球還沒打破）")


func test_missing_sheet_draws_nothing() -> void:
	var se := _se("1205008000000000,\n", "", {})
	assert_eq(_list(se, 0.0).size(), 0)


func test_missing_line_still_draws_glyphs() -> void:
	var items := _list(_se("5008,\n", "", {SHEET: Vector2i(130, 440)}), 0.0)
	assert_eq(items.map(func(it: Dictionary) -> String: return it["tex"]), [SHEET, SHEET])


func test_same_now_same_list() -> void:
	var se := _se("1110500812000000,\n")
	var a := _list(se, 0.2)
	var b := _list(se, 0.2)
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_eq(a[i], b[i], "第 %d 筆" % i)


func test_practice_speed_does_not_change_positions() -> void:
	# 位置跟譜面時間走：同一個譜面秒，練習 0.5 倍的清單跟 1.0 倍一樣
	var se := _se("1110500812000000,\n")
	assert_eq(_list(se, 0.3, 0.5), _list(se, 0.3, 1.0))


func test_scroll_speed_mult_moves_glyph_with_note() -> void:
	# 捲動倍率（ctx.speed_mult，玩家的 HS）改了，字跟著音符走：0.5 秒後到的咚，1 倍在右邊 355.25px、2 倍在 710.5px。
	# 先用 1 倍畫過一次再改，倍率要在半途換也跟得上（FxNotes 會照倍率重建剔除表）
	var se := _se("1,\n")
	_assert_item(_list(se, -0.5)[0], _glyph(0, JX + 0.5 * PX), "1 倍")
	se.ctx.speed_mult = 2.0
	var items := _list(se, -0.5)
	assert_eq(items.size(), 1)
	_assert_item(items[0], _glyph(0, JX + 0.5 * PX * 2.0), "2 倍")
	var notes := FxNotes.new()
	notes.setup(se.ctx)
	var note_x := float(notes.track(-0.5).filter(func(it: Dictionary) -> bool: return it["kind"] == FxNotes.Kind.NOTE)[0]["x"])
	assert_almost_eq(note_x, JX + 0.5 * PX * 2.0, 0.001, "音符本身也在 2 倍的位置（字在它正下方）")


func test_rewind_draws_fresh() -> void:
	# 時間倒退：清單跟新開的一樣（不留後面時間的殘影）。注意這條靠的是 FxNotes.track() 自己在時間倒退時重掃，
	# 不是 reset()：reset() 換成空函式它照樣綠，reset 有沒有做事看下一條
	var body := "1111,1111,\n"
	var fresh := _list(_se(body), 0.0)
	var se := _se(body)
	_list(se, 3.0)
	se.reset()
	assert_eq(_list(se, 0.0), fresh)


func test_reset_clears_the_track_state() -> void:
	# reset() 要真的轉給內部的 FxNotes（讓它下一次 track() 用新的 now 重建剔除表）
	var se := _se("1111,1111,\n")
	_list(se, 3.0)
	assert_ne(se._track._culler_rev, -1, "前提：畫過一次，剔除表已建")
	se.reset()
	assert_eq(se._track._culler_rev, -1, "reset 之後剔除表標成要重建")


func test_branch_switch_recomputes_kinds() -> void:
	# 分岐換路線 → playlist 換一批音符，字要照新音符重算（N：四分音符全ドン；M：16 分三連 → ド コ ドン）
	var branch := "#BRANCHSTART p,50,100\n#N\n1000100010001000,\n#E\n1000100010001000,\n#M\n1110000000000000,\n#BRANCHEND\n"
	var se := _se(branch)
	assert_eq(_list(se, 0.0).map(func(it: Dictionary) -> Rect2: return it["src"]),
			[Rect2(0, 0, 130, 40), Rect2(0, 0, 130, 40), Rect2(0, 0, 130, 40), Rect2(0, 0, 130, 40)])
	se.ctx.judge.playlist.switch("M", -1.0)
	assert_eq(_list(se, 0.0).map(func(it: Dictionary) -> Rect2: return it["src"]),
			[Rect2(0, 0, 130, 40), Rect2(0, 80, 130, 40), Rect2(0, 40, 130, 40)])
