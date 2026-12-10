extends RefCounted
## 烘皮膚包的函式庫：tools/bake_skin.gd（整個皮膚）與測試（小包）共用。只在桌面用，不進 APK（匯出排除 tools/）。
## 用 preload("res://tools/skin_bake.gd")，不註冊 class_name。格式見 src/skin/skin_pack.gd。
##
## 一組（group）烘成一個 .tpk：
## - 每張圖裁到「區域」：一般貼圖＝不透明範圍往外 1px（夾在畫布內；PNG 路徑在內容外緣半個像素會混到透明像素，包路徑的四邊形要蓋得到那裡），
##   咚醬動作（exact）＝不透明範圍本身（跟 CharaMotion 的 PNG 路徑同一個裁法，位移才一樣）。全透明的圖＝(0,0,1,1)。
## - 排版（layout）："atlas"＝排進 2048 寬的頁（MaxRects BSSF、面積大到小；每塊佔 ceil4(寬)×ceil4(高)、原點對齊 4，
##   一個 ASTC 區塊不跨兩張；不留邊：SkinLoader 的 AtlasTexture 開 filter_clip，取樣不會跑出區域；
##   最後一頁只留到用到的高度；邊長超過半頁的圖自己一頁）。咚醬組（exact）先依動作目錄排、目錄內再面積大到小（pack() 的 keys）。
##   "single"＝每張自己一頁（對照用）。
## - 頁拼成 RGBA8，fmt＝astc4 時再用 Image.compress 壓（頁寬高都是 4 的倍數，不會被縮放）。

const PAGE := SkinPack.PAGE


static func c4(v: int) -> int:
	return (v + 3) / 4 * 4


static func astc4_bytes(w: int, h: int) -> int:
	return ceili(w / 4.0) * ceili(h / 4.0) * 16


## 圖的區域（畫布座標）。exact＝不透明範圍；否則往外 1px
static func region_of(img: Image, exact: bool) -> Rect2i:
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return Rect2i(0, 0, 1, 1)
	return used if exact else used.grow(1).intersection(Rect2i(Vector2i.ZERO, img.get_size()))


## 排版：sizes（每張區域的寬高）→ {"pages": [頁高…], "at": [[頁, x, y]…]（與 sizes 同序）}。
## keys（與 sizes 同序；空＝照舊）：以鍵（第一次出現的順序）為主鍵排，同鍵內再面積大到小；換鍵時只准接著填上一個鍵的最後一頁
## →同一個鍵的圖落在連續幾頁。咚醬組用動作目錄當鍵：只要某個動作的頁（例：選曲的決定動作 10combomax 借 core 組）不會散到整包
## （2026-12-06 測試用的皮膚 core：舊排法 10combomax 散在 21 頁中的 16 頁 → 4 頁，總頁數仍 21）。
static func pack(sizes: Array[Vector2i], layout: String, keys: PackedStringArray = PackedStringArray()) -> Dictionary:
	var at: Array = []
	at.resize(sizes.size())
	var heights: Array[int] = []
	if layout == "single":
		for i in sizes.size():
			at[i] = [heights.size(), 0, 0]
			heights.append(c4(sizes[i].y))
		return {"pages": heights, "at": at, "widths": sizes.map(func(s: Vector2i) -> int: return c4(s.x))}
	var rank := {}  # 鍵 → 第一次出現的順序
	for k in keys:
		if not rank.has(k):
			rank[k] = rank.size()
	var order: Array = range(sizes.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		if not keys.is_empty() and keys[a] != keys[b]:
			return rank[keys[a]] < rank[keys[b]]
		var aa := c4(sizes[a].x) * c4(sizes[a].y)
		var bb := c4(sizes[b].x) * c4(sizes[b].y)
		return aa > bb if aa != bb else a < b)
	var rects: Array = []  # 每頁的 free 矩形
	var used_h: Array[int] = []
	var widths: Array[int] = []
	var first_page := 0  # 這個鍵可以放的第一頁（keys：只准填上一個鍵的最後一頁，不回頭填更早的洞）
	var cur_key := ""
	for i: int in order:
		if not keys.is_empty() and keys[i] != cur_key:
			cur_key = keys[i]
			first_page = maxi(rects.size() - 1, 0)
		var w := c4(sizes[i].x)
		var h := c4(sizes[i].y)
		if w > PAGE / 2 or h > PAGE / 2:
			at[i] = [rects.size(), 0, 0]
			rects.append([])  # 自己一頁、不再放別的
			used_h.append(h)
			widths.append(w)
			continue
		var placed := false
		for p in range(first_page, rects.size()):
			if widths[p] != PAGE:
				continue
			var pos := _insert(rects[p], w, h)
			if pos.x >= 0:
				at[i] = [p, pos.x, pos.y]
				used_h[p] = maxi(used_h[p], pos.y + h)
				placed = true
				break
		if not placed:
			rects.append([Rect2i(0, 0, PAGE, PAGE)])
			used_h.append(0)
			widths.append(PAGE)
			var pos := _insert(rects[-1], w, h)
			at[i] = [rects.size() - 1, pos.x, pos.y]
			used_h[-1] = pos.y + h
	# 共用頁：除了最後一張共用頁都用滿 2048（逐頁填的，只有最後一頁會矮）
	var last_shared := -1
	for p in widths.size():
		if widths[p] == PAGE and not (rects[p] as Array).is_empty():
			last_shared = p
	for p in widths.size():
		if widths[p] == PAGE and p != last_shared and not (rects[p] as Array).is_empty():
			used_h[p] = PAGE
	return {"pages": used_h, "at": at, "widths": widths}


## MaxRects best-short-side-fit：放得下回左上角，放不下回 (-1,-1)
static func _insert(free: Array, w: int, h: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_key := Vector2i(1 << 30, 1 << 30)
	for r: Rect2i in free:
		if w <= r.size.x and h <= r.size.y:
			var dx := r.size.x - w
			var dy := r.size.y - h
			var key := Vector2i(mini(dx, dy), maxi(dx, dy))
			if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
				best_key = key
				best = r.position
	if best.x < 0:
		return best
	var box := Rect2i(best, Vector2i(w, h))
	var out: Array = []
	for r: Rect2i in free:
		if not r.intersects(box):
			out.append(r)
			continue
		if box.position.x > r.position.x:
			out.append(Rect2i(r.position, Vector2i(box.position.x - r.position.x, r.size.y)))
		if box.end.x < r.end.x:
			out.append(Rect2i(box.end.x, r.position.y, r.end.x - box.end.x, r.size.y))
		if box.position.y > r.position.y:
			out.append(Rect2i(r.position, Vector2i(r.size.x, box.position.y - r.position.y)))
		if box.end.y < r.end.y:
			out.append(Rect2i(r.position.x, box.end.y, r.size.x, r.end.y - box.end.y))
	# 去掉被別的完全包住的
	free.clear()
	for i in out.size():
		var a: Rect2i = out[i]
		var inside := false
		for j in out.size():
			if i != j and (out[j] as Rect2i).encloses(a) and (a != out[j] or j < i):
				inside = true
				break
		if not inside:
			free.append(a)
	return best


## 烘一組。spec：{"group", "pack"（檔名）, "items": PackedStringArray（皮膚相對路徑）, "exact": bool,
##   "every": Dictionary（咚醬：{"default": n, 動作: n}；manifest 照抄）, "counts": Dictionary（動作目錄 → 原始張數）}
## 回 {"entry": manifest 的一筆, "stats": {...}}；讀不到的圖略過（印出來）
static func bake_group(skin_root: String, spec: Dictionary, out_dir: String, fmt_name: String, layout: String) -> Dictionary:
	var fmt: int = SkinPack.FMT_NAMES[fmt_name]
	var t0 := Time.get_ticks_msec()
	var rels := PackedStringArray()
	var crops: Array[Image] = []
	var sizes: Array[Vector2i] = []
	var info: Array = []  # [canvas, region]
	var sources := {}
	for rel: String in spec["items"]:
		var path := skin_root.path_join(rel)
		var img := Image.load_from_file(path)
		if img == null or img.is_empty():
			printerr("讀不到 ", rel)
			continue
		img.convert(Image.FORMAT_RGBA8)
		var region := region_of(img, bool(spec.get("exact", false)))
		rels.append(rel)
		crops.append(img.get_region(region))
		sizes.append(region.size)
		info.append([img.get_size(), region])
		sources[rel] = [FileAccess.get_size(path), FileAccess.get_modified_time(path)]
	var keys := PackedStringArray()
	if spec.get("exact", false):  # 咚醬：同一個動作目錄的圖排在一起（pack 的 keys）
		for rel in rels:
			keys.append(rel.get_base_dir())
	var lay := pack(sizes, layout, keys)
	var heights: Array = lay["pages"]
	var widths: Array = lay["widths"]
	var pages: Array[Image] = []
	for p in heights.size():
		pages.append(Image.create_empty(int(widths[p]), int(heights[p]), false, Image.FORMAT_RGBA8))
	var frames := {}
	var per_image_astc := 0
	var area := 0
	for i in rels.size():
		var a: Array = lay["at"][i]
		pages[a[0]].blit_rect(crops[i], Rect2i(Vector2i.ZERO, sizes[i]), Vector2i(a[1], a[2]))
		var canvas: Vector2i = info[i][0]
		var region: Rect2i = info[i][1]
		frames[rels[i]] = [a[0], a[1], a[2], sizes[i].x, sizes[i].y, canvas.x, canvas.y, region.position.x, region.position.y]
		per_image_astc += astc4_bytes(sizes[i].x, sizes[i].y)
		area += sizes[i].x * sizes[i].y
	crops.clear()
	var out_pages: Array = []
	var atlas_astc := 0
	for p in pages.size():
		var img := pages[p]
		atlas_astc += astc4_bytes(img.get_width(), img.get_height())
		if fmt == SkinPack.Fmt.ASTC_4x4 and img.compress(Image.COMPRESS_ASTC, Image.COMPRESS_SOURCE_GENERIC, Image.ASTC_FORMAT_4x4) != OK:
			printerr("Image.compress 失敗：%s 第 %d 頁" % [spec["group"], p])
			return {}
		var data := img.get_data()
		if data.size() != SkinPack.data_bytes(fmt, img.get_width(), img.get_height()):
			printerr("%s 第 %d 頁資料長度 %d 不對" % [spec["group"], p, data.size()])
			return {}
		out_pages.append({"name": "page/%d" % p, "fmt": fmt, "w": img.get_width(), "h": img.get_height(), "data": data})
	var err := SkinPack.write(out_dir.path_join(spec["pack"]), out_pages)
	var bytes := 0
	for op: Dictionary in out_pages:
		bytes += (op["data"] as PackedByteArray).size()
	var entry := {"pack": spec["pack"], "group": spec["group"], "sources": sources, "frames": frames,
		"counts": spec.get("counts", {}), "every": spec.get("every", {}),
		"bytes": FileAccess.get_size(out_dir.path_join(spec["pack"])) if err == OK else -1}  # .tpk 檔長：SkinLoader 用它認「manifest 與 .tpk 同一次烘的」
	return {"entry": entry, "ok": err == OK, "stats": {"group": spec["group"], "images": rels.size(), "pages": pages.size(),
		"bytes": bytes, "per_image_astc": per_image_astc, "atlas_astc": atlas_astc, "area": area,
		"ms": Time.get_ticks_msec() - t0}}


## 咚醬一組的 spec：動作目錄裡的 <n>.png 依 SkinPack.chara_every 留（不在皮膚裡的動作略過）
static func chara_spec(skin_root: String, chara: String, name: String, only: PackedStringArray = PackedStringArray()) -> Dictionary:
	var items := PackedStringArray()
	var counts := {}
	var every := {"default": SkinPack.CHARA_EVERY_DEFAULT}
	for m: String in SkinPack.CHARA_GROUPS[name]:
		if not only.is_empty() and not only.has(m):
			continue
		var dir := SkinPack.CHARA_DIR + chara + "/" + m
		var names := SkinLoader.png_frames(skin_root.path_join(dir))
		if names.is_empty():
			continue
		counts[dir] = names.size()
		var ev := SkinPack.chara_every(m)
		if ev != SkinPack.CHARA_EVERY_DEFAULT:
			every[m] = ev
		for k in range(0, names.size(), ev):
			items.append(dir + "/%d.png" % names[k])
	var group := SkinPack.chara_group(chara, name)
	return {"group": group, "pack": group.replace("/", "-") + ".tpk", "items": items, "exact": true, "every": every, "counts": counts}


## 選組類別（StageSets.DIRS）→ 組名的前綴。換組時 EnsoView 依 StageSets.DIRS 的目錄前綴放掉（跟組名無關），組名只給人看與 load_group
const SET_GROUPS := {"upper": "bg/upper", "lower": "bg/lower/normal", "lower_clear": "bg/lower/clear",
	"dancer": "dancer", "mob": "mob", "footer": "footer"}
## 04.EnsoGame 底下各自一組的資料夾（不在演奏中常駐的畫面）；其餘的 04.EnsoGame 與 99.Common（咚醬以外）都在 enso/core
const OWN_GROUPS := ["End", "Pause", "Popup"]


## 整個皮膚的分組（每組一個包）：選組的每一組各一包（舞者每組各一包：只載抽到的那一組）、咚醬各組、enso/core、OWN_GROUPS、songloading（讀取卡）、result（成績畫面）與 songselect（選曲畫面）
static func skin_specs(skin_root: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken := {}
	for kind: String in StageSets.DIRS:
		var sets := StageSets.scan(skin_root, kind).keys()
		sets.sort()
		for n: int in sets:
			var dir: String = StageSets.DIRS[kind] + "/%d" % n
			var items := _pngs(skin_root, dir)
			for r in items:
				taken[r] = true
			out.append(_spec("%s/%d" % [SET_GROUPS[kind], n], items))
	var chara_root := skin_root.path_join(SkinPack.CHARA_DIR)
	var charas := DirAccess.get_directories_at(chara_root) if DirAccess.dir_exists_absolute(chara_root) else PackedStringArray()
	for chara in charas:
		for name: String in SkinPack.CHARA_GROUPS:
			var spec := chara_spec(skin_root, chara, name)
			if not (spec["items"] as PackedStringArray).is_empty():
				out.append(spec)
	var core := PackedStringArray()
	var own := {}
	var songloading := PackedStringArray()
	var result := PackedStringArray()
	var songselect := PackedStringArray()
	for rel in _pngs(skin_root, "Image"):
		if taken.has(rel) or rel.begins_with(SkinPack.CHARA_DIR):
			continue
		if rel == SkinPack.SONGLOADING_UNUSED:
			continue  # 不在任何組
		if rel.begins_with(SkinPack.DIR_SONGLOADING):
			songloading.append(rel)
			continue
		if rel.begins_with(SkinPack.DIR_RESULT):
			result.append(rel)
			continue
		if rel.begins_with(SkinPack.DIR_SONGSELECT):
			songselect.append(rel)
			continue
		var top := rel.trim_prefix(SkinLoader.IMG).get_slice("/", 0)
		if rel.begins_with(SkinLoader.IMG) and OWN_GROUPS.has(top):
			var list: PackedStringArray = own.get(top, PackedStringArray())
			list.append(rel)
			own[top] = list  # PackedStringArray 是值型別：改完放回去
		else:
			core.append(rel)
	out.append(_spec("enso/core", core))
	# 皮膚沒有這幾個資料夾時不出空包（0 頁的 .tpk 寫進 manifest，執行期 has_group_pack 會印誤導的警告）
	if not songloading.is_empty():
		out.append(_spec(SkinPack.GROUP_SONGLOADING, songloading))
	if not result.is_empty():
		out.append(_spec(SkinPack.GROUP_RESULT, result))
	if not songselect.is_empty():
		out.append(_spec(SkinPack.GROUP_SONGSELECT, songselect))
	for top: String in OWN_GROUPS:
		if own.has(top):
			out.append(_spec("enso/" + top.to_lower(), own[top]))
	return out


static func _spec(group: String, items: PackedStringArray) -> Dictionary:
	return {"group": group, "pack": group.replace("/", "-") + ".tpk", "items": items}


## dir（皮膚相對）底下所有 .png（遞迴、排序）
static func _pngs(skin_root: String, dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var abs_dir := skin_root.path_join(dir)
	for f in DirAccess.get_files_at(abs_dir):
		if f.get_extension().to_lower() == "png":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(abs_dir):
		out.append_array(_pngs(skin_root, dir.path_join(d)))
	out.sort()
	return out


## manifest.json
static func write_manifest(out_dir: String, fmt_name: String, entries: Array) -> Error:
	var f := FileAccess.open(out_dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"version": 1, "format": fmt_name, "page": PAGE, "packs": entries}))
	f.close()
	return OK


## out_dir 已有 manifest、而且格式或頁尺寸跟這次不同（或讀不懂）→ true。混格式的包 SkinLoader 不會用，所以不能併進去
static func manifest_conflict(out_dir: String, fmt_name: String) -> bool:
	var path := out_dir.path_join(SkinPack.MANIFEST)
	if not FileAccess.file_exists(path):
		return false
	var json := JSON.new()  # parse_string 讀不懂時會印引擎錯誤；這裡「讀不懂」是正常的判斷結果
	var old: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
	return not (old is Dictionary and (old as Dictionary).get("packs") is Array
			and str(old.get("format", "")) == fmt_name and int(old.get("page", PAGE)) == PAGE)


## 只重烘幾組（--only）：把 entries 併進 out_dir 既有的 manifest——同組的取代（位置不變）、其餘保留、新的接在後面。
## 沒有既有 manifest 就等於 write_manifest；格式或頁尺寸不同回 ERR_INVALID_DATA、不動檔案
static func merge_manifest(out_dir: String, fmt_name: String, entries: Array) -> Error:
	if manifest_conflict(out_dir, fmt_name):
		return ERR_INVALID_DATA
	var path := out_dir.path_join(SkinPack.MANIFEST)
	if not FileAccess.file_exists(path):
		return write_manifest(out_dir, fmt_name, entries)
	var fresh := {}
	for e: Dictionary in entries:
		fresh[e["group"]] = e
	var merged := []
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(path))["packs"]:
		merged.append(fresh.get(e.get("group", ""), e))
		fresh.erase(e.get("group", ""))
	merged.append_array(fresh.values())
	return write_manifest(out_dir, fmt_name, merged)
