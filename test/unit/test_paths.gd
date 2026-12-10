extends GutTest


func test_external_files_dir_is_app_specific_storage() -> void:
	assert_eq(Paths.external_files_dir("a.b"), "/storage/emulated/0/Android/data/a.b/files")


func test_songs_and_skins_live_under_external_files_dir() -> void:
	assert_eq(Paths.songs_dir("a.b"), "/storage/emulated/0/Android/data/a.b/files/Songs")
	assert_eq(Paths.skins_dir("a.b"), "/storage/emulated/0/Android/data/a.b/files/Skins")


func test_env_override_for_desktop() -> void:
	# 桌面上跑測試／截圖沒有 Android 路徑
	OS.set_environment("TAIKO_SONGS", "/tmp/songs")
	OS.set_environment("TAIKO_SKINS", "/tmp/skins")
	assert_eq(Paths.songs_dir("a.b"), "/tmp/songs")
	assert_eq(Paths.skins_dir("a.b"), "/tmp/skins")
	OS.set_environment("TAIKO_SONGS", "")
	OS.set_environment("TAIKO_SKINS", "")
	assert_eq(Paths.songs_dir("a.b"), "/storage/emulated/0/Android/data/a.b/files/Songs")


func test_files_dir_env_override_for_desktop() -> void:
	# 桌面實跑 PlayMain 時 play.json／perf.json 的位置（手機上不會設）
	OS.set_environment("TAIKO_FILES", "/tmp/files")
	assert_eq(Paths.external_files_dir("a.b"), "/tmp/files")
	OS.unset_environment("TAIKO_FILES")
	assert_eq(Paths.external_files_dir("a.b"), "/storage/emulated/0/Android/data/a.b/files")


func test_package_is_fixed() -> void:
	assert_eq(Paths.PACKAGE, "org.natsuyuki.taikopocket")


func test_package_matches_export_preset() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	assert_eq(cfg.get_value("preset.0.options", "package/unique_name", ""), Paths.PACKAGE)
