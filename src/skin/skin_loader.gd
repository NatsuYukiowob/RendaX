class_name SkinLoader
extends RefCounted
## 皮膚（玩家自備的現成皮膚）素材存取：相對路徑 → Texture2D／AudioStream／Font，一律快取（皮膚沒有字型時 font() 回系統字型）。
## 皮膚放在 repo 外（手機的 files/Skins/<名稱>/），所以不能用 load()／ResourceLoader，
## 要用各類別的 load_from_file()。缺檔、毀損檔一律回 null 並計入 missing()，不得崩潰。
##
## 皮膚包（SkinPack）：pack_dir 有 manifest.json 時，包裡有的貼圖從包的頁取，
## 回帶 margin 的 AtlasTexture（get_size()＝原畫布、filter_clip＝true），對呼叫端跟 PNG 一樣；沒有包、包過期、格式這台不支援 → 照舊讀 PNG。
## - pack_dir：建構時給；沒給＝環境變數 TAIKO_SKIN_PACK_DIR（設成空字串＝停用包），再沒有＝<皮膚>/.pack/。
## - 讀頁的時機：texture() 第一次要到某頁的圖時讀那一頁（元件在 setup() 要，演奏中只查表）；load_group() 一次讀整組並握住。
## - 釋放：release()／release_dirs()／release_group() 從快取拿掉；頁只被 AtlasTexture 參照（快取裡記 WeakRef），沒有人握著就真的釋放。
## - 過期：manifest 記每個來源 PNG 的大小；PNG 存在但大小不同 → 整包不用、退回 PNG、push_warning 一次。PNG 不存在不算過期（手機上可以只有包）。
## - 包裡的圖用到 "mul" 混色時畫得跟 PNG 不同（裁掉的透明區不參與乘算）→ EnsoView 報一次錯（測試用的皮膚沒有乘算物件）。
##
## 背景預檢：_usable(k) 第一次碰一包時要對它每個來源 PNG 做 file_exists／get_size（手機約 0.5–0.7ms 一個，
## chara/01.DonChan/core 650 個）→ 選曲咚醬改成 preflight() 先在 WorkerThreadPool 檢查，load_step() 等 preflight_collect() 收完才走。
## - _usable(k) 讀 pack_dir、root、_packs[k] 的 pack／bytes／sources／state；寫 index、state；副作用 print 或 _warn_once（_warned、push_warning）。
##   呼叫端都在主執行緒：load_group、has_group_pack、frame_count、canvas_size、pack_motion、_pack_texture（＝texture）。
## - 工作只碰副本：Preflight 握路徑字串、Packed 陣列與一個 Callable（預設 check_pack 這個純函式），不握 SkinLoader、不讀 _packs。
## - 寫回只在主執行緒（preflight_collect → _apply，print／警告字串跟同步路徑同一份）。
## - 同步路徑先到就以它為準：結果回來前主執行緒已同步檢查過的包（state 非 0）收的時候略過，不覆寫、不重印、不重警告。
## - 每件工作恰好 wait 一次（collect 或 preflight_wait；wait 過的 id 設成 -1）：WorkerThreadPool 沒收的工作在引擎結束時會 abort。

const IMG := "Image/04.EnsoGame/"
## 包的資料夾的環境變數（設成空字串＝停用包）
const PACK_ENV := "TAIKO_SKIN_PACK_DIR"
## pack_report() 列出退回 PNG 的路徑最多幾個
const PACK_REPORT_PATHS := 10

## 皮膚沒有 Font/Default.otf 時用的系統字型（system_font()）：依序找這些家族，粗體
const SYSTEM_FONT_NAMES: PackedStringArray = ["Noto Sans CJK JP", "Noto Sans JP", "sans-serif"]
const SYSTEM_FONT_WEIGHT := 700

## 演奏畫面必要的素材；缺任何一項都還是能啟動，只是 missing() 會列出來。
static var REQUIRED: PackedStringArray = _build_required()
static var _system_font: SystemFont = null

var root: String = ""
## 皮膚包的資料夾（""＝不用包）
var pack_dir: String = ""

var _tex: Dictionary = {}
var _audio: Dictionary = {}
var _font: Dictionary = {}
var _packs: Array[Dictionary] = []  # manifest 的每一包＋執行期狀態（見 _read_manifest）
var _pack_of: Dictionary = {}  # 圖的相對路徑 → 包的序號
var _dir_pack: Dictionary = {}  # 咚醬動作目錄 → 包的序號
var _group_pack: Dictionary = {}  # 組名 → 包的序號
var _motions: Dictionary = {}  # "<目錄>|<隔幀>" → CharaMotion
var _warned: Dictionary = {}
var _aup2: Dictionary = {}  # Anime.aup2 的皮膚相對目錄 → [檔案內容的 hash, 解析好的 Aup2Scene]（aup2_scene）
var _format := ""  # manifest 的 format（回報用）
var _origin: Dictionary = {}  # 圖的相對路徑 → true＝從包拿到、false＝退回 PNG（第一次解析那張圖時記；見 pack_report）


## 背景預檢的一件工作：只握副本（路徑字串、Packed 陣列）與一個 Callable，不握 SkinLoader（畫面 free 後 loader 要能被放掉）
class Preflight extends RefCounted:
	var id := -1                    # WorkerThreadPool 的 task id（wait 過之後是 -1）
	var check: Callable             # check_pack 或測試的替身；簽名同 check_pack
	var packs: Array[int] = []      # 要檢查的包序號（主執行緒寫回用，工作不讀 _packs）
	var args: Array = []            # 每包一組 [file: String, root: String, bytes: int, sources: PackedStringArray, sizes: PackedInt64Array]
	var results: Array = []         # 每包一個 check_pack 的回傳；run() 寫
	var usec := 0                   # run() 自己花的微秒

	func run() -> void:
		var t0 := Time.get_ticks_usec()
		for a: Array in args:
			results.append(check.callv(a))
		usec = Time.get_ticks_usec() - t0


static func _build_required() -> PackedStringArray:
	var req := PackedStringArray([
		IMG + "Bar.png",
		IMG + "Judge.png",
		IMG + "Notes/JudgementFrame.png",
		IMG + "Lane/Background_1P.png",
		IMG + "Lane/GoGo.png",
		IMG + "MiniTaiko/Background_1P.png",
		IMG + "MiniTaiko/Background_Score.png",
		IMG + "MiniTaiko/MiniTaiko.png",
		IMG + "MiniTaiko/Combo_Number.png",
		IMG + "MiniTaiko/Score.png",
		IMG + "MiniTaiko/Combo_MiniText.png",
		IMG + "Gauge/Gauge_Base.png",
		IMG + "Gauge/Gauge_Light.png",
		IMG + "Gauge/Soul_Text.png",
		IMG + "Gauge/Gauge_Clear_Text.png",
		IMG + "Gauge/Soul_Anime.png",
		IMG + "Effects/Hit_Explosion.png",
		IMG + "Effects/Hit_Effects.png",
		"Font/Default.otf",
		"Sound/Taiko/0.Taiko/don.ogg",
		"Sound/Taiko/0.Taiko/ka.ogg",
		"Sound/Taiko/Balloon.ogg",
	])
	# 音符圖：三種表情 × 0..10（0-3 音符、4-9 黃條頭身尾、10 氣球）
	for face in 3:
		for i in 11:
			req.append(IMG + "Notes/Normal/%d/%d.png" % [face, i])
	return req


## 這套皮膚的包資料夾（_init 與 has_assets 共用）：packs 有給就用它；null＝環境變數 TAIKO_SKIN_PACK_DIR，沒設就是 <skin_root>/.pack
static func pack_dir_of(skin_root: String, packs: Variant = null) -> String:
	if packs == null:
		packs = OS.get_environment(PACK_ENV) if OS.has_environment(PACK_ENV) else skin_root.path_join(".pack")
	return str(packs)


## 這個資料夾像不像一套皮膚：包資料夾有 manifest.json（1 次呼叫），或 REQUIRED 任一項的散裝檔存在（第一項命中就停；全缺最壞 55 次）。
## 只查存在：不建 SkinLoader、不解析 manifest、不載圖（SkinPick 每次進選曲／開局都會問）。
## 已知而接受：manifest.json 在但 .tpk 被刪／截斷、又沒有散裝檔 → 仍算是，照舊當玩家皮膚、畫面報缺項。
## TAIKO_SKIN_PACK_DIR 指到別處且有 manifest → 所有資料夾都算是（刻意：loader 真的會用那個包）。
static func has_assets(skin_root: String) -> bool:
	var packs := pack_dir_of(skin_root)
	# 空字串＝停用皮膚包（同 _read_manifest）：不查，免得 "".path_join 變成相對路徑去查到別的 manifest.json
	if not packs.is_empty() and FileAccess.file_exists(packs.path_join(SkinPack.MANIFEST)):
		return true
	for rel in REQUIRED:
		if FileAccess.file_exists(skin_root.path_join(rel)):
			return true
	return false


## packs：皮膚包資料夾（""＝不用包）；null＝環境變數 TAIKO_SKIN_PACK_DIR，沒設就是 <skin_root>/.pack
func _init(skin_root: String, packs: Variant = null) -> void:
	root = skin_root
	pack_dir = pack_dir_of(skin_root, packs)
	_read_manifest()


## 命中快取只查一次字典（演奏中每一筆清單都會走到這裡）
func texture(rel: String) -> Texture2D:
	if _tex.has(rel):
		return _tex[rel]
	var tex := _pack_texture(rel)
	var from_pack := tex != null
	if tex == null:
		var path := root.path_join(rel)
		if FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_origin[rel] = from_pack  # 計數只在第一次解析時記（命中快取的路徑不碰它）
	_tex[rel] = tex
	return tex


## 命中計數：「從包拿到幾張／退回 PNG 幾張」，算不重複的相對路徑（同一張要 100 次算 1 次），
## 只算現在還在快取裡的（放掉的組不算）。第一次解析那張圖時才記，命中快取的 texture() 不受影響。
## 歸零：EnsoView.setup() 開頭呼叫 reset_pack_stats()＝把已放掉的圖的紀錄丟掉。**不是把計數清零**：PlayMain 在 setup 之前先 missing() 預熱了
## REQUIRED、第二局起大部分圖也已在快取裡，真的清零的話這些都不會進這一行（漏數）→ 改成「現在快取裡的全部」（第二局起也包含前幾局留下、不會釋放的圖，例如沒抽到的組的 footer、依譜面才載的 enso/core 圖）。
func reset_pack_stats() -> void:
	for rel: String in _origin.keys():
		if _tex.get(rel) == null:
			_origin.erase(rel)


## {"hit": 從包拿到的張數, "png": 退回 PNG 的張數, "png_paths": 退回的前 10 個相對路徑（解析順序）,
## "motion_pack"／"motion_png": 咚醬動作目錄走包／走 PNG 的個數（沒有任何幀的目錄不算）}
func pack_stats() -> Dictionary:
	var out := {"hit": 0, "png": 0, "png_paths": PackedStringArray(), "motion_pack": 0, "motion_png": 0}
	var paths := PackedStringArray()
	for rel: String in _origin:
		if _tex.get(rel) == null:
			continue
		if _origin[rel]:
			out["hit"] += 1
		else:
			out["png"] += 1
			if paths.size() < PACK_REPORT_PATHS:
				paths.append(rel)
	out["png_paths"] = paths
	var dirs := {}
	for key: String in _motions:
		var m: CharaMotion = _motions[key]
		if m.count() > 0:
			dirs[key.get_slice("|", 0)] = m.from_pack
	for d: String in dirs:
		out["motion_pack" if dirs[d] else "motion_png"] += 1
	return out


## 一行給 log（手機 logcat 用來確認沒有漏包）。沒有可用的包：「skin pack: 無（PNG 路徑）」
func pack_report() -> String:
	if _packs.is_empty():
		return "skin pack: 無（PNG 路徑）"
	var st := pack_stats()
	var line := "skin pack: %d 包（%s），命中 %d，退回 PNG %d" % [_packs.size(), _format, st["hit"], st["png"]]
	if int(st["png"]) > 0:
		line += "：" + ", ".join(st["png_paths"])
	return line


## 咚醬動作目錄的那一行（沒有包時回空）
func motion_report() -> String:
	if _packs.is_empty():
		return ""
	var st := pack_stats()
	return "skin pack: 動作目錄：包 %d／PNG %d" % [st["motion_pack"], st["motion_png"]]


## 從快取拿掉（下次 texture() 重讀）。演奏中不要呼叫
func release(paths: PackedStringArray) -> void:
	for rel in paths:
		_tex.erase(rel)


## 皮膚相對目錄 rel_dir 的 Anime.aup2（file：別的檔名，例 Player_Bloom/BloomAnime.aup2），解析好的場景（尺寸已從 PNG 檔頭讀進 image_sizes）。沒有這個檔回空場景。
## 依目錄快取：文字解析是開曲最大的一塊（Upper/5 Normal 150ms＋Clear 216ms，桌面），apply_sets() 重新 setup 時沒換的那組不再解析。
## 每次仍讀檔（3ms）比內容 hash，檔案變了就重新解析；場景是共用的（呼叫端不可改它的物件表）。
## 生命週期＝這個 SkinLoader（換皮膚＝新的 loader＝清空）；release_dirs() 放掉前綴底下的（換組時舊組的場景跟貼圖一起放）。
## 記憶體：背景四疊（Upper/5 Normal＋Clear、Lower Normal＋Clear）的場景合計約 30MB（桌面實測）——疊本來就握著，快取只是讓放掉疊之後它們多留到 release_dirs。
func aup2_scene(rel_dir: String, file := "Anime.aup2") -> Aup2Scene:
	var path := root.path_join(rel_dir).path_join(file)
	if not FileAccess.file_exists(path):
		return Aup2Scene.new()
	var text := FileAccess.get_file_as_string(path)
	var h := text.hash()
	var key := rel_dir if file == "Anime.aup2" else rel_dir.path_join(file)  # 預設檔名的鍵不變（release_dirs 照前綴比對）
	var hit: Array = _aup2.get(key, [])
	if not hit.is_empty() and hit[0] == h:
		return hit[1]
	var sc := Aup2.parse(text)
	sc.image_sizes = Aup2.png_sizes(path.get_base_dir(), sc.files())
	_aup2[key] = [h, sc]
	return sc


## 拿掉這些目錄底下（皮膚相對路徑的前綴）的貼圖、咚醬動作與解析好的 aup2。換組（背景、舞者、觀眾）時用
func release_dirs(prefixes: PackedStringArray) -> void:
	if prefixes.is_empty():
		return
	for cache: Dictionary in [_tex, _motions, _aup2]:
		for key: String in cache.keys():
			for pre in prefixes:
				if (key + "/").begins_with(pre):  # 鍵可能就是組目錄本身（Anime.aup2 直接放在組目錄，例 Mob/1）
					cache.erase(key)
					break


## 開曲時把一組（manifest 的 group，例 "chara/01.DonChan/core"）的頁全部讀進來並握住；回 true＝走包。
## 沒有這個包（或過期、格式不支援）回 false：呼叫端照舊（CharaMotion 讀 PNG）
func load_group(group: String) -> bool:
	var k: int = _group_pack.get(group, -1)
	if k < 0 or not _usable(k):
		return false
	var p := _packs[k]
	if not (p["held"] as Array).is_empty():
		return true
	var t0 := Time.get_ticks_usec()
	var want := []
	for n in (p["index"] as Array).size():
		want.append(n)
	var pages := _pages(k, want)
	p["held"] = pages.values()
	print("skin pack: load_group %s：%d 頁，%.1f ms" % [group, pages.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	return true


## 這一組（manifest 的 group，例 "dancer/0"）有可用的包嗎（包檔讀得到、沒過期、格式這台支援）。不載任何頁
func has_group_pack(group: String) -> bool:
	var k: int = _group_pack.get(group, -1)
	return k >= 0 and _usable(k)


## 放掉一組：頁不再握住、這組的貼圖與咚醬動作從快取拿掉（元件也放掉之後才真的釋放）。沒有包時照組名放掉 PNG 路徑的動作
func release_group(group: String) -> void:
	var dirs := SkinPack.group_dirs(group)
	var k: int = _group_pack.get(group, -1)
	if k >= 0:
		var p := _packs[k]
		p["held"] = []
		release(PackedStringArray((p["frames"] as Dictionary).keys()))
		dirs.append_array(PackedStringArray((p["counts"] as Dictionary).keys()))
	var prefixes := PackedStringArray()
	for d in dirs:
		prefixes.append(d + "/")
	release_dirs(prefixes)
	for d in dirs:
		for key: String in _motions.keys():
			if key.begins_with(d + "|"):
				_motions.erase(key)


## 動作目錄的原始張數（<n>.png 有幾張）：有包讀 manifest 的 counts，否則數資料夾
func frame_count(rel_dir: String) -> int:
	var k: int = _dir_pack.get(rel_dir, -1)
	if k >= 0 and _usable(k):
		return int(_packs[k]["counts"][rel_dir])
	return png_frames(root.path_join(rel_dir)).size()


## 資料夾裡 <n>.png 的 n，由小到大（不存在回空）
static func png_frames(dir: String) -> Array[int]:
	var names: Array[int] = []
	if not DirAccess.dir_exists_absolute(dir):
		return names  # get_files_at 遇到不存在的路徑會噴引擎錯誤
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "png" and f.get_basename().is_valid_int():
			names.append(f.get_basename().to_int())
	names.sort()
	return names


## 包裡這張圖的原畫布尺寸；不在（可用的）包裡回 ZERO（Aup2Stack 用它取代讀 PNG 檔頭）
func canvas_size(rel: String) -> Vector2i:
	var k: int = _pack_of.get(rel, -1)
	if k < 0 or not _usable(k):
		return Vector2i.ZERO
	var f: Array = _packs[k]["frames"][rel]
	return Vector2i(int(f[5]), int(f[6]))


## CharaMotion 的快取（依目錄與隔幀；chara.gd 與 balloon_chara.gd 共用同一份）
func cached_motion(rel_dir: String, every: int) -> CharaMotion:
	return _motions.get("%s|%d" % [rel_dir, every])


func cache_motion(rel_dir: String, every: int, m: CharaMotion) -> void:
	_motions["%s|%d" % [rel_dir, every]] = m


## 包裡的咚醬動作：{"textures": Array[Texture2D]（不帶 margin 的 AtlasTexture）, "offsets": Array[Vector2], "canvas": Vector2, "count": 原始張數}。
## 沒有、過期、包的隔幀跟 every 不同 → {}（呼叫端讀 PNG）
func pack_motion(rel_dir: String, every: int) -> Dictionary:
	var k: int = _dir_pack.get(rel_dir, -1)
	if k < 0 or not _usable(k):
		return {}
	var p := _packs[k]
	var ev: Dictionary = p["every"]
	var pack_every := int(ev.get(rel_dir.get_file(), ev.get("default", 1)))
	if pack_every != every:
		_warn_once("every:" + rel_dir, "皮膚包 %s 的 %s 是隔 %d 幀，要的是隔 %d → 讀 PNG" % [p["pack"], rel_dir, pack_every, every])
		return {}
	var count := int(p["counts"][rel_dir])
	var want := {}
	for i in range(0, count, every):
		var f: Array = p["frames"].get(rel_dir + "/%d.png" % i, [])
		if not f.is_empty():
			want[int(f[0])] = true
	var pages := _pages(k, want.keys())
	var textures: Array[Texture2D] = []
	var offsets: Array[Vector2] = []
	var canvas := Vector2.ZERO
	for i in range(0, count, every):
		var f: Array = p["frames"].get(rel_dir + "/%d.png" % i, [])
		var page: Texture2D = pages.get(int(f[0])) if not f.is_empty() else null
		if page == null and not f.is_empty():
			_warn_pages(k)  # 缺頁（包被截斷）：這個動作目錄整個讀 PNG
			return {}
		if page == null:
			textures.append(null)
			offsets.append(Vector2.ZERO)
			continue
		var at := AtlasTexture.new()
		at.atlas = page
		at.region = Rect2(f[1], f[2], f[3], f[4])
		at.filter_clip = true
		textures.append(at)
		offsets.append(Vector2(f[7], f[8]))
		if canvas == Vector2.ZERO:
			canvas = Vector2(f[5], f[6])
	return {"textures": textures, "offsets": offsets, "canvas": canvas, "count": count}


## pack_dir/manifest.json → _packs 與查表。格式這台不支援 → 整個不用（警告一次）
func _read_manifest() -> void:
	if pack_dir.is_empty():
		return
	var path := pack_dir.path_join(SkinPack.MANIFEST)
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not (data as Dictionary).get("packs") is Array:
		_warn_once("manifest", "皮膚包 %s 讀不懂，退回 PNG" % path)
		return
	var fmt: int = SkinPack.FMT_NAMES.get(str(data.get("format", "")), -1)
	if fmt < 0 or not SkinPack.supported(fmt):
		_warn_once("format", "皮膚包 %s 的格式 %s 這台不支援，退回 PNG" % [path, data.get("format")])
		return
	_format = str(data.get("format", ""))
	for p: Dictionary in data["packs"]:
		var k := _packs.size()
		_packs.append({"pack": str(p.get("pack", "")), "group": str(p.get("group", "")),
			"frames": p.get("frames", {}), "sources": p.get("sources", {}), "counts": p.get("counts", {}),
			"every": p.get("every", {}), "bytes": int(p.get("bytes", -1)), "state": 0, "index": [], "pages": {}, "held": []})
		for rel: String in _packs[k]["frames"]:
			_pack_of[rel] = k
		for d: String in _packs[k]["counts"]:
			_dir_pack[d] = k
		_group_pack[_packs[k]["group"]] = k


## 第 k 包能不能用（第一次問時檢查：包檔的索引讀得到、每一頁都在檔案長度之內（沒被截斷）、檔長＝manifest 的 bytes（有這個鍵時）、來源 PNG 存在的大小都對得上）；印一行走哪條路
func _usable(k: int) -> bool:
	var p := _packs[k]
	if int(p["state"]) != 0:
		return int(p["state"]) > 0
	var a := _check_args(k)
	return _apply(k, check_pack(a[0], a[1], a[2], a[3], a[4]))


## 第 k 包給 check_pack 的引數（副本）：[包檔路徑, root, bytes, 來源相對路徑, 來源大小]
func _check_args(k: int) -> Array:
	var p := _packs[k]
	var names := PackedStringArray()
	var sizes := PackedInt64Array()
	for rel: String in p["sources"]:
		names.append(rel)
		sizes.append(int(p["sources"][rel][0]))
	return [pack_dir.path_join(p["pack"]), root, int(p["bytes"]), names, sizes]


## 純函式（工作執行緒與 _usable 的同步路徑共用同一份）：一個包能不能用。回 {"index": Array[Dictionary], "why": String}（why ""＝可用）。
## 不 print、不警告、不碰任何 SkinLoader 成員（副作用都在 _apply）
static func check_pack(file: String, root: String, bytes: int, sources: PackedStringArray, sizes: PackedInt64Array) -> Dictionary:
	var why := ""
	var index := SkinPack.read_index(file)
	var length := FileAccess.get_size(file) if not index.is_empty() else 0  # 沒有的檔 get_size 會報引擎錯誤
	var declared := 0
	var cut := false
	for e: Dictionary in index:
		var end := int(e["offset"]) + int(e["size"])
		declared = maxi(declared, end)
		cut = cut or int(e["offset"]) < 0 or int(e["offset"]) > length - int(e["size"])  # 不比 end > length：offset 接近 2^63 時 end 溢位成負數
	if index.is_empty():
		why = "包檔讀不到：%s" % file
	elif cut:
		why = "檔案被截斷（adb push 中斷？）：索引宣告到 %d bytes、實際檔長 %d bytes" % [declared, length]
	elif bytes >= 0 and bytes != length:
		why = "manifest 記的 %d bytes、實際檔長 %d bytes（manifest 與 .tpk 不是同一次烘的？）" % [bytes, length]
	else:
		for i in sources.size():
			var src := root.path_join(sources[i])
			if FileAccess.file_exists(src) and FileAccess.get_size(src) != sizes[i]:
				why = "來源 PNG 改過（大小不同）：%s" % sources[i]
				break
	return {"index": index, "why": why}


## check_pack 的結果寫回第 k 包（主執行緒）；印一行走哪條路
func _apply(k: int, r: Dictionary) -> bool:
	var p := _packs[k]
	var why: String = r["why"]
	p["index"] = r["index"]
	p["state"] = -1 if not why.is_empty() else 1
	if why.is_empty():
		print("skin pack: %s ← 包 %s（%d 頁）" % [p["group"], p["pack"], (p["index"] as Array).size()])
	else:
		_warn_once("stale:" + str(p["pack"]), "皮膚包 %s 不用、退回 PNG：%s" % [p["pack"], why])
	return why.is_empty()


## 主執行緒：對這幾組裡「還沒檢查過、manifest 有」的包開一件背景工作；沒有要檢查的回 null。check 是測試縫
func preflight(groups: PackedStringArray, check: Callable = SkinLoader.check_pack) -> Preflight:
	var job := Preflight.new()
	for g in groups:
		var k: int = _group_pack.get(g, -1)
		if k < 0 or int(_packs[k]["state"]) != 0 or k in job.packs:
			continue
		job.packs.append(k)
		job.args.append(_check_args(k))
	if job.packs.is_empty():
		return null
	job.check = check
	job.id = WorkerThreadPool.add_task(job.run, false, "skin preflight")
	return job


## 主執行緒：job 做完了就 wait、把結果寫回（state 已不是 0 的包＝主執行緒同步檢查過了，略過不覆寫）；回 true＝收完（job 是 null 也回 true）
func preflight_collect(job: Preflight) -> bool:
	if job == null:
		return true
	if job.id >= 0:
		if not WorkerThreadPool.is_task_completed(job.id):
			return false
		WorkerThreadPool.wait_for_task_completion(job.id)
		job.id = -1
	for i in mini(job.packs.size(), job.results.size()):
		var k := job.packs[i]
		if int(_packs[k]["state"]) == 0:
			_apply(k, job.results[i])
	return true


## PREDELETE 用：還在跑就等它做完（不寫回）；job 是 null（或已經 wait 過）什麼都不做
static func preflight_wait(job: Preflight) -> void:
	if job == null or job.id < 0:
		return
	WorkerThreadPool.wait_for_task_completion(job.id)
	job.id = -1


## 這張圖（皮膚相對路徑）在哪一組的包；沒有回 ""
func group_of(rel: String) -> String:
	var k: int = _pack_of.get(rel, -1)
	return str(_packs[k]["group"]) if k >= 0 else ""


## 第 k 包的這幾頁（頁號 → ImageTexture）。已經在記憶體（有人握著）的不重讀
func _pages(k: int, want: Array) -> Dictionary:
	var p := _packs[k]
	var refs: Dictionary = p["pages"]
	var out := {}
	var missing := []
	for n: int in want:
		var t: Texture2D = (refs[n] as WeakRef).get_ref() if refs.has(n) else null
		if t != null:
			out[n] = t
		else:
			missing.append(n)
	if not missing.is_empty():
		var loaded := SkinPack.load_pages(pack_dir.path_join(p["pack"]), p["index"], missing)
		for n: int in loaded:
			refs[n] = weakref(loaded[n])
			out[n] = loaded[n]
	return out


## 包裡的圖 → 帶 margin 的 AtlasTexture（get_size()＝原畫布）；不在可用的包裡回 null
func _pack_texture(rel: String) -> Texture2D:
	var k: int = _pack_of.get(rel, -1)
	if k < 0 or not _usable(k):
		return null
	var f: Array = _packs[k]["frames"][rel]
	var page: Texture2D = _pages(k, [int(f[0])]).get(int(f[0]))
	if page == null:
		_warn_pages(k)
		return null
	var at := AtlasTexture.new()
	at.atlas = page
	at.region = Rect2(f[1], f[2], f[3], f[4])
	at.margin = Rect2(f[7], f[8], float(f[5]) - float(f[3]), float(f[6]) - float(f[4]))
	at.filter_clip = true
	return at


## 第 k 包有頁讀不到（截斷、壞頁）：每個包警告一次
func _warn_pages(k: int) -> void:
	_warn_once("pages:" + str(_packs[k]["pack"]), "皮膚包 %s 的頁資料不足（檔案被截斷？），缺的圖讀 PNG" % _packs[k]["pack"])


func _warn_once(key: String, msg: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(msg)


func audio(rel: String) -> AudioStream:
	if _audio.has(rel):
		return _audio[rel]
	var stream := load_audio(root.path_join(rel))
	_audio[rel] = stream
	return stream


## 讀外部音檔；讀不到或格式不支援回 null。PlaySession 的曲目音檔也走這裡。
## **一律先看檔頭**：測試用的皮膚的打擊音副檔名寫 .ogg，內容其實是 RIFF WAVE（IEEE float 48k），
## 照副檔名送去 OggVorbis 會解碼失敗。副檔名只在檔頭認不出來時當後備（例如沒有 ID3 的 MP3）。
static func load_audio(path: String) -> AudioStream:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var head := f.get_buffer(4).get_string_from_ascii()
	f.close()
	if head.begins_with("RIFF"):
		return AudioStreamWAV.load_from_file(path)
	if head.begins_with("OggS"):
		return AudioStreamOggVorbis.load_from_file(path)
	if head.begins_with("ID3"):
		return AudioStreamMP3.load_from_file(path)
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null


## 皮膚的字型；皮膚裡沒有（或讀不進來）就回系統字型 system_font()，所以不會是 null。
## 字型檔本身在不在看 skin_font()（missing() 用它，「皮膚缺 N 項」照樣算字型）。
func font(rel: String) -> Font:
	var f := skin_font(rel)
	return f if f != null else system_font()


## 皮膚裡的字型檔；沒有或讀不進來回 null（快取）
func skin_font(rel: String) -> FontFile:
	if _font.has(rel):
		return _font[rel]
	var result: FontFile = null
	var path := root.path_join(rel)
	if FileAccess.file_exists(path):
		var f := FontFile.new()
		if f.load_dynamic_font(path) == OK:
			result = f
	_font[rel] = result
	return result


## 皮膚沒有字型時的退路：SystemFont（名單 SYSTEM_FONT_NAMES、粗體）。全部畫面共用同一個實例（字形快取共用）。
## - 桌面（Linux 走 fontconfig）：名單上的 Noto Sans CJK JP 找得到就用它，日文直接有字形。
## - Android：引擎文件把 SystemFont 列為只支援 iOS／Linux／macOS／Windows，但 Godot 4.7 的 Android OS 有實作系統字型查找
##   （解析系統的 fonts.xml，system_fonts feature 為 true）。指定的名字在 Android 上不可靠：名字不符也可能回一個檔，底字多半是拉丁字型；
##   日文字形靠 allow_system_fallback 逐字向系統補（文字伺服器的逐字後備沒有排除 Android），漢字用哪個地區的字形看系統語系。
##   以上是讀引擎原始碼的結論，沒有在裝置上驗過。
static func system_font() -> SystemFont:
	if _system_font == null:
		_system_font = SystemFont.new()
		_system_font.font_names = SYSTEM_FONT_NAMES
		_system_font.font_weight = SYSTEM_FONT_WEIGHT
		_system_font.allow_system_fallback = true
	return _system_font


## REQUIRED 中讀不到或讀進來不合法的相對路徑。順便把素材預熱進快取。
func missing() -> PackedStringArray:
	var miss := PackedStringArray()
	for rel in REQUIRED:
		var ok := false
		match rel.get_extension().to_lower():
			"png":
				ok = texture(rel) != null
			"ogg", "mp3", "wav":
				ok = audio(rel) != null
			"otf", "ttf":
				ok = skin_font(rel) != null
			_:
				ok = FileAccess.file_exists(root.path_join(rel))
		if not ok:
			miss.append(rel)
	return miss


## 等分切格（Hit_Explosion 5×4、MiniTaiko 1×5、Combo_Number 10×3）。讀不到圖回空 Rect2。
func region(rel: String, cols: int, rows: int, col: int, row: int) -> Rect2:
	var tex := texture(rel)
	if tex == null or cols <= 0 or rows <= 0:
		return Rect2()
	var w := tex.get_width() / float(cols)
	var h := tex.get_height() / float(rows)
	return Rect2(col * w, row * h, w, h)


## 讀該目錄的 Config.json（測試用的皮膚的是 UTF-8 BOM ＋ CRLF）。無檔或格式不對回 {}。
func config(rel_dir: String) -> Dictionary:
	var path := root.path_join(rel_dir).path_join("Config.json")
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path).trim_prefix("﻿")
	var data: Variant = JSON.parse_string(txt)
	if data is Dictionary:
		return data
	return {}
