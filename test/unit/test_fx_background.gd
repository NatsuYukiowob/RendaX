extends GutTest

# FxBackground：選組、aup2 上下段、達標換 Clear。
# 元件檔頭 src/view/fx/background.gd。
# 皮膚是測試自己建的假樹（test/helpers/aup2_tree.gd：手寫的小 aup2＋空白 PNG），期望值是這裡自己算的：
#   aup2 原點＝場景中心；圖的 dst 左上＝場景原點＋(X,Y)＋場景中心−圖尺寸/2；上段場景放在 (0,0)、下段放在 (0,540)（layout upper_bg／lower_bg）。
# 時鐘：背景是 real（aup2 60fps 實際時間）。第 F 格＝floor((now − ORIGIN)／speed × 60)，ORIGIN＝譜面 −4.033033 秒。

const ORIGIN := -4.033033
const B := "Image/04.EnsoGame/Background/"
var _tree: Aup2Tree


## summary() 回固定值的 Judge（背景只讀 summary().cleared）
class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


func before_each() -> void:
	_tree = Aup2Tree.new()
	var t := _tree
	# 上段第 1 組：兩層，長度 100 與 7（各自循環）
	t.scene(B + "Upper/1/Normal_1P/0", 1920, 276, [Aup2Tree.obj("a.png", 100, 50, [0, 99], "0.00,-99.00,直線移動,0")])
	t.scene(B + "Upper/1/Normal_1P/1", 1920, 276, [Aup2Tree.obj("b.png", 40, 20, [0, 6], "0.00,6.00,直線移動,0")])
	t.scene(B + "Upper/1/Normal_2P/0", 1920, 276, [Aup2Tree.obj("p2.png", 40, 20, [0, 6])])
	t.scene(B + "Upper/1/Clear_1P/0", 1920, 276, [Aup2Tree.obj("c.png", 60, 30, [0, 99], "0.00,-99.00,直線移動,0")])
	t.scene(B + "Upper/1/Clear_2P/0", 1920, 276, [Aup2Tree.obj("p2c.png", 60, 30, [0, 99])])
	# 上段第 2 組：達標目錄叫 Clear（Upper/0–4 的寫法）
	t.scene(B + "Upper/2/Normal_1P/0", 1920, 276, [Aup2Tree.obj("a2.png", 100, 50, [0, 9])])
	t.scene(B + "Upper/2/Clear/0", 1920, 276, [Aup2Tree.obj("c2.png", 100, 50, [0, 9])])
	# 下段：Normal/0 一張 1920×540；Clear/0 的 In 10 格（i.png 走 X 0→9）、循環 30 格（k.png 走 X 0→29）
	t.scene(B + "Lower/Normal/0/0", 1920, 540, [Aup2Tree.obj("n.png", 1920, 540, [0, 59])])
	t.scene(B + "Lower/Clear/0/0", 1920, 540, [Aup2Tree.obj("i.png", 20, 10, [0, 9], "0.00,9.00,直線移動,0"),
			Aup2Tree.obj("k.png", 20, 10, [10, 39], "0.00,29.00,直線移動,0")])
	t.config(B + "Lower/Clear/0", {"bgInEndFrame": 10, "songGenreID": "default", "useFooter": true})


func after_each() -> void:
	_tree.remove()


func _bg(sets: Dictionary, cleared := false) -> FxBackground:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:5\n#START\n1111,\n#END\n")
	var j := FixedJudge.new(chart.courses["oni"])
	j.fixed.cleared = cleared
	var c := FxContext.new()
	c.skin = _tree.skin()
	c.layout = Layout.load_default()
	c.judge = j
	c.sets = sets
	var bg := FxBackground.new()
	bg.setup(c)
	return bg


## 第 F 格（speed 1）的譜面秒
func _now(frame: int) -> float:
	return ORIGIN + frame / 60.0


func _at(bg: FxBackground, frame: int, speed := 1.0) -> Array[Dictionary]:
	return bg.draw_list(FxClock.make(null, ORIGIN + frame / 60.0 * speed, speed))


func _files(items: Array[Dictionary]) -> Array:
	return items.map(func(it: Dictionary) -> String: return str(it["tex"]).get_file() if it.has("tex") else "rect")


func _item(items: Array[Dictionary], file: String) -> Dictionary:
	for it in items:
		if it.has("tex") and str(it["tex"]).get_file() == file:
			return it
	return {}


func _set_cleared(bg: FxBackground, on: bool) -> void:
	(bg.ctx.judge as FixedJudge).fixed.cleared = on


func test_upper_layers_each_loop_and_sit_at_upper_bg() -> void:
	var bg := _bg({"upper": 1})
	var items := _at(bg, 30)
	assert_eq(_files(items), ["a.png", "b.png", "n.png"], "上段 layer 0 → 1，再下段；_2P 不畫")
	# a.png：第 30 格 X＝−30 → 左上 (960−30−50, 138−25)
	assert_eq(items[0]["dst"], Rect2(880, 113, 100, 50))
	assert_eq(items[0]["tex"], B + "Upper/1/Normal_1P/0/a.png", "tex 是皮膚相對路徑")
	# b.png：長度 7 → 第 30 格取第 2 格，X＝2 → 左上 (960+2−20, 138−10)
	assert_eq(items[1]["dst"], Rect2(942, 128, 40, 20))
	# 第 130 格：a 的長度 100 → 第 30 格，同一個位置
	assert_eq(_at(bg, 130)[0]["dst"], Rect2(880, 113, 100, 50), "每層對自己的長度循環")


func test_lower_scene_sits_at_lower_bg() -> void:
	var items := _at(_bg({"upper": 1}), 0)
	assert_eq(_item(items, "n.png")["dst"], Rect2(0, 540, 1920, 540), "下段場景原點＝lower_bg (0,540)")


func test_phase_before_origin_still_loops() -> void:
	# 開演（−2.0s）早於原點的譜面也要有東西畫：第 −3 格＝長度 100 的第 97 格
	var items := _at(_bg({"upper": 1}), -3)
	assert_eq(items[0]["dst"], Rect2(960 - 97 - 50, 113, 100, 50))


func test_scene_overflow_is_clipped() -> void:
	# 800×300 的圖放在左右兩端（一張左右反転）、一張轉 45° 的放在左緣：不轉的裁到場景 1920×276，轉的整張照畫
	var o_left := Aup2Tree.obj("w.png", 800, 300, [0, 9], "-900.00")
	var o_right := Aup2Tree.obj("wf.png", 800, 300, [0, 9], "900.00")
	o_right["flip_h"] = true
	var o_rot := Aup2Tree.obj("r.png", 100, 100, [0, 9], "-960.00")
	o_rot["rot"] = "45.00"
	_tree.scene(B + "Upper/3/Normal_1P/0", 1920, 276, [o_left, o_right, o_rot])
	var items := _at(_bg({"upper": 3}), 0)
	# w：中心 (60,138) → 佔 [−340,460]×[−12,288]，裁成 [0,460]×[0,276]；src 從左裁 340、上裁 12
	var w := _item(items, "w.png")
	assert_eq(w["dst"], Rect2(0, 0, 460, 276))
	assert_eq(w["src"], Rect2(340, 12, 460, 276))
	# wf：中心 (1860,138) → 佔 [1460,2260]，右邊裁 340；左右反転：畫面右緣對到素材左緣 → src 從左裁 340，dst 寬取負
	var wf := _item(items, "wf.png")
	assert_eq(wf["dst"], Rect2(1460, 0, -460, 276))
	assert_eq(wf["src"], Rect2(340, 12, 460, 276))
	var r := _item(items, "r.png")
	assert_eq(r["dst"], Rect2(-50, 88, 100, 100), "旋轉的不裁（超出的落在黑邊，由 PlayHud 塗黑）")
	assert_almost_eq(float(r["rot"]), deg_to_rad(45.0), 1e-6)


func test_clipping_drops_items_fully_outside() -> void:
	_tree.scene(B + "Upper/3/Normal_1P/0", 1920, 276, [Aup2Tree.obj("w.png", 100, 50, [0, 9], "-1200.00")])
	assert_eq(_item(_at(_bg({"upper": 3}), 0), "w.png"), {}, "整張在場景外 → 不放進清單")


func test_clear_crossfades_upper_and_plays_lower_in() -> void:
	var bg := _bg({"upper": 1, "lower_clear": 0})
	var t0 := _now(530)
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": t0, "clear": true, "full": false})
	# 第 0 幀：上段 Normal＋Clear（α 1/8，接同一個相位：第 530 格＝長度 100 的第 30 格，不是從第 0 格起）；下段 Normal 墊底＋In 第 1 格
	var f0 := _at(bg, 530)
	assert_eq(_files(f0), ["a.png", "b.png", "c.png", "n.png", "i.png"])
	assert_almost_eq((_item(f0, "c.png")["mod"] as Color).a, 1.0 / 8.0, 1e-6)
	assert_eq(_item(f0, "c.png")["dst"], Rect2(960 - 30 - 30, 138 - 15, 60, 30), "Clear 接全域相位（X＝−30）")
	assert_eq(_item(f0, "i.png")["dst"], Rect2(960 + 1 - 10, 540 + 270 - 5, 20, 10), "觸發那幀是 In 的第 1 格")
	var f6 := _at(bg, 536)
	assert_almost_eq((_item(f6, "c.png")["mod"] as Color).a, 7.0 / 8.0, 1e-6)
	var f7 := _at(bg, 537)
	assert_eq(_files(f7), ["c.png", "n.png", "i.png"], "第 7 幀 α 到 1：上段只剩 Clear")
	assert_eq((_item(f7, "c.png")["mod"] as Color).a, 1.0)
	# In 共 10 格（第 0..9 格）：第 8 幀是第 9 格（Normal 還墊著），第 9 幀進循環（第 10 格，只剩 Clear）
	var f8 := _at(bg, 538)
	assert_eq(_files(f8).slice(1), ["n.png", "i.png"])
	assert_eq(_item(f8, "i.png")["dst"].position.x, 960.0 + 9 - 10)
	var f9 := _at(bg, 539)
	assert_eq(_files(f9), ["c.png", "k.png"], "In 播完下段只畫 Clear")
	assert_eq(_item(f9, "k.png")["dst"].position.x, 960.0 + 0 - 10, "循環段的第一格（第 10 格）")
	# 長度 40、In 10：第 40 格之後接第 10 格（不是第 0 格）
	var f39 := _at(bg, 569)
	assert_eq(_files(f39), ["c.png", "k.png"])
	assert_eq(_item(f39, "k.png")["dst"].position.x, 960.0 + 0 - 10, "第 39 幀＝第 40 格 → 繞回第 10 格")


func test_seek_into_cleared_skips_fade_and_in() -> void:
	# reset 後 judge 已達標、沒有事件：直接是 Clear 的循環段
	var bg := _bg({"upper": 1, "lower_clear": 0}, true)
	bg.reset()
	var items := _at(bg, 5)
	assert_eq(_files(items), ["c.png", "k.png"], "不畫 Normal、不補播 In")
	assert_eq((_item(items, "c.png")["mod"] as Color).a, 1.0)
	# 第 5 格在循環段的位置：10＋(5−10) mod 30＝35 → k.png X＝25
	assert_eq(_item(items, "k.png")["dst"].position.x, 960.0 + 25 - 10)


func test_drop_below_clear_returns_to_normal_and_clear_again_replays_in() -> void:
	var bg := _bg({"upper": 1, "lower_clear": 0})
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(100), "clear": true, "full": false})
	_set_cleared(bg, false)
	bg.on_event({"type": &"gauge", "t": _now(200), "clear": false, "full": false})
	assert_eq(_files(_at(bg, 200)), ["a.png", "b.png", "n.png"], "掉回未達標：直接回 Normal")
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(300), "clear": true, "full": false})
	var items := _at(bg, 300)
	assert_almost_eq((_item(items, "c.png")["mod"] as Color).a, 1.0 / 8.0, 1e-6, "再達標：重新淡入")
	assert_eq(_item(items, "i.png")["dst"].position.x, 960.0 + 1 - 10, "再達標：In 從第 1 格重播")


func test_reset_forgets_the_clear_time() -> void:
	# seek 回頭：事件記的達標時刻要清掉，不然（1）seek 到那個時刻之前會算成「達標第 0 幀」卡在淡入第 1 幀，
	# （2）順播再達標時 on_event 的「已有時刻就不覆蓋」守衛會留著舊時刻，淡入與 In 直接跳過
	var bg := _bg({"upper": 1, "lower_clear": 0})
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	bg.reset()
	# （1）seek 回第 5 格、judge 仍是達標（沒有事件）：直接是 Clear 循環段，不淡入、不補播 In
	var early := _at(bg, 5)
	assert_eq(_files(early), ["c.png", "k.png"], "reset 後沒有事件：不畫 Normal、不補 In")
	assert_eq((_item(early, "c.png")["mod"] as Color).a, 1.0)
	# （2）再回到未達標、順播到第 800 格才達標：這是新的一次，從第 0 幀淡入
	_set_cleared(bg, false)
	bg.reset()
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(800), "clear": true, "full": false})
	var again := _at(bg, 800)
	assert_almost_eq((_item(again, "c.png")["mod"] as Color).a, 1.0 / 8.0, 1e-6, "新的達標：從第 0 幀淡入")
	assert_eq(_item(again, "i.png")["dst"].position.x, 960.0 + 1 - 10, "新的達標：In 從第 1 格起")


func test_half_speed_fade_and_in_follow_real_time() -> void:
	# 0.5 倍速：達標後的淡入與 In 照實際時間（第 k 個實際幀＝譜面走 k/60×0.5 秒），不是跟譜面秒慢一倍
	var bg := _bg({"upper": 1, "lower_clear": 0})
	var t0 := _now(530)
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": t0, "clear": true, "full": false})
	var at := func(k: int) -> Array[Dictionary]:
		return bg.draw_list(FxClock.make(null, t0 + k / 60.0 * 0.5, 0.5))
	var k3: Array[Dictionary] = at.call(3)
	assert_almost_eq((_item(k3, "c.png")["mod"] as Color).a, 4.0 / 8.0, 1e-6, "實際第 3 幀 α＝4/8")
	assert_eq(_item(k3, "i.png")["dst"].position.x, 960.0 + 4 - 10, "In 第 4 格")
	var k7: Array[Dictionary] = at.call(7)
	assert_eq((_item(k7, "c.png")["mod"] as Color).a, 1.0, "實際第 7 幀淡入完")
	assert_eq(_item(k7, "i.png")["dst"].position.x, 960.0 + 8 - 10, "In 第 8 格，Normal 還墊著")
	assert_true(_files(k7).has("n.png"))
	var k9: Array[Dictionary] = at.call(9)
	assert_eq(_files(k9), ["c.png", "k.png"], "實際第 9 幀 In 播完")


func test_half_speed_background_keeps_real_time() -> void:
	# 0.5 倍速：譜面前進 0.5 秒＝實際 1 秒＝60 格，跟 1.0 倍速前進 1 秒一樣
	var bg := _bg({"upper": 1})
	var slow0 := bg.draw_list(FxClock.make(null, 10.0, 0.5))
	var slow1 := bg.draw_list(FxClock.make(null, 10.5, 0.5))
	var dx := (slow0[0]["dst"] as Rect2).position.x - (slow1[0]["dst"] as Rect2).position.x
	assert_eq(posmod(int(dx), 100), 60, "a.png 每格 1px、長度 100：實際 1 秒走 60 格")
	# 相位是 clock.real 的函數：0.5 倍速、譜面 10 秒＝第 floor((10+4.033033)/0.5×60)＝1683 格 → a.png 第 83 格（不是第 0 格）
	assert_eq((slow0[0]["dst"] as Rect2).position.x, 960.0 - 83 - 50)


func test_reset_keeps_phase() -> void:
	# 變速／seek 的 reset() 不把相位歸零：同一個時鐘畫出來一樣
	var bg := _bg({"upper": 1})
	var clock := FxClock.make(null, 12.3, 0.75)
	var before := bg.draw_list(clock)
	bg.reset()
	assert_eq(bg.draw_list(clock), before)


func test_upper_clear_dir_named_clear_for_sets_0_to_4() -> void:
	var bg := _bg({"upper": 2}, true)
	assert_eq(_files(_at(bg, 0)).slice(0, 1), ["c2.png"], "Upper/2 的達標目錄叫 Clear")


func test_missing_aup2_falls_back_to_static_pictures() -> void:
	_tree.png(B + "Upper/4/Normal_1P/0/0.png", 492, 232)
	_tree.png(B + "Upper/4/Normal_1P/0/1_0.png", 492, 350)
	_tree.png(B + "Lower/Normal/4/0/bg.png", 1920, 540)
	var items := _at(_bg({"upper": 4, "lower": 4}), 0)
	assert_eq(_files(items), ["rect", "0.png", "1_0.png", "bg.png"])
	assert_eq(items[1]["dst"], Rect2(0, 0, 1920, 540))
	assert_true(items[1]["tile"], "上段素材是 tile：平鋪不拉伸")
	assert_eq(items[2]["dst"], Rect2(0, 0, 1920, 350), "紙垂只鋪一列")
	assert_eq(items[3]["dst"], Rect2(0, 540, 1920, 540))


func test_lower_clear_without_config_has_no_in() -> void:
	_tree.scene(B + "Lower/Clear/1/0", 1920, 540, [Aup2Tree.obj("q.png", 20, 10, [0, 19], "0.00,19.00,直線移動,0")])
	var bg := _bg({"lower_clear": 1})
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(0), "clear": true, "full": false})
	var items := _at(bg, 0)
	assert_eq(_files(items).slice(-1), ["q.png"], "沒有 bgInEndFrame：不墊 Normal")
	assert_false(_files(items).has("n.png"))
	assert_eq(_item(items, "q.png")["dst"].position.x, 960.0 + 1 - 10, "一樣從第 1 格起")
	assert_engine_error_count(0)


func test_dropped_cache_is_freed_by_later_frames_and_redraw_right_after_drop_is_correct() -> void:
	# 達標後 drop 的 Normal 快取分幀放掉（元件每幀替兩個 Normal 疊放一批）；drop 後馬上又需要（掉回未達標）畫面一樣
	var bg := _bg({"upper": 1, "lower_clear": 0})
	var before := _at(bg, 100)
	for f in 100:  # 把上段兩層（100 與 7 格）記滿
		_at(bg, f)
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	_at(bg, 537)
	assert_eq(bg._upper.cached_items(), 0, "前提：淡入完成、上段 Normal 已 drop")
	assert_gt(bg._upper.grave_keys(), 0, "舊清單在待釋放區（不是在 drop 那一幀同步放掉）")
	_set_cleared(bg, false)
	bg.on_event({"type": &"gauge", "t": _now(600), "clear": false, "full": false})
	assert_eq(_at(bg, 100), before, "drop 之後馬上又需要：畫對")
	var live := bg._upper.cached_items()
	assert_gt(live, 0)
	var frames := 0
	while bg._upper.grave_keys() > 0 and frames < 1000:
		_at(bg, 101 + frames)  # 每幀一次 draw_list
		frames += 1
	assert_eq(bg._upper.grave_keys(), 0, "之後的幀把待釋放區放完（忘了每幀放就永遠不放）")
	assert_lte(frames, ceili(107 / float(Aup2Stack.GRAVE_PER_FRAME)) + 1, "幾幀內放完")


func test_lower_normal_graveyard_is_freed_by_later_frames_too() -> void:
	# 另一半：元件每幀替「兩個」Normal 疊（上段、下段）各放一批待釋放區；原本只有上段有測試，漏掉下段的 trickle 不會有人發現
	var bg := _bg({"upper": 1, "lower_clear": 0})
	for f in 60:  # 把下段 Normal（60 格）記滿
		_at(bg, f)
	assert_gt(bg._lower.cached_items(), 0, "前提：下段有快取")
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	_at(bg, 539)
	assert_eq(bg._lower.cached_items(), 0, "前提：In 播完、下段 Normal 已 drop")
	var left := bg._lower.grave_keys()
	assert_gt(left, 0, "前提：下段舊清單在待釋放區")
	var frames := 0
	while bg._lower.grave_keys() > 0 and frames < 1000:
		_at(bg, 540 + frames)
		frames += 1
	assert_eq(bg._lower.grave_keys(), 0, "之後的幀把下段的待釋放區也放完")
	assert_lte(frames, ceili(left / float(Aup2Stack.GRAVE_PER_FRAME)) + 1, "每幀放 GRAVE_PER_FRAME 個鍵")


func test_no_prefill_once_cleared() -> void:
	# 達標之後 Clear 疊自己在畫、每一格都命中：不能再每幀補快取（補的是「還沒到的格」，達標後純屬浪費、也會在演奏中吃時間）
	var bg := _bg({"upper": 1, "lower_clear": 0})
	for f in 3:  # 達標前只補了幾格（總共 140 格）
		_at(bg, f)
	var partial := _clear_items(bg)
	assert_gt(partial, 0, "前提：有補")
	assert_lt(partial, 140, "前提：還沒補完")
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	_at(bg, 530)  # 達標後的第一次畫：把這一格自己的清單記進去
	var after_first := _clear_items(bg)
	for k in range(1, 9):  # 同一格內不同的時鐘（real 不同）：只有「補快取」會多記東西，畫同一格不會
		bg.draw_list(FxClock.make(null, _now(530) + 0.001 * k, 1.0))
	assert_eq(_clear_items(bg), after_first, "達標後不再補快取")


func _clear_items(bg: FxBackground) -> int:
	return bg._upper_clear.cached_items() + bg._lower_clear.cached_items()


func test_clear_stacks_are_prefilled_before_clear_with_a_small_budget() -> void:
	# Clear 疊在達標前每幀補一小批快取；達標之後每一格都命中（不再新增筆數）
	var bg := _bg({"upper": 1, "lower_clear": 0})
	assert_eq(_clear_items(bg), 0, "setup 不算（不吃開曲時間）")
	var budget := Aup2Stack.PREFILL_ITEMS
	var frames := 0
	var biggest := 0
	while frames < 200:
		var before := _clear_items(bg)
		_at(bg, frames)
		var grew := _clear_items(bg) - before
		biggest = maxi(biggest, grew)
		frames += 1
		if grew == 0:
			break
	assert_lte(biggest, budget + 1, "每幀最多多算預算那麼多（這組每格 1 筆）")
	assert_gt(biggest, 0, "有在補")
	assert_eq(bg._upper_clear.cached_items(), 100, "上段 Clear 100 格 × 1 筆")
	assert_eq(bg._lower_clear.cached_items(), 40, "下段 Clear 40 格 × 1 筆（In 10＋循環 30）")
	assert_lte(frames, ceili(140.0 / budget) + 3, "幾幀內補完")
	var filled := _clear_items(bg)
	bg.reset()  # seek／A-B：已補的留著
	assert_eq(_clear_items(bg), filled)
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	for f in range(530, 530 + 140):  # 達標後 In（下段 cf 1..9）與循環一整輪：每一格都命中
		_at(bg, f)
		assert_eq(_clear_items(bg), filled, "第 %d 格沒有新增快取（全部命中）" % f)


func test_prefill_budget_is_per_frame_not_per_call() -> void:
	# 同一幀（同一個時鐘）重複叫 draw_list 不重複補：補的量不隨呼叫次數增加
	var bg := _bg({"upper": 1, "lower_clear": 0})
	var clock := FxClock.make(null, _now(7), 1.0)
	bg.draw_list(clock)
	var once := _clear_items(bg)
	assert_gt(once, 0)
	for i in 10:
		bg.draw_list(clock)
	assert_eq(_clear_items(bg), once, "同一幀重複呼叫：不再補")
	bg.draw_list(FxClock.make(null, _now(8), 1.0))
	assert_gt(_clear_items(bg), once, "下一幀才補下一批")


func test_no_prefill_when_clear_is_unreachable_or_there_is_no_clear_stack() -> void:
	# LEVEL 10、超過 13333 顆：良的步長截成 0、魂槽永遠到不了 norma → 不補
	var body := "1111,\n".repeat(3400)  # 13600 顆
	var big := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:10\n#START\n" + body + "#END\n")
	assert_gt(big.courses["oni"].hit_count(big.courses["oni"].paths["N"]), 13333, "前提：音符夠多")
	var c := FxContext.new()
	c.skin = _tree.skin()
	c.layout = Layout.load_default()
	c.judge = FixedJudge.new(big.courses["oni"])
	c.sets = {"upper": 1, "lower_clear": 0}
	var bg := FxBackground.new()
	bg.setup(c)
	for f in 20:
		_at(bg, f)
	assert_eq(_clear_items(bg), 0, "到不了達標的譜：Clear 疊不補")
	assert_true(FxBackground._reachable(_bg({}).ctx.judge), "對照：一般的譜補")
	# 沒有 Clear 疊（lower_clear 1 沒有這一組、upper 3 沒有任何 aup2）：沒東西可補、也不出錯
	var none := _bg({"upper": 3, "lower_clear": 1})
	for f in 20:
		_at(none, f)
	assert_eq(_clear_items(none), 0)
	assert_engine_error_count(0)


func test_missing_skin_draws_plain_colours_without_error() -> void:
	var c := FxContext.new()
	c.skin = FakeSkin.new({})
	c.layout = Layout.load_default()
	var bg := FxBackground.new()
	bg.setup(c)
	var items := bg.draw_list(FxClock.make(null, 1.0, 1.0))
	assert_eq(_files(items), ["rect", "rect"], "皮膚整個不在：兩塊底色，不要任何貼圖")
	assert_eq((c.skin as FakeSkin).asked, {}, "沒有東西可載")
	assert_engine_error_count(0)


func test_cleared_normal_scenes_drop_their_cache_and_rebuild_on_drop() -> void:
	# 達標後 Normal 不再畫 → 清掉它的逐層清單快取（衍生資料）；掉回未達標照樣重算，畫出來跟沒清過一樣
	var bg := _bg({"upper": 1, "lower_clear": 0})
	var before := _at(bg, 100)
	assert_gt(bg._upper.cached_items(), 0, "前提：上段有快取")
	assert_gt(bg._lower.cached_items(), 0, "前提：下段有快取")
	assert_gt(bg._upper._cache.size(), 0, "前提：握記憶體的是 _cache 字典")
	_set_cleared(bg, true)
	bg.on_event({"type": &"gauge", "t": _now(530), "clear": true, "full": false})
	_at(bg, 536)
	assert_gt(bg._upper.cached_items(), 0, "淡入中 Normal 還在畫")
	_at(bg, 537)
	assert_eq(bg._upper.cached_items(), 0, "淡入完成：上段 Normal 的快取清掉")
	assert_eq(bg._upper._cache.size(), 0, "計數歸零之外，字典本身也真的清空")
	_at(bg, 538)
	assert_gt(bg._lower.cached_items(), 0, "In 還沒播完：下段 Normal 墊底")
	_at(bg, 539)
	assert_eq(bg._lower.cached_items(), 0, "In 播完：下段 Normal 的快取清掉")
	_set_cleared(bg, false)
	bg.on_event({"type": &"gauge", "t": _now(600), "clear": false, "full": false})
	assert_eq(_at(bg, 100), before, "掉回未達標：重算的跟原本一樣")
	assert_gt(bg._upper.cached_items(), 0, "重新記")
	_set_cleared(bg, true)
	bg.reset()  # seek 進達標後（沒有事件）：直接是 Clear 循環段，Normal 也不畫
	_at(bg, 5)
	assert_eq(bg._upper.cached_items(), 0, "seek 進達標：上段 Normal 的快取清掉")
	assert_eq(bg._lower.cached_items(), 0, "seek 進達標：下段 Normal 的快取清掉")
