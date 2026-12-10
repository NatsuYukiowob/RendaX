class_name Replay
extends RefCounted
## 重播腳本：每顆打擊音符的結果與按下時間差、每條連打／氣球每一下的時間。
## 產生的是 {t, kind} 輸入，由 PlaySession.tick_at() 經 press_at() 送進 Judge（跟觸控同一條路）。
##
## 檔案格式（RunRecord.to_replay_dict() 從實際打的一局產生，另帶 presses）：
##   {"note_count": 721, "notes": [{"i", "res": good|ok|miss, "dt"}], "rolls": [{"i", "hits": [譜面秒]}], "sets": {...}}
## i ＝ judge.playlist.notes 的索引（開局路線）。只認開局那條路線：有分岐的譜面換線後索引就對不上
## （PlaySession 換線後重驗，對不上就改用全良）。全良腳本（perfect()）不受這個限制：每次 validate() 都照
## 傳進來的 playlist 重新產生，換線後重驗＝照新路線重建。
##
## 檔案另有非空的 "presses": [{"t": 譜面秒, "kind": 0 咚／1 咔, ...}]（遊玩紀錄存的原始輸入）時是「原始輸入模式」：
## 輸入表直接用 presses 的 t 與 kind、依時間排序（同一個 t 保持檔案順序），不再從 notes／rolls 推（打中即不可、打錯顏色這類
## 推不回來的輸入才會一模一樣）；notes／rolls／note_count 照舊檢查。沒有 presses 或是空陣列走上面的推導。
##
## dt 精度一幀（17ms），可能把良推到可窗、可拉回良窗 → 重播時夾回該結果的判定窗內
## （Rules 的判定窗各留 5ms 餘裕）。miss 不送輸入，等 Judge 自己判不可。
## fixture 的 dt 已經扣掉檔頭的 judge_lag（判定字比按下晚的固定延遲），這裡不要再扣一次。

## 判定窗內側留的餘裕（秒）
const MARGIN := 0.005

var note_count: int = 0
## 這一局的背景組／舞者組／footer 組（{upper, lower, dancer, footer}，值是素材夾編號）
var sets: Dictionary = {}

var _perfect: bool = false  # perfect()／full_combo() 產生的：validate() 照 playlist 重新產生 _notes／_rolls
var _ok_every: int = 0  # full_combo()：每幾顆打擊音符有一顆判可（0＝全良）
var _notes: Array = []  # [{i, res, dt}]
var _rolls: Array = []  # [{i, hits}]
var _raw: Array = []  # 原始輸入模式的 [{t, kind, ...}]；空陣列＝照 notes／rolls 推導
var _times := PackedFloat64Array()  # 依時間排序的輸入時間（bsearch 用）
var _kinds := PackedInt32Array()  # 對應的 Judge.DON／KA


## 讀不到或格式錯回 null 並 push_error
static func load_file(path: String) -> Replay:
	if not FileAccess.file_exists(path):
		push_error("讀不到重播腳本：%s" % path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("重播腳本格式錯誤（不是 JSON 物件）：%s" % path)
		return null
	var d: Dictionary = json.data
	var problem := _check_format(d)
	if not problem.is_empty():
		push_error("重播腳本格式錯誤（%s）：%s" % [problem, path])
		return null
	var r := Replay.new()
	r.note_count = int(d["note_count"])
	r._notes = d["notes"]
	r._rolls = d["rolls"]
	r._raw = d.get("presses", [])
	var raw_sets: Dictionary = d.get("sets", {})
	for k: String in raw_sets:
		r.sets[k] = int(raw_sets[k])  # JSON 數字是 float
	return r


## 全良（dt 0）、黃條每 1/16 拍（四分之一拍）一下、氣球打滿。沒有腳本時的自動演奏就是這個。
## 先照開局路線建好；之後 validate(playlist) 會照那個 playlist 重新產生（分岐換線後照新路線打）。
static func perfect(course: TjaChart.Course) -> Replay:
	var r := Replay.new()
	r._perfect = true
	var err := r.validate(Playlist.new(course))
	assert(err.is_empty(), err)
	return r


## 全連：同全良，但打擊音符每 ok_every 顆的最後一顆判可（零不可）。
## 預設 10：示範曲（Ice Cream Truck，oni，84 顆打擊）是「有可、零不可、過關」→ 王冠 fc（test_replay 釘住）。
static func full_combo(course: TjaChart.Course, ok_every := 10) -> Replay:
	var r := Replay.new()
	r._perfect = true
	r._ok_every = maxi(ok_every, 1)
	var err := r.validate(Playlist.new(course))
	assert(err.is_empty(), err)
	return r


## 是不是產生的腳本（perfect()／full_combo()：每次 validate() 照路線重建）；檔案腳本回 false
func is_perfect() -> bool:
	return _perfect


## 照 pl 目前的音符產生全良的 _notes／_rolls
func _fill_perfect(pl: Playlist) -> void:
	note_count = pl.notes.size()
	_notes = []
	_rolls = []
	for i in pl.notes.size():
		var n := pl.notes[i]
		if n.type >= 1 and n.type <= 4:
			var ok := _ok_every > 0 and _notes.size() % _ok_every == _ok_every - 1
			_notes.append({"i": i, "res": "ok" if ok else "good", "dt": 0.0})  # 可的 dt 0 → _bind 夾成晚
			continue
		var bpm := absf(n.bpm) if not is_zero_approx(n.bpm) else 120.0
		var step := 60.0 / bpm / 4.0
		var hits: Array = []
		if n.type == 7 or n.type == 9:
			# 氣球要打滿（打數 0 的當成 1 下）：太短放不下就把間隔縮到剛好塞進 [time, end_time]
			var need := Rules.balloon_need(n)
			if need > 1:
				step = minf(step, (n.end_time - n.time) / (need - 1))
			for k in need:
				hits.append(n.time + k * step)
		else:
			var k := 0
			while n.time + k * step <= n.end_time + 1e-9:
				hits.append(n.time + k * step)  # 顏色由 _roll_kind 避開附近的音符
				k += 1
		_rolls.append({"i": i, "hits": hits})


## note_count 或索引對不上回錯誤訊息，否則 ""。成功時也照這個 playlist 建好輸入時間表（inputs_between 要用）。
## 全良腳本先照這個 playlist 重新產生，所以一定對得上。
func validate(playlist: Playlist) -> String:
	if _perfect:
		_fill_perfect(playlist)
	var notes := playlist.notes
	if note_count != notes.size():
		return "note_count %d 跟譜面的 %d 顆不合" % [note_count, notes.size()]
	# notes 要剛好把每顆打擊音符各列一次：漏列的會被當成「沒打」，看不出是腳本少了
	var seen := {}
	for e: Dictionary in _notes:
		var i := int(e["i"])
		if i < 0 or i >= notes.size() or notes[i].type < 1 or notes[i].type > 4:
			return "notes 的 i=%d 不是打擊音符" % i
		if seen.has(i):
			return "notes 的 i=%d 重複" % i
		seen[i] = true
	for i in notes.size():
		if notes[i].type >= 1 and notes[i].type <= 4 and not seen.has(i):
			return "notes 少了打擊音符 i=%d" % i
	seen.clear()
	for e: Dictionary in _rolls:
		var i := int(e["i"])
		if i < 0 or i >= notes.size() or notes[i].type < 5:
			return "rolls 的 i=%d 不是黃條或氣球" % i
		if seen.has(i):
			return "rolls 的 i=%d 重複" % i
		seen[i] = true
	_bind(playlist)
	return ""


## (t0, t1] 內的輸入 {t, kind}，依 t 排序
func inputs_between(t0: float, t1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var k := _times.bsearch(t0, false)  # 第一個 > t0 的位置
	while k < _times.size() and _times[k] <= t1:
		out.append({"t": _times[k], "kind": _kinds[k]})
		k += 1
	return out


func _bind(playlist: Playlist) -> void:
	if not _raw.is_empty():
		# sort_custom 不穩定：同一個 t 的兩下（多指同一幀）順序會被換掉 → 用檔案裡的序號當次要鍵
		var order: Array = range(_raw.size())
		order.sort_custom(func(a: int, b: int) -> bool:
			var ta := float(_raw[a]["t"])
			var tb := float(_raw[b]["t"])
			return a < b if ta == tb else ta < tb)
		_times.resize(order.size())
		_kinds.resize(order.size())
		for k in order.size():
			_times[k] = float(_raw[order[k]]["t"])
			_kinds[k] = int(_raw[order[k]]["kind"])
		return
	var win := Rules.windows(playlist.course.name)
	var events: Array = []
	for e: Dictionary in _notes:
		if e["res"] == "miss":
			continue
		var n := playlist.notes[int(e["i"])]
		var dt := float(e.get("dt", 0.0))
		if e["res"] == "good":
			dt = clampf(dt, -(win[0] - MARGIN), win[0] - MARGIN)
		else:
			# 可：保留早晚，大小夾到 (良窗, 可窗) 之間；dt 0 當成晚
			dt = (-1.0 if dt < 0.0 else 1.0) * clampf(absf(dt), win[0] + MARGIN, win[1] - MARGIN)
		events.append([n.time + dt, Judge.DON if n.type == 1 or n.type == 3 else Judge.KA])
	for e: Dictionary in _rolls:
		var n := playlist.notes[int(e["i"])]
		for h in e["hits"]:
			events.append([float(h), _roll_kind(playlist, n, float(h), win[2])])
	events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_times.resize(events.size())
	_kinds.resize(events.size())
	for k in events.size():
		_times[k] = events[k][0]
		_kinds[k] = events[k][1]


## 氣球只吃咚。黃條咚咔都算，但 Judge.hit() 會先找不可窗內同色、還沒判定的打擊音符
## → 挑附近沒有同色音符的那一色，連打才不會把旁邊的音符打掉（兩色都有就用咚）。
static func _roll_kind(pl: Playlist, roll: TjaChart.Note, t: float, w_bad: float) -> int:
	if roll.type == 7 or roll.type == 9:
		return Judge.DON
	var don_near := false
	var ka_near := false
	for idx in range(pl.index_at(t - w_bad), pl.notes.size()):
		var m := pl.notes[idx]
		if m.time > t + w_bad:
			break
		if m.type == 1 or m.type == 3:
			don_near = true
		elif m.type == 2 or m.type == 4:
			ka_near = true
	return Judge.KA if don_near and not ka_near else Judge.DON


## 格式不對回原因，對了回 ""
static func _check_format(d: Dictionary) -> String:
	if not (d.get("note_count") is float or d.get("note_count") is int):
		return "缺 note_count"
	if not d.get("notes") is Array or not d.get("rolls") is Array:
		return "缺 notes 或 rolls"
	if d.has("sets") and not d["sets"] is Dictionary:
		return "sets 不是物件"
	if d.has("presses"):
		if not d["presses"] is Array:
			return "presses 不是陣列"
		for e in d["presses"]:
			if not e is Dictionary or not _is_number(e.get("t")) or not _is_index(e.get("kind")) \
					or not int(e["kind"]) in [Judge.DON, Judge.KA]:
				return "presses 的項目要有數字 t 與 kind（0 咚／1 咔）：%s" % str(e)
	for e in d["notes"]:
		if not e is Dictionary or not _is_index(e.get("i")) or not e.get("res") in ["good", "ok", "miss"]:
			return "notes 的項目要有整數 i 與 res（good／ok／miss）：%s" % str(e)
		if e["res"] != "miss" and not _is_number(e.get("dt")):
			return "good／ok 要有 dt：%s" % str(e)
	for e in d["rolls"]:
		if not e is Dictionary or not _is_index(e.get("i")) or not e.get("hits") is Array:
			return "rolls 的項目要有整數 i 與 hits：%s" % str(e)
		for h in e["hits"]:
			if not _is_number(h):
				return "hits 只能是譜面秒數：%s" % str(e)
	return ""


static func _is_number(v: Variant) -> bool:
	return v is float or v is int


## JSON 的數字都是 float：要是整數值才算索引（0.5、"3" 不行，不然 int() 會默默變成別顆）
static func _is_index(v: Variant) -> bool:
	return _is_number(v) and float(v) == floorf(float(v))
