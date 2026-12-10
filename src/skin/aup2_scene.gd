class_name Aup2Scene
extends RefCounted
## Aup2.parse() 的結果：一個 AviUtl2 場景，draw_list(frame) 算「第 frame 格要畫什麼」。
##
## 清單座標是**場景座標**：左上角 (0,0)、右下角 (width,height)；aup2 的 X=0,Y=0 是場景中心。
## 放到演奏畫面上要由呼叫端平移（上段背景 1920×276、下段 1920×540…），超出場景的部分也由呼叫端裁掉
## （原檔常有比場景大的圖，例如 276 高的場景裡放 556 高的 Big_Wave）。

## 時間制御曲線：preset.params 的 (vx,vy) 當三次貝茲控制點的位移時乘上的倍率（1＝直接當控制點）。
const CURVE_HANDLE := 1.0
## 索引一桶的格數
const BUCKET := 64

var width := 0
var height := 0
var rate := 0
var length := 0  # 最後一格＋1
var warnings := PackedStringArray()
## 檔名 → 原圖尺寸（Vector2）。load_file() 從 PNG 檔頭填；parse() 的場景要由呼叫端／測試自己填。
## draw_list() 遇到這裡沒有的檔名會試著讀 base_dir 底下的 PNG 檔頭：讀到才記進來；讀不到就略過那一筆、
## 在 warnings 記一次完整路徑（失敗只記在那個路徑上，換 base_dir 會重試）。
var image_sizes: Dictionary = {}

var _indexed := false  # 索引（見 draw_list）建好了；add_object() 會作廢
var _buckets: Array = []
var _group_buckets: Array = []
var _paths: Dictionary = {}  # 檔名 → base_dir/檔名（_tex_path）
var _paths_dir := ""
var _unreadable: Dictionary = {}  # 讀不到檔頭的完整路徑（已記過 warning）
var _images: Array[Dictionary] = []  # 依 layer 由小到大
var _groups: Array[Dictionary] = []


## Aup2.parse() 用：加入一個已解析的物件
func add_object(obj: Dictionary) -> void:
	var list := _groups if obj["kind"] == "group" else _images
	var i := list.size()
	while i > 0 and int(list[i - 1]["layer"]) > int(obj["layer"]):
		i -= 1
	list.insert(i, obj)
	_indexed = false


## 物件引用到的圖檔名（不重複）
func files() -> PackedStringArray:
	var out := PackedStringArray()
	for o in _images:
		if not out.has(o["file"]):
			out.append(o["file"])
	return out


## 第 frame 格（場景 rate 下的整數格，超出 length 由呼叫端取餘數）要畫的清單，layer 小的先畫。
## 一筆：{"tex", "dst", "src", "mod", "rot"（弧度，順時針為正）, "pivot"（旋轉中心，場景座標）, "blend"（""｜"add"｜"mul"）}。
## 左右／上下反転以 dst 寬／高取負表示：Godot 的 draw_texture_rect_region 收到負尺寸會翻轉、仍畫在 [x, x+|w|]。
## 不掃全部物件：第一次呼叫時建索引（依 BUCKET 格分桶，只看這一格附近有出現的物件；群組也依格分桶）。
## 結果與 draw_list_by_scan() 逐筆相同（test_aup2_index.gd）。
func draw_list(frame: int, base_dir: String) -> Array[Dictionary]:
	if not _indexed:
		_build_index()
	var out: Array[Dictionary] = []
	if frame < 0:
		return out
	var b := frame / BUCKET
	if b >= _buckets.size():
		return out
	for i: int in _buckets[b]:
		var o := _images[i]
		if frame < int(o["start"]) or frame > int(o["end"]):
			continue
		var layer := int(o["layer"])
		var groups: Array[Dictionary] = []
		for gi: int in _group_buckets[b]:  # 近的（layer 大的）在前
			var g := _groups[gi]
			var gl := int(g["layer"])
			if gl >= layer or frame < int(g["start"]) or frame > int(g["end"]):
				continue
			var n := int(g["targets"])
			if n == 0 or layer <= gl + n:
				groups.append(g)
		var it := _item(o, frame, base_dir, groups)
		if not it.is_empty():
			out.append(it)
	return out


## 不用索引、每個物件都檢查的原始算法（逐格比對用；不在演奏中呼叫）
func draw_list_by_scan(frame: int, base_dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o in _images:
		if frame < int(o["start"]) or frame > int(o["end"]):
			continue
		var it := _item(o, frame, base_dir, _groups_over(int(o["layer"]), frame))
		if not it.is_empty():
			out.append(it)
	return out


## 物件 o 在 frame 格的一筆；不畫（缺圖、全透明、縮到 0、裁光）回 {}。groups：作用在它上面的群組，近的在前
func _item(o: Dictionary, frame: int, base_dir: String, groups: Array[Dictionary]) -> Dictionary:
	var origin := Vector2(width, height) / 2.0
	var size := _size_of(o["file"], base_dir)
	if size == Vector2.ZERO:
		return {}
	var u := progress_of(o, frame)
	var t: Dictionary = o["tracks"]
	var alpha := clampf(1.0 - value(t.get("alpha"), u, 0.0) / 100.0, 0.0, 1.0)
	var scale := Vector2.ONE * value(t.get("zoom"), u, 100.0) / 100.0
	for r: Dictionary in o["resize"]:
		var z := value(r.get("zoom"), u, 100.0) / 100.0
		scale *= Vector2(value(r.get("sx"), u, 100.0), value(r.get("sy"), u, 100.0)) / 100.0 * z
	var pos := Vector2(value(t.get("x"), u, 0.0), value(t.get("y"), u, 0.0))
	# グループ制御：近的（layer 大的）先套，再一路往外
	for g in groups:
		var gu := progress_of(g, frame)
		var gt: Dictionary = g["tracks"]
		var gz := value(gt.get("zoom"), gu, 100.0) / 100.0
		pos = pos * gz + Vector2(value(gt.get("x"), gu, 0.0), value(gt.get("y"), gu, 0.0))
		scale *= gz
	if alpha <= 0.0 or is_zero_approx(scale.x) or is_zero_approx(scale.y):
		return {}
	# クリッピング：從原圖四邊裁掉（左, 上, 右, 下）
	var c: Array = o["clip"]
	var src := Rect2(c[0], c[1], size.x - c[0] - c[2], size.y - c[1] - c[3])
	if src.size.x <= 0.0 or src.size.y <= 0.0:
		return {}
	var shift := Vector2.ZERO  # 裁切後的圖中心相對於原圖中心
	if not o["recenter"]:
		shift = Vector2(c[0] - c[2], c[1] - c[3]) / 2.0
	var center := Vector2(value(t.get("cx"), u, 0.0), value(t.get("cy"), u, 0.0))
	var pivot := origin + pos
	var dsize := src.size * scale.abs()
	var dpos := pivot + (shift - center) * scale - dsize / 2.0
	if o["flip_h"]:
		dsize.x = -dsize.x
	if o["flip_v"]:
		dsize.y = -dsize.y
	return {"tex": _tex_path(o["file"], base_dir), "dst": Rect2(dpos, dsize), "src": src,
			"mod": Color(1, 1, 1, alpha), "rot": deg_to_rad(value(t.get("rot"), u, 0.0)),
			"pivot": pivot, "blend": o["blend"]}


## 建索引（draw_list 第一次用到時也會建；演奏中不要才第一次建，所以 Aup2Stack 載入時就叫）
func build_index() -> void:
	if not _indexed:  # 場景是 SkinLoader.aup2_scene() 共用的：建過就不再建
		_build_index()


## 索引：_buckets[b]＝第 b 桶（格 b×BUCKET .. +BUCKET−1）內有出現的物件（_images 的序號，維持 layer 由小到大）；
## _group_buckets[b]＝同一桶內有出現的群組（_groups 的序號，由大到小＝近的在前；layer 與対象レイヤー數到 draw_list 再判斷）
func _build_index() -> void:
	var last := -1
	for o in _images:
		last = maxi(last, int(o["end"]))
	for g in _groups:
		last = maxi(last, int(g["end"]))
	var count := last / BUCKET + 1 if last >= 0 else 0
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(count)
	var group_buckets: Array[PackedInt32Array] = []
	group_buckets.resize(count)
	for i in _images.size():
		var o := _images[i]
		for b in range(maxi(int(o["start"]), 0) / BUCKET, mini(int(o["end"]) / BUCKET + 1, count)):
			buckets[b].append(i)
	for gi in range(_groups.size() - 1, -1, -1):
		var g := _groups[gi]
		for b in range(maxi(int(g["start"]), 0) / BUCKET, mini(int(g["end"]) / BUCKET + 1, count)):
			group_buckets[b].append(gi)
	_buckets = buckets
	_group_buckets = group_buckets
	_indexed = true


## 作用在 layer 這層、frame 這格的群組，近的在前
func _groups_over(layer: int, frame: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_groups.size() - 1, -1, -1):
		var g := _groups[i]
		var gl := int(g["layer"])
		if gl >= layer or frame < int(g["start"]) or frame > int(g["end"]):
			continue
		var n := int(g["targets"])
		if n == 0 or layer <= gl + n:  # 対象レイヤー数=0＝下面全部
			out.append(g)
	return out


## base_dir/file。同一個字串每筆共用（快取住的清單不會每筆各佔一份路徑）；換 base_dir 就重建
func _tex_path(file: String, base_dir: String) -> String:
	if base_dir != _paths_dir:
		_paths.clear()
		_paths_dir = base_dir
	var p: String = _paths.get(file, "")
	if p.is_empty():
		p = base_dir.path_join(file)
		_paths[file] = p
	return p


func _size_of(file: String, base_dir: String) -> Vector2:
	if image_sizes.has(file):
		return image_sizes[file]
	var path := base_dir.path_join(file)
	if _unreadable.has(path):
		return Vector2.ZERO
	var size := Aup2.png_size(path)
	if size == Vector2.ZERO:
		_unreadable[path] = true
		warnings.append("讀不到圖片尺寸：%s" % path)
	else:
		image_sizes[file] = size
	return size


## 物件在 frame 格的時間位置：起格 0、迄格 1（單格物件一律 0）
static func progress_of(o: Dictionary, frame: int) -> float:
	var span := int(o["end"]) - int(o["start"])
	if span <= 0:
		return 0.0
	return clampf(float(frame - int(o["start"])) / span, 0.0, 1.0)


## 軌道在時間位置 u 的值；沒有這個軌道回 fallback
static func value(tr: Variant, u: float, fallback: float) -> float:
	if tr == null:
		return fallback
	var a: float = tr["a"]
	var b: float = tr["b"]
	if a == b:
		return a
	return a + (b - a) * progress(tr, u)


## 時間位置 u（0..1）→ 值的進度（0..1）
static func progress(tr: Dictionary, u: float) -> float:
	var c: Array = tr["curve"]
	if not c.is_empty():
		return bezier(u, c[0] * CURVE_HANDLE, c[1] * CURVE_HANDLE, 1.0 - c[2] * CURVE_HANDLE, 1.0 - c[3] * CURVE_HANDLE)
	match int(tr["ease"]):
		1:  # 加速（設定值的意義沒有文件）
			return u * u
		2:  # 減速
			return 1.0 - (1.0 - u) * (1.0 - u)
		3:
			return u * u * (3.0 - 2.0 * u)
	return u


## 三次貝茲 (0,0)-(x1,y1)-(x2,y2)-(1,1)：x 是時間、y 是值，給 x 求 y（x 對參數單調時二分法）
static func bezier(x: float, x1: float, y1: float, x2: float, y2: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for _i in 40:
		var mid := (lo + hi) / 2.0
		if _cubic(mid, x1, x2) < x:
			lo = mid
		else:
			hi = mid
	return _cubic((lo + hi) / 2.0, y1, y2)


static func _cubic(t: float, p1: float, p2: float) -> float:
	var s := 1.0 - t
	return 3.0 * s * s * t * p1 + 3.0 * s * t * t * p2 + t * t * t
