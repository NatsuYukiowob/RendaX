extends GutTest

# RunRecord：收一局的每一下輸入，轉成 Replay 讀得回去的檔案格式。
# 核心驗收：錄下來的一局用 Replay.load_file() 讀回去重播，成績摘要跟原局一樣。
# 暫存檔寫在 user://test-run-record/，收尾整個刪掉。

const DIR := "user://test-run-record"
## 公開譜面裡沒有同時有打擊音符、黃條、氣球的，所以在這裡自己寫一份
const TJA := """TITLE:Run Record Sample
BPM:120
WAVE:none.ogg
OFFSET:0

COURSE:Oni
LEVEL:5
BALLOON:4
#START
1212,
2121,
5008,
1122,
7008,
2211,
1212,
2121,
#END
"""
const DENSE_TJA := """TITLE:Dense
BPM:160
WAVE:none.ogg
OFFSET:0

COURSE:Oni
LEVEL:5
#START
1111111111111111,
1111111111111111,
#END
"""
const META := {"chart": "sample.tja", "course": "oni", "audio_offset_ms": 0.0}


func after_each() -> void:
	WavFixture.rm_rf(DIR)


func _session(record: RunRecord) -> PlaySession:
	return _session_of(TJA, record)


func _session_of(tja: String, record: RunRecord) -> PlaySession:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "")
	var s := PlaySession.new()
	add_child_autofree(s)
	s.record = record
	assert_eq(s.start(chart, "oni", "", SkinLoader.new("/nonexistent-skin"), true), OK)
	return s


## 打擊音符每 8 顆一輪：良、良（晚 10ms）、可（晚 60ms）、漏打、打錯顏色（之後沒打對）、可（早 60ms）、
## 打中即不可（晚 90ms，在可窗外、不可窗內）、良。黃條打 5 下（中間夾一下咔）、
## 氣球先打一下咔（不算）、再咚打滿、之後多打一下咚（不算）；另外兩下空打
var _miss_expected := 0  # 腳本裡漏打＋打錯顏色＋打中即不可的顆數（轉出來會是 res=miss）


func _script(s: PlaySession) -> Array:
	var ev: Array = []
	var k := 0
	_miss_expected = 0
	for n in s.judge.playlist.notes:
		var outer := n.type == 2 or n.type == 4
		if n.type >= 1 and n.type <= 4:
			match k % 8:
				0, 7: ev.append([n.time, outer])
				1: ev.append([n.time + 0.01, outer])
				2: ev.append([n.time + 0.06, outer])
				3: _miss_expected += 1
				4:
					ev.append([n.time, not outer])
					_miss_expected += 1
				5: ev.append([n.time - 0.06, outer])
				6:
					ev.append([n.time + 0.09, outer])
					_miss_expected += 1
			k += 1
		elif n.type == 5 or n.type == 6:
			for j in 5:
				ev.append([n.time + 0.05 + j * 0.07, j == 2])
		else:
			ev.append([n.time + 0.01, true])
			var need := Rules.balloon_need(n)
			for j in need:
				ev.append([n.time + 0.05 + j * 0.02, false])
			ev.append([n.time + 0.05 + need * 0.02 + 0.1, false])
	ev.append([s.start_time + 0.5, false])
	ev.append([s.start_time + 0.9, true])
	ev.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ev


## 照腳本打完一局；回傳實際呼叫 press_at 的次數
func _play(s: PlaySession) -> int:
	return _play_events(s, _script(s))


func _play_events(s: PlaySession, ev: Array) -> int:
	for e: Array in ev:
		s.tick_at(e[0])
		s.press_at(0, e[1], e[0])
	var t: float = ev[-1][0]
	while not s._finished and t < s.duration() + 30.0:
		t += 0.1
		s.tick_at(t)
	assert_true(s._finished, "前提：推到 finished")
	return ev.size()


## 錄 → 寫檔 → Replay.load_file → 新 session 重播；回 [原局 summary, 重播 summary]
func _record_and_replay(tja: String, ev_of: Callable) -> Array:
	var rec := RunRecord.new()
	var a := _session_of(tja, rec)
	_play_events(a, ev_of.call(a))
	var d := rec.to_replay_dict(a.judge, META)
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := DIR.path_join("run.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var r := Replay.load_file(path)
	assert_not_null(r, "Replay.load_file 讀得回去")
	if r == null:
		return []
	var b := _session_of(tja, null)
	assert_eq(r.validate(b.judge.playlist), "")
	b.replay = r
	_play_replay(b)
	return [a.judge.summary(), b.judge.summary()]


func _assert_same(sa: Judge.Summary, sb: Judge.Summary) -> void:
	assert_eq(sb.score, sa.score)
	assert_eq(sb.good, sa.good)
	assert_eq(sb.ok, sa.ok)
	assert_eq(sb.bad, sa.bad)
	assert_eq(sb.roll_hits, sa.roll_hits)
	assert_eq(sb.max_combo, sa.max_combo)
	assert_almost_eq(sb.gauge, sa.gauge, 0.001)


## 同色的 16 分音符連續好幾顆，相鄰間隔（約 94ms）小於不可窗（108ms）。
## kind：1 ＝ 第 3 顆早打（可窗外、不可窗內），2 ＝ 第 3 顆晚打；其餘照時間打
func _dense_events(s: PlaySession, kind: int) -> Array:
	var ev: Array = []
	var k := 0
	for n in s.judge.playlist.notes:
		if n.type != 1:
			continue
		var dt := 0.0
		if k == 2:
			dt = -0.09 if kind == 1 else 0.09
		ev.append([n.time + dt, false])
		k += 1
	ev.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ev


func test_hit_bad_then_same_colour_note_replays_the_same() -> void:
	for kind in [1, 2]:
		var out := _record_and_replay(DENSE_TJA, func(s: PlaySession) -> Array: return _dense_events(s, kind))
		assert_eq(out.size(), 2)
		if out.size() == 2:
			assert_gt(out[0].bad, 0, "前提：原局有打中即不可（kind %d）" % kind)
			_assert_same(out[0], out[1])


func test_recorded_run_replays_to_the_same_summary() -> void:
	var rec := RunRecord.new()
	var a := _session(rec)
	_play(a)
	var sa := a.judge.summary()
	assert_gt(sa.good, 0, "前提：有良")
	assert_gt(sa.ok, 0, "前提：有可")
	assert_gt(sa.bad, 0, "前提：有不可")
	assert_gt(sa.roll_hits, 0, "前提：有連打")
	var d := rec.to_replay_dict(a.judge, META)
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := DIR.path_join("run.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var r := Replay.load_file(path)
	assert_not_null(r, "Replay.load_file 讀得回去")
	if r == null:
		return
	var b_session := _session(null)
	assert_eq(r.validate(b_session.judge.playlist), "")
	b_session.replay = r
	_play_replay(b_session)
	var sb := b_session.judge.summary()
	assert_eq(sb.score, sa.score)
	assert_eq(sb.good, sa.good)
	assert_eq(sb.ok, sa.ok)
	assert_eq(sb.bad, sa.bad)
	assert_eq(sb.roll_hits, sa.roll_hits)
	assert_eq(sb.max_combo, sa.max_combo)
	assert_almost_eq(sb.gauge, sa.gauge, 0.001)


func _play_replay(s: PlaySession) -> void:
	var t := s.start_time
	while not s._finished and t < s.duration() + 30.0:
		t += 1.0 / 60.0
		s.tick_at(t)
	assert_true(s._finished, "前提：重播推到 finished")


func test_replay_dict_has_the_documented_shape() -> void:
	var rec := RunRecord.new()
	var a := _session(rec)
	_play(a)
	var d := rec.to_replay_dict(a.judge, {"chart": "x.tja", "course": "oni", "audio_offset_ms": 12.5, "sets": {"upper": 3}})
	assert_eq(d["chart"], "x.tja")
	assert_eq(d["course"], "oni")
	assert_eq(d["audio_offset_ms"], 12.5)
	assert_eq(d["video_offset"], 0.0)
	assert_eq(d["judge_lag"], 0.0)
	assert_eq(d["note_count"], a.judge.playlist.notes.size())
	assert_eq(d["sets"], {"upper": 3})
	assert_eq(rec.to_replay_dict(a.judge, META)["sets"], {}, "meta 沒給 sets 就是空字典")
	var hit_notes := a.judge.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type >= 1 and n.type <= 4)
	assert_eq(d["notes"].size(), hit_notes.size())
	var res := {}
	for e: Dictionary in d["notes"]:
		res[e["res"]] = int(res.get(e["res"], 0)) + 1
		if e["res"] == "miss":
			assert_eq(e["dt"], 0.0)
	assert_eq(res.get("miss", 0), _miss_expected, "miss ＝ 腳本裡漏打＋打錯顏色＋打中即不可的顆數")
	assert_eq(res.get("good", 0), a.judge.summary().good)
	assert_eq(res.get("ok", 0), a.judge.summary().ok)
	var dts := {"good": [], "ok": []}
	for e: Dictionary in d["notes"]:
		if dts.has(e["res"]):
			dts[e["res"]].append(e["dt"])
	var late := 0
	var early := 0
	for dt: float in dts["ok"]:
		assert_almost_eq(absf(dt), 0.06, 0.0001, "可的 dt ＝ 打的時間 − 音符時間")
		if dt > 0.0:
			late += 1
		else:
			early += 1
	assert_eq(late, early, "晚的可與早的可一樣多，正負號對")
	assert_gt(early, 0)
	assert_true(dts["good"].any(func(dt: float) -> bool: return is_equal_approx(dt, 0.01)), "良的非零 dt（+10ms）")
	assert_true(dts["good"].any(func(dt: float) -> bool: return is_zero_approx(dt)))
	var hits := 0
	for e: Dictionary in d["rolls"]:
		hits += e["hits"].size()
	assert_eq(hits, a.judge.summary().roll_hits, "每條連打的 hits 加起來 ＝ 實際算進去的打數")


func test_presses_keep_empty_hits_and_wrong_colour() -> void:
	var rec := RunRecord.new()
	var a := _session(rec)
	var calls := _play(a)
	var d := rec.to_replay_dict(a.judge, META)
	assert_eq(d["presses"].size(), calls, "每次 press_at 都留一筆")
	var ts: Array = d["presses"].map(func(p: Dictionary) -> float: return p["t"])
	assert_true(ts.any(func(t: float) -> bool: return is_equal_approx(t, a.start_time + 0.5)), "空打 1 在裡面")
	assert_true(ts.any(func(t: float) -> bool: return is_equal_approx(t, a.start_time + 0.9)), "空打 2 在裡面")
	for p: Dictionary in d["presses"]:
		assert_true(p["kind"] in [Judge.DON, Judge.KA])
		assert_true(p["side"] in [0, 1])


func test_restart_clears_the_record() -> void:
	var rec := RunRecord.new()
	var s := _session(rec)
	for i in 3:
		s.press_at(0, false, s.start_time + i)
	assert_eq(rec.presses.size(), 3)
	s.start(TjaParser.parse(TJA), "oni", "", SkinLoader.new("/nonexistent-skin"), true)
	assert_eq(rec.presses.size(), 0, "start() 重開一局要清空")
	s.press_at(0, false, s.start_time)
	s.seek_to(0.0)
	assert_eq(rec.presses.size(), 0, "會重置 Judge 的 seek 要清空")


func test_paused_presses_are_not_recorded() -> void:
	var rec := RunRecord.new()
	var s := _session(rec)
	s.paused = true
	s.press_at(0, false, s.start_time)
	assert_eq(rec.presses.size(), 0)


func test_no_record_object_means_nothing_collected() -> void:
	var s := _session(null)
	assert_null(s.record)
	_play(s)
	assert_gt(s.judge.summary().good, 0)


func test_extra_balloon_press_stays_in_presses_only() -> void:
	var rec := RunRecord.new()
	var a := _session(rec)
	var calls := _play(a)
	var d := rec.to_replay_dict(a.judge, META)
	var balloon: TjaChart.Note = a.judge.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 7)[0]
	var need := Rules.balloon_need(balloon)
	for e: Dictionary in d["rolls"]:
		if is_equal_approx(a.judge.playlist.notes[int(e["i"])].time, balloon.time):
			assert_eq(e["hits"].size(), need, "氣球只記打滿的那幾下，多打與咔不算")
	assert_eq(d["presses"].size(), calls, "多出來的那下還在 presses")


func test_roll_hit_on_a_shared_boundary_goes_to_the_later_roll() -> void:
	# Judge 往回掃、給較後面那條：前一條的結束時間剛好等於後一條的開始時間時，那一下算後一條的
	var judge := Judge.new(TjaParser.parse(TJA).courses["oni"])
	var rolls := judge.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 5)
	var balloon: TjaChart.Note = judge.playlist.notes.filter(func(n: TjaChart.Note) -> bool: return n.type == 7)[0]
	var first: TjaChart.Note = rolls[0]
	first.end_time = balloon.time
	assert_eq(judge.hit(balloon.time, Judge.DON), Judge.Hit.BALLOON, "前提：Judge 把這一下給氣球（後面那條）")
	var rec := RunRecord.new()
	rec.add_roll_hit(balloon.time)
	rec.add_roll_hit(first.time + 0.1)
	var d := rec.to_replay_dict(judge, META)
	for e: Dictionary in d["rolls"]:
		var n := judge.playlist.notes[int(e["i"])]
		if n == balloon:
			assert_eq(e["hits"], [balloon.time])
		elif n == first:
			assert_eq(e["hits"], [first.time + 0.1])


func test_presses_after_the_view_is_released_are_not_recorded() -> void:
	var rec := RunRecord.new()
	var s := _session(rec)
	s.view = null
	s.press_at(0, false, s.start_time)
	assert_eq(rec.presses.size(), 0)


func test_replay_rejects_malformed_presses() -> void:
	var base := {"note_count": 0, "notes": [], "rolls": []}
	assert_eq(Replay._check_format(base), "")
	assert_eq(Replay._check_format(base.merged({"presses": []})), "")
	assert_eq(Replay._check_format(base.merged({"presses": [{"t": 1.5, "kind": 1, "side": 0}]})), "")
	for bad in ["x", [1], [{"kind": 0}], [{"t": "1", "kind": 0}], [{"t": 1.0, "kind": 0.5}], [{"t": 1.0, "kind": 2}]]:
		assert_ne(Replay._check_format(base.merged({"presses": bad})), "", "格式錯要回原因：%s" % str(bad))


func test_time_regressions_counts_each_step_back_and_the_largest() -> void:
	var rec := RunRecord.new()
	for t in [10.0, 10.06, 10.01, 10.5, 10.4, 10.45]:
		rec.add(t, Judge.DON, 0)
	var r: Dictionary = rec.time_regressions()
	assert_eq(r["count"], 2, "10.06→10.01 與 10.5→10.4")
	assert_almost_eq(float(r["max_back"]), 0.1, 1e-9)


func test_time_regressions_ignores_increasing_and_equal_times() -> void:
	var rec := RunRecord.new()
	assert_eq(rec.time_regressions()["count"], 0, "空")
	for t in [1.0, 1.0, 2.0, 2.0, 2.5]:
		rec.add(t, Judge.DON, 0)
	assert_eq(rec.time_regressions()["count"], 0, "相等不算回跳")
	assert_eq(float(rec.time_regressions()["max_back"]), 0.0)
