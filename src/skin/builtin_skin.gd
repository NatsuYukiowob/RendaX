class_name BuiltinSkin
extends RefCounted

## 把包在安裝檔裡的皮膚 zip 展開成真實資料夾：SkinLoader 與皮膚打包都要用檔案路徑，讀不了 PCK 裡的 zip。
##
## 配置：<parent>/Default（皮膚）、<parent>/Default.stamp（zip 的 md5）、<parent>/Default.tmp（展開中）。
## 先全部展開到 Default.tmp，再改名成 Default，最後才寫 stamp：任何時刻中斷，stamp 都不會蓋住半套的資料夾。
## 「Default 在、stamp 內容＝zip 的 md5」就直接用，不逐檔比對（每次啟動都付不起）；
## 代價是使用者手動刪掉皮膚裡的檔不會自動修復——刪掉 Default 或 stamp 下次啟動就會重展。
## 失敗一律回 ""、只 push_warning 一條，並盡量不留下能被誤用的 Default／stamp／tmp。

const ZIP := "res://skins/default.zip"
const NAME := "Default"


## 內建皮膚展開後的上層資料夾（絕對路徑）
static func default_parent() -> String:
	return OS.get_user_data_dir().path_join("skins")


## 確保 parent/Default 是 zip_path 的完整展開；回皮膚根（絕對路徑），失敗回 ""
static func ensure(parent: String, zip_path := ZIP) -> String:
	if not parent.is_absolute_path() or parent.contains("://"):
		# 空字串或相對路徑會落在工作目錄底下、後面的清理會刪到不該刪的東西；user://、res:// 回傳的根不是檔案系統路徑：都什麼都不做
		push_warning("內建皮膚展不開：上層資料夾不是絕對路徑：" + parent)
		return ""
	var root := parent.path_join(NAME)
	var stamp := root + ".stamp"
	var tmp := root + ".tmp"
	# 先確認檔在：get_md5 對不存在的檔會印引擎錯誤
	var md5 := FileAccess.get_md5(zip_path) if FileAccess.file_exists(zip_path) else ""
	if md5 == "":
		return _fail("讀不到 " + zip_path, tmp, root, stamp)
	if DirAccess.dir_exists_absolute(root) and FileAccess.file_exists(stamp) and FileAccess.get_file_as_string(stamp) == md5:
		return root
	if not _clear(tmp, root, stamp):
		return _fail("清不掉舊的內容", tmp, root, stamp)
	var why := _extract(zip_path, tmp)
	if why == "" and DirAccess.rename_absolute(tmp, root) != OK:
		why = "Default.tmp 改不了名"
	if why == "":
		why = _write(stamp, md5.to_utf8_buffer())
	if why != "":
		return _fail(why, tmp, root, stamp)
	return root


static func _fail(why: String, tmp: String, root: String, stamp: String) -> String:
	_clear(tmp, root, stamp)
	push_warning("內建皮膚展不開：" + why)
	return ""


## 三個路徑不論是檔案還是資料夾都清掉；回傳是不是真的都清乾淨了（刪除的回傳值不可信，所以事後再查）
static func _clear(tmp: String, root: String, stamp: String) -> bool:
	var clean := true
	for p in [tmp, stamp, root]:
		if _is_link(p):
			DirAccess.remove_absolute(p)   # 只拿掉連結本身；不往下走，連結目標在這個資料夾之外
		elif DirAccess.dir_exists_absolute(p):
			_rm_rf(p)
		elif FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
		clean = clean and not _is_link(p) and not DirAccess.dir_exists_absolute(p) and not FileAccess.file_exists(p)
	return clean


## 成功回 ""，否則回原因
static func _extract(zip_path: String, dst: String) -> String:
	var zf := ZipFile.new()
	if zf.open(zip_path) != OK:
		return "zip 打不開：" + zf.last_error
	var why := ""
	var names := zf.names()
	for n in names:
		if not _safe(n):
			why = "不安全的項目名：" + n
			break
	if why == "" and DirAccess.make_dir_recursive_absolute(dst) != OK:
		why = "建不了資料夾 " + dst
	var i := 0
	while why == "" and i < names.size():
		var data := zf.read(i)
		if data.size() != zf.size(i):
			why = "讀不出 %s：%s" % [names[i], zf.last_error]
		else:
			why = _write(dst.path_join(names[i]), data)
		i += 1
	zf.close()
	return why


static func _safe(n: String) -> bool:
	return n != "" and not n.begins_with("/") and not n.ends_with("/") and not n.contains("\\") and not ".." in n.split("/")


## 寫完讀回大小：Android 的 FileAccess.get_error() 不反映寫入失敗。
## 整條「寫入失敗」的路徑在桌面造不出來，只有 _size_ok 這個判斷被單元測試釘住。
static func _write(path: String, data: PackedByteArray) -> String:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return "建不了資料夾 " + path.get_base_dir()
	var fa := FileAccess.open(path, FileAccess.WRITE)
	if fa == null:
		return "開不了 " + path
	var ok := fa.store_buffer(data)
	fa.close()
	if not ok or not _size_ok(path, data.size()):
		return "寫入不完整 " + path
	return ""


static func _size_ok(path: String, n: int) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_size(path) == n


## 符號連結（含目標不存在的）：dir_exists／file_exists 會跟著連結走，要另外問
static func _is_link(path: String) -> bool:
	var da := DirAccess.open(path.get_base_dir())
	return da != null and da.is_link(path.get_file())


static func _rm_rf(path: String) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	# 隱藏項目（"." 開頭）也要列出來，否則資料夾刪不掉；導覽項（. 與 ..）維持不列，免得走出這個資料夾
	da.include_hidden = true
	da.include_navigational = false
	for f in da.get_files():
		da.remove(f)
	for sub in da.get_directories():
		var child := path.path_join(sub)
		if _is_link(child):
			DirAccess.remove_absolute(child)
		else:
			_rm_rf(child)
	DirAccess.remove_absolute(path)
