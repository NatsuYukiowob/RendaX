extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_d＝一局（oni、BPM 220），重播腳本 chart_d-oni.json 是同一局

# 成績段位徽章：分數跨過「極スコア」M 的 50／60／70／80／90／95／100% 時，咚醬左後方彈出段位徽章。
# M ＝ 打擊音符 × 良的分數 ＋ Σ氣球 min(需要打數, floor(18×秒))×100 ＋ Σ黃條 floor(18×秒)×100。
# 下面的數值是測試自己的一份，不讀元件的常數。

const SYMBOL := SkinLoader.IMG + "ScoreRankSymbol.png"
const SIZES := {SYMBOL: Vector2i(1400, 200)}
const CELL := Vector2(200, 200)
## 定住時格子的左上角（縮放 1.0）
const REST := Vector2(52, 38)
const DT := 1.0 / 60.0
const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n"
## 20 顆小咚（間隔 0.5 秒）：真打良 50000、M＝1,000,000 → 第 10／12／14／16／18／19／20 下到 50／60／70／80／90／95／100%
const DONS20 := "1111,\n1111,\n1111,\n1111,\n1111,\n"
const CHART_D_TJA := "tja/chart_d.tja"
const FIXTURE := "replay/chart_d-oni.json"


func _judge(body: String, head := "") -> Judge:
	var chart := TjaParser.parse(HEAD + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


func _ctx(judge: Judge, sizes := SIZES) -> FxContext:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = judge
	return c


func _fx(judge: Judge, sizes := SIZES) -> FxScoreRank:
	var fx := FxScoreRank.new()
	fx.setup(_ctx(judge, sizes))
	fx.reset()  # EnsoView.setup() 之後也會 reset
	return fx


## 在 t 打一下良（咚）並把那一幀的 &"hit" 事件送給元件
func _hit(j: Judge, fx: FxScoreRank, t: float) -> void:
	j.hit(t, Judge.DON)
	fx.on_event({"type": &"hit", "t": t})


## 照 DONS20 打前 n 顆（第 i 顆在 0.5i 秒），每顆一幀
func _hits(j: Judge, fx: FxScoreRank, n: int, from := 0) -> void:
	for i in range(from, n):
		_hit(j, fx, i * 0.5)


## 事件（譜面秒 t0）之後第 f 幀的清單；speed 是練習速度
func _at(fx: FxScoreRank, t0: float, f: int, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(null, t0 + f * DT * speed, speed))


## 清單畫的是第幾級（1–7；空清單 0）
func _rank(items: Array) -> int:
	if items.is_empty():
		return 0
	return int((items[0]["src"] as Rect2).position.x / CELL.x) + 1


## 逐幀表（觸發那一幀＝第 0 幀）：[格子中心的 y 位移（往下正）, 縮放（以格子中心為軸）, 不透明度]。x 一律不動。
## 第 0–11 幀彈入（由下 19.2px 升到定位、淡入）、第 12–22 幀縮放彈一下、第 23–143 幀定住、第 144–160 幀往上漂、淡出，第 161 幀起不畫
const POP: Array = [
	[17.092, 1.0, 0.1098], [15.586, 1.0, 0.1882], [14.080, 1.0, 0.2667], [12.574, 1.0, 0.3451],
	[11.068, 1.0, 0.4235], [9.562, 1.0, 0.5020], [8.056, 1.0, 0.5804], [6.551, 1.0, 0.6588],
	[5.045, 1.0, 0.7373], [3.539, 1.0, 0.8157], [2.033, 1.0, 0.8941], [0.527, 1.0, 0.9725],
	[0.0, 1.0034, 1.0], [0.0, 1.0510, 1.0], [0.0, 1.0942, 1.0], [0.0, 1.1294, 1.0],
	[0.0, 1.1535, 1.0], [0.0, 1.1644, 1.0], [0.0, 1.1613, 1.0], [0.0, 1.1444, 1.0],
	[0.0, 1.1151, 1.0], [0.0, 1.0760, 1.0], [0.0, 1.0303, 1.0],
]
const OUT_FROM := 144
const OUT: Array = [
	[-0.952, 0.9767], [-3.332, 0.9186], [-5.712, 0.8605], [-8.092, 0.8023], [-10.472, 0.7442], [-12.852, 0.6860],
	[-15.232, 0.6279], [-17.612, 0.5698], [-19.992, 0.5116], [-22.372, 0.4535], [-24.752, 0.3953], [-27.132, 0.3372],
	[-29.512, 0.2791], [-31.892, 0.2209], [-34.272, 0.1628], [-36.652, 0.1047], [-39.032, 0.0465],
]
const END_FRAME := 161


## 第 f 幀的 [y 位移, 縮放, 不透明度]；不畫回空陣列
func _expect(f: int) -> Array:
	if f < POP.size():
		return POP[f]
	if f < OUT_FROM:
		return [0.0, 1.0, 1.0]
	if f < OUT_FROM + OUT.size():
		var o: Array = OUT[f - OUT_FROM]
		return [o[0], 1.0, o[1]]
	return []


## 第 f 幀的清單對逐幀表（rank 1–7 → 第 rank−1 格）
func _check_frame(items: Array, f: int, rank: int) -> void:
	var e := _expect(f)
	if e.is_empty():
		assert_eq(items.size(), 0, "第 %d 幀已經收完" % f)
		return
	assert_eq(items.size(), 1, "第 %d 幀一個徽章" % f)
	if items.size() != 1:
		return
	var it: Dictionary = items[0]
	assert_eq(it["tex"], SYMBOL)
	assert_eq(it["src"], Rect2(Vector2((rank - 1) * CELL.x, 0), CELL), "第 %d 幀用第 %d 格" % [f, rank - 1])
	var dst: Rect2 = it["dst"]
	var size := CELL * float(e[1])
	var center := REST + CELL / 2.0 + Vector2(0, float(e[0]))
	assert_almost_eq(dst.size.x, size.x, 0.02, "第 %d 幀寬（縮放 %.4f）" % [f, e[1]])
	assert_almost_eq(dst.size.y, size.y, 0.02, "第 %d 幀高" % f)
	assert_almost_eq(dst.get_center().x, center.x, 0.01, "第 %d 幀中心 x" % f)
	assert_almost_eq(dst.get_center().y, center.y, 0.002, "第 %d 幀中心 y" % f)
	assert_almost_eq((it["mod"] as Color).a, float(e[2]), 0.0002, "第 %d 幀不透明度" % f)
	assert_false(it.has("fx"), "徽章不換色")
	assert_false(it.has("blend"), "一般混色")


## BPM 60（一小節 4 秒）：共通 8 顆（0–7 秒）、空小節（結算時刻 8 秒）、分岐（12 秒起）N 4 顆、M 12 顆（間隔 1/3 秒）。
## 良照 master（M 路線 20 顆）＝50000。開局走 N：M＝12×50000＝600000；M 路線：20×50000＝1,000,000。p,0,0：結算一定進 M
func _judge_branch() -> Judge:
	var body := "1111,\n1111,\n0,\n#BRANCHSTART p,0,0\n#N\n1111,\n#E\n1111,\n#M\n111111111111,\n#BRANCHEND\n"
	var chart := TjaParser.parse("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


# ---- M（極スコア）----

func test_kiwami_score_counts_hits_balloons_and_rolls() -> void:
	# BPM 120：一小節 2 秒、8 分格 0.25 秒；7／9／5／6 從第 0 格到第 7 格＝1.75 秒 → floor(18×1.75)＝floor(31.5)＝31
	# 氣球 need 10（< 31 → 10）、くす玉 need 40（> 31 → 31）；黃條、大黃條各 31
	var j := _judge("1234,\n70000008,\n90000008,\n50000008,\n60000008,\n", "BALLOON:10,40\n")
	var m := Rules.kiwami_score(j.playlist.notes, 1000)
	assert_eq(m, 4 * 1000 + (10 + 31) * 100 + (31 + 31) * 100, "4 顆打擊 × 1000 ＋ 氣球 41 下 ＋ 黃條 62 下")


func test_kiwami_score_zero_notes() -> void:
	var empty: Array[TjaChart.Note] = []
	assert_eq(Rules.kiwami_score(empty, 1400), 0, "沒有音符 M＝0")
	assert_eq(Rules.score_rank(0, 0), 0, "M＝0：分數 0 不算跨過任何門檻（不然 0 ≥ 0×pct 全部成立）")


func test_m_uses_the_good_points_judge_scores_with() -> void:
	# 有黃條的譜真打良不是整數萬：打一顆良，summary 的分數就是 Judge 實際用的良的分數
	var j := _judge("1111,\n50000008,\n")
	var fx := _fx(j)
	j.hit(0.0, Judge.DON)
	var good := j.summary().score
	assert_ne(good % 10000, 0, "前提：良的分數不是整數萬（%d）" % good)
	assert_eq(fx._m, 4 * good + 31 * 100, "M＝4 顆 × Judge 的良 ＋ 黃條 floor(18×1.75)＝31 下")


# ---- 門檻（整數比較）----

func test_rank_thresholds_exact_and_one_below() -> void:
	var pcts := [50, 60, 70, 80, 90, 95, 100]
	for m: int in [1003500, 1003499, 1003501, 1000000]:
		for i in pcts.size():
			var need := int(ceil(m * pcts[i] / 100.0))
			assert_eq(Rules.score_rank(need, m), i + 1, "M %d：%d 分剛好到 %d%%" % [m, need, pcts[i]])
			assert_eq(Rules.score_rank(need - 1, m), i, "M %d：少 1 分（%d）還沒到 %d%%" % [m, need - 1, pcts[i]])
	assert_eq(Rules.score_rank(2000000, 1003500), 7, "超過 100% 還是極")
	assert_eq(Rules.score_rank(0, 0), 0, "M＝0 不分段位")
	assert_eq(Rules.score_rank(500, 0), 0, "M＝0 不分段位")


# ---- 觸發 ----

func test_crossing_50_percent_shows_iki_white() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 9)
	assert_eq(_at(fx, 4.0, 0), [] as Array[Dictionary], "9 下＝45%：還沒有")
	_hit(j, fx, 4.5)
	assert_eq(_rank(_at(fx, 4.5, 0)), 1, "第 10 下＝50%：粋白（第 0 格）")
	_hit(j, fx, 5.0)
	assert_eq(_rank(_at(fx, 5.0, 0)), 1, "55%：還是粋白、不重播")
	assert_eq(fx._t0, 4.5, "同一級不重新起算")


func test_one_frame_over_two_levels_shows_only_highest() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 9)
	# 同一幀登記了第 10–12 下（50% → 60%）：三個 &"hit" 都在這一幀派，第一個就讀到這一幀的分數
	for i in [9, 10, 11]:
		j.hit(i * 0.5, Judge.DON)
	for i in 3:
		fx.on_event({"type": &"hit", "t": 5.5})
	var items := _at(fx, 5.5, 30)
	assert_eq(items.size(), 1, "只畫一個")
	assert_eq(_rank(items), 2, "只出最高的粋銅")
	assert_eq(fx._best, 2)
	# 一個事件就跨兩級（段位照這一幀的分數算，不是一個事件升一級）
	var j2 := _judge(DONS20)
	var fx2 := _fx(j2)
	_hits(j2, fx2, 9)
	for i in [9, 10, 11]:
		j2.hit(i * 0.5, Judge.DON)
	fx2.on_event({"type": &"hit", "t": 5.5})
	assert_eq(_rank(_at(fx2, 5.5, 0)), 2, "一個事件跨 50%／60%：直接粋銅")
	assert_eq(fx2._best, 2)


func test_level_up_while_showing_restarts_with_new_level() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)  # 第 10 下在 4.5 秒 → 粋白
	_hit(j, fx, 5.0)
	_hit(j, fx, 5.5)  # 第 12 下 → 粋銅，粋白還在顯示中
	assert_eq(_rank(_at(fx, 5.5, 0)), 2, "直接換成粋銅")
	_check_frame(_at(fx, 5.5, 0), 0, 2)
	_check_frame(_at(fx, 5.5, 20), 20, 2)


func test_roll_hit_can_trigger() -> void:
	# 2 顆打擊＋黃條 1.75 秒：良 ceil((1e6 − 16.6×1.75×100)/2/10)×10＝498550，M＝2×498550＋31×100＝1,000,200（50%＝500100）。
	# 1 顆良 498550，再 16 下連打（＋1600）才跨過 50%
	var j := _judge("1100,\n50000008,\n")
	var fx := _fx(j)
	assert_eq(fx._m, 1000200, "前提：M")
	_hit(j, fx, 0.0)
	for i in 16:
		var t := 2.0 + i * 0.05
		j.hit(t, Judge.DON)
		fx.on_event({"type": &"roll_hit", "t": t})
		assert_eq(_rank(_at(fx, t, 0)), 1 if i == 15 else 0, "第 %d 下連打（%d 分）" % [i + 1, j.summary().score])


func test_balloon_hit_can_trigger() -> void:
	# 2 顆打擊＋氣球 need 30（< floor(18×1.75)＝31 → M 算 30 下）。真打良扣的是 min(30, floor(16.6×1.75)＝29) 下：
	# 良 ceil((1e6 − 2900)/2/10)×10＝498550，M＝997100＋3000＝1,000,100（50%＝500050）。1 顆良 498550，再 15 下氣球剛好 50%
	var j := _judge("1100,\n70000008,\n", "BALLOON:30\n")
	var fx := _fx(j)
	assert_eq(fx._m, 1000100, "前提：M")
	_hit(j, fx, 0.0)
	for i in 15:
		var t := 2.0 + i * 0.05
		j.hit(t, Judge.DON)
		fx.on_event({"type": &"balloon_hit", "t": t})
		assert_eq(_rank(_at(fx, t, 0)), 1 if i == 14 else 0, "第 %d 下氣球（%d 分）" % [i + 1, j.summary().score])


# ---- 逐幀表 ----

func test_frame_table_for_every_level() -> void:
	# 七級（含極）同一套動畫，只差格子
	var j := _judge(DONS20)
	var fx := _fx(j)
	var at := [9, 11, 13, 15, 17, 18, 19]  # 第幾顆（0 起）打完到下一級
	var done := 0
	for rank in range(1, 8):
		_hits(j, fx, at[rank - 1] + 1, done)
		done = at[rank - 1] + 1
		var t0: float = at[rank - 1] * 0.5
		for f in [0, 1, 11, 12, 17, 22, 23, 100, 143, 144, 152, 160, 161]:
			_check_frame(_at(fx, t0, f), f, rank)


func test_frame_table_every_frame() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)
	for f in END_FRAME + 30:
		_check_frame(_at(fx, 4.5, f), f, 1)


func test_rests_at_layout_point() -> void:
	# 定住時：縮放 1.0、格子左上 (52,38)（layout.json 的 score_rank）
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)
	var items := _at(fx, 4.5, 60)
	assert_eq(items[0]["dst"], Rect2(REST, CELL))
	assert_eq(items[0]["mod"], Color(1, 1, 1, 1))


# ---- seek／換線／變速 ----

func test_reset_sets_best_from_score_without_playing() -> void:
	# 分數不是靠當下的打擊變的（seek、A-B、變速後的 reset）：不播，最高段位直接設成現況
	var j := _judge(DONS20)
	var fx := _fx(j)
	for i in 11:
		j.hit(i * 0.5, Judge.DON)  # 55%，沒有派事件
	fx.reset()
	assert_eq(fx._best, 1, "最高段位＝現況（粋白）")
	assert_eq(_at(fx, 5.0, 0), [] as Array[Dictionary], "reset 不播")
	_hit(j, fx, 5.5)  # 60%
	assert_eq(_rank(_at(fx, 5.5, 0)), 2, "再往上跨過下一級才播（粋銅）")


func test_reset_stops_showing_badge() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)
	assert_eq(_rank(_at(fx, 4.5, 5)), 1, "前提：粋白顯示中")
	fx.reset()
	assert_eq(_at(fx, 4.5, 6), [] as Array[Dictionary], "reset（seek／變速）清掉進行中的徽章、不補播")


func test_seek_back_lowers_best_and_retriggers() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 12)
	assert_eq(fx._best, 2, "前提：粋銅")
	j.seek(0.0)  # 往回 seek：之後的判定重來、分數歸零
	fx.reset()
	assert_eq(fx._best, 0, "降回去")
	_hits(j, fx, 10)
	assert_eq(_rank(_at(fx, 4.5, 0)), 1, "再打過 50% 又播粋白")


func test_branch_switch_recomputes_m_and_never_lowers_best() -> void:
	var j := _judge_branch()
	var fx := _fx(j)
	assert_eq(fx._m, 600000, "前提：開局 N 路線")
	for i in 8:
		_hit(j, fx, float(i))  # 第 6 下＝50% 粋白、第 8 下＝400000＝66.7% → 粋銅
	assert_eq(fx._best, 2, "前提：N 路線下粋銅")
	assert_eq(fx._t0, 7.0)
	j.update(8.1)  # 分岐結算 → M 路線（revision 變）
	assert_eq(j.playlist.path_at(13.0), "M", "前提：進了 M")
	_hit(j, fx, 12.0)  # 第 9 下＝450000＝M 的 45%
	assert_eq(fx._m, 1000000, "換線後下一個分數事件照新路線重算 M")
	assert_eq(fx._best, 2, "M 變大：已觸發的最高段位不降")
	assert_eq(fx._t0, 7.0, "也沒有重播")
	for i in range(1, 5):
		_hit(j, fx, 12.0 + i / 3.0)  # 第 10–13 下：50%–65%
	assert_eq(fx._t0, 7.0, "50%／60% 在新 M 下不再觸發")
	_hit(j, fx, 12.0 + 5 / 3.0)  # 第 14 下＝700000＝70%
	assert_eq(fx._best, 3, "新 M 下跨過 70% → 粋銀")
	assert_eq(fx._t0, 12.0 + 5 / 3.0)


func test_branch_switch_to_smaller_m_raises_best_silently() -> void:
	# 換到 M 比較小的路線：換線前的分數在新 M 下已經是更高段位 → 靜靜升上去（不補播），之後不會再為那幾級觸發
	var j := _judge_branch()
	var fx := _fx(j)
	for i in 8:
		_hit(j, fx, float(i))  # N 路線 8 下 → 粋銅
	j.update(8.1)  # → M 路線（M＝1,000,000）
	for i in 3:
		_hit(j, fx, 12.0 + i / 3.0)  # 11 下＝550000＝55%：不觸發
	assert_eq(fx._best, 2, "前提：粋銅")
	j.playlist.switch("N", 0.0)  # 換回 N（M＝600000）：換線前的 550000 是 91.7%（雅桜）
	_hit(j, fx, 13.0)  # N 路線第 2 顆
	assert_eq(fx._m, 600000, "照新路線重算")
	assert_eq(fx._best, 5, "用換線前的分數靜靜升到雅桜")
	assert_eq(fx._t0, 7.0, "不補播")


func test_setup_again_with_another_chart_recomputes_m() -> void:
	# 元件跨局留著、只重新 setup：兩首的 playlist.revision 都是 1，M 不能停在上一首（第二首要有黃條，否則兩首 M 同為 1,000,000）
	var fx := _fx(_judge(DONS20))
	assert_eq(fx._m, 1000000, "前提：第一首 M")
	fx.setup(_ctx(_judge("1100,\n50000008,\n")))
	fx.reset()
	assert_eq(fx._m, 1000200, "第二次 setup 後 M 是第二首的")


func test_reset_after_branch_switch_uses_new_m() -> void:
	# 換線之後、下一個分數事件之前 reset（練習手動換線後 seek）：已觸發的最高段位照新 M 算
	var j := _judge_branch()
	var fx := _fx(j)
	assert_eq(fx._m, 600000, "前提：開局 N 路線")
	for i in 8:
		j.hit(float(i), Judge.DON)  # 400000：N 的 66.7%＝粋銅、M 的 40%＝未達
	j.update(8.1)  # 分岐結算 → M 路線，沒有派分數事件
	assert_eq(j.playlist.path_at(13.0), "M", "前提：進了 M")
	fx.reset()
	assert_eq(fx._m, 1000000, "reset 照新路線重算 M")
	assert_eq(fx._best, 0, "最高段位照新 M（40%）算，不是舊 M 的粋銅")


func test_half_speed_animation_runs_in_real_seconds() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)
	for f in [0, 5, 12, 17, 23, 100, END_FRAME - 1, END_FRAME]:
		_check_frame(_at(fx, 4.5, f, 0.5), f, 1)


func test_draw_list_is_repeatable() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j)
	_hits(j, fx, 10)
	var clock := FxClock.make(null, 4.5 + 10 * DT, 1.0)
	assert_eq(fx.draw_list(clock), fx.draw_list(clock), "同一個時間畫兩次一樣（純函式）")


func test_without_texture_or_judge_draws_nothing() -> void:
	var j := _judge(DONS20)
	var fx := _fx(j, {})
	_hits(j, fx, 10)
	assert_eq(_at(fx, 4.5, 10), [] as Array[Dictionary], "皮膚缺圖：不畫")
	var bare := FxScoreRank.new()
	bare.reset()  # 沒 setup 也可以 reset
	bare.on_event({"type": &"hit", "t": 0.0})
	var c := FxContext.new()
	c.skin = FakeSkin.new(SIZES)
	c.layout = Layout.load_default()
	bare.setup(c)
	bare.reset()
	bare.on_event({"type": &"hit", "t": 0.0})
	assert_eq(bare.draw_list(FxClock.make(null, 0.0, 1.0)), [] as Array[Dictionary], "沒有 judge：不畫")


func test_prewarms_symbol_in_setup() -> void:
	var j := _judge(DONS20)
	var c := _ctx(j)
	var fx := FxScoreRank.new()
	fx.setup(c)
	assert_eq((c.skin as FakeSkin).asked.keys(), [SYMBOL])


# ---- 真譜：M 與各級觸發分數（素材不在就跳過）----

func test_reference_m_and_trigger_scores() -> void:
	if PrivateFixtures.missing(self, CHART_D_TJA) or PrivateFixtures.missing(self, FIXTURE) or PrivateFixtures.missing(self, "result/src.json") or PrivateFixtures.missing(self, "expected.json"):
		return
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(TjaParser.load_file(PrivateFixtures.path(CHART_D_TJA)), "oni", "/nonexistent-song", SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.load_file(PrivateFixtures.path(FIXTURE))
	var fx: FxScoreRank = null
	for c in s.view._components:
		if c is FxScoreRank:
			fx = c
	assert_not_null(fx, "EnsoView 有登記徽章")
	if fx == null:
		return
	assert_eq(fx._m, 1003500, "M＝711×1400 ＋ 氣球 12 下 ＋ 黃條 69 下（每條 floor(18×秒)）")
	var got: Array = []
	var shown := 0
	var k := 1
	while s.start_time + k / 60.0 <= s.duration() + 1.0:
		s.tick_at(s.start_time + k / 60.0)
		if fx._shown != shown:
			shown = fx._shown
			got.append([shown, s.judge.summary().score])
		k += 1
	# 沒有任何 M 讓六級的嚴格不等式同時成立，不為個別段位調 Rules.KIWAMI_HITS_PER_SEC
	var want: Array = []
	var scores: Array = PrivateFixtures.expected()["run"]["rank_trigger_scores"]
	for i in scores.size():
		want.append([i + 1, int(scores[i])])
	assert_eq(want.size(), 6, "前提：六級")
	assert_eq(got, want, "六級各觸發一次、分數對表")
	assert_eq(s.judge.summary().score, int(PrivateFixtures.result("src")["score"]), "前提：終局分數")
	assert_eq(fx._best, 6, "終局沒有極")
