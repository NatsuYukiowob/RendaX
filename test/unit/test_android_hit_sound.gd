extends GutTest

# Android 的 SoundPool 只能在實機驗；
# 這裡只確定桌面／headless 不會去碰 JavaClassWrapper，PlaySession 會退回 Godot 自己的 player。


func test_not_android_returns_null() -> void:
	assert_null(AndroidHitSound.create(PackedStringArray(["/x/don.ogg", "/x/ka.ogg"]), "Linux"))


func test_no_paths_returns_null() -> void:
	assert_null(AndroidHitSound.create(PackedStringArray(), "Android"))


func test_session_falls_back_to_godot_players_off_android() -> void:
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_null(s._pool, "桌面不建 SoundPool")


func test_report_counts_sounds_the_pool_accepted() -> void:
	var h := AndroidHitSound.new()
	h._ids = PackedInt32Array([3, 0, 5])  # load() 回 0＝那個檔沒載成
	assert_eq(h.report(), "pool queued=2/3")
