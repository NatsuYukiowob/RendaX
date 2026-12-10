extends GutTest

# PlayMain._on_run_ended（曲終 → 結算 → 成績畫面）的接線。ResultData／ScoreStore／ResultScreen／Sfx 各自有測試，
# 這裡只釘「接起來的方式」：種類（auto 不寫成績檔）、輸入關掉、演奏畫面放掉、HUD 藏起來、cue／skipped／leaving／closed 各接到誰。
# 不整個場景跑：PlayMain 子類別的 _ready() 換成空的（不找皮膚、不選曲），自己塞 session／譜面資料；_leave()（會重載場景）換成計數。
# ScoreStore.path 指到暫存檔，不碰真的 user://scores.json。期望值自己寫，不 import 被測檔的常數。

const TJA := "TITLE:接線測試\nWAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n2222,\n#END\n"
const DON := "Sound/Taiko/0.Taiko/don.ogg"
const BGM := "Sound/BGM/Result.ogg"
const SCORE_DON := "Sound/Result/ScoreDon.ogg"
const KEY := "test-chart-key"
const PlayMainScript := preload("res://src/play/play_main.gd")
## 夾具音檔 5 秒：斷言 playing 時要有足夠餘裕（預設 200 samples 只有 4.5ms，負載下會被音訊執行緒先播完）
const LONG_SAMPLES := 220500


## 子類別：_leave() 不重載場景，只記次數（`closed.connect(_leave)` 是照名字的 Callable，會叫到這個）
class Main extends "res://src/play/play_main.gd":
	var leaves := 0

	func _ready() -> void:
		pass  # 不跑真的開局（找皮膚、選曲）：測試自己塞 session 等欄位

	func _leave() -> void:
		leaves += 1


## 子類別：不跑真的開局，但 _leave() 是真的（hosted 時不重載場景、延後發 left）。一律先設 hosted = true 再進樹
class HostedMain extends "res://src/play/play_main.gd":
	func _ready() -> void:
		pass


## 子類別：記下 _log 的行（真的 _ready、真的開局）
class LogMain extends "res://src/play/play_main.gd":
	var lines: Array[String] = []

	func _log(line: String) -> void:
		lines.append(line)


var _dirs: Array[String] = []
var _settings_path := ""
var _scores_path := ""
var _saved_files_env := ""
var _files := ""  # TAIKO_FILES：record 寫檔的位置（暫存）
var _was_builtin_enabled := true  # SkinPick 的 static：每個測試進場時記住、離場還原
var _was_builtin_parent := ""


func before_each() -> void:
	_was_builtin_enabled = SkinPick.builtin_enabled
	_was_builtin_parent = SkinPick.builtin_parent
	SkinPick.builtin_enabled = false  # 預設不展開內建（不靠環境變數）；要測內建的自己打開
	_settings_path = OS.get_user_data_dir().path_join("test_play_main_result_settings_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path
	_scores_path = OS.get_user_data_dir().path_join("test_play_main_result_scores_%d.json" % Time.get_ticks_usec())
	ScoreStore.path = _scores_path
	_saved_files_env = OS.get_environment("TAIKO_FILES")
	_files = OS.get_user_data_dir().path_join("test_play_main_result_files_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_files)
	_dirs.append(_files)
	OS.set_environment("TAIKO_FILES", _files)


func after_each() -> void:
	SkinPick.builtin_enabled = _was_builtin_enabled
	SkinPick.builtin_parent = _was_builtin_parent
	if _saved_files_env.is_empty():
		OS.unset_environment("TAIKO_FILES")
	else:
		OS.set_environment("TAIKO_FILES", _saved_files_env)
	Settings.path = Settings.DEFAULT_PATH
	ScoreStore.path = ScoreStore.DEFAULT_PATH
	for p in [_settings_path, _scores_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for d in _dirs:
		WavFixture.rm_rf(d)
	_dirs.clear()


func _dir() -> String:
	var d := OS.get_user_data_dir().path_join("test_play_main_result_%d" % Time.get_ticks_usec())
	_dirs.append(d)
	DirAccess.make_dir_recursive_absolute(d)
	return d


## 有 don／BGM／ScoreDon 三個音檔的皮膚（沒有 Panel.png → 成績畫面退回文字外殼，不影響接線）
func _skin() -> SkinLoader:
	var root := _dir()
	for rel in [DON, BGM, SCORE_DON]:
		WavFixture.write(root.path_join(rel), LONG_SAMPLES)
	return SkinLoader.new(root, "")


## 一局打完的 PlayMain（還沒呼叫 _on_run_ended）
func _main(key := KEY, tja := TJA) -> Main:
	var chart := TjaParser.parse(tja)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _dir(), SkinLoader.new("/nonexistent-skin"), true), OK)
	var m := Main.new()
	add_child_autofree(m)
	m.session = s
	m._chart = chart
	m._course = "oni"
	m._chart_key = key
	m._hud = Label.new()
	m.add_child(m._hud)
	return m


func _records() -> Dictionary:
	return ScoreStore.load_default().all_records()


func test_auto_run_shows_result_but_writes_nothing() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_eq(_records(), {}, "auto 不寫成績檔")
	assert_false(FileAccess.file_exists(_scores_path), "連檔都不建")
	assert_not_null(m._result, "仍然出成績畫面")
	assert_eq(m._result.get_parent(), m, "成績畫面掛在 PlayMain 底下")
	assert_eq(m.leaves, 0, "還沒離開")


func test_formal_run_with_key_writes_once() -> void:
	var m := _main()
	m._on_run_ended(&"formal", &"clear", m.session.judge.summary(), _skin())
	assert_eq(_records().keys(), [KEY])
	assert_eq(int(_records()[KEY]["plays"]), 1)
	assert_not_null(m._result)


func test_formal_run_without_key_shows_result_but_writes_nothing() -> void:
	var m := _main("")
	m._on_run_ended(&"formal", &"clear", m.session.judge.summary(), _skin())
	assert_eq(_records(), {})
	assert_not_null(m._result)


func test_practice_run_leaves_without_result_or_write() -> void:
	var m := _main()
	m._on_run_ended(&"practice", &"clear", m.session.judge.summary(), _skin())
	assert_null(m._result, "練習局不出成績畫面")
	assert_eq(_records(), {})
	assert_false(FileAccess.file_exists(_scores_path))
	assert_eq(m.leaves, 1, "直接走離開")


func test_result_screen_gets_the_run_data() -> void:
	var m := _main()
	m._on_run_ended(&"formal", &"fc", m.session.judge.summary(), _skin())
	var d: ResultData = m._result._data
	assert_eq([d.kind, d.result, d.title, d.course, d.level, d.norma], [&"formal", &"fc", "接線測試", "oni", 9, 80.0])


func test_result_hides_hud_releases_view_and_closes_input() -> void:
	var m := _main()
	var s := m.session
	assert_true(s.is_processing_unhandled_input() and s.hud.is_processing_unhandled_input() and m._hud.visible, "前提：開著")
	assert_not_null(s.view, "前提：有演奏畫面")
	m._on_run_ended(&"auto", &"clear", s.judge.summary(), _skin())
	assert_null(s.view, "演奏畫面已放掉")
	assert_false(s.is_processing_unhandled_input(), "session 的輸入關了")
	assert_false(s.hud.is_processing_unhandled_input(), "HUD 的輸入關了")
	assert_false(m._hud.visible, "除錯 HUD 藏起來")


func test_process_after_the_view_is_released_does_not_touch_it() -> void:
	# 成績畫面期間 session.view 是 null：_process 組 HUD 字串的那行會讀 view.now，要先擋掉（不然每幀一條 SCRIPT ERROR）
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_null(m.session.view, "前提：演奏畫面已放掉")
	m._hud.text = "before"
	m._process(1.0 / 60.0)
	assert_eq(m._hud.text, "before", "沒有更新 HUD")
	assert_engine_error_count(0)


func test_cue_plays_that_file_through_result_sfx() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_eq(m._result_sfx.log, [] as Array[Dictionary], "前提：還沒播")
	m._result.cue.emit(SCORE_DON)
	assert_eq(m._result_sfx.log, [{"rel": SCORE_DON, "db": 0.0, "ok": true}] as Array[Dictionary])


func test_skipped_plays_don() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	m._result.skipped.emit()
	assert_eq(m._result_sfx.log, [{"rel": DON, "db": 0.0, "ok": true}] as Array[Dictionary])


func test_leaving_stops_everything_then_plays_don() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	m._result.cue.emit(SCORE_DON)
	var cue_player: AudioStreamPlayer = m._result_sfx._players[SCORE_DON]
	assert_true(cue_player.playing, "前提：cue 在響")
	m._result.leaving.emit()
	assert_false(cue_player.playing, "離場硬切：先 stop_all")
	assert_eq(m._result_sfx.log.slice(-1), [{"rel": DON, "db": 0.0, "ok": true}] as Array[Dictionary], "再播 don")
	assert_true(m._result_sfx._players[DON].playing)


func test_closed_leaves_the_scene() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_eq(m.leaves, 0)
	m._result.closed.emit()
	assert_eq(m.leaves, 1, "closed → _leave()")


## BGM（約 31 秒）停在成績畫面比它長就沒聲音：BGM 循環，其他 cue 不循環；循環的是 player 自己的那一份，不改皮膚快取裡共用的 stream
func test_bgm_loops_but_other_cues_do_not() -> void:
	var m := _main()
	var skin := _skin()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), skin)
	var bgm := m._result_sfx._players[BGM].stream as AudioStreamWAV
	var don := m._result_sfx._players[SCORE_DON].stream as AudioStreamWAV
	assert_eq(bgm.loop_mode, AudioStreamWAV.LOOP_FORWARD, "BGM 循環")
	assert_eq(don.loop_mode, AudioStreamWAV.LOOP_DISABLED, "ScoreDon 不循環")
	assert_gt(bgm.loop_end, 0, "循環區間要有長度（WAV 的 loop_end 預設 0）")
	assert_eq((skin.audio(BGM) as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED, "皮膚快取的原 stream 不動")


func test_leaving_stops_the_looping_bgm() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	m._result.cue.emit(BGM)
	var bgm: AudioStreamPlayer = m._result_sfx._players[BGM]
	assert_true(bgm.playing, "前提：BGM 在響")
	# 確定性的判斷：實際在播的 stream 本身是循環的（紅綠只看這裡，不靠牆鐘）
	var st := bgm.stream as AudioStreamWAV
	assert_eq(st.loop_mode, AudioStreamWAV.LOOP_FORWARD, "在播的 stream 是循環的")
	assert_gt(st.loop_end, 0, "循環區間有長度")
	# 補強（不決定紅綠）：等 0.5 秒後循環的還在響
	await get_tree().create_timer(0.5).timeout
	if not bgm.playing:
		push_warning("補強：0.5 秒後 BGM 已停（混音執行緒被餓？）")
	m._result.leaving.emit()
	assert_false(bgm.playing, "離場硬切：循環的 BGM 也停")


## 這個測試裡含 text 的 push_warning 有幾個
func _warnings_with(text: String) -> int:
	var n := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text(text):
			n += 1
	return n


func test_formal_run_without_key_warns_not_recorded() -> void:
	var m := _main("")
	m.set("_tja_path", "/songs/x/x.tja")  # 欄位還沒有時 set() 什麼都不做：紅的時候是斷言失敗、不是 parse error
	m._on_run_ended(&"formal", &"clear", m.session.judge.summary(), _skin())
	assert_eq(_warnings_with("這一局沒有記成績"), 1)
	assert_eq(_warnings_with("/songs/x/x.tja"), 1, "訊息帶 tja 路徑")


func test_auto_run_without_key_does_not_warn() -> void:
	var m := _main("")
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_eq(_warnings_with("記成績"), 0, "自動演奏本來就不記成績，不警告")


func test_hosted_leave_emits_left_once_and_does_not_reload() -> void:
	var m := HostedMain.new()
	m.hosted = true
	add_child_autofree(m)
	watch_signals(m)
	m._leave()
	m._leave()
	assert_signal_emit_count(m, "left", 0, "延後發：呼叫的那一刻還沒發（tick_at() 的堆疊上不可被 free）")
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1)
	assert_signal_emitted_with_parameters(m, "left", [""])  # 正常離開是空字串
	assert_true(is_instance_valid(m) and m.is_inside_tree(), "沒有重載場景")


## 演奏中的 hosted PlayMain（真的 PlaySession，silent 開局）
func _hosted_playing() -> HostedMain:
	var chart := TjaParser.parse(TJA)
	var s := PlaySession.new()
	add_child_autofree(s)
	assert_eq(s.start(chart, "oni", _dir(), SkinLoader.new("/nonexistent-skin"), true), OK)
	var m := HostedMain.new()
	m.hosted = true
	add_child_autofree(m)
	m.session = s
	m._chart = chart
	m._course = "oni"
	m._chart_key = KEY
	return m


func test_back_pauses_then_leaves() -> void:
	var m := _hosted_playing()
	var s := m.session
	watch_signals(m)
	watch_signals(s)
	assert_false(s.paused, "前提：演奏中")
	assert_true(m.back(), "第一次：吃掉")
	assert_true(s.paused, "第一次 back() 暫停")
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 0, "暫停不離開")
	assert_true(m.back(), "第二次：吃掉")
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1, "暫停中 back() → 離開")
	assert_signal_emitted_with_parameters(m, "left", [""])
	assert_signal_emit_count(s, "run_ended", 0, "不走 run_ended：不結算")
	assert_null(m._result, "不出成績畫面")
	assert_false(FileAccess.file_exists(_scores_path), "不寫成績檔")
	assert_true(m.back(), "離開之後再按：吃掉")
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1, "只生效一次")


func test_back_is_swallowed_on_result_screen() -> void:
	var m := _main()
	m._on_run_ended(&"auto", &"clear", m.session.judge.summary(), _skin())
	assert_not_null(m._result, "前提：成績畫面顯示中")
	assert_true(m.back(), "吃掉")
	assert_true(m.back())
	assert_eq(m.leaves, 0, "不離開")
	assert_not_null(m._result, "成績畫面還在")


func test_back_is_swallowed_while_load_card_is_up() -> void:
	var m := _hosted_playing()
	m._card = LoadCard.new()
	m.add_child(m._card)
	watch_signals(m)
	assert_true(m.back(), "吃掉")
	assert_false(m.session.paused, "讀取卡還在：不暫停")
	assert_true(m.back())
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 0, "不離開")


## 沒定義的狀態（沒有 session、讀取卡、成績畫面＝_fail() 的錯誤字樣）：離開，讓 host 回選曲
func test_back_without_session_leaves() -> void:
	var m := HostedMain.new()
	m.hosted = true
	add_child_autofree(m)
	watch_signals(m)
	assert_true(m.back())
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1)


## request 那一張開不起來（hosted）：先拿掉讀取卡、再延後發 left(<原因>)；之後的 _leave() 不再發
func test_give_up_drops_card_then_emits_left_with_reason() -> void:
	var m := HostedMain.new()
	m.hosted = true
	add_child_autofree(m)
	m._card = LoadCard.new()
	m.add_child(m._card)
	var card := m._card
	watch_signals(m)
	m._give_up(SkinLoader.new("/nonexistent-skin"), "この譜面はプレイできません（この難易度は使えません）", "s.tja：沒有 hard 這個難度")
	assert_null(m._card, "讀取卡拿掉了")
	assert_true(card.is_queued_for_deletion(), "卡片節點排了 free")
	assert_signal_emit_count(m, "left", 0, "延後發")
	m._leave()
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1, "只發一次")
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（この難易度は使えません）"])
	assert_eq(_warnings_with("s.tja：沒有 hard 這個難度"), 1, "中文的細節留在 log")


## 真的 _ready()（hosted）：不讀 play.json；request 那張沒有要的難度 → 不 _fail()、發 left(<原因>)、不建 session
func test_hosted_request_failure_leaves_with_reason_and_keeps_play_json() -> void:
	var files := _dir()
	var skins := _dir()
	DirAccess.make_dir_recursive_absolute(skins.path_join("Skin"))  # 空皮膚：沒有讀取卡素材 → 不等幀
	var songs := _dir()
	var tja := songs.path_join("s.tja")
	var f := FileAccess.open(tja, FileAccess.WRITE)
	f.store_string(TJA)  # 只有 Oni
	f.close()
	var cfg_path := files.path_join("play.json")
	f = FileAccess.open(cfg_path, FileAccess.WRITE)
	f.store_string('{"auto": true}')
	f.close()
	var old := {}
	for k in ["TAIKO_FILES", "TAIKO_SKINS", "TAIKO_SONGS"]:
		old[k] = OS.get_environment(k)
	OS.set_environment("TAIKO_FILES", files)
	OS.set_environment("TAIKO_SKINS", skins)
	OS.set_environment("TAIKO_SONGS", songs)
	var m: Node = load("res://src/play/play_main.gd").new()
	m.hosted = true
	m.request = {"tja": tja, "course": "hard"}
	watch_signals(m)
	add_child_autofree(m)
	for k in old:
		if old[k].is_empty():
			OS.unset_environment(k)
		else:
			OS.set_environment(k, old[k])
	assert_true(FileAccess.file_exists(cfg_path), "hosted 不讀（不用掉）play.json")
	assert_null(m.session, "開不起來：沒有 session")
	assert_eq(m._label.text, "", "不走 _fail()")
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1)
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（この難易度は使えません）"])
	assert_eq(_warnings_with("s.tja：沒有 hard 這個難度"), 1, "中文的細節留在 log")
	assert_eq(_warnings_with("照原本順序選難度"), 0, "request 不換難度")


## 真的 _ready()（hosted＋request），皮膚是空資料夾（沒有讀取卡素材 → 不等幀）。tja_text 空字串＝不寫譜面檔
func _ready_hosted(tja_text: String, course: String, with_wave := false, with_card_art := false) -> Node:
	var files := _dir()
	var skins := _dir()
	DirAccess.make_dir_recursive_absolute(skins.path_join("Skin"))
	if with_card_art:  # 讀取卡的五個素材（LoadCard.FILES）：4×4 的小圖就夠 is_available() 認
		for rel in ["Background", "Background_Light", "Plate", "Chara", "Background_Fade"]:
			var path := skins.path_join("Skin/Image/03.SongLoading/%s.png" % rel)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			Image.create_empty(4, 4, false, Image.FORMAT_RGBA8).save_png(path)
	var songs := _dir()
	var tja := songs.path_join("s.tja")
	if tja_text != "":
		var f := FileAccess.open(tja, FileAccess.WRITE)
		f.store_string(tja_text)
		f.close()
	if with_wave:
		WavFixture.write(songs.path_join("song.wav"))
	var old := {}
	for k in ["TAIKO_FILES", "TAIKO_SKINS", "TAIKO_SONGS"]:
		old[k] = OS.get_environment(k)
	OS.set_environment("TAIKO_FILES", files)
	OS.set_environment("TAIKO_SKINS", skins)
	OS.set_environment("TAIKO_SONGS", songs)
	var m: Node = load("res://src/play/play_main.gd").new()
	m.hosted = true
	m.request = {"tja": tja, "course": course}
	watch_signals(m)
	add_child_autofree(m)
	for k in old:
		if old[k].is_empty():
			OS.unset_environment(k)
		else:
			OS.set_environment(k, old[k])
	return m


## 開局的成功路徑（有讀取卡）：先蓋卡片、等幀、才建 session；session 蓋在卡片上之後卡片要重新排到最上面；
## 開始退場、退場播完（finished）才拿掉卡片。這整段原本沒有任何測試（失敗路徑才有）
func test_hosted_open_with_card_shows_card_first_then_session_then_exits_and_drops_it() -> void:
	var m := _ready_hosted(TJA, "oni", true, true)
	assert_not_null(m._card, "找到能開的譜面、皮膚有素材：先蓋讀取卡")
	assert_null(m.session, "卡片先畫一幀：這時還沒有 session（等 frame_post_draw、process_frame）")
	await get_tree().process_frame
	assert_null(m.session, "frame_post_draw 還沒發：再多幾幀也不能開始載入（卡片要先畫出來）")
	# headless 沒有畫面、frame_post_draw 永遠不會發（實測 30 幀沒有）→ 自己發一次
	RenderingServer.frame_post_draw.emit()
	assert_null(m.session, "發了 frame_post_draw 還要再等一個 process_frame（手機的 buffer swap 在它之後）")
	var frames := 0
	while m.session == null and frames < 60:
		await get_tree().process_frame
		frames += 1
	assert_not_null(m.session, "等幀之後建好 session（%d 幀）" % frames)
	assert_not_null(m._card, "session 建好之後卡片還在（退場期間蓋在演奏畫面上）")
	if m.session == null or m._card == null:
		return
	assert_eq(m.get_child(m.get_child_count() - 1), m._card, "session、HUD 加進去之後，卡片仍排在最後（蓋在最上面）")
	await get_tree().process_frame
	assert_gte(m._card.exit_frame(), 0.0, "start_exit：退場開始、時鐘在走")
	var card: LoadCard = m._card
	card.advance(Time.get_ticks_usec() + 3_000_000)  # 退場播完
	assert_null(m._card, "退場播完（finished）就拿掉卡片")
	assert_true(card.is_queued_for_deletion())


## 選曲來的那張開不起來：給玩家看的只有日文（原因分類），中文細節進 log
func test_hosted_request_unreadable_chart_message_is_japanese() -> void:
	var m := _ready_hosted("", "oni")   # 譜面檔不存在
	assert_null(m.session)
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（譜面を読み込めません）"])
	assert_eq(_warnings_with("s.tja："), 1, "中文的細節留在 log")


func test_hosted_request_missing_audio_message_is_japanese() -> void:
	var m := _ready_hosted(TJA, "oni")   # 有 Oni、沒有 song.wav
	assert_null(m.session)
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（音源を再生できません）"])
	assert_eq(_warnings_with("WAVE=song.wav"), 1, "中文的細節留在 log")


## 真的 _ready()，皮膚根底下沒有任何皮膚資料夾。回傳 [PlayMain, 皮膚根]
func _ready_without_skin(request: Dictionary) -> Array:
	var files := _dir()
	var skins := _dir()  # 空的：沒有 <皮膚名>/
	var songs := _dir()
	var old := {}
	for k in ["TAIKO_FILES", "TAIKO_SKINS", "TAIKO_SONGS"]:
		old[k] = OS.get_environment(k)
	OS.set_environment("TAIKO_FILES", files)
	OS.set_environment("TAIKO_SKINS", skins)
	OS.set_environment("TAIKO_SONGS", songs)
	var m: Node = load("res://src/play/play_main.gd").new()
	m.hosted = true
	m.request = request
	watch_signals(m)
	add_child_autofree(m)
	for k in old:
		if old[k].is_empty():
			OS.unset_environment(k)
		else:
			OS.set_environment(k, old[k])
	return [m, skins]


## hosted＋request、找不到皮膚：跟譜面開不起來一樣延後發 left(<原因>)，不走 _fail()（選曲畫面沒皮膚也能用 plain，玩家點了歌要回得去、看得到原因）
func test_hosted_request_without_skin_leaves_with_reason() -> void:
	var r := _ready_without_skin({"tja": "/x/s.tja", "course": "oni"})
	var m: Node = r[0]
	assert_eq(m._label.text, "", "不走 _fail()")
	assert_null(m.session)
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 1)
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（スキンが見つかりません）"])
	assert_eq(_warnings_with("找不到皮膚：%s/<皮膚名>/" % r[1]), 1, "中文的細節留在 log")
	assert_engine_error_count(0)


## hosted 沒有 request（play.json 直進）找不到皮膚：照舊顯示失敗字樣、不發 left（返回鍵才離開）
func test_hosted_without_request_and_skin_keeps_failure_label() -> void:
	var r := _ready_without_skin({})
	var m: Node = r[0]
	assert_push_error("找不到皮膚")
	assert_eq(m._label.text, "找不到皮膚：%s/<皮膚名>/" % r[1])
	await get_tree().process_frame
	assert_signal_emit_count(m, "left", 0)


# ---- 沒有玩家皮膚時用內建 Default（SkinPick）----

## 真的 _ready()、內建開著、builtin_parent 指到暫存。player_skin：Skins/ 底下放一個只有一項素材的玩家皮膚資料夾。
## hosted＝true 帶 request（選曲來的），false＝單獨跑（掃 Songs/ 開第一首）。回 [節點, 內建的上層資料夾]
func _ready_with_builtin(hosted: bool, player_skin := false) -> Array:
	var skins := _dir()
	if player_skin:
		# 有一項必要素材才算玩家皮膚（空資料夾會被跳過）；其餘全缺 → 報缺項
		var png := skins.path_join("Skin/" + SkinLoader.REQUIRED[0])
		DirAccess.make_dir_recursive_absolute(png.get_base_dir())
		Image.create_empty(4, 4, false, Image.FORMAT_RGBA8).save_png(png)
	var songs := _dir()
	var tja := songs.path_join("S/s.tja")  # 單獨跑要掃 Songs/ 底下的資料夾
	DirAccess.make_dir_recursive_absolute(tja.get_base_dir())
	var f := FileAccess.open(tja, FileAccess.WRITE)
	f.store_string(TJA)
	f.close()
	WavFixture.write(songs.path_join("S/song.wav"))
	var parent := _dir().path_join("builtin")
	SkinPick.builtin_enabled = true
	SkinPick.builtin_parent = parent
	var old := {}
	for k in ["TAIKO_SKINS", "TAIKO_SONGS"]:
		old[k] = OS.get_environment(k)
	OS.set_environment("TAIKO_SKINS", skins)
	OS.set_environment("TAIKO_SONGS", songs)
	var m := LogMain.new()
	m.hosted = hosted
	if hosted:
		m.request = {"tja": tja, "course": "oni"}
	watch_signals(m)
	add_child_autofree(m)
	for k in old:
		if old[k].is_empty():
			OS.unset_environment(k)
		else:
			OS.set_environment(k, old[k])
	return [m, parent]


func _wait_session(m: Node) -> void:
	var frames := 0
	while m.session == null and frames < 60:
		await get_tree().process_frame
		frames += 1


func test_no_player_skin_with_builtin_starts_a_run_without_missing_warning() -> void:
	var r := _ready_with_builtin(true)
	var m: LogMain = r[0]
	await _wait_session(m)
	assert_not_null(m.session, "內建皮膚開得了局")
	assert_eq(m._skin_warning, "", "內建皮膚不顯示「皮膚缺 N 項」")
	assert_true(DirAccess.dir_exists_absolute(String(r[1]).path_join("Default")), "真的展開了內建皮膚")
	assert_eq(m.lines, [], "hosted：AppMain 已經印過 skin: builtin，這裡不再印")


func test_standalone_play_with_builtin_logs_skin_builtin_once() -> void:
	var r := _ready_with_builtin(false)
	var m: LogMain = r[0]
	await _wait_session(m)
	assert_not_null(m.session)
	assert_eq(m._skin_warning, "")
	assert_eq(m.lines, ["skin: builtin"])


func test_player_skin_still_reports_missing_items() -> void:
	# 玩家皮膚的「皮膚缺 N 項」：只有 REQUIRED 的第一項 → 其餘都缺
	var r := _ready_with_builtin(true, true)
	var m: LogMain = r[0]
	await _wait_session(m)
	assert_not_null(m.session)
	assert_true(m._skin_warning.begins_with("皮膚缺 "), "玩家皮膚照舊報缺項：%s" % m._skin_warning)
	assert_eq(m.lines, [])
	assert_false(DirAccess.dir_exists_absolute(r[1]), "有玩家皮膚：內建的資料夾連建都不建")


func test_hosted_request_with_unextractable_builtin_still_leaves_no_skin() -> void:
	var blocker := _dir().path_join("blocker")
	var f := FileAccess.open(blocker, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	var skins := _dir()
	var old := OS.get_environment("TAIKO_SKINS")
	OS.set_environment("TAIKO_SKINS", skins)
	SkinPick.builtin_enabled = true
	SkinPick.builtin_parent = blocker  # 上層是個檔案：展不開
	var m := LogMain.new()
	m.hosted = true
	m.request = {"tja": "/x/s.tja", "course": "oni"}
	watch_signals(m)
	add_child_autofree(m)
	if old.is_empty():
		OS.unset_environment("TAIKO_SKINS")
	else:
		OS.set_environment("TAIKO_SKINS", old)
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(m, "left", ["この譜面はプレイできません（スキンが見つかりません）"])
	assert_engine_error_count(1)  # BuiltinSkin 在檔案底下建資料夾時引擎自己印的
	assert_eq(_warnings_with("內建皮膚展不開"), 1, "BuiltinSkin 的那一條")
	assert_eq(_warnings_with("找不到皮膚"), 1, "今天的退路照舊")
	assert_eq(m.lines, [])


# ---- play.json 的 record：正式局結束寫 records/<stamp>-<course>.replay.json／.result.json ----

const STAMP := "20261208-210000"


## 開著 record 的一局：session.record 設好、tja 檔名與接線（run_ended → _on_run_ended）都照 _ready()
func _recording_main(with_record := true, tja := TJA) -> Main:
	var m := _main(KEY, tja)
	if with_record:
		m.session.record = RunRecord.new()
	m._tja_path = "/songs/some dir/chart.tja"
	var skin := _skin()
	m.session.run_ended.connect(m._on_run_ended.bind(skin))
	return m


## 每顆打擊音符準時打一下，再推到這一局結束（run_ended 同步呼叫 _on_run_ended）
func _play_out(m: Main) -> void:
	var s := m.session
	for n in s.judge.playlist.notes:
		if n.type >= 1 and n.type <= 4:
			s.tick_at(n.time)
			s.press_at(0, n.type == 2 or n.type == 4, n.time)
	var t: float = s.judge.playlist.notes[-1].time
	while not s._finished and t < s.duration() + 30.0:
		t += 1.0 / 60.0
		s.tick_at(t)
	assert_true(s._finished, "前提：推到這一局結束")


func _record_files() -> PackedStringArray:
	var out := PackedStringArray()
	var d := _files.path_join("records")
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d):
			out.append(f)
	out.sort()
	return out


func _json(path: String) -> Dictionary:
	var j := JSON.new()
	assert_eq(j.parse(FileAccess.get_file_as_string(path)), OK, path)
	return j.data


func test_formal_run_with_record_writes_two_files() -> void:
	var m := _recording_main()
	_play_out(m)
	var files := _record_files()
	assert_eq(files.size(), 2, "一個 replay、一個 result")
	assert_true(files[0].ends_with("-oni.replay.json") and files[1].ends_with("-oni.result.json"), "排序後 replay 在前")
	var stem := files[0].trim_suffix(".replay.json").trim_suffix(".result.json")
	assert_true(stem.is_valid_filename() and stem.length() == "yyyymmdd-hhmmss-oni".length(), "檔名 <yyyymmdd-hhmmss>-<course>：" + stem)
	var base := _files.path_join("records").path_join(stem)
	var r := Replay.load_file(base + ".replay.json")
	assert_not_null(r, "Replay 讀得回去")
	var rd := _json(base + ".replay.json")
	assert_eq(rd["chart"], "chart.tja", "只有檔名，不帶資料夾")
	assert_eq(rd["course"], "oni")
	assert_true(rd["sets"].has("upper"), "演奏畫面的背景組有帶進去")
	assert_eq(rd["presses"].size(), 8, "presses 有進檔（沒有它重播會退回推導）")
	var shown: ResultData = m._result._data
	var back := ResultData.from_dict(_json(base + ".result.json"))
	assert_eq(back.score, shown.score, "成績檔的分數＝成績畫面那份")
	assert_gt(back.score, 0)
	assert_eq([back.kind, back.result], [shown.kind, shown.result])


func test_auto_run_with_record_writes_nothing() -> void:
	var m := _recording_main()
	m.session.set_auto(true)
	_play_out(m)
	assert_eq(m.session.run_kind(), &"auto", "前提：自動局")
	assert_eq(_record_files(), PackedStringArray(), "沒有檔")
	assert_false(DirAccess.dir_exists_absolute(_files.path_join("records")), "連資料夾都不建")
	assert_not_null(m._result, "成績畫面照常")


func test_practice_run_with_record_writes_nothing() -> void:
	var m := _recording_main()
	m.session.seek_to(1.0)  # 跳過前面的音符 → 練習局
	_play_out(m)
	assert_eq(m.session.run_kind(), &"practice")
	assert_eq(_record_files(), PackedStringArray())


## 一局中任何時候按過暫停，pause() 把 judge.practice 設成 true → 這一局是練習局（不是正式局），所以不寫
func test_paused_then_resumed_run_with_record_writes_nothing() -> void:
	var m := _recording_main()
	var s := m.session
	s.tick_at(s.start_time + 0.2)
	s.pause()
	s.resume()
	_play_out(m)
	assert_ne(s.run_kind(), &"formal", "暫停過的局不是正式局")
	assert_eq(s.run_kind(), &"practice")
	assert_eq(_record_files(), PackedStringArray(), "沒有檔")
	assert_false(DirAccess.dir_exists_absolute(_files.path_join("records")))


## 最後一顆之後才暫停：繼續不走 seek（_resume_show），所以只剩 pause() 自己把這一局變成練習局
func test_paused_after_last_note_then_resumed_run_with_record_writes_nothing() -> void:
	var m := _recording_main()
	var s := m.session
	for n in s.judge.playlist.notes:
		if n.type >= 1 and n.type <= 4:
			s.tick_at(n.time)
			s.press_at(0, n.type == 2 or n.type == 4, n.time)
	# 演出開始前的預備段、已經過了 resume() 不 seek 的門檻、結果還沒查：這時暫停
	var t: float = s._show_start - EndShow.START_DELAY + Rules.windows("oni")[2] + 0.05
	s.tick_at(t)
	assert_eq(s.end_result(), &"", "前提：結果還沒查")
	var u := Time.get_ticks_usec()
	s.clock.start(t, u)
	s.clock.stop(u)
	s.pause()
	s.resume()
	assert_false(s._skipped_notes, "前提：沒有 seek（走 _resume_show）")
	_play_out(m)
	assert_eq(s.run_kind(), &"practice")
	assert_eq(_record_files(), PackedStringArray())


func test_no_record_flag_writes_nothing() -> void:
	var m := _recording_main(false)
	assert_null(m.session.record, "沒開 record：不配置")
	_play_out(m)
	assert_eq(m.session.run_kind(), &"formal")
	assert_false(DirAccess.dir_exists_absolute(_files.path_join("records")), "不建資料夾、不寫檔")
	assert_eq(_records().keys(), [KEY], "成績照常")


func test_unwritable_records_dir_only_warns() -> void:
	var f := FileAccess.open(_files.path_join("records"), FileAccess.WRITE)  # 同名的「檔案」擋住資料夾
	f.store_string("x")
	f.close()
	var m := _recording_main()
	_play_out(m)
	assert_eq(_warnings_with("record 寫不進去"), 1)
	assert_not_null(m._result, "成績畫面照常建立")
	assert_eq(_records().keys(), [KEY], "成績照常存")
	assert_eq(int(_records()[KEY]["plays"]), 1)


func test_record_paths_avoid_existing_files() -> void:
	var dir := _files.path_join("rp")
	DirAccess.make_dir_recursive_absolute(dir)
	assert_eq(PlayMainScript.record_paths(dir, STAMP, "oni"),
		PackedStringArray([dir + "/20261208-210000-oni.replay.json", dir + "/20261208-210000-oni.result.json"]), "沒有衝突用原名")
	var f := FileAccess.open(dir + "/20261208-210000-oni.replay.json", FileAccess.WRITE)
	f.close()
	assert_eq(PlayMainScript.record_paths(dir, STAMP, "oni"),
		PackedStringArray([dir + "/20261208-210000-oni-2.replay.json", dir + "/20261208-210000-oni-2.result.json"]))
	f = FileAccess.open(dir + "/20261208-210000-oni-2.result.json", FileAccess.WRITE)  # 只有 result 撞也算
	f.close()
	assert_eq(PlayMainScript.record_paths(dir, STAMP, "oni")[0], dir + "/20261208-210000-oni-3.replay.json")


func test_write_record_uses_the_given_stamp_and_current_offset() -> void:
	var m := _recording_main()
	_play_out(m)
	var data: ResultData = m._result._data
	m.session.clock.user_offset = 0.01234  # 12.34 ms
	m._write_record(data, STAMP)
	var base := _files.path_join("records/20261208-210000-oni")
	assert_true(FileAccess.file_exists(base + ".replay.json"))
	assert_true(FileAccess.file_exists(base + ".result.json"))
	assert_eq(_json(base + ".replay.json")["audio_offset_ms"], 12.34)
	m._write_record(data, STAMP)
	assert_true(FileAccess.file_exists(_files.path_join("records/20261208-210000-oni-2.replay.json")), "第二次不覆蓋")


func test_store_checked_counts_utf8_bytes_and_reports_open_failure() -> void:
	var path := _files.path_join("x.json")
	assert_eq(PlayMainScript._store_checked(path, "héllo"), "", "UTF-8 位元組數（6）對得上")
	assert_eq(FileAccess.get_file_as_string(path), "héllo")
	assert_ne(PlayMainScript._store_checked(_files.path_join("no/such/dir/x.json"), "a"), "", "開不了檔")


## 真的 _ready()（皮膚資料夾是空的、曲子是行內 TJA＋夾具音檔）：record 鍵決定 session.record 有沒有配置
func _ready_session(cfg: Dictionary) -> PlaySession:
	var root := _dir()
	var songs := root.path_join("Songs")
	var skins := root.path_join("Skins")
	DirAccess.make_dir_recursive_absolute(skins.path_join("plain"))
	DirAccess.make_dir_recursive_absolute(songs.path_join("a"))
	WavFixture.write(songs.path_join("a/song.wav"), LONG_SAMPLES)
	var f := FileAccess.open(songs.path_join("a/s.tja"), FileAccess.WRITE)
	f.store_string(TJA)
	f.close()
	var saved := [OS.get_environment("TAIKO_SONGS"), OS.get_environment("TAIKO_SKINS")]
	OS.set_environment("TAIKO_SONGS", songs)
	OS.set_environment("TAIKO_SKINS", skins)
	var m := PlayMainScript.new()
	m.hosted = true
	m.preset_cfg = cfg
	m.request = {"tja": songs.path_join("a/s.tja"), "course": "oni"}
	add_child_autofree(m)
	for i in 2:
		OS.set_environment(["TAIKO_SONGS", "TAIKO_SKINS"][i], saved[i]) if not saved[i].is_empty() else OS.unset_environment(["TAIKO_SONGS", "TAIKO_SKINS"][i])
	return m.session


func test_ready_configures_record_only_when_play_json_asks() -> void:
	var on := _ready_session({"record": true})
	assert_not_null(on, "前提：真的開起來了")
	assert_not_null(on.record, "record: true → 每一局的 session 有 RunRecord")
	var off := _ready_session({})
	assert_not_null(off, "前提：真的開起來了")
	assert_null(off.record, "沒開 → 不配置")
	var falsy := _ready_session({"record": false})
	assert_not_null(falsy)
	assert_null(falsy.record)


func test_size_problem_reports_a_short_file() -> void:
	var path := _files.path_join("short.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("abc")
	f.close()
	assert_eq(PlayMainScript._size_problem(path, 3), "", "大小對")
	assert_ne(PlayMainScript._size_problem(path, 5), "", "寫出 5、讀回 3 → 失敗")
	assert_ne(PlayMainScript._size_problem(_files.path_join("missing.json"), 1), "", "檔根本沒出現")


## 前兩小節之後的分岐（p,50,100；第二小節是結算點）：全良打下來換到 M
const BRANCH_TJA := "TITLE:分岐\nWAVE:song.wav\nBPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n1111,\n#BRANCHSTART p,50,100\n#N\n1111,\n#E\n1111,\n#M\n11111111,\n#BRANCHEND\n#END\n"


## 照時間往前推，目前路線上的每顆咚準時打；路線在途中換掉也跟得上（不能先抄一份音符再打）
func _play_by_clock(s: PlaySession) -> void:
	var t := s.start_time
	var done := {}
	while not s._finished and t < s.duration() + 30.0:
		var nxt := t + 1.0 / 60.0
		for n in s.judge.playlist.notes.duplicate():
			if n.type == 1 and n.time > t and n.time <= nxt and not done.has(n.time):
				done[n.time] = true
				s.tick_at(n.time)
				s.press_at(0, false, n.time)
		s.tick_at(nxt)
		t = nxt
	assert_true(s._finished, "前提：推到這一局結束")


func test_branch_switched_run_still_writes_but_warns() -> void:
	var m := _recording_main(true, BRANCH_TJA)
	_play_by_clock(m.session)
	assert_eq(m.session.run_kind(), &"formal", "前提：仍是正式局")
	assert_eq(m.session.judge.playlist.path_at(100.0), "M", "前提：分岐點換到 M")
	assert_eq(_warnings_with("換過線"), 1)
	assert_eq(_record_files().size(), 2, "檔照寫")


func test_run_without_branch_switch_does_not_warn() -> void:
	var m := _recording_main(true)
	_play_out(m)
	assert_eq(_record_files().size(), 2)
	assert_eq(_warnings_with("換過線"), 0)


## 含黃條與氣球、結尾有一小節密集同色的譜面；前面的打擊音符每 8 顆一輪：良、良（晚 10ms）、可（晚 60ms）、漏打、打錯顏色、可（早 60ms）、打中即不可（晚 90ms）、良
const MIXED_TJA := "TITLE:Mixed\nBPM:120\nWAVE:song.wav\nOFFSET:0\nCOURSE:Oni\nLEVEL:5\nBALLOON:4\n#START\n1212,\n2121,\n5008,\n1122,\n7008,\n2211,\n1212,\n2121,\n#BPMCHANGE 160\n1111111111111111,\n#END\n"
const DENSE_FROM := 16.0  # 前面八小節（BPM 120）之後是同色十六分連打：間隔小於不可窗，第 3 顆晚打 90ms 會打中即不可、還吃掉旁邊那顆


func _mixed_events(s: PlaySession) -> Array:
	var ev: Array = []
	var k := 0
	var dense := 0
	for n in s.judge.playlist.notes:
		var outer := n.type == 2 or n.type == 4
		if n.type == 1 and n.time >= DENSE_FROM - 0.001:
			ev.append([n.time + (0.09 if dense == 2 else 0.0), false])
			dense += 1
		elif n.type >= 1 and n.type <= 4:
			match k % 8:
				0, 7: ev.append([n.time, outer])
				1: ev.append([n.time + 0.01, outer])
				2: ev.append([n.time + 0.06, outer])
				4: ev.append([n.time, not outer])
				5: ev.append([n.time - 0.06, outer])
				6: ev.append([n.time + 0.09, outer])
			k += 1
		elif n.type == 5 or n.type == 6:
			for j in 5:
				ev.append([n.time + 0.05 + j * 0.07, j == 2])
		else:
			for j in Rules.balloon_need(n):
				ev.append([n.time + 0.05 + j * 0.02, false])
	ev.append([s.start_time + 0.5, false])  # 空打
	ev.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ev


func test_written_replay_file_replays_to_the_written_result() -> void:
	var m := _recording_main(true, MIXED_TJA)
	var s := m.session
	var ev := _mixed_events(s)
	for e: Array in ev:
		s.tick_at(e[0])
		s.press_at(0, e[1], e[0])
	var t: float = ev[-1][0]
	while not s._finished and t < s.duration() + 30.0:
		t += 0.1
		s.tick_at(t)
	assert_true(s._finished, "前提：推到這一局結束")
	var sum := s.judge.summary()
	assert_gt(sum.good, 0, "前提：有良")
	assert_gt(sum.ok, 0, "前提：有可")
	assert_gt(sum.bad, 0, "前提：有不可")
	assert_gt(sum.roll_hits, 0, "前提：有連打")
	var files := _record_files()
	assert_eq(files.size(), 2)
	var base := _files.path_join("records").path_join(files[0].trim_suffix(".replay.json"))
	var r := Replay.load_file(base + ".replay.json")
	assert_not_null(r, "寫出的檔 Replay 讀得回去")
	if r == null:
		return
	var written := ResultData.from_dict(_json(base + ".result.json"))
	var b := PlaySession.new()
	add_child_autofree(b)
	assert_eq(b.start(TjaParser.parse(MIXED_TJA), "oni", _dir(), SkinLoader.new("/nonexistent-skin"), true), OK)
	assert_eq(r.validate(b.judge.playlist), "")
	b.replay = r
	var rt := b.start_time
	while not b._finished and rt < b.duration() + 30.0:
		rt += 1.0 / 60.0
		b.tick_at(rt)
	assert_true(b._finished, "前提：重播推到結束")
	var rs := b.judge.summary()
	assert_eq(rs.score, written.score)
	assert_eq(rs.good, written.good)
	assert_eq(rs.ok, written.ok)
	assert_eq(rs.bad, written.bad)
	assert_eq(rs.roll_hits, written.roll_hits)
	assert_eq(rs.max_combo, written.max_combo)
	assert_almost_eq(rs.gauge, written.gauge, 0.001)


func test_run_with_time_going_backwards_still_writes_but_warns() -> void:
	var m := _recording_main()
	var s := m.session
	_play_out(m)  # 先正常打完一局（不警告）
	assert_eq(_warnings_with("回跳"), 0)
	s.record.add(5.0, Judge.DON, 0)
	s.record.add(4.9, Judge.DON, 0)  # 後一下比前一下早 0.1 秒
	m._write_record(m._result._data, STAMP)
	assert_eq(_warnings_with("回跳"), 1)
	assert_eq(_warnings_with("1 次"), 1, "訊息帶回跳次數")
	assert_true(FileAccess.file_exists(_files.path_join("records/20261208-210000-oni.replay.json")), "檔照寫")


func test_failed_write_leaves_no_half_set_of_files() -> void:
	var m := _recording_main()
	_play_out(m)
	var data: ResultData = m._result._data
	var before := _record_files()
	var dir := _files.path_join("records")
	DirAccess.make_dir_recursive_absolute(dir.path_join("20261208-210000-oni.result.json"))  # result 的位置被同名資料夾佔住
	m._write_record(data, STAMP)
	assert_eq(_warnings_with("record 寫不進去"), 1)
	assert_false(FileAccess.file_exists(dir.path_join("20261208-210000-oni.replay.json")), "先寫好的 replay 也清掉")
	assert_eq(_record_files(), before, "records/ 底下的檔跟失敗前一樣")
	assert_not_null(m._result, "成績畫面照常")
