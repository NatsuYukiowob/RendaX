class_name SongFilter
extends RefCounted

# 選曲的篩選、排序、搜尋（純函式）。條件要在「同一個難度」上同時成立。

const COURSES: Array[String] = ["easy", "normal", "hard", "oni", "ura"]
const SORTS: Array[String] = ["name", "no_fc", "no_perfect"]
const PLAYED: Array[String] = ["all", "played", "unplayed"]
const LEVEL_LO := 1
const LEVEL_HI := 10


static func default_filter() -> Dictionary:
	return {"course": "", "level_min": LEVEL_LO, "level_max": LEVEL_HI, "played": "all", "text": ""}


static func is_default(f: Dictionary) -> bool:
	return f == default_filter()


# 設定檔（JSON）讀回的值：數字是 float，欄位可能缺或型別錯；壞的欄位退回預設。
static func from_settings(v: Variant) -> Dictionary:
	var out := default_filter()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	var course: Variant = d.get("course")
	if typeof(course) == TYPE_STRING and (course == "" or COURSES.has(course)):
		out["course"] = course
	var played: Variant = d.get("played")
	if typeof(played) == TYPE_STRING and PLAYED.has(played):
		out["played"] = played
	var lo: int = _level(d.get("level_min"), LEVEL_LO)
	var hi: int = _level(d.get("level_max"), LEVEL_HI)
	if lo <= hi:
		out["level_min"] = lo
		out["level_max"] = hi
	return out


static func _level(v: Variant, fallback: int) -> int:
	var t := typeof(v)
	if t != TYPE_INT and t != TYPE_FLOAT:
		return fallback
	var x := float(v)
	if not is_finite(x) or x != floorf(x) or x < LEVEL_LO or x > LEVEL_HI:
		return fallback
	return int(x)


static func _key(song: Dictionary, course: String) -> String:
	return ChartKey.of_hash(song["hash"], course)


static func _record(song: Dictionary, course: String, records: Dictionary) -> Dictionary:
	var r: Variant = records.get(_key(song, course))
	return r if typeof(r) == TYPE_DICTIONARY else {}


static func matching_courses(song: Dictionary, f: Dictionary, records: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var courses: Dictionary = song.get("courses", {})
	for c in COURSES:
		if not courses.has(c):
			continue
		if f["course"] != "" and f["course"] != c:
			continue
		var level: int = int(courses[c].get("level", 0))
		if f["level_min"] > LEVEL_LO and level < f["level_min"]:
			continue
		if f["level_max"] < LEVEL_HI and level > f["level_max"]:
			continue
		var plays: int = int(_record(song, c, records).get("plays", 0))
		if f["played"] == "played" and plays <= 0:
			continue
		if f["played"] == "unplayed" and plays > 0:
			continue
		out.append(c)
	return out


static func matches(song: Dictionary, f: Dictionary, records: Dictionary) -> bool:
	var text: String = String(f["text"]).strip_edges().to_lower()
	if text != "" and not String(song.get("search", "")).contains(text):
		return false
	return not matching_courses(song, f, records).is_empty()


# 前群：0、後群：1。no_fc＝有玩過卻沒 FC；no_perfect＝有 FC 卻沒全良。
static func _group(song: Dictionary, mode: String, f: Dictionary, records: Dictionary) -> int:
	if mode != "no_fc" and mode != "no_perfect":
		return 0
	for c in matching_courses(song, f, records):
		var r := _record(song, c, records)
		var crown := String(r.get("crown", ""))
		if mode == "no_fc":
			if int(r.get("plays", 0)) > 0 and (crown == "" or crown == "clear"):
				return 0
		elif crown == "fc":
			return 0
	return 1


static func sort_ids(ids: Array[int], songs: Array[Dictionary], mode: String, f: Dictionary, records: Dictionary) -> Array[int]:
	var groups := {}
	for i in ids:
		groups[i] = _group(songs[i], mode, f, records)
	var out: Array[int] = ids.duplicate()
	out.sort_custom(func(a: int, b: int) -> bool:
		if groups[a] != groups[b]:
			return groups[a] < groups[b]
		var c := String(songs[a]["path"]).naturalnocasecmp_to(String(songs[b]["path"]))
		if c != 0:
			return c < 0
		return a < b)
	return out


static func focus_course(song: Dictionary, f: Dictionary) -> String:
	var courses: Dictionary = song.get("courses", {})
	if f["course"] != "" and courses.has(f["course"]):
		return f["course"]
	for i in range(COURSES.size() - 1, -1, -1):
		if courses.has(COURSES[i]):
			return COURSES[i]
	return ""
