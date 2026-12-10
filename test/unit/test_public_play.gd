extends GutTest
## 公開夾具（res://test/fixtures/tja/，自寫譜面）上的判定、seek 與自動演奏：公開樹與私有樹都跑。
## 每個期望值都由譜面文字與規則手推，推導寫在斷言旁。
##
## 規則來源（都是 src/ 裡的現行行為）：
##   判定窗 Oni／Hard／Ura ＝ [良, 可, 不可] ＝ [0.025, 0.075, 0.108] 秒（src/play/rules.gd:26-29）；誤差 ≤ 良窗 → 良、≤ 可窗 → 可（src/play/judge.gd:78-95 的 hit）。
##   分歧結算點＝分歧點「之前最後一條小節線」（src/play/judge.gd:277-291 的 _eval_time），只數結算點之前登記的結果，所以分歧前要有兩小節。
##   p 條件＝(良＋0.5×可)/(良＋可＋不可)×100，≥ m → M、≥ e → E、否則 N（src/play/branch_evaluator.gd:6-17 的 choose；test_playlist.gd:77-85 釘死門檻與半分）。
##   自動演奏＝Replay.perfect：全良、誤差 0（src/play/replay.gd:55-57）。

const DIR := "res://test/fixtures/tja/"
const SKIN := "/nonexistent-skin"


func _chart(name: String) -> TjaChart:
	var chart := TjaParser.load_file(DIR + name + ".tja")
	assert_eq(chart.error, "", name)
	return chart


func _judge(name: String) -> Judge:
	return Judge.new(_chart(name).courses["oni"])


## 每顆打擊音符照時間打、誤差 offset_of(索引) 秒；update 可能換路線，所以每顆先 update、再重讀音符（同 test_judge_branch.gd 的 `test_fixture_perfect_play_goes_master` 的驅動）
func _play_all(j: Judge, offset_of: Callable) -> void:
	var i := 0
	while i < j.playlist.notes.size():
		j.update(j.playlist.notes[i].time)
		var n := j.playlist.notes[i]
		if n.type >= 1 and n.type <= 4:
			j.hit(n.time + offset_of.call(i), Judge.DON if n.type in [1, 3] else Judge.KA)
		i += 1
	j.update(1e9)


func _counts(s: Judge.Summary) -> Array:
	return [s.good, s.ok, s.bad]


func test_perfect_play_goes_master_with_perfect_crown() -> void:
	# branch_play.tja（Oni、LEVEL 9、BPM 120：一小節 2 s）：第 0 小節 1111, 在 0、0.5、1、1.5；第 1 小節 1212, 在 2.0…3.5（結算點 2.0）；
	# #BRANCHSTART p,50,90 在 4.0：N 2222 / E 1111 / M 1122（各 4 顆，4.0…5.5）；共通 1111, 在 6.0…7.5 → 每條路線 4+4+4+4 = 16 顆。
	# 每顆晚 0.010 秒打（0.010 ≤ 良窗 0.025 → 良）。結算點 2.0 之前只有第 0 小節的 4 顆、全良 → 100% ≥ 90 → M。
	# 良 16、可 0、不可 0、連段 16。魂槽：LEVEL 9 → rate 75，步長 trunc(100/(16×0.75), 2 位) = 8.33，16×8.33 = 133.28 → 封頂 100 ≥ norma 80 → 過關
	# 王冠 perfect（慣例：test_judge_branch.gd 的 `test_fixture_perfect_play_goes_master` 的 chart_a 完美打：good == 打擊數、bad == 0、crown == "perfect"）
	var j := _judge("branch_play")
	assert_eq(j.current_path(1.0), "N", "開局走 N")
	_play_all(j, func(_i: int) -> float: return 0.010)
	assert_eq(j.current_path(5.0), "M")
	var s := j.summary()
	assert_eq(_counts(s), [16, 0, 0])
	assert_eq(s.max_combo, 16)
	assert_eq(s.gauge, 100.0)
	assert_true(s.cleared)
	assert_eq(s.crown, "perfect")
	assert_eq(j.playlist.notes.size(), 16, "換線後的路線有 16 顆")


func test_one_ok_before_eval_point_lands_on_expert() -> void:
	# 同上，但第 0 小節第一顆（時間 0.0）晚 0.050 秒打：0.025 < 0.050 ≤ 0.075 → 可。其餘仍晚 0.010 → 良。
	# 結算點 2.0 之前：良 3、可 1、不可 0 → (3 + 0.5×1)/4 = 87.5% → ≥ e 50、< m 90 → E。
	# E 路線之後 1111（都是咚）全良 → 總計良 15、可 1、不可 0；連段不因可而斷 → 16。
	# 魂槽：可 4.165（8.33÷2）＋ 15×8.33 = 129.1 → 封頂 100 → 過關；有可、沒有不可 → 王冠 fc
	# 「路線＝E」是推導出的新行為：沒有既有測試斷言 87.5%；慣例取 test_judge_branch.gd 的 `test_branch_by_precision`（2/4＝50% 剛好 ≥ e → E）與 test_playlist.gd:82-84（可算半分：(0,2,2) → 25% → N）。
	var j := _judge("branch_play")
	_play_all(j, func(i: int) -> float: return 0.050 if i == 0 else 0.010)
	assert_eq(j.current_path(5.0), "E")
	var s := j.summary()
	assert_eq(_counts(s), [15, 1, 0])
	assert_eq(s.max_combo, 16)
	assert_true(s.cleared)
	assert_eq(s.crown, "fc")


func test_seek_into_negative_delay_bar() -> void:
	# delay_negative.tja（BPM 120）：小節起點 [0, -1, 4, 6]（索引 1 因 #DELAY -3 倒退到 -1，之後 #DELAY 3 補回）。
	# 音符：小節 0 在 0…1.5、小節 1 在 -1…0.5、小節 2 在 4…5.5、小節 3 在 6…7.5，共 16 顆。
	# seek 選「索引上最後一個起點 ≤ t 的小節」（src/play/judge.gd:131-134；現行行為、沒有既有測試釘死確切值，既有的是 test_judge_seek.gd 的 `test_seek_negative_delay_bar` 的 start ≤ bar ≤ t）：
	#   t = 0.01：索引 0（0 ≤ 0.01）、索引 1（-1 ≤ 0.01）都符合 → 取索引 1 → bar_time = -1。
	#     前一小節（索引 0）起點 0 不早於 -1 → 預備拍改用 bar_time − 240/BPM = -1 − 240/120 = -3。（-3 ≤ -1 ≤ 0.01）
	#   t = 4.5：索引 2（4 ≤ 4.5）→ bar_time = 4；前一小節（索引 1）起點 -1 < 4 → start_time = -1。
	var j := _judge("delay_negative")
	var plan := j.seek(0.01)
	assert_eq([plan.bar_time, plan.start_time], [-1.0, -3.0])
	assert_true(j.practice)
	assert_true(j.frozen)
	# 小節 -1 之前沒有音符 → 沒有被跳過的
	assert_eq(j.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return j.result_of(n) == Judge.Res.SKIPPED).size(), 0)
	var plan2 := j.seek(4.5)
	assert_eq([plan2.bar_time, plan2.start_time], [4.0, -1.0])
	# bar_time = 4.0 之前的音符都跳過：小節 0 的 4 顆＋小節 1 的 4 顆 = 8；其餘 8 顆沒結果
	var notes := j.playlist.notes
	assert_eq(notes.filter(func(n: TjaChart.Note) -> bool: return j.result_of(n) == Judge.Res.SKIPPED).size(), 8)
	assert_eq(notes.filter(func(n: TjaChart.Note) -> bool: return j.result_of(n) == Judge.Res.NONE).size(), 8)
	# 小節 2 的第一顆是咚 1（4.0）：正中 → 良
	assert_eq(j.hit(4.0, Judge.DON), Judge.Hit.GOOD)


func _auto_session(name: String) -> PlaySession:
	var s := PlaySession.new()
	add_child_autofree(s)
	s.auto = true
	assert_eq(s.start(_chart(name), "oni", "", SkinLoader.new(SKIN), true), OK)
	return s


## 1/60 秒一步推到曲尾；回傳走過的路線（排序後）
func _run_auto(s: PlaySession) -> Array:
	var seen := {}
	var t := s.start_time
	while t < s.duration() + 0.5:
		t += 1.0 / 60.0
		s.tick_at(t)
		seen[s.judge.playlist.path_at(t)] = true
	var keys := seen.keys()
	keys.sort()
	return keys


func test_auto_without_branch_stays_normal_path() -> void:
	# plain.tja 沒有分歧，16 顆、每顆都在 0.5 的倍數。自動演奏＝全良誤差 0 → [良, 可, 不可] = [16, 0, 0]，路線只有 N。
	# 慣例：test_play_session.gd 的 `test_auto_without_branch_is_unchanged`（chart_j 自動打：路線 ["N"]、[345,0,0]）
	var s := _auto_session("plain")
	assert_eq(_run_auto(s), ["N"])
	assert_eq(_counts(s.judge.summary()), [16, 0, 0])


func test_auto_switches_path_on_a_branch_chart() -> void:
	# branch_play.tja：自動演奏全良 → 結算點 2.0 時 100% → 換到 M。走過的路線 N（開局）與 M；
	# 良 ＝ 換線後路線的打擊音符數 16、可 0、不可 0（慣例：test_play_session.gd 的 `test_auto_follows_branch_switch_on_fixture_charts`）
	var s := _auto_session("branch_play")
	assert_eq(_run_auto(s), ["M", "N"])
	assert_eq(_counts(s.judge.summary()), [16, 0, 0])
	assert_eq(s.judge.playlist.notes.size(), 16)


# ---- 判定摘要：登記順序＝音符順序、快取＝重算（公開譜面上的版本）----
# 下面的 helper（_fields、_note_order_fields、_diff、CacheProbe、_cmp_cache、_cache_*）是 test_judge.gd 同名者的逐字複本，方法相同；
# 那邊的兩條測試（test_perfect_play_matches_note_order、test_summary_cache_matches_recompute_on_fixtures）吃私有的第三方譜面，公開版 pending，
# 所以這裡用自寫譜面再跑一次，確保公開版也守得住。

func _fields(s: Judge.Summary) -> Array:
	return [s.score, s.good, s.ok, s.bad, s.combo, s.max_combo, s.roll_hits, s.gauge, s.cleared, s.crown]


## 改前的算法（照音符順序重算）當對照組：全良、或沒有「漏打後緊接命中」的輸入，新舊逐欄相同。
## 回傳順序同 _fields；魂槽另外比（浮點累加的順序可能不同）
func _note_order_fields(j: Judge) -> Array:
	var path_of := {}
	var steps_of := {}
	for key: String in j.course.paths:
		var path: TjaChart.Path = j.course.paths[key]
		steps_of[key] = Rules.gauge_steps(j.course.level, j.course.hit_count(path))
		for n in path.notes:
			path_of[n] = key
	var good_pts := Rules.shinuchi_good(j.course.master())
	var good := 0
	var ok := 0
	var bad := 0
	var combo := 0
	var max_combo := 0
	var roll := 0
	var gauge := 0.0
	var open := false
	for n in j.playlist.notes:
		if n.type >= 5:
			roll += j.roll_hits_of(n)
			continue
		var steps: PackedFloat64Array = steps_of[path_of.get(n, "N")]
		match j.result_of(n):
			Judge.Res.GOOD:
				good += 1
				combo += 1
				gauge += steps[0]
			Judge.Res.OK:
				ok += 1
				combo += 1
				gauge += steps[1]
			Judge.Res.BAD:
				bad += 1
				combo = 0
				gauge += steps[2]
			_:
				open = true
		gauge = clampf(gauge, 0.0, 100.0)
		max_combo = maxi(max_combo, combo)
	var cleared := gauge >= Rules.norma(j.course.name) - 1e-9
	var crown := ""
	if not open and cleared:
		crown = "clear" if bad > 0 else ("fc" if ok > 0 else "perfect")
	var score := good * good_pts + ok * Rules.shinuchi_ok(good_pts) + roll * Rules.ROLL_POINTS
	return [score, good, ok, bad, combo, max_combo, roll, gauge, cleared, crown]


## 欄位逐一比、魂槽容許浮點誤差；相同回 ""，不同回說明
func _diff(got: Array, want: Array) -> String:
	for i in got.size():
		var same: bool = absf(got[i] - want[i]) < 1e-6 if i == 7 else got[i] == want[i]
		if not same:
			return "欄 %d：%s vs %s（全部 %s vs %s）" % [i, got[i], want[i], got, want]
	return ""


## 差分的統計：比了幾次、第一個不同、快取熱著時的連打／氣球下數、打破、換線、seek
class CacheProbe:
	var checks := 0
	var first_diff := ""
	var warm_roll := 0
	var balloon := 0
	var pops := 0
	var switches := 0
	var seeks := 0
	var rev := -1


## 先拿快取路徑的 summary()，再丟掉快取從頭算一次比；比完把快取放回去，快取照原本的壽命往下走
func _cmp_cache(j: Judge, p: CacheProbe, where: String) -> void:
	var cached := _fields(j.summary())
	var keep: Judge.Summary = j._summary
	var keep_rev: int = j._summary_rev
	j._summary = null
	var fresh := _fields(j.summary())
	j._summary = keep
	j._summary_rev = keep_rev
	p.checks += 1
	if cached != fresh and p.first_diff == "":
		p.first_diff = "%s：快取 %s vs 重算 %s" % [where, cached, fresh]
	if j.playlist.revision != p.rev:
		if p.rev >= 0:
			p.switches += 1
		p.rev = j.playlist.revision


## 輸入表 [時間, 咚咔]：所有路線的音符合起來（換線後送到另一條路線的音符上就是空打）。
## 打擊音符每 9 顆漏 1 顆（漏打後緊接命中）、每 5 顆晚 40ms（可）；黃條每 0.06 秒一下；氣球每 0.05 秒一下咚，
## 單數顆打滿再多 2 下（打破、破了再打）、雙數顆差 1 下（失敗）
func _cache_inputs(c: TjaChart.Course) -> Array:
	var all: Array[TjaChart.Note] = []
	var seen := {}
	for key: String in c.paths:
		for n: TjaChart.Note in c.paths[key].notes:
			var id := "%.6f/%d" % [n.time, n.type]
			if not seen.has(id):
				seen[id] = true
				all.append(n)
	all.sort_custom(func(a: TjaChart.Note, b: TjaChart.Note) -> bool: return a.time < b.time)
	var out := []
	var i := 0
	var b := 0
	for n in all:
		if n.type >= 1 and n.type <= 4:
			i += 1
			if i % 9 == 4:
				continue
			out.append([n.time + (0.04 if i % 5 == 2 else 0.0), Judge.DON if n.type == 1 or n.type == 3 else Judge.KA])
		elif n.type == 5 or n.type == 6:
			var t := n.time + 0.01
			var k := 0
			while t < n.end_time:
				out.append([t, Judge.DON if k % 2 == 0 else Judge.KA])
				t += 0.06
				k += 1
		elif n.type == 7 or n.type == 9:
			b += 1
			var want := Rules.balloon_need(n) + (2 if b % 2 == 1 else -1)
			for k in want:
				var t := n.time + 0.01 + k * 0.05
				if t >= n.end_time:
					break
				out.append([t, Judge.DON])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	return out


## (from, to] 的輸入照 dt 一幀送：先送這一幀的打擊（每下之後比），再 update(t)（比）
func _cache_drive(j: Judge, inputs: Array, from: float, to: float, dt: float, p: CacheProbe) -> void:
	var k := 0
	while k < inputs.size() and inputs[k][0] <= from:
		k += 1
	var t := from
	while t < to:
		t = minf(t + dt, to)
		while k < inputs.size() and inputs[k][0] <= t:
			var before: Judge.Summary = j._summary
			var r := j.hit(inputs[k][0], inputs[k][1])
			if r == Judge.Hit.ROLL or r == Judge.Hit.BALLOON or r == Judge.Hit.POP:
				# 打之前快取在、打完換成另一份（hit 裡的 update 先登記了不可的話快取會先丟掉，那下不算）
				if before != null and j._summary != null and j._summary != before:
					p.warm_roll += 1
				if r != Judge.Hit.ROLL:
					p.balloon += 1
				if r == Judge.Hit.POP:
					p.pops += 1
			_cmp_cache(j, p, "hit %.4f" % inputs[k][0])
			k += 1
		j.update(t)
		_cmp_cache(j, p, "update %.4f" % t)


## 一首：先照自動分岐打到 60%，seek 跳到 80% 打一段、再 seek 回 30% 打完；有分岐再手動換線打一段
func _cache_run(c: TjaChart.Course, dt: float, p: CacheProbe) -> void:
	var j := Judge.new(c)
	p.rev = -1  # 新的 Judge 的 revision 從 0 起：換譜不算換線
	var inputs := _cache_inputs(c)
	var t0 := c.master().notes[0].time - 1.0
	var t1 := 0.0
	for key: String in c.paths:
		for n: TjaChart.Note in c.paths[key].notes:
			t1 = maxf(t1, n.end_time if n.type >= 5 else n.time)
	t1 += 1.0
	var at := func(x: float) -> float: return t0 + (t1 - t0) * x
	_cache_drive(j, inputs, t0, at.call(0.6), dt, p)
	var plan := j.seek(at.call(0.8))
	p.seeks += 1
	_cmp_cache(j, p, "seek→0.8")
	_cache_drive(j, inputs, plan.bar_time - 1e-6, at.call(0.9), dt, p)
	plan = j.seek(at.call(0.3))
	p.seeks += 1
	_cmp_cache(j, p, "seek→0.3")
	_cache_drive(j, inputs, plan.bar_time - 1e-6, at.call(0.7), dt, p)
	if c.paths.size() > 1:
		j.request_path("E" if j.current_path(at.call(0.7)) != "E" else "M", at.call(0.7))
		_cmp_cache(j, p, "request_path")
	_cache_drive(j, inputs, at.call(0.7), t1, dt, p)


const SUMMARY_CHARTS := ["plain", "branch_play", "balloon_roll", "delay_negative", "branch_balloon", "bars_gogo"]


func test_perfect_play_matches_note_order() -> void:
	# 全良（含分歧譜）：照登記順序與照音符順序沒有差別（同 test_judge.gd 的 `test_perfect_play_matches_note_order` 的驅動）。每張自寫譜的每個難度都跑
	# delay_negative 不在內：負的 #DELAY 讓小節 1 的音符時間早於小節 0 的後半，playlist 的音符順序不是時間順序，
	# 「依登記（事件時間）順序」與「依音符順序」本來就會不同（實跑：欄 4 連段 8 vs 11），這條比的前提（音符順序＝時間順序）不成立。
	var charts := SUMMARY_CHARTS.filter(func(f: String) -> bool: return f != "delay_negative")
	var checked := 0
	for f in charts:
		var chart := _chart(f)
		for name: String in chart.courses:
			var j := Judge.new(chart.courses[name])
			var i := 0
			while i < j.playlist.notes.size():
				var n := j.playlist.notes[i]
				j.update(n.time)
				if i >= j.playlist.notes.size():
					break  # 換線後這條比較短
				n = j.playlist.notes[i]  # update 可能換線
				if n.type >= 1 and n.type <= 4:
					j.hit(n.time, Judge.DON if n.type == 1 or n.type == 3 else Judge.KA)
				i += 1
			j.update(1e9)
			assert_eq(_diff(_fields(j.summary()), _note_order_fields(j)), "", "%s %s" % [f, name])
			checked += 1
	assert_eq(checked, charts.size(), "每張譜只有 Oni 一個難度")


func test_summary_cache_matches_recompute_on_public_charts() -> void:
	# 同 test_judge.gd 的 test_summary_cache_matches_recompute_on_fixtures：快取路徑與從頭重算逐欄相同；
	# 分歧（branch_play、branch_balloon）、氣球與黃條（balloon_roll、branch_balloon）、負的 DELAY（delay_negative）、多種 update() 節奏
	var p := CacheProbe.new()
	var runs := 0
	for run: Array in [["plain", 0.05], ["branch_play", 0.037], ["balloon_roll", 0.1], ["delay_negative", 0.05],
			["branch_balloon", 0.037], ["bars_gogo", 0.1]]:
		_cache_run(_chart(run[0]).courses["oni"], run[1], p)
		runs += 1
	assert_eq(p.first_diff, "", "快取路徑與重算逐欄相同")
	gut.p("runs %d checks %d warm roll %d balloon %d pops %d switches %d seeks %d" % [
			runs, p.checks, p.warm_roll, p.balloon, p.pops, p.switches, p.seeks])
	assert_gt(p.warm_roll, 0, "前提：快取熱著時打了連打／氣球（走到改一欄的路徑）")
	assert_gt(p.pops, 0, "前提：氣球打破過")
	assert_gt(p.switches, 0, "前提：有換過線（手動或自動分歧）")


func test_ok_counts_half_in_branch_condition() -> void:
	# BranchEvaluator.choose(bp, 良, 可, 不可, 連打)（src/play/branch_evaluator.gd:6；引數順序同 test_playlist.gd:77-85 的 choose(bp, 0, 2, 2, 0)）。
	# 輸入 良 1、可 2、不可 1：(1 + 0.5×2)/(1+2+1) = 2/4 = 50% → 剛好 ≥ e 50 → E。
	# 可的權重若是 0：1/4 = 25% → N（這條就會變紅）；權重 1：3/4 = 75% → 仍是 E，分不出 0.5 與 1.0，
	# 所以另把 e 提到 60：0.5 → 50% < 60 → N，權重 1 → 75% ≥ 60 → E（這條分得出 0.5 與 1）。
	# 另外 test_one_ok_before_eval_point_lands_on_expert（3 良 1 可）也分得出 0.5 與 1：0.5 → 87.5% → E；權重 1 → 100% ≥ m 90 → M。
	var bp := TjaChart.BranchPoint.new()
	bp.kind = "p"
	bp.e = 50.0
	bp.m = 90.0
	assert_eq(BranchEvaluator.choose(bp, 1, 2, 1, 0), "E", "50% 剛好是 E")
	bp.e = 60.0
	assert_eq(BranchEvaluator.choose(bp, 1, 2, 1, 0), "N", "e=60：50% 到不了 E")
