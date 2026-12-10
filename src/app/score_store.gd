class_name ScoreStore
extends RefCounted
## 每張譜的最佳成績，存 user://scores.json：
##   {"version": 1, "records": {<ChartKey>: {"score","good","ok","bad","roll","max_combo","crown","plays","last","kiwami"}}}
## 分數嚴格大於舊的才換（連同良／可／不可／連打／最大連段）；王冠取歷來最高、與分數獨立；plays 每次 +1。
## 整檔先寫 <path>.tmp 再改名蓋過去；改名前先把現有的主檔改名成 <path>.prev（上一份備份，蓋掉更舊的；這步失敗只警告）。
## 讀不懂的檔（含 0 位元組）或 version≠1：原檔改名 <path>.bad-<unix 秒> 留著。主檔讀不懂或不存在 → 改讀 <path>.prev
## （Godot 沒有 fsync，改名後斷電主檔可能是 0 位元組）；.prev 也不存在或讀不懂 → 從空的開始，.prev 不搬也不刪。
## 備份用改名、不用複製：改名留下的是舊的那個檔（資料早就落到磁碟），複製出來的是剛寫的檔，斷電時跟主檔一樣可能是空的
## （前提是兩次存檔之間至少隔一首歌的時間）。tmp → 主檔失敗時把 .prev 搬回主檔（搬不回去就留在 .prev）。
## 主檔不存在也會改讀 .prev（存檔中途被殺：主檔已搬走、tmp 還沒改名）→ 想清空成績要把主檔與 .prev 都刪掉。
## kiwami＝該譜的極スコア（成績段位的分母）：submit 帶 >0 而且「這次換了最佳分數」或「舊值是 0」才寫入（score 與 kiwami 來自同一局；分岐譜每局音符數不同），帶 0 保留舊值；舊紀錄沒有這欄讀成 0。
## 寫不進去只 push_warning，記憶體裡的紀錄照樣更新。ScoreStore.new() 不連檔案、只在記憶體。
## submit() 回傳「這次真的寫進磁碟」（tmp 寫成功而且改名成功）；只在記憶體、搬不開壞檔而停寫、寫 tmp 或改名失敗都是 false。

const DEFAULT_PATH := "user://scores.json"
const VERSION := 1
const CROWNS: Array[String] = ["", "clear", "fc", "perfect"]

## 測試改指暫存檔用；正式執行不動它
static var path: String = DEFAULT_PATH

var _records: Dictionary = {}
var _path: String = ""  # "" ＝ 只在記憶體
var _writable := true  # 讀不懂的原檔搬不開時 false：不寫磁碟，免得蓋掉它
# 測試縫：搬檔（回 Error）、寫 tmp（回成功與否）；預設是真的實作
var _rename: Callable = DirAccess.rename_absolute
var _write_tmp: Callable = _write_text


static func load_default() -> ScoreStore:
	var s := ScoreStore.new()
	s._path = path
	s._load()
	return s


## 這一局分數相對舊紀錄要不要顯示「ベストスコア更新」：沒有舊紀錄 → 不顯示；嚴格大於 → 顯示、diff＝新−舊
static func best_update(prev: Dictionary, score: int) -> Dictionary:
	if prev.is_empty() or score <= int(prev.get("score", 0)):
		return {"shown": false, "diff": 0}
	return {"shown": true, "diff": score - int(prev["score"])}


func get_record(key: String) -> Dictionary:
	return _records.get(key, {}).duplicate()


func all_records() -> Dictionary:
	return _records.duplicate(true)


## 紀錄的成績段位：kiwami > 0 → Rules.score_rank(score, kiwami)；否則 0（score_rank() 的「未達／沒有段位」值）
static func rank_of(record: Dictionary) -> int:
	var m := int(record.get("kiwami", 0))
	return Rules.score_rank(int(record.get("score", 0)), m) if m > 0 else 0


## 成績檔所有おに與裏的紀錄（鍵以 ":oni" 或 ":ura" 結尾；歌已不在曲庫也算）的統計牌資料：
## rank＝7 格，第 i 格＝段位 i+1 的筆數（段位 0 不算）；crown＝3 格，clear／fc／perfect 的筆數（沒王冠不算）
static func course_stats(records: Dictionary) -> Dictionary:
	var rank := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	var crown := PackedInt32Array([0, 0, 0])
	for key: String in records:
		if not (key.ends_with(":oni") or key.ends_with(":ura")):
			continue
		var rec: Dictionary = records[key]
		var r := rank_of(rec)
		if r >= 1 and r <= rank.size():
			rank[r - 1] += 1
		var c := CROWNS.find(str(rec.get("crown", "")))
		if c >= 1 and c <= crown.size():
			crown[c - 1] += 1
	return {"rank": rank, "crown": crown}


func submit(key: String, s: Judge.Summary, date: String, kiwami: int = 0) -> bool:
	var r: Dictionary = _records.get(key, {})
	var replaced := r.is_empty() or s.score > int(r["score"])
	if replaced:
		r = {
			"score": s.score, "good": s.good, "ok": s.ok, "bad": s.bad,
			"roll": s.roll_hits, "max_combo": s.max_combo,
			"crown": r.get("crown", ""), "plays": r.get("plays", 0), "last": date,
			"kiwami": r.get("kiwami", 0),
		}
	if CROWNS.find(s.crown) > CROWNS.find(r["crown"]):
		r["crown"] = s.crown
	r["plays"] = int(r["plays"]) + 1
	r["last"] = date
	# kiwami 跟著分數換（分岐譜的 kiwami 依路線而不同，score 與 kiwami 要來自同一局）；舊紀錄沒有這個欄位（0）就補上
	if kiwami > 0 and (replaced or int(r["kiwami"]) == 0):
		r["kiwami"] = kiwami
	_records[key] = r
	return _save()


func _load() -> void:
	if FileAccess.file_exists(_path):
		var main: Variant = _read_records(_path)
		if main != null:
			_records = main
			return
		_set_aside()
	var prev: Variant = _read_records(_path + ".prev")
	if prev != null:
		_records = prev
		push_warning("成績檔讀不懂或不見了，這次用上一份備份：%s.prev" % _path)


## 讀一個成績檔 → 紀錄字典（逐筆 _clean，壞的那筆略過）；不存在或讀不懂回 null
static func _read_records(file_path: String) -> Variant:
	if not FileAccess.file_exists(file_path):
		return null
	# 不用 JSON.parse_string：壞檔時它會印 ERROR，這裡壞檔是預期內的情況
	var json := JSON.new()
	var text := FileAccess.get_file_as_string(file_path)
	var data: Variant = json.data if json.parse(text) == OK else null
	if not (data is Dictionary and data.get("version") is float and data["version"] == VERSION and data.get("records") is Dictionary):
		return null
	var out := {}
	for key: Variant in data["records"]:
		var rec := _clean(data["records"][key])
		if key is String and not rec.is_empty():
			out[key] = rec
	return out


## 讀進來的一筆 → 整數欄位的紀錄；不是物件回 {}
static func _clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var out := {}
	for k in ["score", "good", "ok", "bad", "roll", "max_combo", "plays", "kiwami"]:
		out[k] = int(raw[k]) if raw.get(k) is float else 0
	out["crown"] = raw["crown"] if raw.get("crown") is String and raw["crown"] in CROWNS else ""  # 先看型別：Nil／數字拿去 typed Array 找會印引擎 ERROR
	out["last"] = raw["last"] if raw.get("last") is String else ""
	return out


func _set_aside() -> void:
	var dest := "%s.bad-%d" % [_path, int(Time.get_unix_time_from_system())]
	var n := 1
	while FileAccess.file_exists(dest):  # 同一秒壞兩次也不蓋掉前一份
		dest = "%s.bad-%d-%d" % [_path, int(Time.get_unix_time_from_system()), n]
		n += 1
	var err: int = _rename.call(_path, dest)
	if err != OK:
		_writable = false
		push_warning("成績檔讀不懂、也搬不開（%s）：這次執行不寫磁碟，原檔保留：%s" % [error_string(err), _path])


## 真的寫進磁碟才 true
func _save() -> bool:
	if _path == "" or not _writable:
		return false
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var tmp := _path + ".tmp"
	var text := JSON.stringify({"version": VERSION, "records": _records}, "\t")
	if not _write_tmp.call(tmp, text):
		push_warning("成績檔寫不進去：%s" % tmp)
		DirAccess.remove_absolute(tmp)  # 寫壞的 tmp 不能蓋掉好檔
		return false
	var backed_up := false  # 這次有把主檔搬成 .prev：最後一步失敗時要搬回來
	if FileAccess.file_exists(_path):
		var perr: int = _rename.call(_path, _path + ".prev")
		backed_up = perr == OK
		if perr != OK:
			push_warning("成績檔備份失敗（%s）：%s.prev 沒更新" % [error_string(perr), _path])
	var err: int = _rename.call(tmp, _path)
	if err != OK:
		push_warning("成績檔改名失敗：%s（%s）" % [_path, error_string(err)])
		if backed_up:
			var berr: int = _rename.call(_path + ".prev", _path)
			if berr != OK:
				push_warning("成績檔搬不回去（%s）：上一份留在 %s.prev" % [error_string(berr), _path])
		DirAccess.remove_absolute(tmp)
		return false
	return true


static func _write_text(file_path: String, text: String) -> bool:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(text)
	f.flush()
	ok = ok and f.get_error() == OK
	f.close()
	return ok
