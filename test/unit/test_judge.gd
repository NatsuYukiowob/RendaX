extends GutTest

# 私有夾具的特徵（只寫特徵；依各測試檔實際用到的）：
#   chart_g＝只有 hard、有負的 #DELAY 與大量 BPMCHANGE
#   chart_a＝6 個分岐（p,80,80）與 6 個 #SECTION、有 BALLOONNOR/EXP/MAS、OFFSET -1.717
#   chart_c＝1 個分岐（p,50,90）與 #SECTION，另有 BPMCHANGE／SCROLL／MEASURE，BALLOON 有多組，Normal／Easy 另有音符 9
#   chart_e＝1 個連打量分岐（r,1,2）
#   chart_h＝各難度的 BALLOON: 標頭是空的、譜面沒有氣球音符（7／9），大量 BPMCHANGE／SCROLL
#   chart_d＝oni、BPM 220 的一局，重播腳本 chart_d-oni.json 是同一局

# BPM 60：音符在 0,1,2,3 秒
const FOUR := "BPM:60\nCOURSE:%s\nLEVEL:10\n#START\n1212,\n#END\n"


func _judge(text: String, course := "oni") -> Judge:
	return Judge.new(TjaParser.parse(text).courses[course])


func test_windows_oni() -> void:
	var j := _judge(FOUR % "Oni")
	assert_eq(j.hit(0.025, Judge.DON), Judge.Hit.GOOD)
	assert_eq(j.hit(1.075, Judge.KA), Judge.Hit.OK)
	assert_eq(j.hit(1.9, Judge.DON), Judge.Hit.BAD)       # -100ms
	assert_eq(j.hit(2.89, Judge.KA), Judge.Hit.EMPTY)     # -110ms，窗外
	j.update(3.2)
	assert_eq(j.result_of(j.playlist.notes[3]), Judge.Res.BAD)


func test_windows_easy() -> void:
	var j := _judge(FOUR % "Easy", "easy")
	assert_eq(j.hit(0.041, Judge.DON), Judge.Hit.GOOD)
	assert_eq(j.hit(1.1, Judge.KA), Judge.Hit.OK)   # 1.108 浮點會超窗，取 100ms
	assert_eq(j.hit(2.125, Judge.DON), Judge.Hit.BAD)


func test_speed_uses_real_time() -> void:
	var j := _judge(FOUR % "Oni")
	j.speed = 0.5
	assert_eq(j.hit(0.020, Judge.DON), Judge.Hit.OK)       # 真實 40ms
	assert_eq(j.hit(1.012, Judge.KA), Judge.Hit.GOOD)      # 真實 24ms


func test_wrong_color_is_empty() -> void:
	var j := _judge(FOUR % "Oni")
	assert_eq(j.hit(0.0, Judge.KA), Judge.Hit.EMPTY)
	assert_eq(j.result_of(j.playlist.notes[0]), Judge.Res.NONE)


func test_hit_note_inside_roll_has_priority() -> void:
	var j := _judge("BPM:60\nCOURSE:Oni\n#START\n5010,\n8000,\n#END\n")
	assert_eq(j.hit(0.5, Judge.KA), Judge.Hit.ROLL)
	assert_eq(j.hit(2.0, Judge.DON), Judge.Hit.GOOD)
	assert_eq(j.hit(2.5, Judge.DON), Judge.Hit.ROLL)
	assert_eq(j.summary().roll_hits, 2)


func test_balloon_don_only_and_pop() -> void:
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:3\n#START\n7008,\n#END\n")
	assert_eq(j.hit(0.1, Judge.KA), Judge.Hit.EMPTY)
	assert_eq(j.hit(0.2, Judge.DON), Judge.Hit.BALLOON)
	assert_eq(j.hit(0.3, Judge.DON), Judge.Hit.BALLOON)
	assert_eq(j.hit(0.4, Judge.DON), Judge.Hit.POP)
	assert_eq(j.hit(0.5, Judge.DON), Judge.Hit.EMPTY)
	assert_eq(j.summary().roll_hits, 3)
	assert_eq(j.summary().score, 300)


func test_balloon_without_count_pops_on_first_don() -> void:
	# #BALLOON 數量不足 → balloon 0（parser 照原樣）：判定當成需要 1 下
	var j := _judge("BPM:60\nCOURSE:Oni\n#START\n7008,\n#END\n")
	var n := j.playlist.notes[0]
	assert_eq(n.balloon, 0, "前提")
	assert_eq(Rules.balloon_need(n), 1)
	assert_eq(j.hit(0.1, Judge.KA), Judge.Hit.EMPTY, "咔不算")
	assert_eq(j.hit(0.2, Judge.DON), Judge.Hit.POP)
	assert_almost_eq(j.popped_at(n), 0.2, 1e-9)
	assert_eq(j.hit(0.3, Judge.DON), Judge.Hit.EMPTY, "破了不再計")
	assert_eq(j.summary().roll_hits, 1)
	assert_eq(j.summary().score, 100)


func test_balloon_records_pop_time() -> void:
	# 氣球炸開的動畫從打破那一下起算（畫面要知道是哪一刻）
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:2\n#START\n7008,\n#END\n")
	var n := j.playlist.notes[0]
	assert_lt(j.popped_at(n), 0.0, "還沒打破")
	j.hit(0.2, Judge.DON)
	assert_lt(j.popped_at(n), 0.0, "打了一下還沒破")
	j.hit(0.45, Judge.DON)
	assert_almost_eq(j.popped_at(n), 0.45, 1e-9)
	j.hit(0.6, Judge.DON)
	assert_almost_eq(j.popped_at(n), 0.45, 1e-9, "破了之後再打不改時間")


func test_summary_score_combo_gauge_crown() -> void:
	# 10 顆（0–7、8、10 秒）、LEVEL 8 → 良 +14.28（100/7 截兩位）、不可 −8.925；真打 良 100000、可 50000
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:8\n#START\n1111,\n1111,\n11,\n#END\n")
	for i in 8:
		j.hit(float(i), Judge.DON)
	j.hit(8.05, Judge.DON)   # 可
	j.update(20.0)           # 第 10 顆不可
	var s := j.summary()
	assert_eq([s.good, s.ok, s.bad, s.combo, s.max_combo], [8, 1, 1, 0, 9])
	assert_eq(s.score, 8 * 100000 + 50000)
	assert_eq(s.gauge, 100.0 - 0.625 * 14.28)   # 夾在 100 後扣 → 91.075
	assert_true(s.cleared)
	assert_eq(s.crown, "clear")


func test_crowns() -> void:
	var j := _judge(FOUR % "Oni")
	for i in 4:
		j.hit(float(i), Judge.DON if i % 2 == 0 else Judge.KA)
	assert_eq(j.summary().crown, "perfect")
	var k := _judge(FOUR % "Oni")
	k.hit(0.0, Judge.DON)
	k.hit(1.05, Judge.KA)
	k.hit(2.0, Judge.DON)
	k.hit(3.0, Judge.KA)
	assert_eq(k.summary().crown, "fc")


# ---- 連段與魂槽照登記順序：命中在打的那一刻、放過去的不可在不可窗到期那一刻 ----

# BPM 60、一小節 64 格（每格 0.0625 秒）：咚 0、咔 0.0625、咚 0.125
const REORDER := "BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n121%s,\n#END\n"


func _fields(s: Judge.Summary) -> Array:
	return [s.score, s.good, s.ok, s.bad, s.combo, s.max_combo, s.roll_hits, s.gauge, s.cleared, s.crown]


func test_combo_follows_event_order_miss_then_hit() -> void:
	# 咔漏打、咚在咔的不可窗到期（0.0625＋0.108＝0.1705）之前打中：遊戲先登記命中（連段 2）、窗到期才斷連
	var j := _judge(REORDER % "0".repeat(61))
	var seq := []
	j.hit(0.0, Judge.DON)
	seq.append(j.summary().combo)
	j.hit(0.125, Judge.DON)
	seq.append(j.summary().combo)
	j.update(0.2)
	seq.append(j.summary().combo)
	assert_eq(seq, [1, 2, 0], "命中先算、窗到期才斷連（照音符順序會是最後 1）")
	assert_eq(j.summary().max_combo, 2)
	# 魂槽也照登記順序逐筆夾：良 良 不可（−2 良）→ 0；照音符順序是 良、不可（夾到 0）、良 → 1 良
	assert_almost_eq(j.summary().gauge, 0.0, 1e-9)


func test_hit_registered_at_press_time_not_note_time() -> void:
	# 咚(0)漏打、咔(0.0625)在 0.135 才按（可）。咚的不可窗 0.108 先到期 → 不可、再命中 → 連段 1。
	# 若命中登記在音符時間 0.0625，會排在不可（0.108）前面 → 最後連段 0
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n12%s,\n#END\n" % "0".repeat(62))
	j.update(0.0)
	assert_eq(j.hit(0.135, Judge.KA), Judge.Hit.OK)
	j.update(1.0)
	var s := j.summary()
	assert_eq([s.combo, s.max_combo, s.ok, s.bad], [1, 1, 1, 1])


func test_gauge_clamped_at_zero_per_event() -> void:
	# 第一顆漏打（不可）、第二顆打良：不可先把魂槽夾在 0，再加三個良步長（約 99.99）。沒有逐筆夾下限會是 3 良 − 0.625 良（約 79.2）
	var j := _judge(FOUR % "Oni")
	j.update(0.5)
	j.hit(1.0, Judge.KA)
	j.hit(2.0, Judge.DON)
	j.hit(3.0, Judge.KA)
	j.update(5.0)
	var s := j.summary()
	assert_eq([s.good, s.bad], [3, 1], "前提")
	assert_almost_eq(s.gauge, Rules.gauge_steps(10, 4)[0] * 3, 1e-6)


func test_expiry_registered_with_speed() -> void:
	# speed 0.5：咔(0.0625)的不可窗到期在 0.0625＋0.054＝0.1165（不是 0.1705）。
	# 0.125 的咚晚於到期 → 先不可（斷連）、後命中 → 最後連段 1；忽略 speed 會排成 命中、不可 → 0
	var j := _judge(REORDER % "0".repeat(61))
	j.speed = 0.5
	j.hit(0.0, Judge.DON)
	j.hit(0.125, Judge.DON)
	j.update(0.5)
	assert_eq(j.summary().combo, 1)
	assert_eq(j.summary().max_combo, 1)


## 0／0.125／0.29（可）／0.5 打咚，0.0625、0.3125 的咔漏打；第二小節 4、5、7 秒打、6 秒漏。
## 每個漏打的窗到期（0.1705、0.4205、6.108）都夾在兩下之間
func _cadence_chart() -> Judge:
	return _judge("BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n121012001%s,\n1111,\n#END\n" % "0".repeat(55))


const CADENCE_HITS := [0.0, 0.125, 0.29, 0.5, 4.0, 5.0, 7.0]


## 每 dt 一幀：先送 (上一幀, t] 的打擊（用打擊自己的時間），再 update(t)（同 PlaySession.tick_at）
func _drive(j: Judge, dt: float) -> void:
	var k := 0
	var f := 0
	while true:
		var t := -1.0 + f * dt
		while k < CADENCE_HITS.size() and CADENCE_HITS[k] <= t:
			j.hit(CADENCE_HITS[k], Judge.DON)
			k += 1
		j.update(t)
		if t > 10.0:
			break
		f += 1


func test_event_order_independent_of_call_cadence() -> void:
	var every_1ms := _cadence_chart()
	_drive(every_1ms, 0.001)
	var every_50ms := _cadence_chart()
	_drive(every_50ms, 0.05)
	var hits_only := _cadence_chart()  # 中間不 update：漏打全由下一次 hit() 內的 update 補判
	for t: float in CADENCE_HITS:
		hits_only.hit(t, Judge.DON)
	hits_only.update(10.0)
	var want := _fields(every_1ms.summary())
	assert_eq(want.slice(1, 6), [6, 1, 3, 1, 3], "前提：良 6 可 1 不可 3、最後連段 1、最大 3")
	assert_eq(_fields(every_50ms.summary()), want)
	assert_eq(_fields(hits_only.summary()), want)


func test_late_hit_after_update_still_counts_in_time_order() -> void:
	# 觸控的時間戳可能早於這一幀：update(0.2) 已經把咔放過去，之後才送 0.125 的咚。
	# 照呼叫順序會是 咚 不可 咚（最後 1、最大 1）；照時間是 咚 咚 不可（最後 0、最大 2）
	var j := _judge(REORDER % "0".repeat(61))
	j.hit(0.0, Judge.DON)
	j.update(0.2)
	assert_eq(j.result_of(j.playlist.notes[1]), Judge.Res.BAD, "前提：咔已登記不可")
	assert_eq(j.hit(0.125, Judge.DON), Judge.Hit.GOOD, "前提：0.125 的咚還在窗內")
	assert_eq([j.summary().combo, j.summary().max_combo], [0, 2])


func test_same_time_hit_counts_before_window_expiry() -> void:
	# 平手：打擊剛好落在另一顆的不可窗到期那一刻 → 命中先算（那一刻還沒放過去：_judge_misses 是嚴格 >）
	var j := _judge(REORDER % "0".repeat(61))
	var expiry: float = j.playlist.notes[1].time + Rules.windows("oni")[2] * j.speed
	j.hit(0.0, Judge.DON)
	assert_eq(j.hit(expiry, Judge.DON), Judge.Hit.OK, "前提：0.125 的咚在這一刻是可")
	j.update(1.0)
	assert_eq([j.summary().combo, j.summary().max_combo], [0, 2], "同一刻：命中在前、窗到期在後")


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


func test_perfect_play_matches_note_order() -> void:
	# 全良（含分岐譜）：照登記順序與照音符順序沒有差別
	if PrivateFixtures.missing(self, "tja/chart_g.tja") or PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja") or PrivateFixtures.missing(self, "tja/chart_h.tja"):
		return
	var checked := 0
	for f in ["chart_g", "chart_a", "chart_c", "chart_e", "chart_h"]:
		var chart := TjaParser.load_file(PrivateFixtures.path("tja/%s.tja" % f))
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
			var d := _diff(_fields(j.summary()), _note_order_fields(j))
			assert_eq(d, "", "%s %s" % [f, name])
			checked += 1
	assert_gt(checked, 10)


const CHART_D_TJA := "tja/chart_d.tja"
const FIXTURE := "replay/chart_d-oni.json"


func test_fixture_replay_event_order() -> void:
	# 重播腳本（真人打法）：有一顆漏打、下一顆在它的窗到期前打中。
	# 那之前每一幀新舊逐欄相同；之後連段照記錄（最大連段見記錄檔的 max_combo）
	if PrivateFixtures.missing(self, CHART_D_TJA) or PrivateFixtures.missing(self, FIXTURE) or PrivateFixtures.missing(self, "result/src.json") or PrivateFixtures.missing(self, "expected.json"):
		return
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(TjaParser.load_file(PrivateFixtures.path(CHART_D_TJA)), "oni", "/nonexistent-song", SkinLoader.new("/nonexistent-skin"), true), OK)
	s.replay = Replay.load_file(PrivateFixtures.path(FIXTURE))
	var first_diff := INF
	var pin: Dictionary = PrivateFixtures.expected()["run"]
	var combo_probe := -1
	var video_offset: float = PrivateFixtures.expected()["video_offset"]
	var clear_frame := -1  # 幀（譜面秒＋video_offset）×60
	var full_frame := -1
	var gauge_probe := -1.0
	var last := -1
	var cache := CacheProbe.new()  # summary() 的快取與從頭重算逐欄相同
	var seen: Judge.Summary = null
	var roll_only := 0  # 只多了連打打數（判定數沒變）的幀：快取在上一幀已熱，走改一欄的路徑
	var prev: Array = []
	var k := 1
	while s.start_time + k / 60.0 <= s.duration() + 1.0:
		var t := s.start_time + k / 60.0
		s.tick_at(t)
		# 快取換了（重算或改了一欄）的幀才比：沒換的幀回的是已經比過的那份（每幀都比要多 10 秒）
		if s.judge._summary != seen or k % 60 == 0:
			_cmp_cache(s.judge, cache, "frame %d" % k)
			seen = s.judge._summary
		var f := _fields(s.judge.summary())
		if not prev.is_empty() and f[6] > prev[6] and f.slice(1, 4) == prev.slice(1, 4):
			roll_only += 1
		prev = f
		if combo_probe < 0 and t >= float(pin["combo_probe_time"]):
			combo_probe = s.judge.summary().combo
		var sm := s.judge.summary()
		var vf := roundi((t + video_offset) * 60.0)
		if gauge_probe < 0.0 and vf >= roundi(float(pin["gauge_probe_time"]) * 60.0):
			gauge_probe = sm.gauge
		if clear_frame < 0 and sm.cleared:
			clear_frame = vf
		if full_frame < 0 and sm.gauge >= 100.0:
			full_frame = vf
		var key := sm.good * 1000000 + sm.ok * 1000 + sm.bad
		if key != last and first_diff == INF:
			last = key
			if _diff(_fields(sm), _note_order_fields(s.judge)) != "":
				first_diff = t
		k += 1
	var sm := s.judge.summary()
	var rec := PrivateFixtures.result("src")
	assert_eq([sm.good, sm.ok, sm.bad, sm.roll_hits, sm.score], [rec["good"], rec["ok"], rec["bad"], rec["roll_hits"], rec["score"]].map(func(v: Variant) -> int: return int(v)), "判定數與分數不變")
	assert_eq(sm.max_combo, int(rec["max_combo"]), "曲終最大連段")
	assert_eq(combo_probe, int(pin["combo_at_probe"]), "取樣時刻的連段")
	var diff_t := float(pin["first_diff_time"])
	assert_between(first_diff, diff_t, diff_t + 1.0 / 60.0 + 1e-9, "新舊只從漏打那顆的窗到期那一幀起不同")
	# 魂槽（良步長截兩位）：達標、第一次滿魂的幀
	var clear_want := roundi(float(pin["clear_frame_x2"]) / 2.0)
	var full_want := roundi(float(pin["full_gauge_frame_x2"]) / 2.0)
	assert_between(clear_frame, clear_want - 2, clear_want + 2, "達標的幀")
	assert_between(full_frame, full_want - 2, full_want + 2, "第一次滿魂的幀")
	assert_almost_eq(gauge_probe, float(pin["gauge_at_probe"]), 1e-9, "取樣時刻的魂槽（亮 0 格）")
	gut.p("cache checks %d, roll-only frames %d" % [cache.checks, roll_only])
	assert_eq(cache.first_diff, "", "summary() 快取路徑與從頭重算逐欄相同")
	assert_gt(roll_only, 20, "前提：有只多連打打數的幀（走快取改一欄的路徑）")


func test_gauge_reaches_exact_norma_and_full() -> void:
	# 800 顆、LEVEL 10 → 良 0.16。500 良剛好 80、625 良剛好 100：浮點逐筆加會停在 79.999…／99.999…（不達標、不滿）
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n%s#END\n" % "1111111111111111,\n".repeat(50))
	assert_eq(j.playlist.notes.size(), 800, "前提")
	for i in 500:
		j.hit(i * 0.25, Judge.DON)
	assert_eq(j.summary().gauge, 80.0)
	assert_true(j.summary().cleared)
	for i in range(500, 625):
		j.hit(i * 0.25, Judge.DON)
	assert_eq(j.summary().gauge, 100.0)


# ---- summary() 的快取：連打／氣球一下只改打數與分數，其餘照舊重算。快取路徑必須跟從頭重算逐欄相同 ----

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


func test_summary_cache_matches_recompute_on_fixtures() -> void:
	# 分岐（chart_a 6 個、chart_c 1 個）、BALLOON: 標頭是空的（chart_h，譜面沒有氣球音符）、多種 update() 節奏
	if PrivateFixtures.missing(self, "tja/chart_a.tja") or PrivateFixtures.missing(self, "tja/chart_c.tja") or PrivateFixtures.missing(self, "tja/chart_h.tja") or PrivateFixtures.missing(self, "tja/chart_e.tja"):
		return
	var p := CacheProbe.new()
	var runs := 0
	# 每張譜一種節奏（每次 update 都從頭重算一次比，全部 60fps 要近一分鐘）：每 0.05、0.037（跟拍子不同步）、0.1 秒；
	# 60fps 由重播那條（test_fixture_replay_event_order）比
	for run: Array in [["chart_a", 0.05], ["chart_c", 0.037], ["chart_h", 0.1], ["chart_e", 0.1]]:
		var chart := TjaParser.load_file(PrivateFixtures.path("tja/%s.tja" % run[0]))
		_cache_run(chart.courses["oni"], run[1], p)
		runs += 1
	assert_eq(p.first_diff, "", "快取路徑與重算逐欄相同")
	gut.p("runs %d checks %d warm roll %d balloon %d pops %d switches %d seeks %d" % [
			runs, p.checks, p.warm_roll, p.balloon, p.pops, p.switches, p.seeks])
	assert_gt(p.warm_roll, 300, "前提：快取熱著時打了連打／氣球（走到改一欄的路徑）")
	assert_gt(p.pops, 5, "前提：氣球打破過")
	assert_gt(p.switches, 3, "前提：除了 3 次手動換線，自動分岐也換過線")



func test_roll_hit_leaves_earlier_summary_unchanged() -> void:
	# 連打改快取時換一份新的：上一份 summary() 的值不跟著變（事件與加分字拿兩份的差）
	var j := _judge("BPM:60\nCOURSE:Oni\nBALLOON:2\n#START\n1500,\n8000,\n7008,\n#END\n")
	j.hit(0.0, Judge.DON)
	var before := j.summary()
	assert_eq(j.hit(1.5, Judge.KA), Judge.Hit.ROLL)
	var mid := j.summary()
	assert_eq(j.hit(8.2, Judge.DON), Judge.Hit.BALLOON)
	var after := j.summary()
	assert_eq([before.roll_hits, before.score, mid.roll_hits, mid.score, after.roll_hits, after.score],
			[0, j.summary().score - 2 * Rules.ROLL_POINTS, 1, j.summary().score - Rules.ROLL_POINTS, 2, j.summary().score])
	assert_eq(_fields(mid).slice(1, 6), _fields(before).slice(1, 6), "判定數、連段不變")


func test_roll_hit_after_outside_path_switch_recomputes() -> void:
	# 有人直接換 playlist（測試會）之後的連打：不能把打數疊在舊路線的結果上（改前連打一下就整個重算）
	var j := _judge("BPM:60\nCOURSE:Oni\n#START\n#BRANCHSTART p,0,0\n#N\n1111,\n0,\n#E\n1111,\n0,\n#M\n0,\n5008,\n#BRANCHEND\n#END\n")
	j.frozen = true  # 不自動分岐：留在 N
	for i in 4:
		j.hit(float(i), Judge.DON)
	assert_eq(j.summary().good, 4, "前提：N 打了 4 個良")
	j.playlist.switch("M", -INF)
	assert_eq(j.hit(4.5, Judge.DON), Judge.Hit.ROLL, "前提：換到 M 的黃條上")
	var cached := _fields(j.summary())
	j._summary = null
	assert_eq(cached, _fields(j.summary()), "M 上沒有打擊音符：良 0")


func test_summary_cache_dropped_on_path_switch() -> void:
	# 換線把已判定的舊路線音符換掉時，summary() 要跟著變。換線後 M 沒有新的登記（只有黃條），快取只能靠換線那一步丟掉。
	# 自動：r 分岐的結算延到黃條結束（3.9375），在那之前就打了 N 在分岐點（4.0）的那顆，summary() 之後才結算換到 M
	var auto := _judge("BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n5%s8,\n#BRANCHSTART r,0,0\n#N\n1,\n#E\n1,\n#M\n5008,\n#BRANCHEND\n#END\n" % "0".repeat(62))
	assert_eq(auto.hit(3.9, Judge.DON), Judge.Hit.BAD, "前提：打到 N 在 4.0 的那顆")
	assert_eq(auto.summary().bad, 1)
	auto.update(4.5)
	assert_eq(auto.current_path(4.0), "M", "前提：結算換到 M")
	var p := CacheProbe.new()
	_cmp_cache(auto, p, "自動分岐")
	assert_eq(p.first_diff, "")
	assert_eq(auto.summary().bad, 0, "N 的那顆不在 M 上")
	# 手動：request_path 換到已經放過去的小節（N 的 4–7 秒已判不可）
	var manual := _judge("BPM:60\nCOURSE:Oni\nLEVEL:10\n#START\n1111,\n#BRANCHSTART p,0,0\n#N\n1111,\n#E\n1111,\n#M\n5008,\n#BRANCHEND\n#END\n")
	manual.frozen = true
	manual.update(10.0)
	assert_eq(manual.summary().bad, 8, "前提：N 全部不可")
	manual.request_path("M", 0.5)
	_cmp_cache(manual, p, "request_path")
	assert_eq(p.first_diff, "")
	assert_eq(manual.summary().bad, 4, "只剩共同的 4 顆")
