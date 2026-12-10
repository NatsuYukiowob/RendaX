class_name RunRecord
extends RefCounted
## 一局的每一下輸入，以及把這一局轉成 Replay 讀得回去的檔案格式。
## presses 是原始輸入（含空打、打錯顏色）；轉出的字典同時帶 notes／rolls（每顆音符的結果，格式相容與驗證用）與 presses。
## Replay 看到非空的 presses 就照原始輸入重播，所以打中即不可這類 notes／rolls 推不回來的輸入也能重現。

## 每項 {"t": 譜面秒, "kind": Judge.DON／KA, "side": 0 左 1 右}
var presses: Array[Dictionary] = []
## 算進黃條／氣球的每一下的譜面秒：要不要算由 Judge 決定（氣球只吃咚、打滿不再算），所以由呼叫端在 Judge 回報後登記
var _roll_ts := PackedFloat64Array()


func add(t: float, kind: int, side: int) -> void:
	presses.append({"t": t, "kind": kind, "side": side})


## 剛才那一下被 Judge 算進某條黃條／氣球
func add_roll_hit(t: float) -> void:
	_roll_ts.append(t)


func clear() -> void:
	presses.clear()
	_roll_ts.clear()


## 輸入的 t 往回跳的次數與最大回跳（秒）。t 是收到那一下時的時鐘讀數，時鐘重新對上音訊時會往回拉；
## Judge 照到達順序看輸入，重播卻照 t 排序餵回去，有回跳的局重播結果可能和原局不同。相等不算回跳
func time_regressions() -> Dictionary:
	var count := 0
	var worst := 0.0
	for i in range(1, presses.size()):
		var back: float = float(presses[i - 1]["t"]) - float(presses[i]["t"])
		if back > 0.0:
			count += 1
			worst = maxf(worst, back)
	return {"count": count, "max_back": worst}


## meta：chart、course、audio_offset_ms，以及可選的 sets。notes／rolls 的索引是 judge.playlist 目前路線的音符索引。
## 不可（BAD）在 notes 裡一律是 miss：notes 沒有「不可」這個結果（重播看的是 presses）。
func to_replay_dict(judge: Judge, meta: Dictionary) -> Dictionary:
	var notes_out: Array = []
	var rolls_out: Array = []
	var notes := judge.playlist.notes
	var roll_hits := _assign_roll_hits(notes)
	for i in notes.size():
		var n := notes[i]
		if n.type >= 1 and n.type <= 4:
			var r := judge.result_of(n)
			if r == Judge.Res.GOOD or r == Judge.Res.OK:
				notes_out.append({"i": i, "res": "good" if r == Judge.Res.GOOD else "ok", "dt": judge.hit_time_of(n) - n.time})
			else:
				notes_out.append({"i": i, "res": "miss", "dt": 0.0})
		elif n.type >= 5:
			var hits: Array = roll_hits.get(i, [])
			rolls_out.append({"i": i, "hits": hits})
	return {
		"chart": meta["chart"],
		"course": meta["course"],
		"audio_offset_ms": meta["audio_offset_ms"],
		"video_offset": 0.0,
		"judge_lag": 0.0,
		"note_count": notes.size(),
		"notes": notes_out,
		"rolls": rolls_out,
		"sets": meta.get("sets", {}),
		"presses": presses.duplicate(true),
	}


## 一下只歸給一條：跟 Judge 一樣往回掃，取開始時間不晚於 t、結束時間不早於 t 的最後一條
## （兩條相接時給後面那條）。回 {音符索引: [t]}
func _assign_roll_hits(notes: Array[TjaChart.Note]) -> Dictionary:
	var out := {}
	for t in _roll_ts:
		var i := notes.size() - 1
		while i >= 0:
			var n := notes[i]
			if n.type >= 5 and n.time <= t + 1e-9 and n.end_time >= t:
				var list: Array = out.get(i, [])
				list.append(t)
				out[i] = list
				break
			i -= 1
	return out
