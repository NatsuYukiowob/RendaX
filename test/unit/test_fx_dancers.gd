extends GutTest

# FxDancers：下段的舞者。元件檔頭 src/view/fx/dancers.gd。
# 皮膚是測試自己建的假樹（test/helpers/aup2_tree.gd），期望值是這裡自己算的：
# - 時鐘：beat（譜面拍）。BPM 120 → 1 拍＝0.5 秒、第一條小節線在譜面 0 秒 → 譜面 t 秒＝第 2t 拍。
# - 循環的相位原點＝譜面 −4.025 秒＝第 −8.05 拍。
# - 循環表 n 筆：一筆＝循環長度（小節×4 拍）／n，但只輪前 n−1 筆（24 筆的表 23 筆一輪，最後一筆沒出現）。
# - 進場 aup2：L 格平均攤在 進場小節×4 拍 上，第 floor(經過拍數／總拍數×L) 格；退場＝進場 aup2 倒著播。
# - aup2 的圖 dst 左上＝場景左上＋(X,Y)＋場景中心−圖尺寸/2；場景左上放在 dancerInX/Y。
# - 門檻＝dancerGaugePercent ÷ 100 × norma（おに 80）：50% → 魂槽 40、100% → 80。

const D := "Image/04.EnsoGame/Dancer/"
## 循環原點：譜面 −4.025 秒（不用背景的 PHASE_ORIGIN −4.033）。測試譜 BPM 120 → −8.05 拍
const ORIGIN_BEAT := -8.05
var _tree: Aup2Tree


## summary() 回固定值的 Judge（舞者只讀 summary().gauge）
class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


func before_each() -> void:
	_tree = Aup2Tree.new()
	var t := _tree
	# 第 1 組：五隻都是型 0。進場 0.5 小節（2 拍）用 aup2（8 格：0.png 從 X 0 走到 7）、循環 1 小節（4 拍）4 筆的表、退場 0.25 小節（1 拍）
	_main(D + "1", {"dancerShowCount": 5, "dancerTypeLock": [0, 0, 0, 0, 0], "dancerGaugePercent": [0, 0, 0, 50, 100]})
	t.config(D + "1/0", {
		"inMotionMeasureCount": 0.5, "loopMotionMeasureCount": 1, "outMotionMeasureCount": 0.25,
		"inMotionBasePoint": 0, "loopMotionBasePoint": 0, "outMotionBasePoint": 0,
		"dancerInX": [100, 200, 300, 400, 500], "dancerInY": [10, 10, 10, 10, 10],
		"dancerLoopX": [110, 210, 310, 410, 510], "dancerLoopY": [20, 20, 20, 20, 20],
		"dancerOutX": [120, 220, 320, 420, 520], "dancerOutY": [30, 30, 30, 30, 30],
		"useSameImageForInOut": true, "useSameMotionForInOut": true,
		"dancerInMotionIndex": [0, 1], "dancerOutMotionIndex": [1, 0], "dancerLoopMotionIndex": [0, 1, 2, 3]})
	t.scene(D + "1/0/In", 50, 60, [Aup2Tree.obj("0.png", 10, 10, [0, 7], "0.00,7.00,直線移動,0")])
	t.png(D + "1/0/In/1.png", 10, 10)
	for i in 4:
		t.png(D + "1/0/Loop/%d.png" % i, 40, 30)
	# 第 2 組（Dancer/0 的形狀）：進場用表（3 筆、基準點 7＝下中）、循環用 aup2（6 格）；型鎖 [0, -1]、只顯示 2 隻
	_main(D + "2", {"dancerShowCount": 2, "dancerTypeLock": [0, -1, -1, -1, -1], "dancerGaugePercent": [0, 50, 0, 0, 0]})
	for ty in 2:
		t.config(D + "2/%d" % ty, {
			"inMotionMeasureCount": 1, "loopMotionMeasureCount": 1, "outMotionMeasureCount": 1,
			"inMotionBasePoint": 7, "loopMotionBasePoint": 7, "outMotionBasePoint": 7,
			"dancerInX": [960, 640], "dancerInY": [1080, 1080], "dancerLoopX": [685, 365], "dancerLoopY": [450, 450],
			"dancerOutX": [960, 640], "dancerOutY": [1080, 1080],
			"useSameImageForInOut": true, "useSameMotionForInOut": true,
			"dancerInMotionIndex": [0, 1, 2], "dancerOutMotionIndex": [2, 1, 0], "dancerLoopMotionIndex": [0]})
		for i in 3:
			t.png(D + "2/%d/In/%d.png" % [ty, i], 54, 63)
		t.scene(D + "2/%d/Loop" % ty, 55, 63, [Aup2Tree.obj("L%d.png" % ty, 5, 5, [0, 5], "0.00,5.00,直線移動,0")])
	# 第 3 組：沒有 MainConfig.json
	t.config(D + "3/0", {"dancerLoopMotionIndex": [0]})
	t.png(D + "3/0/Loop/0.png", 40, 30)
	# 第 4 組：型 0 只給門檻 0 的第 1 隻用（永遠在場、不會進退場），型 1 給第 2 隻（門檻 0）與第 3 隻（50%）。都用表（In/<n>.png），Out 用同一批圖
	_main(D + "4", {"dancerShowCount": 3, "dancerTypeLock": [0, 1, 1, -1, -1], "dancerGaugePercent": [0, 0, 50, 0, 0]})
	for ty in 2:
		t.config(D + "4/%d" % ty, {
			"inMotionMeasureCount": 1, "loopMotionMeasureCount": 1, "outMotionMeasureCount": 1,
			"inMotionBasePoint": 0, "loopMotionBasePoint": 0, "outMotionBasePoint": 0,
			"dancerInX": [0, 0, 0], "dancerInY": [0, 0, 0], "dancerLoopX": [10, 210, 410], "dancerLoopY": [0, 0, 0],
			"dancerOutX": [0, 0, 0], "dancerOutY": [0, 0, 0],
			"useSameImageForInOut": true, "useSameMotionForInOut": true,
			"dancerInMotionIndex": [0, 1], "dancerOutMotionIndex": [1, 0], "dancerLoopMotionIndex": [0, 1, 2]})
		t.png(D + "4/%d/In/0.png" % ty, 20, 20)
		t.png(D + "4/%d/In/1.png" % ty, 20, 20)
		for i in 3:
			t.png(D + "4/%d/Loop/%d.png" % [ty, i], 20, 20)
	# 第 5 組：Config 欄位不全的型（型 0 沒有 loopMotionMeasureCount、型 1 的循環表是空的）：畫不出來，圖不要載
	_main(D + "5", {"dancerShowCount": 2, "dancerTypeLock": [0, 1], "dancerGaugePercent": [0, 0]})
	t.config(D + "5/0", {"inMotionMeasureCount": 1, "outMotionMeasureCount": 1, "dancerInMotionIndex": [0], "dancerLoopMotionIndex": [0, 1]})
	t.config(D + "5/1", {"inMotionMeasureCount": 1, "loopMotionMeasureCount": 1, "outMotionMeasureCount": 1, "dancerInMotionIndex": [0], "dancerLoopMotionIndex": []})
	for ty in 2:
		t.png(D + "5/%d/In/0.png" % ty, 20, 20)
		t.png(D + "5/%d/Loop/0.png" % ty, 20, 20)
		t.png(D + "5/%d/Loop/1.png" % ty, 20, 20)


func after_each() -> void:
	_tree.remove()


func _main(rel_dir: String, data: Dictionary) -> void:
	var dir := _tree.root.path_join(rel_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("MainConfig.json"), FileAccess.WRITE)
	f.store_string("﻿" + JSON.stringify(data))
	f.close()


func _ctx(dancer: int, gauge := 0.0, drum_mode := 0, course := "Oni") -> FxContext:
	var chart := TjaParser.parse("BPM:120\nCOURSE:%s\nLEVEL:5\n#START\n1111,\n1111,\n1111,\n1111,\n#END\n" % course)
	var j := FixedJudge.new(chart.courses[course.to_lower()])
	j.fixed.gauge = gauge
	var c := FxContext.new()
	c.skin = _tree.skin()
	c.layout = Layout.load_default()
	c.judge = j
	c.sets = {"dancer": dancer}
	c.drum_mode = drum_mode
	return c


func _fx(c: FxContext, seed := -1) -> FxDancers:
	var fx := FxDancers.new()
	if seed >= 0:
		fx.rng = RandomNumberGenerator.new()
		fx.rng.seed = seed
	fx.setup(c)
	return fx


func _gauge(fx: FxDancers, g: float) -> void:
	(fx.ctx.judge as FixedJudge).fixed.gauge = g


func _at(fx: FxDancers, now: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, now, speed))


## 清單裡第 slot 隻（x 落在 [base, base+100) 的那一筆）
func _slot_item(items: Array[Dictionary], base: float) -> Dictionary:
	for it in items:
		var x := (it["dst"] as Rect2).position.x
		if x >= base and x < base + 100.0:
			return it
	return {}


func _files(items: Array[Dictionary]) -> Array:
	return items.map(func(it: Dictionary) -> String: return str(it["tex"]).get_file())


func _ev(t: float) -> Dictionary:
	return {"type": &"hit", "t": t}


## 循環表期望值：第 floor(拍−原點) 筆，只輪 [0,1,2]（4 筆的表最後一筆不出現）
func _loop_file(now: float) -> String:
	return "%d.png" % posmod(int(floor(2.0 * now - ORIGIN_BEAT)), 3)


func test_layer_and_order_in_lower() -> void:
	assert_eq(FxDancers.new().layer(), EnsoView.Layer.LOWER)
	assert_true(FxDancers.new().uses_sets(), "照 ctx.sets 的 dancer 組")
	var i := EnsoView.COMPONENTS.find(preload("res://src/view/fx/dancers.gd"))
	assert_gt(i, -1, "COMPONENTS 有舞者")
	assert_lt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/footer.gd")), "舞者進場升上來時被 footer 蓋住")
	assert_lt(i, EnsoView.COMPONENTS.find(preload("res://src/view/fx/gogo_splash.gd")), "火柱的亮點疊在舞者上")


func test_dancer_count_follows_gauge_percent_of_norma() -> void:
	var fx := _fx(_ctx(1, 0.0))
	var xs := func() -> Array:
		var out := _at(fx, 1.0).map(func(it: Dictionary) -> float: return (it["dst"] as Rect2).position.x)
		out.sort()
		return out
	assert_eq(xs.call(), [110.0, 210.0, 310.0], "0%：三隻（循環位置 dancerLoopX）")
	_gauge(fx, 39.99)
	assert_eq(xs.call().size(), 3, "還不到 norma 的 50%")
	_gauge(fx, 40.0)
	assert_eq(xs.call(), [110.0, 210.0, 310.0, 410.0], "魂槽 40＝norma 80 的 50%：第 4 隻")
	_gauge(fx, 79.99)
	assert_eq(xs.call().size(), 4)
	_gauge(fx, 80.0)
	assert_eq(xs.call(), [110.0, 210.0, 310.0, 410.0, 510.0], "達標（norma 的 100%）：第 5 隻")


func test_loop_follows_beats_from_origin_and_skips_last_entry() -> void:
	var fx := _fx(_ctx(1))
	var seen := {}
	for k in 48:  # 12 拍、每 1/4 拍取一次
		var now := k * 0.125 + 0.01
		var it := _slot_item(_at(fx, now), 110.0)
		assert_eq(str(it["tex"]).get_file(), _loop_file(now), "譜面 %.3f 秒" % now)
		assert_eq(it["dst"], Rect2(110, 20, 40, 30), "循環：圖左上在 dancerLoopX/Y、原尺寸")
		seen[str(it["tex"]).get_file()] = true
	assert_false(seen.has("3.png"), "4 筆的表最後一筆不出現")
	assert_eq(str(_slot_item(_at(fx, 0.0), 110.0)["tex"]), D + "1/0/Loop/2.png", "譜面 0 秒＝第 8.05 拍 → 第 2 筆")
	# 原點是 −4.025 秒、不是背景的 PHASE_ORIGIN（−4.033，舞者會早半幀換筆）：第 9.99 拍還在第 0 筆，原點用 −4.033 的話已經換到第 1 筆
	assert_eq(str(_slot_item(_at(fx, 0.97), 110.0)["tex"]), D + "1/0/Loop/0.png", "譜面 0.97 秒＝原點後第 9.99 拍")


func test_in_plays_aup2_stretched_over_measures_from_the_crossing() -> void:
	var fx := _fx(_ctx(1, 39.0))
	fx.on_event(_ev(1.0))  # 第一個事件只記現況（三隻）
	_gauge(fx, 40.5)
	fx.on_event(_ev(2.0))  # 跨過 40：第 4 隻進場
	for k in 8:  # 進場 2 拍＝1 秒、8 格 → 一格 0.125 秒
		var it := _slot_item(_at(fx, 2.0 + k * 0.125 + 0.001), 400.0)
		assert_eq(str(it["tex"]), D + "1/0/In/0.png", "第 %d 格" % k)
		assert_eq((it["dst"] as Rect2).position, Vector2(400 + 20 + k, 10 + 25), "第 %d 格：場景左上在 dancerInX/Y" % k)
	var after := _slot_item(_at(fx, 3.001), 400.0)
	assert_eq(after["dst"], Rect2(410, 20, 40, 30), "2 拍後回循環")
	assert_eq(str(after["tex"]).get_file(), _loop_file(3.001), "接全域相位（進場完接上其他舞者同一筆）")


func test_seek_into_cleared_shows_five_without_entering() -> void:
	var fx := _fx(_ctx(1, 85.0))
	fx.reset()
	for now: float in [5.0, 5.3]:
		var items := _at(fx, now)
		assert_eq(items.size(), 5, "seek 進達標後：直接五隻")
		assert_true(items.all(func(it: Dictionary) -> bool: return str(it["tex"]).contains("/Loop/")), "不補播進場")
	fx.on_event(_ev(5.5))
	assert_true(_at(fx, 5.6).all(func(it: Dictionary) -> bool: return str(it["tex"]).contains("/Loop/")), "seek 後第一個事件只記現況")
	# 演奏中看過三隻 → seek 進第 4 隻在場的位置：seek 前的現況要忘掉，不然第一個事件會當成跨過門檻、補播進場
	var fx2 := _fx(_ctx(1, 39.0))
	fx2.on_event(_ev(1.0))
	fx2.reset()
	_gauge(fx2, 45.0)
	fx2.on_event(_ev(6.0))
	var items := _at(fx2, 6.1)
	assert_eq(items.size(), 4)
	assert_true(items.all(func(it: Dictionary) -> bool: return str(it["tex"]).contains("/Loop/")), "seek 進第 4 隻在場：不補播進場")


func test_drop_plays_in_backwards_then_hides() -> void:
	var fx := _fx(_ctx(1, 45.0))
	fx.on_event(_ev(1.0))
	_gauge(fx, 30.0)
	fx.on_event(_ev(2.0))  # 掉回 40 以下：第 4 隻退場（照設定檔）
	for k in 8:  # 退場 0.25 小節＝1 拍＝0.5 秒、8 格倒著
		var it := _slot_item(_at(fx, 2.0 + k * 0.0625 + 0.001), 420.0)
		assert_eq(str(it["tex"]), D + "1/0/In/0.png")
		assert_eq((it["dst"] as Rect2).position, Vector2(420 + 20 + (7 - k), 30 + 25), "退場第 %d 格：進場 aup2 倒著播、放在 dancerOutX/Y" % k)
	assert_eq(_at(fx, 2.501).size(), 3, "退場完就不畫")
	fx.reset()
	_gauge(fx, 30.0)
	assert_eq(_at(fx, 2.1).size(), 3, "seek 回掉下來之後：不補播退場")


func test_opaque_drum_mode_touches_no_dancer_path() -> void:
	var c := _ctx(1, 90.0, PlayHud.DrumMode.OPAQUE)
	var fx := _fx(c)
	assert_eq((c.skin as FakeSkin).asked.keys(), [], "不透明鼓面：一張都不要")
	assert_eq(fx.textures(), PackedStringArray())
	fx.on_event(_ev(1.0))
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary])


func test_half_speed_dancers_slow_down() -> void:
	var fx := _fx(_ctx(1))
	# 0.5 倍速：實際 1 秒只走譜面 0.5 秒＝1 拍；舞者照拍子，一樣是譜面時間決定第幾筆
	for r in 16:
		var real := r * 0.25 + 0.005
		var it := _slot_item(_at(fx, real * 0.5, 0.5), 110.0)
		assert_eq(str(it["tex"]).get_file(), _loop_file(real * 0.5), "實際 %.3f 秒" % real)
	var fx2 := _fx(_ctx(1, 39.0))
	fx2.on_event(_ev(1.0))
	_gauge(fx2, 41.0)
	fx2.on_event(_ev(2.0))
	# 0.5 倍速下進場 2 拍要實際 2 秒：實際 1 秒（譜面 +0.5）才第 4 格
	assert_eq((_slot_item(_at(fx2, 2.5 + 0.0005, 0.5), 400.0)["dst"] as Rect2).position.x, 400.0 + 20.0 + 4.0)


func test_missing_main_config_draws_nothing() -> void:
	var c := _ctx(3)
	var fx := _fx(c)
	assert_eq((c.skin as FakeSkin).asked.keys(), [], "沒有 MainConfig.json：不載")
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary])
	var none := _ctx(9)  # 皮膚沒有這一組
	assert_eq(_at(_fx(none), 1.0), [] as Array[Dictionary])


func test_table_in_with_bottom_center_base_point_and_aup2_loop() -> void:
	var fx := _fx(_ctx(2, 0.0), 1)
	var loop := _at(fx, 1.0)
	assert_eq(loop.size(), 1, "dancerShowCount 2、第 2 隻要 norma 的 50%")
	# 循環 aup2 6 格攤在 4 拍：第 floor((拍−原點)/4×6) 格；場景左上在 dancerLoopX/Y（aup2 不套基準點）
	var f := posmod(int(floor((2.0 - ORIGIN_BEAT) / 4.0 * 6.0)), 6)
	assert_eq(str(loop[0]["tex"]), D + "2/0/Loop/L0.png", "第 1 隻鎖型 0")
	assert_eq((loop[0]["dst"] as Rect2).position, Vector2(685 + 25 + f, 450 + 29), "aup2 循環第 %d 格" % f)
	_gauge(fx, 0.0)
	fx.on_event(_ev(2.0))
	_gauge(fx, 50.0)
	fx.on_event(_ev(3.0))
	for k in 3:  # 進場 1 小節＝4 拍＝2 秒、3 筆 → 一筆 2/3 秒；基準點 7：圖的下緣中點在 dancerInX/Y
		var items := _at(fx, 3.0 + k * 2.0 / 3.0 + 0.01)
		var it: Dictionary = items.filter(func(x: Dictionary) -> bool: return str(x["tex"]).contains("/In/"))[0]
		assert_eq(str(it["tex"]).get_file(), "%d.png" % k)
		assert_eq(it["dst"], Rect2(640 - 27, 1080 - 63, 54, 63), "第 %d 筆" % k)


func test_type_lock_minus_one_is_drawn_once_at_setup() -> void:
	var picks := {}
	for s in 12:
		var fx := _fx(_ctx(2, 50.0), s)
		var types := _files(_at(fx, 1.0))
		types.sort()
		assert_eq(types[0], "L0.png", "第 1 隻鎖型 0")
		picks[types[1]] = true
		for k in 5:  # reset（seek／A-B）不重抽
			fx.reset()
			var again := _files(_at(fx, 1.0 + k))
			again.sort()
			assert_eq(again, types)
	assert_eq(picks.size(), 2, "型 -1：每次 setup 從有的型裡抽（12 個種子兩型都要抽到）")


func test_prewarms_only_used_types() -> void:
	var c := _ctx(1)
	_fx(c)
	var asked: Array = (c.skin as FakeSkin).asked.keys()
	asked.sort()
	assert_eq(asked, [D + "1/0/In/0.png", D + "1/0/Loop/0.png", D + "1/0/Loop/1.png", D + "1/0/Loop/2.png"],
			"進場 aup2 用到的圖＋循環表輪得到的圖（In/1.png 沒被 aup2 用到、Loop/3.png 是不出現的最後一筆，都不載）")


func test_draw_list_is_pure() -> void:
	var fx := _fx(_ctx(1, 39.0))
	fx.on_event(_ev(1.0))
	_gauge(fx, 45.0)
	fx.on_event(_ev(2.0))
	var clock := FxClock.make(fx.ctx.judge, 2.3, 1.0)
	assert_eq(fx.draw_list(clock), fx.draw_list(clock))


## 過大的組（PNG 路徑防護）。pad.png 是填充用的假 PNG：防護只數 .png 檔的位元組、不解碼，所以內容不必是圖
static func _png_bytes(dir: String) -> int:
	var total := 0
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "png":
			total += FileAccess.open(dir.path_join(f), FileAccess.READ).get_length()
	for d in DirAccess.get_directories_at(dir):
		total += _png_bytes(dir.path_join(d))
	return total


## 把第 set_no 組的 PNG 總位元組補到剛好 total
func _pad_set_to(set_no: int, total: int) -> void:
	var dir := _tree.root.path_join(D + str(set_no))
	var need := total - _png_bytes(dir)
	assert_gt(need, 0, "測試的假組比目標小")
	var f := FileAccess.open(dir.path_join("pad.png"), FileAccess.WRITE)
	var pad := PackedByteArray()
	pad.resize(need)
	f.store_buffer(pad)
	f.close()


func _asked_dancer(c: FxContext) -> Array:
	return (c.skin as FakeSkin).asked.keys().filter(func(k: String) -> bool: return k.contains("Dancer/"))


func test_oversized_png_set_loads_nothing_and_warns_once() -> void:
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)
	var c := _ctx(1, 90.0)
	var fx := _fx(c)
	assert_eq(_asked_dancer(c), [], "超過門檻：連 Dancer/ 的一張都不要")
	assert_eq(fx.textures(), PackedStringArray())
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary], "不畫舞者")
	fx.on_event(_ev(1.0))
	_gauge(fx, 10.0)
	fx.on_event(_ev(2.0))
	assert_eq(_at(fx, 2.1), [] as Array[Dictionary], "事件、退場也不噴錯、不畫")
	assert_eq(fx.set_bytes, FxDancers.PNG_SET_BYTES_MAX + 1)
	assert_push_warning("Dancer/1：PNG 至少 %d bytes" % (FxDancers.PNG_SET_BYTES_MAX + 1), "只有 setup 警告一次，訊息含組號與位元組")


func test_png_set_exactly_at_limit_still_loads() -> void:
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX)
	var c := _ctx(1)
	var fx := _fx(c)
	assert_eq(fx.set_bytes, FxDancers.PNG_SET_BYTES_MAX)
	assert_gt(_asked_dancer(c).size(), 0, "剛好在門檻上：照載")
	assert_eq(_at(fx, 1.0).size(), 3)
	assert_push_warning_count(0)


func test_opaque_drum_mode_does_not_even_count_bytes() -> void:
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)
	var c := _ctx(1, 90.0, PlayHud.DrumMode.OPAQUE)
	var fx := _fx(c)
	assert_eq(_asked_dancer(c), [])
	assert_eq(fx.set_bytes, -1, "不透明鼓面：連位元組都不算")
	assert_push_warning_count(0)


func test_missing_set_dir_is_not_an_engine_error() -> void:
	var fx := _fx(_ctx(9))  # 皮膚沒有第 9 組：先看目錄在不在，不然 DirAccess 會報引擎錯誤
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary])
	assert_push_warning_count(0)


func test_in_out_images_only_for_types_that_can_enter_or_leave() -> void:
	var c := _ctx(4)
	var fx := _fx(c)
	var asked: Array = (c.skin as FakeSkin).asked.keys()
	asked.sort()
	assert_eq(asked, [D + "4/0/Loop/0.png", D + "4/0/Loop/1.png", D + "4/1/In/0.png", D + "4/1/In/1.png", D + "4/1/Loop/0.png", D + "4/1/Loop/1.png"],
			"型 0 只給門檻 0 的槽（開場就在場上、不會進退場）：只載 Loop；型 1 有門檻 50% 的槽：In／Out 也載")
	assert_eq(_at(fx, 1.0).size(), 2, "門檻 0 的兩隻照畫（循環）")
	# 型 1 的第 3 隻進場、退場照播（In 圖有載）
	_gauge(fx, 39.0)
	fx.on_event(_ev(1.0))
	_gauge(fx, 41.0)
	fx.on_event(_ev(2.0))
	assert_true(_at(fx, 2.1).any(func(it: Dictionary) -> bool: return str(it["tex"]).contains("4/1/In/")), "進場用得到 In 圖")
	assert_eq((c.skin as FakeSkin).asked.size(), asked.size(), "演奏中沒再要新的圖")


func test_threshold_zero_slots_never_use_in_or_out_even_if_gauge_moves() -> void:
	var fx := _fx(_ctx(4, 100.0))
	fx.on_event(_ev(1.0))
	_gauge(fx, 0.0)
	fx.on_event(_ev(2.0))
	assert_eq(_at(fx, 2.1).size(), 3, "魂槽掉到 0：門檻 0 的兩隻還在、第 3 隻退場中（Out 用 In 的圖）")
	var items := _at(fx, 5.0)  # 退場 1 小節＝2 秒播完
	assert_eq(items.size(), 2, "門檻 0 的兩隻不退場")
	assert_true(items.all(func(it: Dictionary) -> bool: return str(it["tex"]).contains("/Loop/")), "沒有進退場的圖")


func test_unusable_type_config_loads_no_images() -> void:
	var c := _ctx(5)
	var fx := _fx(c)
	assert_eq((c.skin as FakeSkin).asked.keys(), [], "缺 loopMotionMeasureCount／循環表是空的：先判斷畫不出來、不載圖（不是載了再丟）")
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary])
	assert_eq(fx.textures(), PackedStringArray())


func test_pass_line_follows_the_courses_norma() -> void:
	# 門檻＝百分比 × 這個難度的過關線（Rules.norma：easy 60、normal／hard 70、oni 80），不是寫死 80
	for row: Array in [["Easy", 60.0], ["Normal", 70.0], ["Hard", 70.0], ["Oni", 80.0]]:
		var norma: float = row[1]
		var fx := _fx(_ctx(1, 0.0, 0, row[0]))
		var count := func() -> int: return _at(fx, 1.0).size()
		_gauge(fx, norma * 0.5 - 0.01)
		assert_eq(count.call(), 3, "%s：50%% 的線（%.1f）以下三隻" % [row[0], norma * 0.5])
		_gauge(fx, norma * 0.5)
		assert_eq(count.call(), 4, "%s：魂槽 %.1f＝過關線的 50%%：第 4 隻" % [row[0], norma * 0.5])
		_gauge(fx, norma - 0.01)
		assert_eq(count.call(), 4, row[0])
		_gauge(fx, norma)
		assert_eq(count.call(), 5, "%s：魂槽 %.1f＝過關線：第 5 隻" % [row[0], norma])


# ---- 皮膚包涵蓋的組不受 PNG 位元組防護----
const Bake := preload("res://tools/skin_bake.gd")


## 第 set_no 組底下全部 PNG 的皮膚相對路徑
func _set_pngs(set_no: int) -> PackedStringArray:
	var out := PackedStringArray()
	var stack: Array[String] = [D + str(set_no)]
	while not stack.is_empty():
		var rel: String = stack.pop_back()
		var abs_dir := _tree.root.path_join(rel)
		for f in DirAccess.get_files_at(abs_dir):
			if f.get_extension() == "png":
				out.append(rel.path_join(f))
		for d in DirAccess.get_directories_at(abs_dir):
			stack.append(rel.path_join(d))
	return out


## 真的 SkinLoader（不是 FakeSkin）掛在假樹上，包放在樹底下 packs/；covered＝包涵蓋的舞者組（"dancer/<n>"）
func _packed_ctx(dancer: int, covered: Array, gauge := 0.0) -> FxContext:
	var packs := _tree.root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var entries := []
	for set_no: int in covered:
		var spec := {"group": "dancer/%d" % set_no, "pack": "dancer-%d.tpk" % set_no, "items": _set_pngs(set_no)}
		entries.append(Bake.bake_group(_tree.root, spec, packs, "rgba8", "atlas")["entry"])
	assert_eq(Bake.write_manifest(packs, "rgba8", entries), OK)
	var c := _ctx(dancer, gauge)
	c.skin = SkinLoader.new(_tree.root, packs)
	return c


func test_set_covered_by_a_pack_ignores_the_png_byte_limit() -> void:
	var c := _packed_ctx(1, [1])
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)  # PNG 資料夾還在、而且超過門檻：先問包，包有就照載
	var fx := _fx(c)
	assert_eq(fx.set_bytes, -1, "走包的組不算 PNG 位元組")
	assert_gt(fx.textures().size(), 0)
	assert_eq(_at(fx, 1.0).size(), 3, "照常畫")
	assert_true(c.skin.texture(fx.textures()[0]) is AtlasTexture, "圖是從包拿的")
	assert_push_warning_count(0)


func test_set_not_covered_by_the_pack_is_still_limited() -> void:
	var c := _packed_ctx(1, [2])  # 包只涵蓋第 2 組
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)
	var fx := _fx(c)
	assert_eq(fx.textures(), PackedStringArray(), "第 1 組不在包裡、PNG 超過門檻 → 不載")
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary])
	assert_push_warning_count(1)


func test_set_in_a_stale_pack_is_still_limited() -> void:
	# 包涵蓋這一組但過期（來源 PNG 大小變了）→ 貼圖全走 PNG，防護不能跳過
	var c := _packed_ctx(1, [1])
	var rel := D + "1/0/In/1.png"
	var other := Image.create_empty(30, 30, false, Image.FORMAT_RGBA8)
	other.fill_rect(Rect2i(3, 3, 9, 9), Color8(200, 40, 90, 255))
	other.save_png(_tree.root.path_join(rel))  # 同名、大小不同
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)
	var fx := _fx(c)
	assert_eq(fx.textures(), PackedStringArray())
	assert_push_warning_count(2, "過期的包一次、超過門檻一次")


func test_png_bytes_stops_counting_once_over_the_limit() -> void:
	var dir := _tree.root.path_join("bytes_probe")
	for sub in ["a", "b", "c"]:
		DirAccess.make_dir_recursive_absolute(dir.path_join(sub))
		for i in 4:
			var f := FileAccess.open(dir.path_join(sub).path_join("%d.png" % i), FileAccess.WRITE)
			f.store_buffer(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]))
			f.close()
	assert_eq(FxDancers._png_bytes(dir), 120, "沒有上限：全部加起來")
	var cut := FxDancers._png_bytes(dir, 25)
	assert_gt(cut, 25, "超過上限才停")
	assert_lt(cut, 120, "提早 return，沒有掃完整個資料夾（含子資料夾）")


## 建一個探針資料夾：spec＝{子資料夾（"" 是根）: [每個 .png 的位元組數…]}
func _probe(name: String, spec: Dictionary) -> String:
	var dir := _tree.root.path_join(name)
	for sub: String in spec:
		var d: String = dir.path_join(sub) if sub != "" else dir
		DirAccess.make_dir_recursive_absolute(d)
		var n := 0
		for size: int in spec[sub]:
			var f := FileAccess.open(d.path_join("%d.png" % n), FileAccess.WRITE)
			var b := PackedByteArray()
			b.resize(size)
			f.store_buffer(b)
			f.close()
			n += 1
	return dir


func test_png_bytes_boundaries() -> void:
	# 剛好等於門檻不算超過（回完整總和）、差 1 就算；子資料夾拿到的上限是「門檻 − 已累加」；排除檔名大小寫與非 .png
	var tree := _probe("edge", {"": [10, 10], "s": [10, 10]})  # 總共 40
	assert_eq(FxDancers._png_bytes(tree, 40), 40, "總量剛好等於門檻：不超過")
	assert_eq(FxDancers._png_bytes(tree, 39), 40, "門檻差 1：超過（回已累加的）")
	assert_eq(FxDancers._png_bytes(tree, 20), 30, "根目錄剛好等於門檻：還沒超過、要繼續掃子資料夾（子資料夾上限 0、數到第一個檔 10 就停 → 30；>= 會在根停在 20）")
	assert_eq(FxDancers._png_bytes(tree), 40, "沒有門檻：全部")
	# 子資料夾 s 有 4 個檔、根 20 + 40 = 60：門檻 35 → s 的上限是 15，數到 20 就停 → 40（上限給成 35 會數到 40 → 60）
	var big_sub := _probe("edge_sub", {"": [10, 10], "s": [10, 10, 10, 10]})
	assert_eq(FxDancers._png_bytes(big_sub, 35), 40, "子資料夾的上限＝門檻 − 已累加")
	# 兩個子資料夾 20 與 30（目錄順序不保證）：根 20、門檻 60 → 前一個子資料夾若是 t（30）給 s 的上限是 10，數到 20 停 → 70；
	# 若先 s（20）、t 的上限是 20，數到 30 停 → 70（上限少 1 的話 t 在 20 就停 → 60）
	var two := _probe("edge_two", {"": [10, 10], "s": [10, 10], "t": [10, 10, 10]})
	assert_eq(FxDancers._png_bytes(two, 60), 70, "兩個子資料夾：兩種順序都是 70")
	# 非 .png 不算、副檔名大小寫不分
	var mixed := _probe("edge_ext", {"": [10]})
	var f := FileAccess.open(mixed.path_join("x.txt"), FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3, 4, 5]))
	f.close()
	f = FileAccess.open(mixed.path_join("Y.PNG"), FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3]))
	f.close()
	assert_eq(FxDancers._png_bytes(mixed), 13, ".txt 不算、.PNG 算")


func test_set_in_a_truncated_pack_is_still_limited() -> void:
	# 包的索引完好但檔案被截斷：整包不用 → 防護不跳過（否則逐張讀未裁切的 PNG）
	var c := _packed_ctx(1, [1])
	_pad_set_to(1, FxDancers.PNG_SET_BYTES_MAX + 1)
	var path := _tree.root.path_join("packs/dancer-1.tpk")
	var f := FileAccess.open(path, FileAccess.READ)
	var head := f.get_buffer(f.get_length() - 64)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(head)
	f.close()
	var fx := _fx(c)
	assert_eq(fx.textures(), PackedStringArray(), "不載舞者")
	assert_push_warning_count(2, "包被截斷一次、超過門檻一次")
