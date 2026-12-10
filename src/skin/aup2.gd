class_name Aup2
extends RefCounted
## AviUtl2 專案檔（Anime.aup2）解析器：文字 → Aup2Scene，求值在 Aup2Scene.draw_list()。
##
## 格式：UTF-8、CRLF、INI。`[scene.0]` 有 video.width/height/rate；`[layer.N]` 是圖層屬性（hide=1＝隱藏）；
## `[n]` 是物件（layer=、frame=起,迄），`[n.m]` 是它的第 m 個效果（effect.name=…，effect.disable=1＝停用）。
## 參數值：靜態寫 `X=0.00`；有移動寫 `X=起,迄,移動方式,設定值`，時間制御的設定值是 `0|vx0,vy0,vx1,vy1`。
##
## 支援範圍＝測試用的皮膚實際用到的（92 檔普查）：效果 画像ファイル／標準描画／拡大率／グループ制御／反転／クリッピング，
## 移動方式 直線移動／直線移動(時間制御)／補間移動(時間制御)。其他效果或移動方式 → 整個物件跳過、記一筆 warnings。
## 參數只取常見的實作支援的項目（X/Y、中心X/Y、Z軸回転、拡大率、透明度、合成モード、グループ制御 X/Y…），
## Z、X軸回転、Y軸回転、縦横比、輝度反転等其他欄位一律忽略、不記 warning（原檔大量出現）。

## 合成モード → 清單的 blend 值
const BLENDS := {"通常": "", "加算": "add", "乗算": "mul"}


static func load_file(path: String) -> Aup2Scene:
	if not FileAccess.file_exists(path):
		return Aup2Scene.new()
	var scene := parse(FileAccess.get_file_as_string(path))
	scene.image_sizes = png_sizes(path.get_base_dir(), scene.files())
	return scene


static func parse(text: String) -> Aup2Scene:
	var scene := Aup2Scene.new()
	var sections := _sections(text)
	var objects := {}  # 物件編號 → {"head": kv, "effects": [kv...]}
	var order: Array[int] = []
	var hidden := {}
	var have_scene := false
	for sec: Array in sections:
		var name: String = sec[0]
		var kv: Dictionary = sec[1]
		if name.begins_with("scene."):
			if not have_scene:  # 只有根場景（scene=0）會被畫；測試用的皮膚每檔都只有一個
				have_scene = true
				scene.width = int(kv.get("video.width", "0"))
				scene.height = int(kv.get("video.height", "0"))
				scene.rate = int(kv.get("video.rate", "0"))
		elif name.begins_with("layer."):
			if kv.get("hide", "0") == "1":
				hidden[int(kv.get("layer", "-1"))] = true
		elif name.is_valid_int():
			objects[int(name)] = {"head": kv, "effects": []}
			order.append(int(name))
		elif name.contains("."):
			var id := name.get_slice(".", 0)
			if id.is_valid_int() and objects.has(int(id)):
				(objects[int(id)]["effects"] as Array).append(kv)
	for id in order:
		var head: Dictionary = objects[id]["head"]
		var fr: PackedStringArray = str(head.get("frame", "0,0")).split(",")
		var start := int(fr[0])
		var end := int(fr[1]) if fr.size() > 1 else start
		scene.length = maxi(scene.length, end + 1)
		var layer := int(head.get("layer", "0"))
		if hidden.has(layer):
			continue
		var built := _build(objects[id]["effects"])
		if built.has("disabled"):
			continue  # グループ制御本身被停用 → 當成沒有這個群組
		if built.has("error"):
			scene.warnings.append("物件 [%d]（layer %d）：%s，整個略過" % [id, layer, built["error"]])
			continue
		built["layer"] = layer
		built["start"] = start
		built["end"] = end
		scene.add_object(built)
	return scene


## 讀目錄裡這些 PNG 的尺寸（只讀檔頭，不解碼）。讀不到的不放進結果。
static func png_sizes(dir: String, names: PackedStringArray) -> Dictionary:
	var out := {}
	for n in names:
		var sz := png_size(dir.path_join(n))
		if sz != Vector2.ZERO:
			out[n] = sz
	return out


## PNG 的 IHDR 寬高；不是 PNG 或讀不到回 Vector2.ZERO
static func png_size(path: String) -> Vector2:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 24:
		return Vector2.ZERO
	var head := f.get_buffer(24)
	if head.slice(0, 8) != PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]):
		return Vector2.ZERO
	var w := (head[16] << 24) | (head[17] << 16) | (head[18] << 8) | head[19]
	var h := (head[20] << 24) | (head[21] << 16) | (head[22] << 8) | head[23]
	return Vector2(w, h)


## 原檔裡的路徑是作者機器上的絕對路徑（D:\…\x.png），也有 `\star.png` 這種寫法 → 只取檔名
static func file_name(raw: String) -> String:
	return raw.replace("\\", "/").get_file()


## 文字 → [[區段名, {鍵: 值}], ...]（保持原順序）
static func _sections(text: String) -> Array:
	var out: Array = []
	var cur: Dictionary = {}
	for raw in text.trim_prefix("\uFEFF").split("\n"):
		var line := raw.strip_edges(false, true)
		if line.begins_with("[") and line.ends_with("]"):
			cur = {}
			out.append([line.substr(1, line.length() - 2), cur])
		elif not out.is_empty() and line.contains("="):
			var at := line.find("=")
			cur[line.substr(0, at)] = line.substr(at + 1)
	return out


## 一個物件的效果清單 → 求值用的描述；有不支援的東西回 {"error": 說明}；グループ制御被停用回 {"disabled": true}
static func _build(effects: Array) -> Dictionary:
	var obj := {"tracks": {}, "resize": [], "clip": [0.0, 0.0, 0.0, 0.0], "recenter": false,
			"flip_h": false, "flip_v": false, "blend": ""}
	var t: Dictionary = obj["tracks"]
	if effects.is_empty():
		return {"error": "沒有效果"}
	var first: String = effects[0].get("effect.name", "")
	if first == "画像ファイル":
		obj["kind"] = "image"
	elif first == "グループ制御":
		obj["kind"] = "group"
	else:
		return {"error": "不支援的物件種類 %s" % first}
	for kv: Dictionary in effects:
		if kv.get("effect.disable", "0") == "1":
			continue
		var ename: String = kv.get("effect.name", "")
		var err := ""
		match ename:
			"画像ファイル":
				obj["file"] = file_name(kv.get("ファイル", ""))
			"標準描画":
				err = _tracks(kv, t, {"X": "x", "Y": "y", "中心X": "cx", "中心Y": "cy", "Z軸回転": "rot",
						"拡大率": "zoom", "透明度": "alpha"})
				var mode: String = kv.get("合成モード", "通常")
				if not BLENDS.has(mode):
					err = "不支援的合成モード %s" % mode
				obj["blend"] = BLENDS.get(mode, "")
			"グループ制御":
				err = _tracks(kv, t, {"X": "x", "Y": "y", "拡大率": "zoom"})
				obj["targets"] = int(kv.get("対象レイヤー数", "0"))
			"拡大率":
				var r := {}
				err = _tracks(kv, r, {"拡大率": "zoom", "X": "sx", "Y": "sy"})
				(obj["resize"] as Array).append(r)
			"反転":
				obj["flip_h"] = kv.get("左右反転", "0") == "1"
				obj["flip_v"] = kv.get("上下反転", "0") == "1"
				if obj["kind"] == "group" and (obj["flip_h"] or obj["flip_v"]):
					err = "群組上的上下／左右反転"
			"クリッピング":
				obj["clip"] = [float(kv.get("左", "0")), float(kv.get("上", "0")),
						float(kv.get("右", "0")), float(kv.get("下", "0"))]
				obj["recenter"] = kv.get("中心の位置を変更", "0") == "1"
			_:
				err = "不支援的效果 %s" % ename
		if err != "":
			return {"error": err}
	if obj["kind"] == "group" and not obj.has("targets"):
		return {"disabled": true}
	if obj["kind"] == "image" and str(obj.get("file", "")) == "":
		return {"error": "画像ファイル沒有檔名"}
	return obj


## 把 kv 裡 names 列的參數解析成軌道放進 into（鍵改成 names 的值）；有錯回說明
static func _tracks(kv: Dictionary, into: Dictionary, names: Dictionary) -> String:
	for k: String in names:
		if not kv.has(k):
			continue
		var tr := parse_track(kv[k])
		if tr.has("error"):
			return "%s：%s" % [k, tr["error"]]
		into[names[k]] = tr
	return ""


## 一個參數值 → 軌道 {"a": 起值, "b": 迄值, "ease": 0..3, "curve": [vx0,vy0,vx1,vy1] 或 []}
## 靜態值的 a＝b。ease 是直線移動的設定值（加速／減速旗標，見 Aup2Scene.progress）。
static func parse_track(value: String) -> Dictionary:
	var parts := value.split(",")
	if parts.size() == 1:
		return {"a": float(parts[0]), "b": float(parts[0]), "ease": 0, "curve": []}
	if parts.size() < 4:
		return {"error": "看不懂的值 %s" % value}
	var method := parts[2]
	var param := ",".join(parts.slice(3))
	var tr := {"a": float(parts[0]), "b": float(parts[1]), "ease": 0, "curve": []}
	match method:
		"直線移動":
			if not param.is_valid_int() or int(param) < 0 or int(param) > 3:
				return {"error": "直線移動的設定值 %s" % param}
			tr["ease"] = int(param)
		"直線移動(時間制御)", "補間移動(時間制御)":
			# 兩點之間的補間移動就是直線（中間點的時間由時間制御決定）
			var bar := param.find("|")
			if bar >= 0:
				var nums := param.substr(bar + 1).split(",")
				if nums.size() != 4:
					return {"error": "時間制御參數 %s" % param}
				var c: Array[float] = []
				var linear := true
				for n in nums:
					c.append(float(n))
					linear = linear and float(n) == 0.0
				if not linear:  # 全 0＝preset.params 的「等速移動」
					tr["curve"] = c
		_:
			return {"error": "不支援的移動方式 %s" % method}
	return tr
