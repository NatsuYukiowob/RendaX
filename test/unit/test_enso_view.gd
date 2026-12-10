extends GutTest

# headless 下不比對像素，只測「畫之前算出來的那份清單」。
# skin 故意給不存在的路徑：draw_list() 只算幾何，不該碰素材。

const SIMPLE := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n2222,\n#END\n"
const BRANCH := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n2222,\n#M\n3333,\n#BRANCHEND\n#END\n"

var _settings_path := ""


## 設定檔指到暫存路徑：EnsoView.setup 會經過 FxScoreboard 讀 user://settings.json，不能吃到開發機真的那份
func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_enso_view_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


func _view(tja: String, course := "oni", skin: SkinLoader = null) -> EnsoView:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var v := EnsoView.new()
	add_child_autofree(v)
	if skin == null:
		skin = SkinLoader.new("/nonexistent-skin")
	v.setup(skin, Layout.load_default(), Judge.new(chart.courses[course]))
	return v


## 測試用的皮膚的素材尺寸（identify 量的）：每個元件都有東西可畫
func _fake_skin() -> FakeSkin:
	var img := SkinLoader.IMG
	var sizes := {
		img + "Judge.png": Vector2i(150, 450),
		img + "Effects/Hit_Explosion.png": Vector2i(1950, 1560),
		img + "MiniTaiko/Background_1P.png": Vector2i(499, 264),
		img + "MiniTaiko/Background_Score.png": Vector2i(499, 264),
		img + "MiniTaiko/MiniTaiko.png": Vector2i(180, 1000),
		img + "MiniTaiko/Combo_Number.png": Vector2i(660, 234),
		img + "MiniTaiko/Combo_MiniText.png": Vector2i(134, 47),
		img + "MiniTaiko/Score.png": Vector2i(390, 150),
		img + "Gauge/Gauge_Base.png": Vector2i(1195, 756),
		img + "Gauge/Gauge_Light.png": Vector2i(126, 66),
		img + "Gauge/Soul_Text.png": Vector2i(85, 255),
		img + "Gauge/Gauge_Clear_Text.png": Vector2i(90, 80),
		img + "Footer/0/0.png": Vector2i(1920, 66),
		img + "Lane/Background_1P.png": Vector2i(1426, 264),
		img + "Lane/GoGo.png": Vector2i(1426, 219),
		img + "Notes/JudgementFrame.png": Vector2i(195, 195),
		img + "Bar.png": Vector2i(3, 198),
		img + "Scoreboard/Base.png": Vector2i(244, 320),
		img + "Scoreboard/Number.png": Vector2i(200, 23),
	}
	for face in 3:
		for i in 11:
			sizes[img + "Notes/Normal/%d/%d.png" % [face, i]] = Vector2i(390 if i == 10 else 195, 195)
	return FakeSkin.new(sizes)


func _component(v: EnsoView, cls: Script) -> FxComponent:
	for c in v._components:
		if c.get_script() == cls:
			return c
	return null


func _long_chart() -> String:
	var body := ""
	for i in 90:
		body += "1111,\n"
	return "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n"


## 氣球咚醬元件載入的動作（搬家前是 EnsoView._chara）
func _chara_of(v: EnsoView) -> Dictionary:
	for c in v._components:
		if c is FxBalloonChara:
			return c._chara
	return {}


func _of_kind(v: EnsoView, kind: int) -> Array:
	return v.draw_list().filter(func(d: Dictionary) -> bool: return d["kind"] == kind)


func test_draw_list_excludes_offscreen() -> void:
	# 3 分鐘、360 顆音符；BPM 120 → 710.5 px/s，可見窗約 2.4 秒
	var v := _view(_long_chart())
	v.advance(0.0)
	var notes := _of_kind(v, EnsoView.Kind.NOTE)
	assert_gt(notes.size(), 0)
	assert_lt(notes.size(), 60)


func test_note_order_earlier_on_top() -> void:
	var v := _view(_long_chart())
	v.advance(0.0)
	var notes := _of_kind(v, EnsoView.Kind.NOTE)
	assert_gt(notes.size(), 1)
	for i in range(1, notes.size()):
		var prev: TjaChart.Note = notes[i - 1]["note"]
		var cur: TjaChart.Note = notes[i]["note"]
		assert_true(prev.time >= cur.time, "時間晚的要排在前面（先畫＝在下層）")


func test_judged_notes_are_not_drawn() -> void:
	var v := _view(SIMPLE)
	v.advance(0.0)
	var before := _of_kind(v, EnsoView.Kind.NOTE).size()
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	assert_eq(_of_kind(v, EnsoView.Kind.NOTE).size(), before - 1)


func test_roll_body_stretches() -> void:
	# "5008," → 黃條 0~1.5 秒；710.5 px/s（每拍 355.25）→ 身體 1065.75px，尾用頭的 bpm／scroll
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n5008,\n#END\n")
	v.advance(0.0)
	var rolls := _of_kind(v, EnsoView.Kind.ROLL)
	assert_eq(rolls.size(), 1)
	assert_almost_eq(rolls[0]["tail_x"] - rolls[0]["x"], 1.5 * 710.5, 1e-3)
	assert_gt(float(rolls[0]["tail_x"]) - float(rolls[0]["x"]), 0.0)


func test_roll_tail_uses_head_scroll_not_later_scroll() -> void:
	# 黃條頭 SCROLL 1，身體跨過 #SCROLL 4 → 尾端距離仍用頭的 SCROLL 算
	var tja := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n5000,\n#SCROLL 4\n0008,\n#END\n"
	var v := _view(tja)
	v.advance(0.0)
	var rolls := _of_kind(v, EnsoView.Kind.ROLL)
	assert_eq(rolls.size(), 1)
	# 頭 time=0、尾 time=3.5（第二小節第 4 格）→ 3.5 × 710.5
	assert_almost_eq(rolls[0]["tail_x"] - rolls[0]["x"], 3.5 * 710.5, 1e-3)


func test_balloon_uses_hit_count() -> void:
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:5\n#START\n7008,\n#END\n")
	v.advance(0.5)
	var balloons := _of_kind(v, EnsoView.Kind.BALLOON)
	assert_eq(balloons.size(), 1)
	assert_almost_eq(float(balloons[0]["x"]), Layout.load_default().point("judge_circle").x, 1e-3)
	assert_eq(int(balloons[0]["need"]) - int(balloons[0]["hits"]), 5)
	for i in 5:
		v.judge.hit(0.5, Judge.DON)
	v.advance(0.5)
	assert_eq(_of_kind(v, EnsoView.Kind.BALLOON).size(), 0, "打滿就不畫了")


func test_invisible_barlines_are_skipped() -> void:
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#BARLINEOFF\n1111,\n#END\n")
	v.advance(0.0)
	assert_eq(_of_kind(v, EnsoView.Kind.BAR).size(), 0)


func test_miss_raises_effect() -> void:
	# 不打任何鍵：Judge 在 +108ms 後登記不可，此時音符已被 Culler 剔除範圍追上，
	# 所以偵測不能靠可見集合
	# BPM 160 × SCROLL 4 → 3789.3 px/s：音符在 +59ms 就離開剔除範圍，而不可要 +108ms 才登記
	var v := _view("BPM:160\nCOURSE:Oni\nLEVEL:9\n#START\n#SCROLL 4\n1111,\n#END\n")
	v.advance(0.0)
	var first: TjaChart.Note = v.judge.playlist.notes[0]
	v.advance(0.2)
	assert_does_not_have(v._notes._note_culler.at(0.2), 0, "這顆音符此時必須已經被剔除，測試才有意義")
	v.judge.update(0.2)
	v.advance(0.21)
	assert_eq(v.judge.result_of(first), Judge.Res.BAD)
	var bad := v.effects.filter(func(e: Dictionary) -> bool: return e["res"] == Judge.Res.BAD)
	assert_gt(bad.size(), 0, "音符已離開畫面，不可特效仍要出現")


func test_hit_raises_effect_once() -> void:
	var v := _view(SIMPLE)
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.001)
	var n1 := v.effects.size()
	assert_gt(n1, 0)
	v.advance(0.002)
	assert_eq(v.effects.size(), n1, "同一顆音符不能每幀都生一個特效")


func test_enso_view_emits_fx_event() -> void:
	# PlaySession 靠 fx_event 播連段語音與氣球破裂音 → 輸入事件與 poll 出來的事件都要從這裡出來
	var v := _view(SIMPLE)
	var got: Array[Dictionary] = []
	v.fx_event.connect(func(ev: Dictionary) -> void: got.append(ev))
	v.advance(0.0)
	assert_eq(got.size(), 0, "第一次 advance 只建快照、不發事件")
	v.drum_hit(1, true, 0.0)
	assert_eq(got.size(), 1)
	assert_eq([got[0]["type"], got[0]["side"], got[0]["outer"]], [&"input", 1, true], "drum_hit 的輸入事件")
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.001)
	var types := got.map(func(ev: Dictionary) -> StringName: return ev["type"])
	assert_has(types, &"hit", "poll 出來的事件（音符判良）也發（實得 %s）" % [types])


func test_first_advance_does_not_replay_past_judgements() -> void:
	# seek 或中途接手時，過去那 0.6 秒的判定不該一次全噴成特效
	var chart := TjaParser.parse(SIMPLE)
	var j := Judge.new(chart.courses["oni"])
	j.update(1.0)  # 0.0／0.5 兩顆變成不可
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(SkinLoader.new("/nonexistent-skin"), Layout.load_default(), j)
	v.advance(1.0)
	assert_eq(v.effects.size(), 0, "第一次 advance 只建快照")
	v.advance(1.01)
	assert_eq(v.effects.size(), 0)


func test_roll_hits_raise_no_effect() -> void:
	# 2026-11-11：連打條不應該有打擊特效（黃條、氣球都一樣）
	for tja in ["BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n5000,\n0008,\n#END\n",
			"BPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:20\n#START\n7000,\n0008,\n#END\n"]:
		var v := _view(tja)
		v.advance(1.0)
		v.judge.hit(1.0, Judge.DON)
		v.advance(1.01)
		assert_gt(v.judge.roll_hits_of(v.judge.playlist.notes[0]), 0, "打數要有進 Judge")
		assert_eq(v.effects.size(), 0, "連打不出爆炸")


func test_chara_loads_only_for_charts_with_balloons() -> void:
	# 三組氣球動作解碼要時間、佔約 129MB → 沒有氣球的譜面不載；沒有角色素材也不能壞
	var plain := _view(SIMPLE)
	assert_true(_chara_of(plain).is_empty(), "沒有氣球不載")
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:5\n#START\n7008,\n#END\n")
	assert_eq(_chara_of(v).size(), 3, "三組動作都有登記")
	for m: CharaMotion in _chara_of(v).values():
		assert_eq(m.count(), 0, "皮膚沒有角色素材 → 空動作，不崩潰")


func test_roll_tail_cap_starts_where_body_ends() -> void:
	# 測試用的皮膚的尾端圖（Notes/Normal/*/6.png、9.png）圓頭只在 195 寬畫布的左 53px／82px →
	# 畫布左緣要對齊 tail_x，置中畫的話身體會從圓頭右邊凸出約 44px（2026-11-11 實機抓到）
	var r := FxNotes.roll_cap_rect(1500.0, 400.0, 195.0)
	assert_almost_eq(r.position.x, 1500.0, 1e-6)
	assert_almost_eq(r.get_center().y, 400.0, 1e-6)
	assert_eq(r.size, Vector2(195, 195))


func test_gauge_red_cells_use_short_blocks() -> void:
	# Gauge_Light 126×66：下半 21×33 是紅／青／黃短格
	var fill := Rect2(738, 249, 1050, 33)
	var c: Array = FxGauge.gauge_cell(0, 39, fill, Vector2(21, 33))
	assert_eq(c[0], Rect2(738, 249, 21, 33))
	assert_eq(c[1], Rect2(0, 33, 21, 33))


func test_gauge_clear_cells_fill_the_tall_section() -> void:
	# クリア 段的底圖內框是 y 12..77（66 高，比紅段高一倍）；「到黃色時顏色沒有填滿」
	# → 用 Gauge_Light 上方的 21×66 高格：第 3 欄＝左上圓角（第一格）、第 4 欄＝其餘
	var fill := Rect2(738, 249, 1050, 33)
	var first: Array = FxGauge.gauge_cell(39, 39, fill, Vector2(21, 33))
	assert_eq(first[0], Rect2(738 + 39 * 21, 216, 21, 66))
	assert_eq(first[1], Rect2(63, 0, 21, 66))
	var rest: Array = FxGauge.gauge_cell(45, 39, fill, Vector2(21, 33))
	assert_eq(rest[0], Rect2(738 + 45 * 21, 216, 21, 66))
	assert_eq(rest[1], Rect2(84, 0, 21, 66))


func test_missed_note_keeps_flying() -> void:
	# 不可的音符不會原地消失，繼續往左捲（跟太鼓一樣）
	var v := _view(SIMPLE)
	v.advance(0.0)
	v.judge.update(0.3)
	v.advance(0.3)
	var first: TjaChart.Note = v.judge.playlist.notes[0]
	assert_eq(v.judge.result_of(first), Judge.Res.BAD)
	var drawn := _of_kind(v, EnsoView.Kind.NOTE).any(func(d: Dictionary) -> bool: return d["note"] == first)
	assert_true(drawn, "漏打的音符還要在軌道上")


func test_balloon_without_count_is_still_drawn() -> void:
	# 曲包有十幾個難度的 #BALLOON 數量不足 → balloon=0，不能當成「已打滿」而整顆不畫
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n7008,\n#END\n")
	v.advance(0.5)
	var balloons := _of_kind(v, EnsoView.Kind.BALLOON)
	assert_eq(int(balloons.size()), 1, "沒有 #BALLOON 的氣球還是要畫出來")
	assert_eq(int(balloons[0]["need"]), 1, "打數 0 當成需要 1 下（Rules.balloon_need）")


func test_draw_list_follows_branch_switch() -> void:
	var v := _view(BRANCH)
	v.advance(0.0)
	var before := _of_kind(v, EnsoView.Kind.NOTE)
	assert_gt(before.size(), 0)
	assert_eq(int(before[0]["note"].type), 1, "N 路線是小咚")
	v.judge.playlist.switch("M", 0.0)
	v.advance(0.0)
	var after := _of_kind(v, EnsoView.Kind.NOTE)
	assert_gt(after.size(), 0)
	assert_eq(int(after[0]["note"].type), 3, "換 M 路線後要畫大咚")


func test_speed_mult_change_rebuilds_culler() -> void:
	var v := _view(_long_chart())
	v.advance(0.0)
	var slow := _of_kind(v, EnsoView.Kind.NOTE).size()
	v.speed_mult = 2.0
	v.advance(0.0)
	var fast := _of_kind(v, EnsoView.Kind.NOTE).size()
	assert_lt(fast, slow, "倍率變大 → 同一瞬間看得到的音符變少")


func test_overlay_layer_redraws_every_frame() -> void:
	# 每個圖層（含太鼓面板／連擊／分數）畫在各自的子 CanvasItem 上，子節點不會跟著父重畫 →
	# 沒有各自 queue_redraw() 的話整層會凍在第一幀（分數永遠 0、連擊數字永遠不出現）。
	# 假皮膚讓每個元件都有東西畫，每層才有段節點可以數
	var v := _view(SIMPLE, "oni", _fake_skin())
	v.advance(0.0)
	var drawn := {}
	for l in EnsoView.Layer.size():
		for n: Node2D in v._runs[l]:
			drawn[n] = 0
			n.draw.connect(func() -> void: drawn[n] += 1)
	assert_gt(v._runs[EnsoView.Layer.PANEL].size(), 0, "太鼓面板那層要有段節點，測試才有意義")
	v.advance(0.0)
	await wait_process_frames(2)
	var first := drawn.duplicate()
	v.advance(0.1)
	await wait_process_frames(2)
	for n: Node2D in drawn:
		assert_gt(drawn[n], first[n], "%s 每幀都要重畫" % n.get_parent().name)


func test_surplus_run_redraws_empty() -> void:
	# 段節點重複使用：爆炸演完那一層的段數變少，多出來的節點要重畫成空的，不然爆炸凍在最後一格
	var v := _view(SIMPLE, "oni", _fake_skin())
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	var runs: Array = v._runs[EnsoView.Layer.EXPLOSION]
	assert_eq(runs.size(), 1, "打中 → 爆炸那層一段")
	var n: Node2D = runs[0]
	assert_eq(v._run_items[n].size(), 1)
	var drawn := [0]
	n.draw.connect(func() -> void: drawn[0] += 1)
	v.advance(FxExplosion.LIFE + 0.05)
	await wait_process_frames(2)
	assert_eq(v._run_items[n].size(), 0, "演完了 → 清單是空的")
	assert_gt(drawn[0], 0, "空了也要重畫一次，把上一幀的爆炸擦掉")


func test_drum_hit_shows_after_advance() -> void:
	# drum_hit() 只派事件、不重算（一幀多下時只在 advance() 算一次）；桌面截圖工具
	# 按完會再 advance() 一次，截圖那一幀才看得到小鼓亮面
	var v := _view(SIMPLE, "oni", _fake_skin())
	v.advance(0.0)
	v.drum_hit(0, true, 0.0)
	v.advance(0.0)
	var h := 1000.0 / 5.0  # MiniTaiko 180×1000＝5 格
	var srcs: Array = []
	for n: Node2D in v._runs[EnsoView.Layer.PANEL]:
		for it: Dictionary in v._run_items[n]:
			if it.has("src"):
				srcs.append(it["src"])
	assert_has(srcs, Rect2(0, DrumPad.frame_of(0, true) * h, 180, h), "左咔的亮面要在清單裡")


## 記下收到的事件與 draw_list() 被叫了幾次
class SpyFx extends FxComponent:
	var events: Array[Dictionary] = []
	var draws: int = 0

	func layer() -> int:
		return EnsoView.Layer.PANEL

	func on_event(ev: Dictionary) -> void:
		events.append(ev)

	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		draws += 1
		return []


func test_drum_hits_in_one_frame_refresh_once() -> void:
	# 重播一幀可能送好幾下：每下都重算全部元件是白做，等這一幀的 advance() 算一次就好
	var v := _view(SIMPLE, "oni", _fake_skin())
	var spy := SpyFx.new()
	spy.setup(v._ctx)
	v._components.append(spy)
	v.advance(0.0)
	spy.draws = 0
	for i in 3:
		v.drum_hit(i % 2, false, 0.01 * (i + 1))
	assert_eq(spy.draws, 0, "drum_hit() 不重算")
	assert_eq(spy.events.size(), 3, "每一下都派事件")
	v.advance(1.0 / 60.0)
	assert_eq(spy.draws, 1, "這一幀只算一次")


func test_advance_before_entering_tree_fills_layers() -> void:
	# 桌面截圖工具在 SceneTree._init() 裡 add_child 之後馬上 advance()，那時 _ready() 還沒跑 →
	# 圖層節點要在建構時就有，否則這一幀算出來的清單沒地方掛、整個畫面空白
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	autofree(v)
	v.setup(_fake_skin(), Layout.load_default(), Judge.new(chart.courses["oni"]))
	v.advance(0.0)
	assert_false(v.is_inside_tree(), "前提：還沒進場景樹")
	assert_eq(v._layers.size(), EnsoView.Layer.size(), "圖層節點要在建構時就建好")
	if v._layers.size() != EnsoView.Layer.size():
		return
	assert_gt(v._runs[EnsoView.Layer.BG].size(), 0, "背景那層要已經配好段節點")
	assert_gt(v._run_items[v._runs[EnsoView.Layer.BG][0]].size(), 0)


## 忘了覆寫 layer() 的元件
class NoLayerFx extends FxComponent:
	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		return [{"rect": Rect2(0, 0, 10, 10), "color": Color.RED}]


## blend 拼錯的元件
class OddBlendFx extends FxComponent:
	func layer() -> int:
		return EnsoView.Layer.POPUP

	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		return [{"rect": Rect2(0, 0, 10, 10), "color": Color.RED, "blend": "screen"}]


func test_component_without_layer_is_reported_and_skipped() -> void:
	# 基底 layer() 回 -1：不能默默畫到最底層（BG），要報錯、整個略過，而且只報一次
	var v := _view(SIMPLE, "oni", _fake_skin())
	var bad := NoLayerFx.new()
	bad.setup(v._ctx)
	v._components.append(bad)
	v.advance(0.0)
	v.advance(0.1)
	assert_push_error_count(1, "兩幀只報一次")
	for l in EnsoView.Layer.size():
		for n: Node2D in v._runs[l]:
			for it: Dictionary in v._run_items[n]:
				assert_ne(it.get("color"), Color.RED, "沒有層的元件不可以被畫在 %s" % EnsoView.Layer.keys()[l])


func test_unknown_blend_is_reported() -> void:
	var v := _view(SIMPLE, "oni", _fake_skin())
	var odd := OddBlendFx.new()
	odd.setup(v._ctx)
	v._components.append(odd)
	v.advance(0.0)
	v.advance(0.1)
	assert_push_error_count(1, "拼錯的 blend 兩幀只報一次")
	var runs: Array = v._runs[EnsoView.Layer.POPUP]
	assert_eq(runs.size(), 1)
	assert_null((runs[0] as Node2D).material, "照一般混色畫（材質 null）")


func test_blend_runs_split() -> void:
	var a := {"tex": "a"}
	var b := {"tex": "b", "blend": "add"}
	var c := {"tex": "c", "blend": "add"}
	var d := {"rect": Rect2(), "color": Color.WHITE}
	var e := {"tex": "e", "blend": "mul"}
	var runs := EnsoView.blend_runs([a, b, c, d, e] as Array[Dictionary])
	assert_eq(runs.size(), 4)
	assert_eq(runs.map(func(r: Dictionary) -> String: return r["blend"]), ["", "add", "", "mul"])
	assert_same(runs[0]["items"][0], a)
	assert_same(runs[1]["items"][0], b)
	assert_same(runs[1]["items"][1], c, "連續同混色併成一段、順序不變")
	assert_same(runs[2]["items"][0], d)
	assert_same(runs[3]["items"][0], e)


func test_explosion_layer_is_additive() -> void:
	var v := _view(SIMPLE, "oni", _fake_skin())
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	var items: Array[Dictionary] = _component(v, FxExplosion).draw_list(v._clock)
	assert_eq(items.size(), 1)
	assert_eq(items[0]["blend"], "add")
	assert_eq(items[0]["src"], Rect2(0, 0, 390, 390), "1950×1560 ÷ 5×4，良、第 0 格")
	var n: Node2D = v._runs[EnsoView.Layer.EXPLOSION][0]
	assert_eq((n.material as CanvasItemMaterial).blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)


## 實際畫的順序（場景樹裡先畫的在下）：tex 第一次出現在第幾筆；沒有回 -1
func _paint_order(v: EnsoView, tex: String) -> int:
	var i := 0
	for layer: Node in v.get_children():
		for n: Node in layer.get_children():
			for it: Dictionary in v._run_items.get(n, []):
				if it.get("tex", "") == tex:
					return i
				i += 1
	return -1


func test_flying_drawn_under_hit_reactions() -> void:
	# 飛行音符被判定圈的爆炸（第 0–1 步）、判定字（第 1–2 步）、連段橫幅（中段）蓋住，
	# 自己蓋在魂槽上（到魂時）。
	# 同一幀四樣都在畫面上時，畫的順序要是 魂槽 → 飛行音符 → 爆炸 → 判定字 → 橫幅
	var img := SkinLoader.IMG
	var sizes := {
		img + "Gauge/Gauge_Base.png": Vector2i(1195, 756),
		img + "Notes/Flying/0.png": Vector2i(195, 195),
		img + "Effects/Hit_Explosion.png": Vector2i(1950, 1560),
		img + "Judge.png": Vector2i(150, 450),
		img + "Popup/Combo_Base.png": Vector2i(1080, 690),
	}
	var v := _view(SIMPLE, "oni", FakeSkin.new(sizes))
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	v._dispatch({"type": &"combo", "t": 0.0, "n": 50})  # 橫幅只看 n 與 t
	v.advance(2.0 / 60.0)  # 飛行音符第 2 幀（第 1 步）、爆炸與判定字都還在、橫幅第 2 幀
	var order := {}
	for k: String in ["Gauge/Gauge_Base.png", "Notes/Flying/0.png", "Effects/Hit_Explosion.png", "Judge.png", "Popup/Combo_Base.png"]:
		order[k] = _paint_order(v, img + k)
		assert_gt(order[k], -1, "%s 這一幀要在畫面上，測試才有意義" % k)
	assert_lt(order["Gauge/Gauge_Base.png"], order["Notes/Flying/0.png"], "飛行音符蓋在魂槽上")
	assert_lt(order["Notes/Flying/0.png"], order["Effects/Hit_Explosion.png"], "爆炸蓋在飛行音符上")
	assert_lt(order["Notes/Flying/0.png"], order["Judge.png"], "判定字蓋在飛行音符上")
	assert_lt(order["Notes/Flying/0.png"], order["Popup/Combo_Base.png"], "連段橫幅蓋在飛行音符上")


func test_judge_text_cell_from_skin_size() -> void:
	# Judge.png 150×450＝3 列（良／可／不可）→ 一格 150 高
	var v := _view(SIMPLE, "oni", FakeSkin.new({SkinLoader.IMG + "Judge.png": Vector2i(150, 450)}))
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	var items: Array[Dictionary] = _component(v, FxJudgeText).draw_list(v._clock)
	assert_eq(items.size(), 1)
	assert_eq(items[0]["src"], Rect2(0, 0, 150, 150), "良是第 0 列")
	var at := Layout.load_default().point("judge_text")
	assert_eq(items[0]["dst"], Rect2(at.x - 75, at.y - 75 - 18, 150, 150), "第 0 幀在定位上方 18px")
	v.advance(4.0 / 60.0)
	items = _component(v, FxJudgeText).draw_list(v._clock)
	assert_eq(items[0]["dst"], Rect2(at.x - 75, at.y - 75, 150, 150), "第 4 幀落到定位")


func test_judge_text_age_uses_real_clock() -> void:
	# 練習 0.5 倍：譜面走 0.12 秒＝實際 0.24 秒＝第 14 幀（開始淡出）；譜面 0.15 秒＝實際 18 幀＝壽命
	var v := _view(SIMPLE, "oni", FakeSkin.new({SkinLoader.IMG + "Judge.png": Vector2i(150, 450)}))
	v.speed = 0.5
	v.reset()
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	v.advance(0.12)
	var items: Array[Dictionary] = _component(v, FxJudgeText).draw_list(v._clock)
	assert_eq(items.size(), 1)
	assert_almost_eq((items[0]["mod"] as Color).a, 0.88, 1e-6, "實際第 14 幀（譜面才第 7 幀）")
	v.advance(0.15)
	assert_eq(_component(v, FxJudgeText).draw_list(v._clock).size(), 0, "實際 18 幀＝壽命 → 消失")


func test_judge_text_clamps_when_clock_pulled_back() -> void:
	# 音訊收斂把時鐘往回拉幾毫秒 → 年齡是負的：夾在第 0 幀的樣子（不提早落到定位、不透明度不超過 1）
	var v := _view(SIMPLE, "oni", FakeSkin.new({SkinLoader.IMG + "Judge.png": Vector2i(150, 450)}))
	var jt: FxJudgeText = _component(v, FxJudgeText)
	jt.on_event({"type": &"hit", "t": 1.0, "res": Judge.Res.GOOD, "big": false, "kind": Judge.DON, "note": null})
	var items := jt.draw_list(FxClock.make(v.judge, 0.99, 1.0))
	assert_eq(items.size(), 1)
	var at := Layout.load_default().point("judge_text")
	assert_eq((items[0]["dst"] as Rect2).position.y, at.y - 75.0 - 18.0, "夾在第 0 幀（定位上方 18px）")
	assert_eq((items[0]["mod"] as Color).a, 1.0)


func test_components_empty_on_missing_skin() -> void:
	# 皮膚整個不在：每個元件的清單都要能被 _paint 吃掉、不出 error（黃條、氣球、gogo、打擊、輸入都走一遍）
	var tja := "BPM:120\nCOURSE:Oni\nLEVEL:9\nBALLOON:3\n#START\n1111,\n#GOGOSTART\n5008,\n7008,\n#END\n"
	var v := _view(tja)
	for i in 10:
		var t := i * 0.5
		v.judge.hit(t, Judge.DON)
		v.drum_hit(i % 2, i % 3 == 0, t)
		v.advance(t)
		await wait_process_frames(1)
	for c in v._components:
		for it in c.draw_list(v._clock):
			assert_true(it.has("tex") or it.has("rect") or it.has("text"), "清單只能是三種之一：%s" % it)
	assert_engine_error_count(0, "advance 十幀不能出 error")


func test_setup_again_starts_from_new_time() -> void:
	# 重新開始一首（重打、回選曲再進來）：Culler 不能還錨在上一局的時間
	var v := _view(_long_chart())
	v.advance(100.0)
	var chart := TjaParser.parse(_long_chart())
	v.setup(v.skin, Layout.load_default(), Judge.new(chart.courses["oni"]))
	v.advance(0.0)
	# 只看「有畫東西」不夠：剔除器卡在舊時間時回傳的是舊音符，數量一樣 > 0
	assert_true(_drawn_at(v, 0.0), "重新開始後要畫的是 t=0 附近的音符")


func test_time_going_backwards_rebuilds() -> void:
	# 音訊收斂會把時鐘往回拉，Android 背景恢復後更大；Culler 的游標只能往前走
	var v := _view(_long_chart())
	v.advance(50.0)
	v.advance(1.0)
	assert_true(_drawn_at(v, 1.0), "時間倒退後要畫的是 t=1 附近的音符")


## 繪製清單裡有沒有時間落在 t 附近的音符
func _drawn_at(v: EnsoView, t: float) -> bool:
	return _of_kind(v, EnsoView.Kind.NOTE).any(
		func(d: Dictionary) -> bool: return absf(float(d["note"].time) - t) < 1.0)


func test_combo_row_follows_colour_thresholds() -> void:
	# 2026-11-11：10~49 白、50~99 銀、100 以上金（Combo_Number 的三列）
	assert_eq(FxTaikoPanel.combo_row(10), 0)
	assert_eq(FxTaikoPanel.combo_row(49), 0)
	assert_eq(FxTaikoPanel.combo_row(50), 1)
	assert_eq(FxTaikoPanel.combo_row(99), 1)
	assert_eq(FxTaikoPanel.combo_row(100), 2)


func test_gauge_clear_cell_follows_norma() -> void:
	# 50 格裡達標那一格之後換黃色亮塊。おに（norma 80）的黃格從第 40 格（index 39）開始
	assert_eq(FxGauge.gauge_clear_cell(80.0), 39)
	assert_eq(FxGauge.gauge_clear_cell(70.0), 34)
	assert_eq(FxGauge.gauge_clear_cell(60.0), 29)


func test_gauge_row_follows_norma() -> void:
	# Gauge_Base 9 列：0~2＝1P 紅槽的三種クリア門檻（80／70／60%），3~5＝2P 藍槽，6~8＝刻度。
	# 哪一列配哪個門檻：黃色達標段起點 832／727／622。
	assert_eq(FxGauge.gauge_row(80.0), 0)
	assert_eq(FxGauge.gauge_row(70.0), 1)
	assert_eq(FxGauge.gauge_row(60.0), 2)


func test_missing_skin_does_not_crash_draw() -> void:
	var v := _view(SIMPLE)
	v.advance(0.0)
	v.queue_redraw()
	await wait_process_frames(2)
	assert_gt(v.draw_list().size(), 0, "素材全缺還是要算得出清單")


func test_restart_does_not_keep_previous_gogo() -> void:
	# _sync_state() 只在「有小節線早於 now」時才寫 _gogo；重開一局後 now 會退到前奏（負值），
	# 一條小節線都不合格 → 上一局的 gogo 會留著，整段前奏都亮著 GoGo 軌道與 gogo 音符臉
	# 用同一首重打（重來、回選曲再進來）：大多數曲子結尾就是 gogo
	var tja := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n#END\n"
	var v := _view(tja)
	v.advance(3.5)
	assert_true(v._clock.gogo, "這首結尾本來就在 gogo 裡，測試才有意義")
	var chart := TjaParser.parse(tja)
	v.setup(v.skin, Layout.load_default(), Judge.new(chart.courses["oni"]))
	v.advance(-2.0)
	assert_false(v._clock.gogo, "重開一局的前奏不該留著上一局的 gogo")


func test_soul_row_switches_only_when_full() -> void:
	# 比對平均亮度：截圖未滿魂時 mean 17505 ↔ 素材第 1 列（白）17385；滿魂換第 2 列的金
	assert_eq(FxGauge.soul_row(0.54), 1)
	assert_eq(FxGauge.soul_row(0.94), 1)
	assert_eq(FxGauge.soul_row(1.0), 2)


func test_view_does_not_eat_touches() -> void:
	# EnsoView 是 Control，mouse_filter 預設 STOP → 會把觸控吃掉，疊在上面的 PlayHud 的
	# _unhandled_input 就永遠收不到（2026-11-11 實機實測：工具列點不開）
	var v := _view(SIMPLE)
	assert_eq(v.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_tex_field_texture_object_used_as_is() -> void:
	# 咚醬的角色動作（CharaMotion）不在皮膚快取裡，清單的 "tex" 直接放 Texture2D：原物件回傳、不問皮膚
	var skin := FakeSkin.new({"a.png": Vector2i(4, 4)})
	var v := _view(SIMPLE, "oni", skin)
	var t := ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	skin.asked.clear()  # setup 的預熱問過的不算
	assert_same(v._texture_of({"tex": t, "dst": Rect2(0, 0, 8, 8)}), t)
	assert_eq(skin.asked.size(), 0, "Texture2D 不經過皮膚")


func test_tex_field_path_resolved_through_skin() -> void:
	# 字串路徑照舊走皮膚（有的給貼圖、沒有的給 null；StringName 同一條）
	var skin := FakeSkin.new({"a.png": Vector2i(4, 4)})
	var v := _view(SIMPLE, "oni", skin)
	var t := v._texture_of({"tex": "a.png", "dst": Rect2()})
	assert_not_null(t)
	assert_same(t, skin.texture("a.png"))
	assert_true(skin.asked.has("a.png"))
	assert_null(v._texture_of({"tex": "missing.png", "dst": Rect2()}))
	assert_same(v._texture_of({"tex": &"a.png", "dst": Rect2()}), t)


# ---- 這一局的資訊與選組：setup() 抽一次、reset() 不重抽、apply_sets() 換成重播腳本的組 ----

const BG_DIR := "Image/04.EnsoGame/Background/"


## 上段兩組（0、1）、下段一組的假皮膚；每組一張 aup2，圖檔名帶組號
func _sets_tree() -> Aup2Tree:
	var t := Aup2Tree.new()
	for u in 2:
		t.scene(BG_DIR + "Upper/%d/Normal_1P/0" % u, 1920, 276, [Aup2Tree.obj("u%d.png" % u, 100, 50, [0, 9])])
	t.scene(BG_DIR + "Lower/Normal/0/0", 1920, 540, [Aup2Tree.obj("l0.png", 1920, 540, [0, 9])])
	return t


## 背景這一幀畫的上段圖檔名
func _upper_file(v: EnsoView) -> String:
	for it in _component(v, FxBackground).draw_list(v._clock):
		if it.has("tex") and str(it["tex"]).get_file().begins_with("u"):
			return str(it["tex"]).get_file()
	return ""


## 會數 setup 次數、但跟選組無關的元件
class SetupSpyFx extends FxComponent:
	var setups := 0

	func layer() -> int:
		return EnsoView.Layer.PANEL

	func setup(c: FxContext) -> void:
		super(c)
		setups += 1


## 會數 setup 次數、而且跟選組有關的元件
class SetsSpyFx extends SetupSpyFx:
	func uses_sets() -> bool:
		return true


func test_setup_rolls_sets_each_time_and_reset_keeps_them() -> void:
	var t := _sets_tree()
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	var seen := {}
	for i in 40:  # 每次進入演奏（含重打同一首）都重抽：40 次兩組都要抽到
		v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]))
		seen[int(v._ctx.sets["upper"])] = true
	assert_eq(seen.size(), 2, "setup 每次重抽")
	assert_eq(v._ctx.sets.keys().size(), 6, "六類都有值：upper、lower、lower_clear、dancer、mob、footer")
	var picked := int(v._ctx.sets["upper"])
	v.advance(0.5)
	for i in 30:  # seek／A-B／變速都走 reset()
		v.reset()
		v.advance(0.5 + i)
		assert_eq(int(v._ctx.sets["upper"]), picked, "reset() 不重抽")
		assert_eq(_upper_file(v), "u%d.png" % picked)
	t.remove()


func test_setup_info_sets_are_used() -> void:
	var t := _sets_tree()
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	for u in 2:
		v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": u}})
		v.advance(0.0)
		assert_eq(_upper_file(v), "u%d.png" % u, "info 的組優先")
	v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 7}})
	assert_eq(int(v._ctx.sets["upper"]), 0, "皮膚沒有的組退到 0")
	t.remove()


func test_speed_change_keeps_background_phase() -> void:
	# 背景照實際時間走（clock.real）；變速時 (now−原點)÷速度 會一次跳到新值，EnsoView.speed 的 setter 記下差額讓相位接得上
	var t := Aup2Tree.new()
	t.scene(BG_DIR + "Upper/0/Normal_1P/0", 1920, 276, [Aup2Tree.obj("m.png", 100, 50, [0, 999], "0.00,999.00,直線移動,0")])
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 0}})
	var x_at := func(now: float) -> float:
		v.advance(now)
		for it in _component(v, FxBackground).draw_list(v._clock):
			if str(it.get("tex", "")).get_file() == "m.png":
				return (it["dst"] as Rect2).position.x
		return NAN
	var x1: float = x_at.call(10.0)
	assert_eq(x1, 960.0 + floorf((10.0 + 4.033033) * 60.0) - 50.0, "速度 1：第 floor((10+4.033033)×60) 格")
	v.speed = 0.5
	v.reset()
	assert_eq(x_at.call(10.0), x1, "變速那一刻：同一格，不跳")
	assert_eq(x_at.call(10.5), x1 + 60.0, "0.5 倍速：譜面 0.5 秒＝實際 1 秒＝60 格")
	v.speed = 1.0
	v.reset()
	assert_eq(x_at.call(10.5), x1 + 60.0, "變回 1 倍速：也不跳")
	assert_eq(x_at.call(11.5), x1 + 120.0, "之後 1 倍速：譜面 1 秒＝60 格")
	# 重新開始一局：相位從這局的速度重算，不帶上一局的修正
	v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 0}})
	assert_eq(x_at.call(10.0), x1, "新的一局：回到速度 1 的公式")
	t.remove()


func test_apply_sets_same_sets_does_not_setup_again() -> void:
	var t := _sets_tree()
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 1}})
	var spy := SetsSpyFx.new()
	spy.setup(v._ctx)
	v._components.append(spy)
	assert_eq(spy.setups, 1)
	v.apply_sets({"upper": 1})
	assert_eq(spy.setups, 1, "組沒變：連跟選組有關的元件也不重新 setup（setup 會重載貼圖）")
	v.apply_sets({"upper": 1, "lower": 0, "footer": 0})
	assert_eq(spy.setups, 1, "沒給的類別本來就是 0：還是同一組")
	v.apply_sets({"upper": 0})
	assert_eq(spy.setups, 2, "組換了：重新 setup 一次")
	t.remove()


func test_apply_sets_resetups_only_set_components() -> void:
	var t := _sets_tree()
	var chart := TjaParser.parse(SIMPLE)
	var v := EnsoView.new()
	add_child_autofree(v)
	v.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 0}})
	var spy := SetupSpyFx.new()
	spy.setup(v._ctx)
	v._components.append(spy)
	v.advance(0.0)
	assert_eq(_upper_file(v), "u0.png")
	v.apply_sets({"upper": 1, "lower": 0})
	v.advance(1.0 / 60.0)
	assert_eq(_upper_file(v), "u1.png", "背景換成重播腳本的組")
	assert_eq(spy.setups, 1, "跟選組無關的元件不重新 setup")
	assert_eq(v._ctx.sets, {"upper": 1, "lower": 0, "lower_clear": 0, "dancer": 0, "mob": 0, "footer": 0},
			"沒給的類別退到 0（比對可重現）")
	v.apply_sets({"upper": 1})
	assert_eq(_upper_file(v), "u1.png", "組沒變：不動")
	t.remove()


func test_scoreboard_on_by_default_with_isolated_settings() -> void:
	# 設定檔是暫存的空檔 → 判定數面板預設顯示。若測試吃到開發機真的 settings.json（"scoreboard": false）會紅
	var v := _view(SIMPLE, "oni", _fake_skin())
	v.advance(0.0)
	var sb := _component(v, FxScoreboard) as FxScoreboard
	assert_not_null(sb, "COMPONENTS 有判定數面板")
	assert_true(sb.enabled)
	assert_gt(sb.draw_list(v._clock).size(), 0, "面板有東西可畫")


# ---- 曲名：SONG_INFO 層、這一局的資訊帶曲名、清單的字型可以是 Font 物件、長曲名的橫向壓縮 ----

## 有字型（Godot 內建字型的複本）的假皮膚
func _font_skin(sizes := {}) -> FakeSkin:
	var skin := FakeSkin.new(sizes)
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	skin.fonts["Font/Default.otf"] = f
	return skin


## 實際畫的順序：曲名那一筆（Font 物件的文字）第一次出現在第幾筆；沒有回 -1
func _paint_order_title(v: EnsoView, title: String) -> int:
	var i := 0
	for layer: Node in v.get_children():
		for n: Node in layer.get_children():
			for it: Dictionary in v._run_items.get(n, []):
				if it.get("text", "") == title:
					return i
				i += 1
	return -1


func test_song_info_layer_sits_between_flying_and_explosion() -> void:
	# 曲名蓋在飛行音符與煙火上，判定圈的爆炸不會碰到右上角 → 緊接在 FLYING 之上
	assert_eq(EnsoView.Layer.keys(), ["BG", "LOWER", "CHARA", "LANE", "GAUGE", "FLYING", "SONG_INFO", "EXPLOSION",
			"PANEL", "JUDGE_TEXT", "POPUP", "END"])
	var img := SkinLoader.IMG
	var v := EnsoView.new()
	add_child_autofree(v)
	var chart := TjaParser.parse(SIMPLE)
	v.setup(_font_skin({img + "Notes/Flying/0.png": Vector2i(195, 195), img + "Effects/Hit_Explosion.png": Vector2i(1950, 1560)}),
			Layout.load_default(), Judge.new(chart.courses["oni"]), {"title": "Song"})
	v.advance(0.0)
	v.judge.hit(0.0, Judge.DON)
	v.advance(0.0)
	v.advance(2.0 / 60.0)  # 飛行音符第 1 步、爆炸還在
	var fly := _paint_order(v, img + "Notes/Flying/0.png")
	var title := _paint_order_title(v, "Song")
	var boom := _paint_order(v, img + "Effects/Hit_Explosion.png")
	assert_gt(fly, -1, "飛行音符這一幀要在畫面上")
	assert_gt(boom, -1, "爆炸這一幀要在畫面上")
	assert_gt(title, -1, "曲名要畫")
	assert_lt(fly, title, "曲名蓋在飛行音符上")
	assert_lt(title, boom, "曲名在爆炸之下（緊接 FLYING 的一層）")


func test_setup_info_title_reaches_context() -> void:
	var v := _view(SIMPLE)
	assert_eq(v._ctx.song_title, "", "沒給：空字串")
	var chart := TjaParser.parse(SIMPLE)
	v.setup(v.skin, Layout.load_default(), Judge.new(chart.courses["oni"]), {"title": "テスト曲"})
	assert_eq(v._ctx.song_title, "テスト曲")
	assert_not_null(_component(v, FxSongTitle), "COMPONENTS 有曲名")
	v.setup(v.skin, Layout.load_default(), Judge.new(chart.courses["oni"]))
	assert_eq(v._ctx.song_title, "", "下一局沒給：不留上一局的曲名")


func test_font_field_object_used_as_is() -> void:
	# 清單的 "font" 可以是 Font 物件（FxSongTitle 的 FontVariation：palt、字距），不問皮膚；字串路徑照舊走皮膚
	var skin := _font_skin()
	var v := _view(SIMPLE, "oni", skin)
	var fv := FontVariation.new()
	skin.asked.clear()
	assert_same(v._font_of({"text": "a", "font": fv}), fv)
	assert_eq(skin.asked.size(), 0, "Font 物件不經過皮膚")
	assert_same(v._font_of({"text": "a", "font": "Font/Default.otf"}), skin.fonts["Font/Default.otf"])
	assert_null(v._font_of({"text": "a", "font": "Font/Missing.otf"}))


func test_text_scale_x_squeezes_around_pivot() -> void:
	# 長曲名：以 pivot（右緣、基線）為軸橫向縮；沒有 scale_x 不變形
	assert_eq(EnsoView.text_transform({"text": "a"}), Transform2D.IDENTITY)
	var t := EnsoView.text_transform({"text": "a", "scale_x": 0.5, "pivot": Vector2(1865, 86)})
	assert_eq(t * Vector2(1865, 86), Vector2(1865, 86), "軸不動")
	assert_eq(t * Vector2(1065, 86), Vector2(1465, 86), "左邊 800px 變 400px")
	assert_eq(t * Vector2(1865, 30), Vector2(1865, 30), "不縮高")


# ---- 文字項目的畫法接線：用記錄呼叫的假 canvas item，直接餵 _paint ----

## 代替 CanvasItem：把 _paint 對它的呼叫依序記成 [名稱, 參數…]
class DrawSpy extends RefCounted:
	var calls: Array = []

	func draw_set_transform_matrix(m: Transform2D) -> void:
		calls.append(["xf", m])

	func draw_string_outline(font, pos, text, _align, _width, _size, outline, _color) -> void:
		calls.append(["outline", font, pos, text, outline])

	func draw_string(font, pos, text, _align, _width, _size, _color) -> void:
		calls.append(["string", font, pos, text])

	func draw_texture_rect(tex, _rect, _tile, _mod) -> void:
		calls.append(["tex", tex])

	func draw_rect(_rect, _color) -> void:
		calls.append(["rect"])

	func names() -> Array:
		return calls.map(func(c: Array) -> String: return c[0])


func _spy_paint(v: EnsoView, items: Array) -> DrawSpy:
	var spy := DrawSpy.new()
	v._paint(spy, items)
	return spy


func _squeezed_item(font) -> Dictionary:
	return {"text": "long", "font": font, "size": 53, "pos": Vector2(1000, 86), "outline": 24,
			"scale_x": 0.5, "pivot": Vector2(1865, 86)}


func test_paint_text_with_scale_x_sets_squeeze_then_restores_base() -> void:
	var v := _view(SIMPLE)
	var base := v.layout.transform_for(v.get_viewport_rect().size)
	var fv := FontVariation.new()
	var spy := _spy_paint(v, [_squeezed_item(fv)])
	assert_eq(spy.names(), ["xf", "xf", "outline", "string", "xf"], "基準 → 壓縮 → 描邊 → 填色 → 復原")
	if spy.calls.size() != 5:
		return  # 序列不對就不往下取（避免越界的次生錯誤蓋掉真正的差異）
	assert_eq(spy.calls[0][1], base, "開頭套基準變換")
	var sq: Transform2D = spy.calls[1][1]
	# 期望值自己推：以 pivot 為軸、x 縮 0.5；軸上的點不動，左邊 200 變 100
	var pivot := Vector2(1865, 86)
	assert_eq(sq.x, base.x * 0.5, "x 軸縮放＝scale_x")
	assert_eq(sq.y, base.y, "y 軸不變")
	assert_eq(sq * pivot, base * pivot, "軸不動")
	assert_eq(sq * (pivot - Vector2(200, 0)), base * (pivot - Vector2(100, 0)), "左邊 200 變 100")
	assert_eq(sq.origin, base * Vector2(pivot.x * 0.5, 0.0), "原點位移＝pivot.x*(1-0.5)")
	assert_eq(spy.calls[2][4], 24)
	assert_eq(spy.calls[3][2], Vector2(1000, 86), "字的位置不被改（縮放靠變換）")
	assert_eq(spy.calls[4][1], base, "復原成基準變換")


func test_paint_item_after_squeezed_text_uses_base_transform() -> void:
	# 壓縮不能洩漏給下一筆：貼圖畫之前最後一次設的變換是基準
	var skin := _font_skin({"a.png": Vector2i(4, 4)})
	var v := _view(SIMPLE, "oni", skin)
	var base := v.layout.transform_for(v.get_viewport_rect().size)
	var spy := _spy_paint(v, [_squeezed_item(FontVariation.new()), {"tex": "a.png", "dst": Rect2(0, 0, 4, 4)}])
	assert_eq(spy.names(), ["xf", "xf", "outline", "string", "xf", "tex"])
	if spy.calls.size() != 6:
		return
	assert_eq(spy.calls[4][1], base, "貼圖前的最後一次變換是基準")


func test_paint_text_without_scale_x_sets_no_transform() -> void:
	# 名牌、判定數面板那種：基準 → 描邊 → 填色，沒有多餘的變換
	var v := _view(SIMPLE)
	var fv := FontVariation.new()
	var spy := _spy_paint(v, [{"text": "n", "font": fv, "size": 20, "pos": Vector2(5, 6), "outline": 3}])
	assert_eq(spy.names(), ["xf", "outline", "string"])
	var plain := _spy_paint(v, [{"text": "n", "font": fv, "size": 20, "pos": Vector2(5, 6)}])
	assert_eq(plain.names(), ["xf", "string"], "沒有 outline 就不描邊")


func test_paint_text_font_object_and_path_both_resolve() -> void:
	var skin := _font_skin()
	var v := _view(SIMPLE, "oni", skin)
	var fv := FontVariation.new()
	var by_obj := _spy_paint(v, [{"text": "a", "font": fv, "pos": Vector2.ZERO}])
	assert_eq(by_obj.names(), ["xf", "string"])
	if by_obj.calls.size() != 2:
		return
	assert_same(by_obj.calls[1][1], fv, "Font 物件原樣拿來畫")
	skin.asked.clear()
	var by_path := _spy_paint(v, [{"text": "a", "font": "Font/Default.otf", "pos": Vector2.ZERO}])
	assert_true(skin.asked.has("Font/Default.otf"), "路徑走皮膚")
	if by_path.calls.size() != 2:
		return
	assert_same(by_path.calls[1][1], skin.fonts["Font/Default.otf"], "畫的是 skin.font() 回的那個")
	var missing := _spy_paint(v, [{"text": "a", "font": "Font/Missing.otf", "pos": Vector2.ZERO, "scale_x": 0.5}])
	assert_eq(missing.names(), ["xf"], "找不到字型：只有開頭的基準變換，不畫、不壓縮")


func test_info_drum_mode_reaches_components_and_opaque_skips_dancers() -> void:
	# 這一局的資訊的 drum_mode：抄進 FxContext；不透明鼓面時舞者一張都不載，背景／觀眾／footer 照載
	var dan := "Image/04.EnsoGame/Dancer/"
	var t := _sets_tree()
	DirAccess.make_dir_recursive_absolute(t.root.path_join(dan + "0"))
	var f := FileAccess.open(t.root.path_join(dan + "0/MainConfig.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"dancerShowCount": 1, "dancerTypeLock": [0], "dancerGaugePercent": [0]}))
	f.close()
	t.config(dan + "0/0", {"loopMotionMeasureCount": 1, "dancerLoopX": [0], "dancerLoopY": [0], "dancerLoopMotionIndex": [0]})
	t.png(dan + "0/0/Loop/0.png", 10, 10)
	var chart := TjaParser.parse(SIMPLE)
	for mode: int in [PlayHud.DrumMode.OUTLINE, PlayHud.DrumMode.TRANSLUCENT, PlayHud.DrumMode.OPAQUE]:
		var skin := t.skin()
		var v := EnsoView.new()
		add_child_autofree(v)
		v.setup(skin, Layout.load_default(), Judge.new(chart.courses["oni"]), {"sets": {"upper": 0}, "drum_mode": mode})
		assert_eq(v._ctx.drum_mode, mode)
		var got := skin.asked.keys().filter(func(p: String) -> bool: return p.contains("/Dancer/"))
		assert_eq(got, [] if mode == PlayHud.DrumMode.OPAQUE else [dan + "0/0/Loop/0.png"], "模式 %d" % mode)
		assert_true(skin.asked.has(BG_DIR + "Upper/0/Normal_1P/0/u0.png"), "背景照載")
	var v2 := EnsoView.new()
	add_child_autofree(v2)
	v2.setup(t.skin(), Layout.load_default(), Judge.new(chart.courses["oni"]))
	assert_eq(v2._ctx.drum_mode, PlayHud.DrumMode.OUTLINE, "沒給：輪廓線")
	t.remove()


func test_chara_layer_order_is_pinned() -> void:
	# CHARA 層由下到上：咚醬（含滿魂光暈）→ 成績段位徽章（花瓣壓在咚醬身上）→ 判定數面板（半透明蓋在咚醬與徽章上）→ 加分字。
	# 期望順序是這裡自己寫的字面清單
	var got: Array = []
	for cls: Script in EnsoView.COMPONENTS:
		if (cls.new() as FxComponent).layer() == EnsoView.Layer.CHARA:
			got.append(cls.resource_path.get_file())
	assert_eq(got, ["chara.gd", "score_rank.gd", "scoreboard.gd", "score_add.gd"], "CHARA 層元件照 COMPONENTS 順序＝由下到上")


func test_lower_layer_order_is_pinned() -> void:
	# 下段（LOWER）由下到上：舞者 → footer → 觀眾 → 火柱（觀眾 vs 火柱未確認）。期望順序是這裡自己寫的字面清單
	var lower: Array = []
	for cls: Script in EnsoView.COMPONENTS:
		if (cls.new() as FxComponent).layer() == EnsoView.Layer.LOWER:
			lower.append(cls.resource_path.get_file())
	assert_eq(lower, ["dancers.gd", "footer.gd", "mob.gd", "gogo_splash.gd"], "LOWER 層元件照 COMPONENTS 順序＝由下到上")
	# 下段背景在更底下的 BG 層（跟 COMPONENTS 的順序無關）：舞者與觀眾不會被它蓋住
	var bg := preload("res://src/view/fx/background.gd").new() as FxComponent
	assert_eq(bg.layer(), EnsoView.Layer.BG)
	assert_lt(EnsoView.Layer.BG, EnsoView.Layer.LOWER)


## 換色用：有咚醬 Config 與 normal 動作的假皮膚（測試用的皮膚的 Config 值；動作每張 8×8）
class CharaSkin extends FakeSkin:
	func _init(sizes: Dictionary) -> void:
		super(sizes)
		var texs: Array[Texture2D] = []
		var offs: Array[Vector2] = []
		for i in range(0, 471, 3):
			texs.append(ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)))
			offs.append(Vector2.ZERO)
		cache_motion(FxChara.CHARA_DIR + "/normal", 3, CharaMotion.make(texs, offs, 3, 471))

	func config(rel_dir: String) -> Dictionary:
		if rel_dir == FxChara.CHARA_DIR:
			return {"ensoGameX": [-83, -83], "ensoGameY": [-111, 690], "ensoGameNormalScale": 0.81, "normalMotionBeat": 4}
		return {}


## "fx" 拼錯的元件
class OddFx extends FxComponent:
	func layer() -> int:
		return EnsoView.Layer.POPUP

	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		return [{"rect": Rect2(0, 0, 10, 10), "color": Color.RED, "fx": "sepia"}]


## "fx" 與 "blend" 並存的元件（blend 會被忽略）
class FxBlendBoth extends FxComponent:
	func layer() -> int:
		return EnsoView.Layer.POPUP

	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		return [{"rect": Rect2(0, 0, 10, 10), "color": Color.RED, "fx": CharaTint.FX, "blend": "add"}]


func _chara_view() -> EnsoView:
	var skin := CharaSkin.new(_fake_skin()._sizes)
	return _view(_long_chart(), "oni", skin)


func test_blend_runs_split_by_fx() -> void:
	var a := {"tex": "a"}
	var b := {"tex": "b", "fx": CharaTint.FX}
	var c := {"tex": "c", "fx": CharaTint.FX}
	var d := {"tex": "d"}
	var e := {"tex": "e", "blend": "add"}
	var runs := EnsoView.blend_runs([a, b, c, d, e] as Array[Dictionary])
	assert_eq(runs.map(func(r: Dictionary) -> String: return r["blend"]), ["", "", "", "add"])
	assert_eq(runs.map(func(r: Dictionary) -> String: return r["fx"]), ["", CharaTint.FX, "", ""], "換色的連續項目自成一段")
	assert_same(runs[1]["items"][1], c, "連續同換色併成一段、順序不變")
	assert_same(runs[2]["items"][0], d)


func test_chara_draws_with_tint_material_under_scoreboard() -> void:
	# 咚醬那一段掛換色材質；同層的判定數面板（半透明蓋在咚醬上）在後面的段、一般混色、不換色
	var v := _chara_view()
	v.advance(0.5)
	var runs: Array = v._runs[EnsoView.Layer.CHARA]
	assert_gt(runs.size(), 1, "前提：咚醬與判定數面板各一段")
	if runs.size() < 2:
		return
	var first: Node2D = runs[0]
	assert_true(first.material is ShaderMaterial, "咚醬那一段掛 ShaderMaterial")
	if first.material is ShaderMaterial:
		assert_eq((first.material as ShaderMaterial).shader, CharaTint.SHADER)
	assert_true((v._run_items[first] as Array).all(func(it: Dictionary) -> bool: return it.get("fx") == CharaTint.FX), "那一段只有換色的項目")
	var board := _component(v, FxScoreboard).draw_list(v._clock)
	assert_gt(board.size(), 0, "前提：判定數面板有畫")
	var second: Node2D = runs[1]
	assert_null(second.material, "面板那一段一般混色、不換色")
	assert_true((v._run_items[second] as Array).has(board[0]), "面板畫在咚醬那一段之後（蓋在上面）")
	assert_lt(first.get_index(), second.get_index(), "場景樹裡咚醬那一段先畫")
	_assert_runs_unshifted(v)


## 層內順序只靠場景樹的先後：段節點與層節點的 z_index 都要是 0、z_as_relative 沒被動過（誰設了 z_index = 1 就會跳過同層其他段的順序）
func _assert_runs_unshifted(v: EnsoView) -> void:
	for l in EnsoView.Layer.size():
		var layer_node: Node2D = v._layers[l]
		var tag: String = EnsoView.Layer.keys()[l]
		assert_eq(layer_node.z_index, 0, "%s 層節點 z_index" % tag)
		assert_true(layer_node.z_as_relative, "%s 層節點 z_as_relative" % tag)
		for n: Node2D in v._runs[l]:
			assert_eq(n.z_index, 0, "%s 的段 z_index" % tag)
			assert_true(n.z_as_relative, "%s 的段 z_as_relative" % tag)


## POPUP 層：氣球咚醬（換色那一段）→ 連打扇子 → 氣球彈出物，由下到上
class PopupProbe extends FxComponent:
	func layer() -> int:
		return EnsoView.Layer.POPUP

	func draw_list(_clock: FxClock) -> Array[Dictionary]:
		return [{"rect": Rect2(0, 0, 10, 10), "color": Color.RED}]


## 有氣球咚醬動作與氣球彈出物圖的假皮膚
class BalloonCharaSkin extends CharaSkin:
	func _init(sizes: Dictionary) -> void:
		var all := sizes.duplicate()
		all[FxBalloonPopup.BASE] = Vector2i(284, 253)
		all[FxBalloonPopup.NUMBER] = Vector2i(720, 86)
		all[FxBalloonPopup.ANIME] = Vector2i(390, 2880)
		all[FxBalloonPopup.MISS] = Vector2i(119, 72)
		super(all)
		for m: String in FxBalloonChara.CHARA_MOTIONS:
			var texs: Array[Texture2D] = [ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))]
			var offs: Array[Vector2] = [Vector2.ZERO]
			cache_motion(FxBalloonChara.CHARA_DIR + "/" + m, SkinPack.chara_every(m), CharaMotion.make(texs, offs, SkinPack.chara_every(m), 1))


func test_popup_layer_order_is_pinned() -> void:
	# POPUP 層由下到上：連段橫幅 → 氣球咚醬 → 連打扇子 → 氣球彈出物（咚醬在扇子之下）。期望順序是這裡自己寫的字面清單
	var got: Array = []
	for cls: Script in EnsoView.COMPONENTS:
		if (cls.new() as FxComponent).layer() == EnsoView.Layer.POPUP:
			got.append(cls.resource_path.get_file())
	assert_eq(got, ["combo_banner.gd", "balloon_chara.gd", "roll_fan.gd", "balloon_popup.gd"], "POPUP 層元件照 COMPONENTS 順序＝由下到上")


func test_popup_chara_tint_run_is_under_later_runs_and_above_earlier_layers() -> void:
	# 氣球咚醬的換色段：在同層後面的段（扇子、彈出物；這裡用不換色的探針代替扇子那一格）之下，在前面各層的節點之上；z_index 都沒動
	var skin := BalloonCharaSkin.new(_fake_skin()._sizes)
	var v := _view("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n0708,\n#END\n", "oni", skin)
	var probe := PopupProbe.new()
	probe.setup(v._ctx)
	v._components.append(probe)
	v.advance(0.0)
	v.judge.update(1.1)
	v.judge.hit(1.1, Judge.DON)
	v.advance(1.2)
	var runs: Array = v._runs[EnsoView.Layer.POPUP]
	var tinted: Array[Node2D] = []
	for n: Node2D in runs:
		if n.material is ShaderMaterial:
			tinted.append(n)
	assert_eq(tinted.size(), 1, "前提：氣球咚醬那一段掛換色材質")
	if tinted.size() != 1:
		return
	assert_true((v._run_items[tinted[0]] as Array).all(func(it: Dictionary) -> bool: return it.get("fx") == CharaTint.FX), "那一段只有換色的項目")
	assert_eq(runs.find(tinted[0]), 0, "POPUP 層裡氣球咚醬在最前（最底）")
	var later := 0
	for n: Node2D in runs:
		if n != tinted[0]:
			later += 1
			assert_gt(n.get_index(), tinted[0].get_index(), "同層後面的段在咚醬之上")
	assert_eq(later, 1, "前提：後面是一般混色的一段（彈出物與探針併在一起）")
	var rest: Array = v._run_items[runs[1]]
	assert_true(rest.any(func(it: Dictionary) -> bool: return it.get("tex") == FxBalloonPopup.BASE), "那一段有氣球彈出物")
	assert_true(rest.any(func(it: Dictionary) -> bool: return it.get("color") == Color.RED), "也有探針")
	var popup_layer: Node2D = v._layers[EnsoView.Layer.POPUP]
	for l in EnsoView.Layer.POPUP:
		assert_gt(popup_layer.get_index(), (v._layers[l] as Node2D).get_index(), "%s 層在 POPUP 之下" % EnsoView.Layer.keys()[l])
	_assert_runs_unshifted(v)


func test_no_chara_builds_no_tint_material() -> void:
	# 沒有咚醬（皮膚沒有角色 Config）的局：不建換色材質
	var v := _view(_long_chart(), "oni", _fake_skin())
	v.advance(0.5)
	v.advance(1.0)
	assert_true(v._fx_materials.is_empty(), "沒建換色材質")
	for l in EnsoView.Layer.size():
		for n: Node2D in v._runs[l]:
			assert_false(n.material is ShaderMaterial, "%s 沒有段掛 ShaderMaterial" % EnsoView.Layer.keys()[l])


func test_only_chara_items_are_tinted() -> void:
	# 換色只給咚醬（一般、氣球）：其他元件（同層的判定數面板、加分字，POPUP 層的橫幅、扇子、彈出物等）一筆都不帶
	var v := _chara_view()
	for t in [0.0, 0.5, 2.0, 10.0]:
		v.judge.update(t)
		v.advance(t)
		for c in v._components:
			if c is FxChara or c is FxBalloonChara:
				continue
			for it: Dictionary in c.draw_list(v._clock):
				assert_false(it.has("fx"), "%s 不換色" % c.get_script().resource_path.get_file())
	assert_false(_component(v, FxChara).draw_list(v._clock).is_empty(), "前提：咚醬有畫")


func test_unknown_fx_is_reported() -> void:
	var v := _view(SIMPLE, "oni", _fake_skin())
	var odd := OddFx.new()
	odd.setup(v._ctx)
	v._components.append(odd)
	v.advance(0.0)
	v.advance(0.1)
	assert_push_error_count(1, "拼錯的 fx 兩幀只報一次")
	var runs: Array = v._runs[EnsoView.Layer.POPUP]
	assert_eq(runs.size(), 1)
	assert_null((runs[0] as Node2D).material, "照一般混色畫（材質 null）")


func test_fx_with_blend_warns_once_and_draws_with_shader() -> void:
	# "fx" 與 "blend" 並存：照舊畫（shader 那一段、blend 被忽略），但報一次（不是每幀）
	var v := _view(SIMPLE, "oni", _fake_skin())
	var both := FxBlendBoth.new()
	both.setup(v._ctx)
	v._components.append(both)
	v.advance(0.0)
	v.advance(0.1)
	v.advance(0.2)
	assert_push_warning_count(1, "三幀只報一次")
	var runs: Array = v._runs[EnsoView.Layer.POPUP]
	assert_eq(runs.size(), 1)
	assert_true((runs[0] as Node2D).material is ShaderMaterial, "行為不變：套 shader、blend 被忽略")


func test_score_rank_draws_over_chara_under_scoreboard() -> void:
	# 成績段位徽章：畫在咚醬之上、判定數面板之下（花瓣黑框壓在咚醬身上、面板半透明蓋住徽章）、一般混色、不換色
	var sizes := _fake_skin()._sizes.duplicate()
	sizes[SkinLoader.IMG + "ScoreRankSymbol.png"] = Vector2i(1400, 200)
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#END\n", "oni", CharaSkin.new(sizes))
	v.advance(-1.0)  # 第一次 advance 只建快照
	for i in 4:
		v.judge.hit(i * 0.5, Judge.DON)  # 8 顆的第 4 下＝50% → 粋白
	v.advance(1.5)
	v.advance(1.5 + 30.0 / 60.0)
	var runs: Array = v._runs[EnsoView.Layer.CHARA]
	assert_eq(runs.size(), 2, "前提：咚醬一段（換色）、徽章＋判定數面板一段（同為一般混色，併成一段）")
	if runs.size() != 2:
		return
	assert_true((runs[0] as Node2D).material is ShaderMaterial, "最底是咚醬（換色那一段）")
	assert_null((runs[1] as Node2D).material, "徽章那一段一般混色")
	var items: Array = v._run_items[runs[1]]
	assert_gt(items.size(), 1)
	if items.size() < 2:
		return
	assert_eq(items[0]["tex"], SkinLoader.IMG + "ScoreRankSymbol.png", "咚醬之上第一筆是徽章")
	assert_false((items[0] as Dictionary).has("fx"), "徽章不換色")
	var board := _component(v, FxScoreboard).draw_list(v._clock)
	assert_gt(items.find(board[0]), 0, "判定數面板在徽章之上")


func test_end_layer_has_end_show() -> void:
	# END 層（最上面）只有曲終演出。期望是這裡自己寫的字面清單
	var got: Array = []
	for cls: Script in EnsoView.COMPONENTS:
		if (cls.new() as FxComponent).layer() == EnsoView.Layer.END:
			got.append(cls.resource_path.get_file())
	assert_eq(got, ["end_show.gd"], "END 層元件")
	assert_eq(EnsoView.Layer.END, EnsoView.Layer.size() - 1, "END 是最上面一層")


func test_end_flash_draws_with_white_material() -> void:
	# 過關的閃白（τ 1.2 秒）：字那一段掛 FxWhite 的 ShaderMaterial；同層之後的角色一般混色、不套 shader
	var sizes := _fake_skin()._sizes.duplicate()
	sizes[SkinLoader.IMG + "End/Text.png"] = Vector2i(800, 300)
	sizes[SkinLoader.IMG + "End/Chara.png"] = Vector2i(1200, 750)
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n", "oni", FakeSkin.new(sizes))
	v.advance(0.0)
	v.set_end_result(&"clear")
	v.advance(1.5 + 1.2)  # 起點 0＋1.5
	var runs: Array = v._runs[EnsoView.Layer.END]
	var white: Array = runs.filter(func(n: Node2D) -> bool: return n.material is ShaderMaterial and (v._run_items[n] as Array).size() > 0)
	assert_eq(white.size(), 1, "閃白的字一段")
	if white.size() == 1:
		assert_eq((white[0].material as ShaderMaterial).shader, FxWhite.SHADER)
		assert_true((v._run_items[white[0]] as Array).all(func(it: Dictionary) -> bool: return it.get("fx") == FxWhite.FX), "那一段只有閃白的項目")
		var later: Array = runs.filter(func(n: Node2D) -> bool: return n.get_index() > white[0].get_index() and (v._run_items[n] as Array).size() > 0)
		assert_eq(later.size(), 1, "角色在之後一段")
		if later.size() == 1:
			assert_null(later[0].material, "角色一般混色")
	assert_push_error_count(0, "認得閃白的 fx")
	v.set_end_result(&"")
	v.advance(1.5 + 1.3)
	for n: Node2D in v._runs[EnsoView.Layer.END]:
		assert_eq((v._run_items[n] as Array).size(), 0, "結果清掉 → END 層畫空的")


func test_end_warm_draws_white_before_start() -> void:
	# FxWhite 的 shader 在開演前就真的畫一次（手機 Compatibility 第一次畫才編譯）：譜面 < 0 秒 END 層有一段掛 FxWhite；演奏中沒有
	var sizes := _fake_skin()._sizes.duplicate()
	sizes[SkinLoader.IMG + "End/Star.png"] = Vector2i(64, 64)
	var v := _view("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1,\n#END\n", "oni", FakeSkin.new(sizes))
	v.advance(-1.0)
	var runs: Array = v._runs[EnsoView.Layer.END]
	var live: Array = runs.filter(func(n: Node2D) -> bool: return (v._run_items[n] as Array).size() > 0)
	assert_eq(live.size(), 1, "開演前 END 層一段")
	if live.size() == 1:
		assert_true(live[0].material is ShaderMaterial and (live[0].material as ShaderMaterial).shader == FxWhite.SHADER, "掛 FxWhite")
	v.advance(0.5)
	for n: Node2D in v._runs[EnsoView.Layer.END]:
		assert_eq((v._run_items[n] as Array).size(), 0, "演奏中 END 層畫空的")
