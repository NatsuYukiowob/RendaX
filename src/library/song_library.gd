class_name SongLibrary
extends RefCounted
## 曲庫：走 Songs/、分曲種、讀／寫索引快取、分幀掃 tja 檔頭。純邏輯，不碰場景。
## 曲種＝有 box.def 的資料夾（最外層那個），底下所有層的 tja 都屬於它；其餘進「未分類」箱。
## 兩個入口、同一個 _build：
## - begin()＋step()：走 Songs/、逐檔比對快取（大小＋修改時間），沒命中的掃檔頭；完成時 _dirty 就寫快取
##   （_dirty＝快取要重寫：有檔重掃或不見、箱資料或 has_audio 跟快取不同、快取舊版或有壞筆）。
## - load_cached()：只讀索引快取建曲庫，不碰 Songs/（Android 上每次檔案／目錄呼叫都過 JNI，2979 首走一趟 Songs/ 要 10 秒）。
##   快取（v2）因此另存曲庫根目錄 root、箱資料 boxes（dir -> box.def 解析後的 title／genre／explain）與每首的 has_audio。
##   v1 的快取 begin 照樣拿來比對（不必全部重掃檔頭），但算要重寫；load_cached 不收（沒有箱資料）。
## - verify()：begin＋step 一口氣跑完（AppMain 的背景執行緒）。
## - cancelled：別的執行緒設 true（AppMain 的背景比對）→ _walk 每個資料夾、step 每個檔、_build 每首都查，馬上收手（不寫快取、回 false）。
##   讀快取與寫快取各是一次呼叫，中途不查。

const DEFAULT_CACHE := "user://song_index.json"
const CACHE_VERSION := 2
const UNSORTED := "未分類"
## 舊版快取把非 UTF-8 的 tja 記成這個錯誤；現在 CP932 讀得進來，載入快取時這種項目當成沒快取（不升 CACHE_VERSION）。
## 只為了丟掉過時的快取項目而保留的舊字串。
const ERR_STALE_TRANSCODE := "需轉碼為 UTF-8"
## 這個字串必須跟 TjaHeader 回的 error 一致：只有它算進 skipped
const ERR_UNREADABLE := "無法讀取檔案"

static var cache_path: String = DEFAULT_CACHE

var boxes: Array[Dictionary] = []
var songs: Array[Dictionary] = []
var skipped: int = 0

var _root := ""
var _files: Array[String] = []          # Songs/ 下所有 tja 的相對路徑
var _box_dirs: Array[String] = []       # 有 box.def 的最外層資料夾
## 這次掃描各段花的毫秒（AppMain 印在 library: 行，手機上看慢在哪一段）：walk＝走目錄、cache＝讀快取、check＝逐檔比對與重掃、build＝建清單與寫快取
var timing := {"walk": 0, "cache": 0, "check": 0, "build": 0}
var _check_usec := 0
var _old: Dictionary = {}               # 讀進來的快取 path -> entry
var _entries: Dictionary = {}           # path -> {"size","mtime","hash","header"}（最終要寫的快取）
var _next := 0                          # 下一個要檢查的 _files 索引
var _rescanned := 0
var _root_ok := false
var _dirty := false
var _done := false
var _index: Dictionary = {}
var _boxes_meta: Dictionary = {}        # 這次建出來的箱資料 dir -> {title, genre, explain}（寫進快取）
var _old_boxes: Variant = null          # 快取裡的箱資料（沒有＝null）
var _from_cache := false                # _build 的箱資料與 has_audio 從快取拿（load_cached）
var _cache_file := cache_path           # 建實例當下的 cache_path（之後不再讀 static：背景執行緒裡也一樣；實例由主執行緒建）

## 別的執行緒設 true 就取消這一輪（_walk 每個資料夾、step 每個檔都查）
var cancelled := false


static func bar_index(genre: String) -> int:
	match genre:
		"J-POP": return 1
		"アニメ": return 3
		"どうよう": return 2
		"VOCALOID", "ボーカロイド": return 4
		"ゲームミュージック": return 5
		"ナムコオリジナル": return 6
		"クラシック": return 7
		"バラエティ", "バラエティー": return 8
	return 0


## 檔名／箱名的排序：自然序、不分大小寫；平手（a1／a01、只差大小寫）再比原字串。
## 一定要全序：sort_custom 平手時的順序看輸入順序，而 begin（走目錄）與 load_cached（快取 JSON 的鍵）的輸入順序不同，
## 平手的話兩邊建出來的清單順序不同 → 每次開 App 都判成「有變」。
static func name_less(a: String, b: String) -> bool:
	var c := a.naturalnocasecmp_to(b)
	return c < 0 if c != 0 else a < b


static func chart_key(song: Dictionary, course: String) -> String:
	return ChartKey.of_hash(song["hash"], course)


static func parse_box_def(text: String, dir_name: String) -> Dictionary:
	var kv := {}
	for line in text.trim_prefix("﻿").replace("\r", "").split("\n"):
		var s := line.strip_edges()
		if not s.begins_with("#"):
			continue
		var colon := s.find(":")
		if colon < 0:
			continue
		var key := s.substr(1, colon - 1).strip_edges().to_upper()
		if not kv.has(key):
			kv[key] = s.substr(colon + 1).strip_edges()
	var title: String = kv.get("TITLEJA", "")
	if title == "":
		title = kv.get("TITLE", "")
	if title == "":
		title = dir_name
	var explain := PackedStringArray()
	for prefix in ["BOXEXPLANATIONJA", "BOXEXPLANATION"]:
		for i in range(1, 4):
			var v: String = kv.get("%s%d" % [prefix, i], "")
			if v != "":
				explain.append(v)
		if not explain.is_empty():
			break
	return {"title": title, "genre": kv.get("GENRE", ""), "explain": explain}


func total() -> int:
	return _files.size()


## 這一輪還沒檢查（比對快取或掃描）的檔數；begin 之後等於 total()，掃完是 0
func pending() -> int:
	return 0 if _done else _files.size() - _next


## 這一輪真的掃了檔頭的檔數（快取沒命中的）；純靠快取的一輪是 0
func rescanned() -> int:
	return _rescanned


func abs_path(song: Dictionary) -> String:
	return _root.path_join(song["path"])


func find(path: String) -> int:
	return _index.get(path, -1)


## 只走目錄、讀快取、重設狀態；逐檔的 stat／比對／掃描都在 step()
func begin(songs_root: String) -> void:
	_reset(songs_root)
	var t0 := Time.get_ticks_usec()
	_root_ok = DirAccess.dir_exists_absolute(_root)
	if _root_ok:
		_walk("", false)
	_files.sort_custom(name_less)
	var t1 := Time.get_ticks_usec()
	timing["walk"] = (t1 - t0) / 1000
	if cancelled:
		return
	var cache := _load_cache()
	timing["cache"] = (Time.get_ticks_usec() - t1) / 1000
	_old = cache["files"]
	_old_boxes = cache["boxes"]
	if not cache["ok"] or cache["root"] != _root:
		_dirty = true   # 根目錄沒記或記的是別的：快取要重寫（不然之後 load_cached 永遠不收）


## 只從索引快取建曲庫，不碰 songs_root 底下任何東西（Android 上每次檔案／目錄呼叫都過 JNI）。
## 快取不在、版本不對、沒有箱資料、有壞筆、缺某首的 has_audio、記的根目錄不是 songs_root、建出來 0 首 → 回 false（曲庫留空）。
## 0 首不收：空的 Songs/ 開過一次就會寫出空快取，之後放了歌再開不能直接進空的選曲（要走逐幀掃描、有進度字）。
## 箱資料夾＝快取 boxes 的鍵（寫快取時只記有歌的箱：沒有歌的箱不影響歸屬）
func load_cached(songs_root: String) -> bool:
	_reset(songs_root)
	var cache := _load_cache()
	if not cache["exists"] or not cache["ok"] or cache["boxes"] == null or cache["root"] != _root:
		return false
	_entries = cache["files"]
	for p: String in _entries:
		if _entries[p]["header"]["error"] == "" and not _entries[p].has("has_audio"):
			return false
		_files.append(p)
	_files.sort_custom(name_less)
	_old_boxes = cache["boxes"]
	for d: String in _old_boxes:
		_box_dirs.append(d)
	_from_cache = true
	_build()
	_from_cache = false
	if songs.is_empty():
		_reset(songs_root)
		return false
	_done = true
	return true


func _reset(songs_root: String) -> void:
	_root = songs_root.trim_suffix("/")
	boxes = []
	songs = []
	skipped = 0
	_files = []
	_box_dirs = []
	_old = {}
	_old_boxes = null
	_entries = {}
	_boxes_meta = {}
	_next = 0
	_rescanned = 0
	_root_ok = false
	_dirty = false
	_done = false
	_from_cache = false
	_index = {}
	timing = {"walk": 0, "cache": 0, "check": 0, "build": 0}
	_check_usec = 0


## 整趟比對（begin＋step 到完成；AppMain 在背景執行緒裡叫）：回整趟毫秒，被取消回 -1
func verify(songs_root: String) -> int:
	var t0 := Time.get_ticks_usec()
	begin(songs_root)
	if not step(1 << 62):
		return -1
	return (Time.get_ticks_usec() - t0) / 1000


func step(budget_usec: int) -> bool:
	if _done:
		return true
	var t0 := Time.get_ticks_usec()
	while _next < _files.size():
		if cancelled:
			break
		var p := _files[_next]
		_next += 1
		_check(p)
		if Time.get_ticks_usec() - t0 >= budget_usec:
			break
	var t1 := Time.get_ticks_usec()
	_check_usec += t1 - t0
	if cancelled or _next < _files.size():
		return false   # 取消的一輪：不建清單、不寫快取（_walk 可能只走了一半）
	timing["check"] = _check_usec / 1000
	var keep := not (_root_ok and not (_files.is_empty() and not _old.is_empty()))
	if not keep:
		# 磁碟上不見的檔要從快取拿掉
		for p: String in _old:
			if not _entries.has(p):
				_dirty = true
	_build()
	if cancelled:
		return false   # _build 途中取消（手機上 _build 每首查一次音檔，約 1 秒）
	if keep:
		# 根目錄不在、或在但一個檔都走不到（Android 上讀不到資料夾就是這樣）而快取有東西：這次曲庫是空的，快取不動。
		# 真的清空的根分不出來，一樣留著
		_dirty = false
	elif _old_boxes == null or _boxes_meta != _old_boxes:
		_dirty = true   # 只改了 box.def（或舊版快取沒有箱資料）：快取也要跟著寫，不然下次 load_cached 拿到舊的
	if _dirty:
		_write_cache()
	timing["build"] = (Time.get_ticks_usec() - t1) / 1000
	_done = true
	return true


## 一個檔：大小與修改時間都沒變就沿用快取，否則掃檔頭＋算雜湊
func _check(p: String) -> void:
	var full := _root.path_join(p)
	var size := FileAccess.get_size(full) if FileAccess.file_exists(full) else -1
	var mtime := FileAccess.get_modified_time(full)
	var e: Variant = _old.get(p)
	if e != null and size >= 0 and e["size"] == size and e["mtime"] == mtime:
		_entries[p] = e
		return
	var header := TjaHeader.scan_file(full)
	var h := ChartKey.file_hash(full)
	if h == "" and header["error"] == "":
		header = TjaHeader.scan_bytes(PackedByteArray())
		header["error"] = ERR_UNREADABLE
	if header["error"] == ERR_UNREADABLE:
		mtime = -1   # 讀不到的檔：快取記 -1，比對不上 → 下次啟動重試（一次啟動只掃一次）
	_entries[p] = {"size": size, "mtime": mtime, "hash": h, "header": header}
	_rescanned += 1
	_dirty = true


func _walk(rel: String, in_box: bool) -> void:
	if cancelled:
		return
	var dir := _root.path_join(rel)
	var has_def := false
	for f in DirAccess.get_files_at(dir):
		var low := f.to_lower()
		if low == "box.def":
			has_def = true
		elif low.ends_with(".tja"):
			_files.append(rel.path_join(f) if rel != "" else f)
	if has_def and not in_box and rel != "":
		_box_dirs.append(rel)
		in_box = true
	for d in DirAccess.get_directories_at(dir):
		_walk(rel.path_join(d) if rel != "" else d, in_box)


func _build() -> void:
	var by_box := {}  # box 資料夾（"" ＝未分類）-> Array[String] 路徑
	for p in _files:
		var e: Dictionary = _entries[p]
		var err: String = e["header"]["error"]
		if err != "":
			if err == ERR_UNREADABLE:
				skipped += 1
			continue
		var owner := ""
		for b in _box_dirs:
			if p.begins_with(b + "/"):
				owner = b
				break
		if not by_box.has(owner):
			by_box[owner] = []
		by_box[owner].append(p)
	var dirs: Array[String] = []
	for d: String in by_box:
		if d != "":
			dirs.append(d)
	dirs.sort_custom(name_less)
	if by_box.has(""):
		dirs.append("")
	for d in dirs:
		var box := {"dir": d, "title": UNSORTED, "genre": "", "bar": 0, "explain": PackedStringArray(), "songs": [] as Array[int]}
		if d != "":
			var def: Dictionary
			if _from_cache:
				def = _old_boxes[d]   # load_cached 的 _box_dirs 就是快取 boxes 的鍵
			else:
				var def_name := "box.def"
				for f in DirAccess.get_files_at(_root.path_join(d)):
					if f.to_lower() == "box.def":
						def_name = f
				def = parse_box_def(TextDecode.text(FileAccess.get_file_as_bytes(_root.path_join(d).path_join(def_name))), d.get_file())
			_boxes_meta[d] = def
			box["title"] = def["title"]
			box["genre"] = def["genre"]
			box["bar"] = bar_index(def["genre"])
			box["explain"] = def["explain"]
		var bi := boxes.size()
		for p: String in by_box[d]:
			if cancelled:
				return   # 取消：清單只建了一半，step 不寫快取、回 false
			var e: Dictionary = _entries[p]
			var h: Dictionary = e["header"]
			var wave: String = h["wave"]
			var has_audio: bool
			if _from_cache:
				has_audio = e["has_audio"]
			else:
				has_audio = _has_audio_file(p, wave)
				if e.get("has_audio") != has_audio:
					e["has_audio"] = has_audio   # 音檔加了／拿掉了（tja 沒變）：快取也要重寫
					_dirty = true
			var song := {
				"path": p, "hash": e["hash"], "title": h["title"], "subtitle": h["subtitle"],
				"search": h["search"], "wave": wave,
				"has_audio": has_audio,
				"demostart": h["demostart"], "courses": h["courses"], "box": bi,
			}
			_index[p] = songs.size()
			box["songs"].append(songs.size())
			songs.append(song)
		boxes.append(box)


## 那首的音檔在不在（測試縫：每首查一次磁碟）
func _has_audio_file(p: String, wave: String) -> bool:
	return wave != "" and FileAccess.file_exists(_root.path_join(p).get_base_dir().path_join(wave))


## 讀快取：{"exists": 檔在嗎, "ok": 整份都好嗎（false＝要重寫）, "files": {path: 已驗證的 entry}, "boxes": 箱資料（沒有或壞＝null）,
## "root": 寫快取時的曲庫根目錄（沒有＝null）}；
## 壞的整份丟掉、壞的單筆略過（其餘照用）。v1（沒有箱資料）的 files 照用、算要重寫。不產生引擎 ERROR。
func _load_cache() -> Dictionary:
	var bad := {"exists": true, "ok": false, "files": {}, "boxes": null, "root": null}
	if not FileAccess.file_exists(_cache_file):
		return {"exists": false, "ok": true, "files": {}, "boxes": null, "root": null}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_cache_file)) != OK:
		return bad
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("version")) not in [TYPE_INT, TYPE_FLOAT] \
			or int(data["version"]) not in [1, CACHE_VERSION] or typeof(data.get("files")) != TYPE_DICTIONARY:
		return bad
	var files := {}
	var ok := int(data["version"]) == CACHE_VERSION
	for p: Variant in data["files"]:
		var e := _clean_entry(data["files"][p])
		if typeof(p) == TYPE_STRING and not e.is_empty() and e["header"]["error"] != ERR_STALE_TRANSCODE:
			files[p] = e
		else:
			ok = false   # 略過這筆（那個檔會重掃），快取要重寫
	var box_data: Variant = _clean_boxes(data.get("boxes")) if ok else null
	if ok and box_data == null:
		ok = false
	return {"exists": true, "ok": ok, "files": files, "boxes": box_data, "root": data.get("root")}


## 快取的箱資料整理成 _build 用的型別（explain 是 PackedStringArray）；不合格回 null
static func _clean_boxes(v: Variant) -> Variant:
	if typeof(v) != TYPE_DICTIONARY:
		return null
	var out := {}
	for d: Variant in v:
		var b: Variant = v[d]
		if typeof(d) != TYPE_STRING or typeof(b) != TYPE_DICTIONARY or typeof(b.get("title")) != TYPE_STRING \
				or typeof(b.get("genre")) != TYPE_STRING or typeof(b.get("explain")) != TYPE_ARRAY:
			return null
		var explain := PackedStringArray()
		for x: Variant in b["explain"]:
			if typeof(x) != TYPE_STRING:
				return null
			explain.append(x)
		out[d] = {"title": b["title"], "genre": b["genre"], "explain": explain}
	return out


## JSON 讀回的數字都是 float、欄位可能缺：整理成 begin／_build 預期的型別；不合格回 {}
static func _clean_entry(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var e: Dictionary = v
	var h: Variant = e.get("header")
	if typeof(h) != TYPE_DICTIONARY or typeof(e.get("hash")) != TYPE_STRING:
		return {}
	for k in ["size", "mtime"]:
		if typeof(e.get(k)) not in [TYPE_INT, TYPE_FLOAT]:
			return {}
	for k in ["error", "title", "subtitle", "search", "wave"]:
		if typeof(h.get(k)) != TYPE_STRING:
			return {}
	if typeof(h.get("demostart")) not in [TYPE_INT, TYPE_FLOAT] or typeof(h.get("courses")) != TYPE_DICTIONARY:
		return {}
	var courses := {}
	for c: Variant in h["courses"]:
		var cv: Variant = h["courses"][c]
		if typeof(c) != TYPE_STRING or typeof(cv) != TYPE_DICTIONARY \
				or typeof(cv.get("level")) not in [TYPE_INT, TYPE_FLOAT] or typeof(cv.get("branch")) != TYPE_BOOL:
			return {}
		courses[c] = {"level": int(cv["level"]), "branch": cv["branch"]}
	var out := {"size": int(e["size"]), "mtime": int(e["mtime"]), "hash": e["hash"], "header": {
		"error": h["error"], "title": h["title"], "subtitle": h["subtitle"], "search": h["search"],
		"wave": h["wave"], "demostart": float(h["demostart"]), "courses": courses}}
	if typeof(e.get("has_audio")) == TYPE_BOOL:
		out["has_audio"] = e["has_audio"]   # 沒有這欄（v1、或沒列出的歌）：load_cached 不收，begin 由 _build 補
	return out


func _write_cache() -> void:
	DirAccess.make_dir_recursive_absolute(_cache_file.get_base_dir())
	var tmp := _cache_file + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": CACHE_VERSION, "root": _root, "files": _entries, "boxes": _boxes_meta}))
	f.close()
	DirAccess.rename_absolute(tmp, _cache_file)
