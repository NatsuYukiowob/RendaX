extends GutTest

# 氣球的彈出物：第一下打中起，判定圈上方的吹大中的氣球、對話框與剩餘打數；打破時炸開那格淡出、失敗時倒著縮回再掉下去。
# 下面的數值是測試自己的一份，不讀元件的常數。

const BASE := SkinLoader.IMG + "Popup/Balloon_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Balloon_Number.png"
const ANIME := SkinLoader.IMG + "Popup/Balloon_Anime.png"
const MISS := SkinLoader.IMG + "Popup/Balloon_Miss.png"
const SIZES := {BASE: Vector2i(284, 253), NUMBER: Vector2i(720, 86), ANIME: Vector2i(390, 2880), MISS: Vector2i(119, 72)}
const DT := 1.0 / 60.0
## BPM 60、一小節 4 秒：氣球 1～3 秒（"0708,"），打數 4
const TJA := "BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n0708,\n#END\n"

## 對話框左上 (589,37)；氣球格 390×360 左上 (642,204)；數字格 72×86，一位數左上 (693,106)、下緣 192
const BASE_RECT := Rect2(589, 37, 284, 253)
const CELL := Vector2(390, 360)
const ORIGIN := Vector2(642, 204)
const NUM_CELL := Vector2(72, 86)
const NUM_LEFT := 693.0
const NUM_BOTTOM := 192.0
## 數字每一下的縱向倍率（第 0–7 幀）
const SY := [1.02, 1.05, 1.08, 1.09, 1.08, 1.06, 1.04, 1.02]
## 打破：炸開那格（第 7 格）第 0–9 幀的不透明度，第 10 幀起不畫
const BROKE_A := [1.0, 0.95, 0.82, 0.69, 0.62, 0.47, 0.39, 0.26, 0.13, 0.04]
## 失敗第 7–15 幀 Balloon_Miss 的中心（絕對座標）與順時針角度
const FLY := [
	[Vector2(726.5, 389), 6], [Vector2(756.5, 405), 18], [Vector2(782.5, 425), 30], [Vector2(793.5, 438), 36],
	[Vector2(802.5, 460), 48], [Vector2(800.5, 481), 60], [Vector2(802.5, 463), 72], [Vector2(828.5, 445), 81],
	[Vector2(887.5, 438), 93]]


func _judge(tja := TJA) -> Judge:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


func _ctx(j: Judge, sizes := SIZES) -> FxContext:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = j
	return c


func _popup(j: Judge, sizes := SIZES) -> FxBalloonPopup:
	var p := FxBalloonPopup.new()
	p.setup(_ctx(j, sizes))
	return p


## Judge 在 t 打一下咚，同時送 balloon_hit（PlayEvents 在偵測到的那幀發）
func _hit(p: FxBalloonPopup, j: Judge, t: float) -> void:
	j.hit(t, Judge.DON)
	var n: TjaChart.Note = j.playlist.notes[0]
	p.on_event({"type": &"balloon_hit", "t": t, "count": j.roll_hits_of(n), "need": n.balloon, "note": n})


func _at(p: FxBalloonPopup, now: float, speed := 1.0) -> Array[Dictionary]:
	return p.draw_list(FxClock.make(p.ctx.judge, now, speed))


func _of(items: Array, path: String) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it["tex"] == path)


## 吹大中的一幀：氣球第 cell 格（dx：打數奇數右移 4）、對話框、剩餘數字 n（縱向倍率 sy）。順序：氣球 → 對話框 → 數字
func _check_breaking(items: Array, cell: int, dx: float, n: int, sy: float, tag: String) -> void:
	assert_eq(items.size(), 3, "%s：氣球、對話框、一位數" % tag)
	if items.size() != 3:
		return
	assert_eq(items[0]["tex"], ANIME, tag)
	assert_eq(items[0]["dst"], Rect2(ORIGIN + Vector2(dx, 0), CELL), "%s：氣球位置" % tag)
	assert_eq(items[0]["src"], Rect2(Vector2(0, cell * CELL.y), CELL), "%s：第 %d 格" % [tag, cell])
	assert_false(items[0].has("mod"), "%s：氣球不透明" % tag)
	assert_eq(items[1]["tex"], BASE, tag)
	assert_eq(items[1]["dst"], BASE_RECT, "%s：對話框" % tag)
	assert_eq(items[2]["tex"], NUMBER, tag)
	assert_eq(items[2]["src"], Rect2(Vector2(n * NUM_CELL.x, 0), NUM_CELL), "%s：剩 %d" % [tag, n])
	var h := NUM_CELL.y * sy
	var want := Rect2(NUM_LEFT, NUM_BOTTOM - h, NUM_CELL.x, h)
	assert_true((items[2]["dst"] as Rect2).is_equal_approx(want), "%s：數字 %s，應為 %s" % [tag, items[2]["dst"], want])


func test_nothing_before_the_first_hit() -> void:
	var j := _judge()
	var p := _popup(j)
	assert_eq(_at(p, 0.9).size(), 0, "氣球還沒到")
	assert_eq(_at(p, 1.5).size(), 0, "進行中但還沒打：第一下打中才出現")


func test_each_hit_counts_down_inflates_and_bounces() -> void:
	var j := _judge()
	var p := _popup(j)
	# 第一下：剩 3、第 1 格（1×6÷4）、奇數右移 4；數字每幀照 SY 拉高
	_hit(p, j, 1.2)
	for f in 10:
		var sy: float = SY[f] if f < SY.size() else 1.0
		_check_breaking(_at(p, 1.2 + f * DT), 1, 4.0, 3, sy, "第一下後第 %d 幀" % f)
	# 第二下：剩 2、第 3 格（2×6÷4）、偶數回原位，數字從頭彈
	_hit(p, j, 1.5)
	_check_breaking(_at(p, 1.5), 3, 0.0, 2, SY[0], "第二下第 0 幀")
	_check_breaking(_at(p, 1.5 + 2 * DT), 3, 0.0, 2, SY[2], "第二下第 2 幀")
	# 第三下：剩 1、第 4 格（3×6÷4 ＝ 4.5 捨去）
	_hit(p, j, 1.8)
	_check_breaking(_at(p, 1.8 + DT), 4, 4.0, 1, SY[1], "第三下第 1 幀")


func test_inflate_table_from_the_eight_hit_balloon() -> void:
	# 8 下：第 1～7 下是第 0、1、2、3、3、4、5 格
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:8\n#START\n0708,\n#END\n")
	var p := _popup(j)
	var want := [0, 1, 2, 3, 3, 4, 5]
	for k in 7:
		var t := 1.1 + k * 0.1
		_hit(p, j, t)
		var items := _at(p, t + 0.05)
		assert_eq(items[0]["src"], Rect2(Vector2(0, int(want[k]) * CELL.y), CELL), "第 %d 下" % (k + 1))
		assert_eq((items[0]["dst"] as Rect2).position.x, ORIGIN.x + (4.0 if k % 2 == 0 else 0.0), "第 %d 下的左右" % (k + 1))


func test_pop_fades_the_burst_cell_and_drops_the_dialog() -> void:
	var j := _judge()
	var p := _popup(j)
	for t in [1.1, 1.2, 1.3]:
		_hit(p, j, t)
	_hit(p, j, 1.4)  # 打滿：Judge 記打破時間 1.4
	for f in 12:
		var items := _at(p, 1.4 + f * DT)
		if f >= BROKE_A.size():
			assert_eq(items.size(), 0, "第 %d 幀：淡完了" % f)
			continue
		assert_eq(items.size(), 1, "第 %d 幀：只剩炸開的氣球（對話框與數字同幀消失）" % f)
		if items.size() != 1:
			continue
		assert_eq(items[0]["tex"], ANIME)
		assert_eq(items[0]["dst"], Rect2(ORIGIN, CELL), "第 %d 幀：原點不變、不右移" % f)
		assert_eq(items[0]["src"], Rect2(Vector2(0, 7 * CELL.y), CELL), "第 %d 幀：第 7 格" % f)
		var a: float = (items[0]["mod"] as Color).a if items[0].has("mod") else 1.0
		assert_almost_eq(a, float(BROKE_A[f]), 1e-6, "第 %d 幀不透明度" % f)


func test_miss_shrinks_back_then_drops_the_small_balloon() -> void:
	var j := _judge()
	var p := _popup(j)
	_hit(p, j, 1.5)  # 只打一下，氣球 3 秒結束
	assert_eq(_of(_at(p, 3.0 - 0.001), BASE).size(), 1, "結束前一刻對話框還在")
	for f in 18:
		var items := _at(p, 3.0 + f * DT)
		if f >= 16:
			assert_eq(items.size(), 0, "第 %d 幀：演完了" % f)
			continue
		assert_eq(items.size(), 1, "第 %d 幀：只有氣球（對話框同幀消失）" % f)
		if items.size() != 1:
			continue
		if f < 7:
			assert_eq(items[0]["tex"], ANIME)
			assert_eq(items[0]["dst"], Rect2(ORIGIN, CELL), "第 %d 幀：不右移" % f)
			assert_eq(items[0]["src"], Rect2(Vector2(0, (6 - f) * CELL.y), CELL), "第 %d 幀：從第 6 格倒著播" % f)
			continue
		var e: Array = FLY[f - 7]
		assert_eq(items[0]["tex"], MISS)
		var center: Vector2 = e[0]
		assert_eq(items[0]["dst"], Rect2(center - Vector2(59.5, 36), Vector2(119, 72)), "第 %d 幀位置" % f)
		assert_eq(items[0]["pivot"], center, "第 %d 幀：繞中心轉" % f)
		assert_almost_eq(float(items[0]["rot"]), deg_to_rad(float(e[1])), 1e-6, "第 %d 幀角度" % f)


func test_no_hits_no_popup_at_all() -> void:
	# 一下都沒打：進行中、結束後都不畫（照「第一下才出」）
	var j := _judge()
	var p := _popup(j)
	for now in [1.0, 2.0, 2.99, 3.0, 3.05, 3.3]:
		assert_eq(_at(p, now).size(), 0, "%.2f 秒" % now)


func test_reset_mid_balloon_keeps_the_dialog_without_replaying_the_bounce() -> void:
	# 變速會 reset 元件但不 seek：Judge 的打數留著 → 對話框、數字、氣球照打數畫，數字不彈
	var j := _judge()
	var p := _popup(j)
	_hit(p, j, 1.2)
	_hit(p, j, 1.3)
	p.reset()
	_check_breaking(_at(p, 1.3 + DT), 3, 0.0, 2, 1.0, "reset 後")
	# seek 進氣球中段：Judge 清掉打數、這顆被跳過 → 什麼都不留
	j.seek(2.0)
	p.reset()
	assert_eq(_at(p, 2.0).size(), 0, "seek 後不留上一段的東西")


func test_half_speed_keeps_real_time_length() -> void:
	# 彈出物照實際時間演：0.5 倍速時第 f 幀在譜面 f/60×0.5 秒後
	var j := _judge()
	var p := _popup(j)
	_hit(p, j, 1.5)
	var items := _at(p, 3.0 + 7 * DT * 0.5, 0.5)
	assert_eq(items.size(), 1)
	assert_eq(items[0]["tex"], MISS, "失敗第 7 幀換小氣球（譜面時間只過了 3.5 幀）")
	assert_eq(_at(p, 3.0 + 16 * DT * 0.5, 0.5).size(), 0, "第 16 幀演完")
	# 2 倍速：第 15 幀在譜面 0.5 秒後，還是最後一筆小氣球
	assert_eq(_of(_at(p, 3.0 + 15 * DT * 2.0, 2.0), MISS).size(), 1, "2 倍速：失敗第 15 幀還在")
	# 打破也照實際時間：0.5 倍速第 9 幀（譜面 4.5 幀後）還有最後一點 0.04
	var jb := _judge()
	var pb := _popup(jb)
	for t in [1.1, 1.2, 1.3, 1.4]:
		_hit(pb, jb, t)
	var burst := _at(pb, 1.4 + 9 * DT * 0.5, 0.5)
	assert_eq(burst.size(), 1, "0.5 倍速：打破第 9 幀還在")
	if burst.size() == 1:
		assert_almost_eq((burst[0]["mod"] as Color).a, 0.04, 1e-6, "0.5 倍速：打破第 9 幀")
	assert_eq(_at(pb, 1.4 + 9 * DT * 2.0, 2.0).size(), 1, "2 倍速：打破第 9 幀還在")
	var j2 := _judge()
	var p2 := _popup(j2)
	_hit(p2, j2, 1.2)
	var it := _at(p2, 1.2 + 3 * DT * 0.5, 0.5)
	_check_breaking(it, 1, 4.0, 3, SY[3], "0.5 倍速：數字彈跳第 3 幀")


func test_bounce_only_for_the_same_balloon() -> void:
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4,4\n#START\n7008,\n7008,\n#END\n")
	var p := _popup(j)
	var first: TjaChart.Note = j.playlist.notes[0]
	var second: TjaChart.Note = j.playlist.notes[1]
	j.hit(4.2, Judge.DON)
	p.on_event({"type": &"balloon_hit", "t": 4.2, "count": 1, "need": 4, "note": first})  # 別顆的事件
	assert_eq(j.roll_hits_of(second), 1, "fixture：打到第二顆")
	_check_breaking(_at(p, 4.2 + DT), 1, 4.0, 3, 1.0, "別顆的事件不彈")


func test_missing_textures_draw_nothing() -> void:
	var j := _judge()
	var p := _popup(j, {})
	_hit(p, j, 1.2)
	assert_eq(_at(p, 1.25).size(), 0)
	assert_eq(_at(p, 3.05).size(), 0)


func test_same_now_same_list() -> void:
	var j := _judge()
	var p := _popup(j)
	_hit(p, j, 1.2)
	for now in [1.2 + 2 * DT, 3.0 + 9 * DT]:
		assert_eq(_at(p, now), _at(p, now), "%.3f 秒呼叫兩次" % now)


func test_two_digit_remaining_is_laid_out_side_by_side_centered() -> void:
	# 打數 13、打一下 → 剩 12。數字格 72 寬，置中錨點 x 729：兩格共 144 寬 → 左 657，「1」在 657、「2」在 729
	# （換成一位數時左 693）。上緣 y 106、下緣 192、格高 86（一下之後 8 幀以上倍率回到 1.0）
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:13\n#START\n0708,\n#END\n")
	var p := _popup(j)
	_hit(p, j, 1.1)
	var nums := _of(_at(p, 1.1 + 0.5), NUMBER)
	assert_eq(nums.size(), 2, "兩位數兩格")
	if nums.size() != 2:
		return
	assert_eq(nums[0]["dst"], Rect2(657, 106, 72, 86), "十位 dst")
	assert_eq(nums[0]["src"], Rect2(72, 0, 72, 86), "十位是 1")
	assert_eq(nums[1]["dst"], Rect2(729, 106, 72, 86), "個位 dst")
	assert_eq(nums[1]["src"], Rect2(144, 0, 72, 86), "個位是 2")


func test_setup_without_breakable_balloons_skips_the_scan() -> void:
	# setup 記下這張譜有沒有打得破的氣球，沒有就每幀不掃音符。之後把 ctx.judge 換成打到一半的氣球也不畫 → 確實沒去看譜
	var j := _judge()
	j.hit(1.2, Judge.DON)
	var p := _popup(_judge("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n"))
	p.ctx.judge = j
	assert_eq(_at(p, 1.2).size(), 0, "setup 時沒有氣球 → 不掃")
	p.setup(_ctx(j))
	assert_eq(_at(p, 1.2).size(), 3, "重新 setup 有氣球 → 照畫")
	# 打數 0 的氣球、只在達人路線上的氣球也算打得破
	p.setup(_ctx(_judge("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n0708,\n#END\n")))
	assert_true(p._has_balloons, "打數 0")
	p.setup(_ctx(_judge("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n#BRANCHSTART p,0,0\n#N\n1111,\n#E\n1111,\n#M\n0708,\n#BRANCHEND\n#END\n")))
	assert_true(p._has_balloons, "只在 M 路線")
