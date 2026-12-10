class_name Aup2Stack
extends RefCounted
## 一疊 Anime.aup2 場景放到演奏畫面上（背景用，觀眾／舞者也可以用）。
## 皮膚的一組是 `<目錄>/<k>/Anime.aup2`，k 由小到大往上疊（Background/Upper/5/Normal_1P 是 0..6）；目錄本身有 Anime.aup2 就只有那一個。
##
## - 時間：每層各自對自己的長度循環（同一組各層長度不同：Upper/5 是 321／12840／108／960…），呼叫端給同一個「第幾格」。
##   in_end > 0（皮膚 Config.json 的 bgInEndFrame／mobInEndFrame）：第 0..in_end−1 格是 In、只播一次，之後在 [in_end, 長度) 循環
##   （Lower/Clear/0 播到第 990 格後接第 30 格，不是第 0 格）。
## - 位置：Aup2Scene 的清單是場景座標，這裡平移到 origin（畫面上場景左上角）。
## - 裁切：場景外的部分裁掉（不裁的話下段 1920×840 的圖會蓋到上段、上段的平鋪伸進黑邊）。
##   只裁不旋轉的物件（dst∩場景，src 等比例跟著縮；翻轉的 dst 是負尺寸、仍佔 [x, x+|w|]，裁掉的那一側對到 src 的另一側）。
##   旋轉的物件整個在場景外才丟、否則照畫：測試用的皮膚全部背景場景逐格掃過，旋轉物件超出場景的只有左右（落在黑邊，PlayHud 塗黑）
##   與上下 ≤96px（Lower/Normal/4/1 的櫻花，落在軌道列底下）。
## - 貼圖：清單的 "tex" 是皮膚相對路徑（走 SkinLoader 的快取）；尺寸在 load() 時從 PNG 檔頭讀（Aup2.load_file），不解碼；
##   皮膚包裡有的圖改用 manifest 記的原畫布（SkinLoader.canvas_size()；手機上可以只有包、沒有 PNG）。

var scenes: Array[Aup2Scene] = []
## 各場景的皮膚相對目錄（與 scenes 同序）
var dirs := PackedStringArray()
## In 的格數（見檔頭）；0＝整段循環
var in_end := 0

## 快取的規則：只記循環長度 ≤ CACHE_MAX_LENGTH 格的層（Upper/5 有一層 12840 格、每格只有 5 筆，記下來要 64000 筆、卻很快算完），
## 一疊總共最多記 CACHE_ITEMS 筆（測試用的皮膚實測每筆約 0.85KB：上限約 25MB；超過的格每次重算）。
## 測試用的皮膚各疊短層的筆數合計：Upper/3 約 2.7 萬（最大）、Upper/5 約 2.4 萬、Upper/2 約 1.1 萬、Lower/Clear/0 約 1 萬、其餘 < 1 萬。
const CACHE_MAX_LENGTH := 1024
const CACHE_ITEMS := 30000
## drop_cache() 的舊清單每幀放掉幾個鍵（一次放 2 萬筆要 ≈14ms）
const GRAVE_PER_FRAME := 16
## prefill() 一次算到至少幾筆（1＝一次算一格：一格是不可再分的單位，平均約 8 筆、桌面 ≈0.3ms）
const PREFILL_ITEMS := 1

var _cache: Array[Dictionary] = []  # 每層一個：該層第幾格 → 清單
var _cache_origin := Vector2.INF
var _cached_items := 0
var _pf_layer := 0  # prefill() 的游標：第幾層、該層第幾格
var _pf_local := 0
var _prefilled := false  # 能記的都記完了（或快取滿了）
var _grave: Array = []  # drop_cache() 換下來、等著分幀放的字典：[字典, 鍵陣列, 放到第幾個]
var _memo_key: Array = []  # 上一次 draw_list 的參數：同一格畫兩次（120fps 下每格 2 幀）直接回同一份
var _memo: Array[Dictionary] = []


## 讀皮膚相對目錄 rel_dir 的那一疊；沒有任何 Anime.aup2 回空的（is_empty()）。file：場景檔名不是 Anime.aup2 時給（例 BloomAnime.aup2）
static func from_dir(skin: SkinLoader, rel_dir: String, in_end_frames := 0, file := "Anime.aup2") -> Aup2Stack:
	var st := Aup2Stack.new()
	st.in_end = maxi(in_end_frames, 0)
	if skin == null:
		return st
	var abs_dir := skin.root.path_join(rel_dir)
	if FileAccess.file_exists(abs_dir.path_join(file)):
		st._add(skin, abs_dir, rel_dir, file)
		return st
	if not DirAccess.dir_exists_absolute(abs_dir):
		return st
	var nums: Array[int] = []
	for d in DirAccess.get_directories_at(abs_dir):
		if d.is_valid_int() and FileAccess.file_exists(abs_dir.path_join(d).path_join(file)):
			nums.append(int(d))
	nums.sort()
	for n in nums:
		st._add(skin, abs_dir.path_join(str(n)), rel_dir.path_join(str(n)), file)
	return st


func _add(skin: SkinLoader, abs_dir: String, rel_dir: String, file: String) -> void:
	var sc := skin.aup2_scene(rel_dir, file)  # 依目錄快取（SkinLoader.aup2_scene）：沒換的那組重新 setup 不再解析
	for f in sc.files():
		var cs := skin.canvas_size(rel_dir.path_join(f))
		if cs != Vector2i.ZERO:
			sc.image_sizes[f] = Vector2(cs)
	if sc.length <= 0 or sc.width <= 0 or sc.height <= 0:
		return
	sc.build_index()
	scenes.append(sc)
	dirs.append(rel_dir)


func is_empty() -> bool:
	return scenes.is_empty()


## 場景大小（同一組各層相同，取第一層）
func size() -> Vector2:
	return Vector2(scenes[0].width, scenes[0].height) if not scenes.is_empty() else Vector2.ZERO


## 會用到的貼圖（皮膚相對路徑，不重複）。只列 PNG 檔頭讀得到的：皮膚原檔引用了不存在的圖（coins.png 等），那些不預熱、清單也不會出現
func files() -> PackedStringArray:
	var out := PackedStringArray()
	for i in scenes.size():
		for f in scenes[i].files():
			if scenes[i].image_sizes.has(f):
				var rel := dirs[i].path_join(f)
				if not out.has(rel):
					out.append(rel)
	return out


## 第 i 層在「第 f 格」實際取哪一格。play_in：f 在 [0, in_end) 時播 In；false 時一律在循環段（seek 進來不補播 In）
func frame_of(i: int, f: int, play_in := false) -> int:
	var length := scenes[i].length
	if in_end <= 0 or in_end >= length:
		return posmod(f, length)
	if play_in and f >= 0 and f < in_end:
		return f
	return in_end + posmod(f - in_end, length - in_end)


## 第 f 格的清單（畫面座標）。origin＝場景左上角在畫面上的位置；alpha 乘在每一筆的 mod 上（淡入用）
## 各層「第幾格 → 平移並裁好的清單」記在 _cache（衍生資料，不影響結果；規則見 CACHE_ITEMS）。
## 回傳的字典是共用的，呼叫端不可改。
func draw_list(f: int, origin: Vector2, play_in := false, alpha := 1.0) -> Array[Dictionary]:
	var key := [f, origin, play_in, alpha]
	if key == _memo_key:
		return _memo
	var out: Array[Dictionary] = []
	for i in scenes.size():
		var items := _layer_items(i, frame_of(i, f, play_in), origin)
		if alpha >= 1.0:
			out.append_array(items)
			continue
		for it in items:
			var faded := it.duplicate()
			var m: Color = faded["mod"]
			m.a *= alpha
			faded["mod"] = m
			out.append(faded)
	_memo_key = key
	_memo = out
	return out


## 清掉逐層清單快取（衍生資料；之後要畫時照樣重算、重記）。背景達標淡入完成、Normal 疊不再畫時呼叫
## 舊的清單不在這一幀放（兩萬筆約 14ms）：換成空表、舊的交給 trickle() 之後每幀放一批
func drop_cache() -> void:
	for d: Dictionary in _cache:
		if not d.is_empty():
			_grave.append([d, d.keys(), 0])
	_cache = [] as Array[Dictionary]
	_cached_items = 0
	_cache_origin = Vector2.INF
	_pf_layer = 0
	_pf_local = 0
	_prefilled = false
	_memo_key = []
	_memo = []


## 放掉 drop_cache() 留下的舊清單，一次最多 budget 個鍵（每個鍵是一格的清單）。呼叫端每幀叫一次
func trickle(budget := GRAVE_PER_FRAME) -> void:
	while budget > 0 and not _grave.is_empty():
		var g: Array = _grave[-1]
		var d: Dictionary = g[0]
		var keys: Array = g[1]
		var i: int = g[2]
		if i >= keys.size():
			_grave.pop_back()
			continue
		d.erase(keys[i])
		g[2] = i + 1
		budget -= 1


## 還沒放掉的舊鍵數（測試用）
func grave_keys() -> int:
	var n := 0
	for g: Array in _grave:
		n += (g[1] as Array).size() - int(g[2])
	return n


## 預先把快取填起來：從第 0 層第 0 格往後，每次算到至少 budget 筆（或一格）就停，回傳這次新增的筆數。
## 只填 draw_list() 會記的（循環長度 ≤ CACHE_MAX_LENGTH 的層、整疊上限內）；填完或滿了之後是空操作。origin 要跟之後 draw_list() 用的相同。
## 呼叫端（Clear 疊）在達標前每幀叫一次，達標那一刻起每一格都命中。
func prefill(origin: Vector2, budget := PREFILL_ITEMS) -> int:
	_follow_origin(origin)
	var added := 0
	while added < budget and not _prefilled:
		while _pf_layer < scenes.size() and (scenes[_pf_layer].length > CACHE_MAX_LENGTH or _pf_local >= scenes[_pf_layer].length):
			_pf_layer += 1
			_pf_local = 0
		if _pf_layer >= scenes.size():
			_prefilled = true
			break
		var before := _cached_items
		_layer_items(_pf_layer, _pf_local, origin)
		if _cache[_pf_layer].has(_pf_local):
			added += maxi(_cached_items - before, 1)  # 空清單也算一格，不然一長串空格會在一次呼叫裡跑完
			_pf_local += 1
		else:
			_prefilled = true  # 沒記進去＝整疊上限到了
	return added


## 快取裡記了幾筆（測試用）
func cached_items() -> int:
	return _cached_items


## 不用快取的算法（逐格比對用；結果與 draw_list() 相同）
func draw_list_uncached(f: int, origin: Vector2, play_in := false, alpha := 1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in scenes.size():
		for it in _compute(i, frame_of(i, f, play_in), origin, false):
			var faded := it.duplicate()
			var m: Color = faded["mod"]
			m.a *= alpha
			faded["mod"] = m
			out.append(faded)
	return out


## 第 i 層、該層第 local 格：平移到 origin、裁掉場景外、alpha＝1
func _layer_items(i: int, local: int, origin: Vector2) -> Array[Dictionary]:
	_follow_origin(origin)
	while _cache.size() < scenes.size():
		_cache.append({})
	var layer_cache: Dictionary = _cache[i]
	if layer_cache.has(local):
		return layer_cache[local]
	var items := _compute(i, local, origin, true)
	if scenes[i].length <= CACHE_MAX_LENGTH and _cached_items + items.size() <= CACHE_ITEMS:
		layer_cache[local] = items
		_cached_items += items.size()
	return items


## 換了 origin：舊位置的清單作廢（連預填的進度一起歸零）
func _follow_origin(origin: Vector2) -> void:
	if origin != _cache_origin:
		_cache.clear()
		_cached_items = 0
		_cache_origin = origin
		_pf_layer = 0
		_pf_local = 0
		_prefilled = false


func _compute(i: int, local: int, origin: Vector2, by_index: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var clip := Rect2(origin, size())
	var raw := scenes[i].draw_list(local, dirs[i]) if by_index else scenes[i].draw_list_by_scan(local, dirs[i])
	for it in raw:
		var moved := it.duplicate()
		moved["dst"] = Rect2((it["dst"] as Rect2).position + origin, (it["dst"] as Rect2).size)
		moved["pivot"] = (it["pivot"] as Vector2) + origin
		var kept := clip_item(moved, clip)
		if not kept.is_empty():
			out.append(kept)
	return out


## 把一筆裁到 rect 裡；整筆在外面回 {}。不旋轉的照檔頭的規則裁 dst 與 src；旋轉的只判斷在不在外面
static func clip_item(it: Dictionary, rect: Rect2) -> Dictionary:
	var dst: Rect2 = it["dst"]
	var span := Rect2(dst.position, dst.size.abs())  # 負尺寸＝翻轉，仍佔 [x, x+|w|]
	var rot := float(it.get("rot", 0.0))
	if rot != 0.0:
		var pivot: Vector2 = it.get("pivot", span.get_center())
		var box := (Transform2D(rot, pivot) * Transform2D(0.0, -pivot)) * span
		return it if box.intersects(rect) else {}
	var inter := span.intersection(rect)
	if inter.size.x <= 0.0 or inter.size.y <= 0.0:
		return {}
	if inter == span:
		return it
	var src: Rect2 = it["src"]
	var k := src.size / span.size
	var flip_x := dst.size.x < 0.0
	var flip_y := dst.size.y < 0.0
	var cut_l := inter.position.x - span.position.x
	var cut_r := span.end.x - inter.end.x
	var cut_t := inter.position.y - span.position.y
	var cut_b := span.end.y - inter.end.y
	var out := it.duplicate()
	out["src"] = Rect2(src.position + Vector2((cut_r if flip_x else cut_l) * k.x, (cut_b if flip_y else cut_t) * k.y),
			inter.size * k)
	out["dst"] = Rect2(inter.position, Vector2(-inter.size.x if flip_x else inter.size.x,
			-inter.size.y if flip_y else inter.size.y))
	return out
