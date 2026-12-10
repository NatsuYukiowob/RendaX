class_name Judge
extends RefCounted
## 判定、連打、氣球、真打計分、魂槽、王冠。時間一律是譜面秒；判定誤差換成真實秒（÷speed）再比判定窗。
## 每顆音符的結果存在以 Note 為 key 的 Dictionary；summary() 每次從 playlist 重算（seek、A-B 循環、分岐換線都不用另外修正）。
##
## 連段與魂槽照「登記順序」累加：
## 命中與打出的不可在打的那一刻登記，放過去的不可在那顆的不可窗到期那一刻（音符時間＋不可窗）登記。
## 「漏打一顆、緊接著在它的窗到期前打中下一顆」時是先命中（連段續上）、後斷連，不是照音符順序。
## 登記時刻只由輸入的時間決定，跟 update() 的呼叫節奏無關；分岐結算也是：結算時刻 ev 只數登記時刻在 ev 之前的
## 良／可／不可與連打打數（update() 結算前只補判到 ev），等於 update() 無限密時的結果，一幀跨過不可窗到期時刻也不影響路線。
## 分岐結算的平手：登記時刻剛好等於 ev 的不算——ev 那一刻的打擊是先結算後登記（hit() 先 update），
## 不可窗剛好在 ev 到期的那顆那一刻還沒放過去（_judge_misses 是嚴格 >）。
## 同一刻的平手：打擊在前、窗到期在後（那一刻還沒放過去：_judge_misses 是嚴格 >），再平手照 playlist 順序。

enum Res { NONE, GOOD, OK, BAD, SKIPPED }
enum Hit { EMPTY, GOOD, OK, BAD, ROLL, BALLOON, POP }

const DON := 0
const KA := 1
## 魂槽在 summary() 裡用整數累加，單位 1e-5 %：步長是 0.01 的倍數再 ×½ 或 ×0.625，都是這個單位的整數倍。
## 浮點逐筆加 0.16 五百次是 79.999…（該達標卻沒達標），整數加才會剛好 80
const GAUGE_UNITS := 100000

var course: TjaChart.Course
var playlist: Playlist
var speed: float = 1.0
var practice: bool = false
var frozen: bool = false  # 練習模式：分岐凍結，只接受 request_path

var _win: PackedFloat64Array
var _res := {}  # Note → Res
var _hits := {}  # 黃條／氣球 Note → 已計入打數
var _pop_at := {}  # 氣球 Note → 打破那一下的譜面時間（畫面的炸開動畫從這裡起算）
var _reg := {}  # 已判定的打擊 Note → [登記時刻, 0 打擊／1 窗到期]（summary() 的累加順序）
var _note_path := {}  # Note → 路線
var _steps := {}  # 路線 → 魂槽 [良, 可, 不可]（GAUGE_UNITS 的整數）
var _good_pts: int
var _ok_pts: int
var _miss_cursor := 0
var _bp_next := 0  # 下一個尚未結算的分岐點
var _summary: Summary = null  # summary() 的快取：登記順序會變的地方（_mark、seek、換線）丟掉；連打／氣球一下只改打數與分數（_count_roll_hit）
var _summary_rev := -1  # 建快取時的 playlist.revision：外面直接換線（測試會）時連打不能疊在舊路線的結果上


class Summary:
	var score: int = 0
	var good: int = 0
	var ok: int = 0
	var bad: int = 0
	var combo: int = 0
	var max_combo: int = 0
	var roll_hits: int = 0
	var gauge: float = 0.0
	var cleared: bool = false
	var crown: String = ""


class SeekPlan:
	var bar_time: float = 0.0  # T：從這小節起判定
	var start_time: float = 0.0  # 預備拍起點（時鐘從這裡起跑；音樂從這裡對應的音訊位置＋輸出延遲開播，見 PlaySession.tick）


func _init(c: TjaChart.Course) -> void:
	course = c
	playlist = Playlist.new(c)
	_win = Rules.windows(c.name)
	_good_pts = Rules.shinuchi_good(c.master())
	_ok_pts = Rules.shinuchi_ok(_good_pts)
	for key: String in c.paths:
		var path: TjaChart.Path = c.paths[key]
		var steps := Rules.gauge_steps(c.level, c.hit_count(path))
		# 前提：步長是 1e-5 的整數倍（良截兩位、可＝良/2、不可＝−0.625×良），所以 roundi 是精確的
		_steps[key] = PackedInt64Array([roundi(steps[0] * GAUGE_UNITS), roundi(steps[1] * GAUGE_UNITS), roundi(steps[2] * GAUGE_UNITS)])
		for n in path.notes:
			_note_path[n] = key


func hit(t: float, kind: int) -> int:
	# 同一幀可能先處理輸入、後 update：先把到期的漏打與分岐結算做完，打擊才會落在正確路線
	update(t)
	var w_bad := _win[2] * speed
	var notes := playlist.notes
	for i in range(playlist.index_at(t - w_bad), notes.size()):
		var n := notes[i]
		if n.time > t + w_bad:
			break
		if n.type < 1 or n.type > 4 or _res.get(n, Res.NONE) != Res.NONE:
			continue
		if (kind == DON) != (n.type == 1 or n.type == 3):
			continue  # 打錯顏色當空打，繼續找窗內下一顆
		var err := absf(t - n.time) / speed
		var r := Res.GOOD if err <= _win[0] else (Res.OK if err <= _win[1] else Res.BAD)
		_mark(n, r, t, 0)
		return [Hit.EMPTY, Hit.GOOD, Hit.OK, Hit.BAD][r]
	return _hit_roll(t, kind)


## 補判漏打；正常模式下結算時刻已到的分岐點。
## 結算前只補判到結算時刻 ev（等於剛好在 ev 呼叫一次 update），t 之前的其餘漏打結算完才補 → 一幀跨過幾個不可窗都不影響路線
func update(t: float) -> void:
	var bps := course.branch_points
	while not frozen and _bp_next < bps.size():
		var bp := bps[_bp_next]
		var ev := _eval_time(_bp_next)
		if t < ev:
			break
		_judge_misses(ev)
		_evaluate(bp, ev)
		_bp_next += 1
		# 換路線後 bp.time 之後是新音符，從那裡重新補判
		_miss_cursor = mini(_miss_cursor, playlist.index_at(bp.time))
	_judge_misses(t)


## 練習模式手動切換：下一小節起改走 key，並凍結自動分岐
func request_path(key: String, t: float) -> void:
	practice = true
	frozen = true
	var at := playlist.next_bar_after(t)
	playlist.switch(key, at)
	_miss_cursor = mini(_miss_cursor, playlist.index_at(at))
	_summary = null


## 對齊到 t 所在小節起點 T：T 之前跳過、之後重置；預備拍從前一小節起播。
## 小節時間可能因負 #DELAY 倒退，所以用索引選小節，預備拍不晚於 T。
func seek(t: float) -> SeekPlan:
	practice = true
	frozen = true
	var bars := playlist.bars
	var i := 0
	for k in bars.size():
		if bars[k].time <= t:
			i = k
	var plan := SeekPlan.new()
	plan.bar_time = bars[i].time if not bars.is_empty() else t
	if i > 0 and bars[i - 1].time < plan.bar_time:
		plan.start_time = bars[i - 1].time
	else:
		var bpm := absf(bars[i].bpm) if not bars.is_empty() else 0.0
		plan.start_time = plan.bar_time - 240.0 / (bpm if bpm > 0.0 else 120.0)
	for n in playlist.notes:
		_hits.erase(n)
		_pop_at.erase(n)
		_reg.erase(n)
		if n.time < plan.bar_time:
			_res[n] = Res.SKIPPED
		else:
			_res.erase(n)
	_miss_cursor = playlist.index_at(plan.bar_time)
	_summary = null
	return plan


func current_path(t: float) -> String:
	return playlist.path_at(t)


func _judge_misses(t: float) -> void:
	var w_bad := _win[2] * speed
	var notes := playlist.notes
	while _miss_cursor < notes.size() and t - notes[_miss_cursor].time > w_bad:
		var n := notes[_miss_cursor]
		if n.type >= 1 and n.type <= 4 and _res.get(n, Res.NONE) == Res.NONE:
			_mark(n, Res.BAD, n.time + w_bad, 1)  # 登記在窗到期那一刻，不是這次 update 的 t
		_miss_cursor += 1


func result_of(n: TjaChart.Note) -> int:
	return _res.get(n, Res.NONE)


func roll_hits_of(n: TjaChart.Note) -> int:
	return _hits.get(n, 0)


## 打擊音符被打到那一下的譜面時間（RunRecord 轉重播檔的 dt 用）；沒被打到（還沒判、漏打放過去的）回 NAN
func hit_time_of(n: TjaChart.Note) -> float:
	var reg: Array = _reg.get(n, [])
	return reg[0] if not reg.is_empty() and reg[1] == 0 else NAN


## 氣球打破的譜面時間；還沒破（或不是氣球）回 -1
func popped_at(n: TjaChart.Note) -> float:
	return _pop_at.get(n, -1.0)


func summary() -> Summary:
	if _summary:
		return _summary
	var s := Summary.new()
	var open := false
	var gauge := 0  # GAUGE_UNITS
	# 已判定的打擊音符照登記順序排：先照音符順序收，再穩定排序（插入排序）。登記時刻跟音符時間只差在
	# 不可窗內，幾乎已經排好 → 接近 O(n)；2084 顆的譜重算一次桌面約 4.1ms（改前 2.8ms；sort_custom 是 7.8ms）。
	# 只在登記順序會變時重算（新的登記、seek、換線）；連打／氣球一下不重算（_count_roll_hit）
	var at := PackedFloat64Array()
	var kind := PackedInt32Array()
	var idx := PackedInt32Array()
	var notes := playlist.notes
	for i in notes.size():
		var n := notes[i]
		var r: int = _res.get(n, Res.NONE)
		if n.type >= 5:
			s.roll_hits += _hits.get(n, 0)
		elif r == Res.GOOD or r == Res.OK or r == Res.BAD:
			var reg: Array = _reg[n]
			var k := at.size()
			at.append(reg[0])
			kind.append(reg[1])
			idx.append(i)
			# 平手：打擊（0）在窗到期（1）前；再平手保持音符順序（穩定）
			while k > 0 and (at[k] < at[k - 1] or (at[k] == at[k - 1] and kind[k] < kind[k - 1])):
				var t0 := at[k]
				at[k] = at[k - 1]
				at[k - 1] = t0
				var k0 := kind[k]
				kind[k] = kind[k - 1]
				kind[k - 1] = k0
				var i0 := idx[k]
				idx[k] = idx[k - 1]
				idx[k - 1] = i0
				k -= 1
		else:
			open = true
	for i in idx:
		var n := notes[i]
		var steps: PackedInt64Array = _steps[_note_path.get(n, "N")]
		match _res[n]:
			Res.GOOD:
				s.good += 1
				s.combo += 1
				gauge += steps[0]
			Res.OK:
				s.ok += 1
				s.combo += 1
				gauge += steps[1]
			Res.BAD:
				s.bad += 1
				s.combo = 0
				gauge += steps[2]
		gauge = clampi(gauge, 0, 100 * GAUGE_UNITS)
		s.max_combo = maxi(s.max_combo, s.combo)
	s.gauge = float(gauge) / GAUGE_UNITS
	s.score = s.good * _good_pts + s.ok * _ok_pts + s.roll_hits * Rules.ROLL_POINTS
	s.cleared = s.gauge >= Rules.norma(course.name)
	if open or not s.cleared:
		s.crown = ""
	elif s.bad > 0:
		s.crown = "clear"
	elif s.ok > 0:
		s.crown = "fc"
	else:
		s.crown = "perfect"
	_summary = s
	_summary_rev = playlist.revision
	return s


## 連打／氣球計入一下：登記順序沒變，只有打數與分數變 → 改快取的這兩欄、不整個重排。
## 2021 顆打擊音符的譜（已登記 1509 顆）在連打中「打一下＋summary()」桌面由 3.4ms 降到 0.01ms。
## 換一份新的 Summary、不改舊的：拿著上一份 summary() 的人看到的值不能跟著變（改前每次重算也是新物件）
func _count_roll_hit() -> void:
	if _summary == null or _summary_rev != playlist.revision:
		_summary = null
		return
	var o := _summary
	var s := Summary.new()
	s.score = o.score + Rules.ROLL_POINTS
	s.good = o.good
	s.ok = o.ok
	s.bad = o.bad
	s.combo = o.combo
	s.max_combo = o.max_combo
	s.roll_hits = o.roll_hits + 1
	s.gauge = o.gauge
	s.cleared = o.cleared
	s.crown = o.crown
	_summary = s


## 分岐點前一條小節線；r 條件延到最後一個連打結束（不晚於分岐點）；不早於上一個分岐點
func _eval_time(i: int) -> float:
	var bp := course.branch_points[i]
	var ev := -INF
	for b in playlist.bars:
		if b.time < bp.time:
			ev = b.time
	if bp.kind == "r":
		var end := -INF
		for n in playlist.notes:
			if n.type >= 5 and n.time < bp.time:
				end = maxf(end, n.end_time)
		ev = minf(bp.time, maxf(ev, end))
	if i > 0:
		ev = maxf(ev, course.branch_points[i - 1].time)
	return ev


## 計數窗 [最後一個 #SECTION 小節, ev)；只數已判定的打擊音符與已計入的連打／氣球打數（update() 只補判到 ev 才呼叫，都是 ev 之前登記的）。
## #SECTION 小節剛好在 ev 時先結算、後歸零（每小節 #SECTION＋#BRANCHSTART 的譜面才不會永遠是空窗）
func _evaluate(bp: TjaChart.BranchPoint, ev: float) -> void:
	var reset := -INF
	for b in playlist.bars:
		if b.section and b.time < ev:
			reset = b.time
	var good := 0
	var ok := 0
	var bad := 0
	var rolls := 0
	for n in playlist.notes:
		if n.time < reset or n.time >= ev:
			continue
		if n.type >= 5:
			rolls += _hits.get(n, 0)
			continue
		match _res.get(n, Res.NONE):
			Res.GOOD: good += 1
			Res.OK: ok += 1
			Res.BAD: bad += 1
	playlist.switch(BranchEvaluator.choose(bp, good, ok, bad, rolls), bp.time)
	_summary = null


## 登記時刻 at、kind（0 打擊／1 窗到期）決定 summary() 的累加順序（檔頭的平手規則）
func _mark(n: TjaChart.Note, r: int, at: float, kind: int) -> void:
	_res[n] = r
	_reg[n] = [at, kind]
	_summary = null


## 落在進行中的黃條（任一色）或氣球（只吃咚、打滿 Rules.balloon_need() 下後不再計）
func _hit_roll(t: float, kind: int) -> int:
	var notes := playlist.notes
	var i := playlist.index_at(t + 1e-9) - 1
	while i >= 0:
		var n := notes[i]
		i -= 1
		if n.type < 5 or n.end_time < t or _res.get(n, Res.NONE) == Res.SKIPPED:
			continue
		var count: int = _hits.get(n, 0)
		if n.type == 5 or n.type == 6:
			_hits[n] = count + 1
			_count_roll_hit()
			return Hit.ROLL
		var need := Rules.balloon_need(n)
		if kind != DON or count >= need:
			return Hit.EMPTY
		_hits[n] = count + 1
		_count_roll_hit()
		if count + 1 < need:
			return Hit.BALLOON
		_pop_at[n] = t
		return Hit.POP
	return Hit.EMPTY
