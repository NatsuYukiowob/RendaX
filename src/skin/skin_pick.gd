class_name SkinPick
extends RefCounted

## 選這次用哪一套皮膚（PlayMain 與 AppMain 共用）：Skins/ 底下排序後第一個有必要素材的子資料夾；
## 沒有玩家皮膚才退到內建 Default（BuiltinSkin 展開在內部儲存）。有玩家皮膚時完全不碰內建：不開 zip、不算 md5、不建資料夾。

## 內建皮膚開關：環境變數 TAIKO_NO_BUILTIN_SKIN 設成非空值就預設關（tools/test.sh 會設，讓「沒有皮膚」的既有測試照舊）；測試可直接改
static var builtin_enabled: bool = not _env_disables(OS.get_environment("TAIKO_NO_BUILTIN_SKIN"))
## 內建皮膚展開到哪（空字串＝BuiltinSkin.default_parent()）；測試改成自己的暫存資料夾
static var builtin_parent := ""
## 已經為它印過「略過」警告的資料夾完整路徑（同一個行程只印一次，不然每次進選曲／開局都重印）；測試可清掉
static var _warned_skipped: Dictionary = {}


## 空字串視為沒設（與 Paths 讀 TAIKO_* 的方式一致），讓 `TAIKO_NO_BUILTIN_SKIN= 指令` 能臨時打開
static func _env_disables(value: String) -> bool:
	return not value.is_empty()


## skins_root 底下排序後第一個「至少解析得到一項必要素材」的子資料夾 → {root: 那個資料夾, builtin: false}；
## 沒有合格的 → 內建開著而且展得開 → {root: 內建的根, builtin: true}（被略過的資料夾各印一條警告）；
## 內建關著或展不開 → 退回舊行為：有子資料夾回第一個（不印略過），否則 {root: "", builtin: false}
static func pick(skins_root: String) -> Dictionary:
	var dirs := _dirs(skins_root)
	var skipped := PackedStringArray()
	for d in dirs:
		var dir := skins_root.path_join(d)
		# 判斷走 SkinLoader 自己認素材的方式（散裝檔與皮膚包都算），只查存在、不建 loader、不解析 manifest
		if SkinLoader.has_assets(dir):
			_warn_skipped(skins_root, skipped, " " + d)
			return {"root": dir, "builtin": false}
		skipped.append(d)
	if builtin_enabled:
		var root := BuiltinSkin.ensure(builtin_parent if not builtin_parent.is_empty() else BuiltinSkin.default_parent())
		if not root.is_empty():
			_warn_skipped(skins_root, skipped, "內建皮膚")
			return {"root": root, "builtin": true}
	if not dirs.is_empty():
		return {"root": skins_root.path_join(dirs[0]), "builtin": false}
	return {"root": "", "builtin": false}


## 改用了別的皮膚（instead＝「內建皮膚」或「 <資料夾名>」）才讓玩家知道被略過的資料夾為什麼沒被用
static func _warn_skipped(skins_root: String, skipped: PackedStringArray, instead: String) -> void:
	for d in skipped:
		var key := skins_root.path_join(d)
		if _warned_skipped.has(key):
			continue
		_warned_skipped[key] = true
		push_warning("皮膚資料夾 %s 裡沒有任何必要素材，略過、改用%s" % [d, instead])


static func _dirs(root: String) -> PackedStringArray:
	# 先查在不在：get_directories_at 對不存在的資料夾會印引擎 ERROR
	if not DirAccess.dir_exists_absolute(root):
		return PackedStringArray()
	var da := DirAccess.open(root)
	if da == null:
		# 存在卻列不出來（沒讀取權限）：玩家的皮膚可能就在裡面，讓他知道為什麼沒被用
		push_warning("皮膚資料夾 %s 讀不到，改用內建皮膚" % root)
		return PackedStringArray()
	var dirs := da.get_directories()
	dirs.sort()
	return dirs
