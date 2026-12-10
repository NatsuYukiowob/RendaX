class_name BalloonShow
extends RefCounted
## 氣球演出的狀態（純邏輯，不碰素材）：現在該演哪一顆氣球、演到哪一段、倒數剩幾下、吹到第幾格。
## 一律由「譜面時間 now ＋ Judge 的打數／打破時間」算出來 → 暫停、seek、變速、時鐘倒退都不用另外記狀態。
## 用的人：FxBalloonPopup（對話框、氣球）與 FxBalloonChara（咚醬）。

enum Phase { NONE, BREAKING, BROKE, MISS }

## Popup/Balloon_Anime 前 7 格是吹大（0 最小、6 最大），第 8 格（index 7）是炸開
const INFLATE_FRAMES := 7


## 現在要演的那顆。好幾顆同時有東西演（前一顆的失敗還沒演完、下一顆已經開始）時取開始得最晚的。
## broke_len／miss_len：打破、失敗兩段演多久（秒，譜面時間）；呼叫的人自己再用實際時間或拍數判斷要不要畫。
## 回傳 {phase, note, age（進入這一段幾秒，譜面時間）, hits（已打）, remaining（還要打幾下）, inflate（吹大格 0..5）}
## 已知限制：每幀掃到 now 為止的音符（O(n)）：桌面 2084 顆的譜在曲尾約 0.4ms（FxBalloonPopup、FxBalloonChara 各掃一次；
## 沒有打得破的氣球的譜兩個元件都不掃，見它們的 _has_balloons）；要省再改成只掃氣球的索引表
static func pick(notes: Array[TjaChart.Note], judge: Judge, now: float, broke_len: float, miss_len: float) -> Dictionary:
	var best := {"phase": Phase.NONE}
	var best_start := -INF
	for n in notes:
		if n.type != 7 and n.type != 9:
			continue
		if n.time > now:
			break  # notes 依時間排序
		var s := _state(n, judge, now, broke_len, miss_len)
		var start := now - float(s.get("age", 0.0))
		if s["phase"] != Phase.NONE and start >= best_start:
			best = s
			best_start = start
	return best


## 吹大到第幾格：已打 × 6 ÷ 需要，無條件捨去（例：4 下的 1→1、2→3、3→4；
## 8 下的 1→0、2→1、3→2、4→3、5→3、6→4、7→5）。打滿那一下是炸開（第 7 格），不經過第 6 格
static func inflate_of(hits: int, need: int) -> int:
	if need <= 0:
		return 0
	return mini(hits * (INFLATE_FRAMES - 1) / need, INFLATE_FRAMES - 1)


## 任一路線有氣球（打數 0 的也打得破：Rules.balloon_need() 當成 1 下）。元件依它決定要不要載氣球的素材
static func has_breakable(judge: Judge) -> bool:
	if judge == null:
		return false
	for path: TjaChart.Path in judge.course.paths.values():
		for n in path.notes:
			if n.type == 7 or n.type == 9:
				return true
	return false


static func _state(n: TjaChart.Note, judge: Judge, now: float, broke_len: float, miss_len: float) -> Dictionary:
	if now < n.time:
		return {"phase": Phase.NONE}
	var hits := judge.roll_hits_of(n)
	var pop := judge.popped_at(n)
	# 打破了就一律是打破後：時鐘大幅回拉（SongClock 的 RESYNC）到 pop 之前也不退回吹氣中（那會畫出打數到不了的格），年齡夾 0
	if pop >= 0.0:
		var age := maxf(now - pop, 0.0)
		if age < broke_len:
			return {"phase": Phase.BROKE, "note": n, "age": age}
		return {"phase": Phase.NONE}
	# 一下都沒打：對話框與咚醬是第一下打中才出現 → 進行中與結束都不演
	if hits <= 0:
		return {"phase": Phase.NONE}
	if now < n.end_time:
		var need := Rules.balloon_need(n)
		return {
			"phase": Phase.BREAKING, "note": n, "age": now - n.time, "hits": hits,
			"remaining": maxi(need - hits, 1), "inflate": inflate_of(hits, need),
		}
	if now - n.end_time < miss_len:
		return {"phase": Phase.MISS, "note": n, "age": now - n.end_time, "hits": hits}
	return {"phase": Phase.NONE}
