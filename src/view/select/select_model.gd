class_name SelectModel
extends RefCounted
## 選曲畫面的狀態：在哪一層、游標、目前條件下看得到哪些歌、設定檔記什麼。純邏輯，不碰場景。
## 層：曲種層（GENRES）→ 曲名層（SONGS，box 是箱或 SEARCH_BOX）→ 難度面板（COURSES）。
## GENRES 層的 box 只是「上次開的箱」（-1＝沒有），畫面用它決定捲到哪；song 在 GENRES 層一律 -1。

enum Layer {GENRES, SONGS, COURSES}

const SEARCH_BOX := -2
const KEY_SONG := "select_song"
const KEY_COURSE := "select_course"
const KEY_FILTER := "select_filter"
const KEY_SORT := "select_sort"

var layer: Layer = Layer.GENRES
var box: int = -1
var song: int = -1
var course: String = ""
var filter: Dictionary = SongFilter.default_filter()
var sort: String = "name"

var recompute_count := 0   # 測試用：重算過幾次

var _lib: SongLibrary
var _match_cache: Dictionary = {}    # box_id -> 符合條件的歌（沒排序）
var _sorted_cache: Dictionary = {}   # box_id -> 符合而且排好序的歌
var _records: Dictionary = {}
var _settings: Settings
var _show_ura := false   # 同時有 oni 與 ura 時第四格顯示哪一個
var _stats: Dictionary = ScoreStore.course_stats({})   # 統計牌：setup／refresh_records 算一次


func setup(lib: SongLibrary, records: Dictionary, settings: Settings) -> void:
	_lib = lib
	_records = records
	_stats = ScoreStore.course_stats(records)
	_settings = settings
	_invalidate()
	layer = Layer.GENRES
	box = -1
	song = -1
	course = ""
	filter = SongFilter.from_settings(settings.get_value(KEY_FILTER, null))
	_invalidate()
	var s: Variant = settings.get_value(KEY_SORT, "name")
	sort = s if typeof(s) == TYPE_STRING and SongFilter.SORTS.has(s) else "name"
	var path: Variant = settings.get_value(KEY_SONG, "")
	if typeof(path) != TYPE_STRING or path == "":
		return   # 沒有記憶：曲種層（空字串不可被未分類箱接走）
	var idx := lib.find(path)
	box = int(lib.songs[idx]["box"]) if idx >= 0 else _box_of_path(path)
	if box < 0:
		return   # 那首與它的箱都不在了：曲種層
	var ids := _sorted(box)
	if ids.is_empty():
		return   # 那個箱沒有符合的歌：回曲種層，游標停在那個箱
	layer = Layer.SONGS
	song = idx if ids.has(idx) else ids[0]


## 不在曲庫裡的路徑原本屬於哪個箱：箱資料夾的最長前綴（未分類＝""，接住其餘）；都不合回 -1
func _box_of_path(path: String) -> int:
	var best := -1
	var best_len := -1
	for i in _lib.boxes.size():
		var d: String = _lib.boxes[i]["dir"]
		if (d == "" or path.begins_with(d + "/")) and d.length() > best_len:
			best = i
			best_len = d.length()
	return best


func refresh_records(records: Dictionary) -> void:
	_records = records
	_stats = ScoreStore.course_stats(records)
	_invalidate()
	if layer == Layer.COURSES:
		layer = Layer.SONGS
	_revalidate()


## 統計牌的資料（ScoreStore.course_stats）：setup() 與 refresh_records() 各算一次，其他時候不重算
func score_stats() -> Dictionary:
	return _stats


func box_ids() -> Array[int]:
	var out: Array[int] = []
	if _has_text():
		out.append(SEARCH_BOX)
	for i in _lib.boxes.size():
		out.append(i)
	return out


func box_count(box_id: int) -> int:
	return _matching(box_id).size()


## 目前的箱裡符合而且排好序的歌。回傳的是快取本身（條件沒變就是同一個陣列）：呼叫端只讀、不可改。
func song_ids() -> Array[int]:
	return [] if layer == Layer.GENRES else _sorted(box)


func _sorted(box_id: int) -> Array[int]:
	if not _sorted_cache.has(box_id):
		recompute_count += 1
		_sorted_cache[box_id] = SongFilter.sort_ids(_matching(box_id), _lib.songs, sort, filter, _records)
	return _sorted_cache[box_id]


## 條件、排序、成績、曲庫換了就要呼叫，下次問才重算
func _invalidate() -> void:
	_match_cache.clear()
	_sorted_cache.clear()


## open_box(box_id) 會不會成功（不改任何狀態；條件與 open_box 相同）
func can_open_box(box_id: int) -> bool:
	if box_id == SEARCH_BOX:
		if not _has_text():
			return false
	elif box_id < 0 or box_id >= _lib.boxes.size():
		return false
	return not _matching(box_id).is_empty()


func open_box(box_id: int) -> bool:
	if not can_open_box(box_id):
		return false
	box = box_id
	layer = Layer.SONGS
	song = -1
	song = _keep_or_first(-1)
	return true


func close_box() -> void:
	layer = Layer.GENRES
	song = -1


## open_song(song_id) 會不會成功（不改狀態；條件與 open_song 相同）
func can_open_song(song_id: int) -> bool:
	return layer != Layer.GENRES and song_ids().has(song_id) and _lib.songs[song_id]["has_audio"]


func open_song(song_id: int) -> bool:
	if not can_open_song(song_id):
		return false
	song = song_id
	course = _default_cursor()
	_show_ura = course == "ura"
	layer = Layer.COURSES
	return true


func close_song() -> void:
	if layer == Layer.COURSES:
		layer = Layer.SONGS


func cards() -> PackedStringArray:
	var out := PackedStringArray()
	if song < 0:
		return out
	var cs := _courses()
	for c in ["easy", "normal", "hard"]:
		if cs.has(c):
			out.append(c)
	var fourth := _fourth()
	if fourth != "":
		out.append(fourth)
	return out


## 這首歌同時有 oni 與 ura（SelectDraw.shown_course 的交替條件用）
func has_oni_and_ura(song_id: int) -> bool:
	var cs: Dictionary = _lib.songs[song_id]["courses"]
	return cs.has("oni") and cs.has("ura")


func can_flip() -> bool:
	if song < 0:
		return false
	var cs := _courses()
	return cs.has("oni") and cs.has("ura")


func flip() -> void:
	if not can_flip():
		return
	var on_fourth := course == "oni" or course == "ura"
	_show_ura = not _show_ura
	if on_fourth:
		course = _fourth()


func tap_course(c: String) -> bool:
	if layer != Layer.COURSES or song < 0 or not _courses().has(c):
		return false
	if c != course:
		course = c
		if c == "oni" or c == "ura":
			_show_ura = c == "ura"
		return false
	# 記住「上次選的歌／難度」：開打的同一刻存，畫面馬上被換掉、提示看不到；寫不進去只有設定檔那則 push_warning
	_settings.set_values({KEY_SONG: _lib.songs[song]["path"], KEY_COURSE: c})
	return true


func back() -> bool:
	match layer:
		Layer.COURSES:
			layer = Layer.SONGS
			return true
		Layer.SONGS:
			close_box()
			return true
	return false


## 篩選字典要是完整的（SongFilter.default_filter() 的副本改出來的）；text 不從這裡改，用 set_text。
## 回傳：存進設定檔了 → true；寫不進去 → false（記憶體裡照樣生效；呼叫端決定要不要提示）
func set_filter(f: Dictionary) -> bool:
	var text: String = filter["text"]
	filter = f.duplicate()
	filter["text"] = text
	_invalidate()
	var ok := _save_filter()
	_revalidate()
	return ok


## 回傳同 set_filter
func set_sort(mode: String) -> bool:
	sort = mode if SongFilter.SORTS.has(mode) else "name"
	_invalidate()
	var ok := _settings.set_value(KEY_SORT, sort)
	_revalidate()
	return ok


func set_text(t: String) -> void:
	filter["text"] = t
	_invalidate()
	if _has_text():
		# 一律進搜尋箱（含從搜尋箱退到曲種層之後再改字）；原本那首還在結果裡就留著
		box = SEARCH_BOX
		layer = Layer.SONGS
	else:
		_leave_search()
	_revalidate()


## 回傳同 set_filter
func clear_conditions() -> bool:
	filter = SongFilter.default_filter()
	_invalidate()
	var ok := _save_filter()
	_leave_search()
	_revalidate()
	return ok


func record_of(song_id: int, c: String) -> Dictionary:
	if song_id < 0 or song_id >= _lib.songs.size():
		return {}
	var r: Variant = _records.get(SongLibrary.chart_key(_lib.songs[song_id], c))
	return r if typeof(r) == TYPE_DICTIONARY else {}


func bar_course(song_id: int) -> String:
	return SongFilter.focus_course(_lib.songs[song_id], filter)


func _has_text() -> bool:
	return String(filter["text"]).strip_edges() != ""


func _save_filter() -> bool:
	var f := filter.duplicate()
	f.erase("text")
	return _settings.set_value(KEY_FILTER, f)


func _leave_search() -> void:
	if box == SEARCH_BOX and not _has_text():
		layer = Layer.GENRES
		box = -1
		song = -1


## 某個箱（或 SEARCH_BOX）裡符合目前條件的歌，沒排序
func _matching(box_id: int) -> Array[int]:
	if not _match_cache.has(box_id):
		recompute_count += 1
		_match_cache[box_id] = _compute_matching(box_id)
	return _match_cache[box_id]


func _compute_matching(box_id: int) -> Array[int]:
	var out: Array[int] = []
	if box_id == SEARCH_BOX:
		for i in _lib.songs.size():
			out.append(i)
	elif box_id >= 0 and box_id < _lib.boxes.size():
		out.assign(_lib.boxes[box_id]["songs"])
	return out.filter(func(i: int) -> bool: return SongFilter.matches(_lib.songs[i], filter, _records))


## 目前的歌還在清單裡就留著，否則第一首；清單空＝-1
func _keep_or_first(current: int) -> int:
	var ids := song_ids()
	if ids.is_empty():
		return -1
	return current if ids.has(current) else ids[0]


## 條件或排序或成績變了之後：曲名層要把 song 對齊清單
func _revalidate() -> void:
	if layer == Layer.GENRES:
		return
	var kept := _keep_or_first(song)
	if layer == Layer.COURSES and kept != song:
		layer = Layer.SONGS
	song = kept


func _courses() -> Dictionary:
	return _lib.songs[song]["courses"] if song >= 0 else {}


func _fourth() -> String:
	var cs := _courses()
	if cs.has("oni") and cs.has("ura"):
		return "ura" if _show_ura else "oni"
	if cs.has("oni"):
		return "oni"
	return "ura" if cs.has("ura") else ""


func _default_cursor() -> String:
	var cs := _courses()
	var want: String = filter["course"]
	if want != "" and cs.has(want):
		return want
	var saved: Variant = _settings.get_value(KEY_COURSE, "")
	if typeof(saved) == TYPE_STRING and cs.has(saved):
		return saved
	for i in range(SongFilter.COURSES.size() - 1, -1, -1):
		if cs.has(SongFilter.COURSES[i]):
			return SongFilter.COURSES[i]
	return ""
