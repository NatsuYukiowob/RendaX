class_name ZipFixture
extends RefCounted

# 測試用：把 {entry 名: String 或 PackedByteArray} 照插入順序寫成一個 zip（資料夾自動建）。


static func make(path: String, entries: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var zp := ZIPPacker.new()
	var err := zp.open(path)   # 不寫在 assert() 裡：非 debug 執行檔會把整句拿掉，open 就不會執行
	assert(err == OK, "ZIPPacker.open 失敗：" + path)
	for name: String in entries:
		var v: Variant = entries[name]
		zp.start_file(name)
		zp.write_file(v if v is PackedByteArray else String(v).to_utf8_buffer())
		zp.close_file()
	zp.close()
