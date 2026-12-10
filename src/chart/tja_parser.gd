class_name TjaParser
extends RefCounted
## .tja（UTF-8 或 Shift-JIS／CP932，經 TextDecode）→ TjaChart。純函式、不依賴場景節點。

const COURSE_KEYS := ["COURSE", "LEVEL", "BALLOON", "BALLOONNOR", "BALLOONEXP", "BALLOONMAS", "SCOREINIT", "SCOREDIFF", "STYLE"]
const LANE_COMMANDS := ["BPMCHANGE", "SCROLL", "MEASURE", "DELAY", "GOGOSTART", "GOGOEND", "BARLINEON", "BARLINEOFF", "SECTION"]
const COURSE_NAMES := {
	"easy": "easy", "0": "easy",
	"normal": "normal", "1": "normal",
	"hard": "hard", "2": "hard",
	"oni": "oni", "3": "oni",
	"edit": "ura", "4": "ura",
}


static func load_file(path: String) -> TjaChart:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		var c := TjaChart.new()
		c.error = "無法讀取檔案：%s" % path
		return c
	return parse(TextDecode.text(bytes))


static func parse(text: String) -> TjaChart:
	var chart := TjaChart.new()
	var lines := text.trim_prefix("﻿").replace("\r", "").split("\n")
	var meta := {}
	var warned_double := false
	var i := 0
	while i < lines.size():
		var line := _clean(lines[i])
		i += 1
		if line.is_empty():
			continue
		if line.begins_with("#"):
			if _command_name(line) != "START":
				continue
			var body: Array[String] = []
			var body_at: Array[int] = []  # body 每行在 lines 的索引
			while i < lines.size():
				var l := _clean(lines[i])
				i += 1
				if l.begins_with("#") and _command_name(l) == "END":
					break
				if l.begins_with("#") and _command_name(l) == "START":
					# 缺 #END：本段收在這裡，緊接在前的標頭行（COURSE: 等）退回給下一段
					_warn_once(chart, "#START 缺少 #END")
					i -= 1
					while not body.is_empty() and (body[-1].is_empty() or (not body[-1].begins_with("#") and body[-1].contains(":"))):
						body.pop_back()
						i = body_at.pop_back()
					break
				body.append(l)
				body_at.append(i - 1)
			if line.substr(6).strip_edges() != "":
				if not warned_double:
					chart.warnings.append("略過雙人譜 #START P1/P2")
					warned_double = true
				continue
			_add_course(chart, meta, body)
			continue
		var colon := line.find(":")
		if colon < 0:
			continue
		var key := line.substr(0, colon).strip_edges().to_upper()
		var value := line.substr(colon + 1).strip_edges()
		if key == "COURSE":
			meta = {}
		if key in COURSE_KEYS:
			meta[key] = value
		elif not chart.headers.has(key):
			chart.headers[key] = value

	var h := chart.headers
	chart.title = _ja_or(h, "TITLE")
	chart.subtitle = _ja_or(h, "SUBTITLE")
	for p in ["--", "++"]:
		if chart.subtitle.begins_with(p):
			chart.subtitle = chart.subtitle.substr(2)
	chart.bpm = _song_bpm(h)
	chart.wave = h.get("WAVE", "")
	chart.offset = String(h.get("OFFSET", "0")).to_float()
	chart.demostart = String(h.get("DEMOSTART", "0")).to_float()
	if chart.courses.is_empty() and chart.error.is_empty():
		chart.error = "沒有可遊玩的難度"
	return chart


## <KEY>JA 有值就用它，空的或沒有就用 <KEY>
static func _ja_or(h: Dictionary, key: String) -> String:
	var ja: String = h.get(key + "JA", "")
	return ja if ja != "" else h.get(key, "")


static func _add_course(chart: TjaChart, meta: Dictionary, body: Array[String]) -> void:
	var raw := String(meta.get("COURSE", "oni")).to_lower()
	if not COURSE_NAMES.has(raw):
		chart.warnings.append("略過未知難度 COURSE:%s" % raw)
		return
	var name: String = COURSE_NAMES[raw]
	if chart.courses.has(name):
		chart.warnings.append("略過重複難度 %s" % name)
		return
	var course := TjaChart.Course.new()
	course.name = name
	course.level = String(meta.get("LEVEL", "0")).to_int()
	course.score_init = _first_int(meta.get("SCOREINIT", ""))
	course.score_diff = _first_int(meta.get("SCOREDIFF", ""))
	if _parse_body(chart, course, meta, body):
		chart.courses[name] = course
	else:
		chart.warnings.append("略過沒有音符的難度 %s" % name)


## 每個難度一律用 N/E/M 三條路線同時推進：共通段送三條，#N/#E/#M 段只送該條。
## 回傳 false ＝ 沒有任何音符，不放進 courses
static func _parse_body(chart: TjaChart, course: TjaChart.Course, meta: Dictionary, body: Array[String]) -> bool:
	var bpm := _song_bpm(chart.headers)
	var lanes := {"N": Lane.new(chart, bpm), "E": Lane.new(chart, bpm), "M": Lane.new(chart, bpm)}
	var all: Array = lanes.values()
	# 有 BALLOONNOR/EXP/MAS → 各路線自己的清單與序號；否則 BALLOON 依檔案順序共用一個序號
	var per_path := meta.has("BALLOONNOR") or meta.has("BALLOONEXP") or meta.has("BALLOONMAS")
	var base: String = meta.get("BALLOON", "")
	var lists := {
		"N": _ints(meta.get("BALLOONNOR", base)),
		"E": _ints(meta.get("BALLOONEXP", base)),
		"M": _ints(meta.get("BALLOONMAS", base)),
	}
	var next_i := {"N": 0, "E": 0, "M": 0, "shared": 0}
	var shared := _ints(base)
	var targets: Array = all
	var branched := false
	var written: Array = []  # 本區塊依出現順序寫到的 Lane（#N/#E/#M）
	var block_start := {}  # Lane → 本區塊開始時的小節數
	for line in body:
		if line.is_empty():
			continue
		if line.begins_with("#"):
			var name := _command_name(line)
			var arg := line.substr(1 + name.length()).trim_prefix(":").strip_edges()
			if name in LANE_COMMANDS:
				for lane in targets:
					lane.pending.append([0, name, arg])
			elif name == "BRANCHSTART":
				_sync_lanes(all, written, block_start)
				written = []
				for lane in all:
					block_start[lane] = lane.path.bars.size()
				branched = true
				targets = all
				var bp := TjaChart.BranchPoint.new()
				var parts := arg.split(",")
				bp.kind = parts[0].strip_edges().to_lower()
				bp.e = parts[1].to_float() if parts.size() > 1 else 0.0
				bp.m = parts[2].to_float() if parts.size() > 2 else 0.0
				bp.bar = lanes["N"].path.bars.size()
				course.branch_points.append(bp)
			elif name == "BRANCHEND":
				_sync_lanes(all, written, block_start)
				written = []
				targets = all
			elif name in ["N", "E", "M"]:
				targets = [lanes[name]]
				written.erase(lanes[name])
				written.append(lanes[name])
			else:
				_warn_once(chart, "未支援指令 #%s" % name)
			continue
		for ch in line:
			if ch == ",":
				for lane in targets:
					lane.end_bar()
			elif ch >= "0" and ch <= "9":
				var c := ch.unicode_at(0) - 48
				var shared_value := -1
				for lane in targets:
					var v := 0
					if (c == 7 or c == 9) and lane.needs_balloon(c):
						if per_path:
							var k: String = lanes.find_key(lane)
							v = _take(chart, lists[k], next_i, k)
						else:
							if shared_value < 0:
								shared_value = _take(chart, shared, next_i, "shared")
							v = shared_value
					lane.push_cell(c, v)
			elif ch.is_valid_identifier() or ch.is_valid_int():
				_warn_once(chart, "非音符字元 %s 當作 0" % ch)
				for lane in targets:
					lane.push_cell(0, 0)
	var has_notes := false
	for lane in all:
		lane.finish()
		has_notes = has_notes or not lane.path.notes.is_empty()
	if branched:
		course.paths = {"N": lanes["N"].path, "E": lanes["E"].path, "M": lanes["M"].path}
		var n_bars: Array = lanes["N"].path.bars
		for bp in course.branch_points:
			if bp.bar < n_bars.size():
				bp.time = n_bars[bp.bar].time
	else:
		course.paths = {"N": lanes["N"].path}
	return has_notes


## 分岐區塊結束（#BRANCHSTART／#BRANCHEND）時把三條路線對齊（相容常見的實作）：
## 最後寫到的路線段尾指令視為共通段、時間取本區塊新增小節最多的路線、BPM／拍號取最後寫到的路線。
static func _sync_lanes(all: Array, written: Array, block_start: Dictionary) -> void:
	if written.is_empty():
		return
	var last: Lane = written[-1]
	var tail: Array = []
	for e in last.pending:
		if e[0] != 0:
			break
		tail.append(e)
	for lane: Lane in all:
		if lane != last:
			lane.pending.append_array(tail)
		lane.flush_commands()
	# 沒寫到的路線排前面，同數取寫在後面的
	var order: Array = all.filter(func(l: Lane) -> bool: return not written.has(l)) + written
	var src: Lane = order[0]
	var most := -1
	for lane: Lane in order:
		var added: int = lane.path.bars.size() - int(block_start.get(lane, 0))
		if added >= most:
			most = added
			src = lane
	for lane: Lane in all:
		lane.t = src.t
		lane.bpm = last.bpm
		lane.num = last.num
		lane.den = last.den


static func _take(chart: TjaChart, list: PackedInt32Array, next_i: Dictionary, key: String) -> int:
	var i: int = next_i[key]
	next_i[key] = i + 1
	if i < list.size():
		return list[i]
	_warn_once(chart, "BALLOON 打數不足")
	return 0


static func _warn_once(chart: TjaChart, msg: String) -> void:
	if not chart.warnings.has(msg):
		chart.warnings.append(msg)


static func _ints(s: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for part in s.split(",", false):
		if part.strip_edges().is_valid_int():
			out.append(part.strip_edges().to_int())
	return out


static func _number(s: String) -> Variant:
	var m := RegEx.create_from_string("-?\\d+(\\.\\d+)?").search(s)
	return m.get_string().to_float() if m else null


## 一條路線的推進狀態。指令與音符格先收進 pending，遇到 "," 才結算成一個小節。
class Lane:
	var chart: TjaChart
	var path := TjaChart.Path.new()
	var t := 0.0
	var bpm: float
	var scroll := 1.0
	var num := 4.0
	var den := 4.0
	var gogo := false
	var barline := true
	var section_pending := false
	var roll: TjaChart.Note = null
	var scan_open := 0  # 讀入順序上目前開著的黃條／氣球種類，用來在讀入時就決定氣球序號
	var pending: Array = []  # [0, 指令, 參數] 或 [1, 音符字元值, 氣球打數]

	func _init(c: TjaChart, initial_bpm: float) -> void:
		chart = c
		bpm = initial_bpm

	## 延續中的くす玉 9 不佔氣球序號
	func needs_balloon(c: int) -> bool:
		return not (c == 9 and scan_open == 9)

	func push_cell(c: int, balloon: int) -> void:
		pending.append([1, c, balloon])
		if c == 8:
			scan_open = 0
		elif c >= 5 and not (c == 9 and scan_open == 9):
			scan_open = c

	## 套用 pending 開頭（第一個音符格之前）的指令
	func flush_commands() -> void:
		while not pending.is_empty() and pending[0][0] == 0:
			var e: Array = pending.pop_front()
			_apply(e[1], e[2])

	func end_bar() -> void:
		var n := 0
		for e in pending:
			if e[0] == 1:
				n += 1
		var k := 0
		while k < pending.size() and pending[k][0] == 0:
			_apply(pending[k][1], pending[k][2])
			k += 1
		var bar := TjaChart.Bar.new()
		bar.time = t
		bar.bpm = bpm
		bar.scroll = scroll
		bar.visible = barline
		bar.gogo = gogo
		bar.section = section_pending
		section_pending = false
		path.bars.append(bar)
		var beats := 4.0 * num / den
		bar.beats = beats
		if n == 0:
			t += _sec(beats)
		else:
			var step := beats / n
			for j in range(k, pending.size()):
				var e: Array = pending[j]
				if e[0] == 0:
					_apply(e[1], e[2])
				else:
					_cell(e[1], e[2])
					t += _sec(step)
		pending.clear()

	func finish() -> void:
		for e in pending:
			if e[0] == 1:
				end_bar()
				break
		pending.clear()
		if roll:
			path.notes.erase(roll)
			roll = null
			TjaParser._warn_once(chart, "黃條／氣球到 #END 仍未結束，已丟棄")

	func _sec(beats: float) -> float:
		return 0.0 if bpm == 0.0 else beats * 60.0 / absf(bpm)

	func _apply(name: String, arg: String) -> void:
		match name:
			"GOGOSTART": gogo = true
			"GOGOEND": gogo = false
			"BARLINEON": barline = true
			"BARLINEOFF": barline = false
			"SECTION": section_pending = true
			"MEASURE":
				var p := arg.split("/")
				if p.size() == 2 and p[0].strip_edges().to_float() > 0.0 and p[1].strip_edges().to_float() > 0.0:
					num = p[0].strip_edges().to_float()
					den = p[1].strip_edges().to_float()
				else:
					TjaParser._warn_once(chart, "指令參數無法解析：#MEASURE %s" % arg)
			_:
				var v: Variant = TjaParser._number(arg)
				if v == null:
					TjaParser._warn_once(chart, "指令參數無法解析：#%s %s" % [name, arg])
				elif name == "BPMCHANGE":
					bpm = v
				elif name == "SCROLL":
					scroll = v
				elif name == "DELAY":
					t += v

	func _note(c: int, balloon: int) -> TjaChart.Note:
		var note := TjaChart.Note.new()
		note.time = t
		note.type = c
		note.balloon = balloon
		note.bpm = bpm
		note.scroll = scroll
		note.gogo = gogo
		note.bar = path.bars.size() - 1
		path.notes.append(note)
		return note

	func _cell(c: int, balloon: int) -> void:
		if c == 0:
			return
		if c <= 4:
			_note(c, 0)
		elif c == 8:
			if roll:
				roll.end_time = t
				roll = null
			else:
				TjaParser._warn_once(chart, "多出的 8（沒有進行中的黃條／氣球），已略過")
		else:
			if roll:
				if c == 9 and roll.type == 9:
					return
				roll.end_time = t
				TjaParser._warn_once(chart, "黃條／氣球未以 8 結束就接新的")
			roll = _note(c, balloon)


static func _song_bpm(h: Dictionary) -> float:
	var b := String(h.get("BPM", "")).to_float()
	return b if b != 0.0 else 120.0


static func _clean(line: String) -> String:
	var c := line.find("//")
	if c >= 0:
		line = line.substr(0, c)
	return line.strip_edges()


## "#BPMCHANGE 120" → "BPMCHANGE"；只取開頭的英文字母，指令後面黏著的亂碼不算進名稱
static func _command_name(line: String) -> String:
	var end := 1
	while end < line.length() and ((line[end] >= "A" and line[end] <= "Z") or (line[end] >= "a" and line[end] <= "z")):
		end += 1
	return line.substr(1, end - 1).to_upper()


static func _first_int(s: String) -> int:
	var re := RegEx.create_from_string("-?\\d+")
	var m := re.search(s)
	return m.get_string().to_int() if m else 0
