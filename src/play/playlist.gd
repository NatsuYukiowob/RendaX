class_name Playlist
extends RefCounted
## 實際在打的音符／小節序列：依時間分段，各段接某一條分岐路線。

var course: TjaChart.Course
var notes: Array[TjaChart.Note] = []
var bars: Array[TjaChart.Bar] = []
var segments: Array = []  # [[起點秒, 路線], ...]，第一段起點 -INF
var revision: int = 0  # 每次重建 ++：notes／bars 被換掉了，持有索引的人（EnsoView 的 Culler）要重建


func _init(c: TjaChart.Course, key: String = "N") -> void:
	course = c
	segments = [[-INF, key]]
	_rebuild()


## at 之後改接 key；at 之前不動
func switch(key: String, at: float) -> void:
	var changed := false
	while segments.size() > 1 and segments[-1][0] >= at:
		segments.pop_back()
		changed = true
	if segments[-1][1] != key:
		segments.append([at, key])
		changed = true
	# 沒變就不重建：revision 每變一次，EnsoView 就要丟掉兩個 Culler 重算全譜（大譜面要數毫秒），
	# 而自動分岐常常是「結算完還是同一條」
	if changed:
		_rebuild()


func path_at(t: float) -> String:
	var key: String = segments[0][1]
	for s in segments:
		if s[0] <= t:
			key = s[1]
	return key


func next_bar_after(t: float) -> float:
	var best := INF
	for b in bars:
		if b.time > t and b.time < best:
			best = b.time
	return best


## ≤t 的最後一個小節起點（對齊到最近的小節起點 T）。
## 小節時間可能因負 #DELAY 倒退，所以是全掃取最大，不是二分搜。bars 空時回 t 本身。
func bar_at(t: float) -> float:
	var best := -INF
	for b in bars:
		if b.time <= t and b.time > best:
			best = b.time
	return t if best == -INF else best


## notes 中第一個 time >= t 的索引（音符時間單調）
func index_at(t: float) -> int:
	var lo := 0
	var hi := notes.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if notes[mid].time < t:
			lo = mid + 1
		else:
			hi = mid
	return lo


func _rebuild() -> void:
	revision += 1
	notes.clear()
	bars.clear()
	for i in segments.size():
		var start: float = segments[i][0]
		var end: float = segments[i + 1][0] if i + 1 < segments.size() else INF
		var path: TjaChart.Path = course.paths.get(segments[i][1], course.paths["N"])
		for n in path.notes:
			if n.time >= start and n.time < end:
				notes.append(n)
		for b in path.bars:
			if b.time >= start and b.time < end:
				bars.append(b)
