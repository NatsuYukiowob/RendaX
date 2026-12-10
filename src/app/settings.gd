class_name Settings
extends RefCounted
## 使用者設定，存 user://settings.json。
## 檔案缺、壞、不是物件一律當成空設定：get_value 回呼叫端給的 fallback，不崩潰。
## 鍵：
##   "drum_mode"：觸控鼓面模式 "outline"｜"translucent"｜"opaque"（PlayHud.DRUM_MODE_KEYS）
##   "chara"：咚醬的角色 "katsu"｜"don"（CHARAS，預設 katsu）
##   "scoreboard"：判定數面板顯示與否 bool（預設 true；FxScoreboard 在 setup 讀；只有 bool false 隱藏）
##   "audio_offset_ms"：延遲校正，數字，預設 0，範圍 ±200.00 ms、兩位小數（PlaySession.start 套到 clock.user_offset）
## chara、scoreboard、audio_offset_ms 的讀者經過下面的 clean_*／offset_cms／cleaned 清洗（髒值各自退回預設）；
## drum_mode 的讀者 PlaySession 走 PlayHud.drum_mode_from_key()（不認得的值同樣落到 outline）。

const DEFAULT_PATH := "user://settings.json"
const KEY_DRUM_MODE := "drum_mode"
const KEY_CHARA := "chara"
const KEY_SCOREBOARD := "scoreboard"
const KEY_AUDIO_OFFSET := "audio_offset_ms"
const CHARAS: Array[String] = ["katsu", "don"]
## 延遲校正的上下限，單位 0.01ms（±200.00ms）
const OFFSET_LIMIT_CMS := 20000

## 測試改指暫存檔用；正式執行不動它
static var path: String = DEFAULT_PATH

var values: Dictionary = {}
var _path: String = DEFAULT_PATH
var writes := 0   # 測試用：寫過幾次檔


static func load_default() -> Settings:
	var s := Settings.new()
	s._path = path
	var disk: Variant = _read(path)
	if disk != null:
		s.values = disk
	return s


## 檔案內容（物件）；缺、壞、不是物件 → null。不用 JSON.parse_string：壞檔時它會印 ERROR，這裡壞檔是預期內的情況
static func _read(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) == OK and json.data is Dictionary:
		return json.data
	return null


static func clean_drum_mode(v: Variant) -> String:
	return v if v is String and PlayHud.DRUM_MODE_KEYS.has(v) else "outline"


static func clean_chara(v: Variant) -> String:
	return v if v is String and CHARAS.has(v) else "katsu"


## 只有 bool false 是「隱藏」，其餘（含髒值）一律顯示
static func clean_scoreboard(v: Variant) -> bool:
	return not (v is bool and v == false)


## 延遲校正（0.01ms 為單位的整數）：int／float 且有限 → 四捨五入並夾在 ±OFFSET_LIMIT_CMS；其他型別（含 bool）→ 0
static func offset_cms(v: Variant) -> int:
	if v is bool or not (v is int or v is float):
		return 0
	var f := float(v)
	if not is_finite(f):
		return 0
	return clampi(roundi(clampf(f, -1e6, 1e6) * 100.0), -OFFSET_LIMIT_CMS, OFFSET_LIMIT_CMS)


## 四個設定鍵清洗後的值（只有這四個鍵）
static func cleaned(values: Dictionary) -> Dictionary:
	return {
		KEY_DRUM_MODE: clean_drum_mode(values.get(KEY_DRUM_MODE)),
		KEY_CHARA: clean_chara(values.get(KEY_CHARA)),
		KEY_SCOREBOARD: clean_scoreboard(values.get(KEY_SCOREBOARD)),
		KEY_AUDIO_OFFSET: offset_cms(values.get(KEY_AUDIO_OFFSET)) / 100.0,
	}


## 開曲 log 用的一行
static func summary(values: Dictionary) -> String:
	var c := cleaned(values)
	return "drum_mode=%s chara=%s scoreboard=%s offset_ms=%.2f" % [c[KEY_DRUM_MODE], c[KEY_CHARA], c[KEY_SCOREBOARD], c[KEY_AUDIO_OFFSET]]


func get_value(key: String, fallback: Variant) -> Variant:
	return values.get(key, fallback)


## 改一個值並立刻寫回：先重讀檔案、只併這一個鍵再整檔寫（同一個實例握整個執行期時，外面改過的別的鍵不會被舊快照蓋掉）；
## 檔案缺或讀不懂就照這個實例的快照寫
func set_value(key: String, value: Variant) -> bool:
	return set_values({key: value})


## 一次改好幾個鍵、只寫一次檔（規則同 set_value）。寫進磁碟 → true；寫不進去（留一則警告）→ false
func set_values(kv: Dictionary) -> bool:
	var disk: Variant = _read(_path)
	if disk != null:
		values = disk
	values.merge(kv, true)
	writes += 1
	# 先寫 .tmp 再改名蓋過去：寫到一半斷掉時舊檔還是完整的（不原地截斷重寫）
	var tmp := _path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("設定檔寫不進去：%s（%s）" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(values, "\t"))
	f.close()
	var err := DirAccess.rename_absolute(tmp, _path)
	if err != OK:
		push_warning("設定檔寫不進去：%s（%s）" % [_path, error_string(err)])
		DirAccess.remove_absolute(tmp)
		return false
	return true
