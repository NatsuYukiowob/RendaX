class_name ChartKey
extends RefCounted
## 譜面鍵 "<sha256 hex>:<course>"：成績檔用它認「同一張譜」。
## 雜湊對象是 tja 檔的原始位元組，去掉開頭 BOM、把 \r\n 換成 \n 之後的結果
## （不經 parser、不解碼成字串）→ 資料夾改名、CRLF↔LF、有無 BOM 都是同一個鍵。


## tja 內容的雜湊（兩步的第一步；曲庫索引每個 tja 只算一次）。讀不到回 ""
static func file_hash(tja_path: String) -> String:
	if not FileAccess.file_exists(tja_path):
		return ""
	var f := FileAccess.open(tja_path, FileAccess.READ)
	if f == null:
		return ""
	var raw := f.get_buffer(f.get_length())
	f.close()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(_normalize(raw))
	return ctx.finish().hex_encode()


## 第二步：file_hash 空（讀不到）回 ""
static func of_hash(file_hash: String, course_key: String) -> String:
	if file_hash == "":
		return ""
	return "%s:%s" % [file_hash, course_key]


## tja 讀不到回 ""
static func of_file(tja_path: String, course_key: String) -> String:
	return of_hash(file_hash(tja_path), course_key)


static func _normalize(raw: PackedByteArray) -> PackedByteArray:
	var start := 0
	if raw.size() >= 3 and raw[0] == 0xEF and raw[1] == 0xBB and raw[2] == 0xBF:
		start = 3
	var out := PackedByteArray()
	out.resize(raw.size() - start)
	var n := 0
	var i := start
	while i < raw.size():
		var b := raw[i]
		if b == 0x0D and i + 1 < raw.size() and raw[i + 1] == 0x0A:
			i += 1  # \r\n → \n：丟掉 \r，下一輪寫入 \n
			continue
		out[n] = b
		n += 1
		i += 1
	out.resize(n)
	return out
