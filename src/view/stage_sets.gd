class_name StageSets
extends RefCounted
## 這一局用皮膚的哪一組背景／舞者／觀眾／footer。純邏輯，只讀皮膚的目錄與設定檔。
##
## 規則：
## - 每組目錄 `<類別目錄>/<n>/` 的設定檔（舞者是 `MainConfig.json`，其他是 `Config.json`）有 `songGenreID`。
##   曲子的曲種符合某幾組的 `songGenreID` 就從那幾組隨機挑，否則從 `"default"` 的組隨機挑。沒有設定檔或沒寫的當 `"default"`。
##   測試用的皮膚全部是 `"default"` → 每局隨機。曲種的來源已決定不做（2026-11-14：曲種牌拿掉）→ 呼叫端目前一律給 ""（不篩）。
## - 每次進入演奏抽一次（EnsoView.setup()）；seek／A-B／變速走 reset()，不重抽；重打同一首也重抽（2026-11-14）。
## - 注入（重播腳本的 `sets`、測試）優先：resolve() 照給的值，沒給的類別、或給了但皮膚沒有那一組 → 0（固定，比對才可重現）。

const IMG := SkinLoader.IMG
## 類別 → 皮膚相對目錄（底下是 <n>/）
const DIRS := {
	"upper": IMG + "Background/Upper",
	"lower": IMG + "Background/Lower/Normal",
	"lower_clear": IMG + "Background/Lower/Clear",
	"dancer": IMG + "Dancer",
	"mob": IMG + "Mob",
	"footer": IMG + "Footer",
}
const DEFAULT_GENRE := "default"


## 這一局的組：{類別: n}。皮膚沒有某類的組就是 0（元件自己處理缺圖）。genre＝曲子的曲種（"" ＝沒有、不篩）
static func roll(skin_root: String, genre := "", rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var out := {}
	for kind: String in DIRS:
		out[kind] = pick(scan(skin_root, kind), genre, rng)
	return out


## 注入的組 → 完整的 {類別: n}：每一類取 sets 裡的值；沒給、或皮膚沒有那一組 → 0
static func resolve(skin_root: String, sets: Dictionary) -> Dictionary:
	var out := {}
	for kind: String in DIRS:
		var n := int(sets.get(kind, 0))
		out[kind] = n if scan(skin_root, kind).has(n) else 0
	return out


## 候選 {n: songGenreID} 裡挑一組：曲種相符的優先，否則 "default"；都沒有回 0
static func pick(candidates: Dictionary, genre: String, rng: RandomNumberGenerator) -> int:
	var pool: Array[int] = []
	if not genre.is_empty():
		pool = _with_genre(candidates, genre)
	if pool.is_empty():
		pool = _with_genre(candidates, DEFAULT_GENRE)
	if pool.is_empty():
		return 0
	return pool[rng.randi_range(0, pool.size() - 1)]


## 皮膚裡這一類有哪些組：{n: songGenreID}（目錄名是整數的才算）
static func scan(skin_root: String, kind: String) -> Dictionary:
	var out := {}
	var base := skin_root.path_join(DIRS[kind])
	if not DirAccess.dir_exists_absolute(base):
		return out
	var file := "MainConfig.json" if kind == "dancer" else "Config.json"
	for d in DirAccess.get_directories_at(base):
		if d.is_valid_int():
			out[int(d)] = str(_json(base.path_join(d).path_join(file)).get("songGenreID", DEFAULT_GENRE))
	return out


static func _with_genre(candidates: Dictionary, genre: String) -> Array[int]:
	var out: Array[int] = []
	for n: int in candidates:
		if candidates[n] == genre:
			out.append(n)
	out.sort()
	return out


## 皮膚的設定檔（UTF-8 BOM）；沒有或格式不對回 {}。SkinLoader.config() 只讀 Config.json，舞者的是 MainConfig.json
static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path).trim_prefix("﻿"))
	return data if data is Dictionary else {}
