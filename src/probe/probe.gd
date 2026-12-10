extends Control
## 探針：實測 Android 上 user:// 與外部 files 目錄的實際位置與讀寫能力。
## 結果同時顯示在畫面與 logcat（print → tag "godot"），依此決定 SongLibrary 掃哪裡。


func _ready() -> void:
	var lines: PackedStringArray = []
	lines.append("user_data_dir: " + OS.get_user_data_dir())
	var ext: String = Paths.external_files_dir(Paths.PACKAGE)
	lines.append("external: " + ext)
	var songs: String = Paths.songs_dir(Paths.PACKAGE)
	lines.append("mkdir Songs: " + error_string(DirAccess.make_dir_recursive_absolute(songs)))
	var dir: DirAccess = DirAccess.open(songs)
	if dir == null:
		lines.append("open Songs: " + error_string(DirAccess.get_open_error()))
	else:
		lines.append("Songs entries: " + ", ".join(dir.get_directories() + dir.get_files()))
	var f: FileAccess = FileAccess.open(ext.path_join("probe-write.txt"), FileAccess.WRITE)
	if f == null:
		lines.append("write: " + error_string(FileAccess.get_open_error()))
	else:
		f.store_string(Time.get_datetime_string_from_system())
		f.close()
		lines.append("write: OK")
	for line in lines:
		print("[probe] " + line)
	($Report as Label).text = "\n".join(lines)
