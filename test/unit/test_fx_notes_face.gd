extends GutTest

# 音符表情：FxNotes.face(連段, 拍數, gogo) 與 draw_list() 用它挑 Notes/Normal/<face>/。
# 規則：
# 連段 < 10 閉嘴（0）；10–49 每拍後半拍張嘴（1）；50 以上每半拍的前一半張嘴（1）；Go-Go 同 50 以上的節奏，張嘴用 2、閉嘴用 0。
# 下面的門檻與相位是測試自己的一份，不讀元件的常數。

const IMG := SkinLoader.IMG


func test_below_10_always_closed() -> void:
	for beat in [0.0, 0.3, 0.5, 0.75, 0.99, 7.6]:
		assert_eq(FxNotes.face(0, beat, false), 0, "連段 0、拍 %s" % beat)
		assert_eq(FxNotes.face(9, beat, false), 0, "連段 9、拍 %s" % beat)


func test_from_10_open_on_second_half_of_each_beat() -> void:
	for combo in [10, 30, 49]:
		assert_eq(FxNotes.face(combo, 4.0, false), 0, "連段 %d 拍頭閉嘴" % combo)
		assert_eq(FxNotes.face(combo, 4.49, false), 0, "連段 %d 前半拍閉嘴" % combo)
		assert_eq(FxNotes.face(combo, 4.5, false), 1, "連段 %d 後半拍張嘴" % combo)
		assert_eq(FxNotes.face(combo, 4.99, false), 1, "連段 %d 拍尾還張嘴" % combo)
		assert_eq(FxNotes.face(combo, 5.0, false), 0, "連段 %d 下一拍頭又閉嘴" % combo)


func test_from_50_open_on_first_half_of_each_half_beat() -> void:
	for combo in [50, 300]:
		var want := {4.0: 1, 4.24: 1, 4.25: 0, 4.49: 0, 4.5: 1, 4.74: 1, 4.75: 0, 4.99: 0}
		for beat: float in want:
			assert_eq(FxNotes.face(combo, beat, false), want[beat], "連段 %d、拍 %s" % [combo, beat])


func test_gogo_open_is_2_closed_is_0_on_fast_rhythm() -> void:
	var want := {4.0: 2, 4.24: 2, 4.25: 0, 4.49: 0, 4.5: 2, 4.74: 2, 4.75: 0}
	for beat: float in want:
		assert_eq(FxNotes.face(120, beat, true), want[beat], "Go-Go 拍 %s" % beat)
	assert_eq(FxNotes.face(0, 4.1, true), 2, "Go-Go 中連段 0 也照 Go-Go 的節奏")


func test_negative_beat_before_first_bar() -> void:
	# 前奏的 beat 是負的：相位照樣在 [0,1) 裡（−0.25 拍＝前一拍的 0.75）
	assert_eq(FxNotes.face(20, -0.25, false), 1, "−0.25 拍＝後半拍")
	assert_eq(FxNotes.face(20, -0.75, false), 0, "−0.75 拍＝前半拍")
	assert_eq(FxNotes.face(60, -0.125, false), 0, "−0.125 拍＝半拍內的 0.75")


## 連段 combo 之後，draw_list 第一顆音符用的是哪個表情
func _face_drawn(combo: int, now: float, head := "") -> String:
	var body := ""
	for i in combo:
		body += "1"
	body += "0".repeat((16 - combo % 16) % 16) + ",\n2000,\n"
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n" + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var sizes := {}
	for f in 3:
		for i in 11:
			sizes[IMG + "Notes/Normal/%d/%d.png" % [f, i]] = Vector2i(390 if i == 10 else 195, 195)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var n := FxNotes.new()
	n.setup(c)
	var pl := c.judge.playlist
	for i in combo:
		c.judge.hit(pl.notes[i].time, Judge.DON)
	assert_eq(c.judge.summary().combo, combo, "前提：連段 %d" % combo)
	var items := n.draw_list(FxClock.make(c.judge, now, 1.0))
	assert_gt(items.size(), 0)
	return (items[-1]["tex"] as String).get_slice("/", (items[-1]["tex"] as String).get_slice_count("/") - 2)


func test_draw_list_uses_combo_and_clock_beat() -> void:
	# 一小節 16 格（BPM 120、一拍 0.5 秒）：連段 12 顆後的咔在第二小節頭（2.0 秒＝第 4 拍）
	assert_eq(_face_drawn(12, 1.6), "0", "連段 12、第 3.2 拍（前半拍）→ 閉嘴")
	assert_eq(_face_drawn(12, 1.8), "1", "連段 12、第 3.6 拍（後半拍）→ 張嘴")
	assert_eq(_face_drawn(9, 1.8), "0", "連段 9 → 閉嘴")


func test_draw_list_gogo_face() -> void:
	# #GOGOSTART 在第二小節頭：2.0 秒起 gogo；連段 0 也照 Go-Go 節奏
	var body := "1000000000000000,\n#GOGOSTART\n2000,\n"
	var parsed := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n")
	assert_eq(parsed.error, "")
	var sizes := {}
	for f in 3:
		for i in 11:
			sizes[IMG + "Notes/Normal/%d/%d.png" % [f, i]] = Vector2i(390 if i == 10 else 195, 195)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(parsed.courses["oni"])
	var n := FxNotes.new()
	n.setup(c)
	# 2.05 秒＝第 4.1 拍（半拍內 0.2 → 張嘴）；2.15 秒＝第 4.3 拍（半拍內 0.6 → 閉嘴）
	var open: Array[Dictionary] = n.draw_list(FxClock.make(c.judge, 2.05, 1.0))
	assert_true((open[-1]["tex"] as String).begins_with(IMG + "Notes/Normal/2/"), "Go-Go 張嘴 → 2：%s" % open[-1]["tex"])
	var closed: Array[Dictionary] = n.draw_list(FxClock.make(c.judge, 2.15, 1.0))
	assert_true((closed[-1]["tex"] as String).begins_with(IMG + "Notes/Normal/0/"), "Go-Go 閉嘴 → 0：%s" % closed[-1]["tex"])


func test_face_follows_chart_beat_under_practice_speed_and_is_pure() -> void:
	# 表情跟譜面拍子走：練習 0.5 倍時同一個譜面時間（同一拍）表情一樣，不是照實際秒數；同一個 now 呼叫兩次結果相同
	var body := "111111111111" + "0000,\n2000,\n"
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n" + body + "#END\n")
	assert_eq(chart.error, "")
	var sizes := {}
	for f in 3:
		for i in 11:
			sizes[IMG + "Notes/Normal/%d/%d.png" % [f, i]] = Vector2i(390 if i == 10 else 195, 195)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	var n := FxNotes.new()
	n.setup(c)
	for i in 12:
		c.judge.hit(c.judge.playlist.notes[i].time, Judge.DON)
	for now in [1.6, 1.8]:  # 第 3.2 拍閉嘴、第 3.6 拍張嘴
		var normal := n.draw_list(FxClock.make(c.judge, now, 1.0))
		var slow := n.draw_list(FxClock.make(c.judge, now, 0.5))
		assert_eq(slow[-1]["tex"], normal[-1]["tex"], "譜面 %s 秒：0.5 倍與 1.0 倍同一個表情" % now)
		assert_eq(n.draw_list(FxClock.make(c.judge, now, 0.5)), slow, "同一個 now 呼叫兩次相同")
