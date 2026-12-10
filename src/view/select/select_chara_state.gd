class_name SelectCharaState
extends RefCounted
# 選曲咚醬的動作狀態（純邏輯）：平時走 songselect_loop，進箱／點曲名開難度面板時播一次 10combomax，播完 loop 從那一刻重新起算（沒有 10combomax 時 loop 不受 decide 影響）。
# 決定開打：start() 之後 10combo 第 0 格走到第 START_LAST 格、停在那一格（不回 loop）；沒有 10combo 時照 start 之前的樣子走。
# 常數出處：整圈 songSelectLoopTime 1000ms、決定動作 songSelectDecideTime 1000ms（Config.json 的 songSelectLoopTime／songSelectDecideTime，缺鍵用 1000）。

const LOOP := "songselect_loop"
const DECIDE := "10combomax"
const START := "10combo"
## 開打動作停住的那一格
const START_LAST := 66
const DEFAULT_MS := 1000.0

var _loop_s := 1.0
var _decide_s := 1.0
var _decided := false
var _decide_at := 0.0
var _started := false
var _start_at := 0.0
var _start_s := 1.0


func setup(conf: Dictionary) -> void:
	_loop_s = _secs(conf.get("songSelectLoopTime", DEFAULT_MS))
	_decide_s = _secs(conf.get("songSelectDecideTime", DEFAULT_MS))


func decide(now: float) -> void:
	_decided = true
	_decide_at = now


## 開打：從 now 起 dur 秒內 10combo 第 0 格走到第 START_LAST 格，之後一直停在 START_LAST（不回 loop）。沒有 10combo（count 0）→ 照 decide 之前的樣子走
func start(now: float, dur: float) -> void:
	_started = true
	_start_at = now
	_start_s = dur


func pose(now: float, counts: Dictionary) -> Dictionary:
	var start_n: int = counts.get(START, 0)
	if _started and start_n > 0:
		var last := mini(START_LAST, start_n - 1)
		var u := clampf((now - _start_at) / _start_s, 0.0, 1.0) if _start_s > 0.0 else 1.0
		return {"motion": START, "frame": clampi(floori(u * last + 1e-6), 0, last)}   # 1e-6：10.3333−10.0 會差一點點到不了最後一格
	var loop_n: int = counts.get(LOOP, 0)
	var dec_n: int = counts.get(DECIDE, 0)
	var origin := 0.0
	if _decided:
		var t := now - _decide_at
		if dec_n > 0:   # 沒有決定動作（缺素材、手機 core 包不可用）：loop 照走，相位不因 decide() 跳
			if t < _decide_s:
				return {"motion": DECIDE, "frame": _frame(t, _decide_s, dec_n)}
			origin = _decide_at + _decide_s
	if loop_n <= 0:
		return {"motion": "", "frame": 0}
	return {"motion": LOOP, "frame": _frame(fposmod(now - origin, _loop_s), _loop_s, loop_n)}


static func _frame(t: float, dur: float, count: int) -> int:
	return clampi(int(t / dur * count), 0, count - 1)


static func _secs(ms: Variant) -> float:
	var v := float(ms) if (ms is int or ms is float) else DEFAULT_MS
	return (v if v > 0.0 else DEFAULT_MS) / 1000.0
