class_name Rules
extends RefCounted
## 判定窗、魂槽、過關線、真打計分的常數（AC 判定窗、魂槽／真打）。
##
## 魂槽步長的良截到小數兩位（往 0 截）：例如良 0.18753 → 0.18、可 0.09、不可 −0.36。
## 可、不可是「先截良、再照比例導出、導出值不再截」：「各自截」會讓不可變 −0.37。
## rate 70.7／70、damage 0.625 的譜面，比例照常見的實作。

const ROLL_POINTS := 100
const BALLOON_POINTS := 100
const ROLL_HITS_PER_SEC := 16.6  # 真打基準分扣除連打／氣球預估打數用
## 成績段位（粋白／粋銅／粋銀／雅金／雅桜／雅紫／極）的門檻：分數對「極スコア」的百分比，由低到高（score_rank()）
const SCORE_RANK_PCTS: Array[int] = [50, 60, 70, 80, 90, 95, 100]
## 極スコア裡黃條與氣球的打數＝floor(這個 × 秒數)。官方每曲 17–18 打／秒。
## 照每條各自 floor 的算法取 18。
const KIWAMI_HITS_PER_SEC := 18.0


## [良, 可, 不可] 秒
static func windows(course_name: String) -> PackedFloat64Array:
	if course_name in ["easy", "normal"]:
		return PackedFloat64Array([0.041, 0.108, 0.125])
	return PackedFloat64Array([0.025, 0.075, 0.108])


static func norma(course_name: String) -> float:
	match course_name:
		"easy": return 60.0
		"normal", "hard": return 70.0
	return 80.0


## [良, 可, 不可]（魂槽百分比，不可為負）。依 LEVEL 取 rate／damage；良截到小數兩位（檔頭）。
## 截兩位的副作用照實保留、不加下限：音符很多的譜步長會掉一截（LEVEL 10 超過 13333 顆時良是 0）
static func gauge_steps(level: int, notes: int) -> PackedFloat64Array:
	if notes <= 0:
		return PackedFloat64Array([0.0, 0.0, 0.0])
	var rate := 75.0
	var dmg := 2.0
	if level <= 7:
		rate = 70.7
		dmg = 0.625
	elif level == 8:
		rate = 70.0
		dmg = 0.625
	var good := trunc_hundredths(100.0 / (notes * rate / 100.0))
	return PackedFloat64Array([good, good / 2.0, -dmg * good])


## 非負值往 0 截到小數兩位。剛好兩位的值乘 100 會差一點（0.29×100＝28.999…）→ 加 1e-9 再取整；
## 譜面算出來的良×100（10⁶／(rate×音符數)）離下一個整數至少 2e-5（音符數 1–20000、三種 rate 全算過），不會被誤進位
static func trunc_hundredths(x: float) -> float:
	return floor(x * 100.0 + 1e-9) / 100.0


## ニジイロ真打：良＝ceil((1,000,000 − 氣球打數×100 − 16.6×連打秒數×100)/音符數/10)×10
static func shinuchi_good(path: TjaChart.Path) -> int:
	var notes := 0
	var balloon_hits := 0
	var roll_sec := 0.0
	for n in path.notes:
		var dur := maxf(0.0, n.end_time - n.time)
		if n.type >= 1 and n.type <= 4:
			notes += 1
		elif n.type == 5 or n.type == 6:
			roll_sec += dur
		elif n.type == 7 or n.type == 9:
			balloon_hits += mini(balloon_need(n), int(floor(ROLL_HITS_PER_SEC * dur)))
	if notes == 0:
		return 1000000
	var rest := 1000000.0 - balloon_hits * BALLOON_POINTS - ROLL_HITS_PER_SEC * roll_sec * ROLL_POINTS
	return int(ceil(rest / notes / 10.0)) * 10


static func shinuchi_ok(good: int) -> int:
	return good / 20 * 10


## 氣球要打幾下才破。打數 0（譜面庫裡 #BALLOON 數量不足，TjaParser 照原樣給 0）當成 1 下（2026-11-14）。
## 判定、氣球演出、全良腳本、真打的氣球預估打數都用這個，不要直接讀 n.balloon
static func balloon_need(n: TjaChart.Note) -> int:
	return maxi(1, n.balloon)


## 極スコア：打擊音符（type 1–4）× good ＋ Σ氣球（7、9）min(需要打數, floor(KIWAMI_HITS_PER_SEC×秒))×BALLOON_POINTS
## ＋ Σ黃條（5、6）floor(KIWAMI_HITS_PER_SEC×秒)×ROLL_POINTS。形狀同 shinuchi_good()（秒數＝max(0, end_time − time)）。
## good 是 Judge 實際計分用的良的分數（shinuchi_good(course.master())）
static func kiwami_score(notes: Array[TjaChart.Note], good: int) -> int:
	var m := 0
	for n in notes:
		var dur := maxf(0.0, n.end_time - n.time)
		if n.type >= 1 and n.type <= 4:
			m += good
		elif n.type == 7 or n.type == 9:
			m += mini(balloon_need(n), int(floor(KIWAMI_HITS_PER_SEC * dur))) * BALLOON_POINTS
		elif n.type == 5 or n.type == 6:
			m += int(floor(KIWAMI_HITS_PER_SEC * dur)) * ROLL_POINTS
	return m


## 分數在極スコア m 下的成績段位：0＝未達 50%，1–7＝SCORE_RANK_PCTS 的第幾級（整數比較 score×100 ≥ m×pct）。
## m ≤ 0（沒有音符）一律 0
static func score_rank(score: int, m: int) -> int:
	if m <= 0:
		return 0
	var r := 0
	for i in SCORE_RANK_PCTS.size():
		if score * 100 >= m * SCORE_RANK_PCTS[i]:
			r = i + 1
	return r
