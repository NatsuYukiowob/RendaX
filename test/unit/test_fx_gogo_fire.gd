extends GutTest

# FxGogoFire（Go-Go 中判定圈的火焰循環）。
# 期望值是測試自己的一份（不讀元件常數）：
#   Lane/GoGoSoul.png 3840×600 ＝ 8 格 480×600；轉軸＝格子內 (243,300)（素材球心），放在 layout 的 gogo_soul (622,388)；
#   順時針轉 15°、加算、原尺寸；一格 2.25 幀（0.0375 秒，實際時間），每段 Go-Go 從開始的小節線起第 0 格。
# 譜面：BPM 120 → 一小節 2 秒；Go-Go 是第 2–3 小節（2.0–6.0 秒）。
# 開場與結束：開始的小節線起第 f 幀（實際時間）
#   縮放 1 → 2.5（f 0 → 5.1，線性）→ 1（f 5.1 → 20.6，線性），之後 1；不透明度 f／5.5（夾 1）；
#   結束的小節線起 2 幀線性淡掉（縮放停在結束那一刻的值）。轉軸、轉角不變。

const SOUL := SkinLoader.IMG + "Lane/GoGoSoul.png"
const CHART := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n1111,\n#GOGOEND\n1111,\n#END\n"
const GOGO_START := 2.0
const PIVOT := Vector2(622, 388)
const DST := Rect2(622 - 243, 388 - 300, 480, 600)


func _fx(sizes := {SOUL: Vector2i(3840, 600)}, chart := CHART) -> FxGogoFire:
	var parsed := TjaParser.parse(chart)
	assert_eq(parsed.error, "")
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(parsed.courses["oni"])
	var fx := FxGogoFire.new()
	fx.setup(c)
	return fx


## 實際時間第 f 幀（從 Go-Go 開始的小節線起）的清單
func _at(fx: FxGogoFire, f: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, GOGO_START + f / 60.0 * speed, speed))


func _cell(items: Array[Dictionary]) -> int:
	assert_eq(items.size(), 1)
	if items.size() != 1:
		return -1
	var src: Rect2 = items[0]["src"]
	return int(src.position.x / 480.0)


func test_one_item_rotated_additive_at_the_circle() -> void:
	# 穩態（開場 20.6 幀之後）；第 36 幀 ＝ floor(36／2.25) ＝ 16 → 第 0 格
	var items := _at(_fx(), 36)
	assert_eq(items.size(), 1)
	var it := items[0]
	assert_eq(it["tex"], SOUL)
	assert_eq(it["src"], Rect2(0, 0, 480, 600), "第 0 格")
	assert_eq(it["dst"], DST, "素材球心 (243,300) 放在 (622,388)、穩態原尺寸")
	assert_eq(it["pivot"], PIVOT)
	assert_almost_eq(float(it["rot"]), deg_to_rad(15.0), 1e-6, "順時針 15°")
	assert_eq(it["blend"], "add")
	assert_false(it.has("mod"), "素材 alpha 直接用（黑框列 G 83–89 ＝ 0.70×122）")


func test_cycle_is_2_25_frames_per_cell() -> void:
	var fx := _fx()
	# 幀 → 格：floor(f / 2.25) mod 8
	var table := {1: 0, 2: 0, 3: 1, 4: 1, 5: 2, 9: 4, 11: 4, 12: 5, 17: 7, 19: 0, 21: 1, 40: 1}  # 第 0 幀不透明度 0、不畫
	for f: int in table:
		assert_eq(_cell(_at(fx, f)), table[f], "第 %d 幀" % f)


func test_not_drawn_outside_gogo() -> void:
	var fx := _fx()
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 1.99, 1.0)), [] as Array[Dictionary], "Go-Go 之前")
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 6.0 + 2.0 / 60.0, 1.0)), [] as Array[Dictionary], "Go-Go 結束後第 2 幀起沒有")
	assert_eq(_at(fx, 0), [] as Array[Dictionary], "開始那一刻不透明度 0（淡入）")
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 5.99, 1.0)).size(), 1, "結束前還在")


func test_seek_into_middle_uses_the_section_start() -> void:
	# 沒有任何事件（seek 進來、reset 過）：相位照這段 Go-Go 開始的小節線算
	var fx := _fx()
	fx.reset()
	# 3.0 秒 ＝ 開始後 1.0 秒 ＝ 60 幀 → floor(60 / 2.25) ＝ 26 → 26 mod 8 ＝ 2
	assert_eq(_cell(fx.draw_list(FxClock.make(fx.ctx.judge, 3.0, 1.0))), 2)


func test_phase_zero_is_the_gogo_start_not_each_bar() -> void:
	# Go-Go 是 2.0–6.0 秒（2 小節）。4.5 秒在第二小節（4.0 起）裡，但相位零點是整段的 2.0：
	# 2.5 秒 ＝ 150 幀 → floor(150 / 2.25) ＝ 66 → 66 mod 8 ＝ 2。若錯用每小節的起點：0.5 秒 ＝ 30 幀 → 13 → 5
	var fx := _fx()
	assert_eq(_cell(fx.draw_list(FxClock.make(fx.ctx.judge, 4.5, 1.0))), 2, "跨小節仍從整段 Go-Go 的起點算")


func test_events_do_not_change_the_phase() -> void:
	var fx := _fx()
	var before := _at(fx, 30)
	fx.on_event({"type": &"gogo", "t": GOGO_START + 0.1, "on": true})
	assert_eq(_at(fx, 30), before, "相位只跟譜面的小節線走，事件不重設")


func test_half_speed_keeps_real_time() -> void:
	# 照實際時間：0.5 倍速下第 f 幀（實際）仍是同一格；照譜面秒的話第 3 幀（譜面 0.025 秒＝1.5 幀）會是第 0 格
	var fx := _fx()
	for f: int in [1, 3, 5, 12, 19]:
		assert_eq(_cell(_at(fx, f, 0.5)), _cell(_at(fx, f, 1.0)), "第 %d 幀" % f)
	assert_eq(_cell(_at(fx, 3, 0.5)), 1)


func test_missing_texture_draws_nothing() -> void:
	var fx := _fx({})
	assert_eq(_at(fx, 5), [] as Array[Dictionary])


func test_no_gogo_chart_draws_nothing() -> void:
	var fx := _fx({SOUL: Vector2i(3840, 600)}, "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#END\n")
	for t in [0.5, 2.5, 3.9]:
		assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, t, 1.0)), [] as Array[Dictionary])


func test_draw_list_is_pure() -> void:
	var fx := _fx()
	var clock := FxClock.make(fx.ctx.judge, GOGO_START + 0.3, 1.0)
	assert_eq(fx.draw_list(clock), fx.draw_list(clock), "同一個時鐘呼叫兩次清單一樣")


func test_layer_is_lane() -> void:
	assert_eq(FxGogoFire.new().layer(), EnsoView.Layer.LANE, "火在軌道底與判定框之上、音符與黃盤之下（同層靠 COMPONENTS 順序）")


func test_registered_right_after_lane() -> void:
	var i := EnsoView.COMPONENTS.find(preload("res://src/view/fx/gogo_fire.gd"))
	assert_gt(i, 0)
	assert_eq(EnsoView.COMPONENTS[i - 1], preload("res://src/view/fx/lane.gd"), "判定框（lane.gd 畫）在火的下面")
	assert_eq(EnsoView.COMPONENTS[i + 1], preload("res://src/view/fx/lane_flash.gd"), "閃色、黃盤、音符在火的上面")


## 縮放 s 時的 dst：轉軸（素材球心）留在 (622,388)
func _dst(s: float) -> Rect2:
	return Rect2(PIVOT - Vector2(243, 300) * s, Vector2(480, 600) * s)


func _check(it: Dictionary, s: float, a: float, why: String) -> void:
	var d: Rect2 = it["dst"]
	var e := _dst(s)
	assert_almost_eq(d.position.x, e.position.x, 1e-3, why + " dst.x")
	assert_almost_eq(d.position.y, e.position.y, 1e-3, why + " dst.y")
	assert_almost_eq(d.size.x, e.size.x, 1e-3, why + " 寬")
	assert_almost_eq(d.size.y, e.size.y, 1e-3, why + " 高")
	assert_eq(it["pivot"], PIVOT, why)
	assert_eq(it["blend"], "add", why)
	assert_almost_eq((it["mod"] as Color).a if it.has("mod") else 1.0, a, 1e-5, why + " 不透明度")


func test_opening_grows_then_shrinks_and_fades_in() -> void:
	# 表是測試自己算的：
	# 縮放 f≤5.1：1＋1.5f／5.1；5.1–20.6：2.5−1.5(f−5.1)／15.5；不透明度 min(1, f／5.5)
	var fx := _fx()
	var table := {1: [1.294118, 0.181818], 3: [1.882353, 0.545455], 5: [2.470588, 0.909091],
		10: [2.025806, 1.0], 20: [1.058065, 1.0], 21: [1.0, 1.0], 60: [1.0, 1.0]}
	for f: int in table:
		var items := _at(fx, f)
		assert_eq(items.size(), 1, "第 %d 幀" % f)
		if items.size() == 1:
			_check(items[0], table[f][0], table[f][1], "第 %d 幀" % f)
	assert_false(_at(fx, 30)[0].has("mod"), "穩態不另調（素材 alpha 直接用）")


func test_fades_out_in_2_frames_after_the_end() -> void:
	var fx := _fx()
	var items := fx.draw_list(FxClock.make(fx.ctx.judge, 6.0 + 1.0 / 60.0, 1.0))
	assert_eq(items.size(), 1, "結束後第 1 幀還在")
	if items.size() == 1:
		_check(items[0], 1.0, 0.5, "結束後第 1 幀")
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 6.0 + 3.0 / 60.0, 1.0)), [] as Array[Dictionary])


func test_seek_to_just_after_the_end_is_mid_fade() -> void:
	var fx := _fx()
	fx.reset()
	var items := fx.draw_list(FxClock.make(fx.ctx.judge, 6.0 + 1.0 / 60.0, 1.0))
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 1.0, 0.5, "seek 到結束後第 1 幀：照時間算")


func test_time_going_back_leaves_nothing() -> void:
	var fx := _fx()
	_at(fx, 5)
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 1.5, 1.0)), [] as Array[Dictionary], "倒回 Go-Go 前")
	_check(_at(fx, 40)[0], 1.0, 1.0, "倒回穩態")


func test_opening_half_speed_keeps_real_time() -> void:
	# 照實際時間：0.5 倍速的實際第 3 幀仍是 1.882／0.545
	var fx := _fx()
	var items := _at(fx, 3, 0.5)
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 1.882353, 0.545455, "0.5 倍速第 3 幀")
	items = fx.draw_list(FxClock.make(fx.ctx.judge, 6.0 + 1.0 / 60.0 * 0.5, 0.5))
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 1.0, 0.5, "0.5 倍速結束後第 1 幀")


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
		c.gogo_end = -INF
	return c


func test_scale_freezes_at_the_end_of_a_10_frame_gogo() -> void:
	# 段長 10 幀：結束那一刻縮放 2.5−1.5×(10−5.1)／15.5＝2.025806、增益 1；結束後 1 幀增益 0.5、縮放仍是 2.025806（不繼續縮回 1）
	var fx := _fx()
	var end := 2.0 + 10.0 / 60.0
	var items := fx.draw_list(_manual(2.0, end, 11.0))
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 2.025806, 0.5, "10 幀段結束後第 1 幀")


func test_gain_freezes_at_the_end_of_a_3_frame_gogo() -> void:
	# 段長 3 幀：結束時開場才走 3 幀（增益 3／5.5、縮放 1＋1.5×3／5.1），結束後 1 幀再 ×0.5；結束後 2.5 幀已淡完
	var fx := _fx()
	var end := 2.0 + 3.0 / 60.0
	var items := fx.draw_list(_manual(2.0, end, 4.0))
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 1.882353, 3.0 / 5.5 * 0.5, "3 幀段結束後第 1 幀")
	assert_eq(fx.draw_list(_manual(2.0, end, 5.5)), [] as Array[Dictionary], "結束後 2.5 幀")


func test_freeze_uses_real_time_at_half_speed() -> void:
	# 譜面長 0.05 秒、0.5 倍速＝實際 6 幀：結束時增益 1（6／5.5 夾 1）、縮放 2.5−1.5×(6−5.1)／15.5＝2.412903；結束後實際 1 幀增益 0.5。
	# 不除 speed 會當成 3 幀（縮放 1.882、增益 0.27）
	var fx := _fx()
	var items := fx.draw_list(_manual(2.0, 2.05, 6.0 + 1.0, 0.5))
	assert_eq(items.size(), 1)
	if items.size() == 1:
		_check(items[0], 2.412903, 0.5, "0.5 倍速短段結束後第 1 幀")
