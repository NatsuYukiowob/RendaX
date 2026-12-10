class_name TjaHeader
extends RefCounted
## .tja 只讀檔頭的掃描：給選曲索引用，不解析音符。
## 規則逐條對應 TjaParser（BOM、// 註解、KEY:VALUE、難度名稱、重複鍵取第一個、#START…#END 切段）；
## 一致性由離線腳本對整個譜面庫驗證。

const COURSE_KEYS := ["COURSE", "LEVEL", "BALLOON", "BALLOONNOR", "BALLOONEXP", "BALLOONMAS", "SCOREINIT", "SCOREDIFF", "STYLE"]
const COURSE_NAMES := {
	"easy": "easy", "0": "easy",
	"normal": "normal", "1": "normal",
	"hard": "hard", "2": "hard",
	"oni": "oni", "3": "oni",
	"edit": "ura", "4": "ura",
}


static func scan_file(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		return _result("無法讀取檔案")
	return scan_bytes(bytes)


static func scan_bytes(raw: PackedByteArray) -> Dictionary:
	var text := TextDecode.text(raw)
	var res := _result("")
	var lines := text.trim_prefix("﻿").replace("\r", "").split("\n")
	var headers := {}
	var meta := {}
	var courses: Dictionary = res["courses"]
	var i := 0
	while i < lines.size():
		var line := _clean(lines[i])
		i += 1
		if line.is_empty():
			continue
		if line.begins_with("#"):
			if _command_name(line) != "START":
				continue
			var body: Array[String] = []
			var body_at: Array[int] = []
			while i < lines.size():
				var l := _clean(lines[i])
				i += 1
				if l.begins_with("#") and _command_name(l) == "END":
					break
				if l.begins_with("#") and _command_name(l) == "START":
					# 缺 #END：緊接在前的標頭行退回給下一段（同 TjaParser）
					i -= 1
					while not body.is_empty() and (body[-1].is_empty() or (not body[-1].begins_with("#") and body[-1].contains(":"))):
						body.pop_back()
						i = body_at.pop_back()
					break
				body.append(l)
				body_at.append(i - 1)
			if line.substr(6).strip_edges() != "":
				continue  # 雙人譜
			var name: String = COURSE_NAMES.get(String(meta.get("COURSE", "oni")).to_lower(), "")
			if name == "" or courses.has(name):
				continue
			var branch := false
			for b in body:
				if b.begins_with("#") and _command_name(b) == "BRANCHSTART":
					branch = true
					break
			courses[name] = {"level": String(meta.get("LEVEL", "0")).to_int(), "branch": branch}
			continue
		var colon := line.find(":")
		if colon < 0:
			continue
		var key := line.substr(0, colon).strip_edges().to_upper()
		var value := line.substr(colon + 1).strip_edges()
		if key == "COURSE":
			meta = {}
		if key in COURSE_KEYS:
			meta[key] = value
		elif not headers.has(key):
			headers[key] = value

	res["title"] = _ja_or(headers, "TITLE")
	var sub := _ja_or(headers, "SUBTITLE")
	for p in ["--", "++"]:
		if sub.begins_with(p):
			sub = sub.substr(2)
	res["subtitle"] = sub
	res["wave"] = headers.get("WAVE", "")
	res["demostart"] = String(headers.get("DEMOSTART", "0")).to_float()
	var parts: Array[String] = []
	for k in ["TITLE", "TITLEJA", "SUBTITLE", "SUBTITLEJA"]:
		if headers.get(k, "") != "":
			parts.append(headers[k])
	res["search"] = "\n".join(parts).to_lower()
	if courses.is_empty():
		res["error"] = "沒有可遊玩的難度"
	return res


static func _result(error: String) -> Dictionary:
	return {"error": error, "title": "", "subtitle": "", "search": "", "wave": "", "demostart": 0.0, "courses": {}}


static func _ja_or(h: Dictionary, key: String) -> String:
	var ja: String = h.get(key + "JA", "")
	return ja if ja != "" else h.get(key, "")


static func _clean(line: String) -> String:
	var c := line.find("//")
	if c >= 0:
		line = line.substr(0, c)
	return line.strip_edges()


static func _command_name(line: String) -> String:
	var end := 1
	while end < line.length() and ((line[end] >= "A" and line[end] <= "Z") or (line[end] >= "a" and line[end] <= "z")):
		end += 1
	return line.substr(1, end - 1).to_upper()
