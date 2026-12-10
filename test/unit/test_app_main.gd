extends GutTest

# AppMain（主場景）的接線：掃描 → 選曲 ↔ 演奏、返回鍵。
# 子類別不叫 _start()（_ready 換成空的），測試自己叫、自己推 _process；演奏節點換成假的 PlayMain（_ready 空的、back() 記次數），
# 其餘（_play 的記帳、left／chosen 的 CONNECT_DEFERRED、free）都是真的。
# 路徑：SongLibrary.cache_path、Settings.path、ScoreStore.path、TAIKO_FILES／TAIKO_SONGS／TAIKO_SKINS 一律指到暫存，不碰真的使用者資料。

const DT := 1.0 / 60.0
## 測試的比對執行緒最多停多久（取消沒接上時測試不會卡死，只會紅）
const HOLD_MSEC := 3000


## 假的演奏節點：真的 left 訊號與 hosted／preset_cfg／request，不開局
class FakePlay extends "res://src/play/play_main.gd":
	var backs := 0

	func _ready() -> void:
		pass

	func back() -> bool:
		backs += 1
		return true


## 背景比對用：begin 開頭先停著，直到 Main.hold 變 false、被取消、或 HOLD_MSEC 到（取消沒接上時測試不會卡死，只會紅）
class HoldLib extends SongLibrary:
	var main: WeakRef = null

	func begin(songs_root: String) -> void:
		var t0 := Time.get_ticks_msec()
		var m: Object = main.get_ref()
		while m != null and m.hold and not cancelled and Time.get_ticks_msec() - t0 < HOLD_MSEC:
			m.held = true
			OS.delay_msec(1)
		super(songs_root)


## 匯入用：每寫完一個檔（_file_done）就停著，直到 Main.hold_import 變 false、被取消（hold_through_cancel 時不算）、或 HOLD_MSEC 到
class HoldImporter extends ZipImporter:
	var main: WeakRef = null

	func _file_done(_dst: String) -> void:
		var t0 := Time.get_ticks_msec()
		var m: Object = main.get_ref()
		while m != null and m.hold_import and (not cancelled or m.hold_through_cancel) and Time.get_ticks_msec() - t0 < HOLD_MSEC:
			m.import_held = true
			OS.delay_msec(1)


## 匯入用：空間永遠不夠（ZipImporter._space_left 測試縫）
class NoSpaceImporter extends ZipImporter:
	func _space_left(_dir: String) -> int:
		return 0


## 選曲畫面的假返回：回 ret
class FakeSelect extends SongSelect:
	var ret := true
	var backs := 0

	func back() -> bool:
		backs += 1
		return ret


## _play／_show_select 可以只記呼叫（record_*）；預設走真的
class Main extends AppMain:
	var record_play := false
	var record_select := false
	var plays: Array = []      # [request, cfg]
	var selects: Array = []    # message
	var made: Array = []       # 建過的 FakePlay
	var quits := 0
	var on_show_select := Callable()   # 有給就在 _show_select 一開頭叫（看那一刻的狀態）
	var on_make_play := Callable()     # 有給就在 _make_play 一開頭叫（演奏節點進樹之前）
	var lines: Array[String] = []      # _log 的每一行
	var hold := false                  # true：背景比對停在 begin 開頭（HoldLib），等到 hold 變 false 或被取消
	var held := false                  # 比對執行緒已經停在開頭了
	var zips := ""                     # 非空：_open_picker 不開選擇器，直接當選了這幾包（| 分隔）；空：走真的 _open_picker
	var hold_import := false           # true：_new_importer 給 HoldImporter，每寫完一個檔停著
	var hold_through_cancel := false   # true：HoldImporter 被取消也不放，等 hold_import 變 false
	var import_held := false           # 匯入執行緒已經停在某個檔之後了
	var no_space := false              # true：_new_importer 給 NoSpaceImporter
	var silent_picker := false         # true：_open_picker 什麼都不做（Android：選擇器沒開起來、永遠不回呼）
	var picker_opens := 0              # _open_picker 被叫的次數
	var now := -1                      # ≥0：_now_msec 回這個值（毫秒）；-1：真的時間

	func _log(line: String) -> void:
		lines.append(line)
		super(line)

	func _new_verify_lib() -> SongLibrary:
		var v := HoldLib.new()
		v.main = weakref(self)
		return v

	func _open_picker() -> void:
		picker_opens += 1
		if silent_picker:
			return
		if zips.is_empty():
			super()
		else:
			_on_picked(true, zips.split("|"), 0)

	func _new_importer() -> ZipImporter:
		if no_space:
			return NoSpaceImporter.new()
		if not hold_import:
			return super()
		var z := HoldImporter.new()
		z.main = weakref(self)
		return z

	func _now_msec() -> int:
		return now if now >= 0 else super()

	func lines_with(prefix: String) -> Array[String]:
		return lines.filter(func(l: String) -> bool: return l.begins_with(prefix))

	func _ready() -> void:
		pass

	func _play(request: Dictionary, cfg: Dictionary) -> void:
		plays.append([request, cfg])
		if not record_play:
			super(request, cfg)

	func _show_select(message: String) -> void:
		if on_show_select.is_valid():
			on_show_select.call()
		selects.append(message)
		if not record_select:
			super(message)

	func _make_play() -> Node:
		if on_make_play.is_valid():
			on_make_play.call()
		var p := FakePlay.new()
		made.append(p)
		return p

	func _quit() -> void:
		quits += 1


var _tmp := ""
var _songs := ""
var _saved := {}
var _env := {}
var _was_builtin_enabled := true  # SkinPick 的 static：每個測試進場時記住、離場還原
var _was_builtin_parent := ""


func before_each() -> void:
	_was_builtin_enabled = SkinPick.builtin_enabled
	_was_builtin_parent = SkinPick.builtin_parent
	SkinPick.builtin_enabled = false  # 預設不展開內建（不靠環境變數）；要測內建的自己打開
	_tmp = OS.get_user_data_dir().path_join("test_app_main_%d" % Time.get_ticks_usec())
	_songs = _tmp.path_join("Songs")
	DirAccess.make_dir_recursive_absolute(_songs)
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("files"))
	_saved = {"cache": SongLibrary.cache_path, "settings": Settings.path, "scores": ScoreStore.path}
	SongLibrary.cache_path = _tmp.path_join("index.json")
	Settings.path = _tmp.path_join("settings.json")
	ScoreStore.path = _tmp.path_join("scores.json")
	_env = {}
	for k in ["TAIKO_FILES", "TAIKO_SONGS", "TAIKO_SKINS", AppMain.IMPORT_ENV]:
		_env[k] = OS.get_environment(k)
	OS.unset_environment(AppMain.IMPORT_ENV)   # 開發者的 shell 剛好設了它時，測試不真的去匯入那些 zip
	OS.set_environment("TAIKO_FILES", _tmp.path_join("files"))
	OS.set_environment("TAIKO_SONGS", _songs)
	OS.set_environment("TAIKO_SKINS", _tmp.path_join("Skins"))  # 不存在：選曲畫面走 plain


func after_each() -> void:
	SkinPick.builtin_enabled = _was_builtin_enabled
	SkinPick.builtin_parent = _was_builtin_parent
	SongLibrary.cache_path = _saved["cache"]
	Settings.path = _saved["settings"]
	ScoreStore.path = _saved["scores"]
	for k in _env:
		if _env[k].is_empty():
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	WavFixture.rm_rf(_tmp)


func _put(rel: String, text: String) -> void:
	var path := _songs.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _tja(rel: String, title := "T") -> void:
	_put(rel, "TITLE:%s\nWAVE:a.ogg\nCOURSE:Oni\nLEVEL:8\n#START\n1,\n#END\n" % title)


func _main() -> Main:
	var m := Main.new()
	add_child_autofree(m)
	m.set_process(false)
	return m


## 推幀直到掃描結束（最多 n 幀）；回推了幾幀
func _frames_until_scanned(m: Main, n := 200) -> int:
	for i in n:
		if not m.scanning():
			return i
		m._process(DT)
	return n


func test_left_from_selected_song_returns_to_select_with_message() -> void:
	var m := _main()
	m.record_select = true
	m._play({"tja": "/x/s.tja", "course": "oni"}, {})
	assert_eq(m.made.size(), 1)
	var p: FakePlay = m.made[0]
	assert_true(p.hosted, "進樹前已設 hosted")
	assert_eq(p.request, {"tja": "/x/s.tja", "course": "oni"})
	assert_eq(p.get_parent(), m)
	m._on_left("x")
	assert_eq(m.selects, ["x"], "_show_select(\"x\") 一次")
	assert_eq(m.plays.size(), 1, "沒有再開一局")
	assert_false(is_instance_valid(p), "演奏節點已 free")
	assert_null(m.play_node)


func test_left_from_direct_play_scans_then_selects() -> void:
	# play.json 只用一次：直進的局離開（打完、放棄、開不起來）→ 不再開一局，照一般啟動：沒掃過就掃，掃完 _show_select(message)
	_tja("a.tja")
	var m := _main()
	m.record_select = true
	m._play({}, {"auto": true})
	var p: FakePlay = m.made[0]
	assert_eq(p.preset_cfg, {"auto": true}, "play.json 整份交給 PlayMain")
	assert_eq(p.request, {})
	m._on_left("x")
	assert_false(is_instance_valid(p))
	assert_null(m.play_node)
	assert_eq(m.plays.size(), 1, "不重開")
	assert_true(m.scanning(), "曲庫沒掃過 → 掃")
	assert_eq(m.selects, [], "掃完才出選曲")
	_frames_until_scanned(m)
	assert_eq(m.selects, ["x"], "掃完 _show_select(\"x\") 一次")
	assert_eq(m.lib.songs.size(), 1)
	for i in 3:
		m._process(DT)
	assert_eq(m.selects, ["x"])
	assert_eq(m.plays.size(), 1)


func test_left_from_direct_after_scan_selects_without_rescan() -> void:
	var m := _main()
	m.record_select = true
	m._start()
	_frames_until_scanned(m)
	assert_eq(m.selects, [""])
	m._play({}, {})
	m._on_left("y")
	assert_false(m.scanning(), "掃過了 → 不重掃")
	assert_eq(m.selects, ["", "y"])
	assert_eq(m.plays.size(), 1)


func test_after_direct_play_back_at_genre_layer_quits() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "S")
	var m := _main()
	m._play({}, {"auto": true})
	m.made[0].left.emit("")
	await get_tree().process_frame
	_frames_until_scanned(m)
	assert_not_null(m.screen, "回到選曲（不是再開一局）")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	m.back()
	assert_eq(m.quits, 1, "曲種層按返回 → quit")
	assert_eq(m.plays.size(), 1)
	assert_engine_error_count(0)


func test_chosen_frees_select_synchronously_before_play_enters() -> void:
	_tja("a.tja")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	var sel: SongSelect = m.screen
	var seen := []
	var sid := sel.get_instance_id()  # lambda 不抓節點本身（free 之後引擎會報 capture 被釋放）
	m.on_make_play = func() -> void: seen.append([is_instance_id_valid(sid), m.screen == null])
	m._on_chosen(m.lib.songs[0], "oni")
	assert_false(is_instance_valid(sel), "_on_chosen 返回時選曲畫面已 free（不是 queue_free）")
	assert_eq(seen, [[false, true]], "建演奏節點之前選曲畫面已經不在")


func test_left_frees_play_synchronously_before_select_built() -> void:
	var m := _main()
	m.record_select = true
	m._play({"tja": "/x/s.tja", "course": "oni"}, {})
	var p: FakePlay = m.made[0]
	var seen := []
	var pid := p.get_instance_id()
	m.on_show_select = func() -> void: seen.append([is_instance_id_valid(pid), m.play_node == null])
	m._on_left("")
	assert_false(is_instance_valid(p), "_on_left 返回時演奏節點已 free（不是 queue_free）")
	assert_eq(seen, [[false, true]], "建選曲畫面之前演奏節點已經不在")


func test_back_between_chosen_and_its_handler_does_nothing() -> void:
	# chosen 已發、延後的 handler 還沒跑的那一刻按返回：不可退一層（不然譜面照開、回來時模型上移了一層）
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "S")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_true(m.model.open_box(m.model.box_ids()[0]))
	m.screen.refresh()
	var song: int = m.model.song_ids()[0]
	m.screen.chosen.emit(m.lib.songs[song], "oni")
	m.back()
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "模型沒退層")
	assert_eq(m.quits, 0)
	await get_tree().process_frame
	assert_eq(m.plays.size(), 1, "譜面照開")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS)


func test_left_signal_is_wired_deferred() -> void:
	# 真的從演奏節點發 left：接收端延後（不在發訊號的節點自己的堆疊裡 free 它）
	var m := _main()
	m.record_select = true
	m._play({"tja": "/x/s.tja", "course": "oni"}, {})
	var p: FakePlay = m.made[0]
	p.left.emit("この譜面はプレイできません（x）")
	assert_eq(m.selects, [], "同步時還沒處理（CONNECT_DEFERRED）")
	assert_true(is_instance_valid(p))
	await get_tree().process_frame
	assert_eq(m.selects, ["この譜面はプレイできません（x）"], "訊息原樣交給 _show_select")
	assert_false(is_instance_valid(p))
	assert_engine_error_count(0)


func test_chosen_frees_select_then_plays_that_chart_without_holding_skin() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "S")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_eq(m.selects, [""])
	var sel: SongSelect = m.screen
	assert_not_null(sel)
	assert_eq(sel.get_parent(), m)
	var skin_ref: WeakRef = weakref(sel._skin)
	assert_not_null(skin_ref.get_ref())
	var song: Dictionary = m.lib.songs[0]
	sel.chosen.emit(song, "oni")
	assert_true(is_instance_valid(sel), "同步時還沒處理（CONNECT_DEFERRED）")
	await get_tree().process_frame
	assert_false(is_instance_valid(sel), "選曲畫面已 free")
	assert_null(m.screen)
	assert_eq(m.plays, [[{"tja": _songs.path_join("A/s.tja"), "course": "oni"}, {}]])
	assert_eq(m.made.size(), 1)
	assert_eq(m.made[0].request, {"tja": _songs.path_join("A/s.tja"), "course": "oni"})
	assert_null(skin_ref.get_ref(), "選曲畫面的 SkinLoader 沒人握著（演奏中貼圖不留）")
	assert_engine_error_count(0)


func test_back_to_select_keeps_model_state_and_refreshes_records() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "Sone")
	_tja("A/t.tja", "Stwo")
	_tja("A/u.tja", "Other")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	var model := m.model
	model.set_text("stwo")
	m.screen.refresh()
	assert_eq(model.box, SelectModel.SEARCH_BOX, "前提：搜尋字有東西 → 搜尋箱")
	assert_eq(model.song_ids().size(), 1, "前提：只有 Stwo 符合")
	model.song = model.song_ids()[0]
	var before := {"layer": model.layer, "box": model.box, "song": model.song, "text": model.filter["text"]}
	var song: Dictionary = m.lib.songs[model.song]
	assert_eq(song["title"], "Stwo")
	assert_eq(model.record_of(model.song, "oni"), {}, "前提：還沒有成績")
	m.screen.chosen.emit(song, "oni")
	await get_tree().process_frame
	# 演奏中寫進一筆成績（另一個 ScoreStore 實例，跟 PlayMain 一樣）
	var sm := Judge.Summary.new()
	sm.score = 123456
	assert_true(ScoreStore.load_default().submit(SongLibrary.chart_key(song, "oni"), sm, "2026-11-30"))
	m.made[0].left.emit("")
	await get_tree().process_frame
	assert_eq(m.selects, ["", ""])
	assert_same(m.model, model, "SelectModel 只建一次")
	var after := {"layer": model.layer, "box": model.box, "song": model.song, "text": model.filter["text"]}
	assert_eq(after, before, "層、箱、歌、搜尋字都還在")
	assert_eq(int(model.record_of(model.song, "oni").get("score", 0)), 123456, "回來時讀到新成績（refresh_records）")
	assert_eq(m.screen.model, model)
	assert_engine_error_count(0)


## 開場語音：開 App 第一次的畫面、打完（離開演奏）回來的畫面播；其他重建（換清單等，直接 _show_select）不播
func test_intro_voice_on_first_screen_and_return_from_play_but_not_other_rebuilds() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "Sone")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_true(m.screen.intro_voice, "第一次建的畫面：播開場語音")
	m.screen.chosen.emit(m.lib.songs[0], "oni")
	await get_tree().process_frame
	m.made[0].left.emit("")
	await get_tree().process_frame
	assert_eq(m.selects, ["", ""], "前提：重建了一次")
	assert_true(m.screen.intro_voice, "打完回來的畫面：再播一次")
	var old := m.screen
	m.remove_child(old)
	old.free()
	m._show_select("")   # 換清單等重建：不經演奏
	assert_false(m.screen.intro_voice, "其他重建：不播")


func test_no_player_skin_with_builtin_gives_select_a_real_skin_and_logs_once() -> void:
	SkinPick.builtin_enabled = true
	SkinPick.builtin_parent = _tmp.path_join("builtin")
	_put("A/box.def", "#TITLE:Aaa\n")
	_tja("A/s.tja", "Sone")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_eq(m.screen._skin.root, _tmp.path_join("builtin/Default"), "選曲拿到內建皮膚的根")
	assert_false(m.screen._plain, "選曲畫面真的用皮膚的素材畫（不是色塊 plain）")
	assert_eq(m.lines_with("skin: "), ["skin: builtin"])
	var old := m.screen
	m.remove_child(old)
	old.free()
	m._show_select("")   # 重進選曲：不再印
	assert_eq(m.screen._skin.root, _tmp.path_join("builtin/Default"))
	assert_eq(m.lines_with("skin: "), ["skin: builtin"], "每次啟動只印一次")


func test_player_skin_in_app_leaves_builtin_untouched() -> void:
	SkinPick.builtin_enabled = true
	SkinPick.builtin_parent = _tmp.path_join("builtin")
	# 玩家皮膚要有至少一項必要素材（空資料夾會被跳過）
	var png := _tmp.path_join("Skins/Mine/" + SkinLoader.REQUIRED[0])
	DirAccess.make_dir_recursive_absolute(png.get_base_dir())
	Image.create_empty(4, 4, false, Image.FORMAT_RGBA8).save_png(png)
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_eq(m.screen._skin.root, _tmp.path_join("Skins/Mine"))
	assert_eq(m.lines_with("skin: "), [])
	assert_false(DirAccess.dir_exists_absolute(_tmp.path_join("builtin")))


func test_no_skin_and_builtin_disabled_keeps_plain_with_skins_root() -> void:
	SkinPick.builtin_enabled = false
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_eq(m.screen._skin.root, _tmp.path_join("Skins"), "今天的退路：Skins 根")
	assert_true(m.screen._plain, "選曲走 plain（色塊）")
	assert_eq(m.lines_with("skin: "), [])


func test_select_shows_message_when_coming_back() -> void:
	_tja("a.tja")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	m._play({"tja": "/x/a.tja", "course": "oni"}, {})
	m._on_left("この譜面はプレイできません（x）")
	assert_not_null(m.screen)
	assert_eq(m.screen._msg, "この譜面はプレイできません（x）", "真的 _show_select → show_message")
	var texts := []
	for it in m.screen.current_items():
		texts.append(str(it.get("text", "")))
	assert_has(texts, "この譜面はプレイできません（x）", "畫面上有這一行")


func test_back_at_genre_layer_quits_only_there() -> void:
	var m := _main()
	var fake := FakeSelect.new()
	m.screen = fake
	m.add_child(fake)
	fake.ret = true
	m.back()
	assert_eq(fake.backs, 1)
	assert_eq(m.quits, 0, "畫面吃掉了 → 不 quit")
	fake.ret = false
	m.back()
	assert_eq(fake.backs, 2)
	assert_eq(m.quits, 1, "已在曲種層 → quit")


func test_back_during_play_goes_to_play_node() -> void:
	var m := _main()
	m.record_select = true
	m._play({}, {})
	m.back()
	m.back()
	assert_eq(m.made[0].backs, 2)
	assert_eq(m.quits, 0)


func test_back_while_scanning_quits() -> void:
	_tja("a.tja")
	var m := _main()
	m.record_select = true
	m._start()
	assert_true(m.scanning())
	m.back()
	assert_eq(m.quits, 1)


func test_go_back_notification_calls_back() -> void:
	var m := _main()
	var fake := FakeSelect.new()
	fake.ret = false
	m.screen = fake
	m.add_child(fake)
	m.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(fake.backs, 1)
	assert_eq(m.quits, 1)


func test_esc_on_desktop_calls_back() -> void:
	# 桌面（headless 測試跑在 Linux）：ui_cancel → back()。Android 那半（不認 Esc）沒有測試縫，靠 OS.get_name() 判斷
	assert_ne(OS.get_name(), "Android")
	var m := _main()
	var fake := FakeSelect.new()
	fake.ret = true
	m.screen = fake
	m.add_child(fake)
	var e := InputEventAction.new()
	e.action = "ui_cancel"
	e.pressed = true
	m._unhandled_input(e)
	assert_eq(fake.backs, 1, "Esc → back() → 畫面的 back()")
	var up := InputEventAction.new()
	up.action = "ui_cancel"
	up.pressed = false
	m._unhandled_input(up)
	assert_eq(fake.backs, 1, "放開不算")


func test_scan_progress_then_select() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	for i in 3:
		_tja("A/s%d.tja" % i)
	var m := _main()
	m.record_select = true
	m.scan_budget_usec = 0      # 一幀一個檔
	m.progress_delay_usec = 0   # 不等 0.3 秒就顯示
	m._start()
	assert_true(m.scanning())
	assert_eq(m.selects, [])
	m._process(DT)
	assert_true(m.progress_label().visible, "掃描中顯示進度")
	assert_eq(m.progress_label().text, "曲を読み込み中 1/3")
	var n := _frames_until_scanned(m, 20)
	assert_lt(n, 20, "幾幀之內掃完")
	assert_eq(m.selects, [""], "_show_select 被叫一次")
	assert_false(m.progress_label().visible)
	for i in 5:
		m._process(DT)
	assert_eq(m.selects, [""], "之後不再叫")
	assert_eq(m.lib.songs.size(), 3)


func test_fast_scan_does_not_flash_progress() -> void:
	_tja("a.tja")
	var m := _main()
	m.record_select = true
	m.scan_budget_usec = 0
	_tja("b.tja")
	m._start()
	m._process(DT)   # 還有 1 個沒掃，但不到 0.3 秒
	assert_true(m.scanning())
	assert_false(m.progress_label().visible, "不到 0.3 秒不顯示")
	_frames_until_scanned(m)
	assert_eq(m.selects, [""])


func test_empty_songs_root_reaches_select() -> void:
	WavFixture.rm_rf(_songs)
	var m := _main()
	m._start()
	assert_lt(_frames_until_scanned(m, 10), 10)
	assert_eq(m.selects, [""])
	assert_not_null(m.screen)
	assert_eq(m.model.box_ids(), [])


func test_play_json_goes_direct_without_scan() -> void:
	var f := FileAccess.open(_tmp.path_join("files/play.json"), FileAccess.WRITE)
	f.store_string('{"auto": true, "song": "x"}')
	f.close()
	var m := _main()
	m.record_select = true
	m._start()
	assert_false(m.scanning(), "直進不掃曲庫")
	assert_eq(m.plays, [[{}, {"auto": true, "song": "x"}]])
	assert_false(FileAccess.file_exists(_tmp.path_join("files/play.json")), "play.json 用掉了")


func _write_play_json(text: String) -> void:
	var f := FileAccess.open(_tmp.path_join("files/play.json"), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_play_json_with_only_record_goes_to_select() -> void:
	_tja("a.tja")
	_write_play_json('{"record": true}')
	var m := _main()
	m.record_play = true
	m._start()
	assert_eq(m.plays, [], "沒有直進")
	assert_true(m.scanning(), "走一般的掃曲庫")
	assert_false(FileAccess.file_exists(_tmp.path_join("files/play.json")), "play.json 照樣用掉")


func _warnings_with(text: String) -> int:
	var n := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text(text):
			n += 1
	return n


func test_play_json_record_without_song_warns_about_ignored_keys() -> void:
	_write_play_json('{"record": true, "prev_best": 500000, "course": "hard"}')
	var m := _main()
	m.record_select = true
	m._start()
	assert_true(m.scanning(), "照樣走選曲")
	assert_eq(_warnings_with("prev_best"), 1, "一條 warning、列出被忽略的鍵")
	assert_eq(_warnings_with("course"), 1)
	assert_eq(_warnings_with("忽略"), 1, "只有一條")


func test_play_json_with_only_record_does_not_warn() -> void:
	_write_play_json('{"record": true}')
	var m := _main()
	m.record_select = true
	m._start()
	assert_true(m.scanning())
	assert_eq(_warnings_with("忽略"), 0)
	assert_eq(_warnings_with("play.json"), 0)


func test_record_flag_reaches_plays_started_from_select() -> void:
	_tja("a.tja")
	_write_play_json('{"record": true}')
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	m._on_chosen(m.lib.songs[0], "oni")
	assert_eq(m.made.size(), 1)
	assert_eq(m.made[0].request["course"], "oni", "選曲來的 request")
	assert_eq(m.made[0].preset_cfg, {"record": true})
	m._on_left("")
	m._on_chosen(m.lib.songs[0], "oni")
	assert_eq(m.made.size(), 2)
	assert_eq(m.made[1].preset_cfg, {"record": true}, "每一局都帶")


func test_play_json_with_song_and_record_still_plays_directly() -> void:
	_write_play_json('{"song": "x", "record": true}')
	var m := _main()
	m.record_select = true
	m._start()
	assert_eq(m.plays, [[{}, {"song": "x", "record": true}]])
	assert_false(m.scanning())


func test_play_json_without_record_is_unchanged() -> void:
	_tja("a.tja")
	_write_play_json('{"auto": true}')
	var m := _main()
	m._start()
	assert_eq(m.plays, [[{}, {"auto": true}]], "直進（現有行為）")
	assert_eq(m.made[0].preset_cfg, {"auto": true})
	m._on_left("")
	_frames_until_scanned(m)
	m._on_chosen(m.lib.songs[0], "oni")
	assert_eq(m.made.size(), 2)
	assert_eq(m.made[1].preset_cfg, {}, "選曲來的局沒有 record")


func test_record_flag_does_not_mutate_callers_cfg() -> void:
	var m := _main()
	m.record_select = true
	m._record = true
	var cfg := {"x": 1}
	m._play({"tja": "/x/s.tja", "course": "oni"}, cfg)
	assert_eq(cfg, {"x": 1}, "呼叫端的字典不動")
	assert_eq(m.made[0].preset_cfg, {"x": 1, "record": true})


# ---- 真的 AppMain 帶真的 SongSelect，Esc 走 viewport（push_input：_input → GUI（有焦點的 LineEdit）→ _unhandled_input）----

const CANCEL_SE := "Sound/Cancel.ogg"


func _esc(m: Node) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		k.physical_keycode = KEY_ESCAPE
		k.pressed = pressed
		m.get_viewport().push_input(k)


## 掃完、選曲畫面出現、進第一個箱（曲名層）
func _real_select(open_box := true) -> Main:
	_tja("a.tja", "A")
	_tja("b.tja", "B")
	var m := _main()
	m._start()
	_frames_until_scanned(m)
	assert_not_null(m.screen, "前提：選曲畫面出現")
	if open_box:
		assert_true(m.model.open_box(0))
		m.screen.refresh()
		assert_eq(m.model.layer, SelectModel.Layer.SONGS)
	return m


func _cancels_since(m: Main, n: int) -> int:
	return m.screen.sfx.log.slice(n).filter(func(e: Dictionary) -> bool: return e["rel"] == CANCEL_SE).size()


func test_real_esc_with_search_open_only_closes_the_field() -> void:
	var m := _real_select()
	m.screen.open_search()
	assert_true(m.screen.search_field().has_focus(), "前提：搜尋欄有焦點")
	var n := m.screen.sfx.log.size()
	_esc(m)
	assert_false(m.screen.search_open(), "Esc 關搜尋欄")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "層不變（Esc 沒有再走到 AppMain.back()）")
	assert_eq(m.quits, 0)
	assert_eq(m.screen.sfx.log.size() - n, 1, "只有一個效果")
	assert_eq(_cancels_since(m, n), 1, "關欄的 Cancel 一聲")


func test_real_esc_with_panel_open_only_closes_the_panel() -> void:
	var m := _real_select()
	m.screen.open_panel()
	assert_true(m.screen.panel.visible, "前提：面板開著")
	var n := m.screen.sfx.log.size()
	_esc(m)
	assert_false(m.screen.panel.visible, "Esc 關面板")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "層不變")
	assert_eq(m.quits, 0)
	assert_eq(m.screen.sfx.log.size() - n, 1, "只有一個效果")
	assert_eq(_cancels_since(m, n), 1)


func test_real_esc_at_genre_layer_quits_once() -> void:
	var m := _real_select(false)
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	var n := m.screen.sfx.log.size()
	_esc(m)
	assert_eq(m.quits, 1, "曲種層、什麼都沒開：關 App 一次")
	assert_eq(m.screen.sfx.log.size() - n, 0, "關 App 的返回不出聲")


func test_real_select_button_labels_fit() -> void:
	# AppMain 是先 setup() 再 add_child()：縮字要在進樹之前就量對（plain＝系統字型，「絞り込み」「並び替え」本來會被截）
	# 量的是這台機器的系統字型：字太窄、不必縮的機器上沒有東西可驗 → pending，不靜靜通過；縮字邏輯本身由下一條用確定的字型釘住
	var m := _real_select(false)
	var s := m.screen
	assert_eq(s._font, SkinLoader.system_font(), "前提：皮膚資料夾沒有字型 → SkinLoader 的系統字型")
	var shrunk := 0
	for key: String in ["filter", "sort"]:
		var b: Button = s._ctrls[key]
		var size := b.get_theme_font_size("font_size")
		if s._font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SongSelect.UI_FONT).x > b.size.x - 24.0:
			shrunk += 1
			assert_lt(size, SongSelect.UI_FONT, "%s：縮過" % key)
		assert_lte(s._font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, b.size.x - 24.0, key)
	if shrunk == 0:
		pending("這台機器的系統字型夠窄，兩個鈕的字在 UI_FONT 就放得下，沒有縮字可驗")


func test_select_button_labels_shrink_with_a_fixed_font() -> void:
	# 同一個畫面，字型換成測試自己的確定字型（內建後備字型的複本、不向系統補字）、字換成拉丁字，前提由測試量出來
	var m := _real_select(false)
	var s := m.screen
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	f.allow_system_fallback = false
	s._font = f
	for key: String in ["filter", "sort"]:
		var b: Button = s._ctrls[key]
		b.text = "WWWWWWWWWW"
		assert_gt(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SongSelect.UI_FONT).x, b.size.x - 24.0, "前提：%s 在 UI_FONT 放不下" % key)
		assert_lte(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SongSelect.UI_FONT_MIN).x, b.size.x - 24.0, "前提：%s 縮到最小放得下" % key)
	s._fit_labels()
	for key: String in ["filter", "sort"]:
		var b: Button = s._ctrls[key]
		var size := b.get_theme_font_size("font_size")
		assert_lt(size, SongSelect.UI_FONT, "%s：縮過" % key)
		assert_lte(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, b.size.x - 24.0, "%s：放得下" % key)
		assert_gt(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size + 1).x, b.size.x - 24.0, "%s：只縮到剛好放得下" % key)


# ---- 先信快取：有索引快取就直接進選曲、背景比對、內容有變才重整 ----

## 用一個 SongLibrary 完整掃一次 Songs/，寫出索引快取（上次執行留下的）
func _prime() -> void:
	var l := SongLibrary.new()
	l.begin(_songs)
	while not l.step(1_000_000):
		pass


## 背景比對同步跑完的 AppMain（verify_threaded=false）
func _sync_main() -> Main:
	var m := _main()
	m.verify_threaded = false
	return m


## 推幀直到比對執行緒收掉（每幀之間讓出 1ms；最多 n 幀）
func _frames_until_verified(m: Main, n := 3000) -> void:
	for i in n:
		if m._verify_thread == null:
			return
		m._process(DT)
		OS.delay_msec(1)


## 等比對執行緒真的停在開頭（hold）
func _wait_held(m: Main) -> void:
	for i in HOLD_MSEC:
		if m.held:
			return
		OS.delay_msec(1)


func _two_box_songs() -> void:
	_put("A/box.def", "#TITLE:Aaa\n")
	_put("A/a.ogg", "x")
	_tja("A/s.tja", "Sone")
	_tja("A/t.tja", "Stwo")
	_tja("loose.tja", "Loose")


func test_cached_start_shows_select_in_the_same_call() -> void:
	_two_box_songs()
	_prime()
	var m := _sync_main()
	m._start()
	assert_false(m.scanning(), "不逐幀掃")
	assert_not_null(m.screen, "_start 返回時選曲畫面已經在")
	assert_eq(m.selects, [""])
	assert_eq(m.lib.songs.size(), 3)
	assert_eq(m.lines_with("library: cached songs=3 boxes=2 ms=").size(), 1, str(m.lines))
	assert_eq(m.lines_with("library: songs=").size(), 0, "逐幀掃描那行只在沒快取時印")
	var order := m.lines.map(func(l: String) -> String: return l.get_slice(" ", 0) + " " + l.get_slice(" ", 1))
	assert_lt(order.find("library: cached"), order.find("select: ready"), "cached 行在 select: ready 之前")
	assert_engine_error_count(0)


func test_no_cache_still_scans_frame_by_frame_and_does_not_verify_again() -> void:
	_two_box_songs()
	var m := _sync_main()
	m._start()
	assert_true(m.scanning(), "沒快取 → 逐幀掃描")
	_frames_until_scanned(m)
	assert_not_null(m.screen)
	assert_eq(m.lines_with("library: songs=3 ").size(), 1)
	assert_eq(m.lines_with("library: verify").size(), 0, "逐幀掃描那一輪就算比對過")


func test_verify_same_content_keeps_the_screen() -> void:
	_two_box_songs()
	_prime()
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	for i in 3:
		m._process(DT)
	assert_same(m.screen, s0, "沒重整")
	assert_eq(m.selects, [""])
	var v := m.lines_with("library: verify ")
	assert_eq(v.size(), 1, str(m.lines))
	assert_true(v[0].begins_with("library: verify changed=false scanned=0 ms="), v[0])
	assert_true(v[0].contains(" walk=") and v[0].contains(" check="), v[0])


func test_verify_after_added_tja_rebuilds_once_and_keeps_the_cursor() -> void:
	_two_box_songs()
	Settings.load_default().set_values({SelectModel.KEY_SONG: "loose.tja"})   # 上次打的是別首：游標要照畫面上的，不照設定檔
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	assert_eq(m.lib.songs.size(), 3, "先是快取的清單")
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_true(m.model.open_box(a))
	m.model.song = m.lib.find("A/t.tja")
	s0.refresh()
	m._process(DT)
	assert_ne(m.screen, s0, "重整了")
	assert_false(is_instance_valid(s0), "舊畫面已 free")
	assert_eq(m.lib.songs.size(), 4, "lib 換成比對出來的")
	assert_true(m.lines_with("library: verify changed=true scanned=1 ").size() == 1, str(m.lines))
	assert_eq(m.model.layer, SelectModel.Layer.SONGS)
	assert_eq(m.lib.songs[m.model.song]["path"], "A/t.tja", "游標還在那首")
	assert_eq(m.screen.model, m.model)
	assert_same(m.screen.lib, m.lib)
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)
	var s1 := m.screen
	for i in 3:
		m._process(DT)
	assert_same(m.screen, s1, "只重整一次")
	assert_eq(m.lines_with("library: verify ").size(), 1, "不再比對")
	assert_engine_error_count(0)


func test_verify_after_removed_tja_rebuilds_and_keeps_the_cursor() -> void:
	_two_box_songs()
	_prime()
	DirAccess.remove_absolute(_songs.path_join("A/s.tja"))
	var m := _sync_main()
	m._start()
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_true(m.model.open_box(a))
	m.model.song = m.lib.find("A/t.tja")
	m.screen.refresh()
	var s0 := m.screen
	m._process(DT)
	assert_ne(m.screen, s0)
	assert_eq(m.lib.songs.size(), 2)
	assert_eq(m.lib.find("A/s.tja"), -1)
	assert_eq(m.lib.songs[m.model.song]["path"], "A/t.tja", "游標還在那首")
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)


func test_verify_after_cursor_song_removed_goes_to_genre_layer() -> void:
	_two_box_songs()
	Settings.load_default().set_values({SelectModel.KEY_SONG: "loose.tja"})   # 上次打的是別首：游標要照畫面上的，不照設定檔
	_prime()
	DirAccess.remove_absolute(_songs.path_join("A/t.tja"))
	var m := _sync_main()
	m._start()
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_true(m.model.open_box(a))
	m.model.song = m.lib.find("A/t.tja")
	m.screen.refresh()
	m._process(DT)
	assert_eq(m.lib.songs.size(), 2)
	assert_eq(m.model.layer, SelectModel.Layer.GENRES, "那首不在了 → 曲種層")
	assert_eq(m.model.song, -1)
	assert_eq(m.model.box, m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A"), "曲種層的游標停在原本那個箱")
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)


func test_verify_waits_while_panel_search_courses_or_press_are_open() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	s0.open_panel()
	m._process(DT)
	assert_same(m.screen, s0, "篩選面板開著不換")
	s0.panel.dismiss()
	s0.open_search()
	m._process(DT)
	assert_same(m.screen, s0, "搜尋欄開著不換")
	s0._close_search()
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_true(m.model.open_box(a))
	assert_true(m.model.open_song(m.lib.find("A/t.tja")))
	s0.refresh()
	m._process(DT)
	assert_same(m.screen, s0, "難度面板開著不換")
	m.model.back()
	s0.refresh()
	s0.viewport_override = Vector2(1920, 1080)   # headless 的視窗很小：按的位置照 1920×1080 換算
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = Vector2(960, 540)
	s0.feed(press)
	assert_true(s0.pressing(), "前提：按著")
	m._process(DT)
	assert_same(m.screen, s0, "手指按著不換")
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.canceled = true   # 系統取消：只收尾、不算點（不然點到中間那條會進箱）
	up.position = press.position
	s0.feed(up)
	assert_false(s0.pressing())
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "前提：放開沒有動作（還在曲名層）")
	m._choosing = true
	m._process(DT)
	assert_same(m.screen, s0, "chosen 已發不換")
	m._choosing = false
	m._process(DT)
	assert_ne(m.screen, s0, "都關了 → 換")
	assert_eq(m.lib.songs.size(), 4)
	assert_eq(m.lib.songs[m.model.song]["path"], "A/t.tja")


func test_verify_waits_while_settings_panel_open() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	s0.viewport_override = Vector2(1920, 1080)
	s0.open_settings()
	assert_true(s0.settings_panel.visible, "前提：設定面板開著")
	m._process(DT)
	assert_same(m.screen, s0, "設定面板開著不換")
	s0.settings_panel.dismiss()
	m._process(DT)
	assert_ne(m.screen, s0, "關掉之後換")
	assert_eq(m.lib.songs.size(), 4)
	var s1: SongSelect = m.screen
	s1.viewport_override = Vector2(1920, 1080)
	var at: Vector2 = s1.layout.transform_for(s1.viewport_override) * s1.control_rect("settings").get_center()
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = at
		e.pressed = pressed
		s1.feed(e)
	assert_true(s1.settings_panel.visible, "新畫面的設定鈕照常能開")


func test_change_pending_when_chosen_is_applied_on_return_with_left_message() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	m.screen.open_panel()
	m._process(DT)
	assert_eq(m.lib.songs.size(), 3, "前提：還沒換")
	m._on_chosen(m.lib.songs[m.lib.find("A/t.tja")], "oni")
	assert_eq(m.plays.size(), 1)
	m._on_left("この譜面はプレイできません（x）")
	assert_eq(m.lib.songs.size(), 4, "回選曲時換上")
	assert_eq(m.screen._msg, "この譜面はプレイできません（x）", "left 的訊息優先")
	assert_eq(m.lines_with("library: verify ").size(), 1, "不再比對")


func test_chosen_during_verify_joins_thread_and_reruns_after_return() -> void:
	_two_box_songs()
	_prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_not_null(t, "前提：比對執行緒在跑")
	assert_true(t.is_alive())
	var song: Dictionary = m.lib.songs[m.lib.find("A/t.tja")]
	m._on_chosen(song, "oni")
	assert_null(m._verify_thread, "開打前執行緒已收")
	assert_false(t.is_started(), "已 join（wait_to_finish）")
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	assert_eq(m.plays.size(), 1, "演奏照開")
	assert_eq(m.made[0].request["tja"], _songs.path_join("A/t.tja"))
	m.held = false
	m._on_left("")
	assert_not_null(m._verify_thread, "回選曲：被取消的那輪不算，重跑")
	_wait_held(m)
	m.hold = false
	_frames_until_verified(m)
	assert_null(m._verify_thread)
	assert_eq(m.lines_with("library: verify changed=false").size(), 1, str(m.lines))
	m._play({"tja": "/x/a.tja", "course": "oni"}, {})
	m._on_left("")
	assert_null(m._verify_thread, "跑完一輪之後不再比對")
	assert_eq(m.lines_with("library: verify ").size(), 2)
	assert_engine_error_count(0)


func test_quit_during_verify_joins_thread() -> void:
	_two_box_songs()
	_prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	m.back()
	assert_eq(m.quits, 1)
	assert_false(t.is_started(), "關 App 前已 join")
	assert_null(m._verify_thread)
	assert_eq(m.lines_with("library: verify cancelled").size(), 1)
	assert_engine_error_count(0)


func test_freeing_app_main_during_verify_joins_thread() -> void:
	_two_box_songs()
	_prime()
	var m := Main.new()
	add_child(m)
	m.set_process(false)
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	var t0 := Time.get_ticks_msec()
	remove_child(m)
	m.free()
	assert_lt(Time.get_ticks_msec() - t0, 1000, "取消後很快就回來（不是等 hold 到期）")
	assert_false(t.is_started(), "free 前已 join")
	assert_engine_error_count(0)


func test_real_thread_verify_finds_change_and_rebuilds() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _main()
	m._start()
	assert_not_null(m.screen)
	assert_eq(m.lib.songs.size(), 3)
	_frames_until_verified(m)
	assert_null(m._verify_thread, "執行緒結束、已 join")
	m._process(DT)
	assert_eq(m.lib.songs.size(), 4)
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)
	assert_engine_error_count(0)


func test_missing_root_with_cache_shows_cache_then_empties() -> void:
	_two_box_songs()
	_prime()
	WavFixture.rm_rf(_songs)
	var m := _sync_main()
	m._start()
	assert_not_null(m.screen)
	assert_eq(m.lib.songs.size(), 3, "先顯示快取的清單")
	m._process(DT)
	assert_eq(m.lib.songs.size(), 0, "比對完重整成空清單（現有行為）")
	assert_eq(m.model.box_ids(), [])
	assert_true(m.lines_with("library: verify changed=true").size() == 1, str(m.lines))
	assert_engine_error_count(0)


func test_verify_in_search_box_keeps_search_text_and_cursor() -> void:
	# 搜尋字不存 Settings（SelectModel._save_filter 拿掉 text）：重建時從舊模型帶過來，人還在搜尋箱、游標在原本那首
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	m.model.set_text("stwo")
	m.model.song = m.lib.find("A/t.tja")
	m.screen.refresh()
	assert_eq(m.model.box, SelectModel.SEARCH_BOX, "前提：在搜尋箱")
	m._process(DT)
	assert_eq(m.lib.songs.size(), 4, "前提：換了")
	assert_eq(m.model.filter["text"], "stwo", "搜尋字帶過來")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS)
	assert_eq(m.model.box, SelectModel.SEARCH_BOX, "還在搜尋箱")
	assert_eq(m.lib.songs[m.model.song]["path"], "A/t.tja", "游標還在那首")


func test_verify_search_finds_newly_added_song() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	m.model.set_text("sthree")
	m.screen.refresh()
	assert_eq(m.model.box_count(SelectModel.SEARCH_BOX), 0, "前提：舊清單搜不到")
	m._process(DT)
	assert_eq(m.lib.songs.size(), 4, "前提：換了")
	assert_eq(m.model.filter["text"], "sthree")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS)
	assert_eq(m.model.box, SelectModel.SEARCH_BOX, "在搜尋箱裡")
	assert_eq(m.lib.songs[m.model.song]["path"], "A/u.tja", "看得到新加的那首")


func test_verify_waits_until_list_settles() -> void:
	_two_box_songs()
	_tja("A/u.tja", "Sthree")
	_tja("A/v.tja", "Sfour")
	_prime()
	_tja("A/w.tja", "Sfive")
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_true(m.model.open_box(a))
	m.model.song = m.model.song_ids()[0]
	s0.refresh()
	var target: String = m.lib.songs[m.model.song_ids()[2]]["path"]
	s0.preview.silent = true   # 推 _process 時試聽不讀假的 a.ogg
	var sc := s0.current_scroll()
	sc.scroll_to(3)   # とじる＋三首：第三首
	m._process(DT)
	assert_same(m.screen, s0, "清單在動 → 不換")
	var n := 0
	while sc.moving() and n < 600:
		s0._process(DT)
		n += 1
	assert_false(sc.settled(), "前提：吸附的尾巴（moving 是 false、還沒 settled）")
	m._process(DT)
	assert_same(m.screen, s0, "吸附尾巴也不換（游標還沒同步）")
	while not sc.settled() and n < 600:
		s0._process(DT)
		n += 1
	m._process(DT)
	assert_ne(m.screen, s0, "停下了 → 換")
	assert_eq(m.lib.songs[m.model.song]["path"], target, "游標是停下的那首")


func test_empty_cache_with_songs_on_disk_scans_with_progress() -> void:
	var first := _sync_main()
	first._start()
	_frames_until_scanned(first)
	assert_eq(first.lib.songs.size(), 0)
	assert_true(FileAccess.file_exists(SongLibrary.cache_path), "前提：空快取寫出來了")
	_tja("a.tja")
	_tja("b.tja")
	var m := _sync_main()
	m.scan_budget_usec = 0   # 一幀一個檔
	m.progress_delay_usec = 0
	m._start()
	assert_true(m.scanning(), "0 首的快取不算 → 逐幀掃描")
	assert_null(m.screen)
	m._process(DT)
	assert_true(m.progress_label().visible, "有進度字")
	assert_eq(m.progress_label().text, "曲を読み込み中 1/2")
	_frames_until_scanned(m)
	assert_eq(m.lib.songs.size(), 2)
	assert_eq(m.lines_with("library: cached").size(), 0)


func test_left_message_survives_list_rebuild() -> void:
	_two_box_songs()
	_prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	m._on_chosen(m.lib.songs[m.lib.find("A/t.tja")], "oni")
	assert_eq(m.lines_with("library: verify cancelled").size(), 1)
	_tja("A/u.tja", "Sthree")
	m.held = false
	m._on_left("この譜面はプレイできません（x）")
	_wait_held(m)
	m.hold = false
	_frames_until_verified(m)
	assert_eq(m.lib.songs.size(), 4, "前提：比對完換了")
	assert_eq(m.screen.message(), "この譜面はプレイできません（x）", "回選曲時的訊息沒被更新訊息蓋掉")
	assert_engine_error_count(0)


func test_verify_dirty_but_same_content_does_not_rebuild() -> void:
	# 讀不到的檔：快取記 mtime=-1，每次比對都重掃（_dirty 是 true），但清單內容一樣 → 不重整
	_two_box_songs()
	var b := _songs.path_join("A/t.tja")
	assert_eq(FileAccess.set_unix_permissions(b, 0), OK)
	if FileAccess.get_file_as_bytes(b).size() > 0:
		FileAccess.set_unix_permissions(b, 420)
		pass_test("以 root 執行讀得到 0 權限的檔，測不了")
		return
	_prime()
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	m._process(DT)
	FileAccess.set_unix_permissions(b, 420)
	assert_eq(m.lines_with("library: verify changed=false scanned=1 ").size(), 1, str(m.lines))
	assert_same(m.screen, s0, "沒重整")


func test_verify_at_genre_layer_keeps_box_by_folder() -> void:
	_two_box_songs()
	_prime()
	_put("0new/box.def", "#TITLE:New\n")
	_tja("0new/n.tja", "N")
	var m := _sync_main()
	m._start()
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	m.model.box = m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	assert_eq(m.model.box, 0, "前提：A 原本是第一個箱")
	m.screen.refresh()
	m._process(DT)
	assert_eq(m.lib.boxes[0]["dir"], "0new", "前提：新箱排在 A 前面")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	assert_eq(m.lib.boxes[m.model.box]["dir"], "A", "游標仍在 A（不是同一個 index）")


func test_left_from_direct_play_uses_cache() -> void:
	_two_box_songs()
	_prime()
	var m := _sync_main()
	m._play({}, {"auto": true})
	m._on_left("x")
	assert_false(m.scanning(), "直進的局結束：有快取就走快取")
	assert_not_null(m.screen)
	assert_eq(m.lines_with("library: cached").size(), 1)
	assert_eq(m.screen.message(), "x")


func test_quit_right_when_verify_finishes_does_not_rebuild() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _main()
	m._start()
	var s0 := m.screen
	for i in 5000:
		if not m._verify_thread.is_alive():
			break
		OS.delay_msec(1)
	assert_false(m._verify_thread.is_alive(), "前提：比對已做完、還沒 join")
	m.back()   # 曲種層 → 關 App：join 時拿到「有變」
	assert_eq(m.quits, 1)
	m._process(DT)
	assert_same(m.screen, s0, "要關了，不再換清單")
	assert_eq(m.selects.size(), 1)


## 搜尋箱的曲名層按返回回到曲種層（box 仍是 SEARCH_BOX、搜尋字還在）之後才換清單
func _genre_layer_after_search(text: String) -> Main:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	m.model.set_text(text)
	m.screen.refresh()
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "前提：在搜尋箱")
	_drive(m.screen)
	assert_true(m.screen.back(), "前提：返回一層")
	for i in 2000:   # 返回的換層動畫播完（AppMain 不推）
		if not m.screen.animating():
			break
		_select_frame(m.screen)
	if m.screen.animating():
		fail_test("返回動畫 2000 幀還沒播完")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES)
	assert_eq(m.model.box, SelectModel.SEARCH_BOX, "前提：曲種層的游標在搜尋結果那條")
	m._process(DT)
	assert_eq(m.lib.songs.size(), 4, "前提：換了")
	return m


func test_verify_at_genre_layer_after_search_stays_at_genre_layer() -> void:
	var m := _genre_layer_after_search("stwo")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES, "還在曲種層")
	assert_eq(m.model.filter["text"], "stwo", "搜尋字保留")
	assert_eq(m.model.box, SelectModel.SEARCH_BOX, "游標在搜尋結果那條")
	assert_eq(m.screen.current_scroll().center(), m.model.box_ids().find(SelectModel.SEARCH_BOX), "捲動也停在那條")


func test_verify_at_genre_layer_with_empty_search_stays_at_genre_layer() -> void:
	var m := _genre_layer_after_search("nomatch")
	assert_eq(m.model.box_count(SelectModel.SEARCH_BOX), 0, "前提：0 筆")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES, "還在曲種層")
	assert_eq(m.model.filter["text"], "nomatch")
	assert_eq(m.model.box, SelectModel.SEARCH_BOX)


# ---- 選曲換層動畫中 ----

## 真的 SongSelect：測試時鐘、1920×1080 換算、試聽不讀檔
func _drive(s: SongSelect) -> void:
	s.chara_time = 0.0
	s.viewport_override = Vector2(1920, 1080)
	s.preview.silent = true


## 點中間那條（按下、放開）
func _tap_center(s: SongSelect) -> void:
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.pressed = pressed
		e.position = SelectDraw.open_rect(s.layout, 0.0, 1.0).get_center()
		s.feed(e)


## 推畫面一幀（AppMain 的 _process 不跑）
func _select_frame(s: SongSelect) -> void:
	s.chara_time += DT
	s._process(DT)


func test_back_during_select_transition_does_not_quit() -> void:
	var m := _real_select(false)
	var s := m.screen
	_drive(s)
	_tap_center(s)
	assert_true(s.animating(), "前提：進箱動畫開始")
	m.back()
	assert_eq(m.quits, 0, "動畫中返回不關 App")
	assert_eq(s.model.layer, SelectModel.Layer.GENRES, "也不退層")
	for i in 600:
		if not s.animating():
			break
		_select_frame(s)
	assert_false(s.animating())
	assert_eq(s.model.layer, SelectModel.Layer.SONGS, "進箱照常完成")
	assert_eq(m.quits, 0)


func test_verify_swap_waits_for_select_transition() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	var s0 := m.screen
	assert_not_null(m._fresh, "前提：比對有變、等著換")
	assert_eq(m.model.layer, SelectModel.Layer.GENRES, "前提：曲種層")
	_drive(s0)
	_tap_center(s0)
	assert_true(s0.animating(), "前提：進箱動畫開始（模型還在曲種層、清單 settled）")
	m._process(DT)
	assert_same(m.screen, s0, "動畫中（翻之前）不換")
	for i in 2000:
		if s0.model.layer != SelectModel.Layer.GENRES or not s0.animating():
			break
		_select_frame(s0)
	if s0.model.layer == SelectModel.Layer.GENRES:
		fail_test("進箱動畫 2000 幀還沒翻")
	assert_true(s0.animating(), "前提：已翻、新清單滑入中")
	assert_true(s0.current_scroll().settled(), "前提：曲名層清單 settled")
	m._process(DT)
	assert_same(m.screen, s0, "動畫中（翻之後）不換")
	for i in 600:
		if not s0.animating() and s0.current_scroll().settled():
			break
		_select_frame(s0)
	m._process(DT)
	assert_ne(m.screen, s0, "播完、清單停住 → 換")
	assert_eq(m.model.layer, SelectModel.Layer.SONGS, "使用者那一下（進箱）沒有丟")


# ---- 決定開打：選曲畫面播完 2.5333 秒才發 chosen ----

## 真的 SongSelect：點卡兩下 → 2.5 秒內不開局、畫面還在（背景比對有新曲庫等著換也不換）；播完 → 開局 1 次。
## 發了 chosen 到延後的 _on_chosen 之間 AppMain 再跑一幀：不換畫面、不 refresh（大徽章仍不透明）
func test_chosen_after_decide_animation_starts_play() -> void:
	_two_box_songs()
	_prime()
	_tja("A/u.tja", "Sthree")
	var m := _sync_main()
	m._start()
	assert_not_null(m._fresh, "前提：比對有變、等著換")
	var s := m.screen
	_drive(s)
	var sid := -1
	for i in m.lib.songs.size():
		if m.lib.songs[i]["title"] == "Sone":
			sid = i
	assert_true(m.model.open_box(int(m.lib.songs[sid]["box"])))
	m.model.song = sid
	assert_true(m.model.open_song(sid), "前提：有音檔、開得了難度面板")
	s.refresh()
	var course := m.model.course
	var card := SelectDraw.card_rect(s.layout, SelectDraw.COURSE_SLOT[course]).get_center()
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.pressed = pressed
		e.position = card
		s.feed(e)
	var t0 := s.chara_time
	assert_true(s.animating(), "前提：決定動畫開始")
	while s.chara_time < t0 + 2.5:
		_select_frame(s)
		m._process(DT)
	await get_tree().process_frame
	assert_eq(m.plays, [], "2.5 秒內不開局")
	assert_same(m.screen, s, "畫面還在（沒被比對換掉）")
	assert_eq(m.model.layer, SelectModel.Layer.COURSES)
	while s.chara_time < t0 + 2.54:
		_select_frame(s)
	assert_true(m._choosing, "chosen 已發、延後的 handler 還沒跑")
	m._process(DT)
	assert_same(m.screen, s, "發了 chosen 之後不換畫面")
	assert_eq(float(s._drawn_p["badge_a"]), 1.0, "沒有 refresh 把大徽章清回 0.5")
	await get_tree().process_frame
	assert_eq(m.plays.size(), 1, "開局 1 次")
	assert_eq(m.plays[0][0], {"tja": m.lib.abs_path(m.lib.songs[sid]), "course": course})
	assert_null(m.screen)


# ---- 匯入：選擇器 → 分析 → 選箱 → 寫入 → 結果；寫了檔就讓背景比對再跑一輪 ----

const TJA_N := "TITLE:N\nWAVE:n.ogg\nCOURSE:Oni\nLEVEL:8\n#START\n1,\n#END\n"


## 測試用 zip（_tmp/zips/<name>）；回絕對路徑
func _zip(name: String, entries: Dictionary) -> String:
	var p := _tmp.path_join("zips").path_join(name)
	ZipFixture.make(p, entries)
	return p


func _view(m: Main) -> Dictionary:
	return m._import_view()


## 真執行緒：推幀直到匯入不在 analyze／write（每幀之間讓出 1ms；最多 n 幀）
func _frames_until_import_idle(m: Main, n := 3000) -> void:
	for i in n:
		if m.import_phase() != "analyze" and m.import_phase() != "write":
			return
		m._process(DT)
		OS.delay_msec(1)


## 真執行緒＋hold_import：推幀直到匯入執行緒停在第一個寫完的檔之後
func _frames_until_import_held(m: Main) -> void:
	for i in HOLD_MSEC:
		if m.import_held:
			return
		m._process(DT)
		OS.delay_msec(1)


## 用一個 SongLibrary 完整掃一次 Songs/（給 _fresh 用）
func _scan_now() -> SongLibrary:
	var l := SongLibrary.new()
	l.begin(_songs)
	while not l.step(1_000_000):
		pass
	return l


func test_import_adds_song_then_background_verify_swaps_with_toast() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	for sig: Signal in [m.screen.import_pressed, m.screen.import_box_chosen, m.screen.import_cancel, m.screen.import_ok]:
		var cs := sig.get_connections().filter(func(c: Dictionary) -> bool: return c["callable"].get_object() == m)
		assert_eq(cs.size(), 1, sig.get_name())
		assert_true((cs[0]["flags"] & CONNECT_DEFERRED) != 0, sig.get_name() + "：CONNECT_DEFERRED")
	var a := m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]).find("A")
	m.model.open_box(a); m.model.song = m.lib.find("A/t.tja"); m.screen.refresh()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes", "曲庫有箱 → 問")
	assert_eq(_view(m)["boxes"], [{"dir": "A", "title": "Aaa"}, {"dir": "", "title": "未分類"}])
	assert_eq(_view(m)["boxes"].back(), {"dir": "", "title": "未分類"})
	assert_eq(m.screen.import_panel.mode(), "boxes", "面板已開")
	m._on_import_box("")
	assert_eq(m.import_phase(), "result", "寫完立刻進結果，不等掃描")
	assert_eq(m.screen.import_panel.text_label().text, "1 曲を追加しました\n曲リストはまもなく更新されます")
	var s0 := m.screen
	m._process(DT)
	assert_same(m.screen, s0, "面板開著不換清單")
	assert_eq(m.lines_with("library: verify changed=true").size(), 1, "比對已在背景跑完（同步模式）")
	m._on_import_ok()
	assert_eq(m.import_phase(), "")
	assert_false(s0.import_panel.visible, "OK 關面板")
	m._process(DT)
	assert_ne(m.screen, s0, "OK 關面板後照現有的路換清單")
	assert_true(m.lib.find("New/n.tja") >= 0)
	assert_eq(m.lib.songs[m.model.song]["path"], "A/t.tja", "游標留在原本那首")
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)
	assert_eq(m.lines_with("import: start zips=1").size(), 1, str(m.lines))
	assert_eq(m.lines_with("import: done added=1 written=2 ").size(), 1, str(m.lines))
	assert_true(m.lines_with("import: done ")[0].begins_with("import: done added=1 written=2 same=0 lfs=0 failed=0 empty=0 stop= ms="), str(m.lines))
	assert_engine_error_count(0)


func test_no_boxes_means_no_question() -> void:   # 曲庫沒有任何箱時不跳清單
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	assert_eq(m.lib.boxes.map(func(b: Dictionary) -> String: return b["dir"]), [""], "前提：只有未分類")
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result", "不經 boxes")
	assert_true(FileAccess.file_exists(_songs.path_join("New/n.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("New/n.ogg")))
	assert_eq(m.lines_with("import: done added=1 written=2 ").size(), 1, str(m.lines))


func test_all_library_shape_does_not_ask() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m.zips = _zip("lib.zip", {"x/01 Pop/box.def": "#TITLE:Pop\n", "x/01 Pop/y/y.tja": TJA_N})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result", "全是曲庫形狀 → 不經 boxes")
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/y/y.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/box.def")))


func test_mixed_zips_ask_box_once() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	var l := _zip("lib.zip", {"x/01 Pop/box.def": "#TITLE:Pop\n", "x/01 Pop/y/y.tja": TJA_N})
	var p := _zip("p.zip", {"P/p.tja": TJA_N, "P/n.ogg": "OGG"})
	var q := _zip("q.zip", {"Q/q.tja": TJA_N, "Q/n.ogg": "OGG2"})
	m.zips = "|".join([l, p, q])
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes", "有散歌 → 問")
	m._on_import_box("A")
	assert_eq(m.import_phase(), "result", "選一次就寫完，不再問")
	assert_eq(m.screen.import_panel.mode(), "result")
	assert_true(FileAccess.file_exists(_songs.path_join("A/P/p.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("A/Q/q.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/y/y.tja")), "曲庫包照原路徑")
	assert_false(DirAccess.dir_exists_absolute(_songs.path_join("A/01 Pop")), "曲庫包不進選的箱")
	assert_false(FileAccess.file_exists(_songs.path_join("P/p.tja")))
	assert_eq(m.lines_with("import: start zips=3").size(), 1)
	assert_eq(m.lines_with("import: done added=3 ").size(), 1, str(m.lines))


func test_identical_reimport_no_change_and_no_reverify() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	m._on_import_box("A")
	m._on_import_ok()
	var s0 := m.screen
	m._process(DT)
	assert_ne(m.screen, s0, "前提：第一次匯入換過清單")
	assert_true(m.lib.find("A/New/n.tja") >= 0)
	var s1 := m.screen
	var nv := m.lines_with("library: verify").size()
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes")
	m._on_import_box("A")
	assert_eq(m.import_phase(), "result")
	assert_eq(m.screen.import_panel.text_label().text, "変更はありませんでした")
	assert_eq(m.lines_with("import: done added=0 written=0 same=2 ").size(), 1, str(m.lines))
	assert_eq(m.lines_with("library: verify").size(), nv, "沒有新的比對")
	m._on_import_ok()
	m._process(DT)
	assert_same(m.screen, s1, "不換清單")


func test_overwrite_only_reverify_unchanged_keeps_screen() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	# 曲庫形狀：box.def 與 s.tja 內容和既有的一樣，只有 a.ogg 不同
	m.zips = _zip("upd.zip", {"x/A/box.def": "#TITLE:Aaa\n", "x/A/a.ogg": "y",
		"x/A/s.tja": "TITLE:Sone\nWAVE:a.ogg\nCOURSE:Oni\nLEVEL:8\n#START\n1,\n#END\n"})
	var s0 := m.screen
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result")
	assert_eq(m.lines_with("import: done added=0 written=1 same=2 ").size(), 1, str(m.lines))
	assert_eq(FileAccess.get_file_as_string(_songs.path_join("A/a.ogg")), "y")
	assert_eq(m.screen.import_panel.text_label().text, "曲を更新しました\n曲リストはまもなく更新されます")
	assert_eq(m.lines_with("library: verify changed=false").size(), 2, "寫了檔 → 再比對一輪（內容沒變）：" + str(m.lines))
	m._on_import_ok()
	m._process(DT)
	assert_same(m.screen, s0, "內容沒變不換清單")


func test_pending_fresh_survives_picker_cancel() -> void:   # _fresh
	_two_box_songs(); _prime()
	var m := _sync_main(); m._start()
	_tja("A/u.tja", "Sthree")
	var f := _scan_now()
	assert_eq(f.songs.size(), m.lib.songs.size() + 1, "前提：比畫面上的多一首")
	m._fresh = f
	assert_eq(OS.get_name() == "Android", false, "前提：桌面")
	m._on_import_pressed()   # zips="" 而且沒有環境變數 → 選擇器取消
	assert_eq(m.import_phase(), "")
	assert_same(m._fresh, f, "待換的沒被丟")
	assert_eq(m.lines_with("import: start").size(), 0)
	m._process(DT)
	assert_same(m.lib, f, "下一幀照常換上")
	assert_true(m.lib.find("A/u.tja") >= 0)


func test_picker_cancel_reruns_cancelled_verify() -> void:   # _verified
	_two_box_songs(); _prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	m._on_import_pressed()   # zips="" → 選擇器取消
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	assert_false(t.is_started(), "點鈕時已 join")
	assert_eq(m.import_phase(), "")
	assert_not_null(m._verify_thread, "選擇器取消 → 補跑")
	assert_ne(m._verify_thread, t)
	m.hold = false
	_frames_until_verified(m)
	assert_null(m._verify_thread)
	assert_eq(m.lines_with("library: verify changed=false").size(), 1, str(m.lines))
	assert_engine_error_count(0)


func test_unopenable_zips_result_and_rerun_verify() -> void:
	_two_box_songs(); _prime()
	var bad := _tmp.path_join("zips")
	DirAccess.make_dir_recursive_absolute(bad)
	var html := bad.path_join("html.zip")
	var f0 := FileAccess.open(html, FileAccess.WRITE); f0.store_string("<html>404</html>"); f0.close()
	var empty := bad.path_join("empty.zip")
	FileAccess.open(empty, FileAccess.WRITE).close()
	# 一：被取消的那輪補跑
	var m := _main()
	m.import_threaded = false
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	m.zips = html + "|" + empty
	m._on_import_pressed()
	assert_eq(m.lines_with("library: verify cancelled").size(), 1)
	assert_eq(m.import_phase(), "result")
	assert_eq(m.screen.import_panel.text_label().text, "zip を開けませんでした")
	assert_eq(m.lines_with("import: done added=0 written=0 same=0 lfs=0 failed=2 ").size(), 1, str(m.lines))
	assert_not_null(m._verify_thread, "結束當下就補跑")
	assert_ne(m._verify_thread, t)
	m.hold = false
	_frames_until_verified(m)
	assert_eq(m.lines_with("library: verify changed=false").size(), 1, str(m.lines))
	m._on_import_ok()
	# 二：待換的 _fresh 沒被丟（_fresh 在時 _start_verify 不動作，所以和上一段分開驗）
	_tja("A/u.tja", "Sthree")
	var f := _scan_now()
	m._fresh = f
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result")
	assert_same(m._fresh, f, "written==0：_fresh 不丟")
	assert_null(m._verify_thread, "沒有另開比對")
	m._on_import_ok()
	m._process(DT)
	assert_same(m.lib, f, "OK 後照常換上")
	assert_engine_error_count(0)


func test_import_pressed_during_reverify_cancels_and_reruns() -> void:
	_two_box_songs(); _prime()
	var m := _main()
	m.import_threaded = false
	m._start()
	_frames_until_verified(m)
	assert_eq(m.lines_with("library: verify changed=false").size(), 1, "前提：啟動那輪跑完")
	var z := _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m.zips = z
	m.hold = true
	m._on_import_pressed()
	m._on_import_box("A")
	assert_eq(m.import_phase(), "result")
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t != null and t.is_alive(), "前提：_reverify 那輪在跑（hold 住）")
	m._on_import_ok()
	# 這次選擇器取消
	m.zips = ""
	m.held = false
	m._on_import_pressed()
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	assert_false(t.is_started(), "那輪已 join")
	assert_eq(m.import_phase(), "")
	assert_not_null(m._verify_thread, "選擇器取消 → 重新開始")
	_wait_held(m)
	# 再一次：匯入沒寫任何檔（同一包、同一箱）
	var t2: Thread = m._verify_thread
	m.zips = z
	m.held = false
	m._on_import_pressed()
	assert_eq(m.lines_with("library: verify cancelled").size(), 2, str(m.lines))
	assert_false(t2.is_started())
	m._on_import_box("A")
	assert_eq(m.lines_with("import: done added=0 written=0 ").size(), 1, str(m.lines))
	assert_not_null(m._verify_thread, "written==0 → 重新開始")
	m._on_import_ok()
	m.hold = false
	_frames_until_verified(m)
	m._process(DT)
	assert_eq(m.lines_with("library: verify changed=true").size(), 1, str(m.lines))
	assert_true(m.lib.find("A/New/n.tja") >= 0, "放開後換清單、新歌在")
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)
	assert_engine_error_count(0)


func test_chosen_during_reverify_reruns_after_return() -> void:
	_two_box_songs(); _prime()
	var m := _main()
	m.import_threaded = false
	m._start()
	_frames_until_verified(m)
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m.hold = true
	m._on_import_pressed()
	m._on_import_box("A")
	m._on_import_ok()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t != null and t.is_alive(), "前提：_reverify 那輪在跑")
	m._on_chosen(m.lib.songs[m.lib.find("A/t.tja")], "oni")
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	assert_false(t.is_started(), "開打前已 join")
	assert_false(m._verified, "被取消的那輪不算")
	assert_eq(m.plays.size(), 1)
	m.held = false
	m._on_left("")
	assert_not_null(m._verify_thread, "回選曲後重跑")
	_wait_held(m)
	m.hold = false
	_frames_until_verified(m)
	m._process(DT)
	assert_true(m.lib.find("A/New/n.tja") >= 0)
	assert_engine_error_count(0)


func test_verify_change_waits_while_import_panel_open() -> void:   # _can_swap 沿用 any_panel_open
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes")
	assert_true(m.screen.any_panel_open(), "前提：匯入面板開著")
	_tja("A/u.tja", "Sthree")
	m._fresh = _scan_now()
	var s0 := m.screen
	for i in 3:
		m._process(DT)
	assert_same(m.screen, s0, "面板開著不換")
	assert_eq(m.import_phase(), "boxes")
	m._on_import_cancel()
	assert_eq(m.import_phase(), "")
	assert_false(s0.import_panel.visible, "取消關面板（不出結果）")
	assert_eq(m.lines_with("import: done").size(), 0)
	m._process(DT)
	assert_ne(m.screen, s0, "下一幀才換")
	assert_true(m.lib.find("A/u.tja") >= 0)


func test_back_cancels_running_import_and_keeps_written() -> void:
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m._start()
	assert_true(m.import_threaded, "前提：真執行緒")
	m.hold_import = true
	m.hold_through_cancel = true
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "analyze")
	assert_eq(_view(m), {"mode": "progress", "text": "準備中…", "cancel": true})
	_frames_until_import_held(m)
	assert_true(m.import_held, "前提：寫完第一個檔停著")
	assert_eq(m.import_phase(), "write")
	m._process(DT)
	assert_eq(_view(m), {"mode": "progress", "text": "取り込み中… 1 / 2", "cancel": true})
	assert_eq(m.screen.import_panel.text_label().text, "取り込み中… 1 / 2")
	assert_true(m.screen.import_panel.keys().has("cancel"), "前提：取消鈕在")
	m.back()
	assert_false(m._importer.cancelled, "import_cancel 是 deferred：還沒處理")
	await get_tree().process_frame
	assert_true(m._importer.cancelled, "返回鍵＝取消")
	assert_eq(m.import_phase(), "write", "執行緒還停著")
	assert_false(_view(m)["cancel"])
	assert_false(m.screen.import_panel.keys().has("cancel"), "取消之後看不到取消鈕（整個 view 變了就推）")
	assert_eq(m.screen.import_panel.mode(), "progress")
	m.hold_import = false
	_frames_until_import_idle(m)
	assert_eq(m.import_phase(), "result")
	assert_null(m._import_thread, "已 join")
	assert_eq(m.screen.import_panel.text_label().text.get_slice("\n", 0), "取り込みを中止しました")
	assert_true(FileAccess.file_exists(_songs.path_join("New/n.ogg")), "已寫的留著")
	assert_false(FileAccess.file_exists(_songs.path_join("New/n.tja")))
	assert_eq(m.lines_with("import: done added=0 written=1 ").size(), 1, str(m.lines))
	assert_true(m.lines_with("import: done ")[0].contains(" stop=cancelled "), str(m.lines))
	assert_eq(m.quits, 0)
	assert_engine_error_count(0)


func test_second_press_while_importing_is_ignored() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m.screen.import_pressed.emit()
	assert_eq(m.import_phase(), "", "deferred：同步時還沒處理")
	await get_tree().process_frame
	assert_eq(m.import_phase(), "boxes")
	m._on_import_pressed()
	m.screen.import_pressed.emit()
	await get_tree().process_frame
	assert_eq(m.import_phase(), "boxes", "連點：不理")
	assert_eq(m.lines_with("import: start").size(), 1)
	m._on_import_box("A")
	assert_eq(m.import_phase(), "result")
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result", "結果面板開著：不理")
	assert_eq(m.lines_with("import: start").size(), 1)
	assert_eq(m.lines_with("import: done").size(), 1)
	assert_engine_error_count(0)


func test_quit_during_import_joins_thread() -> void:
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m._start()
	m.hold_import = true
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	_frames_until_import_held(m)
	var t: Thread = m._import_thread
	assert_true(t != null and t.is_alive(), "前提：匯入中")
	m.back()
	assert_eq(m.quits, 0, "面板開著：返回不關 App")
	m._leave()
	assert_eq(m.quits, 1)
	assert_false(t.is_started(), "關 App 前已 join")
	assert_null(m._import_thread)
	assert_eq(m.import_phase(), "")
	assert_engine_error_count(0)


func test_freeing_app_main_during_import_joins() -> void:
	_tja("loose.tja"); _prime()
	var m := Main.new()
	add_child(m)
	m.set_process(false)
	m.verify_threaded = false
	m.hold_import = true
	m._start()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	_frames_until_import_held(m)
	var t: Thread = m._import_thread
	assert_true(t != null and t.is_alive(), "前提：匯入中")
	var t0 := Time.get_ticks_msec()
	remove_child(m)
	m.free()
	assert_lt(Time.get_ticks_msec() - t0, 1000, "取消後很快就回來（不是等 hold 到期）")
	assert_false(t.is_started(), "free 前已 join")
	assert_engine_error_count(0)


func test_desktop_without_env_does_nothing() -> void:
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	assert_ne(OS.get_name(), "Android", "前提：桌面")
	m._on_import_pressed()
	assert_eq(m.import_phase(), "")
	assert_eq(m.lines_with("import: start").size(), 0)
	assert_false(m.screen.import_panel.visible, "面板沒開")
	assert_null(m._importer)
	assert_null(m._import_thread)


func test_env_paths_split_by_bar() -> void:
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	var a := _zip("a.zip", {"P/p.tja": TJA_N, "P/n.ogg": "OGG"})
	var b := _zip("b.zip", {"Q/q.tja": TJA_N, "Q/n.ogg": "OGG2"})
	OS.set_environment(AppMain.IMPORT_ENV, a + "|" + b)   # after_each 還原
	m._on_import_pressed()   # m.zips 空：走真的 _open_picker
	assert_eq(m.lines_with("import: start zips=2").size(), 1, str(m.lines))
	assert_eq(m.import_phase(), "result")
	assert_true(FileAccess.file_exists(_songs.path_join("P/p.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("Q/q.tja")))


func test_chosen_while_picking_drops_the_pick() -> void:
	# 選擇器開著（Android：pick 階段）時開打 → 匯入作廢；之後才回來的選擇器回呼不理（演奏中不開匯入執行緒）
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m._import_phase = "pick"
	var z := _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_chosen(m.lib.songs[m.lib.find("A/t.tja")], "oni")
	assert_eq(m.import_phase(), "", "開打收掉匯入")
	m._on_picked(true, PackedStringArray([z]), 0)
	assert_eq(m.import_phase(), "")
	assert_eq(m.lines_with("import: start").size(), 0)
	assert_null(m._importer)
	assert_false(FileAccess.file_exists(_songs.path_join("New/n.tja")))


func test_write_failures_end_in_result() -> void:
	# 寫入失敗、空間不足 → 照樣進結果（按得到 OK），OK 後回 ""
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	_put("New", "x")   # Songs/New 是檔案：New/ 底下建不了
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result", "寫入失敗 → 結果")
	assert_eq(m.screen.import_panel.text_label().text, "書き込めませんでした")
	assert_true(m.lines_with("import: done ")[0].contains(" stop=write "), str(m.lines))
	m._on_import_ok()
	assert_eq(m.import_phase(), "")
	m.no_space = true
	m.zips = _zip("two.zip", {"Two/n.tja": TJA_N, "Two/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result", "空間不足 → 結果")
	assert_eq(m.screen.import_panel.text_label().text, "空き容量が足りません")
	assert_true(m.lines_with("import: done ")[1].contains(" stop=space "), str(m.lines))
	assert_false(FileAccess.file_exists(_songs.path_join("Two/n.ogg")))
	m._on_import_ok()
	assert_eq(m.import_phase(), "")
	assert_false(m.screen.import_panel.visible)


func test_cancel_after_last_zip_analyzed_shows_cancelled() -> void:
	# analyze 只在每包開頭查 cancelled：最後一包讀完才按的取消也直接進結果「取り込みを中止しました」（不問箱、不開寫入執行緒）
	_two_box_songs(); _prime()   # 有箱：沒補 stop 的話會去問箱
	var m := _sync_main(); m._start()
	var z := _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._import_phase = "analyze"
	m._importer = ZipImporter.new()
	m._importer.analyze(PackedStringArray([z]))
	assert_eq(m._importer.result["stop"], "", "前提：analyze 自己沒記到取消")
	m._on_import_cancel()
	m._import_job_done()
	assert_eq(m.import_phase(), "result")
	assert_eq(m.screen.import_panel.text_label().text, "取り込みを中止しました")
	assert_false(FileAccess.file_exists(_songs.path_join("New/n.ogg")), "不往下寫")


func test_box_cancel_reruns_cancelled_verify() -> void:
	# 點鈕時取消的那輪比對，在選箱時取消也要補跑
	_two_box_songs(); _prime()
	var m := _main()
	m.import_threaded = false
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes")
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	assert_false(t.is_started(), "點鈕時已 join")
	assert_null(m._verify_thread, "匯入中不比對")
	m._on_import_cancel()
	assert_eq(m.import_phase(), "")
	assert_not_null(m._verify_thread, "選箱時取消 → 補跑")
	assert_ne(m._verify_thread, t)
	m.hold = false
	_frames_until_verified(m)
	assert_null(m._verify_thread)
	assert_eq(m.lines_with("library: verify changed=false").size(), 1, str(m.lines))
	assert_engine_error_count(0)


func test_write_phase_shows_preparing_until_total_known() -> void:   # 寫入第一幀不顯示「0 / 0」
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m._start()
	m._import_phase = "write"
	m._importer = ZipImporter.new()
	assert_eq(_view(m), {"mode": "progress", "text": AppMain.IMPORT_PREPARING, "cancel": true}, "total 還是 0")
	m._importer.total = 6
	m._importer.done = 2
	assert_eq(_view(m)["text"], "取り込み中… 2 / 6")
	m._importer.done = 0
	assert_eq(_view(m)["text"], "取り込み中… 0 / 6")
	m._import_phase = ""
	m._importer = null


func test_import_drops_pending_fresh_and_swaps_list_with_both_songs() -> void:   # _reverify 的 _fresh = null
	_two_box_songs(); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	_tja("A/u.tja", "Sthree")
	var f := _scan_now()
	assert_eq(f.songs.size(), m.lib.songs.size() + 1, "前提：比畫面上的多一首")
	m._fresh = f
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	m._on_import_box("")
	assert_eq(m.import_phase(), "result")
	# 同步比對：_reverify 清掉舊的 _fresh 後當場重比，_fresh 換成這次的結果（不是匯入前那份）
	assert_false(is_same(m._fresh, f), "匯入前那份待換的清單（不含新歌）已丟掉")
	m._on_import_ok()
	m._process(DT)
	assert_false(is_same(m.lib, f), "換上的不是舊的那份")
	assert_true(m.lib.find("A/u.tja") >= 0, "原本多的那首在")
	assert_true(m.lib.find("New/n.tja") >= 0, "新匯入的那首在")
	assert_eq(m.screen._msg, AppMain.UPDATED_TEXT)


func test_import_into_named_box_writes_under_it() -> void:   # 選非空的箱：散歌寫進 songs_root/<箱>/<歌>/
	_put("01 Pop/box.def", "#TITLE:Pop\n")
	_tja("01 Pop/p/p.tja", "P")
	_prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	m.zips = _zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})
	m._on_import_pressed()
	assert_eq(m.import_phase(), "boxes")
	assert_true(_view(m)["boxes"].has({"dir": "01 Pop", "title": "Pop"}), str(_view(m)["boxes"]))
	m._on_import_box("01 Pop")
	assert_eq(m.import_phase(), "result")
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/New/n.tja")))
	assert_true(FileAccess.file_exists(_songs.path_join("01 Pop/New/n.ogg")))
	assert_false(DirAccess.dir_exists_absolute(_songs.path_join("New")))


func test_import_done_logs_unreadable_and_panel_lists_it() -> void:   # 全讀不到的包，面板不可整片空白
	_tja("loose.tja"); _prime()
	var m := _sync_main(); m.import_threaded = false; m._start()
	var zb := ZipBytes.new()
	zb.add("New/n.tja", TJA_N.to_utf8_buffer())["flags"] = 1   # 加密旗標：讀不到
	zb.add("New/n.ogg", "OGG".to_utf8_buffer())["flags"] = 1
	m.zips = zb.write(_tmp.path_join("zips/enc.zip"))
	m._on_import_pressed()
	assert_eq(m.import_phase(), "result")
	assert_eq(m.lines_with("import: done ").size(), 1, str(m.lines))
	assert_true(m.lines_with("import: done ")[0].contains(" unreadable=2"), str(m.lines))
	assert_eq(m.screen.import_panel.text_label().text, "読み込めなかったファイル：2")


func test_press_while_picker_silent_reopens_and_reruns_verify() -> void:   # 選擇器沒開起來（永遠不回呼）→ 鈕不可整個 session 失效
	_two_box_songs(); _prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	var t: Thread = m._verify_thread
	assert_true(t.is_alive(), "前提：比對中")
	m.silent_picker = true
	m.now = 10000
	m._on_import_pressed()
	assert_eq([m.picker_opens, m.import_phase()], [1, "pick"])
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	m.held = false
	m.now = 10000 + AppMain.PICK_REPRESS_MSEC
	m._on_import_pressed()   # 開選擇器 2 秒後 pick 中又按得到＝選擇器其實沒開：照選擇器取消收乾淨，再開一次
	assert_eq([m.picker_opens, m.import_phase()], [2, "pick"], "重開選擇器")
	assert_not_null(m._verify_thread, "被取消的比對補跑")
	assert_ne(m._verify_thread, t)
	_wait_held(m)
	assert_true(m.held, "補跑的那輪真的在跑")
	# 之後回呼正常送達 → 流程照常走完
	m.import_threaded = false
	m.hold = false
	m._on_picked(true, PackedStringArray([_zip("one.zip", {"New/n.tja": TJA_N, "New/n.ogg": "OGG"})]), 0)
	assert_eq(m.import_phase(), "boxes", "曲庫有箱：問放哪")
	assert_eq(m.lines_with("library: verify cancelled").size(), 2, "開始匯入時停掉補跑的那輪：" + str(m.lines))
	m._on_import_box("")
	assert_eq(m.import_phase(), "result")
	assert_eq(m.lines_with("import: done added=1 written=2 ").size(), 1, str(m.lines))
	_frames_until_verified(m)
	assert_null(m._verify_thread)
	assert_eq(m.lines_with("library: verify changed=true").size(), 1, str(m.lines))
	m._on_import_ok()
	assert_eq(m.import_phase(), "")
	assert_engine_error_count(0)


func test_press_within_two_seconds_of_picker_is_ignored() -> void:   # 連點：選擇器蓋住畫面前的第二下不重開（不疊兩個選擇器）
	_two_box_songs(); _prime()
	var m := _main()
	m.hold = true
	m._start()
	_wait_held(m)
	m.silent_picker = true
	m.now = 10000
	m._on_import_pressed()
	assert_eq([m.picker_opens, m.import_phase()], [1, "pick"])
	assert_null(m._verify_thread, "前提：點鈕時比對已停")
	m.now = 10500
	m._on_import_pressed()
	assert_eq([m.picker_opens, m.import_phase()], [1, "pick"], "500 毫秒內重按：不理")
	assert_null(m._verify_thread, "比對沒被動到")
	assert_eq(m.lines_with("library: verify cancelled").size(), 1, str(m.lines))
	m.now = 10000 + AppMain.PICK_REPRESS_MSEC - 1
	m._on_import_pressed()
	assert_eq(m.picker_opens, 1, "差 1 毫秒到 2 秒：仍不理")
	m.now = 10000 + AppMain.PICK_REPRESS_MSEC
	m._on_import_pressed()
	assert_eq([m.picker_opens, m.import_phase()], [2, "pick"], "滿 2 秒：重來")
	assert_not_null(m._verify_thread, "被取消的比對補跑")
	m.hold = false
	m._stop_verify()
