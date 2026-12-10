class_name SkinPack
extends RefCounted
## 皮膚包：皮膚貼圖預先烘成「頁」（RGBA8 或 ASTC 4×4），開曲時讀頁、不解 PNG。
## 讀頁、寫頁、格式與咚醬分組的常數。manifest 的解讀與「哪一張在哪一頁」在 SkinLoader；烘包在 tools/bake_skin.gd。
##
## 檔案（.tpk，所有整數 little-endian）：
##   檔頭  "TPK2" | u32 版本(1) | u32 頁數 | u32 索引位元組數
##   索引  每頁：u16 名稱長度、名稱（UTF-8，"page/<n>"）、u8 格式（Fmt）、u8 0、u32 寬、u32 高、u64 資料位移（從檔頭起）、u32 資料長度
##   資料  依索引順序緊接；RGBA8 是原始像素，ASTC 是 4×4 區塊（頁的寬高都是 4 的倍數）

const MAGIC := "TPK2"
const VERSION := 1
## 索引裡一頁最少幾 bytes（名長 2＋格式 1＋保留 1＋寬 4＋高 4＋offset 8＋長度 4，名稱另計）
const ENTRY_MIN := 24
const MANIFEST := "manifest.json"
## 圖集頁寬（最後一頁只留到用到的高度）
const PAGE := 2048

enum Fmt { RGBA8 = 0, ASTC_4x4 = 1 }
## manifest 的 "format" → Fmt
const FMT_NAMES := {"rgba8": Fmt.RGBA8, "astc4": Fmt.ASTC_4x4}

## 咚醬演奏動作的分組（烘包與執行期共用）：核心一律載、譜面有 Go-Go 才載 gogo、有打得破的氣球才載 balloon
const CHARA_DIR := "Image/99.Common/Chara/"
const CHARA_GROUPS := {
	"core": ["normal", "10combo", "10combomax", "clearin", "clear", "soulin", "combocut", "miss_loop"],
	"gogo": ["gogo", "gogostart"],
	"balloon": ["balloon_breaking", "balloon_broke", "balloon_miss"],
	# 選曲畫面（select_chara_state.gd）：只放 songselect_loop；決定動作 10combomax 借 core 組的頁（SkinLoader.pack_motion 只取用得到的頁）。
	# 成本＝10combomax 佔的頁數（2026-12-06 測試用的皮膚：4 頁，rgba8 每頁 16.78MB、astc4 每頁 4.19MB），前提是 core 包用動作目錄排版烘的
	# （tools/skin_bake.gd 的 pack() keys；舊排法 10combomax 散在 core 21 頁中的 16 頁，選曲等於載整包 core）；
	# 同一個動作目錄不可出現在兩組（SkinLoader._dir_pack 一對一）
	"select": ["songselect_loop"],
	# 成績畫面：演奏中不載，ResultCast 依結果只取其中兩三個動作
	"result": ["result_loop", "result_clear_loop", "result_failed_in", "result_failed_loop"],
}
## 讀取卡與成績畫面各自一組（皮膚相對 Image/03.SongLoading/、Image/05.Result/；組名也是 manifest 的 group）。
## 讀取卡退場後放掉（PlayMain._drop_card）；成績畫面離開時跟著場景重載放掉（SkinLoader 每局新建）
const GROUP_SONGLOADING := "songloading"
const GROUP_RESULT := "result"
const DIR_SONGLOADING := "Image/03.SongLoading/"
const DIR_RESULT := "Image/05.Result/"
## 選曲畫面一組（Image/02.SongSelect/ 全部，包檔 songselect.tpk）：不落進 enso/core（演奏中常駐）。
## 選曲畫面不 load_group（整組握住＝14 個顏色的大圖全在記憶體），照舊 texture() 要用才載、release() 放
const GROUP_SONGSELECT := "songselect"
const DIR_SONGSELECT := "Image/02.SongSelect/"
## 讀取卡資料夾裡不用的那張（多一段提示文字；LoadCard 用 Background_Light.png）：不進任何組
const SONGLOADING_UNUSED := "Image/03.SongLoading/Background_Light..png"
## 隔幀：預設每 3 張留 1（留第 0、3、6…張）。balloon_breaking 不隔：FxBalloonChara 的 BREAK_FRAMES／BREAK_REST 是原始幀號（22、38）
const CHARA_EVERY_DEFAULT := 3
const CHARA_EVERY := {"balloon_breaking": 1}


static func chara_every(motion: String) -> int:
	return int(CHARA_EVERY.get(motion, CHARA_EVERY_DEFAULT))


## 咚醬一組的名稱，例 "chara/01.DonChan/core"
static func chara_group(chara: String, name: String) -> String:
	return "chara/%s/%s" % [chara, name]


## 咚醬一組的動作目錄（皮膚相對）；不是咚醬組回空
static func group_dirs(group: String) -> PackedStringArray:
	var out := PackedStringArray()
	var parts := group.split("/")
	if parts.size() != 3 or parts[0] != "chara" or not CHARA_GROUPS.has(parts[2]):
		return out
	for m: String in CHARA_GROUPS[parts[2]]:
		out.append(CHARA_DIR + parts[1] + "/" + m)
	return out


## 這台機器的 GPU 收不收得了這種格式（桌面 headless 沒有 ASTC；llvmpipe 與手機有）
static func supported(fmt: int) -> bool:
	match fmt:
		Fmt.RGBA8:
			return true
		Fmt.ASTC_4x4:
			return RenderingServer.has_os_feature("astc")
	return false


## 一頁的資料應有的位元組數
static func data_bytes(fmt: int, w: int, h: int) -> int:
	if fmt == Fmt.ASTC_4x4:
		return ceili(w / 4.0) * ceili(h / 4.0) * 16
	return w * h * 4


## 寫包。pages 每項：{"name", "fmt", "w", "h", "data": PackedByteArray}
static func write(path: String, pages: Array) -> Error:
	var index := StreamPeerBuffer.new()
	index.big_endian = false
	var index_size := 0
	for p: Dictionary in pages:
		index_size += 2 + (p["name"] as String).to_utf8_buffer().size() + 2 + 4 * 2 + 8 + 4
	var offset := 16 + index_size
	for p: Dictionary in pages:
		var nb: PackedByteArray = (p["name"] as String).to_utf8_buffer()
		index.put_u16(nb.size())
		index.put_data(nb)
		index.put_u8(int(p["fmt"]))
		index.put_u8(0)
		index.put_u32(int(p["w"]))
		index.put_u32(int(p["h"]))
		index.put_u64(offset)
		index.put_u32((p["data"] as PackedByteArray).size())
		offset += (p["data"] as PackedByteArray).size()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.big_endian = false
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(VERSION)
	f.store_32(pages.size())
	f.store_32(index_size)
	f.store_buffer(index.data_array)
	for p: Dictionary in pages:
		f.store_buffer(p["data"])
	f.close()
	return OK


## 讀索引：回每頁 {"name", "fmt", "w", "h", "offset", "size"}（依包內順序）；打不開、不是 TPK2、版本不對回 []
static func read_index(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	f.big_endian = false
	if f.get_length() < 16 or f.get_buffer(4).get_string_from_ascii() != MAGIC or f.get_32() != VERSION:
		return out
	var count := f.get_32()
	var index_bytes := f.get_32()
	# 壞掉的檔頭（頁數或索引長度是亂數）不能拿來配置：每頁至少 ENTRY_MIN bytes、索引不會比檔案長
	if index_bytes > f.get_length() - 16 or count * ENTRY_MIN > index_bytes:
		return out
	var index := StreamPeerBuffer.new()
	index.big_endian = false
	index.data_array = f.get_buffer(index_bytes)
	for i in count:
		var name_len := index.get_u16() if index.get_available_bytes() >= ENTRY_MIN else -1
		if name_len < 0 or index.get_available_bytes() < name_len + ENTRY_MIN - 2:
			out.clear()
			return out
		var e := {}
		e["name"] = (index.get_data(name_len)[1] as PackedByteArray).get_string_from_utf8()
		e["fmt"] = index.get_u8()
		index.get_u8()
		e["w"] = index.get_u32()
		e["h"] = index.get_u32()
		e["offset"] = index.get_u64()
		e["size"] = index.get_u32()
		out.append(e)
	return out


## 讀幾頁 → {頁號: ImageTexture}（同一個檔只開一次）。資料長度不對、寬高或長度為 0、超出檔案、格式不支援的頁略過（呼叫端當壞頁、退回 PNG）
static func load_pages(path: String, index: Array[Dictionary], pages: Array) -> Dictionary:
	var out := {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	for n: int in pages:
		if n < 0 or n >= index.size():
			continue
		var e: Dictionary = index[n]
		var fmt := int(e["fmt"])
		var size := int(e["size"])
		if not supported(fmt) or size <= 0 or int(e["w"]) <= 0 or int(e["h"]) <= 0 or size != data_bytes(fmt, e["w"], e["h"]):
			continue
		# 宣告的長度不能拿去配置：先比檔案長度（壞包、推到一半的包），不符當壞頁
		if int(e["offset"]) < 0 or int(e["offset"]) > f.get_length() - size:  # 不寫 offset + size：offset 接近 2^63 時會溢位成負數放行
			continue
		f.seek(e["offset"])
		var data := f.get_buffer(e["size"])
		if data.size() != int(e["size"]):
			continue  # 檔案被截掉（推到一半）：這頁不用，那幾張讀 PNG
		var img := Image.create_from_data(e["w"], e["h"], false,
				Image.FORMAT_ASTC_4x4 if fmt == Fmt.ASTC_4x4 else Image.FORMAT_RGBA8, data)
		out[n] = ImageTexture.create_from_image(img)
	return out
