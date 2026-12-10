extends GutTest

# 判定數面板：演奏畫面左上的 良／可／不可／連打数 小窗。下面的數值是測試自己的一份，不讀元件的常數。
#   Scoreboard/Base.png 244×320 ＝ 1P／2P 兩列 160 高，用第 0 列，原尺寸、素材 alpha 原樣（不另調不透明度），左上 (8,87)
#   Number.png 200×23 ＝ 10 格 20×23，原尺寸；整串置中在 x 184，位距 16（格子 20 寬、互相疊 4px）
#   四列數字格上緣 y 110／136／161／187（良／可／不可／連打数）
#   數字一律讀 judge.summary() 的現況：不靠事件累積、seek 後直接是現況
#   開關：user://settings.json 的 "scoreboard"（bool，預設 true），setup 時讀一次

const BASE := SkinLoader.IMG + "Scoreboard/Base.png"
const NUMBER := SkinLoader.IMG + "Scoreboard/Number.png"
const ALL := {BASE: Vector2i(244, 320), NUMBER: Vector2i(200, 23)}
const BASE_DST := Rect2(8, 87, 244, 160)
const BASE_SRC := Rect2(0, 0, 244, 160)
const CX := 184.0
const ADV := 16.0
const ROW_Y: Array[float] = [110.0, 136.0, 161.0, 187.0]
const DT := 1.0 / 60.0

var _path := ""


func before_each() -> void:
	_path = OS.get_user_data_dir().path_join("test_scoreboard_%d.json" % Time.get_ticks_usec())
	Settings.path = _path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


## summary() 回固定值的 Judge
class FixedJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


func _course(body := "1111,") -> TjaChart.Course:
	var chart := TjaParser.parse("BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n%s\n#END\n" % body)
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return chart.courses["oni"]


func _fixed(good: int, ok: int, bad: int, roll: int) -> FixedJudge:
	var j := FixedJudge.new(_course())
	j.fixed.good = good
	j.fixed.ok = ok
	j.fixed.bad = bad
	j.fixed.roll_hits = roll
	return j


func _sb(judge: Judge, sizes := ALL) -> FxScoreboard:
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = judge
	var sb := FxScoreboard.new()
	sb.setup(c)
	return sb


func _at(sb: FxScoreboard, now := 10.0, speed := 1.0) -> Array[Dictionary]:
	return sb.draw_list(FxClock.make(null, now, speed))


func _digits(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == NUMBER)


## 期望：第 row 列的值 v → 每一位的 dst 與 src（自己算：整串寬 (n−1)·16＋20，置中在 184）
func _expect_row(row: int, v: int) -> Array:
	var s := str(v)
	var w := (s.length() - 1) * ADV + 20.0
	var x0 := CX - w / 2.0
	var out := []
	for i in s.length():
		var d := int(s[i])
		out.append([Rect2(x0 + i * ADV, ROW_Y[row], 20, 23), Rect2(d * 20, 0, 20, 23)])
	return out


func _assert_numbers(items: Array[Dictionary], vals: Array) -> void:
	var want := []
	for row in 4:
		want.append_array(_expect_row(row, vals[row]))
	var got := _digits(items).map(func(it: Dictionary) -> Array: return [it["dst"], it["src"]])
	assert_eq(got, want, "數字 %s" % [vals])


func test_panel_and_digit_layout() -> void:
	# 良 132、可 11、不可 4、連打数 6（每一位 x 158／174／190、166／182、174、174）
	var items := _at(_sb(_fixed(132, 11, 4, 6)))
	assert_eq(items[0]["tex"], BASE, "底先畫")
	assert_eq(items[0]["dst"], BASE_DST)
	assert_eq(items[0]["src"], BASE_SRC, "1P 用第 0 列")
	assert_false(items[0].has("mod"), "不另調不透明度（素材 alpha 165／202 就是半透明）")
	_assert_numbers(items, [132, 11, 4, 6])
	var d := _digits(items)
	assert_eq(d[0]["dst"], Rect2(158, 110, 20, 23))
	assert_eq(d[3]["dst"], Rect2(166, 136, 20, 23))
	assert_eq(d[5]["dst"], Rect2(174, 161, 20, 23))
	assert_eq(d[6]["dst"], Rect2(174, 187, 20, 23))
	for it in d:
		assert_false(it.has("mod"), "數字不透明")


func test_zero_and_four_digit_values() -> void:
	_assert_numbers(_at(_sb(_fixed(0, 0, 0, 0))), [0, 0, 0, 0])
	var items := _at(_sb(_fixed(1000, 36, 8, 1234)))
	_assert_numbers(items, [1000, 36, 8, 1234])  # 位數組合 4／2／1／4 位，同改前
	assert_eq(_digits(items)[0]["dst"], Rect2(150, 110, 20, 23), "四位：整串寬 68，左緣 184 − 34")


func test_numbers_follow_judge_now_without_events() -> void:
	# 現況，不靠事件累積：Judge 的值變了，下一幀就是新值；沒送任何事件
	var j := _fixed(1, 0, 0, 0)
	var sb := _sb(j)
	_assert_numbers(_at(sb, 1.0), [1, 0, 0, 0])
	j.fixed.good = 2
	j.fixed.bad = 1
	j.fixed.roll_hits = 272
	_assert_numbers(_at(sb, 1.0 + DT), [2, 0, 1, 272])  # 連打 3 位數，同改前


func test_real_judge_counts() -> void:
	# 真的 Judge：打中兩顆（良）、放過一顆（不可）→ 面板跟 summary() 一樣
	var course := _course("1110,")
	var j := Judge.new(course)
	var sb := _sb(j)
	var notes := j.playlist.notes
	j.hit(notes[0].time, Judge.DON)
	j.hit(notes[1].time + 0.04, Judge.DON)  # 可（おに 良窗 25ms、可窗 75ms）
	j.update(notes[2].time + 0.5)  # 第 3 顆放過去
	var s := j.summary()
	assert_eq([s.good, s.ok, s.bad], [1, 1, 1], "fixture：良 1 可 1 不可 1")
	_assert_numbers(_at(sb, notes[2].time + 0.5), [1, 1, 1, 0])


func test_seek_shows_current_values() -> void:
	# seek（reset）後第一幀直接是現況，不從 0 數上來、不補播
	var j := _fixed(300, 20, 2, 50)
	var sb := _sb(j)
	sb.reset()
	_assert_numbers(_at(sb, 80.0), [300, 20, 2, 50])
	j.fixed.good = 12
	sb.reset()
	_assert_numbers(_at(sb, 5.0), [12, 20, 2, 50])


func test_half_speed_same_list() -> void:
	# 面板沒有動畫：0.5 倍速同一個現況畫出一樣的清單（數字跟 judge 走，不跟時鐘）
	var sb := _sb(_fixed(132, 11, 4, 6))
	assert_eq(_at(sb, 10.0, 0.5), _at(sb, 10.0, 1.0))


func test_repeated_calls_same_list() -> void:
	var sb := _sb(_fixed(5, 6, 7, 8))
	var c := FxClock.make(null, 3.0, 1.0)
	assert_eq(sb.draw_list(c), sb.draw_list(c))


func test_disabled_by_setting() -> void:
	Settings.load_default().set_value("scoreboard", false)
	var sb := _sb(_fixed(132, 11, 4, 6))
	assert_eq(_at(sb), [] as Array[Dictionary], "關掉：清單空")
	assert_eq((sb.ctx.skin as FakeSkin).asked, {}, "關掉：一張都不載")


func test_enabled_by_default_and_by_setting() -> void:
	assert_gt(_at(_sb(_fixed(1, 0, 0, 0))).size(), 0, "沒有設定檔：預設顯示")
	Settings.load_default().set_value("scoreboard", true)
	assert_gt(_at(_sb(_fixed(1, 0, 0, 0))).size(), 0, "設 true：顯示")
	Settings.load_default().set_value("scoreboard", "off")
	assert_gt(_at(_sb(_fixed(1, 0, 0, 0))).size(), 0, "不是 bool 的值：當沒設，照預設顯示")


func test_only_bool_false_hides() -> void:
	for v: Variant in ["yes", 0, null, "false"]:
		Settings.load_default().set_value("scoreboard", v)
		assert_gt(_at(_sb(_fixed(1, 0, 0, 0))).size(), 0, "非 bool 的 %s：照樣顯示" % str(v))
	Settings.load_default().set_value("scoreboard", false)
	assert_eq(_at(_sb(_fixed(1, 0, 0, 0))), [] as Array[Dictionary], "只有 false 隱藏")


func test_setting_read_once_at_setup() -> void:
	# setup 讀一次：演奏中改設定檔不影響這一局（draw_list 不讀檔）
	var sb := _sb(_fixed(1, 0, 0, 0))
	Settings.load_default().set_value("scoreboard", false)
	assert_gt(_at(sb).size(), 0)


func test_missing_textures() -> void:
	var no_base := _at(_sb(_fixed(12, 0, 0, 0), {NUMBER: Vector2i(200, 23)}))
	assert_eq(no_base.filter(func(it: Dictionary) -> bool: return it["tex"] == BASE).size(), 0)
	_assert_numbers(no_base, [12, 0, 0, 0])
	var no_num := _at(_sb(_fixed(12, 0, 0, 0), {BASE: Vector2i(244, 320)}))
	assert_eq(no_num.size(), 1, "缺數字：只有底")
	assert_eq(_at(_sb(_fixed(12, 0, 0, 0), {})), [] as Array[Dictionary], "全缺：清單空、不噴錯")


func test_no_judge_draws_nothing() -> void:
	assert_eq(_at(_sb(null)), [] as Array[Dictionary])


func test_layer_and_registration() -> void:
	# CHARA 層：咚醬 → 判定數面板 → 加分字（面板蓋在咚醬上、加分字在面板之上）
	assert_eq(FxScoreboard.new().layer(), EnsoView.Layer.CHARA)
	var names: Array = EnsoView.COMPONENTS.map(func(s: Script) -> String: return s.resource_path.get_file())
	var sb := names.find("scoreboard.gd")
	assert_gt(sb, -1, "有登記：%s" % [names])
	assert_lt(sb, names.find("score_add.gd"), "面板在加分字之前：%s" % [names])
