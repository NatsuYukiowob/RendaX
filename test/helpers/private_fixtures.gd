class_name PrivateFixtures
extends RefCounted
## test/private/ 放第三方或個人的夾具，不公開；沒有它的環境（公開版）相關測試記成 pending。
## 「私有夾具不在就 pending」只在這裡決定。

const DIR := "res://test/private/"


static func path(rel: String) -> String:
	return DIR + rel


## 私有夾具（檔案或資料夾）在不在。掃資料夾這類「有就多測一些」的測試用它，不用 missing()（那會把整個測試記成 pending）。
static func exists(rel: String) -> bool:
	var p := path(rel)
	return FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)


## 檔案或資料夾不在：把這個測試記成 pending 並回 true（呼叫端 return）。
static func missing(t: GutTest, rel: String) -> bool:
	if exists(rel):
		return false
	t.pending("沒有私有夾具：" + rel)
	return true


## 私有的成績夾具（test/private/result/<name>.json）的欄位。檔不在回空字典：呼叫端先用 missing() 擋。
static func result(name: String = "src") -> Dictionary:
	return _json(path("result/%s.json" % name))


## 釘死的期望值（test/private/expected.json）：只放不存在於任何夾具、又不能從夾具本身讀回來的數字（讀回來就是自己對自己）。
static func expected() -> Dictionary:
	return _json(path("expected.json"))


static func _json(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return parsed if parsed is Dictionary else {}
