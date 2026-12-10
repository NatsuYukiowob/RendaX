class_name CharaState
extends RefCounted
## 咚醬（左上的一般姿勢）這一刻演哪個動作、演到哪（純邏輯，不碰素材，FxChara 用）。
## 全部用拍（clock.beat），練習變速時跟著變慢。
##
## 形狀：
## - 一次性動作（shot）：{"motion": 名稱, "beat": 起點拍}，只在 FxChara.on_event() 記、reset() 清（seek 後不補播）。
##   斷連多兩欄：{"motion": "combocut", "beat": combocut 起點, "pre": "miss_loop", "pre_beat": 不可那一刻}——起點之前演 miss_loop。
## - 循環：由現況推（Go-Go 中 → gogo；達標（含滿魂）→ clear；否則 normal）。**每次進入都從第 0 張起**：
##   原點 ＝ max(loop_from（循環種類換掉的那一刻：Go-Go 開始／結束、達標、掉出達標）, 上一個一次性動作播完那一刻)。
##   seek 之後不知道 loop_from → 呼叫端給後備值（gogo：這段 Go-Go 開始的拍；其他：0＝第一條小節線）。
## - pick() 回 {"motion": 名稱, "progress": 0..1（這一輪播到哪）}；呼叫端用 progress × 張數 取原始幀號。
##
## 轉移表：
## | 觸發 | 動作 | 條件 |
## | 連段到 10 的倍數 | 10combo；滿魂中 10combomax | Go-Go 中不播 |
## | Go-Go 開始 | gogostart（起點＝這段 Go-Go 的開始小節線 clock.gogo_start） | 氣球咚醬在畫面上時不播 |
## | 達標 | clearin | |
## | 滿魂 | soulin（Go-Go 中也播） | |
## | 斷連（連段 >0 時不可） | miss_loop 從那一刻起，下一個「再過半拍以上的半拍格」換 combocut | |
## 優先序：後觸發的打斷正在播的（10combo 被 gogostart／clearin 打斷、combocut 被 soulin 打斷）；
## 同一拍觸發的照 PRIORITY（滿魂 > 達標 > Go-Go 開始 > 斷連 > 連段）。播完回循環（見上）。

## 一次性動作各自幾拍（皮膚 Config.json 的 *MotionBeat；預設值取自測試用的皮膚）
const SHOT_BEATS_KEY := {
	"10combo": "combo10MotionBeat", "10combomax": "combo10MaxMotionBeat", "gogostart": "goGoStartMotionBeat",
	"clearin": "clearInMotionBeat", "soulin": "soulInMotionBeat", "combocut": "comboCutMotionBeat",
}
const LOOP_BEATS_KEY := {"normal": "normalMotionBeat", "gogo": "goGoMotionMotionBeat", "clear": "clearMotionBeat", "miss_loop": "missLoopMotionBeat"}
const DEFAULT_BEATS := {
	"normal": 4.0, "gogo": 4.0, "clear": 2.0, "miss_loop": 1.0,
	"10combo": 2.0, "10combomax": 2.0, "gogostart": 2.0, "clearin": 2.0, "soulin": 2.0, "combocut": 2.0,
}
## 同一拍觸發時誰贏（大的贏）
const PRIORITY := {"10combo": 1, "10combomax": 1, "combocut": 2, "gogostart": 3, "clearin": 4, "soulin": 5}


## 皮膚設定檔 → 每個動作幾拍（缺的、≤0 的用預設值）
static func beats_of(conf: Dictionary) -> Dictionary:
	var out := DEFAULT_BEATS.duplicate()
	for m: String in SHOT_BEATS_KEY:
		out[m] = _positive(conf.get(SHOT_BEATS_KEY[m]), out[m])
	for m: String in LOOP_BEATS_KEY:
		out[m] = _positive(conf.get(LOOP_BEATS_KEY[m]), out[m])
	return out


## 循環的種類（現況）
static func loop_motion(gogo: bool, cleared: bool) -> String:
	if gogo:
		return "gogo"
	return "clear" if cleared else "normal"


## 連段到 10 的倍數：Go-Go 中不播（回 {}）；滿魂中 10combomax
static func combo_shot(at_beat: float, gogo: bool, full: bool) -> Dictionary:
	if gogo:
		return {}
	return {"motion": "10combomax" if full else "10combo", "beat": at_beat}


## 斷連：不可那一刻（拍）起 miss_loop，combocut 從「至少再過半拍」的第一個半拍格開始（例：
## 不可在第 148.87／153.88／818.40 個半拍 → combocut 在第 150／155／820 個）
static func cut_shot(at_beat: float) -> Dictionary:
	var start := ceilf(at_beat * 2.0 + 1.0 - 1e-6) / 2.0
	return {"motion": "combocut", "beat": start, "pre": "miss_loop", "pre_beat": at_beat}


## 新的一次性動作要不要取代現在的：起點較晚的贏；同一拍照 PRIORITY
static func replaces(cur: Dictionary, nxt: Dictionary) -> bool:
	if nxt.is_empty():
		return false
	if cur.is_empty():
		return true
	var a := _origin(cur)
	var b := _origin(nxt)
	if absf(a - b) > 1e-6:
		return b > a
	return int(PRIORITY.get(nxt["motion"], 0)) >= int(PRIORITY.get(cur["motion"], 0))


## 一次性動作播完的那一拍（沒有＝-INF）
static func shot_end(shot: Dictionary, beats: Dictionary) -> float:
	if shot.is_empty():
		return -INF
	return float(shot["beat"]) + float(beats.get(shot["motion"], 2.0))


## 這一刻：beat＝現在的拍；loop＝現在的循環種類；loop_from＝循環種類換掉的拍（不知道＝NAN）；fallback＝不知道時的原點
static func pick(beat: float, shot: Dictionary, loop: String, loop_from: float, fallback: float, beats: Dictionary) -> Dictionary:
	if not shot.is_empty():
		var s0 := float(shot["beat"])
		if shot.has("pre") and beat < s0 and beat >= float(shot["pre_beat"]):
			return {"motion": shot["pre"], "progress": _cycle(beat - float(shot["pre_beat"]), beats[shot["pre"]])}
		var dur := float(beats.get(shot["motion"], 2.0))
		if beat >= s0 and beat < s0 + dur:
			return {"motion": shot["motion"], "progress": (beat - s0) / dur}
	var origin := loop_from if not is_nan(loop_from) else fallback
	origin = maxf(origin, shot_end(shot, beats))
	return {"motion": loop, "progress": _cycle(beat - origin, beats[loop])}


## 一次性動作最早從哪一拍開始佔畫面（斷連從不可那一刻起）
static func _origin(shot: Dictionary) -> float:
	return float(shot.get("pre_beat", shot["beat"]))


static func _cycle(since: float, dur: float) -> float:
	return fposmod(maxf(since, 0.0), dur) / dur


static func _positive(v: Variant, dflt: float) -> float:
	if v is float or v is int:
		return float(v) if float(v) > 0.0 else dflt
	return dflt
