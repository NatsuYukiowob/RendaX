class_name ResultData
extends RefCounted
## 一局打完要給成績畫面看的東西。settle() 定成績相關欄位並決定要不要寫進成績檔；
## 曲名、副標、難度、等級、ノルマ由呼叫端（PlayMain）補。

var title: String = ""
var subtitle: String = ""
var course: String = ""
var level: int = 0
var kind: StringName = &"formal"
var result: StringName = &""
var score: int = 0
var good: int = 0
var ok: int = 0
var bad: int = 0
var roll_hits: int = 0
var max_combo: int = 0
var gauge: float = 0.0
var norma: float = 0.0
var crown: String = ""
## 成績段位（Rules.score_rank）
var rank: int = 0
## 「ベストスコア更新」
var best_shown: bool = false
var best_diff: int = 0
## 對話框（魂槽旁的小人）的欄 0–2。-1＝沒指定（畫面自己隨機）；比對時由 fixture 指定
var balloon_col: int = -1
## 這一局的紀錄真的寫進成績檔了（ScoreStore.submit() 的回傳值）。不是畫面欄位，from_dict() 不讀它；只給 log 用
var saved: bool = false


## 鍵＝欄位名；缺的用預設值；數字一律轉 int／float（JSON 的數字都是 float）。給渲染工具的 fixture 用
static func from_dict(d: Dictionary) -> ResultData:
	var r := ResultData.new()
	r.title = str(d.get("title", r.title))
	r.subtitle = str(d.get("subtitle", r.subtitle))
	r.course = str(d.get("course", r.course))
	r.level = int(d.get("level", r.level))
	r.kind = StringName(str(d.get("kind", r.kind)))
	r.result = StringName(str(d.get("result", r.result)))
	r.score = int(d.get("score", r.score))
	r.good = int(d.get("good", r.good))
	r.ok = int(d.get("ok", r.ok))
	r.bad = int(d.get("bad", r.bad))
	r.roll_hits = int(d.get("roll_hits", r.roll_hits))
	r.max_combo = int(d.get("max_combo", r.max_combo))
	r.gauge = float(d.get("gauge", r.gauge))
	r.norma = float(d.get("norma", r.norma))
	r.crown = str(d.get("crown", r.crown))
	r.rank = int(d.get("rank", r.rank))
	r.best_shown = bool(d.get("best_shown", r.best_shown))
	r.best_diff = int(d.get("best_diff", r.best_diff))
	r.balloon_col = int(d.get("balloon_col", r.balloon_col))
	return r


## from_dict() 認得的每個欄位（StringName 輸出成字串）；from_dict(to_dict()) 各欄位相等
func to_dict() -> Dictionary:
	return {
		"title": title, "subtitle": subtitle, "course": course, "level": level,
		"kind": str(kind), "result": str(result), "score": score, "good": good, "ok": ok, "bad": bad,
		"roll_hits": roll_hits, "max_combo": max_combo, "gauge": gauge, "norma": norma, "crown": crown,
		"rank": rank, "best_shown": best_shown, "best_diff": best_diff, "balloon_col": balloon_col,
	}


## practice → null、不動 store。其餘：先拿舊紀錄比（prev_best >= 0 時視同舊紀錄是這個分數，只影響顯示），
## 再寫——只有 formal 而且 key 非空才 store.submit()。kiwami：極スコア（段位用）。
static func settle(store: ScoreStore, key: String, kind: StringName, result: StringName, s: Judge.Summary,
		kiwami: int, date: String, prev_best: int = -1) -> ResultData:
	if kind == &"practice":
		return null
	var d := ResultData.new()
	d.kind = kind
	d.result = result
	d.score = s.score
	d.good = s.good
	d.ok = s.ok
	d.bad = s.bad
	d.roll_hits = s.roll_hits
	d.max_combo = s.max_combo
	d.gauge = s.gauge
	d.crown = s.crown
	d.rank = Rules.score_rank(s.score, kiwami)
	# best_update 的 prev 只看 "score"：自己組，不傳沒有 score 鍵的非空字典
	var prev: Dictionary = {"score": prev_best} if prev_best >= 0 else (store.get_record(key) if not key.is_empty() else {})
	var best := ScoreStore.best_update(prev, s.score)
	d.best_shown = best["shown"]
	d.best_diff = best["diff"]
	if kind == &"formal" and not key.is_empty():
		d.saved = store.submit(key, s, date, kiwami)
	return d
