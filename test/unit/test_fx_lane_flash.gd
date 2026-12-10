extends GutTest

# 軌道閃色：逐幀表（打擊幀＝判定字出現那一幀＝第 0 幀，60fps）。
# 下面的表是測試自己的一份，不讀元件的常數。

const RED := SkinLoader.IMG + "Lane/Red.png"
const BLUE := SkinLoader.IMG + "Lane/Blue.png"
const YELLOW := SkinLoader.IMG + "Lane/Yellow.png"
const DT := 1.0 / 60.0
## 加算的增益（紅 0.151、藍 0.149、黃 0.146）× 第 f 幀的包絡（第 9 幀起消失）
const GAIN := 0.15
const ENV := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.75, 0.48, 0.23]
## 素材原尺寸、左上角對齊軌道底 lane [494,276]：不透明的第 12–206 列落在 y 288–482
const DST := Rect2(494, 276, 1426, 219)


func _flash(sizes := {RED: Vector2i(1426, 219), BLUE: Vector2i(1426, 219), YELLOW: Vector2i(1426, 219)}) -> FxLaneFlash:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	var l := FxLaneFlash.new()
	l.setup(c)
	return l


func _press(t: float, outer := false) -> Dictionary:
	return {"type": &"input", "t": t, "side": 0, "outer": outer}


func _hit(t: float) -> Dictionary:
	return {"type": &"hit", "t": t, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null}


## 按下（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(l: FxLaneFlash, t0: float, f: int, speed := 1.0, gogo := false) -> Array[Dictionary]:
	var c := FxClock.make(null, t0 + f * DT * speed, speed)
	c.gogo = gogo
	return l.draw_list(c)


func _texs(items: Array[Dictionary]) -> Array:
	return items.map(func(it: Dictionary) -> String: return it["tex"])


func test_don_red_ka_blue() -> void:
	var l := _flash()
	l.on_event(_press(1.0, false))
	assert_eq(_texs(_at(l, 1.0, 0)), [RED], "咚（面）→ 紅")
	var k := _flash()
	k.on_event(_press(1.0, true))
	assert_eq(_texs(_at(k, 1.0, 0)), [BLUE], "咔（邊）→ 藍")


func test_additive_and_aligned_with_lane() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	for it in _at(l, 1.0, 0):
		assert_eq(it["dst"], DST)
		assert_eq(it["blend"], "add", "Go-Go 與否、各通道的增量都一樣 → 加算")


func test_empty_press_flashes_without_yellow() -> void:
	# 空打：只有藍、沒有黃
	var l := _flash()
	l.on_event(_press(1.0, true))
	assert_eq(_texs(_at(l, 1.0, 2)), [BLUE])


func test_counted_press_adds_yellow() -> void:
	# 打中音符、黃條、氣球的那一下另外疊 Lane/Yellow（同一個包絡）
	for ev in [_hit(1.0), {"type": &"roll_hit", "t": 1.0, "kind": Judge.DON, "count": 1, "note": null},
			{"type": &"balloon_hit", "t": 1.0, "count": 1, "need": 5, "note": null}]:
		var l := _flash()
		l.on_event(_press(1.0))
		l.on_event(ev)
		var items := _at(l, 1.0, 6)
		assert_eq(_texs(items), [RED, YELLOW], "%s → 紅＋黃" % ev["type"])
		assert_almost_eq((items[1]["mod"] as Color).a, (items[0]["mod"] as Color).a, 1e-6, "黃跟紅同一個包絡")


func test_bad_does_not_add_yellow() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event({"type": &"bad", "t": 1.0, "passed": false, "note": null})
	assert_eq(_texs(_at(l, 1.0, 0)), [RED])


func test_alpha_follows_reference_then_ends() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	for f in ENV.size():
		var items := _at(l, 1.0, f)
		assert_eq(items.size(), 1, "第 %d 幀有閃色" % f)
		assert_almost_eq((items[0]["mod"] as Color).a, GAIN * float(ENV[f]), 1e-6, "第 %d 幀" % f)
	assert_eq(_at(l, 1.0, ENV.size()).size(), 0, "第 9 幀起消失")


func test_second_press_restarts() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_press(1.0 + 7 * DT))
	var items := _at(l, 1.0 + 7 * DT, 0)
	assert_eq(items.size(), 1, "同時只有一片")
	assert_almost_eq((items[0]["mod"] as Color).a, GAIN, 1e-6, "第二下從滿值重新起算")
	assert_almost_eq((_at(l, 1.0 + 7 * DT, 7)[0]["mod"] as Color).a, GAIN * float(ENV[7]), 1e-6)


func test_other_colour_replaces_and_empty_press_drops_yellow() -> void:
	# 打中（紅＋黃）→ 空打咔：紅與黃都換成只有藍
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	l.on_event(_press(1.0 + 3 * DT, true))
	var items := _at(l, 1.0 + 3 * DT, 0)
	assert_eq(_texs(items), [BLUE])
	assert_almost_eq((items[0]["mod"] as Color).a, GAIN, 1e-6)


func test_gogo_is_the_same() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	assert_eq(_at(l, 1.0, 3, 1.0, true), _at(l, 1.0, 3), "Go-Go 中的增量跟平常一樣")


func test_real_time_under_practice_speed() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	for f in ENV.size():
		assert_almost_eq((_at(l, 1.0, f, 0.5)[0]["mod"] as Color).a, GAIN * float(ENV[f]), 1e-6, "0.5 倍速第 %d 幀" % f)
	assert_eq(_at(l, 1.0, ENV.size(), 0.5).size(), 0, "實際 9 幀後消失（譜面時間只過了 4.5 幀）")


func test_press_earlier_than_frame_clamps() -> void:
	# &"input" 的 t 是這一下自己的時間，可能比這一幀早；時鐘被往回拉時年齡是小負值 → 當第 0 幀
	var l := _flash()
	l.on_event(_press(1.0))
	assert_almost_eq((l.draw_list(FxClock.make(null, 1.0 - 0.004, 1.0))[0]["mod"] as Color).a, GAIN, 1e-6)


func test_reset_clears() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	l.reset()
	assert_eq(_at(l, 1.0, 1).size(), 0, "seek／重開後不留殘影")
	l.on_event(_hit(1.0 + DT))
	assert_eq(_at(l, 1.0, 1).size(), 0, "reset 之後沒有新的按下，打中事件也不補出黃")


func test_missing_skin_draws_nothing() -> void:
	var l := _flash({})
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	assert_eq(_at(l, 1.0, 1).size(), 0)
	var only_red := _flash({RED: Vector2i(1426, 219)})
	only_red.on_event(_press(1.0))
	only_red.on_event(_hit(1.0))
	assert_eq(_texs(_at(only_red, 1.0, 1)), [RED], "缺黃只略過黃")


func test_same_clock_same_list() -> void:
	var l := _flash()
	l.on_event(_press(1.0))
	l.on_event(_hit(1.0))
	var clock := FxClock.make(null, 1.0 + 7 * DT, 1.0)
	assert_eq(l.draw_list(clock), l.draw_list(clock), "draw_list() 是純函式")


func test_textures() -> void:
	assert_eq(_flash().textures(), PackedStringArray([RED, BLUE, YELLOW]))


# ---- EnsoView 的 LANE 層順序 ----

const SIMPLE := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n2222,\n#END\n"
const FRAME := SkinLoader.IMG + "Notes/JudgementFrame.png"
const DISC := SkinLoader.IMG + "Effects/Hit_Effects.png"


func test_lane_layer_order() -> void:
	# 閃色在判定框之上，
	# 黃盤蓋住閃色，音符蓋住黃盤 → 軌道底 → 判定框 → 閃色 → 黃盤 → 小節線／音符
	var img := SkinLoader.IMG
	var sizes := {
		img + "Lane/Background_1P.png": Vector2i(1426, 264),
		img + "Lane/GoGo.png": Vector2i(1426, 219),
		FRAME: Vector2i(195, 195),
		RED: Vector2i(1426, 219), BLUE: Vector2i(1426, 219), YELLOW: Vector2i(1426, 219),
		DISC: Vector2i(810, 195),
		img + "Bar.png": Vector2i(3, 198),
	}
	for i in 11:
		sizes[img + "Notes/Normal/0/%d.png" % i] = Vector2i(390 if i == 10 else 195, 195)
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(FakeSkin.new(sizes), Layout.load_default(), Judge.new(chart.courses["oni"]))
	v.advance(0.0)
	v.drum_hit(0, false, 0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	var texs: Array = []
	for n: Node2D in v._runs[EnsoView.Layer.LANE]:
		for it: Dictionary in v._run_items[n]:
			texs.append(it["tex"])
	var note := -1
	for i in texs.size():
		if (texs[i] as String).begins_with(img + "Notes/Normal/"):
			note = i
			break
	assert_gt(note, -1, "後面的音符要在清單裡，順序才有意義")
	assert_true(texs.has(RED) and texs.has(YELLOW) and texs.has(DISC), "按下＋打中：閃色與黃盤都在 LANE 層：%s" % [texs])
	assert_lt(texs.find(FRAME), texs.find(RED), "判定框在閃色下面")
	assert_lt(texs.find(RED), texs.find(DISC), "閃色在黃盤下面")
	assert_lt(texs.find(DISC), note, "黃盤在音符下面")
