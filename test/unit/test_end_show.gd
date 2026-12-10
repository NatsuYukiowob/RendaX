extends GutTest

# EndShow：曲終演出的時間線（純函式）。期望值不 import 元件常數。
# BPM 120 → 一拍 0.5 秒、一小節 2 秒。

const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n"


func _playlist(body: String) -> Playlist:
	var chart := TjaParser.parse(HEAD + body + "#END\n")
	assert_eq(chart.error, "")
	return Playlist.new(chart.courses["oni"])


func test_start_time_is_last_note_plus_delay() -> void:
	var pl := _playlist("0010,\n1001,\n")  # 1.0／2.0／3.5
	assert_eq(pl.notes.size(), 3, "前提：三顆")
	var t := EndShow.start_time(pl)
	assert_true(t > 4.999 and t < 5.001, "最後一顆 3.5 ＋ 1.5 ＝ 5.0（實得 %s）" % t)


func test_start_time_uses_roll_end() -> void:
	var pl := _playlist("0000,\n0050,\n0000,\n8000,\n")  # 黃條 3.0 → 6.0
	assert_eq(pl.notes[-1].type, 5, "前提：最後一個是黃條")
	assert_almost_eq(pl.notes[-1].end_time, 6.0, 1e-6, "前提：黃條結尾")
	assert_almost_eq(EndShow.start_time(pl), 7.5, 1e-3, "黃條結尾 6.0 ＋ 1.5")


func test_start_time_uses_roll_that_outlasts_a_later_note() -> void:
	# 黃條沒收尾前的 1～4 parser 照樣收成音符（tja_parser.gd 的 _cell）→ 陣列最後一個元素不一定最晚結束
	var pl := _playlist("0050,\n1000,\n0000,\n8000,\n")  # 黃條 1.0 → 6.0，中間一顆咚 2.0
	assert_eq(pl.notes[-1].type, 1, "前提：陣列最後一個是黃條之後登記的咚")
	assert_almost_eq(EndShow.start_time(pl), 7.5, 1e-3, "要用最晚結束的黃條 6.0，不是最後一個元素的 2.0")


func test_start_time_survives_negative_delay() -> void:
	# 負 #DELAY 讓時間倒退（Playlist.bar_at 的註解）：最後一個元素 0.5、最晚的是 1.5
	var pl := _playlist("0001,\n#DELAY -1.5\n1000,\n")
	assert_almost_eq(pl.notes[-1].time, 0.5, 1e-6, "前提：最後一個元素在 0.5")
	assert_almost_eq(EndShow.start_time(pl), 3.0, 1e-3, "1.5 ＋ 1.5")


func test_start_time_follows_the_current_route() -> void:
	# 起點跟著目前路線（judge.playlist）的最後一顆走
	var pl := _playlist("#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n1111,\n1111,\n#BRANCHEND\n")
	assert_almost_eq(EndShow.start_time(pl), 3.0, 1e-3, "N：1.5 ＋ 1.5")
	pl.switch("M", 0.0)
	assert_almost_eq(EndShow.start_time(pl), 5.0, 1e-3, "換到 M：3.5 ＋ 1.5")


## 第 0 小節 4 顆（N 最後 1.5）、兩個空小節、第 3 小節（6.0）起分岐：N 空、E／M 各 4 顆（6.0～7.5）
const N_ENDS_BEFORE_BRANCH := "1111,\n0,\n0,\n#BRANCHSTART p,50,100\n#N\n0,\n#E\n1111,\n#M\n1111,\n#BRANCHEND\n"


func test_start_time_waits_for_the_last_branch_point() -> void:
	# 目前路線已經沒有音符、但更晚還有分岐點 → 起點等分岐點過了才算（之後可能換到還有音符的路線）
	var pl := _playlist(N_ENDS_BEFORE_BRANCH)
	assert_eq(pl.course.branch_points.size(), 1, "前提：一個分岐點")
	assert_almost_eq(pl.course.branch_points[0].time, 6.0, 1e-6, "前提：分岐點 6.0")
	assert_almost_eq(pl.notes[-1].time, 1.5, 1e-6, "前提：N 最後一顆 1.5")
	assert_almost_eq(EndShow.start_time(pl), 7.5, 1e-3, "max(N 最後 1.5, 分岐點 6.0) ＋ 1.5，不是 1.5 ＋ 1.5")
	pl.switch("M", 6.0)
	assert_almost_eq(EndShow.start_time(pl), 9.0, 1e-3, "換到 M：最後一顆 7.5 比分岐點晚 → 7.5 ＋ 1.5")


## 整個難度零音符 parser 會丟掉（「略過沒有音符的難度」）→ 會走到的零音符是「目前路線（N）一顆都沒有」
const EMPTY_N := "#BRANCHSTART p,50,100\n#N\n0,\n#E\n0,\n#M\n1,\n#BRANCHEND\n"


func test_start_time_of_empty_chart_is_inf() -> void:
	var pl := _playlist(EMPTY_N)
	assert_eq(pl.notes.size(), 0, "前提：目前路線零音符")
	assert_true(is_inf(EndShow.start_time(pl)), "沒有音符就沒有起點（INF），實得 %s" % EndShow.start_time(pl))


func _sum(cleared: bool, crown: String) -> Judge.Summary:
	var s := Judge.Summary.new()
	s.cleared = cleared
	s.crown = crown
	return s


func test_result_of() -> void:
	# 四種曲終（失敗／過關／全連／全良）；2026-11-15「練習局不播失敗」，練習局過關照播
	# [cleared, crown, practiced, 期望]
	var table := [
		[false, "", false, &"fail"],
		[false, "", true, &""],
		[true, "clear", false, &"clear"],
		[true, "clear", true, &"clear"],
		[true, "fc", false, &"fc"],
		[true, "fc", true, &"fc"],
		[true, "perfect", false, &"dfc"],
		[true, "perfect", true, &"dfc"],
		# 過關但王冠空白：seek 跳過的音符（SKIPPED）讓 summary() 的 crown 是 ""（judge.gd 的 open）→ 照過關
		[true, "", true, &"clear"],
		[true, "", false, &"clear"],
	]
	for row in table:
		assert_eq(EndShow.result_of(_sum(row[0], row[1]), row[2]), row[3], "cleared=%s crown=%s practiced=%s" % [row[0], row[1], row[2]])


func test_length_is_black_plus_hold() -> void:
	# 淡到全黑 9.000s，全黑 19 幀（60fps）才到成績畫面
	assert_almost_eq(EndShow.length(), 9.0 + 19.0 / 60.0, 1e-9)
