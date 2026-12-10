class_name PlayEvents
extends RefCounted
## 演出事件：每幀比對 Judge 的狀態與上一幀的快照，把變化變成事件；輸入另外由 input() 轉。
## 事件一律 {"type": StringName, "t": float（偵測到的那一幀的譜面秒）, ...}：
##   &"hit" {res, big, kind, note}       音符結果變成 良／可
##   &"bad" {passed, note}               結果變成 不可（passed＝放過去沒打）
##   &"roll_hit" {kind, count, note}     黃條打數 +1（一下一筆）。kind＝這次 poll 之前（上次 poll 之後）最後一筆
##                                       input 的咚／咔（Judge 沒記打的是哪一種）；這段期間沒有 input 才是 DON
##   &"balloon_hit" {count, need, note}  氣球打數 +1（打破的那一下也發，接著發 balloon_pop）
##   &"balloon_pop" {note}／&"balloon_miss" {note}
##   &"input" {side, outer}              由 input() 產生，不經 poll()；t 是這一下輸入自己的譜面秒（不是幀時間）
##   &"combo" {n}                        連段到 10 的倍數（n＝那個倍數）
##   &"combo_cut" {n}                    斷連：連段 >0 時變小（n＝斷掉前的連段；咚醬的 miss_loop／combocut）
##   &"gogo" {on}                        Go-Go 區間邊界
##   &"gauge" {clear, full}              達標或滿任一個改變（掉下來也發），帶兩個目前值
##
## 第一次 poll()（含 reset() 之後）只建快照不發事件：否則 setup／seek 會把過去的判定全噴出來。
##
## Judge.hit() 只回 Judge.Hit、不說是哪顆音符，而這裡不動 Judge → 一般音符每幀只對
## [now−0.5, now+0.1] 的索引範圍比對 result_of()。**不可以拿畫面的可見集合來比對**：不可（MISS）是
## 音符時間 +108ms 才登記的，那時音符常常已經離開畫面。黃條與氣球的頭可能早就在 0.5 秒之前，
## 另外用索引表追（見 _poll_rolls）。

var _primed: bool = false
var _res_seen := {}  # Note → Judge.Res（用物件當 key：索引會因分岐換線失效）
var _roll_seen := {}  # 黃條／氣球 Note → 打數
var _popped := {}  # 已發 balloon_pop 的氣球 Note
var _missed := {}  # 已發 balloon_miss 的氣球 Note
var _combo: int = 0
var _gogo: bool = false
var _clear: bool = false
var _full: bool = false
## 上次 poll 之後最後一筆 input 的種類（Judge.DON／KA）；-1 ＝ 這段期間沒有 input
var _last_kind: int = -1

var _rolls := PackedInt32Array()  # playlist.notes 裡黃條與氣球的索引
var _rolls_pl: Playlist = null
var _rolls_rev: int = -1


func poll(judge: Judge, now: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if judge == null:
		return out
	_poll_notes(judge, now, out)
	_poll_rolls(judge, now, out)
	_poll_state(judge, now, out)
	if not _primed:
		_primed = true
		out.clear()  # 快照已經更新完，這一次的變化都是「過去的」
	_last_kind = -1  # 這次的 input 已經用掉，下一次 poll 只看之後的（reset 後第一次 poll 也在這裡清）
	return out


## side：0 左 1 右；outer：true ＝邊（咔）；t：這一下的譜面秒
func input(side: int, outer: bool, t: float) -> Dictionary:
	_last_kind = Judge.KA if outer else Judge.DON
	return {"type": &"input", "side": side, "outer": outer, "t": t}


func reset() -> void:
	_primed = false
	_res_seen.clear()
	_roll_seen.clear()
	_popped.clear()
	_missed.clear()
	_combo = 0
	_gogo = false
	_clear = false
	_full = false


func _poll_notes(judge: Judge, now: float, out: Array[Dictionary]) -> void:
	var pl := judge.playlist
	# 一般音符：時間單調 → 只看 now 附近。不可是音符時間 +108ms 才登記的，所以往回要留夠。
	var lo := pl.index_at(now - 0.5)
	var hi := mini(pl.index_at(now + 0.1) + 1, pl.notes.size())
	# 放過去的不可是 Judge.update() 在「超過不可窗」時才登記的；打了但不可的一定在窗內。
	# 已知限制：窗的最後一幀內打出不可、下一幀才偵測到時會誤判成 passed（≤ 一幀寬的邊界）
	var w_bad := Rules.windows(judge.course.name)[2] * judge.speed
	for i in range(lo, hi):
		var n := pl.notes[i]
		if n.type >= 5:
			continue
		var res := judge.result_of(n)
		if res == _res_seen.get(n, Judge.Res.NONE):
			continue
		_res_seen[n] = res
		match res:
			Judge.Res.GOOD, Judge.Res.OK:
				out.append({
					"type": &"hit", "t": now, "res": res, "big": n.type == 3 or n.type == 4,
					"kind": Judge.DON if n.type == 1 or n.type == 3 else Judge.KA, "note": n,
				})
			Judge.Res.BAD:
				out.append({"type": &"bad", "t": now, "passed": now - n.time > w_bad, "note": n})


## 黃條與氣球：Judge 只在 [time, end_time] 內計打數 → 掃「還沒結束超過 0.5 秒」的那些
func _poll_rolls(judge: Judge, now: float, out: Array[Dictionary]) -> void:
	var pl := judge.playlist
	if pl != _rolls_pl or pl.revision != _rolls_rev:
		_rolls = PackedInt32Array()
		for i in pl.notes.size():
			if pl.notes[i].type >= 5:
				_rolls.append(i)
		_rolls_pl = pl
		_rolls_rev = pl.revision
	for i in _rolls:
		var n := pl.notes[i]
		if n.time > now + 0.1:
			break  # 依時間排序
		if n.end_time < now - 0.5:
			continue
		var hits := judge.roll_hits_of(n)
		var seen: int = _roll_seen.get(n, 0)
		_roll_seen[n] = hits
		var balloon := n.type == 7 or n.type == 9
		# 打的是咚還是咔 Judge 沒記 → 用上次 poll 之後最後一筆 input（同一幀打兩下會是同一種）
		var kind := _last_kind if _last_kind >= 0 else Judge.DON
		for c in range(seen + 1, hits + 1):
			if balloon:
				out.append({"type": &"balloon_hit", "t": now, "count": c, "need": Rules.balloon_need(n), "note": n})
			else:
				out.append({"type": &"roll_hit", "t": now, "kind": kind, "count": c, "note": n})
		if not balloon:
			continue
		if judge.popped_at(n) >= 0.0:
			if not _popped.has(n):
				_popped[n] = true
				out.append({"type": &"balloon_pop", "t": now, "note": n})
		elif now > n.end_time and not _missed.has(n):
			_missed[n] = true
			out.append({"type": &"balloon_miss", "t": now, "note": n})


## 已知限制（接受不修）：連段門檻（10 的倍數、橫幅 50／100）只看這一幀 poll 到的 summary().combo。
## 連段照登記順序累加後，同一幀內可能「命中 → 前一顆的不可窗到期 → 斷連」（49→50→0），這一幀 poll 到的是 0 → 那次門檻事件會漏。
## 要命中與前一顆的窗到期落在同一幀（60fps 下相差 <16.7ms）才發生；改前（照音符順序）同樣出不來，不是退步
func _poll_state(judge: Judge, now: float, out: Array[Dictionary]) -> void:
	var s := judge.summary()
	# 一幀跨過好幾個 10 的倍數（同一幀打掉兩顆 9→11）也每個都發；歸零（0 也是 10 的倍數）不發
	if s.combo > _combo:
		var k := (floori(_combo / 10.0) + 1) * 10
		while k <= s.combo:
			out.append({"type": &"combo", "t": now, "n": k})
			k += 10
	elif s.combo < _combo:
		# 同一幀斷了又接上（5→0→2）也算；斷了又接回同樣多以上（5→0→7）看不到（同上面的已知限制）
		out.append({"type": &"combo_cut", "t": now, "n": _combo})
	_combo = s.combo
	var gogo := FxClock.make(judge, now, 1.0).gogo
	if gogo != _gogo:
		_gogo = gogo
		out.append({"type": &"gogo", "t": now, "on": gogo})
	var full := s.gauge >= 100.0
	if s.cleared != _clear or full != _full:
		_clear = s.cleared
		_full = full
		out.append({"type": &"gauge", "t": now, "clear": _clear, "full": _full})
