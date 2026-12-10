extends GutTest

# FxClock：演出用的兩種時鐘（real 跟實際時間、beat 跟譜面拍子）。


func _judge(tja: String) -> Judge:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


func test_real_scales_with_speed() -> void:
	var j := _judge("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	var c := FxClock.make(j, 10.0, 0.5)
	assert_almost_eq(c.now, 10.0, 1e-9)
	assert_almost_eq(c.real, 20.0, 1e-9, "練習 0.5 倍：譜面走 10 秒＝實際 20 秒")


func test_age_of_converts_chart_time_to_real() -> void:
	# 事件的 t 是譜面秒：譜面過了 1 秒，0.5 倍速是實際 2 秒、2 倍速是實際 0.5 秒
	var j := _judge("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	assert_almost_eq(FxClock.make(j, 10.0, 1.0).age_of(9.0), 1.0, 1e-9)
	assert_almost_eq(FxClock.make(j, 10.0, 0.5).age_of(9.0), 2.0, 1e-9)
	assert_almost_eq(FxClock.make(j, 10.0, 2.0).age_of(9.0), 0.5, 1e-9)


func test_beat_continuous_across_bpm_change() -> void:
	# BPM 120 兩小節（0~4 秒、8 拍），第三小節起 240
	var j := _judge("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#BPMCHANGE 240\n1111,\n1111,\n#END\n")
	assert_almost_eq(FxClock.make(j, 0.0, 1.0).beat, 0.0, 1e-9)
	assert_almost_eq(FxClock.make(j, 2.0, 1.0).beat, 4.0, 1e-9)
	var before := FxClock.make(j, 4.0 - 1e-6, 1.0)
	var after := FxClock.make(j, 4.0 + 1e-6, 1.0)
	assert_almost_eq(before.beat, 8.0, 1e-4)
	assert_almost_eq(after.beat, 8.0, 1e-4, "變速點前後連續")
	assert_almost_eq(before.bpm, 120.0, 1e-9)
	assert_almost_eq(after.bpm, 240.0, 1e-9)
	var slope_before := FxClock.make(j, 3.5, 1.0).beat - FxClock.make(j, 3.0, 1.0).beat
	var slope_after := FxClock.make(j, 4.5, 1.0).beat - FxClock.make(j, 4.0, 1.0).beat
	assert_almost_eq(slope_before, 1.0, 1e-9)
	assert_almost_eq(slope_after, 2.0, 1e-9, "斜率加倍")


func test_beat_before_first_bar_is_negative() -> void:
	# 前奏（now < 0）用第一小節的 BPM 往回推
	var j := _judge("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	assert_almost_eq(FxClock.make(j, -1.0, 1.0).beat, -2.0, 1e-9)


func test_gogo_flag() -> void:
	var j := _judge("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n#END\n")
	assert_false(FxClock.make(j, 1.0, 1.0).gogo)
	assert_true(FxClock.make(j, 3.0, 1.0).gogo, "Go-Go 區間內")
	assert_false(FxClock.make(j, 4.5, 1.0).gogo)
	assert_false(FxClock.make(j, -2.0, 1.0).gogo, "前奏不是 gogo")


const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n"


func test_beat_mid_bar_bpm_change() -> void:
	# 第一小節前兩格 BPM 120（各 0.5 秒）、後兩格 240（各 0.25 秒）→ 第二小節在 1.5 秒。
	# 小節線上的拍數只看小節長度（4/4＝4 拍），不管小節裡速度怎麼變
	var j := _judge(HEAD + "11\n#BPMCHANGE 240\n11,\n1111,\n1111,\n#END\n")
	assert_almost_eq(j.playlist.bars[1].time, 1.5, 1e-9, "前提：第二小節在 1.5 秒")
	assert_almost_eq(FxClock.make(j, 1.5, 1.0).beat, 4.0, 1e-9, "下一條小節線剛好 +4")
	assert_almost_eq(FxClock.make(j, 2.5, 1.0).beat, 8.0, 1e-9, "之後每條小節線都不帶誤差")
	assert_almost_eq(FxClock.make(j, 0.75, 1.0).beat, 2.0, 1e-9, "小節內照時間線性內插")


func test_beat_follows_measure() -> void:
	# #MEASURE 3/4 的小節是 3 拍。BPM 固定時「時間 × BPM」剛好也等於拍數，分不出對錯 →
	# 第一個 3/4 小節中間變速（120 → 240），讓只會積分 BPM 的做法在小節線上差半拍
	var j := _judge(HEAD + "#MEASURE 3/4\n11\n#BPMCHANGE 240\n1,\n111,\n#MEASURE 4/4\n1111,\n1111,\n#END\n")
	var bars := j.playlist.bars
	assert_almost_eq(bars[1].time, 1.25, 1e-9, "前提：120 拍兩格 1 秒＋240 拍一格 0.25 秒")
	assert_almost_eq(FxClock.make(j, bars[1].time, 1.0).beat, 3.0, 1e-9, "3/4 一小節＝3 拍")
	assert_almost_eq(FxClock.make(j, bars[2].time, 1.0).beat, 6.0, 1e-9)
	assert_almost_eq(FxClock.make(j, bars[3].time, 1.0).beat, 10.0, 1e-9, "換回 4/4：+4")


func test_beat_non_decreasing_with_negative_delay() -> void:
	# 負 #DELAY：小節中間倒退 0.5 秒、以及小節線整個倒退到前一條之前（-2.5 秒）
	for body: String in ["11\n#DELAY -0.5\n11,\n1111,\n1111,\n", "1111,\n#DELAY -2.5\n1111,\n1111,\n1111,\n"]:
		var j := _judge(HEAD + body + "#END\n")
		var bars := j.playlist.bars
		for i in bars.size():
			# 小節線倒退到前一條之前時，兩條在時間上重疊：倒退的那條（i）和被它超前的那條（i−1）
			# 在自己的時間點上都已經由更後面的小節接手 → 只驗沒有被超前的
			if i > 0 and bars[i].time < bars[i - 1].time:
				continue
			if i + 1 < bars.size() and bars[i + 1].time <= bars[i].time:
				continue
			assert_almost_eq(FxClock.make(j, bars[i].time, 1.0).beat, 4.0 * i, 1e-9,
					"%s 第 %d 條小節線" % [body.split("\n")[1], i])
		var prev := -INF
		var t := -1.0
		var drops := 0
		while t < 8.0:
			var b := FxClock.make(j, t, 1.0).beat
			if b < prev - 1e-9:
				drops += 1
			prev = b
			t += 0.01
		assert_eq(drops, 0, "beat 不可倒退：%s" % body.split("\n")[1])


## Go-Go 的邊界：小節線 0 非、2 Go-Go、4 Go-Go、6 非、8 Go-Go、10 非（BPM 120，一小節 2 秒）
const GOGO_TWICE := "1111,\n#GOGOSTART\n1111,\n1111,\n#GOGOEND\n1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n#END\n"


func test_gogo_bounds_track_the_current_or_last_section() -> void:
	var j := _judge(HEAD + GOGO_TWICE)
	var table := {  # now: [gogo, gogo_start, gogo_end]
		-1.0: [false, -INF, -INF], 1.0: [false, -INF, -INF],
		2.0: [true, 2.0, -INF], 3.0: [true, 2.0, -INF], 5.0: [true, 2.0, -INF],
		6.0: [false, 2.0, 6.0], 7.0: [false, 2.0, 6.0],
		9.0: [true, 8.0, -INF], 11.0: [false, 8.0, 10.0]}
	for now: float in table:
		var c := FxClock.make(j, now, 1.0)
		assert_eq([c.gogo, c.gogo_start, c.gogo_end], table[now], "%.1f 秒" % now)


func test_gogo_bounds_follow_a_branch_switch() -> void:
	# 分岐換線時 Playlist 就地重建 bars（revision++）：同一個 Judge、bars 不同了，段的索引不可沿用換線前算的。
	# 普通路線沒有 Go-Go；達人路線第 2 小節（2.0–4.0 秒）是 Go-Go
	var j := _judge(HEAD + "1111,\n#BRANCHSTART p,50,90\n#N\n1,\n1,\n#E\n1,\n1,\n#M\n#GOGOSTART\n3,\n#GOGOEND\n3,\n#BRANCHEND\n1,\n#END\n")
	var before := FxClock.make(j, 2.5, 1.0)  # 先用普通路線算過一次
	assert_eq([before.gogo, before.gogo_start, before.gogo_end], [false, -INF, -INF])
	j.playlist.switch("M", 2.0)
	var mid := FxClock.make(j, 2.5, 1.0)
	assert_eq([mid.gogo, mid.gogo_start, mid.gogo_end], [true, 2.0, -INF], "換到達人後 2.5 秒在 Go-Go 中")
	var after := FxClock.make(j, 4.5, 1.0)
	assert_eq([after.gogo, after.gogo_start, after.gogo_end], [false, 2.0, 4.0], "Go-Go 結束後")
	j.playlist.switch("N", 2.0)
	var back := FxClock.make(j, 4.5, 1.0)
	assert_eq([back.gogo, back.gogo_start, back.gogo_end], [false, -INF, -INF], "換回普通：沒有 Go-Go")


func test_gogo_bounds_default_without_judge() -> void:
	# 沒有譜（測試手動設 gogo）：開始、結束都不知道 → 當成早就在穩態
	var c := FxClock.make(null, 1.0, 1.0)
	assert_eq([c.gogo_start, c.gogo_end], [-INF, -INF])


## 參考實作＝改前的做法：取「時間 <= now 的最晚一條」，再從它往回走到這段與上一段的第一條。
## FxClock.make 現在查一次算好的「每段第一條的索引」、不回走；用它對拍
func _bounds_by_walking_back(bars: Array[TjaChart.Bar], now: float) -> Array:
	var best := -INF
	var i := -1
	for k in bars.size():
		if bars[k].time <= now and bars[k].time >= best:
			best = bars[k].time
			i = k
	if i < 0:
		return [false, -INF, -INF]
	var g: bool = bars[i].gogo
	var j := i
	while j > 0 and bars[j - 1].gogo == g:
		j -= 1
	if g:
		return [true, bars[j].time, -INF]
	if j == 0:
		return [false, -INF, -INF]
	var k := j - 1
	while k > 0 and bars[k - 1].gogo:
		k -= 1
	return [false, bars[k].time, bars[j].time]


const DIFF_CHARTS := [
	"BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n1111,\n#END\n",  # 沒有 Go-Go
	"BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n#GOGOSTART\n1111,\n1111,\n1111,\n#END\n",  # 一開始就是 Go-Go、沒有結束
	"BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n#BPMCHANGE 200\n1111,\n#MEASURE 3/4\n#GOGOEND\n111,\n#GOGOSTART\n111,\n#GOGOEND\n111,\n#BPMCHANGE 90\n1111,\n#END\n",
	"BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n#DELAY -2.5\n1111,\n#GOGOEND\n1111,\n1111,\n#GOGOSTART\n1111,\n#DELAY -1.5\n1111,\n#GOGOEND\n1111,\n#END\n",
	"BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n#DELAY -2.5\n1111,\n1111,\n#END\n",
]


func test_gogo_bounds_match_the_walk_back_reference() -> void:
	# 內嵌小譜（含 #BPMCHANGE／#MEASURE／負 #DELAY）＋fixtures 全部有 Go-Go 的譜：t 從 −2 秒起每 1/60 秒，gogo／gogo_start／gogo_end 逐一相同
	var judges: Array[Judge] = []
	var strides: Array[int] = []  # fixtures 很長，每 5 個樣本（1/12 秒）取一個；小譜每 1/60 秒都取
	for tja: String in DIFF_CHARTS:
		judges.append(_judge(tja))
		strides.append(1)
	var dirs: Array[String] = ["res://test/fixtures/tja"]  # 公開夾具一定掃；私有夾具資料夾在的時候也掃
	if PrivateFixtures.exists("tja"):
		dirs.append(PrivateFixtures.path("tja"))
	var public_charts := 0
	for d in dirs:
		for path in DirAccess.get_files_at(d):
			if path.ends_with(".tja"):
				public_charts += 1 if d == dirs[0] else 0
				var parsed := TjaParser.load_file(d.path_join(path))
				for course: TjaChart.Course in parsed.courses.values():
					judges.append(Judge.new(course))
					strides.append(5)
	assert_gt(public_charts, 0, "公開夾具一定要掃到")
	var samples := 0
	var gogo_samples := 0
	var mismatches := 0
	for ji in judges.size():
		var j := judges[ji]
		var bars := j.playlist.bars
		var t_end: float = bars[-1].time + 3.0 if not bars.is_empty() else 0.0
		for n in range(0, int((t_end + 2.0) * 60.0), strides[ji]):
			var t := -2.0 + n / 60.0
			var c := FxClock.make(j, t, 1.0)
			samples += 1
			gogo_samples += 1 if c.gogo else 0
			if [c.gogo, c.gogo_start, c.gogo_end] != _bounds_by_walking_back(bars, t):
				mismatches += 1
	assert_eq(mismatches, 0, "和往回走的做法逐一相同（%d 個樣本、其中 %d 個在 Go-Go 中）" % [samples, gogo_samples])
	# 公開版的下限：觀察值是 1074（不是推導出來的；內嵌小譜裡「一開始就 Go-Go、沒有結束」那張光自己就有 420 個），取一半左右當門檻
	assert_gt(gogo_samples, 500, "樣本要真的碰到 Go-Go（公開夾具＋內嵌小譜就夠）")
	if PrivateFixtures.exists("tja"):  # 這個門檻靠私有夾具裡的 Go-Go 長度
		assert_gt(gogo_samples, 1000, "樣本要真的碰到 Go-Go")
	gut.p("diff samples=%d gogo=%d mismatches=%d" % [samples, gogo_samples, mismatches])
