class_name WavFixture
extends RefCounted
## 測試用：寫一個最小的 16-bit PCM mono RIFF WAVE（靜音）。
## 真實音檔不進 repo，需要「可以被 Godot 載入的音訊」時用這個產生。


static func write(path: String, samples: int = 200) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var data_bytes := samples * 2
	var buf := PackedByteArray()
	buf.append_array("RIFF".to_ascii_buffer())
	buf.append_array(_le(36 + data_bytes, 4))
	buf.append_array("WAVEfmt ".to_ascii_buffer())
	buf.append_array(_le(16, 4))
	buf.append_array(_le(1, 2))  # PCM
	buf.append_array(_le(1, 2))  # mono
	buf.append_array(_le(44100, 4))
	buf.append_array(_le(44100 * 2, 4))
	buf.append_array(_le(2, 2))
	buf.append_array(_le(16, 2))
	buf.append_array("data".to_ascii_buffer())
	buf.append_array(_le(data_bytes, 4))
	buf.resize(buf.size() + data_bytes)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(buf)
		f.close()


## 遞迴刪除測試產生的暫存目錄
static func rm_rf(path: String) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	for f in da.get_files():
		da.remove(f)
	for sub in da.get_directories():
		rm_rf(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func _le(value: int, width: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(width)
	if width == 2:
		b.encode_u16(0, value)
	else:
		b.encode_u32(0, value)
	return b
