class_name ZipImporter
extends RefCounted

# 把 zip 分析並寫進曲庫（Songs 根）。分類規則在 ZipImportPlan；這裡負責開檔、寫入與結果統計。
# 設計：analyze() 只開 zip、讀名單、判形狀，不寫任何東西；write() 才寫。可在背景執行緒跑，
# 主執行緒讀 done／total 顯示進度、設 cancelled 取消（每個檔開始前查）。
# 寫入一律先寫 <目的>.part 再改名蓋過去；同資料夾內非 tja 先寫、tja 最後（中途停下不會留下沒音檔的譜面）。
# 已寫的檔在取消／失敗時留著；目的檔內容相同不重寫（先比大小，同大小才讀來比）；LFS 指標檔不會蓋掉真音檔。
# 曲庫形狀的 X/box.def：只在 X 匯入前就存在、或這次真的要寫檔進 X/ 底下時寫；後者在那個檔寫入前補寫
# （中途停下時，已寫了歌的箱一定已有 box.def）。都不成立就不寫、不建資料夾、不進任何計數（進度照算已處理）。
# 讀 zip 用 ZipFile（以索引常數次讀檔；引擎的 ZIPReader 每次線性定位，整包是 O(n²)）。

const LFS_HEAD := "version https://git-lfs.github.com/spec/v1"
## LFS 預掃只讀比這小的音檔 entry（指標檔約 130 bytes；真音檔不可能小於 1KB，大的不讀，不把整包讀兩遍）
const LFS_PROBE_MAX := 1024
const SPACE_MARGIN := 16777216

const MSG_ADDED := "%d 曲を追加しました"
const MSG_UPDATED := "曲を更新しました"
const MSG_NO_CHANGE := "変更はありませんでした"
const MSG_SOON := "曲リストはまもなく更新されます"
const MSG_LFS := "音源が入っていない曲：%d（スキップ）"
const MSG_WRITE_FAILED := "書き込めませんでした"
const MSG_CANCELLED := "取り込みを中止しました"
const MSG_NO_SPACE := "空き容量が足りません"
const MSG_OPEN_FAILED := "zip を開けませんでした"
const MSG_NO_SONGS := "zip に曲が見つかりません"
const MSG_UNREADABLE := "読み込めなかったファイル：%d"

var cancelled := false
var done := 0
var total := 0
## stop：""／"cancelled"／"space"／"write"；unreadable：讀不到（或 0 位元組）而略過的檔案數（＝empty_skipped 的筆數）
var result := {"added": 0, "written": 0, "same": 0, "lfs_songs": 0, "open_failed": 0, "no_songs": 0, "stop": "", "unreadable": 0}
## 讀不到（壞 entry、加密、不支援的壓縮法）或讀出來是 0 位元組而略過的 entry（不寫、不動目的檔；結果面板列 MSG_UNREADABLE）
var empty_skipped: Array[String] = []

var _zips: Array[Dictionary] = []   # {path, names, shape}
var _index := {}     # 目前這包：名字 → 索引
var _pending := {}   # 目前這包：箱資料夾（相對 songs_root）→ 還沒寫的 box.def（Array[Dictionary]）
var _probed := {}    # 目前這包：LFS 預掃讀過的索引 → [內容, last_error]（_one 直接用，不讀第二次）


func analyze(paths: PackedStringArray) -> void:
	for p in paths:
		if cancelled:
			result["stop"] = "cancelled"
			return
		var zf := ZipFile.new()
		if zf.open(p) != OK:
			result["open_failed"] += 1
			continue
		var names := zf.names()
		zf.close()
		var shape: String = ZipImportPlan.classify(names, "")["shape"]
		if shape == "none":
			result["no_songs"] += 1
		_zips.append({"path": p, "names": names, "shape": shape})


func has_songs() -> bool:
	return _zips.any(func(z: Dictionary): return z["shape"] != "none")


func needs_box() -> bool:
	return _zips.any(func(z: Dictionary): return z["shape"] == "loose")


func write(songs_root: String, box_dir: String) -> void:
	if result["stop"] != "":
		return
	DirAccess.make_dir_recursive_absolute(songs_root)
	var plans: Array[Dictionary] = []   # {path, files}
	for z in _zips:
		var plan := ZipImportPlan.classify(z["names"], box_dir if z["shape"] == "loose" else "")
		if plan["shape"] == "none":
			continue   # 沒有 tja 的包（例如只有 box.def）整包不寫
		var files: Array[Dictionary] = plan["files"]
		files.sort_custom(_file_less)
		total += files.size()
		plans.append({"path": z["path"], "files": files, "library": plan["shape"] == "library"})
	var pre := {}   # 曲庫形狀的箱資料夾 → 匯入前就存在
	for plan in plans:
		if plan["library"]:
			for f: Dictionary in plan["files"]:
				if f["kind"] == "def":
					var box := _parent(f["dst"])
					pre[box] = DirAccess.dir_exists_absolute(songs_root.path_join(box))
	var lfs := {}   # 內容是 LFS 指標的音檔目的地（相對 songs_root，轉小寫）
	for plan in plans:
		var zf := ZipFile.new()
		if zf.open(plan["path"]) != OK:
			result["open_failed"] += 1
			continue
		_index = {}   # 名字 → 第一次出現的索引（撞名〈非 UTF-8 名解成同一個字串〉時取第一個）
		_pending = {}   # 沒寫出去的 box.def 留到包尾就丟掉
		if plan["library"]:
			# 先全部登記：箱裡直接放的檔可能排在 box.def 前面（"A.ogg" < "box.def"），不能等迴圈走到 box.def 才登記
			for f: Dictionary in plan["files"]:
				if f["kind"] == "def" and not pre.get(_parent(f["dst"]), true):
					var box := _parent(f["dst"])
					if not _pending.has(box):
						_pending[box] = []
					_pending[box].append(f)
		var names := zf.names()
		for i in names.size():
			if not _index.has(names[i]):
				_index[names[i]] = i
		# LFS 預掃：tja 可能排在它的音檔前面（音檔在子資料夾：父資料夾排序在後），寫任何檔之前先把小的音檔讀來看是不是指標。
		# 不動 done／total／計數；讀到的內容留給 _one 用（處理到那個音檔 entry 時照舊：指標不寫、讀不到照計）。
		_probed = {}
		for f: Dictionary in plan["files"]:
			var j: int = _index.get(f["src"], -1)
			if f["kind"] == "audio" and j >= 0 and not _probed.has(j) and zf.size(j) < LFS_PROBE_MAX:
				var b := _prescan_read(zf, j)
				_probed[j] = [b, zf.last_error]
				if _is_lfs(b):
					lfs[String(f["dst"]).to_lower()] = true
		for f: Dictionary in plan["files"]:
			if cancelled:
				result["stop"] = "cancelled"
			elif plan["library"] and f["kind"] == "def" and not pre.get(_parent(f["dst"]), true):
				pass   # 已登記在 _pending：這裡只算已處理；真的要寫檔進這個箱時才補寫（_flush_boxes，不再算進度）
			else:
				result["stop"] = _one(zf, _index.get(f["src"], -1), f, songs_root, lfs)
			if result["stop"] != "":
				zf.close()
				return
			done += 1
			_file_done(f["dst"])
		zf.close()


## 處理一個檔；回要不要停（""＝繼續）。
func _one(zf: ZipFile, i: int, f: Dictionary, songs_root: String, lfs: Dictionary) -> String:
	var dst: String = f["dst"]
	if dst == "" or ZipImportPlan.normalize(dst) != dst:
		return ""   # 不該發生（classify 已擋）；box_dir 帶 ".." 之類時也不會寫到曲庫外
	var data := PackedByteArray()
	var err := ""
	if _probed.has(i):
		data = _probed[i][0]
		err = _probed[i][1]
	elif i >= 0:
		data = zf.read(i)
		err = zf.last_error
	if data.is_empty():
		# 讀不到（size > 0：壞 entry、不支援的壓縮法等）或空 entry：都不寫、不動目的檔、不停止匯入
		if zf.size(i) > 0:
			print("zip import: 讀不到 %s" % err)   # last_error 已帶 entry 名
		empty_skipped.append(f["src"])
		result["unreadable"] += 1
		return ""
	var target := songs_root.path_join(dst)
	if f["kind"] == "audio":
		if _is_lfs(data):
			lfs[dst.to_lower()] = true
			return ""
	elif f["kind"] == "tja":
		var wave: String = TjaHeader.scan_bytes(data)["wave"]
		var wave_dst := ZipImportPlan.normalize(_join(_parent(dst), wave)) if wave != "" else ""
		if wave_dst != "" and lfs.has(wave_dst.to_lower()) and not FileAccess.file_exists(songs_root.path_join(wave_dst)):
			result["lfs_songs"] += 1
			return ""
	var existed := FileAccess.file_exists(target)
	if existed and FileAccess.get_size(target) == data.size() and _read_existing(target) == data:
		result["same"] += 1
		return ""
	var left := _space_left(songs_root)
	if left >= 0 and left < data.size() + SPACE_MARGIN:
		return "space"
	# 先查過這個檔的空間才補寫祖先箱的 box.def：空間不足停下時不留只有 box.def 的資料夾。
	# 已知例外：box.def 寫成了、接著這個檔寫入失敗（stop＝write）→ 會留下只有 box.def 的箱資料夾。
	var stop := _flush_boxes(zf, dst, songs_root)
	if stop != "":
		return stop
	if not _store(target, data):
		return "write"
	if not existed and f["kind"] == "tja":
		result["added"] += 1
	result["written"] += 1
	return ""


## 把 dst 的祖先箱（淺的先）還沒寫的 box.def 寫出去；回要不要停。
func _flush_boxes(zf: ZipFile, dst: String, songs_root: String) -> String:
	if _pending.is_empty():
		return ""
	var box := ""
	for seg in _parent(dst).split("/", false):
		box = _join(box, seg)
		if _pending.has(box):
			var defs: Array = _pending[box]
			_pending.erase(box)   # 先拿掉：寫 box.def 時又會走到這裡
			for f: Dictionary in defs:
				var stop := _one(zf, _index.get(f["src"], -1), f, songs_root, {})
				if stop != "":
					return stop
	return ""


## 寫 <target>.part 再改名成 target。路徑自己用 rfind("/") 切：dst 來自不可信的 entry 名，不交給會解讀 ":/"、"//" 的 Godot 路徑函式。
func _store(target: String, data: PackedByteArray) -> bool:
	var dir := _parent(target)
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var part := target + ".part"
	var fa := FileAccess.open(part, FileAccess.WRITE)   # 已知限制：不另外清 .part——中斷最多留一個孤兒，重新匯入同一包會蓋掉它
	if fa == null:
		return false
	# 寫入成功要三道都過：Android 的檔案後端 get_error() 只報 EOF，寫入失敗只反映在 store_buffer() 的回傳值；
	# 關檔後再量 .part 的大小（截斷時不改名，目的檔不動）
	var ok := _put_bytes(fa, data)
	ok = fa.get_error() == OK and ok
	fa.close()
	if not ok or FileAccess.get_size(part) != data.size() or DirAccess.rename_absolute(part, target) != OK:
		DirAccess.remove_absolute(part)
		return false
	return true


static func _is_lfs(data: PackedByteArray) -> bool:
	return data.size() >= LFS_HEAD.length() and data.slice(0, LFS_HEAD.length()) == LFS_HEAD.to_utf8_buffer()


# 同資料夾非 tja 先、tja 最後
static func _file_less(a: Dictionary, b: Dictionary) -> bool:
	var pa := _parent(a["dst"])
	var pb := _parent(b["dst"])
	if pa != pb:
		return pa < pb
	var ta: bool = a["kind"] == "tja"
	var tb: bool = b["kind"] == "tja"
	if ta != tb:
		return tb
	return a["dst"] < b["dst"]


static func _join(dir: String, name: String) -> String:
	return name if dir == "" else dir + "/" + name


static func _parent(p: String) -> String:
	var i := p.rfind("/")
	return "" if i < 0 else p.substr(0, i)


# 測試縫
func _read_existing(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


## 剩餘空間；-1＝不知道（開不了資料夾，或回 0 以下：Android 外部儲存暫時拿不到時回 0）→ 不擋，讓寫入結果決定
func _space_left(dir: String) -> int:
	var da := DirAccess.open(dir)
	if da == null:
		return -1
	var n := _raw_space_left(da)
	return -1 if n <= 0 else n


## 測試縫
func _raw_space_left(da: DirAccess) -> int:
	return da.get_space_left()


## 測試縫：LFS 預掃讀一個小音檔 entry
func _prescan_read(zf: ZipFile, i: int) -> PackedByteArray:
	return zf.read(i)


## 測試縫：寫 .part 的那一下；回 store_buffer() 的結果
func _put_bytes(fa: FileAccess, data: PackedByteArray) -> bool:
	return fa.store_buffer(data)


func _file_done(_dst: String) -> void:
	pass


static func result_lines(r: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	match r["stop"]:
		"cancelled": out.append(MSG_CANCELLED)
		"space": out.append(MSG_NO_SPACE)
		"write": out.append(MSG_WRITE_FAILED)
	if r["added"] > 0:
		out.append(MSG_ADDED % r["added"])
	elif r["written"] > 0 and r["stop"] == "":
		out.append(MSG_UPDATED)
	elif r["stop"] == "" and r["same"] > 0:
		out.append(MSG_NO_CHANGE)
	if r["lfs_songs"] > 0:
		out.append(MSG_LFS % r["lfs_songs"])
	var unreadable: int = r.get("unreadable", 0)
	if unreadable > 0:
		out.append(MSG_UNREADABLE % unreadable)
	if r["open_failed"] > 0:
		out.append(MSG_OPEN_FAILED)
	if r["no_songs"] > 0:
		out.append(MSG_NO_SONGS)
	if r["written"] > 0:
		out.append(MSG_SOON)
	if out.is_empty():
		out.append(MSG_NO_CHANGE)   # 保底：面板不可只有一顆 OK
	return out
