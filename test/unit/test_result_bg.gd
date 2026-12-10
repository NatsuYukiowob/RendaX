extends GutTest

# ResultBg：成績畫面的背景疊、星效、花環。期望值自己抄（不 import 被測檔的常數）：
#   溶接 α 表；過關疊各層原點：山 163、其餘 209；clearBgInEndFrame 預設 90／0／39／0；
#   星效第 0 格：徽章 f 118、王冠 f 135；花環第 0 格 f 210、場景左上角 (0, 615.5)、不裁切。
# 皮膚是磁碟上的小樹（test/helpers/aup2_tree.gd）：每層一個物件，X 隨格數線性走（第 k 格 X＝k），從 dst 讀回取的是第幾格。
#   場景 1920×1080 的 aup2：圖 dst 左上 x＝X＋960−w/2。

const R := "Image/05.Result/"
var _tree: Aup2Tree


func before_each() -> void:
	_tree = Aup2Tree.new()
	var t := _tree
	t.png(R + "Panel.png", 8, 8)
	t.png(R + "Background.png", 8, 16)
	t.png(R + "Background_Clear.png", 8, 8)
	# 未過關疊：山（靜止 81 格）、雲（651 格）
	t.scene(R + "Background/0/Normal_1P", 1920, 1080, [Aup2Tree.obj("Mountain.png", 40, 20, [0, 80])])
	t.scene(R + "Background/1/Normal_1P", 1920, 1080, [Aup2Tree.obj("Cloud_0.png", 40, 20, [0, 650], "0.00,650.00,直線移動,0")])
	# 過關疊：第 k 格 X＝k
	t.scene(R + "Background/0/Clear_1P", 1920, 1080, [Aup2Tree.obj("Mountain.png", 40, 20, [0, 389], "0.00,389.00,直線移動,0")])
	t.scene(R + "Background/1/Clear", 1920, 1080, [Aup2Tree.obj("Cloud_0.png", 40, 20, [0, 650], "0.00,650.00,直線移動,0")])
	t.scene(R + "Background/2/Clear_1P", 1920, 1080, [Aup2Tree.obj("0.png", 40, 20, [0, 354], "0.00,354.00,直線移動,0")])
	t.scene(R + "Background/3/Clear", 1920, 1080, [Aup2Tree.obj("BackEffect.png", 40, 20, [0, 54], "0.00,54.00,直線移動,0")])
	# 星效：ScoreRank 117 格（0..116）、Crown 130 格（物件 32..129，前 32 格空）
	t.scene(R + "StarEffect/ScoreRank", 1920, 1080, [Aup2Tree.obj("Star.png", 40, 20, [0, 116], "0.00,116.00,直線移動,0")])
	t.scene(R + "StarEffect/Crown", 1920, 1080, [Aup2Tree.obj("Star.png", 40, 20, [32, 129], "32.00,129.00,直線移動,0")])
	# 花環：600×400 場景、422 格；圖比場景大、伸出場景外（不裁切才看得到原尺寸）
	t.scene(R + "Player_Bloom", 600, 400, [Aup2Tree.obj("Flower.png", 64, 64, [0, 421], "0.00,421.00,直線移動,0", "200.00")],
			"BloomAnime.aup2")


func after_each() -> void:
	_tree.remove()


## kind＝公開成績夾具（fail／clear…）。rank 給了就是合成輸入（以該局真實成績為底只改 rank），不是遊玩紀錄
func _bg(kind: String, rank := -1) -> ResultBg:
	var d := ResultFixtures.data(kind) if rank < 0 else ResultFixtures.synth(kind, {"rank": rank})
	var bg := ResultBg.new()
	bg.setup(d, _tree.skin())
	return bg


func _with(items: Array[Dictionary], part: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("tex") and str(it["tex"]).contains(part):
			out.append(it)
	return out


## 1920×1080 場景、40 寬的圖：dst 左上 x → 第幾格（X＝格數）
func _frame_of(it: Dictionary) -> int:
	return roundi((it["dst"] as Rect2).position.x - 940.0)


# ---- 純函式 ----

func test_dissolve_alpha_table() -> void:
	var want := {208: 0.0, 209: 0.0, 211: 0.244, 214: 0.659, 218: 0.972, 219: 1.0, 500: 1.0}
	for f: int in want:
		assert_almost_eq(ResultBg.dissolve_alpha(f), want[f], 1e-4, "f=%d" % f)


func test_dissolve_alpha_interpolates_between_table_frames() -> void:
	# 表內幀之間線性內插（自己從表值算）：209.5＝(0+0.056)/2、210.5＝(0.056+0.244)/2、218.5＝(0.972+1.0)/2（最後一格內插到 1.0）
	var want := {209.5: 0.028, 210.25: 0.056 + (0.244 - 0.056) * 0.25, 210.5: 0.150, 218.5: 0.986}
	for f: float in want:
		assert_almost_eq(ResultBg.dissolve_alpha(f), want[f], 1e-4, "f=%.2f" % f)


func test_layer_frame_origins() -> void:
	assert_almost_eq(ResultBg.layer_frame(0, 300.0), 137.0, 1e-6, "山＝f−163")
	for k in [1, 2, 3]:
		assert_almost_eq(ResultBg.layer_frame(k, 300.0), 91.0, 1e-6, "k=%d＝f−209" % k)


func test_in_end_default() -> void:
	assert_eq([ResultBg.in_end_default(0), ResultBg.in_end_default(1), ResultBg.in_end_default(2), ResultBg.in_end_default(3)],
			[90, 0, 39, 0])


# ---- 背景疊 ----

func test_fail_never_draws_clear_stack_or_bloom() -> void:
	var bg := _bg("fail")
	var items := bg.draw_list(300)
	assert_eq(_with(items, "Clear").size(), 0, "失敗沒有過關疊")
	assert_gt(_with(items, "Normal_1P").size(), 0, "對照：未過關疊有畫")
	assert_eq(_with(items, "Background.png").size(), 1)
	assert_eq(bg.bloom_list(300).size(), 0, "失敗沒有花環")


func test_clear_after_dissolve_drops_normal_stack() -> void:
	var items := _bg("clear").draw_list(300)
	assert_eq(_with(items, "Normal_1P").size(), 0, "溶接完不畫未過關疊")
	assert_eq(_with(items, "Background.png").size(), 0)
	assert_gt(_with(items, "Clear").size(), 0, "對照：過關疊有畫")


func test_clear_before_dissolve_is_normal_only() -> void:
	var items := _bg("clear").draw_list(208)
	assert_eq(_with(items, "Clear").size(), 0, "f < 209 不畫過關疊")
	assert_gt(_with(items, "Normal_1P").size(), 0)


func test_dissolve_midway_draws_both_and_fades_clear() -> void:
	var items := _bg("clear").draw_list(214)
	assert_gt(_with(items, "Normal_1P").size(), 0, "溶接中未過關疊還在")
	var clear := _with(items, "Clear")
	assert_eq(clear.size(), 5, "Background_Clear＋四層")
	for it in clear:
		assert_true((it["mod"] as Color).a <= 0.659 + 1e-3, "%s α %.3f" % [it["tex"], (it["mod"] as Color).a])
		assert_true((it["mod"] as Color).a >= 0.659 - 1e-3, "整疊同一個 α")
	# 層序：未過關疊在下，過關疊由 Background_Clear、山、雲、煙火、星光往上
	var order := items.map(func(it: Dictionary) -> String: return str(it["tex"]).trim_prefix(R))
	assert_eq(order, ["Background.png", "Background/0/Normal_1P/Mountain.png", "Background/1/Normal_1P/Cloud_0.png",
			"Background_Clear.png", "Background/0/Clear_1P/Mountain.png", "Background/1/Clear/Cloud_0.png",
			"Background/2/Clear_1P/0.png", "Background/3/Clear/BackEffect.png"])


func test_clear_layers_use_own_origin_and_in_end() -> void:
	var bg := _bg("clear")
	var at := func(f: float, part: String) -> int: return _frame_of(_with(bg.draw_list(f), part)[0])
	assert_eq(at.call(300.0, "0/Clear_1P"), 137, "山：f−163")
	assert_eq(at.call(300.0, "1/Clear"), 91, "雲：f−209")
	assert_eq(at.call(300.0, "2/Clear_1P"), 91, "煙火：f−209")
	assert_eq(at.call(300.0, "3/Clear"), 91 % 55, "星光：f−209 對 55 循環")
	# in_end：山 90（[90,390) 循環）、煙火 39（[39,355) 循環）
	assert_eq(at.call(163.0 + 400.0, "0/Clear_1P"), 90 + (400 - 90) % 300, "山播完 390 格接第 90 格")
	assert_eq(at.call(209.0 + 360.0, "2/Clear_1P"), 39 + (360 - 39) % 316, "煙火播完 355 格接第 39 格")
	assert_eq(at.call(209.0 + 700.0, "1/Clear"), 700 % 651, "雲整段循環")


func test_clear_in_end_falls_back_to_default_without_config() -> void:
	# fixture 沒寫 Config.json → 用預設 90／0／39／0
	var bg := _bg("clear")
	var item := _with(bg.draw_list(163.0 + 395.0), "0/Clear_1P")[0]
	assert_eq(_frame_of(item), 95, "395 → 90 + (395−90)%300")


func test_clear_in_end_reads_config() -> void:
	_tree.config(R + "Background/0", {"clearBgInEndFrame": 10, "stopAfterClearAnime": false})
	var bg := _bg("clear")
	var item := _with(bg.draw_list(163.0 + 395.0), "0/Clear_1P")[0]
	assert_eq(_frame_of(item), 10 + (395 - 10) % 380, "Config 的 10 蓋過預設")


func test_normal_stack_loops_on_floor_f() -> void:
	var bg := _bg("fail")
	assert_eq(_frame_of(_with(bg.draw_list(100.7), "1/Normal_1P")[0]), 100, "格＝floor(f)")
	assert_eq(_frame_of(_with(bg.draw_list(651.0 + 5.0), "1/Normal_1P")[0]), 5, "雲 651 格循環")
	assert_eq(_frame_of(_with(bg.draw_list(-10.0), "1/Normal_1P")[0]), 641, "前 18 幀（負的 f）照樣循環")


func test_draw_list_is_pure() -> void:
	var bg := _bg("clear")
	var a := bg.draw_list(214.5)
	bg.draw_list(300)
	assert_eq(bg.draw_list(214.5), a)


# ---- 星效 ----

func test_star_list_origins_and_once() -> void:
	var bg := _bg("clear")
	assert_eq(bg.star_list(117).size(), 0, "f 117：兩個都還沒開始")
	var at118 := _with(bg.star_list(118), "ScoreRank")
	assert_eq(at118.size(), 1)
	assert_eq(_frame_of(at118[0]), 0, "徽章星效第 0 格＝f 118")
	assert_eq(_frame_of(_with(bg.star_list(167), "Crown")[0]), 32, "王冠星效第 32 格＝f 167（第 0 格＝135）")
	assert_eq(_with(bg.star_list(118 + 117), "ScoreRank").size(), 0, "只播一次：118+117 起沒有")
	assert_eq(_with(bg.star_list(118 + 116), "ScoreRank").size(), 1)
	assert_eq(_with(bg.star_list(135 + 130), "Crown").size(), 0)
	# 層序：徽章的在下、王冠的在上
	var both := bg.star_list(170)
	assert_eq(both.size(), 2)
	assert_string_contains(str(both[0]["tex"]), "ScoreRank")
	assert_string_contains(str(both[1]["tex"]), "Crown")


func test_star_list_needs_rank_and_crown() -> void:
	assert_eq(_with(_bg("clear", 0).star_list(170), "ScoreRank").size(), 0, "rank 0 沒有徽章的星")
	assert_eq(_with(_bg("clear", 0).star_list(170), "Crown").size(), 1, "對照：王冠的星還在")
	var fail := _bg("fail")
	assert_eq(_with(fail.star_list(170), "Crown").size(), 0, "沒有王冠沒有王冠的星")
	assert_eq(_with(fail.star_list(170), "ScoreRank").size(), 1, "對照：失敗有段位就有徽章的星")


# ---- 花環 ----

func test_bloom_origin_position_and_loop() -> void:
	var bg := _bg("clear")
	assert_eq(bg.bloom_list(209.9).size(), 0, "f < 210 不畫")
	var it: Dictionary = bg.bloom_list(210)[0]
	# 600×400 場景：dst 左上＝(0,615.5)＋(X＋300−32, Y＋200−32)，第 0 格 X＝0、Y＝200
	assert_eq((it["dst"] as Rect2).position, Vector2(268, 983.5), "場景左上角在 (0, 615.5)")
	assert_eq((it["dst"] as Rect2).size, Vector2(64, 64), "不裁切：伸出場景下緣的部分照畫")
	assert_eq((it["dst"] as Rect2).position.x, (bg.bloom_list(210 + 422)[0]["dst"] as Rect2).position.x, "422 格循環")
	assert_eq((bg.bloom_list(215)[0]["dst"] as Rect2).position.x, 273.0, "第 5 格")


func test_textures_cover_stacks() -> void:
	var tex := _bg("clear").textures()
	for p in [R + "Background.png", R + "Background_Clear.png", R + "Background/3/Clear/BackEffect.png",
			R + "StarEffect/Crown/Star.png", R + "Player_Bloom/Flower.png"]:
		assert_true(tex.has(p), p)
	assert_false(_bg("fail").textures().has(R + "Background_Clear.png"), "失敗不預熱過關疊")


func test_missing_skin_does_not_crash() -> void:
	var bg := ResultBg.new()
	bg.setup(ResultData.from_dict({"crown": "clear", "rank": 5}), null)
	assert_eq(bg.draw_list(300).size(), 0)
	assert_eq(bg.star_list(150).size(), 0)
	assert_eq(bg.bloom_list(300).size(), 0)
	var bg2 := ResultBg.new()
	bg2.setup(ResultData.from_dict({"crown": "clear", "rank": 5}), FakeSkin.new({}))
	assert_eq(bg2.draw_list(300).size(), 0)
