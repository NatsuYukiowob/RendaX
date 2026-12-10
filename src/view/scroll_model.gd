class_name ScrollModel
extends RefCounted
## 譜面時間 → 1920 基準的 x 座標，以及「現在該畫哪些東西」。
##
## 捲動是時間線性：x = judge_x + (音符時間 − 現在) × bpm/60 × scroll × 倍率 × PX_PER_BEAT。
## **bpm／scroll 用音符自己存的那份**（TjaParser 已逐音符填好），不是當下 BPM：所以 #BPMCHANGE
## 不會把已經在畫面上的音符重新縮放。黃條／氣球的尾端也用**頭的** bpm／scroll，身體才是直的。
##
## PX_PER_BEAT ＝ 355.25。

const PX_PER_BEAT := 355.25


## px/秒（往左的速度；負值表示音符從判定點左邊進場）
static func speed_of(bpm: float, scroll: float, mult: float) -> float:
	return bpm / 60.0 * scroll * mult * PX_PER_BEAT


static func x_at(judge_x: float, note_time: float, now: float, bpm: float, scroll: float, mult: float) -> float:
	return judge_x + (note_time - now) * speed_of(bpm, scroll, mult)


## 音符從 right_edge 捲到判定點要幾秒；速度 0 回 INF
static func lead_time(judge_x: float, right_edge: float, bpm: float, scroll: float, mult: float) -> float:
	var v := speed_of(bpm, scroll, mult)
	if is_zero_approx(v):
		return INF
	return absf((right_edge - judge_x) / v)


## 這一項「會出現在 [left, right] 之間」的譜面時間區間 [t_in, t_out]。
## end_time > time（黃條、氣球）時取頭與尾的聯集，尾一樣用頭的 bpm／scroll。
## 速度為 0（#SCROLL 0）→ [-INF, INF]：永遠在畫面上。
static func span(time: float, end_time: float, bpm: float, scroll: float, mult: float,
		judge_x: float, left: float, right: float) -> Vector2:
	var v := speed_of(bpm, scroll, mult)
	if is_zero_approx(v):
		return Vector2(-INF, INF)
	var tail := maxf(time, end_time)
	var a := (left - judge_x) / v
	var b := (right - judge_x) / v
	if v > 0.0:
		return Vector2(time - b, tail - a)
	return Vector2(time - a, tail - b)


## 掃描線式剔除：開場把每一項的 span() 算好、依 t_in 排序，之後每幀只推進游標。
##
## 不可以「二分找連續區間」：逐音符 scroll／bpm 不同，t_in 的順序和音符順序不一致
## （慢音符要更早進場）；#SCROLL 0 的音符永遠在畫面上；負 scroll 從左邊進場；
## 長黃條可能頭已出左界而尾還在右界外。小節線也走這裡（負 #DELAY 會讓 bars 時間倒退，
## 本類別不假設輸入有序）。
##
## at() 只能往前走。seek 或回頭播放後要先 rebuild()。
class Culler:
	var spans: Array[Vector2] = []
	## 依 t_in 遞增的項目索引
	var order: PackedInt32Array = PackedInt32Array()

	var _cursor: int = 0
	var _active: PackedInt32Array = PackedInt32Array()

	## items 只需要有 time／bpm／scroll（有 end_time 的話也會用）：TjaChart.Note 與 Bar 都符合
	func _init(items: Array, judge_x: float, left: float, right: float, mult: float) -> void:
		spans.resize(items.size())
		for i in items.size():
			var it: Object = items[i]
			var end_t := -1.0
			if "end_time" in it:
				end_t = it.end_time
			spans[i] = ScrollModel.span(it.time, end_t, it.bpm, it.scroll, mult, judge_x, left, right)
		var idx := range(items.size())
		var by_t_in := spans
		idx.sort_custom(func(x: int, y: int) -> bool: return by_t_in[x].x < by_t_in[y].x)
		order = PackedInt32Array(idx)

	## 線性掃全部重建 active（開場與 seek 用，O(n)）
	func rebuild(now: float) -> void:
		_active = PackedInt32Array()
		_cursor = order.size()
		for i in order.size():
			var idx := order[i]
			if spans[idx].x > now:
				_cursor = i
				break
			if spans[idx].y >= now:
				_active.append(idx)
		_active.sort()

	## 目前要畫的項目索引（遞增，所以呼叫者反向迭代就是「時間晚的先畫」）
	func at(now: float) -> PackedInt32Array:
		while _cursor < order.size() and spans[order[_cursor]].x <= now:
			_active.append(order[_cursor])
			_cursor += 1
		var keep := PackedInt32Array()
		for idx in _active:
			if spans[idx].y >= now:
				keep.append(idx)
		keep.sort()
		_active = keep
		return keep
