class_name PerfLog
extends RefCounted
## App 內的逐幀時間紀錄。手機上 `dumpsys gfxinfo` 只看得到 Android View 層的幀，Godot 畫在自己的
## SurfaceView 上，它量不到 → 由 PlayMain 每幀餵兩幀之間的間隔。
## 純邏輯、不碰場景節點，可 headless 測。
##
## 門檻：120Hz 一格是 8333.3µs，正常幀在它上下抖，所以「>8.3ms」只是參考；
## 「>12ms」（≥1.5 格）是 janky_ratio 用的；「>16.7ms」是 60Hz 一格。
## **janky_ratio 在手機上量到的大多是時間戳抖動**（一幀 12ms 緊跟一幀 4ms，畫面沒少一格），
## 「玩家看到的畫面有沒有少畫一格」看 dropped。
##
## dropped（掉幀，單位＝刷新格）：T ＝ 呼叫端給的刷新週期。lag ＝ 累計時間 − 幀數×T（比理想格線落後多少）。
## 基準線 base 跟著 lag 慢慢走（每幀走差距的 1/BASELINE_FRAMES；偏離 ≥ T/2 時凍住），dev ＝ lag − base。
## 最近 CONFIRM_FRAMES＋1 幀的 dev 全都 ≥ T/2 → 掉了 n ＝ floor(最小 dev ÷ T ＋ 0.5) 格，lag 扣回 n×T。
## - 一長一短：下一幀就回到基準，視窗最小值 < T/2 → 不算。
## - 卡住後 App 連出短幀把佇列補回：補回的部分不算，只算補不回來的（＝螢幕上真的重複的格數）。
## - T 估錯一點（S22+ 的「120Hz」實測 8.351ms，不是 8.333）：基準線跟著漂，不會每隔幾秒冒一個假掉幀；
##   但多幀的小落後碰上漂移仍可能湊成一格（實測 T 偏短 0.21～0.26% 時每局多 0～3 格），要準就用離線重算腳本以實測 T 重算。
##   代價（已知的上限）：每幀都慢一點點的持續落後（< T/2/BASELINE_FRAMES，約 0.42% 掉幀率以下）會被基準線吃掉；
##   離線重算腳本另印整局 round(總時間/T) − 幀數 對照（不會被吃掉，但要 T 準）。
## - 60fps 跑在 T＝8.33ms：每幀掉 1 格（dropped_ratio ≈ 50%）。最後 CONFIRM_FRAMES 幀還沒確認的不算。
## dropped_ratio ＝ dropped ÷（frames ＋ dropped）＝ 刷新格裡沒有新畫面的比例。

const OVER_8_3_USEC := 1000000.0 / 120.0
const OVER_12_USEC := 12000.0
const OVER_16_7_USEC := 1000000.0 / 60.0
const CONFIRM_FRAMES := 8  # 卡住後佇列補回要 4～5 幀（手機實測），多留一點
const BASELINE_FRAMES := 120.0
const MERGE_USEC := 500000  # 前一段結束後 0.5 秒內又掉 → 算同一段
const WORST_N := 5

var _period: float

var _deltas := PackedInt32Array()
# 計數在 add() 就累加：summary() 每 10 秒在演奏中跑一次，不能每次用 GDScript 掃一萬多筆（桌面量 3.5ms）
var _total_usec: int = 0
var _max_usec: int = 0
var _over_8_3: int = 0
var _over_12: int = 0
var _over_16_7: int = 0
# 掉幀（全部在 add() 裡 O(1) 累計）
var _elapsed: int = 0  # 從第一個間隔起點算的經過時間（µs）
var _lag: float = 0.0
var _base: float = 0.0
var _ring := PackedFloat64Array()  # 最近 CONFIRM_FRAMES＋1 幀的 dev，_ring_head 是下一個要寫的位置
var _ring_head: int = 0
var _ring_count: int = 0
var _rise: float = -1.0  # 這次開始落後（dev ≥ T/2）那一幀的起點；-1 ＝ 沒有在落後
var _dropped: int = 0
var _segments: Array = []  # [[開始 µs, 結束 µs, 格數], ...]，按時間


## period_usec：螢幕的刷新週期（µs），由呼叫端給
func _init(period_usec: float) -> void:
	_period = period_usec
	_ring.resize(CONFIRM_FRAMES + 1)


## 一幀的間隔（微秒）
func add(delta_usec: int) -> void:
	_deltas.append(delta_usec)
	_total_usec += delta_usec
	_max_usec = maxi(_max_usec, delta_usec)
	if delta_usec > OVER_8_3_USEC:
		_over_8_3 += 1
	if delta_usec > OVER_12_USEC:
		_over_12 += 1
	if delta_usec > OVER_16_7_USEC:
		_over_16_7 += 1
	_track_drop(delta_usec)


func _track_drop(delta_usec: int) -> void:
	var start := _elapsed
	_elapsed += delta_usec
	_lag += delta_usec - _period
	var dev := _lag - _base
	if dev >= _period / 2.0:
		if _rise < 0.0:
			_rise = float(start)
	else:
		_rise = -1.0
		_base += (_lag - _base) / BASELINE_FRAMES
	_ring[_ring_head] = dev
	_ring_head = (_ring_head + 1) % _ring.size()
	_ring_count = mini(_ring_count + 1, _ring.size())
	if _ring_count < _ring.size():
		return
	var m := _ring[0]
	for v in _ring:
		m = minf(m, v)
	if m < _period / 2.0:
		return
	var n := int(floor(m / _period + 0.5))
	_dropped += n
	_lag -= n * _period
	for i in _ring.size():
		_ring[i] -= n * _period
	if not _segments.is_empty() and _rise - float(_segments[-1][1]) <= MERGE_USEC:
		_segments[-1][1] = _elapsed
		_segments[-1][2] += n
	else:
		_segments.append([_rise, _elapsed, n])


## 空的時候各欄為 0。百分位用最近排名法（第 ceil(p×n) 小的那一幀）。
func summary() -> Dictionary:
	var n := _deltas.size()
	var s := {
		"frames": n, "mean_ms": 0.0, "p50_ms": 0.0, "p99_ms": 0.0, "max_ms": _max_usec / 1000.0,
		"over_8_3ms": _over_8_3, "over_12ms": _over_12, "over_16_7ms": _over_16_7, "janky_ratio": 0.0,
		"period_ms": _period / 1000.0, "dropped": _dropped, "dropped_ratio": 0.0, "worst": _worst(),
	}
	if n == 0:
		return s
	s["dropped_ratio"] = _dropped / float(n + _dropped)
	var sorted := _deltas.duplicate()
	sorted.sort()  # 原生排序：一首 150 秒、120Hz 約 18000 筆
	s["mean_ms"] = _total_usec / float(n) / 1000.0
	s["p50_ms"] = _rank(sorted, 0.50) / 1000.0
	s["p99_ms"] = _rank(sorted, 0.99) / 1000.0
	s["janky_ratio"] = _over_12 / float(n)
	return s


## 逐幀間隔（微秒），餵進來的順序。曲終寫檔用；回傳的是內部陣列的複本（PackedArray 照值傳）。
func deltas() -> PackedInt32Array:
	return _deltas


## 掉最多格的 WORST_N 段（同樣多取早的）：at_s ＝ 開始落後的那一幀的起點（從第一幀起算的秒），len_ms ＝ 到確認為止
func _worst() -> Array:
	var segs := _segments.duplicate()  # 段落數很少（一局個位數到幾十）
	segs.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] or (a[2] == b[2] and a[0] < b[0]))
	var out: Array = []
	for seg: Array in segs.slice(0, WORST_N):
		out.append({"at_s": seg[0] / 1000000.0, "len_ms": (seg[1] - seg[0]) / 1000.0, "dropped": seg[2]})
	return out


func reset() -> void:
	_deltas.clear()
	_total_usec = 0
	_max_usec = 0
	_over_8_3 = 0
	_over_12 = 0
	_over_16_7 = 0
	_elapsed = 0
	_lag = 0.0
	_base = 0.0
	_ring.fill(0.0)
	_ring_head = 0
	_ring_count = 0
	_rise = -1.0
	_dropped = 0
	_segments.clear()


static func _rank(sorted: PackedInt32Array, p: float) -> float:
	var i := clampi(ceili(p * sorted.size()) - 1, 0, sorted.size() - 1)
	return float(sorted[i])
