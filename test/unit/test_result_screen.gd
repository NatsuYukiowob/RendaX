extends GutTest

# ResultScreen：時間線、黑蓋板、聲音 cue、輸入規則、離場淡出、缺素材退回文字外殼。
# 期望值自己抄，不 import 被測檔的常數：
#   f＝age×60−18；長度 過關類 231／失敗 157（f）；淡入 alpha＝1−clamp((f−1)/22)；離場 30 幀蓋滿才 closed。
# 輸入事件走 get_viewport().push_input()：要經過真的輸入路徑，不是直接呼叫 handler。

const R := "Image/05.Result/"
const SND := "Sound/Result/"
var _tree: Aup2Tree


func before_each() -> void:
	_tree = Aup2Tree.new()
	_tree.png(R + "Panel.png", 8, 8)
	_tree.png(R + "Background.png", 8, 16)
	_tree.png(R + "Background_Clear.png", 8, 8)
	_tree.png(R + "Speech_Balloon.png", 8, 8)
	_tree.png(R + "Speech_Balloon_Text.png", 12, 8)
	_tree.scene(R + "Background/1/Normal_1P", 1920, 1080, [Aup2Tree.obj("Cloud_0.png", 40, 20, [0, 650], "0.00,650.00,直線移動,0")])
	_tree.scene(R + "Background/0/Clear_1P", 1920, 1080, [Aup2Tree.obj("Mountain.png", 40, 20, [0, 389], "0.00,389.00,直線移動,0")])
	_tree.scene(R + "StarEffect/Crown", 1920, 1080, [Aup2Tree.obj("Star.png", 40, 20, [0, 129])])
	_tree.scene(R + "Player_Bloom", 600, 400, [Aup2Tree.obj("Flower.png", 64, 64, [0, 421], "0.00,421.00,直線移動,0")], "BloomAnime.aup2")


func after_each() -> void:
	_tree.remove()


## 合成輸入，不是遊玩紀錄：以 clear 局為底（crown=clear），只覆寫更新最佳兩欄 best_shown／best_diff。
## 公開的成績沒有「過關且更新最佳」的組合（clear 局 best_shown=false；fc 局 crown=fc），但 cue 表
## （BestScore＋Crown_Clear 且沒有 Glad）要這個狀態才走到。best_diff 是任意正數（只要 >0 與 best_shown 一致）；
## gauge、rank 照 clear 局，不蓋成滿魂或 rank 6（這個檔的假皮膚沒有魂槽素材，cue 規則只看 rank>0、best_shown、crown）
func _clear_best() -> ResultData:
	return ResultFixtures.synth("clear", {"best_shown": true, "best_diff": 12340})


## role：clear／fail／fc／auto＝公開夾具；clear_best＝_clear_best()；over＝再覆寫的欄位（走 synth，不直接改欄位）
func _role(role: String, over := {}) -> ResultData:
	if role == "clear_best":
		var base := _clear_best().to_dict()
		base.merge(over, true)
		return ResultFixtures.synth("clear", base)
	return ResultFixtures.synth(role, over)


## 有 Panel.png 的皮膚（正常的畫面，不是外殼）；時鐘由測試推（set_process(false)）。預設吃公開的過關局
func _screen(role := "clear", skin: SkinLoader = null) -> ResultScreen:
	var rs := ResultScreen.new()
	add_child_autofree(rs)
	rs.set_process(false)
	rs.setup(_role(role), skin if skin != null else _tree.skin())
	watch_signals(rs)
	return rs


func _cue_rels(rs: ResultScreen) -> Array:
	var out := []
	for i in get_signal_emit_count(rs, "cue"):
		out.append(get_signal_parameters(rs, "cue", i)[0])
	return out


func _count(arr: Array, v: Variant) -> int:
	return arr.filter(func(x: Variant) -> bool: return x == v).size()


## 推到 frame() ≥ f（每次 1/60 秒）；第一次 _process 的 delta 不算，所以先推一次 0
func _run_to(rs: ResultScreen, f: float) -> void:
	if rs.age == 0.0:
		rs._process(0.0)
	while rs.frame() < f - 1e-6:  # 1/60 累加有誤差：71.99999 不能再多推一格
		rs._process(1.0 / 60.0)


func _touch(pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = Vector2(100, 100)
	e.pressed = pressed
	return e


func _mouse(pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = Vector2(100, 100)
	e.pressed = pressed
	return e


func _accept(pressed: bool) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = &"ui_accept"
	e.pressed = pressed
	return e


# ---- 純函式：長度、黑蓋板、cue 表 ----

func test_length_of_by_crown() -> void:
	for crown in ["clear", "fc", "perfect"]:
		assert_almost_eq(ResultScreen.length_of(ResultData.from_dict({"crown": crown})), (231 + 18) / 60.0, 1e-9, crown)
	assert_almost_eq(ResultScreen.length_of(ResultData.from_dict({"crown": ""})), (157 + 18) / 60.0, 1e-9, "失敗")


func test_cover_alpha() -> void:
	var cases := [[0, -1, 1.0], [1, -1, 1.0], [12, -1, 0.5], [23, -1, 0.0], [300, -1, 0.0], [300, 15, 0.5], [300, 30, 1.0]]
	for c: Array in cases:
		assert_almost_eq(ResultScreen.cover_alpha(c[0], c[1]), c[2], 1e-6, "cover_alpha(%d, %d)" % [c[0], c[1]])


func _cue_pairs(role: String, over := {}) -> Array:
	return ResultScreen.cues(_role(role, over)).map(func(c: Dictionary) -> Array: return [c["f"], c["rel"]])


# cue 表的規則（ResultScreen.cues）：BGM f0、ScoreDon f73 恆有；best_shown → BestScore f73；rank>0 → ScoreRank f118；
# 王冠音 f134 依 crown（clear／fc／perfect；空＝Sad）；crown 是 fc／perfect → Glad_1 f209。四局的資料狀態各不相同，序列兩兩可區分：
#   clear_best：crown=clear、best_shown、rank>0 → BestScore＋ScoreRank＋Crown_Clear、無 Glad
#   fail：crown=""、rank 1（公開的失敗局段位 1，不是 0）、無最佳 → ScoreRank＋Sad
#   fc：crown=fc、best_shown、rank 6 → BestScore＋ScoreRank＋Crown_FullCombo＋Glad_1
#   auto：crown=perfect、無最佳、rank 6 → ScoreRank＋Crown_DondaFullCombo＋Glad_1
func test_cues_src() -> void:
	assert_eq(_cue_pairs("clear_best"), [[0.0, "Sound/BGM/Result.ogg"], [73.0, SND + "ScoreDon.ogg"], [73.0, SND + "BestScore_1P.ogg"],
			[118.0, SND + "ScoreRank.ogg"], [134.0, SND + "Crown_Clear.ogg"]], "過關：沒有 Glad")


func test_cues_fail() -> void:
	assert_eq(_cue_pairs("fail"), [[0.0, "Sound/BGM/Result.ogg"], [73.0, SND + "ScoreDon.ogg"],
			[118.0, SND + "ScoreRank.ogg"], [134.0, SND + "Sad.ogg"]])


func test_cues_fc() -> void:
	assert_eq(_cue_pairs("fc"), [[0.0, "Sound/BGM/Result.ogg"], [73.0, SND + "ScoreDon.ogg"], [73.0, SND + "BestScore_1P.ogg"],
			[118.0, SND + "ScoreRank.ogg"], [134.0, SND + "Crown_FullCombo.ogg"], [209.0, SND + "Glad_1.ogg"]])


func test_cues_dfc() -> void:
	assert_eq(_cue_pairs("auto"), [[0.0, "Sound/BGM/Result.ogg"], [73.0, SND + "ScoreDon.ogg"],
			[118.0, SND + "ScoreRank.ogg"], [134.0, SND + "Crown_DondaFullCombo.ogg"], [209.0, SND + "Glad_1.ogg"]], "全良：沒有 BestScore")


func test_cues_rank_zero_has_no_score_rank() -> void:
	for fx in ["clear_best", "fail", "fc", "auto"]:
		# 前提：四局的段位都 >0，原本就有 ScoreRank；把 rank 蓋成 0 才是「不播」的對照
		var base := _cue_pairs(fx).map(func(p: Array) -> String: return p[1])
		assert_true(base.has(SND + "ScoreRank.ogg"), "前提：%s 原本有段位音" % fx)
		var rels := _cue_pairs(fx, {"rank": 0}).map(func(p: Array) -> String: return p[1])
		assert_false(rels.has(SND + "ScoreRank.ogg"), fx)


func test_cues_never_gauge_pon_glad2() -> void:
	for fx in ["clear_best", "fail", "fc", "auto"]:
		for rank in [0, 7]:
			var rels := _cue_pairs(fx, {"rank": rank}).map(func(p: Array) -> String: return p[1])
			assert_true(rels.has(SND + "ScoreDon.ogg"), "前提：%s rank %d 的 cue 表不是空的" % [fx, rank])
			for never in ["Gauge.ogg", "Pon.ogg", "Glad_2.ogg"]:
				assert_false(rels.has(SND + never), "%s rank %d: %s" % [fx, rank, never])


# ---- 時間線與 cue ----

func test_first_process_delta_is_ignored() -> void:
	var rs := _screen()
	rs._process(0.8)
	assert_almost_eq(rs.frame(), -18.0, 1e-6, "第一幀的 delta（載入卡住）不算")
	rs._process(0.1)
	assert_almost_eq(rs.frame(), -12.0, 1e-6)


func test_huge_delta_advances_at_most_6_frames_and_does_not_burst_cues() -> void:
	# App 從背景回前景：一個 5 秒的 delta。每幀最多走 0.1 秒（＝6 幀），時間線從離開的地方接著走，cue 不一口氣補發
	var rs := _screen("clear_best")  # 過關＋更新最佳：f 73 同時到期 ScoreDon 與 BestScore 兩個 cue，才看得出「一次補發多個」
	_run_to(rs, 70.0)
	var f0 := rs.frame()
	var expected := []  # f0 之後 6 幀內到期的 cue（自己從 cues() 的表算）
	for c in ResultScreen.cues(_role("clear_best")):
		if float(c["f"]) > f0 + 1e-3 and float(c["f"]) <= f0 + 6.0 + 1e-3:
			expected.append(c["rel"])
	assert_gt(expected.size(), 0, "前提：這 6 幀內有 cue 到期（f 73）")
	var before := _cue_rels(rs).size()
	rs._process(5.0)
	assert_almost_eq(rs.frame(), f0 + 6.0, 1e-3, "5 秒的 delta 只走 6 幀")
	assert_eq(_cue_rels(rs).slice(before), expected, "只發落在這 6 幀內的 cue")
	# 接著正常的 delta：走到尾，每個 cue 恰好一次
	for i in 400:
		rs._process(1.0 / 60.0)
	var all := ResultScreen.cues(_role("clear_best")).map(func(c: Dictionary) -> String: return c["rel"])
	var got := _cue_rels(rs)
	all.sort()
	got.sort()
	assert_eq(got, all, "每個 cue 恰好一次")
	assert_gt(rs.frame(), 231.0, "走到尾")


func test_cues_fire_once_in_order() -> void:
	var rs := _screen("clear_best")  # 要 best_shown：BestScore_1P 才有「恰 1 次」可數
	_run_to(rs, 74.0)
	for i in 30:
		rs._process(1.0 / 60.0)  # 再推一段：不重發
	var rels := _cue_rels(rs)
	assert_eq(_count(rels, "Sound/BGM/Result.ogg"), 1)
	assert_eq(_count(rels, SND + "ScoreDon.ogg"), 1)
	assert_eq(_count(rels, SND + "BestScore_1P.ogg"), 1)
	assert_eq(rels.slice(0, 2), ["Sound/BGM/Result.ogg", SND + "ScoreDon.ogg"])
	assert_false(rels.has(SND + "ScoreRank.ogg"), "118 還沒到")


func test_cue_not_before_its_frame() -> void:
	var rs := _screen()
	_run_to(rs, 72.0)
	assert_false(_cue_rels(rs).has(SND + "ScoreDon.ogg"), "f 72 還沒發")
	assert_eq(_cue_rels(rs), ["Sound/BGM/Result.ogg"])


func test_cue_lead_fires_early() -> void:
	var rs := _screen()
	rs.cue_lead = 0.13  # 7.8 幀：ScoreDon 的門檻 65.2
	rs._process(0.0)
	while rs.frame() < 65.2 - 1e-6:
		assert_false(_cue_rels(rs).has(SND + "ScoreDon.ogg"), "f %.3f < 65.2 不發" % rs.frame())
		rs._process(1.0 / 60.0)
	assert_eq(_count(_cue_rels(rs), SND + "ScoreDon.ogg"), 1, "f ≥ 65.2 的第一幀就發（f=%.3f）" % rs.frame())


# ---- 點一下 ----

func test_tap_during_animation_skips_without_backfilling_cues() -> void:
	# 要真實的過關局：crown=clear、rank 3 → 若跳過時補發，Crown_Clear 與 ScoreRank 都會出現（fc 局的王冠音是 Crown_FullCombo，這條否定式就恆真）
	var rs := _screen("clear")
	_run_to(rs, 100.0)
	var before := _cue_rels(rs).size()
	rs.tap()
	assert_signal_emit_count(rs, "skipped", 1)
	assert_almost_eq(rs.frame(), 231.0, 1e-4, "跳到時間線尾")
	assert_signal_emit_count(rs, "closed", 0)
	assert_signal_emit_count(rs, "leaving", 0)
	for i in 10:
		rs._process(1.0 / 60.0)
	var rels := _cue_rels(rs)
	assert_eq(rels.size(), before, "被跳過的 cue 不補發")
	assert_false(rels.has(SND + "ScoreRank.ogg"))
	assert_false(rels.has(SND + "Crown_Clear.ogg"))


## 放在指定大小的 SubViewport 裡（GUT 的視窗是 16:9，黑邊是 0，位移錯了也看不出來）。裁切框＝遊戲區、DrawSurface 在它裡面且全域原點 (0,0)
func _check_clip(vp: Vector2i, want: Rect2) -> void:
	var vpn := SubViewport.new()
	vpn.size = vp
	add_child_autofree(vpn)
	var rs := ResultScreen.new()
	vpn.add_child(rs)
	rs.setup(_role("clear"), _tree.skin())
	rs.set_process(false)
	var surf: Array = rs.find_children("*", "DrawSurface", true, false)
	assert_eq(surf.size(), 1, "一個 DrawSurface")
	if surf.is_empty():
		return
	var clip := (surf[0] as Control).get_parent() as Control
	assert_true(clip.clip_contents, "DrawSurface 的父節點會裁切")
	assert_eq(clip.get_global_rect(), want, "裁切框＝遊戲區（%s）" % vp)
	assert_eq((surf[0] as Control).global_position, Vector2.ZERO, "DrawSurface 全域原點仍是 (0,0)（DrawPainter 自己加 base 變換）")
	assert_eq(clip.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_surface_clipped_to_game_area_wide() -> void:
	_check_clip(Vector2i(2340, 1080), Rect2(210, 0, 1920, 1080))


func test_surface_clipped_to_game_area_16_9() -> void:
	_check_clip(Vector2i(1920, 1080), Rect2(0, 0, 1920, 1080))


func test_setup_before_tree_does_not_error_and_clips_after_entering() -> void:
	var vpn := SubViewport.new()
	vpn.size = Vector2i(2340, 1080)
	add_child_autofree(vpn)
	var rs := ResultScreen.new()
	rs.setup(_role("clear"), _tree.skin())  # 桌面渲染工具與 PlayMain 都是進樹前 setup
	assert_engine_error_count(0, "不在樹上時不量 viewport")
	vpn.add_child(rs)
	rs.set_process(false)
	var surf: Array = rs.find_children("*", "DrawSurface", true, false)
	assert_eq((surf[0].get_parent() as Control).get_global_rect(), Rect2(210, 0, 1920, 1080))


func test_second_finger_press_is_swallowed_not_counted() -> void:
	# 兩根手指同一幀落下：只有第一根（index 0）算一下，第二根仍標成已處理（回 true）但不 tap，不然會直接跳過再離場
	var rs := _screen()
	_run_to(rs, 100.0)
	var down0 := InputEventScreenTouch.new()
	down0.index = 0
	down0.pressed = true
	var down1 := InputEventScreenTouch.new()
	down1.index = 1
	down1.pressed = true
	assert_true(rs.feed(down0))
	assert_true(rs.feed(down1), "第二根也算處理掉（不漏到底下）")
	assert_signal_emit_count(rs, "skipped", 1)
	assert_signal_emit_count(rs, "leaving", 0)
	assert_true(rs.feed(down0), "index 0 再按一次才離場")
	assert_signal_emit_count(rs, "leaving", 1)


func test_tap_at_final_leaves_after_30_frames_once() -> void:
	var rs := _screen()
	_run_to(rs, 100.0)
	rs.tap()  # 跳過
	rs.tap()  # 離場
	assert_signal_emit_count(rs, "leaving", 1)
	assert_signal_emit_count(rs, "closed", 0, "離場剛開始")
	for i in 29:
		rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 0, "29 幀還沒蓋滿")
	rs.tap()
	rs.tap()
	rs.tap()
	rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 1, "滿 30 幀發一次")
	for i in 10:
		rs._process(1.0 / 60.0)
	rs.tap()
	assert_signal_emit_count(rs, "leaving", 1, "離場中點不重發")
	assert_signal_emit_count(rs, "closed", 1)
	assert_signal_emit_count(rs, "skipped", 1)


func test_leaving_cover_fades_to_black() -> void:
	var rs := _screen()
	_run_to(rs, 300.0)
	rs.tap()
	assert_signal_emit_count(rs, "skipped", 0, "最終畫面：直接離場")
	assert_signal_emit_count(rs, "leaving", 1)
	for i in 15:
		rs._process(1.0 / 60.0)
	var cover: Dictionary = rs.current_list()[-1]
	assert_true(cover.has("rect"), "最後一筆是黑蓋板")
	assert_almost_eq((cover["color"] as Color).a, 0.5, 1e-3, "離場 15 幀蓋一半")


func test_skip_and_set_frame_give_same_list() -> void:
	var a := _screen("clear_best")
	_run_to(a, 100.0)
	a.tap()
	var b := _screen("clear_best")
	b.set_frame(231)
	var la := a.current_list()
	assert_gt(la.size(), 1, "對照：清單不是只有黑蓋板")
	assert_eq(la, b.current_list())


func test_list_order_ends_with_cover() -> void:
	var rs := _screen("clear_best")
	rs.set_frame(240)  # 王冠星效（135..264）與花環（210 起）同時在
	var items := rs.current_list()
	assert_eq(items[-1], {"rect": Rect2(0, 0, 1920, 1080), "color": Color(0, 0, 0, 0)})
	var texs := items.filter(func(it: Dictionary) -> bool: return it.has("tex")).map(func(it: Dictionary) -> String: return str(it["tex"]))
	assert_eq(texs.slice(-6), [R + "Background/0/Clear_1P/Mountain.png", R + "Panel.png", R + "StarEffect/Crown/Star.png", R + "Player_Bloom/Flower.png",
			R + "Speech_Balloon.png", R + "Speech_Balloon_Text.png"],
			"背景 → 面板（這個皮膚只有 Panel.png）→ 星效 → 花環 → 對話框 → 對話框的字")
	rs.set_frame(0)
	assert_eq((rs.current_list()[-1]["color"] as Color).a, 1.0, "f 0 全黑")


# ---- 缺素材：退回文字外殼 ----

func test_describe_shows_best_plus_only_when_best_updated() -> void:
	var d := _role("fc")  # 公開夾具裡 best_shown 的那局
	assert_true(d.best_shown, "前提：fc 局有更新最佳")
	assert_gt(d.best_diff, 0, "前提：best_diff 有值（N＝diff 從資料讀）")
	assert_true(ResultScreen.describe(d).split("\n").has("best +%d" % d.best_diff), "更新最佳：多一行 best +N（N＝diff）")
	# 只關掉 best_shown、best_diff 仍是正數：若實作忽略 best_shown 直接印 diff 就會露出 best 行
	var off := _role("fc", {"best_shown": false})
	assert_gt(off.best_diff, 0, "前提：best_diff 還在，沒更新時的空行不是因為 diff 是 0")
	var lines := Array(ResultScreen.describe(off).split("\n"))
	assert_false(lines.any(func(l: String) -> bool: return l.begins_with("best")), "沒更新：沒有 best 行")
	assert_eq(lines.size(), 8, "行數不變（best 位置留空行）；describe 固定 8 行：曲名、難度、分數、判定、魂槽、best、空行、tap to leave")


func test_missing_panel_falls_back_to_shell() -> void:
	var rs := _screen("clear", FakeSkin.new({}))
	var label := rs.find_child("*", true, false) as Label
	assert_not_null(label, "外殼的 Label")
	var d := _role("clear")
	assert_ne(d.title, "", "前提：夾具有曲名（空字串會讓 contains 恆真）")
	assert_string_contains(label.text, d.title)  # 曲名從資料讀，不寫死
	assert_string_contains(label.text, str(d.score))
	assert_eq(rs.mouse_filter, Control.MOUSE_FILTER_STOP)
	rs.tap()
	rs.tap()
	assert_signal_emit_count(rs, "skipped", 1)
	assert_signal_emit_count(rs, "leaving", 1)
	rs._process(0.0)  # 第一次 _process 的 delta 不算
	for i in 29:
		rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 0, "外殼也淡出 30 幀")
	rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 1)
	rs.tap()
	assert_signal_emit_count(rs, "closed", 1)


func test_null_skin_is_shell_too() -> void:
	var rs := ResultScreen.new()
	add_child_autofree(rs)
	rs.set_process(false)
	rs.setup(_role("fail"), null)
	assert_not_null(rs.find_child("*", true, false) as Label)
	assert_eq(rs.current_list().size(), 1, "只有黑蓋板")


func test_normal_screen_has_no_label() -> void:
	var rs := _screen()
	assert_eq(rs.find_children("*", "Label", true, false).size(), 0)
	assert_eq(rs.mouse_filter, Control.MOUSE_FILTER_STOP)


# ---- 輸入事件 ----

func test_touch_press_is_a_tap() -> void:
	var rs := _screen()
	rs.set_frame(300)
	get_viewport().push_input(_touch(true))
	assert_signal_emit_count(rs, "leaving", 1)


func test_mouse_left_press_is_a_tap() -> void:
	var rs := _screen()
	rs.set_frame(300)
	get_viewport().push_input(_mouse(true))
	assert_signal_emit_count(rs, "leaving", 1)


func test_ui_accept_is_a_tap() -> void:
	var rs := _screen()
	rs.set_frame(300)
	get_viewport().push_input(_accept(true))
	assert_signal_emit_count(rs, "leaving", 1)


func test_each_press_counts_as_one_tap() -> void:
	# 動畫中：一個事件只算一次 tap()（算兩次會直接跳過最終畫面開始離場）
	for e: InputEvent in [_touch(true), _mouse(true), _accept(true)]:
		var rs := _screen()
		get_viewport().push_input(e)
		assert_signal_emit_count(rs, "skipped", 1, "%s 跳過" % e.get_class())
		assert_signal_emit_count(rs, "leaving", 0, "%s 只算一下" % e.get_class())


func test_releases_are_not_taps() -> void:
	var rs := _screen()
	get_viewport().push_input(_touch(false))
	get_viewport().push_input(_mouse(false))
	get_viewport().push_input(_accept(false))
	assert_signal_emit_count(rs, "skipped", 0)
	assert_signal_emit_count(rs, "leaving", 0)


func test_right_click_is_not_a_tap() -> void:
	var rs := _screen()
	var e := _mouse(true)
	e.button_index = MOUSE_BUTTON_RIGHT
	get_viewport().push_input(e)
	assert_signal_emit_count(rs, "skipped", 0)


# ---- 時鐘：f ＝ age × 60 − 18 ----

func test_frame_is_minus_lead_at_age_zero() -> void:
	var rs := _screen()
	rs.age = 0.0
	assert_eq(rs.frame(), -18.0, "進來那一刻 f ＝ −18")


func test_set_frame_sets_age_and_round_trips() -> void:
	var rs := _screen()
	rs.set_frame(42.0)
	assert_almost_eq(rs.frame(), 42.0, 1e-4)
	assert_almost_eq(rs.age, (42.0 + 18.0) / 60.0, 1e-6)
	rs.set_frame(-18.0)
	assert_almost_eq(rs.age, 0.0, 1e-9)
	rs.set_frame(0.5)
	assert_almost_eq(rs.frame(), 0.5, 1e-4, "小數幀也要來回一致")


func test_set_frame_round_trip_does_not_drop_a_frame() -> void:
	# set_frame(f) → age → frame() 可能是 f − 1e-12：取格要對到 f，不是 f − 1（山 X＝第幾格；dst 左上 x＝X＋940）
	var rs := _screen("clear_best")
	for f in range(219, 330):
		rs.set_frame(f)
		var m := rs.current_list().filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).contains("Clear_1P/Mountain"))
		assert_eq(roundi((m[0]["dst"] as Rect2).position.x - 940.0), f - 163, "f=%d" % f)


func test_after_set_frame_process_still_runs_the_clock() -> void:
	# set_frame() 只是「把時鐘設到 f」：之後點一下離場、_process 推 30 幀照樣 closed
	var rs := _screen()
	rs.set_frame(231)
	rs.tap()
	assert_signal_emit_count(rs, "skipped", 0, "231＝最終畫面")
	assert_signal_emit_count(rs, "leaving", 1)
	rs._process(0.0)  # 第一次 _process 的 delta 不算
	for i in 29:
		rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 0)
	rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 1, "30 幀蓋滿發一次")
	for i in 10:
		rs._process(1.0 / 60.0)
	assert_signal_emit_count(rs, "closed", 1)
	assert_gt(rs.frame(), 231.0, "時鐘照常往後推")


# ---- 跳過時 BGM ----

func test_skip_before_bgm_emits_bgm_once() -> void:
	var rs := _screen()
	_run_to(rs, -5.0)
	assert_eq(_cue_rels(rs), [], "f < 0：BGM 還沒發")
	rs.tap()
	assert_eq(_cue_rels(rs), ["Sound/BGM/Result.ogg"], "跳過那一刻只補 BGM")
	for i in 60:
		rs._process(1.0 / 60.0)
	assert_eq(_cue_rels(rs), ["Sound/BGM/Result.ogg"], "之後不重發、其餘不補")


func test_skip_emits_bgm_before_skipped() -> void:
	# 補發的 BGM 要在 skipped 之前（PlayMain 接 skipped 時播 don，不能讓 BGM 排在後面）；兩個訊號的先後 watch_signals 看不出來，自己記
	var rs := _screen()
	_run_to(rs, -5.0)
	var order := []
	rs.cue.connect(func(rel: String) -> void: order.append(rel))
	rs.skipped.connect(func() -> void: order.append("skipped"))
	rs.tap()
	assert_eq(order, ["Sound/BGM/Result.ogg", "skipped"])


func test_skip_after_bgm_does_not_repeat_it() -> void:
	var rs := _screen()
	_run_to(rs, 10.0)
	assert_eq(_cue_rels(rs), ["Sound/BGM/Result.ogg"])
	rs.tap()
	for i in 10:
		rs._process(1.0 / 60.0)
	assert_eq(_cue_rels(rs), ["Sound/BGM/Result.ogg"], "BGM 已經發過：不重發")


# ---- 跳過之後的畫面與自然播到同一個 f 相同 ----

func test_skip_equals_natural_run_to_the_end() -> void:
	for c: Array in [["clear_best", 231.0], ["fail", 157.0]]:
		var natural := _screen(c[0])
		_run_to(natural, c[1])
		var skipped_rs := _screen(c[0])
		_run_to(skipped_rs, 100.0)
		skipped_rs.tap()
		var a := natural.current_list()
		var b := skipped_rs.current_list()
		assert_gt(a.size(), 1, "%s：對照，清單不是只有黑蓋板" % c[0])
		assert_eq(b, a, "%s：點一下跳到 %d 與自然播到 %d 的清單相同（自然：f=%.4f）" % [c[0], c[1], c[1], natural.frame()])
