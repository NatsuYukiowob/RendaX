class_name ResultFixtures
extends RefCounted
## 公開的成績夾具（test/fixtures/demo/）：示範曲 Ice Cream Truck 的三局人打紀錄（fail／fc／clear）與一局自動演奏（auto）。
## 夾具是 repo 的一部分：檔缺、kind 打錯、欄位名不對 → push_error 並回 null／空（GUT 會把沒被 assert_push_error 接住的
## push_error 記成失敗），不會 pending、也不會悄悄用預設值過關。

const DIR := "res://test/fixtures/demo/"
const CHART := DIR + "ice_cream_truck.tja"
const KINDS: Array[String] = ["fail", "fc", "clear", "auto"]
const REPLAY_KINDS: Array[String] = ["fail", "fc", "clear"]


## <kind>.result.json 轉成 ResultData；balloon_col 固定成參數值（錄檔是 -1＝畫面隨機欄，測試要確定）
static func data(kind: String, balloon_col: int = 0) -> ResultData:
	var d := raw(kind)
	if d.is_empty():
		return null
	d["balloon_col"] = balloon_col
	return ResultData.from_dict(d)


## 檔案原樣的字典（不動 balloon_col）。kind 不認得、檔不在或不是 JSON 物件 → push_error 並回空字典
static func raw(kind: String) -> Dictionary:
	if not KINDS.has(kind):
		push_error("ResultFixtures：不認得的成績夾具 %s（可用：%s）" % [kind, ", ".join(KINDS)])
		return {}
	return load_result_file(DIR + kind + ".result.json")


## 讀一份成績檔，鍵集必須剛好等於 ResultData.to_dict() 的鍵集：from_dict() 缺鍵會悄悄退回預設值，
## 夾具少一個欄位就不會被發現。多或少 → push_error（訊息列出是哪些鍵）並回空字典
static func load_result_file(p: String) -> Dictionary:
	var j: Variant = _read_object(p)  # 讀不到或不是物件：_read_object 已 push_error 並回 null，這裡不再多報
	if j == null:
		return {}
	var d: Dictionary = j  # 內容剛好是 {} 也不跳過，下面的鍵集檢查會擋
	var want := ResultData.new().to_dict().keys()
	var missing: Array = want.filter(func(k: Variant) -> bool: return not d.has(k))
	var extra: Array = d.keys().filter(func(k: Variant) -> bool: return not want.has(k))
	if not missing.is_empty() or not extra.is_empty():
		push_error("ResultFixtures：成績檔鍵集不對 %s（缺：%s；多：%s）" % [p, missing, extra])
		return {}
	return d


## 讀一個 JSON 物件檔。檔不在或不是 JSON 物件 → push_error 並回空字典（raw() 的實作；獨立出來讓測試能餵不存在／壞掉的檔）
static func load_json(p: String) -> Dictionary:
	var d: Variant = _read_object(p)
	return {} if d == null else d


## 讀一個 JSON 物件檔：成功回字典（可以是空的 {}）；檔不在或不是 JSON 物件 → push_error 一條並回 null
static func _read_object(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		push_error("ResultFixtures：夾具檔不在 %s" % p)
		return null
	var json := JSON.new()  # 不用 JSON.parse_string：壞檔時它自己會印引擎錯誤，訊息就分不出是哪個夾具
	if json.parse(FileAccess.get_file_as_string(p)) != OK or not json.data is Dictionary:
		push_error("ResultFixtures：夾具檔讀不懂（不是 JSON 物件）%s" % p)
		return null
	return json.data


## 合成輸入，不是遊玩紀錄：以 kind 那份真實成績為底，只覆寫 over 的欄位。
## over 的鍵必須是 ResultData.to_dict() 有的欄位，不是 → push_error 並回 null。
## 呼叫端要自己保持內部一致（例如不要 result="fail" 卻 crown="perfect"）；這裡不替它檢查。
static func synth(kind: String, over: Dictionary, balloon_col: int = 0) -> ResultData:
	var d := data(kind, balloon_col)
	if d == null:
		return null
	var fields := d.to_dict()
	for k: String in over:
		if not fields.has(k):
			push_error("ResultFixtures.synth：ResultData 沒有欄位 %s" % k)
			return null
	fields.merge(over, true)
	return ResultData.from_dict(fields)


## 人打的三局的重播檔（fail／fc／clear；auto 沒有）。kind 不對 → push_error 並回 ""
static func replay_path(kind: String) -> String:
	if not REPLAY_KINDS.has(kind):
		push_error("ResultFixtures：沒有 %s 的重播檔（可用：%s）" % [kind, ", ".join(REPLAY_KINDS)])
		return ""
	return DIR + kind + ".replay.json"
