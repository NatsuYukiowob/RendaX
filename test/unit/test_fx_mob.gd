extends GutTest

# FxMob：滿魂時下段兩側的觀眾。元件說明在 src/view/fx/mob.gd 檔頭。
# 假樹：Mob/1/Anime.aup2（1920×1080、10 格）＋Config.json（mobInEndFrame 4、mobLoopEndFrame 8）：
#   i.png 第 0–3 格（In）、l.png 第 4–7 格（循環）、e.png 第 8–9 格（End）；每個物件在自己那段每格往右 1px。
#   dst 左上＝(960−10＋第幾步, 540−5)（aup2 原點是場景中心、圖 20×10）。
# 時鐘：實際時間（clock.age_of）。速度是每實際秒 72.9 格（不是 aup2 的 60）：第 floor(實際秒 × 72.9) 格。

const M := "Image/04.EnsoGame/Mob/"
const FPS := 72.9
const T0 := 2.0
var _tree: Aup2Tree


class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


func before_each() -> void:
	_tree = Aup2Tree.new()
	_tree.scene(M + "1", 1920, 1080, [
		Aup2Tree.obj("i.png", 20, 10, [0, 3], "0.00,3.00,直線移動,0"),
		Aup2Tree.obj("l.png", 20, 10, [4, 7], "0.00,3.00,直線移動,0"),
		Aup2Tree.obj("e.png", 20, 10, [8, 9], "0.00,1.00,直線移動,0")])
	_tree.config(M + "1", {"mobInEndFrame": 4, "mobLoopEndFrame": 8, "songGenreID": "default"})
	# 第 0 組：有 aup2、沒有 Config.json
	_tree.scene(M + "0", 1920, 1080, [Aup2Tree.obj("z.png", 20, 10, [0, 9])])


func after_each() -> void:
	_tree.remove()


func _fx(mob := 1, gauge := 100.0, notes := "1111,") -> FxMob:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:5\n#START\n%s\n#END\n" % notes)
	var j := FixedJudge.new(chart.courses["oni"])
	j.fixed.gauge = gauge
	var c := FxContext.new()
	c.skin = _tree.skin()
	c.layout = Layout.load_default()
	c.judge = j
	c.sets = {"mob": mob}
	var fx := FxMob.new()
	fx.setup(c)
	return fx


func _gauge(fx: FxMob, g: float) -> void:
	(fx.ctx.judge as FixedJudge).fixed.gauge = g


func _full(fx: FxMob, t: float, full: bool) -> void:
	_gauge(fx, 100.0 if full else 99.0)
	fx.on_event({"type": &"gauge", "t": t, "clear": true, "full": full})


## 事件 t 之後第 f 格（實際時間）的清單
func _cell(fx: FxMob, t: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, t + (f + 0.5) / FPS * speed, speed))


func _what(items: Array[Dictionary]) -> Array:
	return items.map(func(it: Dictionary) -> String: return "%s@%d" % [str(it["tex"]).get_file(), int((it["dst"] as Rect2).position.x)])


func test_layer_and_order_in_lower() -> void:
	assert_eq(FxMob.new().layer(), EnsoView.Layer.LOWER)
	assert_true(FxMob.new().uses_sets())
	var i := EnsoView.COMPONENTS.find(preload("res://src/view/fx/mob.gd"))
	assert_gt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/footer.gd")), "觀眾蓋住 footer")
	assert_gt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/dancers.gd")), "觀眾蓋住舞者")
	assert_lt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/gogo_splash.gd")), "火柱在觀眾之上")


func test_in_then_loop_from_full() -> void:
	var fx := _fx()
	_full(fx, T0, true)
	for f in 16:
		var want := "i.png@%d" % (950 + f) if f < 4 else "l.png@%d" % (950 + posmod(f - 4, 4))
		assert_eq(_what(_cell(fx, T0, f)), [want], "滿魂後第 %d 格" % f)


func test_drop_plays_end_then_hides() -> void:
	var fx := _fx()
	_full(fx, T0, true)
	_full(fx, 3.0, false)
	assert_eq(_what(_cell(fx, 3.0, 0)), ["e.png@950"], "掉下來那一刻：End 第 1 格（沒有「消失」的幀）")
	assert_eq(_what(_cell(fx, 3.0, 1)), ["e.png@951"])
	assert_eq(_cell(fx, 3.0, 2), [] as Array[Dictionary], "End 播完不畫")
	assert_eq(_cell(fx, 3.0, 50), [] as Array[Dictionary])


func test_full_again_restarts_in() -> void:
	var fx := _fx()
	_full(fx, T0, true)
	_full(fx, 3.0, false)
	_full(fx, 3.5, true)
	assert_eq(_what(_cell(fx, 3.5, 0)), ["i.png@950"], "再滿魂：從 In 第 0 格")
	assert_eq(_what(_cell(fx, 3.5, 5)), ["l.png@951"])


func test_seek_into_full_loops_without_in() -> void:
	var fx := _fx()
	fx.reset()
	for k in 30:
		var items := fx.draw_list(FxClock.make(fx.ctx.judge, 10.0 + k / 60.0, 1.0))
		assert_eq(items.size(), 1)
		assert_eq(str(items[0]["tex"]).get_file(), "l.png", "seek 進滿魂中：直接循環，不補播 In")


func test_not_full_draws_nothing() -> void:
	var fx := _fx(1, 99.99)
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 5.0, 1.0)), [] as Array[Dictionary])
	fx.on_event({"type": &"gauge", "t": 5.0, "clear": true, "full": false})
	assert_eq(fx.draw_list(FxClock.make(fx.ctx.judge, 5.0, 1.0)), [] as Array[Dictionary], "沒滿過的掉落事件不播 End")


func test_half_speed_mob_keeps_real_time() -> void:
	var fx := _fx()
	_full(fx, T0, true)
	for f in 12:
		var want := "i.png@%d" % (950 + f) if f < 4 else "l.png@%d" % (950 + posmod(f - 4, 4))
		assert_eq(_what(_cell(fx, T0, f, 0.5)), [want], "0.5 倍速：實際時間第 %d 格（不跟著變慢）" % f)


func test_missing_config_loads_nothing() -> void:
	var fx := _fx(0)
	assert_eq((fx.ctx.skin as FakeSkin).asked.keys(), [], "沒有 Config.json：不載")
	_full(fx, T0, true)
	assert_eq(_cell(fx, T0, 5), [] as Array[Dictionary])
	assert_eq(_cell(_fx(7), T0, 5), [] as Array[Dictionary], "皮膚沒有這一組")


func test_prewarms_in_loop_and_end() -> void:
	var fx := _fx()
	var asked: Array = (fx.ctx.skin as FakeSkin).asked.keys()
	asked.sort()
	assert_eq(asked, [M + "1/e.png", M + "1/i.png", M + "1/l.png"], "滿魂才用的觀眾也在開曲載")


func test_draw_list_is_pure() -> void:
	var fx := _fx()
	_full(fx, T0, true)
	var clock := FxClock.make(fx.ctx.judge, T0 + 0.05, 1.0)
	assert_eq(fx.draw_list(clock), fx.draw_list(clock))


func test_drop_after_seek_into_full_still_plays_end() -> void:
	# 練習模式 seek／A-B 落在滿魂中（reset 不知道滿魂是何時開始的 → 當成早就在循環），之後才掉魂槽：照樣播 End
	var fx := _fx()
	_full(fx, T0, true)
	fx.reset()
	assert_eq(_what(fx.draw_list(FxClock.make(fx.ctx.judge, 10.0, 1.0))).size(), 1, "reset 後還在循環")
	_full(fx, 12.0, false)
	assert_eq(_what(_cell(fx, 12.0, 0)), ["e.png@950"], "掉下來那一刻：End 第 1 格")
	assert_eq(_what(_cell(fx, 12.0, 1)), ["e.png@951"])
	assert_eq(_cell(fx, 12.0, 2), [] as Array[Dictionary], "End 播完不畫")
	_full(fx, 13.0, true)
	assert_eq(_what(_cell(fx, 13.0, 0)), ["i.png@950"], "再滿魂：從 In 重播")


func test_drop_after_reset_while_not_full_plays_no_end() -> void:
	var fx := _fx(1, 99.0)
	fx.reset()
	_full(fx, 12.0, false)
	assert_eq(_cell(fx, 12.0, 0), [] as Array[Dictionary], "reset 時沒滿魂：掉落事件不播 End")


func test_second_drop_event_after_seek_does_not_replay_end() -> void:
	var fx := _fx()
	fx.reset()
	_full(fx, 12.0, false)
	_gauge(fx, 99.0)
	fx.on_event({"type": &"gauge", "t": 20.0, "clear": true, "full": false})
	assert_eq(_cell(fx, 20.0, 0), [] as Array[Dictionary], "已經掉下來過：沒滿魂的第二個掉落事件不重播 End")


func test_no_hittable_notes_loads_nothing() -> void:
	# 沒有咚咔（只有連打）就到不了滿魂：不載
	var fx := _fx(1, 100.0, "5008,")
	assert_eq((fx.ctx.skin as FakeSkin).asked.keys(), [], "沒有可打的音符：不載")
	_full(fx, T0, true)
	assert_eq(_cell(fx, T0, 3), [] as Array[Dictionary])
	assert_eq((_fx(1, 100.0, "1,").ctx.skin as FakeSkin).asked.size(), 3, "有一顆咚就載")


func test_speed_is_72_9_cells_per_real_second_for_ten_seconds() -> void:
	# 假樹的循環只有 4 格：要走滿 10 秒、逐格都對，73.333（每幀 1.2222）與「每拍 20 格」（BPM 120＝40 格／秒）才會紅
	var fx := _fx()
	_full(fx, T0, true)
	for f in 730:
		var want := "i.png@%d" % (950 + f) if f < 4 else "l.png@%d" % (950 + posmod(f - 4, 4))
		var got := _what(_cell(fx, T0, f))
		if got != [want]:
			fail_test("第 %d 格（實際 %.4f 秒）：%s ≠ %s" % [f, (f + 0.5) / FPS, got, want])
			return
	pass_test("730 格都對")
