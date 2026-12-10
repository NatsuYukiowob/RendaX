class_name ZipImportPlan
extends RefCounted

# zip 匯入的 entry 分類（純函式）：每個 entry 要寫到 Songs 根底下的哪裡，或為何略過。
# 形狀：
#  - library：有任一個 box.def 不在 zip 根目錄。箱＝含 box.def 且沒有祖先也含 box.def 的資料夾；
#    曲庫根＝最淺的箱的上一層（同深度取字串排序第一個）；曲庫根底下的白名單檔 dst＝相對曲庫根的路徑。
#    例外（曲包 zip：某資料夾/box.def 底下 10 個曲種箱）：最外層的箱只有一個、底下還有別的箱 → 曲庫根＝這個箱自己
#    （它的 box.def 落在曲庫根 → root_def）。App 的箱不能巢狀，等於把「zip 根的 box.def 不算」往下套一層。
#  - loose：其餘。歌單位＝含 .tja 且沒有祖先也含 .tja 的資料夾；單位底下整個子樹 dst＝box_dir／單位最後一段／相對路徑。
#    zip 根目錄就有 .tja 時整包是一個單位，名字＝根目錄 tja 依 SongLibrary.name_less 排第一個的檔名去副檔名。
#  - none：沒有任何 tja。
# skipped 的 why：dir（資料夾）／unsafe（.. 或絕對路徑）／hidden（任一段以 . 開頭或 __MACOSX）／type（不在白名單）／
#   root_def（會落在 Songs 根的 box.def）／outside（library：不在曲庫根底下）／no_unit（loose：不在任何歌單位底下）。
# 判定順序：dir → unsafe → hidden → type → 形狀規則。box_dir 只用在 loose（""＝未分類）。

const AUDIO_EXT: Array[String] = ["ogg", "mp3", "wav"]


static func normalize(name: String) -> String:
	var n := name.replace("\\", "/")
	if n.begins_with("/") or _drive.search(n) != null:
		return ""
	var out: PackedStringArray = []
	for seg in n.split("/"):
		if seg == "..":
			return ""
		if seg != "" and seg != ".":
			out.append(seg)
	return "/".join(out)


static var _drive := RegEx.create_from_string("^[A-Za-z]:")


static func classify(names: PackedStringArray, box_dir: String) -> Dictionary:
	var skipped: Array[Dictionary] = []
	var kept: Array[Dictionary] = []   # {src, path, kind}
	for src in names:
		if src.ends_with("/") or src.ends_with("\\"):
			skipped.append({"src": src, "why": "dir"})
			continue
		var path := normalize(src)
		if path == "":
			skipped.append({"src": src, "why": "unsafe"})
			continue
		var segs := path.split("/")
		if segs[0] == "__MACOSX" or Array(segs).any(func(s: String): return s.begins_with(".")):
			skipped.append({"src": src, "why": "hidden"})
			continue
		var kind := _kind(segs[-1])
		if kind == "":
			skipped.append({"src": src, "why": "type"})
			continue
		kept.append({"src": src, "path": path, "kind": kind})
	var lib_root: Variant = _library_root(kept)
	var units := {} if lib_root != null else _loose_units(kept)
	var files: Array[Dictionary] = []
	for e in kept:
		var dst: String = _library_dst(e["path"], lib_root) if lib_root != null else _loose_dst(e["path"], units, box_dir)
		if dst.begins_with("!"):
			skipped.append({"src": e["src"], "why": dst.substr(1)})
		else:
			files.append({"src": e["src"], "dst": dst, "kind": e["kind"]})
	var shape := "none"
	if files.any(func(f: Dictionary): return f["kind"] == "tja"):
		shape = "library" if lib_root != null else "loose"
	return {"shape": shape, "files": files, "skipped": skipped}


static func _kind(base: String) -> String:
	if base.to_lower() == "box.def":
		return "def"
	var i := base.rfind(".")
	var ext := "" if i < 0 else base.substr(i + 1).to_lower()
	if ext == "tja":
		return "tja"
	return "audio" if ext in AUDIO_EXT else ""


# 曲庫根（"" ＝ zip 根）；不是曲庫形狀回 null。
static func _library_root(kept: Array[Dictionary]) -> Variant:
	var set := {}
	for e in kept:
		if e["kind"] == "def" and "/" in e["path"]:
			set[_parent(e["path"])] = true
	if set.is_empty():
		return null
	var boxes: Array[String] = []
	for d: String in set:
		if not _has_ancestor_in(d, set):
			boxes.append(d)
	if boxes.size() == 1 and set.size() > 1:
		return boxes[0]   # 其餘的箱都在它底下（每個箱往上一定接到某個最外層的箱）
	boxes.sort_custom(func(a: String, b: String): return a.count("/") < b.count("/") or (a.count("/") == b.count("/") and a < b))
	return _parent(boxes[0])


# 回 dst；開頭 "!" 表示略過、後面是 why。
static func _library_dst(path: String, root: String) -> String:
	var dst := path
	if root != "":
		if not path.begins_with(root + "/"):
			return "!outside"
		dst = path.substr(root.length() + 1)
	if "/" not in dst and dst.to_lower() == "box.def":
		return "!root_def"
	return dst


# 散歌形狀的歌單位：{"root_name": 根目錄有 tja 時整包的資料夾名（否則 ""）, "tops": 最上層含 tja 的資料夾 set}。整包只算一次。
static func _loose_units(kept: Array[Dictionary]) -> Dictionary:
	var dirs := {}
	var root_tjas: Array[String] = []
	for e in kept:
		if e["kind"] == "tja":
			var d := _parent(e["path"])
			if d == "":
				root_tjas.append(e["path"])
			else:
				dirs[d] = true
	var root_name := ""
	if not root_tjas.is_empty():
		root_tjas.sort_custom(SongLibrary.name_less)
		root_name = _stem(root_tjas[0])
	var tops := {}
	for d: String in dirs:
		if not _has_ancestor_in(d, dirs):
			tops[d] = true
	return {"root_name": root_name, "tops": tops}


static func _has_ancestor_in(d: String, set: Dictionary) -> bool:
	var a := _parent(d)
	while a != "":
		if set.has(a):
			return true
		a = _parent(a)
	return false


# 路徑運算一律自己切 "/"：Godot 的 get_base_dir／get_file／get_basename 會把 "x:/"、"//" 當磁碟或 URL 前綴特殊處理，
# 對不可信的 zip entry 名（例如 "Foo:/s/a.tja"）會得到不同結果甚至原地打轉。傳進來的都已 normalize，只有 "/" 分隔。
static func _parent(p: String) -> String:
	var i := p.rfind("/")
	return "" if i < 0 else p.substr(0, i)


static func _last(p: String) -> String:
	return p.substr(p.rfind("/") + 1)


static func _stem(p: String) -> String:
	var f := _last(p)
	var i := f.rfind(".")
	return f if i < 0 else f.substr(0, i)


static func _loose_dst(path: String, units: Dictionary, box_dir: String) -> String:
	if path.to_lower() == "box.def":
		return "!root_def"
	if units["root_name"] != "":
		return _join([box_dir, units["root_name"], path])
	var d := _parent(path)
	while d != "":
		if units["tops"].has(d):
			return _join([box_dir, _last(d), path.substr(d.length() + 1)])
		d = _parent(d)
	return "!no_unit"


static func _join(parts: Array[String]) -> String:
	return "/".join(parts.filter(func(p: String): return p != ""))
