extends GutTest

# SelectChara（選曲咚醬與名牌的載入與繪製項）。
# 位置 (-185,436)×1.0＝Config songSelectX／Y／Scale、名牌原點 (51,923)。
# 素材是 Aup2Tree 底下寫的真 PNG：每動作 12 張、第 k 張在 (k, k＋該動作的基準) 有 2×2 不透明塊；隔幀 3 → 留第 0、3、6、9 張。
# 載入分步：setup() 不碰包與貼圖；load_step() ①lite 判斷＋名牌 ②loop ③決定動作 ④開打動作，一次一步。
# Config.json 讀不到（config() 回 {}）＝不畫咚醬、不載動作，名牌照畫（同 FxChara）→ fixture 預設寫一個不相干的鍵，讓 Config「讀得到」。

const CHARA := "Image/99.Common/Chara/01.DonChan"
const NP_BASE := "Image/99.Common/NamePlate/NamePlate_Base.png"
const NP_PLATE := "Image/99.Common/NamePlate/Plates/00/Base.png"
const BASE := {"songselect_loop": 0, "10combomax": 100, "10combo": 200}

var _tree: Aup2Tree


## 假的「有包」：has_group_pack 回真、記下 load_group 要過的組（同 test_fx_chara.gd 的 PackSkin 做法）
class PackedSkin extends FakeSkin:
	var loaded_groups: Array[String] = []

	func _init(sizes: Dictionary, root_dir: String) -> void:
		super(sizes)
		root = root_dir

	func has_group_pack(_group: String) -> bool:
		return true

	func load_group(group: String) -> bool:
		loaded_groups.append(group)
		return true


## 會計數的替身：setup() 期間不可以有任何會掛包或讀貼圖的呼叫
class CountingSkin extends PackedSkin:
	var calls := {"has_group_pack": 0, "load_group": 0, "texture": 0, "motion": 0}
	var no_pack: Array[String] = []   # 這些組 has_group_pack 回 false

	func has_group_pack(group: String) -> bool:
		calls["has_group_pack"] += 1
		return group not in no_pack

	func load_group(group: String) -> bool:
		calls["load_group"] += 1
		return super(group)

	func texture(rel: String) -> Texture2D:
		calls["texture"] += 1
		return super(rel)

	func cached_motion(rel_dir: String, every: int) -> CharaMotion:
		calls["motion"] += 1
		return super(rel_dir, every)

	func total() -> int:
		var n := 0
		for k: String in calls:
			n += int(calls[k])
		return n


## 背景預檢的替身工作：等閘門 → delay_msec(delay) → done += 1；簽名同 SkinLoader.check_pack
class GateJob extends RefCounted:
	var gate := Semaphore.new()
	var mutex := Mutex.new()
	var done := 0
	var delay := 0

	func check(_file: String, _root: String, _bytes: int, _sources: PackedStringArray, _sizes: PackedInt64Array) -> Dictionary:
		gate.wait()
		if delay > 0:
			OS.delay_msec(delay)
		mutex.lock()
		done += 1
		mutex.unlock()
		return {"index": [], "why": ""}

	func n_done() -> int:
		mutex.lock()
		var n := done
		mutex.unlock()
		return n


## 預檢的替身皮膚：preflight() 回真的 SkinLoader.Preflight（工作跑 GateJob.check；packs 空＝收的時候不寫回任何包），
## preflight_collect／preflight_wait 用 SkinLoader 自己的。記下被要求的組；名牌在 "enso/core"
class PreflightSkin extends CountingSkin:
	var gated := GateJob.new()
	var asked_groups: Array[String] = []
	var jobs: Array[SkinLoader.Preflight] = []

	func group_of(rel: String) -> String:
		return "enso/core" if rel == FxTaikoPanel.NP_PLATE else ""

	func preflight(groups: PackedStringArray, _check: Callable = SkinLoader.check_pack) -> SkinLoader.Preflight:
		asked_groups.append_array(Array(groups))
		var job := SkinLoader.Preflight.new()
		job.check = gated.check
		job.args = [["", "", 0, PackedStringArray(), PackedInt64Array()]]
		job.id = WorkerThreadPool.add_task(job.run, false, "test preflight")
		jobs.append(job)
		return job

	## 放行全部、每件工作 wait 掉（紅的測試也不可以留下卡住或沒人 wait 的工作）
	func release_jobs() -> void:
		for i in 8:
			gated.gate.post()
		for job in jobs:
			SkinLoader.preflight_wait(job)


var _pf: Array[PreflightSkin] = []


func before_each() -> void:
	_tree = Aup2Tree.new()


func after_each() -> void:
	for skin in _pf:
		skin.release_jobs()
	_pf.clear()
	_tree.remove()


const CONF := {"songSelectLoopTime": 1000}   # 讀得到、但沒有位置鍵


func _build(motions: Array = BASE.keys(), config: Variant = CONF) -> void:
	_tree.sizes[NP_BASE] = Vector2i(338, 560)
	_tree.sizes[NP_PLATE] = Vector2i(338, 41)
	for m: String in motions:
		var dir := _tree.root.path_join(CHARA).path_join(m)
		DirAccess.make_dir_recursive_absolute(dir)
		for k in 12:
			var img := Image.create_empty(16, 400, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(k, k + int(BASE[m]), 2, 2), Color.WHITE)
			img.save_png(dir.path_join("%d.png" % k))
	if config != null:
		_tree.config(CHARA, config)


func _chara(motions: Array = BASE.keys(), config: Variant = CONF, tint := CharaTint.FX) -> SelectChara:
	_build(motions, config)
	var c := SelectChara.new()
	c.lite_png = false
	c.setup(_tree.skin(), tint)
	return c


func _motion(c: SelectChara, m: String) -> CharaMotion:
	return CharaMotion.load(c._skin, CHARA.path_join(m), 3)


## 走 n 步（①名牌 ②loop ③決定 ④開打）
func _steps(c: SelectChara, n: int) -> void:
	for i in n:
		c.load_step()


func test_plate_after_the_first_step() -> void:
	var c := _chara()
	assert_eq(c.plate_items(), [] as Array[Dictionary], "setup 之後還沒有名牌（setup 不讀貼圖）")
	assert_false(c.load_step())
	assert_eq(c.chara_items(0.0).size(), 0, "第一步只有名牌")
	var plate := c.plate_items()
	assert_gt(plate.size(), 0)
	var want := FxTaikoPanel.nameplate_items(true, Vector2(338, 41), SelectChara.NAME_PLATE_AT, FxTaikoPanel.nameplate_texts(SelectChara.NAME_PLATE_AT, FxTaikoPanel.load_player()))
	assert_eq(plate.size(), want.size())
	assert_eq((plate[0]["dst"] as Rect2).position, Vector2(51, 923))
	assert_eq((plate[0]["dst"] as Rect2).position, (want[0]["dst"] as Rect2).position)
	# 預設玩家沒有稱號：白底、1P 圈、置中的名字三項，沒有金條
	assert_eq(plate.size(), 3)
	assert_eq(plate[2]["text"], "Player")
	assert_eq(plate[2]["pos"], SelectChara.NAME_PLATE_AT + FxTaikoPanel.NAME_ONLY_AT - Vector2(FxTaikoPanel.TEXT_BOX * 0.5, 0))
	for it in plate:
		assert_ne(it.get("tex", ""), FxTaikoPanel.NP_PLATE)


func test_plate_with_title_keeps_gold_bar_and_two_rows() -> void:
	# 有稱號時的輸出維持改版前的樣子（數字寫死）：原點 (51,923)
	var c := _chara()
	c._plate_texts = FxTaikoPanel.nameplate_texts(SelectChara.NAME_PLATE_AT, {"name": "Aki", "title": "Tester"})
	c.load_step()
	var plate := c.plate_items()
	assert_eq(plate.size(), 5, "白底、金條、1P 圈、名字、稱號")
	assert_eq(plate[0]["dst"], Rect2(51, 923, 338, 82), "白底")
	assert_eq(plate[1]["tex"], NP_PLATE)
	assert_eq(plate[1]["dst"], Rect2(51, 923, 338, 41), "金條")
	assert_eq(plate[2]["dst"], Rect2(51, 923, 82, 82), "1P 圈不另外位移")
	assert_eq([plate[3]["text"], plate[3]["pos"]], ["Aki", Vector2(93.5, 953)])
	assert_eq([plate[4]["text"], plate[4]["pos"]], ["Tester", Vector2(92, 985)])
	assert_eq([plate[3]["size"], plate[3]["color"]], [24, Color.BLACK])
	assert_eq([plate[4]["size"], plate[4]["color"], int(plate[4]["outline"])], [24, Color.WHITE, 12])


func test_load_step_four_steps_then_one_item() -> void:
	var c := _chara()
	assert_false(c.loaded())
	assert_false(c.load_step(), "①名牌")
	assert_false(c.load_step(), "②loop")
	var items := c.chara_items(0.0)
	assert_eq(items.size(), 1)
	var m := _motion(c, "songselect_loop")
	assert_eq(items[0]["dst"].position, Vector2(-185, 436) + m.offset_at(0))
	assert_eq(items[0]["fx"], CharaTint.FX)
	assert_eq(items[0]["tex"], m.texture_at(0))
	assert_false(c.load_step(), "③決定動作")
	assert_true(c.load_step(), "④開打動作")
	assert_true(c.loaded())
	assert_true(c.load_step(), "走完後再呼叫仍回 true")


func test_loop_frame_uses_raw_index_through_every() -> void:
	var c := _chara()
	_steps(c, 2)
	var m := _motion(c, "songselect_loop")
	# 1 秒 12 格：0.5 秒＝原始第 6 格＝留下的第 2 張；0.45 秒＝原始第 5 格，取第 3 格的那張（k − k % 3）
	assert_eq(c.chara_items(0.5)[0]["tex"], m.texture_at(6))
	assert_eq(c.chara_items(0.45)[0]["tex"], m.texture_at(3))
	assert_ne(m.texture_at(6), m.texture_at(3))


func test_decide_plays_10combomax_then_back_to_loop() -> void:
	var c := _chara()
	_steps(c, 3)
	c.state.decide(1.0)
	assert_eq(c.chara_items(1.5)[0]["tex"], _motion(c, "10combomax").texture_at(6))
	assert_eq(c.chara_items(2.0)[0]["tex"], _motion(c, "songselect_loop").texture_at(0))


func test_pose_key_changes_only_with_the_picture() -> void:
	var c := _chara()
	_steps(c, 3)
	var k0 := c.pose_key(0.0)
	assert_eq(c.pose_key(0.2), k0, "原始第 0–2 格是同一張")
	assert_ne(c.pose_key(0.25), k0, "原始第 3 格換圖")
	c.state.decide(5.0)
	assert_ne(c.pose_key(5.0), k0, "決定動作的第 0 張與 loop 的第 0 張不同 key")


func test_set_tint() -> void:
	var c := _chara()
	_steps(c, 2)
	c.set_tint("")
	assert_eq(c.chara_items(0.0)[0]["fx"], "")


func test_config_position_and_scale() -> void:
	var c := _chara(BASE.keys(), {"songSelectX": [10], "songSelectY": [20], "songSelectScale": 0.5})
	_steps(c, 2)
	var m := _motion(c, "songselect_loop")
	var t := m.texture_at(0)
	var dst: Rect2 = c.chara_items(0.0)[0]["dst"]
	assert_eq(dst.position, Vector2(10, 20) + m.offset_at(0) * 0.5)
	assert_eq(dst.size, Vector2(t.get_size()) * 0.5)


func test_missing_loop_dir_no_chara_plate_stays_no_error() -> void:
	var c := _chara(["10combomax"])
	assert_false(c.load_step())
	assert_false(c.load_step())
	assert_false(c.load_step())
	assert_true(c.load_step())
	assert_eq(c.chara_items(0.0).size(), 0)
	c.state.decide(0.0)
	assert_eq(c.chara_items(0.5).size(), 1, "決定動作自己還在（缺的只是 loop）")
	assert_eq(c.chara_items(1.5).size(), 0, "決定播完回 loop，沒有就不畫")
	assert_gt(c.plate_items().size(), 0)
	assert_engine_error_count(0)


func test_missing_decide_motion_keeps_loop() -> void:
	var c := _chara(["songselect_loop"])
	_steps(c, 3)
	c.state.decide(1.0)
	assert_eq(c.chara_items(1.5)[0]["tex"], _motion(c, "songselect_loop").texture_at(6), "決定的時段 loop 沒停；沒有 10combomax 就照走（loop 不重起算）")
	assert_engine_error_count(0)


func test_config_without_position_keys_uses_defaults() -> void:
	var c := _chara(BASE.keys(), {"unrelated": 1})
	_steps(c, 2)
	assert_eq(c.chara_items(0.0)[0]["dst"].position, Vector2(-185, 436) + _motion(c, "songselect_loop").offset_at(0))


func test_lite_png_single_static_picture() -> void:
	_build([])
	var rel := CHARA + "/songselect_loop/0.png"
	_tree.png(rel, 820, 599)
	var c := SelectChara.new()
	c.lite_png = true
	c.setup(_tree.skin(), CharaTint.FX)
	assert_false(c.load_step(), "①名牌")
	assert_true(c.load_step(), "②那一張圖；③④跳過")
	assert_true(c.loaded())
	assert_eq(c.frames(), 1)
	var a := c.chara_items(0.0)
	assert_eq(a.size(), 1)
	assert_eq(a[0]["dst"], Rect2(Vector2(-185, 436), Vector2(820, 599)))
	c.state.decide(1.0)
	var b := c.chara_items(1.5)
	assert_eq(b[0]["tex"], a[0]["tex"])
	assert_eq(c.chara_items(7.3)[0]["tex"], a[0]["tex"])
	assert_eq(c.pose_key(0.0), c.pose_key(1.5))
	assert_gt(c.plate_items().size(), 0)


func test_lite_pose_key_tracks_what_is_drawn() -> void:
	_build([])
	_tree.png(CHARA + "/songselect_loop/0.png", 820, 599)
	var c := SelectChara.new()
	c.lite_png = true
	c.setup(_tree.skin(), CharaTint.FX)
	assert_eq(c.chara_items(0.0).size(), 0)
	assert_eq(c.pose_key(0.0), "", "圖還沒載到：沒東西可畫")
	_steps(c, 2)
	var loaded_key := c.pose_key(0.0)
	assert_ne(loaded_key, "", "載到之後要換 key，呼叫端才會重畫")
	c.set_tint("")
	assert_ne(c.pose_key(0.0), loaded_key, "換色畫面會變")


func test_pose_key_includes_tint() -> void:
	var c := _chara()
	_steps(c, 2)
	var k := c.pose_key(0.0)
	c.set_tint("")
	assert_ne(c.pose_key(0.0), k)
	c.set_tint(CharaTint.FX)
	assert_eq(c.pose_key(0.0), k)


func test_pose_key_empty_when_nothing_to_draw() -> void:
	var c := _chara(["10combomax"])
	_steps(c, 2)
	assert_eq(c.chara_items(0.0).size(), 0)
	assert_eq(c.pose_key(0.0), "")


func test_scale_bad_values_fall_back_to_default() -> void:
	for bad: Variant in ["0.5", null, 0, -1.0]:
		var c := _chara(BASE.keys(), {"songSelectScale": bad})
		_steps(c, 2)
		var m := _motion(c, "songselect_loop")
		var dst: Rect2 = c.chara_items(0.0)[0]["dst"]
		assert_eq(dst.size, Vector2(m.texture_at(0).get_size()), "scale %s 退回 1.0" % str(bad))
		_tree.remove()
		_tree = Aup2Tree.new()


func test_position_bad_values_fall_back_to_default() -> void:
	for bad: Variant in ["10", [], ["x"], null]:
		var c := _chara(BASE.keys(), {"songSelectX": bad, "songSelectY": bad})
		_steps(c, 2)
		var m := _motion(c, "songselect_loop")
		assert_eq(c.chara_items(0.0)[0]["dst"].position, Vector2(-185, 436) + m.offset_at(0), "座標 %s 退回預設" % str(bad))
		_tree.remove()
		_tree = Aup2Tree.new()


func test_lite_png_with_pack_is_not_lite() -> void:
	_build()
	var skin := PackedSkin.new(_tree.sizes, _tree.root)
	var c := SelectChara.new()
	c.lite_png = true
	c.setup(skin, CharaTint.FX)
	assert_false(c.load_step(), "完整載入要四步")
	assert_false(c.load_step())
	assert_false(c.load_step())
	assert_true(c.load_step())
	assert_eq(skin.loaded_groups, [SelectChara.GROUP] as Array[String])
	assert_gt(c.frames(), 1)
	assert_eq(c.chara_items(0.0)[0]["tex"], CharaMotion.load(skin, CHARA.path_join("songselect_loop"), 3).texture_at(0))


# ---- 載入分步 ----

func _counting(motions: Array = BASE.keys(), config: Variant = CONF, lite := false) -> Array:
	_build(motions, config)
	var skin := CountingSkin.new(_tree.sizes, _tree.root)
	var c := SelectChara.new()
	c.lite_png = lite
	c.setup(skin, CharaTint.FX)
	return [c, skin]


func test_setup_touches_no_pack_texture_or_motion() -> void:
	for lite: bool in [false, true]:
		var r := _counting(BASE.keys(), CONF, lite)
		var c: SelectChara = r[0]
		var skin: CountingSkin = r[1]
		assert_eq(skin.calls, {"has_group_pack": 0, "load_group": 0, "texture": 0, "motion": 0}, "lite=%s：setup 期間 0 次" % lite)
		# 還沒到的步：各查詢回空
		assert_false(c.loaded())
		assert_eq([c.frames(), c.pose_key(0.0), c.chara_items(0.0).size(), c.plate_items().size()], [0, "", 0, 0])
		assert_false(c.load_step())
		assert_gt(skin.calls["texture"], 0, "①讀名牌貼圖")
		assert_eq(skin.calls["motion"], 0, "①不載動作")
		assert_gt(c.plate_items().size(), 0)
		assert_eq([c.frames(), c.pose_key(0.0)], [0, ""], "①之後咚醬仍沒有")
		_tree.remove()
		_tree = Aup2Tree.new()


func test_steps_one_per_call_and_their_timing() -> void:
	var r := _counting()
	var c: SelectChara = r[0]
	var skin: CountingSkin = r[1]
	c.load_step()
	var after1 := skin.total()
	c.load_step()
	assert_eq(c.frames(), 4, "②只有 loop")
	assert_string_starts_with(c.pose_key(0.0), "songselect_loop:")
	assert_eq(skin.loaded_groups, [SelectChara.GROUP] as Array[String])
	assert_gt(skin.total(), after1)
	assert_false(c.load_step())
	assert_eq(c.frames(), 8, "③決定動作")
	assert_true(c.load_step())
	assert_eq(c.frames(), 12, "④開打動作")
	var ms := c.step_ms()
	assert_eq(ms.size(), 4)
	for v: Variant in ms:
		assert_eq(typeof(v), TYPE_INT)
	assert_false(c.decide_pack(), "替身沒有真的包：決定動作讀 PNG")


func test_lite_png_without_core_pack_skips_decide() -> void:
	var r := _counting(BASE.keys(), CONF, true)
	var c: SelectChara = r[0]
	var skin: CountingSkin = r[1]
	skin.no_pack = [FxChara.CORE_GROUP]   # 有 select 包、core 包不可用
	assert_false(c.load_step())
	assert_false(c.load_step())
	assert_true(c.load_step(), "③④跳過也算走完")
	assert_true(c.loaded())
	assert_eq(c.frames(), 4, "只有 loop 的張數")
	assert_null(skin.cached_motion(CHARA.path_join("10combomax"), 3), "決定動作沒載")
	assert_null(skin.cached_motion(CHARA.path_join("10combo"), 3), "開打動作沒載")
	c.state.decide(1.3)
	assert_string_starts_with(c.pose_key(1.8), "songselect_loop:", "決定時照走 loop")
	assert_false(c.decide_pack())


func test_desktop_without_core_pack_still_loads_decide() -> void:
	var r := _counting(BASE.keys(), CONF, false)
	var c: SelectChara = r[0]
	var skin: CountingSkin = r[1]
	skin.no_pack = [FxChara.CORE_GROUP, SelectChara.GROUP]
	_steps(c, 4)
	assert_true(c.loaded())
	assert_eq(c.frames(), 12, "桌面（lite_png=false）照舊讀 PNG（決定＋開打）")


func test_unreadable_config_draws_plate_only() -> void:
	var r := _counting(BASE.keys(), null)
	var c: SelectChara = r[0]
	var skin: CountingSkin = r[1]
	assert_true(c.load_step(), "只有①：名牌")
	assert_true(c.loaded())
	_steps(c, 3)   # 就算多叫幾次也不載
	assert_gt(c.plate_items().size(), 0, "名牌照畫")
	assert_eq(c.frames(), 0, "不載動作")
	assert_eq(c.chara_items(0.0).size(), 0, "不畫咚醬")
	assert_eq(c.pose_key(0.0), "")
	assert_eq([skin.calls["motion"], skin.calls["load_group"], skin.calls["has_group_pack"]], [0, 0, 0], "不碰咚醬的包")
	assert_eq([c.step_ms()[1], c.step_ms()[2], c.step_ms()[3]], [0, 0, 0], "②③④跳過印 0")



# ---- 背景預檢：setup() 開預檢、load_step() 等收完才走第①步 ----

func _pf_chara() -> Array:
	_build()
	var skin := PreflightSkin.new(_tree.sizes, _tree.root)
	_pf.append(skin)
	var c := SelectChara.new()
	c.lite_png = false
	c.setup(skin, CharaTint.FX)
	return [c, skin]


func _wait_job(skin: PreflightSkin) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while not WorkerThreadPool.is_task_completed(skin.jobs[-1].id) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	assert_true(WorkerThreadPool.is_task_completed(skin.jobs[-1].id), "前提：工作做完了")


func test_setup_starts_preflight_for_chara_and_plate_groups() -> void:
	var r := _pf_chara()
	var skin: PreflightSkin = r[1]
	assert_eq(SelectChara.PREFLIGHT_GROUPS, [SelectChara.GROUP, FxChara.CORE_GROUP, "result"] as Array[String])
	var want: Array[String] = SelectChara.PREFLIGHT_GROUPS.duplicate()
	want.append(skin.group_of(FxTaikoPanel.NP_PLATE))
	assert_eq(skin.asked_groups, want, "咚醬兩組＋result（王冠）＋名牌所在的組")
	assert_eq(skin.jobs.size(), 1, "一件工作")
	assert_eq(skin.total(), 0, "setup 本身不 has_group_pack／load_group／texture")


func test_load_step_waits_for_preflight() -> void:
	var r := _pf_chara()
	var c: SelectChara = r[0]
	var skin: PreflightSkin = r[1]
	for i in 3:
		assert_false(c.load_step(), "預檢還在跑：不前進")
	assert_false(c.plate_ready())
	assert_eq(c.step_ms(), [0, 0, 0, 0] as Array[int], "不記任何一步的毫秒")
	assert_eq(skin.total(), 0, "沒碰包與貼圖")
	skin.gated.gate.post()
	_wait_job(skin)
	assert_false(c.load_step(), "收完 → 這一次就走①")
	assert_true(c.plate_ready())
	assert_gt(c.plate_items().size(), 0)
	_steps(c, 3)
	assert_true(c.loaded())


func test_preflight_ms_reports_worker_time() -> void:
	var r := _pf_chara()
	var c: SelectChara = r[0]
	var skin: PreflightSkin = r[1]
	skin.gated.delay = 30
	assert_eq(c.preflight_ms(), 0, "還沒收")
	skin.gated.gate.post()
	_wait_job(skin)
	c.load_step()
	assert_gte(c.preflight_ms(), 30)
	var plain := _chara()
	_steps(plain, 3)
	assert_eq(plain.preflight_ms(), 0, "沒有預檢＝0")


func test_wait_preflight_and_setup_again_wait_the_running_job() -> void:
	var r := _pf_chara()
	var c: SelectChara = r[0]
	var skin: PreflightSkin = r[1]
	skin.gated.delay = 80
	skin.gated.gate.post()
	c.setup(skin, CharaTint.FX)   # 再呼叫 setup：先等舊的
	assert_eq(skin.gated.n_done(), 1, "重 setup 等舊的工作做完")
	assert_eq(skin.jobs.size(), 2, "開了新的一件")
	skin.gated.gate.post()
	c.wait_preflight()
	assert_eq(skin.gated.n_done(), 2, "wait_preflight 等它做完")
	c.wait_preflight()   # 再等一次：什麼都不做
	assert_engine_error_count(0)


# ---- 開打動作 ----

func test_load_step_has_four_steps() -> void:
	var r := _counting()
	var c: SelectChara = r[0]
	for i in 3:
		assert_false(c.load_step(), "第 %d 步還沒走完" % (i + 1))
	assert_true(c.load_step(), "第 4 步走完")
	assert_true(c.loaded())
	assert_eq(c.step_ms().size(), 4)
	assert_eq(c.frames(), 12, "loop＋決定＋開打")
	# 手機 core 包不可用：③④都跳過（③那一次就走完）
	_tree.remove()
	_tree = Aup2Tree.new()
	var r2 := _counting(BASE.keys(), CONF, true)
	var c2: SelectChara = r2[0]
	var skin2: CountingSkin = r2[1]
	skin2.no_pack = [FxChara.CORE_GROUP]
	assert_false(c2.load_step())
	assert_false(c2.load_step())
	assert_true(c2.load_step(), "③④跳過")
	assert_eq(c2.step_ms().size(), 4)
	assert_eq(c2.step_ms()[3], 0)


func test_start_plays_10combo_and_holds() -> void:
	var c := _chara()
	_steps(c, 4)
	c.start(5.0, 0.3333)
	var m := CharaMotion.load(c._skin, CHARA.path_join("10combo"), 3)
	assert_eq(c.chara_items(5.0)[0]["tex"], m.texture_at(0))
	assert_string_starts_with(c.pose_key(5.0), "10combo:")
	assert_eq(c.chara_items(9.0)[0]["tex"], m.texture_at(11), "替身只有 12 格：停在最後一格（START_LAST 夾到 count−1）")
