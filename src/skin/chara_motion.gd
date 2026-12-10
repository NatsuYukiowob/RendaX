class_name CharaMotion
extends RefCounted
## 角色的一組動作（`Image/99.Common/Chara/<角色>/<動作>/0..N.png`）。
## 每幀 820×599 但咚醬只佔中間一塊 → 每幀各自裁到不透明範圍、記下位移；隔幀（every）只留第 0、every、2·every… 張。
## 兩條路徑同一份呼叫碼：
## - 包：SkinLoader.pack_motion()——貼圖是不帶 margin 的 AtlasTexture（區域＝裁後），位移是 manifest 記的。
## - PNG：只讀 i % every == 0 的那些、各自裁切。
## 呼叫端一律 `pos + offset_at(i) * sc` 配 `texture_at(i).get_size()`；幀號一律用原始幀號（count() 是原始張數）。
## 由 SkinLoader 依（目錄, every）快取：同一個皮膚的元件共用一份；SkinLoader.release_group() 放掉。

## 留下來的幀：第 k 張＝原始第 k × every 張（讀不到的是 null）
var frames: Array[Texture2D] = []
## 與 frames 同序：裁後貼圖左上角相對畫布原點的位移（畫布像素）
var offsets: Array[Vector2] = []
var canvas := Vector2.ZERO  # 原畫布尺寸（第一幀）
var every := 1
## 這組動作是從皮膚包拿的（false＝讀 PNG；SkinLoader.pack_stats() 用）
var from_pack := false
var _count := 0


## 讀一組動作（有包走包、否則讀 PNG），結果記在 skin 的快取。讀不到的資料夾回空的（角色是選配素材，沒有就不畫）
static func load(skin: SkinLoader, rel_dir: String, every_n: int = SkinPack.CHARA_EVERY_DEFAULT) -> CharaMotion:
	if skin == null:
		return CharaMotion.new()
	every_n = maxi(every_n, 1)
	var hit := skin.cached_motion(rel_dir, every_n)
	if hit != null:
		return hit
	var m := CharaMotion.new()
	m.every = every_n
	var packed := skin.pack_motion(rel_dir, every_n)
	if not packed.is_empty():
		m.frames = packed["textures"]
		m.offsets = packed["offsets"]
		m.canvas = packed["canvas"]
		m._count = packed["count"]
		m.from_pack = true
	else:
		m._load_png(skin.root.path_join(rel_dir))
	skin.cache_motion(rel_dir, every_n, m)
	return m


## 測試用：直接給留下來的幀（count＝原始張數，省略＝frames.size() × every）
static func make(textures: Array[Texture2D], offs: Array[Vector2], every_n := 1, count := -1) -> CharaMotion:
	var m := CharaMotion.new()
	m.frames = textures
	m.offsets = offs
	m.every = every_n
	m._count = count if count >= 0 else textures.size() * every_n
	return m


func _load_png(dir: String) -> void:
	var names := SkinLoader.png_frames(dir)
	_count = names.size()
	for k in range(0, names.size(), every):
		var img := Image.load_from_file(dir.path_join("%d.png" % names[k]))
		if img == null or img.is_empty():
			frames.append(null)
			offsets.append(Vector2.ZERO)
			continue
		if canvas == Vector2.ZERO:
			canvas = Vector2(img.get_size())
		var used := img.get_used_rect()
		if used.size.x <= 0 or used.size.y <= 0:
			used = Rect2i(0, 0, 1, 1)  # 全透明的幀也要佔一格，時間軸才不會錯位
		frames.append(ImageTexture.create_from_image(img.get_region(used)))
		offsets.append(Vector2(used.position))


## 原始張數（normal 471；隔幀後留的是 ceil(count／every) 張）
func count() -> int:
	return _count


## 第 i 張（原始幀號）的貼圖：取第 i − i % every 張；超出範圍或讀不到回 null
func texture_at(i: int) -> Texture2D:
	var k := _slot(i)
	return frames[k] if k >= 0 else null


## 第 i 張（原始幀號）的貼圖左上角相對畫布原點的位移
func offset_at(i: int) -> Vector2:
	var k := _slot(i)
	return offsets[k] if k >= 0 else Vector2.ZERO


func _slot(i: int) -> int:
	if i < 0 or i >= _count:
		return -1
	var k := i / every
	return k if k < frames.size() else -1


## 這組動作在 duration 秒內播完一輪、循環播放時，t 秒該顯示第幾張（原始幀號）
func index_at(t: float, duration: float) -> int:
	if _count <= 0 or duration <= 0.0:
		return 0
	var phase := fposmod(maxf(t, 0.0), duration) / duration
	return mini(int(phase * _count), _count - 1)
