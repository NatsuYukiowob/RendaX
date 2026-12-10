extends GutTest

# 飛行音符、到達魂槽的閃光、大音符煙火。逐幀表（60fps）。
# 幀號 f：事件那一幀（音符從判定圈消失）＝ 0。下面的表是測試自己的一份，不讀元件的常數。

const FLY := SkinLoader.IMG + "Notes/Flying/"
const FLUSH := SkinLoader.IMG + "Effects/Note_Flush.png"
const SOUL := SkinLoader.IMG + "Effects/Soul_Explosion.png"
const FIREWORKS := SkinLoader.IMG + "Effects/FireWorks.png"
const DT := 1.0 / 60.0

## 音符中心：第 f 幀（f＝1..30）在 PATH[f − 1]（第 23、24 步是內插）
const PATH := [
	Vector2(641, 339), Vector2(666, 297), Vector2(695, 257), Vector2(726, 220), Vector2(759, 184),
	Vector2(795, 150), Vector2(832, 119), Vector2(871, 90), Vector2(912, 64), Vector2(955, 41),
	Vector2(999, 21), Vector2(1045, 4), Vector2(1092, -9), Vector2(1140, -19), Vector2(1188, -26),
	Vector2(1237, -29), Vector2(1286, -30), Vector2(1334, -28), Vector2(1382, -22), Vector2(1430, -14),
	Vector2(1477, -2), Vector2(1525, 14), Vector2(1570, 32), Vector2(1614, 54), Vector2(1656, 79),
	Vector2(1696, 107), Vector2(1734, 138), Vector2(1770, 171), Vector2(1805, 206), Vector2(1836, 243),
]
## 路徑的判定圈（layout.json 的 judge_circle＝音符中心 (618,388.5)）
const JUDGE_AT := Vector2(618, 388.5)
## 魂（layout.json 的 soul_target）
const SOUL_AT := Vector2(1836, 243)
## 第 30 幀到達；到達後第 n 幀＝f 30＋n
const ARRIVE := 30
## 花：到達後第 1–2 幀小格（8 瓣）原尺寸、第 3–18 幀大格（12 瓣），第 19 幀起沒有
const SOUL_SMALL_N := [1, 2]
const SOUL_BIG_N0 := 3
const SOUL_BIG_N1 := 18
## 大格的縮放（到達後第 n 幀 → 縮放）：頭、中、尾
const SOUL_BIG_SCALE := {3: 0.81, 12: 0.98, 18: 1.42}
## 音符畫到到達後第 9 幀；白盤（Note_Flush）第 2–17 幀
const NOTE_LAST_N := 9
const FLUSH_N0 := 2
const FLUSH_N1 := 17
## 煙火：釘在第 e 步的位置，第 e＋3 幀出第 0 格，13 格
const FW_STEPS := [2, 5, 7, 10, 12, 15, 17, 20, 22, 25, 27]


func _fx(sizes: Variant = null, layout: Layout = null) -> FxFlyingNotes:
	if sizes == null:
		sizes = {FLY + "0.png": Vector2i(195, 195), FLY + "1.png": Vector2i(195, 195),
				FLY + "2.png": Vector2i(195, 195), FLY + "3.png": Vector2i(195, 195),
				FLUSH: Vector2i(390, 195), SOUL: Vector2i(448, 224), FIREWORKS: Vector2i(3328, 256)}
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = layout if layout != null else Layout.load_default()
	var fx := FxFlyingNotes.new()
	fx.setup(c)
	return fx


func _hit(t: float, big := false, kind := Judge.DON) -> Dictionary:
	return {"type": &"hit", "t": t, "res": Judge.Res.GOOD, "big": big, "kind": kind, "note": null}


func _roll(t: float, kind: int) -> Dictionary:
	return {"type": &"roll_hit", "t": t, "kind": kind, "count": 1, "note": null}


func _at(fx: FxFlyingNotes, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func _of(items: Array[Dictionary], tex: String) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == tex)


## 這一幀的飛行音符（不分顏色）
func _notes(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return (it["tex"] as String).begins_with(FLY))


func test_launch_on_frame_after_event() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0))
	assert_eq(_notes(_at(fx, 1.0, 0)).size(), 0, "事件那一幀（音符剛離開判定圈）哪裡都沒有音符")
	var n := _notes(_at(fx, 1.0, 1))
	assert_eq(n.size(), 1, "下一幀出現")
	assert_eq(n[0]["tex"], FLY + "0.png", "小咚")
	var d: Rect2 = n[0]["dst"]
	assert_eq(d.size, Vector2(195, 195), "原尺寸")
	assert_almost_eq(d.get_center().x, PATH[0].x, 2.0, "第一步 (641,339)")
	assert_almost_eq(d.get_center().y, PATH[0].y, 2.0)


func test_every_step_follows_reference() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0))
	for s in PATH.size():
		var n := _notes(_at(fx, 1.0, s + 1))
		assert_eq(n.size(), 1, "第 %d 幀" % (s + 1))
		var c: Vector2 = (n[0]["dst"] as Rect2).get_center()
		assert_almost_eq(c.x, PATH[s].x, 0.5, "第 %d 步 x" % s)
		assert_almost_eq(c.y, PATH[s].y, 0.5, "第 %d 步 y（中段中心在畫面上緣外也照表）" % s)


func test_arrives_at_soul_target() -> void:
	assert_eq(Layout.load_default().point("soul_target"), SOUL_AT, "layout.json 的 soul_target 是魂中心")
	var fx := _fx()
	fx.on_event(_hit(1.0))
	var before: Vector2 = (_notes(_at(fx, 1.0, ARRIVE - 1))[0]["dst"] as Rect2).get_center()
	assert_gt(before.distance_to(SOUL_AT), 40.0, "第 29 幀還在路上")
	for f in range(ARRIVE, ARRIVE + NOTE_LAST_N + 1):
		var n := _notes(_at(fx, 1.0, f))
		assert_eq(n.size(), 1, "第 %d 幀停在魂上" % f)
		assert_almost_eq((n[0]["dst"] as Rect2).get_center().x, SOUL_AT.x, 0.01, "第 %d 幀" % f)
		assert_almost_eq((n[0]["dst"] as Rect2).get_center().y, SOUL_AT.y, 0.01, "第 %d 幀" % f)
	assert_eq(_notes(_at(fx, 1.0, ARRIVE + NOTE_LAST_N + 1)).size(), 0, "白到底之後音符拿掉，只剩白盤")


func test_note_turns_yellow_on_arrival() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0))
	assert_eq(_notes(_at(fx, 1.0, ARRIVE))[0].get("mod", Color.WHITE), Color.WHITE, "到達那一幀原色")
	var m: Color = _notes(_at(fx, 1.0, ARRIVE + 1))[0]["mod"]
	assert_eq([m.r, m.g], [1.0, 1.0], "乘黃色（米色邊變黃）")
	assert_almost_eq(m.b, 0.10, 0.02, "到達後第 1 幀藍色分量 ≈0.10")


func test_soul_flash_cells_and_length() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0))
	for n in range(0, SOUL_BIG_N1 + 3):
		var s := _of(_at(fx, 1.0, ARRIVE + n), SOUL)
		if n in SOUL_SMALL_N:
			assert_eq(s.size(), 1, "到達後第 %d 幀小花" % n)
			assert_eq(s[0]["src"], Rect2(0, 0, 224, 224), "小格（8 瓣）")
			assert_eq(s[0]["dst"], Rect2(SOUL_AT - Vector2(112, 112), Vector2(224, 224)), "原尺寸、以魂為中心")
		elif n >= SOUL_BIG_N0 and n <= SOUL_BIG_N1:
			assert_eq(s.size(), 1, "到達後第 %d 幀大花" % n)
			assert_eq(s[0]["src"], Rect2(224, 0, 224, 224), "大格（12 瓣）")
			var d: Rect2 = s[0]["dst"]
			assert_almost_eq(d.get_center().x, SOUL_AT.x, 0.01)
			assert_almost_eq(d.get_center().y, SOUL_AT.y, 0.01)
			if SOUL_BIG_SCALE.has(n):
				assert_almost_eq(d.size.x, 224.0 * SOUL_BIG_SCALE[n], 0.5, "到達後第 %d 幀縮放" % n)
		else:
			assert_eq(s.size(), 0, "到達後第 %d 幀沒有花" % n)


func test_flush_frames() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, true))
	for n in range(0, FLUSH_N1 + 3):
		var w := _of(_at(fx, 1.0, ARRIVE + n), FLUSH)
		if n >= FLUSH_N0 and n <= FLUSH_N1:
			assert_eq(w.size(), 1, "到達後第 %d 幀有白盤" % n)
			assert_eq(w[0]["src"], Rect2(195, 0, 195, 195), "大音符用 Note_Flush 第 1 格")
		else:
			assert_eq(w.size(), 0, "到達後第 %d 幀沒有白盤" % n)
	assert_eq(_at(fx, 1.0, ARRIVE + SOUL_BIG_N1 + 1).size(), 0, "全部演完")


func test_fireworks_only_for_big_and_pinned_to_path() -> void:
	var small := _fx()
	small.on_event(_hit(1.0))
	for f in ARRIVE + 20:
		assert_eq(_of(_at(small, 1.0, f), FIREWORKS).size(), 0, "小音符第 %d 幀沒有煙火" % f)
	var fx := _fx()
	fx.on_event(_hit(1.0, true))
	assert_eq(_of(_at(fx, 1.0, 4), FIREWORKS).size(), 0, "第 4 幀還沒有")
	# 第 10 幀：第 2 步那團第 5 格、第 5 步那團第 2 格、第 7 步那團第 0 格
	var fw := _of(_at(fx, 1.0, 10), FIREWORKS)
	assert_eq(fw.size(), 3)
	var want := {2: 5, 5: 2, 7: 0}
	for it in fw:
		assert_eq(it["blend"], "add")
		var c: Vector2 = (it["dst"] as Rect2).get_center()
		var hit_step := -1
		for s: int in want:
			if c.distance_to(PATH[s]) < 0.5:
				hit_step = s
		assert_ne(hit_step, -1, "煙火中心 %s 要在路徑表的某一步" % c)
		if hit_step >= 0:
			assert_eq(it["src"], Rect2(want[hit_step] * 256, 0, 256, 256), "第 %d 步那團的格" % hit_step)
	# 每一團：第 e＋3 幀第 0 格、第 e＋15 幀第 12 格，中心都在第 e 步；前一幀與之後一幀沒有這一團
	for e: int in FW_STEPS:
		for c: int in [0, 6, 12]:
			var at := _of(_at(fx, 1.0, e + 3 + c), FIREWORKS).filter(
					func(it: Dictionary) -> bool: return (it["dst"] as Rect2).get_center().distance_to(PATH[e]) < 0.5)
			assert_eq(at.size(), 1, "第 %d 步那團在第 %d 幀" % [e, e + 3 + c])
			if at.size() == 1:
				assert_eq(at[0]["src"], Rect2(c * 256, 0, 256, 256), "第 %d 步那團第 %d 格" % [e, c])
				assert_eq((at[0]["dst"] as Rect2).size, Vector2(256, 256), "原尺寸")
		for f: int in [e + 2, e + 16]:
			var none := _of(_at(fx, 1.0, f), FIREWORKS).filter(
					func(it: Dictionary) -> bool: return (it["dst"] as Rect2).get_center().distance_to(PATH[e]) < 0.5)
			assert_eq(none.size(), 0, "第 %d 步那團第 %d 幀不在" % [e, f])
	var steps := {}
	for f in ARRIVE + 20:
		for it in _of(_at(fx, 1.0, f), FIREWORKS):
			for s in PATH.size():
				if (it["dst"] as Rect2).get_center().distance_to(PATH[s]) < 0.5:
					steps[s] = true
	var got_steps := steps.keys()
	got_steps.sort()
	assert_eq(got_steps, FW_STEPS, "只有這幾步放煙火")
	var last: int = FW_STEPS[-1] + 3 + 12
	assert_gt(_of(_at(fx, 1.0, last), FIREWORKS).size(), 0, "最後一團第 %d 幀放到第 12 格" % last)
	assert_eq(_of(_at(fx, 1.0, last + 1), FIREWORKS).size(), 0)


func test_big_notes_use_big_sprites() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, true, Judge.DON))
	fx.on_event(_hit(1.0, true, Judge.KA))
	var n := _notes(_at(fx, 1.0, 5))
	assert_eq(n.map(func(it: Dictionary) -> String: return it["tex"]), [FLY + "2.png", FLY + "3.png"])


func test_roll_hit_color_follows_kind() -> void:
	var fx := _fx()
	fx.on_event(_roll(1.0, Judge.KA))
	fx.on_event(_roll(1.0 + 2 * DT, Judge.DON))
	var n := _notes(_at(fx, 1.0, 5))
	assert_eq(n.size(), 2, "黃條每一下各飛一顆")
	assert_eq(n[0]["tex"], FLY + "1.png", "按咔 → 藍")
	assert_eq(n[1]["tex"], FLY + "0.png", "按咚 → 紅")
	assert_eq(_of(_at(fx, 1.0, 10), FIREWORKS).size(), 0, "黃條不放煙火")


func test_two_hits_in_one_frame_fly_two_notes() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, false, Judge.DON))
	fx.on_event(_hit(1.0, false, Judge.KA))
	var n := _notes(_at(fx, 1.0, 3))
	assert_eq(n.size(), 2, "同一幀兩顆都飛")
	assert_eq(n.map(func(it: Dictionary) -> String: return it["tex"]), [FLY + "0.png", FLY + "1.png"])


func test_ignores_other_events() -> void:
	var fx := _fx()
	fx.on_event({"type": &"bad", "t": 1.0, "passed": false, "note": null})
	fx.on_event({"type": &"balloon_hit", "t": 1.0, "count": 1, "need": 5, "note": null})
	fx.on_event({"type": &"input", "t": 1.0, "side": 0, "outer": false})
	assert_eq(_at(fx, 1.0, 5).size(), 0)


func test_real_time_under_practice_speed() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, true))
	for f in [0, 1, 8, 16, 30, 33, 40, 48, 49]:
		assert_eq(_at(fx, 1.0, f, 0.5), _at(fx, 1.0, f, 1.0), "0.5 倍速第 %d 幀（實際時間）跟原速一樣" % f)
	assert_eq(_at(fx, 1.0, ARRIVE + SOUL_BIG_N1 + 1, 0.5).size(), 0, "實際 49 幀後演完")


func test_reset_clears() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, true))
	assert_gt(_at(fx, 1.0, 10).size(), 0)
	fx.reset()
	for f in [1, 10, 35]:
		assert_eq(_at(fx, 1.0, f).size(), 0, "reset 後第 %d 幀不留殘影" % f)


func test_missing_textures_draw_nothing_without_error() -> void:
	var fx := _fx({})
	fx.on_event(_hit(1.0, true))
	fx.on_event(_roll(1.0, Judge.KA))
	for f in [0, 1, 10, 31, 35, 45]:
		assert_eq(_at(fx, 1.0, f).size(), 0, "皮膚全缺：第 %d 幀不畫" % f)
	# 只有飛行音符的圖：照飛、到達後的白盤／花／煙火略過
	var only := _fx({FLY + "2.png": Vector2i(195, 195)})
	only.on_event(_hit(1.0, true))
	assert_eq(_at(only, 1.0, 10).size(), 1)
	assert_eq(_at(only, 1.0, ARRIVE + 5).size(), 1)
	assert_eq(_at(only, 1.0, ARRIVE + 12).size(), 0)


func test_same_now_twice_same_list() -> void:
	var fx := _fx()
	fx.on_event(_hit(1.0, true))
	fx.on_event(_roll(1.0 + 3 * DT, Judge.KA))
	for f in [2, 12, 33, 40]:
		var clock := FxClock.make(null, 1.0 + f * DT, 1.0)
		assert_eq(fx.draw_list(clock), fx.draw_list(clock), "第 %d 幀同一個 now 兩次一樣" % f)


func test_flush_and_flower_keyframes() -> void:
	# 頭尾：白盤到達後第 9 幀 0.96、第 17 幀 0.14；大花第 3 幀黃 (1, 0.85, 0) 不透明、第 18 幀紅 (1, 0.2, 0) α 0.13；小花白
	var fx := _fx()
	fx.on_event(_hit(1.0))
	var keys := {9: 0.96, 17: 0.14}
	for n: int in keys:
		var w: Color = _of(_at(fx, 1.0, ARRIVE + n), FLUSH)[0]["mod"]
		assert_almost_eq(w.a, float(keys[n]), 0.005, "到達後第 %d 幀白盤 α" % n)
		assert_eq([w.r, w.g, w.b], [1.0, 1.0, 1.0], "白盤是白的")
	assert_eq(_of(_at(fx, 1.0, ARRIVE + 1), SOUL)[0].get("mod", Color.WHITE), Color.WHITE, "小花白、不透明")
	var head: Color = _of(_at(fx, 1.0, ARRIVE + 3), SOUL)[0]["mod"]
	var tail: Color = _of(_at(fx, 1.0, ARRIVE + 18), SOUL)[0]["mod"]
	for pair in [[head, Color(1, 0.85, 0, 1), 3], [tail, Color(1, 0.2, 0, 0.13), 18]]:
		var got: Color = pair[0]
		var want: Color = pair[1]
		for ch in 4:
			assert_almost_eq(got[ch], want[ch], 0.005, "到達後第 %d 幀大花色的第 %d 個分量" % [pair[2], ch])


func test_path_follows_moved_judge_circle() -> void:
	# layout 的起點改了：第 s 步挪 (1 − (s＋1)／30)，終點不動
	var fx := _fx()
	var moved := Vector2(600, 400)
	fx.ctx.layout.values["judge_circle"] = [moved.x, moved.y]
	fx.on_event(_hit(1.0, true))
	for s: int in [0, 15, 29]:
		var c: Vector2 = (_notes(_at(fx, 1.0, s + 1))[0]["dst"] as Rect2).get_center()
		var want: Vector2 = PATH[s] + (moved - JUDGE_AT) * (1.0 - (s + 1) / 30.0)
		assert_almost_eq(c.x, want.x, 0.01, "第 %d 步 x" % s)
		assert_almost_eq(c.y, want.y, 0.01, "第 %d 步 y" % s)
	var fw: Vector2 = (_of(_at(fx, 1.0, 5), FIREWORKS)[0]["dst"] as Rect2).get_center()
	assert_almost_eq(fw.x, PATH[2].x + (moved.x - JUDGE_AT.x) * 27.0 / 30.0, 0.01, "煙火跟著挪")
	assert_almost_eq(fw.y, PATH[2].y + (moved.y - JUDGE_AT.y) * 27.0 / 30.0, 0.01)


func test_missing_soul_target_reports_and_uses_measured_soul() -> void:
	# layout.json 少了 soul_target：報一次錯，照魂 (1836,243) 飛（不可以默默飛向原點）
	var l := Layout.load_default()
	l.values.erase("soul_target")
	var fx := _fx(null, l)
	assert_push_error("soul_target")
	fx.on_event(_hit(1.0))
	for f in [10, 20, 40]:
		_at(fx, 1.0, f)
	assert_push_error_count(1, "setup 時報一次，畫的時候不再報")
	var end: Vector2 = (_notes(_at(fx, 1.0, ARRIVE))[0]["dst"] as Rect2).get_center()
	assert_eq(end, SOUL_AT, "停在魂")
	var mid: Vector2 = (_notes(_at(fx, 1.0, 16))[0]["dst"] as Rect2).get_center()
	assert_eq(mid, PATH[15], "路徑照原表")


func test_dense_roll_keeps_live_notes_and_stays_bounded() -> void:
	# 手機上長黃條不能讓清單無限長，也不能丟掉還在飛的。速率：每實際秒 60 下（一幀一下）連打 10 秒（600 下），
	# 遠長於一顆的壽命（第 0–48 幀，49 幀）。最後一下之後一幀：第 1–48 幀的 48 顆都還在演，一顆都不能丟——
	# 第 1–39 幀的音符 39 顆、到達後第 1–18 幀（第 31–48 幀）的花 18 朵、第 2–17 幀的白盤 16 個；
	# 記住的顆數不超過兩倍的活著的量（128），600 下不可以全留著
	var fx := _fx()
	var n := 600
	for i in n:
		fx.on_event(_roll(1.0 + i * DT, Judge.KA if i % 2 == 1 else Judge.DON))
	var t_last := 1.0 + (n - 1) * DT
	var items := _at(fx, t_last, 1)
	var notes := _notes(items)
	assert_eq(notes.size(), 39, "第 1–39 幀的 39 顆音符都在")
	assert_eq(_of(items, SOUL).size(), 18, "到達後第 1–18 幀的花都在（最老的第 48 幀那顆也在）")
	assert_eq(_of(items, FLUSH).size(), 16, "白盤 16 個")
	var newest := notes.filter(func(it: Dictionary) -> bool: return (it["dst"] as Rect2).get_center().distance_to(PATH[0]) < 0.5)
	assert_eq(newest.size(), 1, "最新的一顆（第 1 幀，在第一步）有畫")
	if newest.size() == 1:
		assert_eq(newest[0]["tex"], FLY + "1.png", "最後一下是咔")
	assert_lte(fx._flights.size(), 128, "記住的顆數有上限（600 下只留下界內的）")
	assert_gte(fx._flights.size(), 48, "上限不可以小於還在演的顆數")


func test_path_follows_moved_layout_points() -> void:
	# layout 的終點改了：最後一步落在新的 soul_target、中途照步數比例挪（第 s 步挪 (s＋1)／30），起點不動
	var fx := _fx()
	var moved := Vector2(1800, 260)
	fx.ctx.layout.values["soul_target"] = [moved.x, moved.y]
	fx.on_event(_hit(1.0))
	var end: Vector2 = (_notes(_at(fx, 1.0, ARRIVE))[0]["dst"] as Rect2).get_center()
	assert_almost_eq(end.x, moved.x, 0.01, "停在新的 soul_target")
	assert_almost_eq(end.y, moved.y, 0.01)
	var mid: Vector2 = (_notes(_at(fx, 1.0, 16))[0]["dst"] as Rect2).get_center()
	var want: Vector2 = PATH[15] + (moved - SOUL_AT) * 16.0 / 30.0
	assert_almost_eq(mid.x, want.x, 0.01, "第 15 步挪 16/30")
	assert_almost_eq(mid.y, want.y, 0.01)
	assert_eq(_of(_at(fx, 1.0, ARRIVE + 5), SOUL)[0]["dst"].get_center(), moved, "花也在新的位置")
