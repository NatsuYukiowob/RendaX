extends GutTest

# 判定字的動作（打擊幀＝第 0 幀，60fps）：
# 下面的數值是測試自己的一份，不讀元件的常數。

const JUDGE := SkinLoader.IMG + "Judge.png"
const DT := 1.0 / 60.0
## 格子中心（Judge.png 150×150 格子左上 (542,194)）
const REST := Vector2(617, 269)
## 第 14–17 幀的不透明度（第 0–13 幀 1，第 18 幀消失）
const FADE := [0.88, 0.55, 0.55, 0.19]


func _jt() -> FxJudgeText:
	var c := FxContext.new()
	c.skin = FakeSkin.new({JUDGE: Vector2i(150, 450)})
	c.layout = Layout.load_default()
	var jt := FxJudgeText.new()
	jt.setup(c)
	return jt


func _hit(t: float, res := Judge.Res.GOOD) -> Dictionary:
	return {"type": &"hit", "t": t, "res": res, "big": false, "kind": Judge.DON, "note": null}


func _bad(t: float, passed: bool) -> Dictionary:
	var n := TjaChart.Note.new()
	n.type = 1
	n.time = t - 0.05
	return {"type": &"bad", "t": t, "passed": passed, "note": n}


## 打擊（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(jt: FxJudgeText, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return jt.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


func _center(it: Dictionary) -> Vector2:
	return (it["dst"] as Rect2).get_center()


func test_appears_on_hit_frame_as_good_row() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	var items := _at(jt, 1.0, 0)
	assert_eq(items.size(), 1, "打擊那一幀就要出現")
	assert_eq(items[0]["src"], Rect2(0, 0, 150, 150), "良是第 0 列")


func test_drops_into_place_then_holds() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	# 第 0–3 幀在定位上方 18／13／9／4 px，第 4 幀起定位
	var expect_dy := [-18.0, -13.0, -9.0, -4.0]
	for f in 4:
		assert_almost_eq(_center(_at(jt, 1.0, f)[0]).y, REST.y + expect_dy[f], 1.0, "第 %d 幀" % f)
	for f in range(4, 18):
		var c := _center(_at(jt, 1.0, f)[0])
		assert_almost_eq(c.x, REST.x, 0.01, "第 %d 幀 x" % f)
		assert_almost_eq(c.y, REST.y, 0.01, "第 %d 幀 y（淡出時也不再下沉）" % f)


func test_never_floats_up() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	var y0 := _center(_at(jt, 1.0, 0)[0]).y
	for f in 18:
		assert_gte(_center(_at(jt, 1.0, f)[0]).y, y0 - 1.0, "第 %d 幀不能比第 0 幀高" % f)


func test_opaque_then_fades_and_ends() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	for f in 14:
		assert_eq((_at(jt, 1.0, f)[0]["mod"] as Color).a, 1.0, "第 %d 幀不透明" % f)
	for i in FADE.size():
		assert_almost_eq((_at(jt, 1.0, 14 + i)[0]["mod"] as Color).a, float(FADE[i]), 1e-6, "第 %d 幀" % (14 + i))
	assert_eq(_at(jt, 1.0, 18).size(), 0, "第 18 幀起消失（共 18 幀）")


func test_new_hit_replaces_old_text() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	jt.on_event(_hit(1.0 + 5 * DT, Judge.Res.OK))
	var items := _at(jt, 1.0 + 5 * DT, 0)
	assert_eq(items.size(), 1, "同時只有一個判定字")
	assert_eq(items[0]["src"], Rect2(0, 150, 150, 150), "新的（可）取代舊的（良）")
	assert_almost_eq(_center(items[0]).y, REST.y - 18.0, 1.0, "新的從頭開始落")


func test_passed_miss_draws_nothing_and_keeps_current_text() -> void:
	var jt := _jt()
	jt.on_event(_bad(2.0, true))
	assert_eq(_at(jt, 2.0, 0).size(), 0, "漏打（放過去）沒有不可字")
	jt.on_event(_hit(3.0))
	jt.on_event(_bad(3.0 + 6 * DT, true))
	var items := _at(jt, 3.0, 8)
	assert_eq(items.size(), 1, "漏打不會把正在顯示的良蓋掉（良照常演完）")
	assert_eq(items[0]["src"], Rect2(0, 0, 150, 150))


func test_pressed_bad_draws_third_row() -> void:
	var jt := _jt()
	jt.on_event(_bad(2.0, false))
	var items := _at(jt, 2.0, 0)
	assert_eq(items.size(), 1)
	assert_eq(items[0]["src"], Rect2(0, 300, 150, 150), "按了但判不可 → 第三列")
	assert_almost_eq(_center(_at(jt, 2.0, 6)[0]).y, REST.y, 1.0, "跟良／可同一套動作")


func test_motion_runs_in_real_time_under_practice_speed() -> void:
	# 練習 0.5 倍：譜面走一半，實際秒數一樣 → 第 f 幀的樣子跟 1.0 倍相同
	var jt := _jt()
	jt.on_event(_hit(1.0))
	for f in [0, 2, 15]:
		var slow := _at(jt, 1.0, f, 0.5)
		var normal := _at(jt, 1.0, f, 1.0)
		assert_eq(slow[0]["dst"], normal[0]["dst"], "第 %d 幀位置" % f)
		assert_eq((slow[0]["mod"] as Color).a, (normal[0]["mod"] as Color).a, "第 %d 幀不透明度" % f)
	assert_eq(_at(jt, 1.0, 18, 0.5).size(), 0, "實際 18 幀後消失（譜面只走了 9 幀）")


func test_clock_pulled_back_shows_first_frame_pose() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	var items := jt.draw_list(FxClock.make(null, 0.99, 1.0))
	assert_eq(items.size(), 1)
	assert_eq(items[0]["dst"], _at(jt, 1.0, 0)[0]["dst"], "年齡是負的 → 夾在第 0 幀")
	assert_eq((items[0]["mod"] as Color).a, 1.0)


func test_reset_clears() -> void:
	var jt := _jt()
	jt.on_event(_hit(1.0))
	jt.reset()
	assert_eq(_at(jt, 1.0, 1).size(), 0)
	assert_eq(jt.effects.size(), 0)
