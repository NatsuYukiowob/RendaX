class_name Paths
extends RefCounted
## App 讀寫的外部目錄。曲子與皮膚手動放到 App 專屬外部目錄，不需要儲存權限。
## PC 端用 adb push 放入：One UI 7 的 MTP 看不到 Android/。
## 路徑寫死主使用者（/storage/emulated/0）；Secure Folder、工作設定檔等其他使用者不支援。

const PACKAGE: String = "org.natsuyuki.taikopocket"


## 桌面上實跑 PlayMain 時用 TAIKO_FILES 覆寫（play.json／perf.json 的位置；手機上不會設）
static func external_files_dir(package: String) -> String:
	var override := OS.get_environment("TAIKO_FILES")
	if not override.is_empty():
		return override
	return "/storage/emulated/0/Android/data/%s/files" % package


## 桌面上測試／截圖時沒有 Android 路徑 → 用 TAIKO_SONGS／TAIKO_SKINS 覆寫（手機上不會設這兩個）
static func songs_dir(package: String) -> String:
	var override := OS.get_environment("TAIKO_SONGS")
	if not override.is_empty():
		return override
	return external_files_dir(package).path_join("Songs")


static func skins_dir(package: String) -> String:
	var override := OS.get_environment("TAIKO_SKINS")
	if not override.is_empty():
		return override
	return external_files_dir(package).path_join("Skins")
