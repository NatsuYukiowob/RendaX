extends GutTest

# 公開夾具（test/fixtures/demo/）：示範曲、三局人打的錄檔、一局自動演奏，與測試輔助 ResultFixtures。
# 核心：重播錄檔跑完得到的成績＝錄檔旁的 .result.json；自動演奏跑完＝auto.result.json。
# 這幾條釘住夾具本身；成績畫面與重播的測試都靠它們「夾具是真的」。

## 夾具檔的 md5（與 SOURCES.md 相同）：逐位元組不可動。成績檔的期望值都跟著檔案走，手改一個欄位下游測試不會紅，所以要在這裡釘住。
## auto.result.json 是自動演奏產生的；規則改動導致它需要重新產生時，要連同這裡的 md5 與 SOURCES.md 一起更新
const FILE_MD5 := {
	"ice_cream_truck.tja": "9792378670f1fce02940cb4326fa2f66",
	"fail.replay.json": "5cebdb3b2ae984904dc8e952f891ccb5",
	"fail.result.json": "0dfa270d0a86b2d2b86dce920c32b320",
	"fc.replay.json": "0ac27fef53b50c0c5859ef3aaf1d8717",
	"fc.result.json": "514fbbe2959e3e016e92d0f414119adf",
	"clear.replay.json": "8c7e8f23262417a1ecd936c2bc8a30f0",
	"clear.result.json": "520ecef5f8d1509b028cf73bd8ad10cf",
	"auto.result.json": "cf1a8844eebd12e2fb224904ad99ca19",
}
## 重播與自動演奏要逐欄比的成績欄位（gauge 容差 0.01，result／crown 比字串，其餘整數）
const FIELDS := ["score", "good", "ok", "bad", "roll_hits", "max_combo", "gauge", "crown", "result", "rank", "kind"]
const REPLAY_KINDS := ["fail", "fc", "clear"]

var _settings_path := ""


## 重播路徑會讀設定的延遲校正：每條測試都改指一個暫存檔（不存在＝預設值），不讀這台機器上的真設定
func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_demo_fixtures_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


func _write_json(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _chart() -> TjaChart:
	var chart := TjaParser.load_file(ResultFixtures.CHART)
	assert_eq(chart.error, "", "前提：示範曲解析 0 錯")
	return chart


## 開一局（headless、沒有音訊）。replay_kind 非空 → 掛上那一局的重播檔；auto → 自動演奏
func _session(replay_kind := "", auto := false) -> PlaySession:
	var s := PlaySession.new()
	add_child_autofree(s)
	s.auto = auto
	var err := s.start(_chart(), "oni", "/nonexistent-song-dir", SkinLoader.new("/nonexistent-skin"), true)
	assert_eq(err, OK, "前提：開局成功")
	if replay_kind != "":
		var r := Replay.load_file(ResultFixtures.replay_path(replay_kind))
		assert_not_null(r, "前提：%s 的重播檔讀得進來" % replay_kind)
		assert_eq(r.validate(s.judge.playlist), "", "前提：%s 的重播檔對得上譜面" % replay_kind)
		s.replay = r
	return s


## 以 60fps 的合成時鐘跑完整局，照 PlayMain 的做法算成績（曲名等欄位從譜面補）
func _finish(s: PlaySession) -> ResultData:
	var t := s.start_time
	while not s._finished and t < s.duration() + 30.0:
		t += 1.0 / 60.0
		s.tick_at(t)
	assert_true(s._finished, "前提：這一局跑完")
	var kiwami := Rules.kiwami_score(s.judge.playlist.notes, Rules.shinuchi_good(s.judge.course.master()))
	var d := ResultData.settle(null, "", s.run_kind(), s.end_result(), s.judge.summary(), kiwami, "")
	assert_not_null(d, "前提：不是練習局（練習局不出成績）")
	return d


## 逐欄比，訊息帶「哪一局、哪個欄位」
func _assert_fields(who: String, got: ResultData, want: Dictionary) -> void:
	var have := got.to_dict()
	for k: String in FIELDS:
		var msg := "%s 的 %s" % [who, k]
		if k == "gauge":
			assert_almost_eq(float(have[k]), float(want[k]), 0.01, msg)
		elif k == "result" or k == "crown" or k == "kind":
			assert_eq(str(have[k]), str(want[k]), msg)
		else:
			assert_eq(int(have[k]), int(want[k]), msg)


func test_chart_bytes_are_pinned() -> void:
	# 譜面的 UTF-8 BOM＋CRLF 都算在 md5 裡：被編輯器或 git 轉換過這裡就紅；成績與重播檔手改一個位元組也紅
	for name: String in FILE_MD5:
		assert_eq(FileAccess.get_md5(ResultFixtures.DIR + name), FILE_MD5[name], name)
	# SOURCES.md 的 md5 表是第二份記錄，不比對就會漂移：每個「檔名＋md5」都要在裡面
	var sources := FileAccess.get_file_as_string(ResultFixtures.DIR + "SOURCES.md")
	for name: String in FILE_MD5:
		assert_true(sources.contains("| `%s` | `%s` |" % [name, FILE_MD5[name]]), "SOURCES.md 記的 %s 的 md5 同 FILE_MD5" % name)


func test_chart_parses_to_85_notes_oni() -> void:
	var chart := _chart()
	assert_true(chart.courses.has("oni"), "有 oni")
	assert_eq(chart.courses.size(), 1, "只有 oni 一個難度")
	# 譜面檔頭 TITLE:Ice Cream Truck、SUBTITLE:Demo；檔是 UTF-8 BOM＋CRLF，走的是 App 真實的載入路徑（load_file）
	assert_eq(chart.title, "Ice Cream Truck", "曲名")
	assert_eq(chart.subtitle, "Demo", "副標")
	var course: TjaChart.Course = chart.courses["oni"]
	var pl := Playlist.new(course)
	assert_eq(pl.notes.size(), 85, "playlist 85 個 note")
	# 推導：tja 本體（#START～#END）逐字元數，1 咚 46、2 咔 33、3 大咚 2、4 大咔 3、5 黃連打 1（0 是空拍、8 是黃條終點，都不成 note）
	var counts := {}
	for n in pl.notes:
		counts[n.type] = int(counts.get(n.type, 0)) + 1
	assert_eq(counts.get(1, 0), 46, "咚")
	assert_eq(counts.get(2, 0), 33, "咔")
	assert_eq(counts.get(3, 0), 2, "大咚")
	assert_eq(counts.get(4, 0), 3, "大咔")
	assert_eq(counts.get(5, 0), 1, "黃連打")
	assert_eq(counts.size(), 5, "沒有別種音符")
	assert_eq(course.hit_count(course.master()), 84, "打擊音符 46＋33＋2＋3")


func test_replay_reproduces_recorded_result() -> void:
	for kind: String in REPLAY_KINDS:
		var d := _finish(_session(kind))
		_assert_fields("重播 " + kind, d, ResultFixtures.raw(kind))


func test_replay_result_ignores_machine_audio_offset() -> void:
	# 設定裡的延遲校正（audio_offset_ms）會被 PlaySession.start() 讀進 clock.user_offset。
	# 重播用合成時鐘直接 tick_at()，判定不經過 clock → 校正值不該改變成績。
	# 這條注入 +87.5ms 與 −120ms（Settings.path 指到暫存檔），確認真的讀進去了（clock.user_offset）、而且成績不變。
	for off: float in [87.5, -120.0]:
		var f := FileAccess.open(_settings_path, FileAccess.WRITE)
		f.store_string(JSON.stringify({Settings.KEY_AUDIO_OFFSET: off}))
		f.close()
		for kind: String in REPLAY_KINDS:
			var s := _session(kind)
			assert_almost_eq(s.clock.user_offset, off / 1000.0, 0.000001, "前提：%s 的延遲校正 %s ms 有套進時鐘" % [kind, off])
			_assert_fields("重播 %s（延遲校正 %s ms）" % [kind, off], _finish(s), ResultFixtures.raw(kind))


func test_autoplay_reproduces_auto_result() -> void:
	var d := _finish(_session("", true))
	assert_eq(d.kind, &"auto", "自動演奏這一局的種類")
	_assert_fields("自動演奏", d, ResultFixtures.raw("auto"))
	# 推導：84 顆打擊音符全良（全良腳本）→ 良 84、可／不可 0、連段 84、王冠 perfect
	# 連打：全良腳本以 60/bpm/4 秒（十六分音符）為間隔、從黃條起點打到終點（含頭）→ floor(長度/間隔)+1 下
	# 分數：Judge 的 score＝良×良分＋連打下數×ROLL_POINTS，良分＝Rules.shinuchi_good（真打基準）
	var course: TjaChart.Course = _chart().courses["oni"]
	var roll: TjaChart.Note = null
	var rolls := 0
	for n in Playlist.new(course).notes:
		if n.type == 5:
			roll = n
			rolls += 1
	assert_eq(rolls, 1, "前提：黃連打恰好 1 條（下面取的就是它）")
	assert_not_null(roll, "前提：找得到黃連打")
	var step := 60.0 / absf(roll.bpm) / 4.0
	var hits := int(floor((roll.end_time - roll.time) / step + 1e-9)) + 1
	assert_eq(d.roll_hits, hits, "連打下數")
	assert_eq(d.score, 84 * Rules.shinuchi_good(course.master()) + hits * Rules.ROLL_POINTS, "分數＝84 顆良＋連打")
	assert_eq(d.good, 84)
	assert_eq(d.ok, 0)
	assert_eq(d.bad, 0)
	assert_eq(d.max_combo, 84)
	assert_eq(d.crown, "perfect")


func test_synth_overrides_only_named_fields() -> void:
	var base := ResultFixtures.data("fc").to_dict()
	var got := ResultFixtures.synth("fc", {"crown": "perfect"}).to_dict()
	assert_eq(got["crown"], "perfect", "覆寫的欄位")
	var diff: Array[String] = []
	for k: String in base:
		if base[k] != got[k]:
			diff.append(k)
	assert_eq(diff, ["crown"] as Array[String], "只差 crown")
	assert_eq(ResultFixtures.synth("fc", {"crown": "perfect"}, 2).balloon_col, 2, "balloon_col 參數照給")


func test_bad_inputs_fail_the_test_instead_of_passing_quietly() -> void:
	# 夾具缺檔、kind 打錯、覆寫了不存在的欄位：都要 push_error（GUT 會把沒被 assert_push_error 接住的 push_error 記成失敗）並回 null／空
	assert_null(ResultFixtures.synth("fc", {"no_such_field": 1}))
	assert_push_error("no_such_field")
	assert_null(ResultFixtures.data("no_such_kind"))
	assert_push_error("no_such_kind")
	assert_true(ResultFixtures.raw("no_such_kind").is_empty())
	assert_push_error("no_such_kind")
	assert_null(ResultFixtures.synth("no_such_kind", {}))
	assert_push_error("no_such_kind")
	assert_eq(ResultFixtures.replay_path("auto"), "", "auto 沒有重播檔")
	assert_push_error("auto")
	# 夾具檔不在、檔壞掉（拿暫存檔當壞檔；repo 內的夾具不能拿來弄壞）
	assert_true(ResultFixtures.load_json(ResultFixtures.DIR + "no_such_file.result.json").is_empty())
	assert_push_error("夾具檔不在")
	var f := FileAccess.open(_settings_path, FileAccess.WRITE)
	f.store_string("[1, 2")
	f.close()
	assert_true(ResultFixtures.load_json(_settings_path).is_empty())
	assert_push_error("夾具檔讀不懂")
	# 成績檔少一個欄位／多一個欄位：from_dict() 會悄悄補預設值，所以讀檔時要擋
	var full := ResultFixtures.raw("fc")
	var short := full.duplicate()
	short.erase("rank")
	_write_json(_settings_path, short)
	assert_true(ResultFixtures.load_result_file(_settings_path).is_empty())
	assert_push_error("缺：[\"rank\"]")
	var extra := full.duplicate()
	extra["no_such_field"] = 1
	_write_json(_settings_path, extra)
	assert_true(ResultFixtures.load_result_file(_settings_path).is_empty())
	assert_push_error("多：[\"no_such_field\"]")
	# 內容剛好是 {}：JSON 讀得進來、鍵一個都沒有，同樣要擋（不能因為「空」就跳過鍵集檢查）
	_write_json(_settings_path, {})
	assert_true(ResultFixtures.load_result_file(_settings_path).is_empty())
	assert_push_error("成績檔鍵集不對")
	_write_json(_settings_path, full)
	assert_eq(ResultFixtures.load_result_file(_settings_path), full, "完整的檔照常讀進來")


func test_load_result_file_reports_exactly_one_error_per_problem() -> void:
	# 讀檔失敗（檔不在、JSON 壞）只報讀檔那一條，不再多報一條「鍵集不對」；檔真的是 {} 才報鍵集不對
	assert_true(ResultFixtures.load_result_file(ResultFixtures.DIR + "no_such_file.result.json").is_empty())
	assert_push_error("夾具檔不在")
	assert_push_error_count(1, "檔不在：恰好一條")
	var f := FileAccess.open(_settings_path, FileAccess.WRITE)
	f.store_string("[1, 2")
	f.close()
	assert_true(ResultFixtures.load_result_file(_settings_path).is_empty())
	assert_push_error("夾具檔讀不懂")
	assert_push_error_count(2, "壞檔：再一條（累計兩條）")
	_write_json(_settings_path, {})
	assert_true(ResultFixtures.load_result_file(_settings_path).is_empty())
	assert_push_error("成績檔鍵集不對")
	assert_push_error_count(3, "{}：再一條（累計三條）")


func test_data_changes_nothing_but_balloon_col() -> void:
	# synth 的測試拿 data() 當底，抓不到 data() 偷改欄位；這裡拿檔案原樣經 from_dict 的結果當對照
	for kind: String in ResultFixtures.KINDS:
		var want := ResultData.from_dict(ResultFixtures.raw(kind)).to_dict()
		var got := ResultFixtures.data(kind).to_dict()
		want["balloon_col"] = got["balloon_col"]  # 唯一允許不同的欄位
		assert_eq(got, want, "%s：data() 只准動 balloon_col" % kind)
		assert_ne(got["balloon_col"], int(ResultFixtures.raw(kind)["balloon_col"]), "%s：balloon_col 真的被固定過" % kind)


func test_data_fixes_balloon_col() -> void:
	assert_eq(int(ResultFixtures.raw("fc")["balloon_col"]), -1, "錄檔是 -1＝畫面隨機欄")
	assert_eq(ResultFixtures.data("fc").balloon_col, 0, "預設固定成 0")
	assert_eq(ResultFixtures.data("fc", 2).balloon_col, 2)


func test_fixture_kinds_are_what_their_names_say() -> void:
	assert_eq(ResultFixtures.raw("fail")["result"], "fail")
	assert_eq(ResultFixtures.raw("fc")["crown"], "fc")
	assert_eq(ResultFixtures.raw("clear")["crown"], "clear")
	# 描述欄位（四份都查，auto 的是產生時照遊戲結算補上的，不是重現出來的）：期望值從譜面與規則推導。
	# PlayMain 結算時：title／subtitle 取自譜面、course 是開局的難度、level 取該難度的等級、norma＝Rules.norma(難度)
	var chart := _chart()
	var course: TjaChart.Course = chart.courses["oni"]
	for kind: String in ResultFixtures.KINDS:
		var r := ResultFixtures.raw(kind)
		assert_eq(r["title"], chart.title, kind + " 曲名")
		assert_eq(r["subtitle"], chart.subtitle, kind + " 副標")
		assert_eq(r["course"], "oni", kind + " 難度")
		assert_eq(int(r["level"]), course.level, kind + " 等級")
		assert_almost_eq(float(r["norma"]), Rules.norma("oni"), 0.0001, kind + " 過關線")
		assert_eq(r["kind"], "auto" if kind == "auto" else "formal", kind + " 種類")
	assert_eq(chart.title, "Ice Cream Truck", "前提：譜面檔頭 TITLE:")
	assert_eq(chart.subtitle, "Demo", "前提：譜面檔頭 SUBTITLE:")
