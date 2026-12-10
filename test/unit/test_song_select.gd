extends GutTest

# SongSelect（選曲畫面節點）：觸控 → 模型、清單重排、訊息、大圖釋放。
# 事件直接餵 feed()（_input 也只是叫它）；時間由測試叫 _process(dt) 推（set_process(false)）。
# 點的位置一律從 SelectDraw 的幾何函式取（不依賴 data/layout.json 的數字）。

const DT := 1.0 / 120.0
const D := preload("res://test/unit/test_select_draw.gd")
const SC := preload("res://test/unit/test_select_chara.gd")   # 背景預檢的替身皮膚 PreflightSkin
const Bake := preload("res://tools/skin_bake.gd")

var _settings_path := ""
var _pf: Array = []   # SC.PreflightSkin
var settings: Settings


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_song_select_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path
	settings = Settings.load_default()


func after_each() -> void:
	for skin in _pf:
		skin.release_jobs()   # 紅的測試也不可以留下卡住或沒人 wait 的工作
	_pf.clear()
	Settings.path = Settings.DEFAULT_PATH
	if _tree != null:
		_tree.remove()
		_tree = null
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


func _skin_with_bars() -> FakeSkin:
	return FakeSkin.new({"Image/02.SongSelect/Bar/0.png": Vector2i(938, 133)})


func _songs(n: int, prefix: String, courses := {"easy": 2, "oni": 7}) -> Array:
	var out := []
	for i in n:
		out.append(D.song("%s/%03d.tja" % [prefix, i], 0, courses, "%s %03d" % [prefix, i]))
	return out


## 六個箱，每箱 5 首（曲種色 6,1,2,3,4,5）
func _lib() -> SongLibrary:
	return D.make_lib([_songs(5, "a"), _songs(5, "b"), _songs(5, "c"), _songs(5, "d"), _songs(5, "e"), _songs(5, "f")])


## intro：這個畫面要播開場語音；model：給了就用它（還原到某一層）
func _screen(lib: SongLibrary = null, skin: SkinLoader = null, vp := Vector2(1920, 1080), silent := true, intro := false, model: SelectModel = null) -> SongSelect:
	if lib == null:
		lib = _lib()
	var m := model
	if m == null:
		m = SelectModel.new()
		m.setup(lib, {}, settings)
	var ss := SongSelect.new()
	ss.intro_voice = intro
	ss.layout = D.layout()
	ss.viewport_override = vp
	ss.chara_time = 0.0   # 動畫時間走 chara_now()：測試時鐘，_frame／_settle 推進
	add_child_autofree(ss)
	ss.set_process(false)
	ss.setup(m, lib, skin if skin != null else _skin_with_bars(), silent)
	watch_signals(ss)
	return ss


## 基準座標 → 螢幕座標（ss.viewport_override 的視窗）
func _screen_pos(ss: SongSelect, p: Vector2) -> Vector2:
	return ss.layout.transform_for(ss.viewport_override) * p


func _touch(ss: SongSelect, p: Vector2, pressed: bool, index := 0) -> bool:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = _screen_pos(ss, p)
	e.pressed = pressed
	return ss.feed(e)


func _drag(ss: SongSelect, p: Vector2, index := 0) -> bool:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = _screen_pos(ss, p)
	return ss.feed(e)


## 按、一幀、放、一幀：點擊當下（換層動畫才剛開始）
func _tap_now(ss: SongSelect, p: Vector2) -> void:
	_touch(ss, p, true)
	_frame(ss)
	_touch(ss, p, false)
	_frame(ss)


## 推到換層動畫播完（最多 2000 幀）
func _finish(ss: SongSelect) -> void:
	for i in 2000:
		if not ss.animating():
			return
		_frame(ss)
	fail_test("動畫 2000 幀還沒播完")


## 點了就換層（_tap_now＋播完動畫）
func _tap(ss: SongSelect, p: Vector2) -> void:
	_tap_now(ss, p)
	_finish(ss)


## 返回鍵＋播完動畫；回 back() 的回傳
func _back(ss: SongSelect) -> bool:
	var r := ss.back()
	_finish(ss)
	return r


## 推 n 幀：測試時鐘（chara_time）先走 DT 再 _process（chara_time 是 NAN 的測試照真實時間）
func _frame(ss: SongSelect, n := 1) -> void:
	for i in n:
		ss.chara_time += DT
		ss._process(DT)


func _settle(ss: SongSelect) -> void:
	for i in 1200:
		ss.chara_time += DT
		ss._process(DT)
		if ss.current_scroll().settled():
			return


func _center(ss: SongSelect) -> Vector2:
	return SelectDraw.open_rect(ss.layout, 0.0, 1.0).get_center()


func _texts(ss: SongSelect) -> Array:
	return ss.current_items().filter(func(it: Dictionary) -> bool: return it.has("text")).map(func(it: Dictionary) -> String: return it["text"])


## 右上鈕縮字在進樹之前就要量對（AppMain 先 setup() 後 add_child()）：字型由皮膚在 setup() 注入（確定字型，不向系統補字），
## 字換成拉丁字好讓前提成立；進樹前的結果與進樹後重算的結果一樣
func test_button_labels_shrink_before_entering_the_tree() -> void:
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	f.allow_system_fallback = false
	var skin := _skin_with_bars()
	skin.fonts[SongSelect.FONT] = f
	var m := SelectModel.new()
	var lib := _lib()
	m.setup(lib, {}, settings)
	var ss := SongSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	ss.setup(m, lib, skin, true)
	autofree(ss)
	assert_false(ss.is_inside_tree(), "前提：還沒進樹")
	assert_same(ss._font, f, "前提：用的是注入的字型")
	var before := {}
	for key: String in ["filter", "sort"]:
		var b: Button = ss._ctrls[key]
		b.text = "WWWWWWWWWW"
		assert_gt(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SongSelect.UI_FONT).x, b.size.x - 24.0, "前提：%s 在 UI_FONT 放不下" % key)
	ss._fit_labels()
	for key: String in ["filter", "sort"]:
		var b: Button = ss._ctrls[key]
		var size := b.get_theme_font_size("font_size")
		before[key] = size
		assert_lt(size, SongSelect.UI_FONT, "%s：進樹前就縮了" % key)
		assert_lte(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, b.size.x - 24.0, "%s：進樹前就放得下" % key)
	add_child(ss)
	ss._fit_labels()
	for key: String in ["filter", "sort"]:
		assert_eq(ss._ctrls[key].get_theme_font_size("font_size"), before[key], "%s：進樹後同一個結果" % key)


func test_to_base_on_wide_screen() -> void:
	var layout := D.layout()
	assert_eq(SongSelect.to_base(layout, Vector2(2340, 1080), Vector2(210 + 960, 540)), Vector2(960, 540))
	assert_eq(SongSelect.to_base(layout, Vector2(2340, 1080), Vector2(100, 540)), Vector2(-110, 540))
	assert_eq(SongSelect.to_base(layout, Vector2(960, 540), Vector2(480, 270)), Vector2(960, 540))


func test_tap_in_black_bar_does_nothing() -> void:
	var ss := _screen(null, null, Vector2(2340, 1080))
	# 黑邊（螢幕 x＝100 → 基準 x＝−110）：按下、拖三條、放開 → 不捲、不換層
	var e := InputEventScreenTouch.new()
	e.position = Vector2(100, 540)
	e.pressed = true
	ss.feed(e)
	for i in 3:
		var d := InputEventScreenDrag.new()
		d.position = Vector2(100, 540 - ListScroll.PITCH * (i + 1))
		ss.feed(d)
		_frame(ss)
	e = e.duplicate()
	e.pressed = false
	ss.feed(e)
	_settle(ss)
	assert_eq(ss.current_scroll().pos, 0.0)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	# 同一個 x 在遊戲區裡（中間的箱）點一下會進去：確認上面不是因為點的位置剛好沒東西
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)


func test_release_outside_game_area_still_ends_the_press() -> void:
	var ss := _screen(null, null, Vector2(2340, 1080))
	var c := _center(ss)
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, ListScroll.PITCH))
	_frame(ss)
	var e := InputEventScreenTouch.new()
	e.position = Vector2(100, 540)  # 黑邊放開
	e.pressed = false
	ss.feed(e)
	_settle(ss)
	assert_true(ss.current_scroll().settled(), "放開在黑邊也要結束拖曳")
	assert_eq(ss.current_scroll().pos, roundf(ss.current_scroll().pos))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)


func test_tap_center_box_enters_songs_and_close_returns() -> void:
	var ss := _screen()
	var lib := ss.lib
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.model.box, 0)
	# 曲名層：第一首在中間（清單＝とじる＋5 首）
	assert_eq(ss.current_scroll().count, 6)
	assert_eq(ss.current_scroll().center(), 1)
	assert_eq(ss.model.song, lib.boxes[0]["songs"][0])
	# 點上一條（とじる）→ 捲到它，不關
	_tap(ss, SelectDraw.bar_rect(ss.layout, -1.0).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 0)
	# とじる在中間：點它 → 回曲種層，游標在剛剛的箱
	_tap(ss, SelectDraw.bar_rect(ss.layout, 0.0).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(ss.current_scroll().count, 6)
	assert_eq(ss.current_scroll().center(), 0)


func test_tap_other_bar_scrolls_to_it_without_entering() -> void:
	var ss := _screen()
	_tap(ss, SelectDraw.bar_rect(ss.layout, 2.0).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 2)
	assert_eq(ss.model.box, 2, "停下時游標同步給模型")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.model.box, 2)


func test_drag_scrolls_and_is_not_a_tap() -> void:
	var ss := _screen()
	var c := _center(ss)
	_touch(ss, c, true)
	for i in 8:
		_drag(ss, c - Vector2(0, ListScroll.PITCH * 2.0 * (i + 1) / 8.0))
		_frame(ss)
	_touch(ss, c - Vector2(0, ListScroll.PITCH * 2.0), false)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	_settle(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_gte(ss.current_scroll().center(), 2)
	assert_eq(ss.model.box, ss.model.box_ids()[ss.current_scroll().center()])


func test_tap_while_moving_only_stops_the_list() -> void:
	var lib := D.make_lib([_songs(40, "a")])
	var ss := _screen(lib)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	# 甩一下：快速往上拖、放開 → 慣性
	var c := _center(ss)
	_touch(ss, c, true)
	for i in 4:
		_drag(ss, c - Vector2(0, 60.0 * (i + 1)))
		_frame(ss)
	_touch(ss, c - Vector2(0, 240), false)
	_frame(ss, 2)
	assert_false(ss.current_scroll().settled(), "前提：清單還在動")
	# 還在動的時候點「這一刻在中間的那條」（照現在的捲動位置算它畫在哪）：只停下來（吸附到最近一條），不進難度面板
	var pos := ss.current_scroll().pos
	var k := float(roundi(pos)) - pos
	assert_eq(SelectDraw.hit(ss.model, pos, ss.layout, SelectDraw.open_rect(ss.layout, k, ss.anim_params()["e"]).get_center())["kind"], "center", "前提：點的是中間那條")
	_tap(ss, SelectDraw.open_rect(ss.layout, k, ss.anim_params()["e"]).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_settle(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().pos, roundf(ss.current_scroll().pos))
	# 停下之後再點就進去
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)


func test_second_finger_is_ignored() -> void:
	var ss := _screen()
	assert_true(_touch(ss, _center(ss), true, 1), "第二根手指標成已處理")
	_frame(ss)
	assert_true(_touch(ss, _center(ss), false, 1))
	assert_true(_drag(ss, _center(ss) - Vector2(0, 300), 1))
	_settle(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(ss.current_scroll().pos, 0.0)
	# 第一根手指按著時第二根手指放開，不會結束第一根的按下
	_touch(ss, _center(ss), true)
	_touch(ss, _center(ss), false, 1)
	_touch(ss, _center(ss), false)
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)


func test_mouse_left_button_taps() -> void:
	var ss := _screen()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = _screen_pos(ss, _center(ss))
	e.pressed = true
	assert_true(ss.feed(e))
	var r := e.duplicate()
	r.pressed = false
	ss.feed(r)
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	assert_false(ss.feed(right), "右鍵不處理")


func test_course_two_taps_emit_chosen_once() -> void:
	var ss := _screen()
	var m := ss.model
	assert_true(m.open_box(1))
	var sid: int = m.song_ids()[2]
	assert_true(m.open_song(sid))
	ss.refresh()
	assert_eq(m.course, "oni", "預設游標＝最高難度")
	var easy := SelectDraw.card_rect(ss.layout, 0).get_center()
	_tap(ss, easy)
	assert_eq(m.course, "easy")
	assert_signal_emit_count(ss, "chosen", 0)
	_tap(ss, easy)
	_tap(ss, easy)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_eq(get_signal_parameters(ss, "chosen", 0), [ss.lib.songs[sid], "easy"])
	assert_eq(settings.get_value(SelectModel.KEY_COURSE, ""), "easy")


## 系統取消的觸控（canceled＝true）：只結束這一下，不算點、不出聲
func _cancel(ss: SongSelect, p: Vector2, mouse := false) -> void:
	var e: InputEvent
	if mouse:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = _screen_pos(ss, p)
		mb.pressed = false
		mb.canceled = true
		e = mb
	else:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = _screen_pos(ss, p)
		t.pressed = false
		t.canceled = true
		e = t
	ss.feed(e)


func _mouse(ss: SongSelect, p: Vector2, pressed: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.position = _screen_pos(ss, p)
	mb.pressed = pressed
	ss.feed(mb)


func test_canceled_release_on_cursor_card_does_not_start() -> void:
	var ss := _screen()
	var m := ss.model
	assert_true(m.open_box(1))
	assert_true(m.open_song(m.song_ids()[2]))
	ss.refresh()
	assert_eq(m.course, "oni")
	var oni := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT["oni"]).get_center()
	var n := ss.sfx.log.size()
	_touch(ss, oni, true)
	_frame(ss)
	_cancel(ss, oni)
	_frame(ss)
	assert_signal_emit_count(ss, "chosen", 0, "取消的觸控不算點")
	assert_eq(ss.sfx.log.size(), n, "不出聲")
	_mouse(ss, oni, true)
	_frame(ss)
	_cancel(ss, oni, true)
	_frame(ss)
	assert_signal_emit_count(ss, "chosen", 0, "取消的滑鼠鍵也一樣")
	assert_eq(ss.sfx.log.size(), n)
	# 取消之後下一下照常
	_tap(ss, oni)
	assert_signal_emit_count(ss, "chosen", 1)


func test_canceled_release_on_button_does_not_open_panel() -> void:
	var ss := _screen()
	var n := ss.sfx.log.size()
	_touch(ss, _ctrl(ss, "filter"), true)
	_frame(ss)
	_cancel(ss, _ctrl(ss, "filter"))
	_frame(ss)
	assert_false(ss.panel.visible, "面板不開")
	assert_eq(ss.sfx.log.size(), n, "不出聲")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "按下狀態清掉了：下一下照常點到清單")


func test_canceled_release_after_drag_settles_on_a_bar() -> void:
	var ss := _screen()
	var c := _center(ss)
	_touch(ss, c, true)
	for i in 8:
		_drag(ss, c - Vector2(0, ListScroll.PITCH * 1.3 * (i + 1) / 8.0))
		_frame(ss)
	_cancel(ss, c - Vector2(0, ListScroll.PITCH * 1.3))
	_settle(ss)
	var s := ss.current_scroll()
	assert_true(s.settled(), "放手吸附到一條")
	assert_eq(s.pos, float(s.center()), "停在整條上")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(ss.model.box, ss.model.box_ids()[s.center()])
	assert_null(ss._press, "按下狀態清掉了")


func test_course_back_button_returns_to_songs() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	_tap(ss, ss.layout.rect("select_back").get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().center(), 1)


func test_back_rearranges_list() -> void:
	var ss := _screen()
	_tap(ss, SelectDraw.bar_rect(ss.layout, 3.0).get_center())
	_settle(ss)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_true(_back(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(ss.current_scroll().count, 6)
	assert_eq(ss.current_scroll().center(), 3)
	assert_false(ss.back(), "曲種層再退：交給呼叫端")


func test_empty_library_shows_hint() -> void:
	var ss := _screen(D.make_lib([]))
	assert_has(_texts(ss), "曲がありません。右下の「曲を追加」から zip を取り込めます")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)


func test_empty_box_tap_shows_message_and_message_expires() -> void:
	var lib := D.make_lib([[D.song("a/0.tja", 0, {"easy": 1})], _songs(2, "b")])
	var ss := _screen(lib)
	ss.model.set_filter({"course": "oni", "level_min": 1, "level_max": 10, "played": "all", "text": ""})
	ss.refresh()
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_has(_texts(ss), "条件に合う曲がありません")
	_frame(ss, int(3.1 / DT))
	assert_does_not_have(_texts(ss), "条件に合う曲がありません")



func test_long_frame_does_not_eat_message_time() -> void:
	var ss := _screen()
	ss.show_message("テスト")
	ss._process(5.0)   # 卡頓的一幀（例：載咚醬動作那幀）：訊息倒數只算 0.1 秒
	assert_eq(ss.message(), "テスト", "一個很長的幀不會讓訊息提早消失")
	_frame(ss, int((SongSelect.MESSAGE_SECONDS - 0.1 - 0.2) / DT))
	assert_eq(ss.message(), "テスト", "還沒到 3 秒")
	_frame(ss, int(0.4 / DT))
	assert_eq(ss.message(), "", "照常 3 秒後消失")

func test_plain_mode_still_navigates() -> void:
	var ss := _screen(null, FakeSkin.new({}))
	assert_false(SongSelect.is_available(FakeSkin.new({})))
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	for it in ss.current_items():
		assert_false(it.has("tex"))


func test_changing_genre_releases_previous_big_textures() -> void:
	var skin := _skin_with_bars()
	var ss := _screen(null, skin)
	assert_eq(skin.released, [])
	# 箱 0（色 6）→ 箱 1（色 1）：停下時放掉色 6 的三張大圖
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_settle(ss)
	assert_eq(ss.model.box, 1)
	assert_eq(skin.released, Array(SelectDraw.big_textures(6)))
	# 進曲名層、退回來（同一個色）：不放
	_tap(ss, _center(ss))
	_back(ss)
	assert_eq(skin.released, Array(SelectDraw.big_textures(6)))


func test_same_bar_colour_does_not_release() -> void:
	var lib := D.make_lib([_songs(2, "a"), _songs(2, "b")])
	lib.boxes[1]["bar"] = 6  # 兩個箱同色
	var skin := _skin_with_bars()
	var ss := _screen(lib, skin)
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_settle(ss)
	assert_eq(ss.model.box, 1)
	assert_eq(skin.released, [])


func test_items_are_not_rebuilt_when_nothing_changes() -> void:
	var ss := _screen()
	_frame(ss, SongSelect.WARM_FRAMES)   # 閃白預熱結束那一幀會重建一次：從那之後才量
	var n := ss.build_count
	_frame(ss, 10)
	assert_eq(ss.build_count, n, "沒動就不重建清單")
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_frame(ss, 5)
	assert_gt(ss.build_count, n, "捲動中每幀重建")


func test_refresh_resyncs_after_model_changes_lists() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	ss.model.set_text("b/00")   # 搜尋：只剩 b/000–004
	ss.refresh()
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().count, ss.model.song_ids().size() + 1)
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1)


func test_tap_in_the_last_pixel_of_a_snap_acts() -> void:
	var ss := _screen()
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())   # scroll_to 下一條
	var s := ss.current_scroll()
	for i in 1200:
		if absf(1.0 - s.pos) * ListScroll.PITCH < 1.0:
			break
		_frame(ss)
	assert_false(s.settled(), "前提：吸附還沒結束")
	assert_lt(absf(1.0 - s.pos) * ListScroll.PITCH, 1.0)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "清單看起來已停：點中間要進去")
	assert_eq(ss.model.box, 1)


func test_tap_during_long_scroll_to_only_stops() -> void:
	var ss := _screen()
	var s := ss.current_scroll()
	s.scroll_to(5)
	_frame(ss, 3)
	assert_gt(absf(5.0 - s.pos), 0.5, "前提：還差半條以上")
	var pos := s.pos
	var k := float(roundi(pos)) - pos
	_tap(ss, SelectDraw.open_rect(ss.layout, k, ss.anim_params()["e"]).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "長距離捲動中點一下只停")


func test_horizontal_drag_on_card_is_not_a_tap() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	var course := ss.model.course
	var c := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[course]).get_center()
	_touch(ss, c, true)
	for i in 6:
		_drag(ss, c + Vector2(50.0 * (i + 1), 0))
		_frame(ss)
	_touch(ss, c + Vector2(300, 0), false)
	assert_signal_emit_count(ss, "chosen", 0)
	assert_eq(ss.model.course, course)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)


func test_refresh_keeps_close_row_when_settled_on_it() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_tap(ss, SelectDraw.bar_rect(ss.layout, -1.0).get_center())
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 0, "前提：停在とじる")
	ss.model.set_filter({"course": "", "level_min": 1, "level_max": 10, "played": "all", "text": ""})
	ss.refresh()
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().center(), 0, "refresh 後還在とじる")


func test_refresh_keeps_song_when_still_listed() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_tap(ss, SelectDraw.bar_rect(ss.layout, 2.0).get_center())
	_settle(ss)
	var sid: int = ss.model.song_ids()[ss.current_scroll().center() - 1]
	assert_eq(ss.model.song, sid)
	ss.model.set_filter({"course": "", "level_min": 1, "level_max": 10, "played": "all", "text": ""})
	ss.refresh()
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(sid) + 1)
	assert_eq(ss.model.song, sid)


# ---- 右上的鈕、搜尋欄、篩選／排序面板、條件列（全部經過 feed()，跟手機同一條路） ----

func _ctrl(ss: SongSelect, key: String) -> Vector2:
	return ss.control_rect(key).get_center()


func _panel_tap(ss: SongSelect, key: String, times := 1) -> void:
	for i in times:
		_tap(ss, ss.panel.rect_of(key).get_center())


func _settings_tap(ss: SongSelect, key: String, times := 1) -> void:
	for i in times:
		_tap(ss, ss.settings_panel.rect_of(key).get_center())


## 鍵盤事件走真的 viewport（先經過 SongSelect._input，再到有焦點的 LineEdit）
func _key(ss: SongSelect, keycode: Key, unicode := 0) -> void:
	var k := InputEventKey.new()
	k.keycode = keycode
	k.unicode = unicode
	k.pressed = true
	ss.get_viewport().push_input(k)
	var up := k.duplicate()
	up.pressed = false
	ss.get_viewport().push_input(up)


func _type(ss: SongSelect, text: String) -> void:
	for ch in text:
		_key(ss, KEY_NONE, ch.unicode_at(0))


## 箱 0：前三首 おに 9、後兩首 おに 7；箱 1：五首 おに 7
func _lib_levels() -> SongLibrary:
	var a := _songs(3, "a", {"easy": 2, "oni": 9})
	a.append_array(_songs(2, "a7", {"easy": 2, "oni": 7}))
	return D.make_lib([a, _songs(5, "b")])


func test_filter_button_opens_panel_and_ok_applies() -> void:
	var ss := _screen(_lib_levels())
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().count, 6, "前提：とじる＋5 首")
	assert_false(ss.panel.visible)
	_tap(ss, _ctrl(ss, "filter"))
	assert_true(ss.panel.visible, "「絞り込み」開面板")
	_panel_tap(ss, "course:oni")
	_panel_tap(ss, "lo:+", 7)
	_panel_tap(ss, "played:unplayed")
	_panel_tap(ss, "sort:no_fc")
	assert_eq(ss.model.filter, SongFilter.default_filter(), "OK 之前不套用")
	_panel_tap(ss, "ok")
	assert_false(ss.panel.visible)
	assert_eq(ss.model.filter, {"course": "oni", "level_min": 8, "level_max": 10, "played": "unplayed", "text": ""})
	assert_eq(typeof(ss.model.filter["level_min"]), TYPE_INT)
	assert_eq(ss.model.sort, "no_fc")
	# 清單照新條件重排：とじる＋おに 9 的三首
	assert_eq(ss.current_scroll().count, 4)
	assert_eq(ss.model.song_ids().size(), 3)
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1)
	assert_true(ss.control_visible("row"), "條件列出現")
	assert_eq(ss.condition_text(), "おに ★8–10 未プレイ フルコンボ未達成順")
	# 再改一次：條件列跟著換（排版快取只略過同一串）
	_tap(ss, _ctrl(ss, "filter"))
	_panel_tap(ss, "played:all")
	_panel_tap(ss, "ok")
	assert_eq(ss.condition_text(), "おに ★8–10 フルコンボ未達成順")


func test_sort_button_opens_the_same_panel() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "sort"))
	assert_true(ss.panel.visible)
	_panel_tap(ss, "sort:no_perfect")
	_panel_tap(ss, "ok")
	assert_eq(ss.model.sort, "no_perfect")
	assert_true(SongFilter.is_default(ss.model.filter))
	assert_true(ss.control_visible("row"), "只換排序也顯示條件列（✕ 會把它清掉）")
	assert_eq(ss.condition_text(), "全良未達成順")
	_tap(ss, _ctrl(ss, "clear"))
	assert_eq(ss.model.sort, "name", "✕ 也把排序回到名前順")
	assert_false(ss.control_visible("row"))


func test_tap_outside_panel_closes_without_applying() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "filter"))
	_panel_tap(ss, "course:oni")
	_panel_tap(ss, "sort:no_fc")
	var r := ss.panel.get_rect()
	_tap(ss, Vector2(r.position.x - 100, r.end.y - 50))  # 面板左邊、沒有條的地方
	assert_false(ss.panel.visible)
	assert_eq(ss.model.filter, SongFilter.default_filter())
	assert_eq(ss.model.sort, "name")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)


func test_panel_open_blocks_bar_taps_and_back_closes_it_first() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "filter"))
	assert_true(ss.panel.visible)
	# 中間的箱在面板底下（面板裡、不在按鈕上）：不進箱、面板留著
	assert_true(ss.panel.get_rect().has_point(_center(ss)), "前提：中間箱被面板蓋住")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_true(ss.panel.visible)
	# 面板外的一條（第 2 條）：只關面板，不捲過去
	var bar := SelectDraw.bar_rect(ss.layout, 2.0).get_center()
	assert_false(ss.panel.get_rect().has_point(bar), "前提：第 2 條在面板外")
	_tap(ss, bar)
	assert_false(ss.panel.visible)
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 0, "面板開著時點的條不動作")
	assert_eq(ss.model.box, 0)
	# 對照：面板關著時同一點會捲到那條
	_tap(ss, bar)
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 2)
	# back()：先關面板、層不變
	_tap(ss, _ctrl(ss, "filter"))
	assert_true(ss.panel.visible)
	assert_true(ss.back())
	assert_false(ss.panel.visible)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(ss.model.filter, SongFilter.default_filter(), "返回鍵關面板不套用")
	assert_false(ss.back(), "面板關了之後：曲種層再退交給呼叫端")


func test_drag_starting_on_button_does_not_scroll_or_activate() -> void:
	var ss := _screen()
	var b := _ctrl(ss, "filter")
	_touch(ss, b, true)
	for i in 6:
		_drag(ss, b + Vector2(0, ListScroll.PITCH * 0.5 * (i + 1)))
		_frame(ss)
	_touch(ss, b + Vector2(0, ListScroll.PITCH * 3.0), false)
	_settle(ss)
	assert_eq(ss.current_scroll().pos, 0.0, "從鈕開始的拖曳不捲清單")
	assert_false(ss.panel.visible, "拖走了不算按")
	# 拖出 slop 又回到同一個鈕上放開：也不算按
	_touch(ss, b, true)
	_drag(ss, b + Vector2(0, ListScroll.TAP_SLOP * 3.0))
	_frame(ss)
	_drag(ss, b)
	_touch(ss, b, false)
	assert_false(ss.panel.visible, "超過 slop 就不是點")
	assert_eq(ss.current_scroll().pos, 0.0)


func test_drag_from_list_onto_button_does_not_activate() -> void:
	var ss := _screen()
	var c := _center(ss)
	var b := _ctrl(ss, "filter")
	_touch(ss, c, true)
	for i in 8:
		_drag(ss, c.lerp(b, (i + 1) / 8.0))
		_frame(ss)
	_touch(ss, b, false)
	assert_false(ss.panel.visible, "從清單拖到鈕上放開不按鈕")


func test_button_tap_does_not_stop_moving_list() -> void:
	var lib := D.make_lib([_songs(40, "a")])
	var ss := _screen(lib)
	_tap(ss, _center(ss))
	var c := _center(ss)
	_touch(ss, c, true)
	for i in 4:
		_drag(ss, c - Vector2(0, 60.0 * (i + 1)))
		_frame(ss)
	_touch(ss, c - Vector2(0, 240), false)
	_frame(ss, 2)
	assert_false(ss.current_scroll().settled(), "前提：清單還在動")
	_touch(ss, _ctrl(ss, "filter"), true)
	_touch(ss, _ctrl(ss, "filter"), false)
	assert_true(ss.panel.visible, "清單在動時鈕照樣一點就開")
	assert_true(ss.current_scroll().moving(), "按鈕不會停下底下的清單")


func test_mouse_click_on_button_same_as_touch() -> void:
	var ss := _screen(null, null, Vector2(2340, 1080))
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = _screen_pos(ss, _ctrl(ss, "filter"))
	e.pressed = true
	assert_true(ss.feed(e))
	var r := e.duplicate()
	r.pressed = false
	assert_true(ss.feed(r))
	assert_true(ss.panel.visible, "滑鼠左鍵點鈕＝觸控點鈕（寬螢幕，座標換回基準）")
	e = e.duplicate()
	e.position = _screen_pos(ss, ss.panel.rect_of("course:hard").get_center())
	ss.feed(e)
	r = e.duplicate()
	r.pressed = false
	ss.feed(r)
	e = e.duplicate()
	e.position = _screen_pos(ss, ss.panel.rect_of("ok").get_center())
	ss.feed(e)
	r = e.duplicate()
	r.pressed = false
	ss.feed(r)
	assert_eq(ss.model.filter["course"], "hard")


func test_condition_row_only_when_not_default_and_clear_resets() -> void:
	var ss := _screen()
	assert_false(ss.control_visible("row"), "預設條件：沒有條件列")
	assert_false(ss.control_visible("clear"))
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	f["level_min"] = 8
	ss.model.set_filter(f)
	ss.model.set_sort("no_fc")
	ss.model.set_text("b/00")
	ss.refresh()
	assert_true(ss.control_visible("row"))
	assert_true(ss.control_visible("clear"))
	assert_eq(ss.condition_text(), "おに ★8–10 フルコンボ未達成順 「b/00」")
	assert_eq(ss.model.box, SelectModel.SEARCH_BOX)
	_tap(ss, _ctrl(ss, "clear"))
	assert_true(SongFilter.is_default(ss.model.filter), "✕ → clear_conditions()")
	assert_eq(ss.model.sort, "name", "✕ → 排序也回名前順（條件列列出的就是 ✕ 清掉的）")
	assert_false(ss.control_visible("row"))
	assert_false(ss.control_visible("clear"))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "搜尋字也清掉：離開搜尋箱")
	assert_eq(ss.current_scroll().count, ss.model.box_ids().size(), "清單照模型重設")


## 鈕上的字不管哪個字型都放得進鈕（plain 的後備字型「絞り込み」「並び替え」曾被截成「絞り込」「並び替」）：放不下就縮字
func _assert_labels_fit(ss: SongSelect, font: Font) -> void:
	for key: String in ["search", "filter", "sort", "settings", "clear", "search_ok"]:
		var b: Button = ss._ctrls[key]
		var size := b.get_theme_font_size("font_size")
		var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var room := b.size.x - 24.0   # 鈕的 stylebox 左右 content_margin 各 12
		assert_lte(w, room, "%s：字寬 %.1f ≤ 鈕內寬 %.1f（字級 %d）" % [key, w, room, size])
		assert_lte(size, SongSelect.UI_FONT, "%s：放得下就不放大" % key)


func test_button_labels_fit_with_fallback_font() -> void:
	var ss := _screen()
	assert_eq(ss._font, ThemeDB.fallback_font, "前提：plain／沒有皮膚字型 → 後備字型")
	_assert_labels_fit(ss, ThemeDB.fallback_font)
	# 「検索」在 108 寬的鈕裡後備字型下縮到 35；這條守的是「放得下就不縮」→ 用還放得下的 ×
	assert_eq(ss._ctrls["clear"].get_theme_font_size("font_size"), SongSelect.UI_FONT, "放得下的照原字級")


func test_button_labels_fit_with_a_wide_font() -> void:
	# 比後備字型寬一倍的字型（換皮膚也一樣）：每個鈕各自縮到放得下
	var wide := FontVariation.new()
	wide.base_font = ThemeDB.fallback_font
	wide.variation_transform = Transform2D(Vector2(2.0, 0), Vector2(0, 1), Vector2.ZERO)
	var ss := _screen()
	ss._font = wide
	ss._fit_labels()
	_assert_labels_fit(ss, wide)


func test_search_submit_enters_search_box() -> void:
	var ss := _screen()
	assert_false(ss.search_open())
	_tap(ss, _ctrl(ss, "search"))
	assert_true(ss.search_open(), "「検索」開搜尋欄")
	assert_true(ss.search_field().has_focus(), "搜尋欄拿到焦點（手機上會叫出鍵盤）")
	assert_eq(ss.search_field().text, "")
	var k := InputEventKey.new()
	k.keycode = KEY_B
	k.pressed = true
	assert_false(ss.feed(k), "鍵盤事件不歸 feed 管")
	_type(ss, "b/00")
	assert_eq(ss.search_field().text, "b/00", "打字送到搜尋欄（SongSelect 沒吞掉）")
	assert_eq(ss.model.filter["text"], "", "Enter 之前不套用")
	_key(ss, KEY_ENTER)
	assert_false(ss.search_open(), "送出後關閉")
	assert_eq(ss.model.box, SelectModel.SEARCH_BOX)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.model.filter["text"], "b/00")
	assert_eq(ss.current_scroll().count, 6, "とじる＋b/000–004")
	# 再開：帶出目前的字；清空送出＝清掉搜尋
	_tap(ss, _ctrl(ss, "search"))
	assert_eq(ss.search_field().text, "b/00")
	for i in 4:
		_key(ss, KEY_BACKSPACE)
	assert_eq(ss.search_field().text, "")
	_key(ss, KEY_ENTER)
	assert_eq(ss.model.filter["text"], "")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)


func test_search_closes_without_applying_on_outside_tap_esc_and_back() -> void:
	var ss := _screen()
	# 欄外點一下（中間的箱）：關、不套用、底下的箱不進去
	_tap(ss, _ctrl(ss, "search"))
	_type(ss, "zz")
	_tap(ss, _center(ss))
	assert_false(ss.search_open())
	assert_eq(ss.model.filter["text"], "")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	# 欄裡點一下：還開著、焦點還在
	_tap(ss, _ctrl(ss, "search"))
	_tap(ss, _ctrl(ss, "field"))
	assert_true(ss.search_open())
	assert_true(ss.search_field().has_focus())
	# Esc（LineEdit 自己吃掉）：關、不套用
	_type(ss, "zz")
	_key(ss, KEY_ESCAPE)
	assert_false(ss.search_open(), "Esc 關搜尋欄")
	assert_eq(ss.model.filter["text"], "")
	# back()：先關搜尋欄、層不變
	_tap(ss, _ctrl(ss, "search"))
	_type(ss, "zz")
	assert_true(ss.back())
	assert_false(ss.search_open())
	assert_eq(ss.model.filter["text"], "")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_false(ss.back())


func test_buttons_hidden_on_course_panel() -> void:
	var ss := _screen()
	for key in ["search", "filter", "sort"]:
		assert_true(ss.control_visible(key), key)
	_tap(ss, _center(ss))
	assert_true(ss.control_visible("filter"), "曲名層也顯示")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	for key in ["search", "filter", "sort"]:
		assert_false(ss.control_visible(key), key)
	_tap(ss, _ctrl(ss, "filter"))
	assert_false(ss.panel.visible, "看不到的鈕點了沒反應")
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	_back(ss)
	assert_true(ss.control_visible("filter"))


func test_controls_inside_game_area_and_tall_enough() -> void:
	var ss := _screen()
	var area := Rect2(Vector2.ZERO, ss.layout.base())
	for key in ["search", "filter", "sort", "settings", "clear", "field"]:
		var r := ss.control_rect(key)
		assert_gte(r.size.y, 96.0, key)
		assert_true(area.encloses(r), key)
	# 不蓋到中間那條（展開的箱／曲名）
	var open := SelectDraw.open_rect(ss.layout, 0.0, 1.0)
	for key in ["search", "filter", "sort", "clear", "row"]:
		assert_false(ss.control_rect(key).intersects(open), key)


func test_top_right_buttons_do_not_overlap_song_bars() -> void:
	var ss := _screen()
	_settle(ss)
	for key in ["search", "filter", "sort", "settings"]:
		var r := ss.control_rect(key)
		for k in [-1.0, -2.0, -3.0]:
			var bar := SelectDraw.bar_rect(ss.layout, k)
			assert_false(r.intersects(bar), "%s 不壓曲名條 k=%s（%s vs %s）" % [key, k, r, bar])


func test_invisible_clear_and_row_on_course_panel() -> void:
	var ss := _screen()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	ss.model.set_filter(f)
	ss.model.set_sort("no_fc")
	ss.refresh()
	assert_true(ss.control_visible("row"), "前提：曲種層有條件列")
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_false(ss.control_visible("row"), "難度面板不顯示條件列")
	assert_false(ss.control_visible("clear"))
	_tap(ss, _ctrl(ss, "clear"))   # 看不到的 ✕：點了不清條件
	assert_eq(ss.model.filter["course"], "oni")
	assert_eq(ss.model.sort, "no_fc")


## 控制項實際畫在螢幕上的位置＝遊戲區的轉換套在基準矩形上；在那裡觸控就按得到（_ui 的縮放／位置錯了會紅）
func _assert_on_screen(vp: Vector2) -> void:
	var ss := _screen(null, null, vp)
	var t := ss.layout.transform_for(vp)
	for key in ["search", "filter", "sort"]:
		var want: Rect2 = t * ss.control_rect(key)
		var got := ss.control_node(key).get_global_rect()
		assert_almost_eq(got.position, want.position, Vector2(0.01, 0.01), "%s %s" % [vp, key])
		assert_almost_eq(got.size, want.size, Vector2(0.01, 0.01), "%s %s" % [vp, key])
	var e := InputEventScreenTouch.new()
	e.position = ss.control_node("filter").get_global_rect().get_center()
	e.pressed = true
	ss.feed(e)
	var r := e.duplicate()
	r.pressed = false
	ss.feed(r)
	assert_true(ss.panel.visible, "%s：點螢幕上鈕的中心就按到" % vp)
	var p := ss.panel.get_global_rect()
	assert_almost_eq(p.position, t * ss.panel.get_rect().position, Vector2(0.01, 0.01))


func test_controls_on_screen_at_half_scale() -> void:
	_assert_on_screen(Vector2(960, 540))


func test_controls_on_screen_on_wide_screen() -> void:
	_assert_on_screen(Vector2(2340, 1080))


func test_search_ok_button_submits_field_text() -> void:
	var ss := _screen()
	assert_false(ss.control_visible("search_ok"))
	_tap(ss, _ctrl(ss, "search"))
	assert_true(ss.control_visible("search_ok"), "搜尋欄旁的 OK")
	ss.search_field().text = "b/00"
	_tap(ss, _ctrl(ss, "search_ok"))
	assert_false(ss.search_open(), "OK 送出後關閉")
	assert_false(ss.control_visible("search_ok"))
	assert_eq(ss.model.filter["text"], "b/00")
	assert_eq(ss.model.box, SelectModel.SEARCH_BOX)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	var r := ss.control_rect("search_ok")
	assert_gte(r.size.y, 96.0)
	assert_true(Rect2(Vector2.ZERO, ss.layout.base()).encloses(r))
	assert_false(r.intersects(ss.control_rect("field")), "在欄的右邊、不重疊")
	assert_false(r.intersects(ss.control_rect("search")), "不碰「検索」鈕")


func test_tap_on_field_while_editing_keeps_it_open() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "search"))
	_type(ss, "zz")
	assert_true(ss.search_field().is_editing(), "前提：編輯中")
	_tap(ss, _ctrl(ss, "field"))
	await wait_process_frames(2)   # LineEdit 的 editing_toggled 有延後發的（unedit 那種）：讓它真的跑過幾幀
	assert_true(ss.search_open(), "再點欄：不關")
	assert_true(ss.search_field().has_focus())
	assert_true(ss.search_field().is_editing(), "不切掉編輯")
	assert_eq(ss.search_field().text, "zz", "打的字還在")
	assert_false(ss.search_field().context_menu_enabled, "不開引擎自己的右鍵選單")


# ---- 聲音與試聽 ----
# 路徑寫死（不讀 SongSelect 的常數）。silent 的畫面看 sfx.log；要看「真的在播」的用 AudioSkin（每個音檔都回一段 5 秒 WAV）＋假的試聽 loader。

const BGM := "Sound/BGM/SongSelect.ogg"
const KA := "Sound/Taiko/0.Taiko/ka.ogg"
const DON := "Sound/Taiko/0.Taiko/don.ogg"
const DECIDE := "Sound/SongSelect/DecideSong.ogg"
const START := "Sound/SongSelect/DecideDifficulty.ogg"
const CANCEL := "Sound/Cancel.ogg"
const FLIP := "Sound/SongSelect/UraFlip.ogg"


static func _wav(sec: float) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 44100
	var data := PackedByteArray()
	data.resize(int(44100 * sec) * 2)
	w.data = data
	return w


## 貼圖照 FakeSkin（有條）；每個音檔都有（5 秒：斷言「在播」時，負載下音訊執行緒不能先把它播完）
class AudioSkin extends FakeSkin:
	func _init() -> void:
		super({"Image/02.SongSelect/Bar/0.png": Vector2i(938, 133)})

	func audio(rel: String) -> AudioStream:
		if not _audio.has(rel):
			_audio[rel] = preload("res://test/unit/test_song_select.gd")._wav(5.0)
		return _audio[rel]


## 試聽的假 loader（worker 執行緒叫；一次只有一個在跑）：記路徑、回 3 秒 WAV
class PreviewLoader extends RefCounted:
	var calls: Array[String] = []

	func load_audio(path: String) -> AudioStream:
		calls.append(path)
		return preload("res://test/unit/test_song_select.gd")._wav(3.0)


## 進中間那箱、不播換層動畫（直接翻模型＋refresh）：試聽的 DWELL 從這一刻算（點進去的話翻在動畫中途，播完時已過 DWELL）
func _open_box_now(ss: SongSelect) -> void:
	assert_true(ss.model.open_box(ss.model.box_ids()[ss.current_scroll().center()]), "前提：進箱")
	ss.refresh()


func _rels(ss: SongSelect) -> Array:
	return ss.sfx.log.map(func(e: Dictionary) -> String: return e["rel"])


## 從第 n 筆起新增的 log（rel）
func _since(ss: SongSelect, n: int) -> Array:
	return _rels(ss).slice(n)


func _audible(lib: SongLibrary = null) -> Array:
	var ss := _screen(lib, AudioSkin.new(), Vector2(1920, 1080), false)
	var fake := PreviewLoader.new()
	ss.preview.loader = fake.load_audio
	watch_signals(ss.preview)
	return [ss, fake]


## 推幀直到試聽開播（等 worker）；回是否開播
func _until_preview(ss: SongSelect, max_sec := 3.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(max_sec * 1000)
	while not ss.preview.is_playing() and Time.get_ticks_msec() < deadline:
		_frame(ss)
		OS.delay_msec(1)
	return ss.preview.is_playing()


func _song_audio(ss: SongSelect, sid: int) -> String:
	var song: Dictionary = ss.lib.songs[sid]
	return ss.lib.abs_path(song).get_base_dir().path_join(song["wave"])


func test_cues() -> void:
	var lib := D.make_lib([[D.song("a/0.tja", 0, {"easy": 2, "oni": 7, "ura": 9}, "A0"), D.song("a/1.tja", 0, {"easy": 2, "oni": 7}, "A1")]])
	var ss := _screen(lib)
	assert_eq(_rels(ss), [BGM], "進畫面播 BGM")
	var n := ss.sfx.log.size()
	_tap(ss, _center(ss))   # 進箱
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(_since(ss, n), [DON], "進箱：只有咚（沒有語音）")
	n = ss.sfx.log.size()
	_tap(ss, _center(ss))   # 進歌（難度面板）
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(_since(ss, n), [DON, DECIDE], "進難度面板：點下咚，面板淡入時 DecideSong")
	n = ss.sfx.log.size()
	_tap(ss, SelectDraw.card_rect(ss.layout, 0).get_center())   # 游標移到 easy
	assert_eq(ss.model.course, "easy")
	assert_eq(_since(ss, n), [KA], "移游標")
	n = ss.sfx.log.size()
	_tap(ss, SelectDraw.flip_rect(ss.layout).get_center())
	assert_eq(_since(ss, n), [FLIP], "切換裏")
	n = ss.sfx.log.size()
	assert_true(_back(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(_since(ss, n), [CANCEL], "返回（難度面板 → 曲名層）")
	# 曲名層的とじる、曲種層的返回
	var ss2 := _screen(lib)
	_tap(ss2, _center(ss2))
	n = ss2.sfx.log.size()
	assert_true(_back(ss2))
	assert_eq(_since(ss2, n), [CANCEL], "返回（曲名層 → 曲種層）")
	n = ss2.sfx.log.size()
	assert_false(ss2.back(), "曲種層：交給呼叫端（關 App）")
	assert_eq(_since(ss2, n), [], "關 App 的返回不出聲")
	# 沒有裏的歌：flip 的位置點下去什麼都沒發生 → 不出聲
	var ss3 := _screen(lib)
	_tap(ss3, _center(ss3))
	_tap(ss3, SelectDraw.bar_rect(ss3.layout, 1.0).get_center())
	_settle(ss3)
	assert_eq(ss3.model.song, 1, "前提：第二首（沒有裏）")
	_tap(ss3, _center(ss3))
	assert_eq(ss3.model.layer, SelectModel.Layer.COURSES)
	n = ss3.sfx.log.size()
	_tap(ss3, SelectDraw.flip_rect(ss3.layout).get_center())
	assert_eq(_since(ss3, n), [], "沒動作的點不出聲")
	# 開打（最後做：開打會把歌與難度存進設定檔，之後建的畫面會直接開在那首）
	n = ss.sfx.log.size()
	_tap(ss, _center(ss))
	_tap(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center())   # 游標所在的卡：開打
	assert_signal_emit_count(ss, "chosen", 1)
	assert_eq(_since(ss, n), [DON, DECIDE, DON, START], "開打：咚與 DecideDifficulty 一起（前面是進面板的咚與 DecideSong）")


## 右上的鈕、面板、搜尋欄、×
func test_control_cues() -> void:
	var ss := _screen()
	var n := ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "filter"))
	assert_eq(_since(ss, n), [DON], "開面板：咚，不是語音")
	n = ss.sfx.log.size()
	_panel_tap(ss, "course:oni")
	assert_eq(_since(ss, n), [KA], "選項")
	n = ss.sfx.log.size()
	_panel_tap(ss, "course:oni")
	assert_eq(_since(ss, n), [], "點已選的選項：沒變 → 不出聲")
	_panel_tap(ss, "lo:-")
	assert_eq(_since(ss, n), [], "−到底：沒變 → 不出聲")
	_panel_tap(ss, "lo:+")
	assert_eq(_since(ss, n), [KA], "＋")
	n = ss.sfx.log.size()
	_panel_tap(ss, "ok")
	assert_false(ss.panel.visible)
	assert_eq(_since(ss, n), [DON], "面板 OK")
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "sort"))
	var r := ss.panel.get_rect()
	_tap(ss, Vector2(r.position.x - 100, r.end.y - 50))
	assert_false(ss.panel.visible)
	assert_eq(_since(ss, n), [DON, CANCEL], "開面板、點外面關掉")
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "filter"))
	assert_true(ss.back())
	assert_eq(_since(ss, n), [DON, CANCEL], "back() 關面板：一聲 Cancel")
	n = ss.sfx.log.size()
	assert_true(ss.control_visible("clear"), "前提：有條件 → ×")
	_tap(ss, _ctrl(ss, "clear"))
	assert_eq(_since(ss, n), [CANCEL], "×")
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "search"))
	assert_eq(_since(ss, n), [DON], "開搜尋欄")
	n = ss.sfx.log.size()
	_tap(ss, _center(ss))
	assert_false(ss.search_open())
	assert_eq(_since(ss, n), [CANCEL], "搜尋欄沒套用就關")
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "search"))
	assert_true(ss.back())
	assert_eq(_since(ss, n), [DON, CANCEL], "back() 關搜尋欄：一聲 Cancel")
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "search"))
	_type(ss, "b/00")
	_tap(ss, _ctrl(ss, "search_ok"))
	assert_eq(ss.model.filter["text"], "b/00")
	assert_eq(_since(ss, n), [DON, DON], "開搜尋欄、送出")


# ---- sfx 波（2026-12-07）：選曲聲音、曲種語音、開場語音 ----
const INTRO := "Sound/SongSelect/SelectStart.ogg"


static func _genre(n: int) -> String:
	return "Sound/SongSelect/Genre/%d.ogg" % n


## 沒有曲種語音檔的皮膚（其餘照 AudioSkin）
class NoGenreSkin extends AudioSkin:
	func audio(rel: String) -> AudioStream:
		return null if rel.contains("/Genre/") else super(rel)


func _genre_log(ss: SongSelect, n := 0) -> Array:
	return _since(ss, n).filter(func(r: String) -> bool: return r.contains("/Genre/"))


## 還原在難度面板的畫面（_lib 的第 2 箱第 3 首；靜音）
func _courses_screen(intro := false) -> SongSelect:
	var lib := _lib()
	var m := SelectModel.new()
	m.setup(lib, {}, settings)
	assert_true(m.open_box(1))
	m.song = m.song_ids()[2]
	assert_true(m.open_song(m.song))
	return _screen(lib, null, Vector2(1920, 1080), true, intro, m)


func test_open_panel_plays_don_then_decide_song_at_fade_in() -> void:
	var ss := _screen()
	_on_first_song(ss)
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT   # 點下那一刻
	assert_eq(_since(ss, n), [DON], "點下去只有咚")
	_until(ss, t0 + 1.24)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "前提：1.0 秒已翻")
	assert_eq(float(ss.anim_params()["panel_a"]), 0.0, "前提：面板還沒開始淡入")
	assert_eq(_since(ss, n), [DON], "淡入前沒有 DecideSong（不在 flip 的 1.0 秒）")
	_until(ss, t0 + 1.28)
	assert_gt(float(ss.anim_params()["panel_a"]), 0.0, "前提：面板開始淡入了")
	assert_eq(_since(ss, n), [DON, DECIDE], "面板開始淡入（點下起 76 幀＝1.2667 秒）DecideSong")
	_finish(ss)
	_frame(ss, 60)
	assert_eq(_count(ss, DECIDE, n), 1, "只一次")


## animating() 期間 back() 被吃掉 → 「淡入前返回」做不到：面板照開、DecideSong 照播一次、沒有 Cancel
func test_back_before_fade_in_is_swallowed_and_decide_song_still_plays_once() -> void:
	var ss := _screen()
	_on_first_song(ss)
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 0.5)
	assert_true(ss.back(), "動畫中返回：吃掉")
	assert_eq(_count(ss, CANCEL, n), 0)
	_until(ss, t0 + 1.28)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(_since(ss, n), [DON, DECIDE])


func test_decide_song_cue_follows_anim_speed() -> void:
	var ss := _screen()
	_on_first_song(ss)
	ss.anim.set_anim_speed(2.0)
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 0.60)
	assert_eq(_count(ss, DECIDE, n), 0, "2 倍速：0.6333 秒之前沒有")
	_until(ss, t0 + 0.66)
	assert_eq(_count(ss, DECIDE, n), 1, "2 倍速：0.6333 秒")


func test_decide_song_not_played_when_panel_was_not_opened_by_a_tap() -> void:
	var ss := _courses_screen()
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "前提：還原在難度面板")
	_frame(ss, 400)
	assert_eq(_count(ss, DECIDE), 0, "不是這次點擊開的面板")
	ss.refresh()
	_frame(ss, 400)
	assert_eq(_count(ss, DECIDE), 0, "refresh() 也不播")


func test_resetup_before_fade_in_drops_the_pending_decide_song() -> void:
	var ss := _screen()
	_on_first_song(ss)
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 1.10)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "前提：已翻、DecideSong 還沒到")
	ss.setup(ss.model, ss.lib, ss._skin, true)   # 畫面重建：待播的語音不跟過去
	_until(ss, t0 + 1.50)
	assert_eq(_count(ss, DECIDE), 0, "setup() 清了 log：從頭數")


func test_genre_voice_plays_for_the_box_the_user_scrolled_to() -> void:
	var a := _audible()
	var ss: SongSelect = a[0]
	_frame(ss, 30)
	assert_eq(_genre_log(ss), [], "剛開 App 停著的那一箱：不播")
	var n := ss.sfx.log.size()
	ss.current_scroll().scroll_to(1)
	_settle(ss)
	_frame(ss, 30)
	assert_eq(ss.model.box, 1, "前提：游標換到第 2 箱")
	assert_eq(_genre_log(ss, n), [_genre(1)], "箱 1 的曲種色 1")
	assert_true(ss.sfx.is_playing(_genre(1)))
	ss.current_scroll().scroll_to(3)
	_settle(ss)
	_frame(ss, 30)
	assert_eq(_genre_log(ss, n), [_genre(1), _genre(3)], "箱 3 的曲種色 3")


func test_genre_voice_not_played_for_enter_exit_refresh_or_bounce() -> void:
	var a := _audible()
	var ss: SongSelect = a[0]
	ss.current_scroll().scroll_to(2)
	_settle(ss)
	_frame(ss, 30)
	var n := ss.sfx.log.size()
	# 進箱、從箱裡返回曲種層（EXIT_BOX）
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_back(ss)
	_frame(ss, 60)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(_genre_log(ss, n), [], "進箱與返回曲種層不播")
	# 清單重建造成的游標變動：使用者拖了一下（stepped）之後模型的箱被換掉再 refresh
	var c := _center(ss)
	_touch(ss, c, true)
	_frame(ss)
	_drag(ss, c - Vector2(0, ListScroll.PITCH * 1.2))
	_frame(ss)
	ss.model.box = 99
	ss.refresh()
	_touch(ss, c, false)
	_frame(ss, 60)
	assert_eq(_genre_log(ss, n), [], "refresh() 造成的游標變動不播")
	# 拖一下又彈回同一箱
	ss.model.box = ss.model.box_ids()[ss.current_scroll().center()]
	ss.refresh()
	_frame(ss, 30)
	n = ss.sfx.log.size()
	c = _center(ss)
	_touch(ss, c, true)
	_frame(ss)
	_drag(ss, c - Vector2(0, ListScroll.PITCH * 0.7))
	_frame(ss)
	_drag(ss, c)
	_frame(ss)
	_touch(ss, c, false)
	_settle(ss)
	_frame(ss, 30)
	assert_eq(_genre_log(ss, n), [], "游標沒換：不播")


func test_genre_voice_not_played_for_bar_zero_other_bars_or_search_box() -> void:
	var lib := _lib()
	lib.boxes[1]["bar"] = 0
	lib.boxes[2]["bar"] = 9
	var a := _audible(lib)
	var ss: SongSelect = a[0]
	for k in [1, 2]:
		ss.current_scroll().scroll_to(k)
		_settle(ss)
		_frame(ss, 30)
		assert_eq(ss.model.box, k, "前提：游標到箱 %d" % k)
	assert_eq(_genre_log(ss), [], "bar 0（未分類）與 bar 9（系統箱）不播")
	ss.model.set_text("a")   # 搜尋箱排曲種層的第一個；set_text 自己把游標放進搜尋箱（曲名層），這裡退回曲種層停在箱 0 再讓使用者捲過去
	ss.model.layer = SelectModel.Layer.GENRES
	ss.model.box = 0
	ss.refresh()
	assert_eq(ss.model.box_ids()[0], SelectModel.SEARCH_BOX, "前提：搜尋箱排第一個")
	var n := ss.sfx.log.size()
	ss.current_scroll().scroll_to(0)
	_settle(ss)
	_frame(ss, 30)
	assert_eq(ss.model.box, SelectModel.SEARCH_BOX, "前提：使用者捲到搜尋箱")
	assert_eq(_genre_log(ss, n), [], "搜尋結果箱不播")


func test_genre_voice_file_missing_is_not_played() -> void:
	var a := _screen(null, NoGenreSkin.new(), Vector2(1920, 1080), false)
	var fake := PreviewLoader.new()
	a.preview.loader = fake.load_audio
	a.current_scroll().scroll_to(1)
	_settle(a)
	_frame(a, 30)
	assert_eq(a.model.box, 1)
	var e: Dictionary = a.sfx.log.filter(func(x: Dictionary) -> bool: return x["rel"] == _genre(1))[0]
	assert_false(e["ok"], "檔不存在：沒播")
	assert_false(a.sfx.is_playing(_genre(1)))


func test_voices_share_one_channel_and_entering_a_box_stops_them() -> void:
	var a := _audible()
	var ss: SongSelect = a[0]
	ss.current_scroll().scroll_to(1)
	_settle(ss)
	_frame(ss, 30)
	assert_true(ss.sfx.is_playing(_genre(1)), "前提：曲種語音 1 在播")
	ss.current_scroll().scroll_to(2)
	_settle(ss)
	_frame(ss, 30)
	assert_true(ss.sfx.is_playing(_genre(2)))
	assert_false(ss.sfx.is_playing(_genre(1)), "新語音開始：舊的被停")
	_tap_now(ss, _center(ss))   # 進箱
	assert_false(ss.sfx.is_playing(_genre(2)), "進箱：語音被停")
	assert_true(ss.sfx.is_playing(DON), "咚不受影響")
	assert_true(ss.sfx.is_playing(BGM), "BGM 不受影響")


func test_intro_voice_is_one_channel_with_genre_voice() -> void:
	var ss: SongSelect = _screen(null, AudioSkin.new(), Vector2(1920, 1080), false, true)
	var fake := PreviewLoader.new()
	ss.preview.loader = fake.load_audio
	_until(ss, 1.9)
	assert_true(ss.sfx.is_playing(INTRO), "前提：開場語音在播")
	ss.current_scroll().scroll_to(1)
	_settle(ss)
	_frame(ss, 30)
	assert_true(ss.sfx.is_playing(_genre(1)))
	assert_false(ss.sfx.is_playing(INTRO), "曲種語音開始：開場語音被停")


func test_intro_voice_plays_once_after_the_delay() -> void:
	var ss := _screen(null, null, Vector2(1920, 1080), true, true)
	_until(ss, 1.80)
	assert_eq(_count(ss, INTRO), 0, "BGM 開始後 1.87 秒之前沒有")
	_until(ss, 1.90)
	assert_eq(_count(ss, INTRO), 1, "1.87 秒")
	_until(ss, 8.0)
	assert_eq(_count(ss, INTRO), 1, "只一次")


func test_intro_voice_off_by_default() -> void:
	var ss := _screen()
	_until(ss, 8.0)
	assert_eq(_count(ss, INTRO), 0, "不是第一次建的畫面：不播")


func test_intro_voice_dropped_when_user_decides_before_it_is_due() -> void:
	var ss := _screen(null, null, Vector2(1920, 1080), true, true)
	_until(ss, 1.0)
	_tap_now(ss, _center(ss))   # 進箱
	_until(ss, 8.0)
	assert_eq(_count(ss, INTRO), 0, "進箱：這次不播")
	var ss2 := _courses_screen(true)
	_until(ss2, 0.3)
	_tap_now(ss2, SelectDraw.card_rect(ss2.layout, SelectDraw.COURSE_SLOT[ss2.model.course]).get_center())   # 開打
	_until(ss2, 8.0)
	assert_eq(_count(ss2, INTRO), 0, "開打：這次不播")
	var ss3 := _screen(null, null, Vector2(1920, 1080), true, true)
	_until(ss3, 0.3)
	ss3.current_scroll().scroll_to(2)
	_settle(ss3)
	_until(ss3, 2.5)
	assert_eq(_count(ss3, INTRO), 1, "只捲動不取消")


func test_scrolling_plays_ka_once_per_bar() -> void:
	var ss := _screen()   # 曲種層 6 箱
	var c := _center(ss)
	var n := ss.sfx.log.size()
	_touch(ss, c, true)
	for i in 3:
		_drag(ss, c - Vector2(0, ListScroll.PITCH * (i + 1)))
		_frame(ss, 12)   # 0.1 秒一條
	_touch(ss, c - Vector2(0, ListScroll.PITCH * 3), false)
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 3, "前提：捲過 3 條")
	assert_eq(_since(ss, n).filter(func(r: String) -> bool: return not r.contains("/Genre/")), [KA, KA, KA], "一條一聲（停下之後的曲種語音不算 ka）")
	assert_eq(ss.sfx.quiet_plays, 3, "ka 走安靜的路：不印「sfx: …」")
	# 一幀內捲過很多條（快甩）：那一幀最多一聲；50 ms 內再過一條也不出聲
	n = ss.sfx.log.size()
	_touch(ss, c, true)
	_drag(ss, c + Vector2(0, ListScroll.PITCH * 3))   # 一個事件倒退 3 條
	assert_eq(ss.current_scroll().center(), 0, "前提：一次過 3 條")
	assert_eq(_since(ss, n), [KA], "同一幀只一聲")
	_frame(ss)
	_drag(ss, c + Vector2(0, ListScroll.PITCH * 2))   # 下一幀（8 ms 後）又過一條
	_frame(ss)
	assert_eq(_since(ss, n), [KA], "50 ms 內不再出聲")
	_frame(ss, 6)   # 再過 50 ms
	_drag(ss, c + Vector2(0, ListScroll.PITCH * 1))
	assert_eq(_since(ss, n), [KA, KA], "隔夠久照常一聲")
	_touch(ss, c + Vector2(0, ListScroll.PITCH * 1), false)


func test_chosen_cancels_preview_and_stops_bgm() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	var fake: PreviewLoader = pair[1]
	assert_true(ss.sfx.is_playing(BGM), "進畫面播 BGM")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_true(_until_preview(ss), "停在一首有音檔的歌 → 試聽")
	assert_eq(fake.calls, [_song_audio(ss, ss.model.song)] as Array[String], "載的是那首的音檔")
	assert_false(ss.sfx.is_playing(BGM), "試聽時 BGM 停")
	# 進難度面板、回來：試聽照播
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	_frame(ss, 90)
	assert_true(ss.preview.is_playing(), "難度面板：試聽照播")
	assert_true(_back(ss))
	_frame(ss, 90)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_true(ss.preview.is_playing(), "回曲名層：試聽照播")
	assert_signal_emit_count(ss.preview, "started", 1, "沒有重來")
	assert_signal_emit_count(ss.preview, "stopped", 0)
	assert_false(ss.sfx.is_playing(BGM))
	# 開打
	_tap(ss, _center(ss))
	var card := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center()
	_tap(ss, card)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_false(ss.preview.is_playing(), "開打：試聽停")
	assert_signal_emit_count(ss.preview, "stopped", 1)
	assert_false(ss.sfx.is_playing(BGM), "BGM 沒有因為試聽停了又播回來")
	assert_eq(_rels(ss).back(), START, "開打音")
	_frame(ss, 30)
	assert_false(ss.sfx.is_playing(BGM))
	assert_false(ss.preview.is_playing())


## 試聽跟著「歌」：捲走、とじる、沒音檔、回曲種層、篩選／搜尋改了清單 → 停；停了 BGM 回來
func test_preview_follows_the_song() -> void:
	var lib := D.make_lib([[D.song("a/0.tja", 0, {"oni": 7}, "A0"), D.song("a/1.tja", 0, {"oni": 7}, "A1"),
		D.song("a/2.tja", 0, {"oni": 7}, "A2", false)], _songs(3, "b")])
	var pair := _audible(lib)
	var ss: SongSelect = pair[0]
	var fake: PreviewLoader = pair[1]
	_tap(ss, _center(ss))
	assert_true(_until_preview(ss))
	assert_eq(ss.preview.focused(), _song_audio(ss, 0))
	# 捲到下一首：一開始動就停、BGM 回來；停住後重新計時、換那首
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_frame(ss, 3)
	assert_false(ss.preview.is_playing(), "往下一條捲：停")
	assert_true(ss.sfx.is_playing(BGM), "停了 BGM 回來")
	_settle(ss)
	assert_eq(ss.model.song, 1)
	assert_true(_until_preview(ss))
	assert_eq(ss.preview.focused(), _song_audio(ss, 1))
	assert_eq(fake.calls.size(), 2)
	# 沒有音檔的歌 → 不試聽
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 3, "前提：A2（沒音檔）")
	_frame(ss, 120)
	assert_false(ss.preview.is_playing())
	assert_eq(ss.preview.focused(), "")
	assert_true(ss.sfx.is_playing(BGM))
	# とじる
	ss.current_scroll().scroll_to(0)
	_settle(ss)
	_frame(ss, 120)
	assert_eq(ss.preview.focused(), "", "とじる不試聽")
	ss.current_scroll().scroll_to(1)
	_settle(ss)
	assert_true(_until_preview(ss))
	# 用手指拖：按著不放、中間換了一條 → 停（DRAG 中 moving() 是 false，靠 stepped）
	var c := _center(ss)
	_touch(ss, c, true)
	_frame(ss)
	assert_true(ss.preview.is_playing(), "只是按著：照播")
	_drag(ss, c - Vector2(0, ListScroll.PITCH))
	_frame(ss)
	assert_false(ss.preview.is_playing(), "拖到下一條（手指還沒放）：停")
	assert_true(ss.sfx.is_playing(BGM), "BGM 回來")
	_drag(ss, c)
	_frame(ss)
	_touch(ss, c, false)
	_settle(ss)
	ss.current_scroll().scroll_to(1)   # 放手的慣性可能滑到とじる：拉回 A0
	_settle(ss)
	assert_true(_until_preview(ss), "回到 A0 停住：重新計時後再播")
	# 篩選面板開著：照播；OK 改了清單 → 停
	_tap(ss, _ctrl(ss, "filter"))
	_frame(ss, 60)
	assert_true(ss.preview.is_playing(), "面板開著照播")
	_panel_tap(ss, "sort:no_fc")
	_panel_tap(ss, "ok")
	assert_false(ss.preview.is_playing(), "面板改了清單 → 停")
	assert_true(_until_preview(ss), "停住的歌重新計時後再播")
	# 搜尋送出 → 停
	_tap(ss, _ctrl(ss, "search"))
	_frame(ss, 30)
	assert_true(ss.preview.is_playing(), "搜尋欄開著照播")
	_type(ss, "a/")
	_tap(ss, _ctrl(ss, "search_ok"))
	assert_false(ss.preview.is_playing(), "搜尋改了清單 → 停")
	assert_true(_until_preview(ss))
	# 回曲種層 → 停
	assert_true(_back(ss))
	_frame(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_false(ss.preview.is_playing(), "回曲種層：停")
	assert_true(ss.sfx.is_playing(BGM))
	_frame(ss, 120)
	assert_false(ss.preview.is_playing())


## 面板／搜尋欄開著時不在後面開始新的試聽
func test_no_new_preview_behind_panel_or_search() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	var fake: PreviewLoader = pair[1]
	_open_box_now(ss)
	_frame(ss, 24)   # 0.2 秒（不到 DWELL）
	_tap(ss, _ctrl(ss, "filter"))
	_frame(ss, 120)
	OS.delay_msec(30)
	_frame(ss)
	assert_false(ss.preview.is_playing(), "面板後面不開始")
	assert_eq(fake.calls.size(), 0, "也不載")
	_tap(ss, ss.panel.get_rect().position - Vector2(100, -100))   # 面板外：關
	assert_false(ss.panel.visible)
	assert_true(_until_preview(ss), "關了之後照常")
	ss.preview.cancel()
	_frame(ss, 24)
	_tap(ss, _ctrl(ss, "search"))
	_frame(ss, 120)
	OS.delay_msec(30)
	_frame(ss)
	assert_false(ss.preview.is_playing(), "搜尋欄後面不開始")


## 設定面板開著時同樣不在後面開始新的試聽
func test_no_new_preview_behind_settings_panel() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	var fake: PreviewLoader = pair[1]
	_open_box_now(ss)
	_frame(ss, 24)   # 0.2 秒（不到 DWELL）
	_tap(ss, _ctrl(ss, "settings"))
	assert_true(ss.settings_panel.visible)
	_frame(ss, 120)
	OS.delay_msec(30)
	_frame(ss)
	assert_false(ss.preview.is_playing(), "設定面板後面不開始")
	assert_eq(fake.calls.size(), 0, "也不載")
	_tap(ss, ss.settings_panel.get_rect().position - Vector2(100, -100))   # 面板外：關
	assert_false(ss.settings_panel.visible)
	assert_true(_until_preview(ss), "關了之後照常")


## 開打音掛在畫面外：畫面同一幀被 free（AppMain 的做法）之後還在播、播完自己走；不握畫面的 SkinLoader
func test_start_sound_survives_the_screen() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var lib := _lib()
	var m := SelectModel.new()
	m.setup(lib, {}, settings)
	var ss := SongSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	ss.chara_time = 0.0   # 換層動畫走測試時鐘（_finish 推）
	host.add_child(ss)
	ss.set_process(false)
	ss.setup(m, lib, AudioSkin.new(), false)
	var skin_ref: WeakRef = weakref(ss._skin)
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))
	var card := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[m.course]).get_center()
	_tap(ss, card)
	var before := host.get_child_count()
	assert_eq(before, 3, "畫面＋咚＋開打音")
	host.remove_child(ss)
	ss.free()
	assert_null(skin_ref.get_ref(), "選曲的 SkinLoader 沒人握著")
	assert_eq(host.get_child_count(), 2)
	var players: Array[AudioStreamPlayer] = []
	for c in host.get_children():
		var p: AudioStreamPlayer = c
		assert_true(p.playing, "畫面 free 之後咚與開打音還在播")
		players.append(p)
	for p in players:
		p.finished.emit()  # 不等真的播完（牆鐘）：直接發「播完」，守的是 finished → queue_free 的接線
	await get_tree().process_frame
	for p in players:
		assert_false(is_instance_valid(p), "播完自己 free")
	# silent：什麼都不建，log 照記
	var host2 := Node.new()
	add_child_autofree(host2)
	var ss2 := SongSelect.new()
	ss2.layout = D.layout()
	ss2.viewport_override = Vector2(1920, 1080)
	ss2.chara_time = 0.0
	host2.add_child(ss2)
	ss2.set_process(false)
	var m2 := SelectModel.new()
	m2.setup(lib, {}, settings)
	ss2.setup(m2, lib, _skin_with_bars(), true)
	_tap(ss2, _center(ss2))
	_tap(ss2, _center(ss2))
	_tap(ss2, SelectDraw.card_rect(ss2.layout, SelectDraw.COURSE_SLOT[m2.course]).get_center())
	assert_eq(ss2.sfx.log.back()["rel"], START)
	assert_eq(host2.get_child_count(), 1, "silent：沒有咚與開打音的 player")
	assert_engine_error_count(0)


## AppMain 的順序：setup 在進樹之前 → BGM 等 _ready 才播
func test_bgm_waits_for_ready_when_setup_before_entering_tree() -> void:
	var lib := _lib()
	var m := SelectModel.new()
	m.setup(lib, {}, settings)
	var ss := SongSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	ss.setup(m, lib, AudioSkin.new(), false)
	assert_eq(_rels(ss), [], "還沒進樹：不播")
	add_child_autofree(ss)
	ss.set_process(false)
	assert_eq(_rels(ss), [BGM], "_ready 才播")
	assert_true(ss.sfx.is_playing(BGM))



## 清單「看起來停了」（沒按著、moving() false）就開始數 DWELL，不等彈簧完全 settled
func test_preview_dwell_starts_when_list_is_visibly_at_rest() -> void:
	var pair := _audible(D.make_lib([_songs(5, "a")]))
	var ss: SongSelect = pair[0]
	_tap(ss, _center(ss))
	assert_true(_until_preview(ss), "前提：第一首在播")
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())   # 捲一條
	var s := ss.current_scroll()
	var t := 0.0
	var rest_at := -1.0
	var load_at := -1.0
	var settled_at := -1.0
	for i in 600:
		_frame(ss)
		t += DT
		if rest_at < 0.0 and not s.moving():
			rest_at = t
		if settled_at < 0.0 and s.settled():
			settled_at = t
		if load_at < 0.0 and (ss.preview.loading() or ss.preview.is_playing()):
			load_at = t
		if load_at >= 0.0 and settled_at >= 0.0:
			break
	assert_gt(rest_at, 0.0)
	assert_gt(load_at, 0.0)
	gut.p("rest %.3f settled %.3f load %.3f" % [rest_at, settled_at, load_at])
	assert_lt(rest_at, settled_at, "前提：彈簧尾巴比「看起來停了」晚 settled")
	assert_lte(load_at - rest_at, 0.5 + 2 * DT, "看起來停了之後 DWELL（＋2 幀）內開始讀")
	assert_gte(load_at - rest_at, 0.5 - 2 * DT, "DWELL 沒有被縮短")
	assert_eq(ss.preview.focused(), _song_audio(ss, ss.model.song_ids()[1]), "停在第二首")


## 手指按著（拖曳中）不開始新的試聽，即使清單沒在動
func test_no_new_focus_while_dragging() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	_tap(ss, _center(ss))
	ss.current_scroll().scroll_to(0)   # とじる
	_settle(ss)
	assert_eq(ss.preview.focused(), "")
	var c := _center(ss)
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, ListScroll.PITCH))   # 拖到第一首、手指不放
	_frame(ss)
	assert_eq(ss.current_scroll().center(), 1)
	_frame(ss, 150)   # 1.25 秒
	assert_false(ss.current_scroll().moving())
	assert_eq(ss.preview.focused(), "", "按著：不 focus")
	assert_false(ss.preview.loading() or ss.preview.is_playing())
	_touch(ss, c - Vector2(0, ListScroll.PITCH), false)
	assert_true(_until_preview(ss), "放手、停住之後照常")


## 難度面板上的試聽目標＝開著的那首。(a) 彈簧尾巴中點中間那條
func test_preview_on_courses_when_tapped_during_snap_tail() -> void:
	var pair := _audible(D.make_lib([_songs(5, "a")]))
	var ss: SongSelect = pair[0]
	_open_box_now(ss)
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	var s := ss.current_scroll()
	for i in 200:
		if not s.moving():
			break
		_frame(ss)
	assert_false(s.moving())
	assert_false(s.settled(), "前提：還在彈簧尾巴")
	assert_false(ss.preview.is_playing(), "前提：還沒開播")
	var k := float(roundi(s.pos)) - s.pos   # 尾巴裡中間那條還差一點點：點它畫出來的位置
	_tap(ss, SelectDraw.open_rect(ss.layout, k, ss.anim_params()["e"]).get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "前提：尾巴中點中間那條會進難度面板")
	assert_true(_until_preview(ss), "難度面板上照樣試聽")
	assert_eq(ss.preview.focused(), _song_audio(ss, ss.model.song))
	assert_true(_back(ss))
	_frame(ss, 30)
	assert_true(ss.preview.is_playing(), "回曲名層同一首：照播")
	assert_signal_emit_count(ss.preview, "started", 1, "只有這首開播一次（第一首沒停滿 DWELL）")


## (b) 停住後、還沒滿 DWELL 就進難度面板：照常計時、開播一次
func test_preview_on_courses_when_tapped_before_dwell() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	_open_box_now(ss)
	_frame(ss, 24)
	assert_false(ss.preview.is_playing())
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_true(_until_preview(ss))
	assert_eq(ss.preview.focused(), _song_audio(ss, ss.model.song))
	assert_signal_emit_count(ss.preview, "started", 1)


## (c) 打完一局回來直接在難度面板（setup 時模型已在 COURSES）
func test_preview_on_courses_right_after_setup() -> void:
	var lib := _lib()
	var m := SelectModel.new()
	m.setup(lib, {}, settings)
	assert_true(m.open_box(1))
	var sid: int = m.song_ids()[2]
	assert_true(m.open_song(sid))
	var ss := SongSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	add_child_autofree(ss)
	ss.set_process(false)
	ss.setup(m, lib, AudioSkin.new(), false)
	var fake := PreviewLoader.new()
	ss.preview.loader = fake.load_audio
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_true(_until_preview(ss), "回來就在難度面板：照樣試聽")
	assert_eq(fake.calls, [_song_audio(ss, sid)] as Array[String])
	assert_false(ss.sfx.is_playing(BGM))


## 沒在試聽時開打：BGM 也要停（stop_all）
func test_chosen_without_preview_stops_bgm() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	_open_box_now(ss)
	assert_true(ss.model.open_song(ss.model.song), "前提：不播動畫直接開難度面板（動畫播完時已過 DWELL、試聽已經開始，這條要的是「沒在試聽」）")
	ss.refresh()
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_false(ss.preview.is_playing(), "前提：還沒試聽")
	assert_true(ss.sfx.is_playing(BGM), "前提：BGM 在播")
	_tap(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center())
	assert_signal_emit_count(ss, "chosen", 1)
	assert_false(ss.sfx.is_playing(BGM), "開打：BGM 停")


# ---- 「設定」鈕與設定面板 ----

func test_settings_button_opens_panel_with_file_values() -> void:
	settings.set_values({"chara": "don", "audio_offset_ms": -5})
	var ss := _screen()
	var n := ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "settings"))
	assert_true(ss.settings_panel.visible)
	assert_true(ss.any_panel_open())
	assert_eq(_since(ss, n), [DON])
	assert_true(ss.settings_panel.button("chara:don").button_pressed)
	assert_eq(ss.settings_panel.offset_label().text, "-5.00 ms")


func test_settings_ok_writes_file_and_keeps_other_keys() -> void:
	var ss := _screen()
	ss.model.set_sort("no_fc")
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "drum:translucent")
	_settings_tap(ss, "chara:don")
	_settings_tap(ss, "board:off")
	_settings_tap(ss, "off:+1000")
	_settings_tap(ss, "ok")
	var disk := Settings.load_default().values
	assert_eq(disk.get("drum_mode"), "translucent", "檔案裡的原始值")
	assert_eq(disk.get("chara"), "don")
	assert_typeof(disk.get("scoreboard"), TYPE_BOOL)
	assert_false(disk.get("scoreboard"))
	assert_almost_eq(float(disk.get("audio_offset_ms")), 10.0, 0.001)
	assert_false(ss._dim.visible, "OK 後蓋板收掉")
	assert_eq(disk.get(SelectModel.KEY_SORT), "no_fc", "選曲的鍵還在")
	assert_false(ss.any_panel_open())
	ss.model.set_sort("name")   # 選曲之後再存自己的鍵
	assert_eq(Settings.load_default().values.get("chara"), "don", "設定的鍵沒被蓋掉")


func test_settings_ok_save_failure_reports_and_keeps_file() -> void:
	settings.set_values({"chara": "katsu"})
	var before := FileAccess.get_file_as_bytes(_settings_path)
	var ss := _screen()
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "chara:don")
	DirAccess.make_dir_absolute(_settings_path + ".tmp")   # 同名資料夾擋住 .tmp：寫不進去
	var n := ss.sfx.log.size()
	_settings_tap(ss, "ok")
	DirAccess.remove_absolute(_settings_path + ".tmp")
	assert_eq(FileAccess.get_file_as_bytes(_settings_path), before, "檔案沒變")
	assert_eq(ss.message(), SongSelect.MSG_SAVE_FAILED)
	assert_eq(ss.message(), "設定を保存できませんでした")
	assert_eq(_since(ss, n), [CANCEL], "失敗：Cancel，不是咚")
	assert_false(ss.any_panel_open(), "面板照樣關")
	var warned := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text("設定檔寫不進去"):
			warned += 1
	assert_eq(warned, 1)


func test_settings_cues() -> void:
	var ss := _screen()
	var n := ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "settings"))
	assert_eq(_since(ss, n), [DON], "開：咚")
	n = ss.sfx.log.size()
	_settings_tap(ss, "chara:don")
	assert_eq(_since(ss, n), [KA], "選項")
	n = ss.sfx.log.size()
	_settings_tap(ss, "chara:don")
	assert_eq(_since(ss, n), [], "點已選的：不出聲")
	_settings_tap(ss, "off:+1000", 20)
	n = ss.sfx.log.size()
	_settings_tap(ss, "off:+1000")
	assert_eq(_since(ss, n), [], "到頂：不出聲")
	_settings_tap(ss, "ok")
	assert_eq(_since(ss, n), [DON], "OK：咚")
	# 另一輪：不套用就關
	settings.set_values({"chara": "katsu"})
	n = ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "chara:don")
	assert_true(ss.back())
	assert_eq(_since(ss, n), [DON, KA, CANCEL], "back() 關面板：一聲 Cancel")
	assert_false(ss.any_panel_open())
	assert_eq(Settings.load_default().values.get("chara"), "katsu", "沒套用：檔案不變")


func test_settings_dismissed_by_outside_tap_then_reopen_shows_file() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "board:off")
	var before := Settings.load_default().values.duplicate()
	var r := ss.settings_panel.get_rect()
	_tap(ss, Vector2(r.position.x - 100, r.end.y - 50))
	assert_false(ss.settings_panel.visible)
	assert_false(ss._dim.visible)
	assert_eq(Settings.load_default().values, before, "檔案沒變")
	_tap(ss, _ctrl(ss, "settings"))
	assert_true(ss.settings_panel.button("board:on").button_pressed)


func test_settings_panel_owns_the_screen_while_open() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "settings"))
	assert_true(ss._dim.visible, "蓋板")
	for key in ["search", "filter", "sort"]:
		_tap(ss, _ctrl(ss, "settings")) if not ss.settings_panel.visible else null
		_tap(ss, _ctrl(ss, key))
		assert_false(ss.panel.visible, "%s 沒開篩選面板" % key)
		assert_false(ss.search_open(), "%s 沒開搜尋欄" % key)
	_tap(ss, _ctrl(ss, "settings")) if not ss.settings_panel.visible else null
	assert_true(ss.settings_panel.visible)
	assert_true(ss._dim.visible)


func test_settings_button_hidden_on_courses_layer() -> void:
	var ss := _screen()
	assert_true(ss._ctrls["settings"].visible)
	assert_true(ss.model.open_box(ss.model.box_ids()[0]))
	assert_true(ss.model.open_song(ss.model.song_ids()[0]))
	ss.refresh()
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_false(ss._ctrls["settings"].visible)
	ss.model.back()
	ss.refresh()
	assert_true(ss._ctrls["settings"].visible)


func test_four_buttons_do_not_overlap_and_fit() -> void:
	var ss := _screen()
	var keys := ["search", "filter", "sort", "settings", "field", "search_ok", "row", "clear"]
	var base := Rect2(Vector2.ZERO, Vector2(1920, 1080))
	for i in keys.size():
		var a := ss.control_rect(keys[i])
		assert_true(base.encloses(a), keys[i])
		for j in range(i + 1, keys.size()):
			assert_false(a.intersects(ss.control_rect(keys[j])), "%s／%s" % [keys[i], keys[j]])


# ---- 選曲條件存檔失敗的提示：只有 OK／✕ 這種明確操作才報；選曲的自動存檔不報 ----

func _block_settings_write() -> void:
	DirAccess.make_dir_absolute(_settings_path + ".tmp")   # 同名資料夾擋住 .tmp：寫不進去


func _unblock_settings_write() -> void:
	DirAccess.remove_absolute(_settings_path + ".tmp")


func _count_save_warnings() -> int:
	var warned := 0
	for e in get_errors():
		if e.is_push_warning() and e.contains_text("設定檔寫不進去"):
			warned += 1
	return warned


func test_filter_panel_ok_save_failure_reports() -> void:
	settings.set_values({"chara": "katsu"})
	var before := FileAccess.get_file_as_bytes(_settings_path)
	var ss := _screen()
	_tap(ss, _ctrl(ss, "filter"))
	_panel_tap(ss, "course:oni")
	_panel_tap(ss, "sort:no_fc")
	_block_settings_write()
	var n := ss.sfx.log.size()
	_panel_tap(ss, "ok")
	_unblock_settings_write()
	assert_eq(FileAccess.get_file_as_bytes(_settings_path), before, "檔案沒變")
	assert_eq(ss.message(), SongSelect.MSG_SAVE_FAILED)
	assert_eq(_since(ss, n), [CANCEL], "失敗：Cancel，不是咚")
	assert_false(ss.any_panel_open(), "面板照樣關")
	assert_eq(ss.model.sort, "no_fc", "這一次執行期間照樣生效")
	assert_eq(ss.model.filter["course"], "oni")
	assert_eq(_count_save_warnings(), 2, "篩選與排序各寫一次、各一則警告")


func test_filter_panel_ok_save_success_has_no_message() -> void:
	var ss := _screen()
	_tap(ss, _ctrl(ss, "filter"))
	_panel_tap(ss, "sort:no_fc")
	var n := ss.sfx.log.size()
	_panel_tap(ss, "ok")
	assert_eq(ss.message(), "")
	assert_eq(_since(ss, n), [DON])


func test_clear_button_save_failure_reports() -> void:
	var ss := _screen()
	var f := SongFilter.default_filter()
	f["course"] = "oni"
	ss.model.set_filter(f)
	ss.model.set_sort("no_fc")
	ss.refresh()
	_block_settings_write()
	var n := ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "clear"))
	_unblock_settings_write()
	assert_eq(_since(ss, n), [CANCEL], "✕ 本來就是 Cancel 聲，失敗也一樣")
	assert_true(SongFilter.is_default(ss.model.filter), "✕ 照樣清掉")
	assert_eq(ss.message(), SongSelect.MSG_SAVE_FAILED)


func test_tap_course_autosave_failure_does_not_report() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))   # 開箱
	_tap(ss, _center(ss))   # 開歌
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	var card := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center()
	_block_settings_write()
	var n := ss.sfx.log.size()
	_tap(ss, card)   # 同一難度再點＝開打，SelectModel.tap_course 在這裡寫「上次選的歌」
	_unblock_settings_write()
	assert_true(_count_save_warnings() >= 1, "前提：寫檔路徑真的走到、也真的寫失敗")
	assert_eq(ss.message(), "", "自動存檔失敗不跳訊息")
	assert_false(CANCEL in _since(ss, n), "也沒有 Cancel 聲")


# ---- 選曲咚醬：清單層 → 咚醬層 → 前景層（front 項、名牌、訊息）→ 操作介面 ----
# 咚醬素材是 Aup2Tree 底下寫的真 PNG（每動作 12 張、隔幀 3 → 4 張；loop 整圈 1 秒、決定 1 秒）。

const CHARA_DIR := "Image/99.Common/Chara/01.DonChan"
const LOOP_KEY := "songselect_loop:"
const DECIDE_KEY := "10combomax:"

var _tree: Aup2Tree = null


func _chara_tree(motions := ["songselect_loop", "10combomax"], config := true) -> FakeSkin:
	if _tree != null:
		_tree.remove()
	_tree = Aup2Tree.new()
	_tree.sizes["Image/02.SongSelect/Bar/0.png"] = Vector2i(938, 133)
	_tree.sizes[FxTaikoPanel.NP_BASE] = Vector2i(338, 560)
	_tree.sizes[FxTaikoPanel.NP_PLATE] = Vector2i(338, 41)
	for mi in motions.size():
		var dir := _tree.root.path_join(CHARA_DIR).path_join(motions[mi])
		DirAccess.make_dir_recursive_absolute(dir)
		for k in 12:
			var img := Image.create_empty(16, 400, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(k, k + 100 * mi, 2, 2), Color.WHITE)
			img.save_png(dir.path_join("%d.png" % k))
	if config:
		_tree.config(CHARA_DIR, {"songSelectLoopTime": 1000})   # 讀得到的 Config（{} 等於讀不到：不畫咚醬）
	return _tree.skin()


## m＝null：新的模型（曲種層）。show＝false：setup 前關掉咚醬
func _chara_screen(m: SelectModel = null, show := true, skin: SkinLoader = null) -> SongSelect:
	var lib := _lib() if m == null else m._lib
	if m == null:
		m = SelectModel.new()
		m.setup(lib, {}, settings)
	var ss := SongSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	ss.show_chara = show
	ss.chara_time = 0.0
	add_child_autofree(ss)
	ss.set_process(false)
	ss.setup(m, lib, skin if skin != null else _chara_tree(), true)
	return ss


## DrawSurface 這一刻畫的清單（依段的順序攤平）
func _shown(ds: DrawSurface) -> Array:
	var out := []
	for n in ds._nodes:
		out.append_array(ds._node_items.get(n, []))
	return out


## 去掉 shader 預熱項（前 WARM_FRAMES 幀清單層多的 1×1、alpha 0 的 FxWhite／CharaTint；不在 current_items() 裡）
func _no_warm(items: Array) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return not (it.get("fx", "") in [FxWhite.FX, CharaTint.FX] and it.get("dst") == Rect2(0, 0, 1, 1)))


func _front_of(items: Array) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it.get("front", false))


func _pose_key(ss: SongSelect) -> String:
	return ss.chara.pose_key(ss.chara_time)


func test_chara_frame_does_not_rebuild_the_list() -> void:
	var ss := _chara_screen()
	_frame(ss, 4)
	assert_true(ss.chara.loaded())
	var n := ss.build_count
	var before := _shown(ss._chara_layer)
	assert_eq(before.size(), 1, "咚醬一項")
	ss.chara_time = 0.3
	_frame(ss, 3)
	assert_eq(ss.build_count, n, "只有咚醬換幀：清單不重建")
	var after := _shown(ss._chara_layer)
	assert_eq(after.size(), 1)
	assert_ne(after[0]["tex"], before[0]["tex"], "咚醬換了一張")


func test_layers_are_bg_glow_list_chara_front() -> void:
	var ss := _chara_screen()
	_frame(ss, 3)
	assert_eq(ss._clip.get_children(), [ss._bg_layer, ss._glow_layer, ss._surface, ss._chara_layer, ss._front, ss._ui],
		"由下到上：背景 → 光暈 → 清單 → 咚醬 → 前景 → 操作介面")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	ss.show_message("テスト")
	_frame(ss)
	var list := ss.current_items()
	var msg := SelectDraw.message_items(ss._font, "テスト")
	var front := _front_of(list)
	assert_gt(front.size(), 0, "前提：曲名層有自己ベスト牌")
	var plate := ss.chara.plate_items()
	assert_gt(plate.size(), 0, "前提：有名牌")
	assert_eq(_shown(ss._front), front + plate + msg, "前景層：front 項 → 名牌 → 訊息")
	var glow := list.filter(func(it: Dictionary) -> bool: return it.get("glow", false))
	assert_eq(glow.size(), 9, "前提：曲名層停在一首歌上有光暈（九宮格）")
	assert_eq(_shown(ss._glow_layer), glow, "光暈層＝清單裡帶 glow 的項")
	var bg := _shown(ss._bg_layer)
	assert_eq(bg.size(), 1, "背景層一項")
	assert_true(bg[0].get("tile", false))
	assert_false(_shown(ss._surface).any(func(it: Dictionary) -> bool: return it.get("tile", false) or it.get("glow", false)), "清單層沒有背景也沒有光暈")
	assert_eq(_shown(ss._surface), list.filter(func(it: Dictionary) -> bool: return not it.get("front", false) and not it.get("glow", false) and not msg.has(it)),
		"清單層：沒標 front 也沒標 glow 的（不含訊息）")
	assert_eq(_shown(ss._chara_layer), ss.chara.chara_items(ss.chara_time), "咚醬層只有咚醬那一項")
	assert_eq(_shown(ss._chara_layer).size(), 1)


func test_front_layer_is_not_redrawn_by_chara_frames() -> void:
	var ss := _chara_screen()
	_tap(ss, _center(ss))
	ss.chara_time = 5.0
	_frame(ss, 3)
	var front_run: Array = ss._front._node_items[ss._front._nodes[0]]
	var list_run: Array = ss._surface._node_items[ss._surface._nodes[0]]
	var chara_run: Array = ss._chara_layer._node_items[ss._chara_layer._nodes[0]]
	for t in [5.3, 5.6, 5.9]:
		ss.chara_time = t
		_frame(ss)
	assert_true(is_same(ss._front._node_items[ss._front._nodes[0]], front_run), "前景層沒有 show_list")
	assert_true(is_same(ss._surface._node_items[ss._surface._nodes[0]], list_run), "清單層沒有 show_list")
	assert_false(is_same(ss._chara_layer._node_items[ss._chara_layer._nodes[0]], chara_run), "咚醬層有換（對照）")


func test_enter_box_and_open_courses_play_decide() -> void:
	var ss := _chara_screen()
	ss.chara_time = 10.0
	_frame(ss, 3)
	assert_string_starts_with(_pose_key(ss), LOOP_KEY)
	_tap_now(ss, _center(ss))   # 進箱：點擊當下就播（模型等動畫翻）
	assert_string_starts_with(_pose_key(ss), DECIDE_KEY, "進箱：決定動作")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_gt(ss.chara_time, 11.2, "前提：換層動畫比決定動作長")
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "播完回 loop")
	ss.chara_time = 20.0
	_tap_now(ss, _center(ss))   # 點曲名開難度面板
	assert_string_starts_with(_pose_key(ss), DECIDE_KEY + "0|", "開難度面板：決定動作從第 0 格")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)


## 決定中再決定的重播由 test_select_chara_state.gd 守著；畫面這邊進箱動畫中點中間被吃掉，決定動作不重播
func test_tap_during_enter_box_does_not_restart_decide() -> void:
	var ss := _chara_screen()
	ss.chara_time = 10.0
	_frame(ss, 3)
	_tap_now(ss, _center(ss))   # 10.0 進箱
	_until(ss, 10.6)
	assert_true(ss.animating(), "前提：還在換層")
	assert_false(_pose_key(ss).begins_with(DECIDE_KEY + "0|"), "前提：決定動作已不在第 0 格")
	_tap_now(ss, _center(ss))   # 10.6 再點中間：動畫中
	assert_false(_pose_key(ss).begins_with(DECIDE_KEY + "0|"), "動畫中的點擊被吃掉：不從第 0 格重播")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "沒有排進第二個動作")


func test_back_scroll_panel_do_not_change_motion() -> void:
	var ss := _chara_screen()
	ss.chara_time = 10.0
	_frame(ss, 3)
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))   # 10.0 到難度面板
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	ss.chara_time = 30.0
	# 換難度卡（只移游標）
	var other := "easy" if ss.model.course != "easy" else "oni"
	_tap(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[other]).get_center())
	assert_eq(ss.model.course, other, "前提：游標移了")
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "換難度卡")
	_back(ss)
	_frame(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "back() 回曲名層")
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_settle(ss)
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "捲動")
	_tap(ss, _ctrl(ss, "filter"))
	assert_true(ss.panel.visible)
	ss.back()
	_tap(ss, _ctrl(ss, "settings"))
	assert_true(ss.settings_panel.visible)
	ss.back()
	_tap(ss, _ctrl(ss, "search"))
	ss.back()
	assert_false(ss.any_panel_open() or ss.search_open())
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "面板、搜尋欄開關")
	_back(ss)
	_frame(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_string_starts_with(_pose_key(ss), LOOP_KEY, "back() 回曲種層")


func test_restored_layer_does_not_play_decide() -> void:
	for to_courses: bool in [false, true]:
		var lib := _lib()
		var m := SelectModel.new()
		m.setup(lib, {}, settings)
		assert_true(m.open_box(1))
		m.song = m.song_ids()[2]
		if to_courses:
			assert_true(m.open_song(m.song))
		var ss := _chara_screen(m)
		_frame(ss, 3)
		assert_string_starts_with(_pose_key(ss), LOOP_KEY, "還原到%s層：不播決定" % ("難度" if to_courses else "曲名"))
		ss.refresh()
		_frame(ss)
		assert_string_starts_with(_pose_key(ss), LOOP_KEY, "refresh() 也不播")


func test_show_chara_false_draws_no_chara_or_plate() -> void:
	var ss := _chara_screen(null, false)
	assert_null(ss.chara)
	for step in 3:
		_frame(ss, 3)
		assert_eq(_shown(ss._chara_layer), [], "沒有咚醬項")
		assert_eq(_shown(ss._front), _front_of(ss.current_items()), "前景層只有 front 項（沒有名牌）")
		# 光暈層、清單層、前景層疊起來＝原本那一份清單（加咚醬之前的畫面；光暈是清單第一項）
		assert_eq(_shown(ss._glow_layer) + _no_warm(_shown(ss._surface)) + _shown(ss._front), ss.current_items(), "第 %d 層：光暈層＋清單層＋前景層＝原清單（不算閃白預熱項）" % step)
		_tap(ss, _center(ss))


func test_settings_ok_retints_chara_now() -> void:
	var ss := _chara_screen()
	_frame(ss, 3)
	assert_eq(_shown(ss._chara_layer)[0]["fx"], CharaTint.FX, "預設 katsu：換色")
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "chara:don")
	_settings_tap(ss, "ok")
	_frame(ss)
	assert_eq(_shown(ss._chara_layer)[0]["fx"], "", "OK 之後下一幀就不換色")
	_tap(ss, _ctrl(ss, "settings"))
	_settings_tap(ss, "chara:katsu")
	_block_settings_write()
	_settings_tap(ss, "ok")
	_unblock_settings_write()
	_frame(ss)
	assert_eq(ss.message(), SongSelect.MSG_SAVE_FAILED, "前提：寫檔真的失敗")
	assert_eq(_shown(ss._chara_layer)[0]["fx"], "", "寫檔失敗：維持原樣")


func test_chara_loads_one_step_per_frame_after_ready() -> void:
	var ss := _chara_screen()
	assert_eq(ss.chara.frames(), 0, "setup 當下不載")
	assert_false(ss.chara.loaded())
	_frame(ss)
	assert_eq(ss.chara.frames(), 0, "第一幀：名牌")
	assert_gt(ss.chara.plate_items().size(), 0)
	_frame(ss)
	assert_eq(ss.chara.frames(), 4, "第二幀：loop 一個動作")
	assert_false(ss.chara.loaded())
	_frame(ss)
	assert_false(ss.chara.loaded(), "第三幀：決定動作")
	assert_eq(ss.chara.frames(), 8)
	_frame(ss)
	assert_true(ss.chara.loaded(), "第四幀：開打動作（替身沒有 10combo：0 張）")
	assert_eq(ss.chara.frames(), 8)


func test_missing_chara_assets_keep_select_working() -> void:
	var ss := _chara_screen(null, true, _chara_tree([], false))
	_frame(ss, 3)
	assert_true(ss.chara.loaded())
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "選曲照常")
	_frame(ss, 3)
	assert_eq(_shown(ss._chara_layer), [], "沒有咚醬")
	var plate := ss.chara.plate_items()
	assert_gt(plate.size(), 0, "名牌照畫")
	assert_eq(_shown(ss._front).slice(_shown(ss._front).size() - plate.size()), plate)
	assert_engine_error_count(0)


## 數咚醬相關的呼叫（SongSelect.setup() 期間不掛包、不讀名牌貼圖、不載動作）
class CharaCountSkin extends FakeSkin:
	var groups := 0
	var motions := 0

	func _init(sizes: Dictionary, root_dir: String) -> void:
		super(sizes)
		root = root_dir

	func has_group_pack(group: String) -> bool:
		groups += 1
		return super(group)

	func load_group(group: String) -> bool:
		groups += 1
		return super(group)

	func cached_motion(rel_dir: String, every: int) -> CharaMotion:
		motions += 1
		return super(rel_dir, every)


func test_setup_does_not_touch_chara_packs_or_plate_then_plate_shows_after_first_step() -> void:
	_chara_tree()
	var skin := CharaCountSkin.new(_tree.sizes, _tree.root)
	var ss := _chara_screen(null, true, skin)
	# 清單本身會要貼圖（Bar 等），所以 texture 只看名牌的兩個路徑
	assert_false(skin.asked.has(FxTaikoPanel.NP_BASE) or skin.asked.has(FxTaikoPanel.NP_PLATE), "setup 期間沒讀名牌貼圖")
	assert_eq([skin.groups, skin.motions], [0, 0], "setup 期間沒有 has_group_pack／load_group／動作載入")
	var list_front := _shown(ss._front)
	assert_eq(list_front, _front_of(ss.current_items()), "setup 之後前景層還沒有名牌")
	_frame(ss)   # 第一步：名牌（沒有點擊、訊息等其他重建原因）
	var plate := ss.chara.plate_items()
	assert_gt(plate.size(), 0, "前提：有名牌")
	assert_eq(_shown(ss._front), _front_of(ss.current_items()) + plate, "第一步之後名牌出現在前景層")
	var n := ss.build_count
	_frame(ss, 3)
	assert_true(ss.chara.loaded())
	assert_eq(ss.build_count, n, "之後的步不再重建清單")


func test_resetup_with_show_chara_false_clears_the_chara_layer() -> void:
	var ss := _chara_screen()
	_frame(ss, 3)
	assert_eq(_shown(ss._chara_layer).size(), 1, "前提：咚醬畫著")
	ss.show_chara = false
	ss.setup(ss.model, ss.lib, _chara_tree(), true)
	assert_null(ss.chara)
	assert_eq(_shown(ss._chara_layer), [], "重新 setup 關掉咚醬：舊圖清掉")
	_frame(ss, 3)
	assert_eq(_shown(ss._chara_layer), [])


func test_chara_now_defaults_to_real_time() -> void:
	var ss := _screen()
	assert_eq(ss.chara_now(), 0.0, "前提：_screen() 設了測試時鐘")
	ss.chara_time = NAN   # 產品路徑：沒設 chara_time
	var a := ss.chara_now()
	assert_false(is_nan(a) or is_inf(a), "有限值")
	OS.delay_msec(30)
	assert_gt(ss.chara_now(), a, "過一小段時間會變大")



# ---- 背景預檢：畫面被放掉時預檢工作還在跑 → 等它做完；工作不握 SkinLoader ----

func _pf_skin(delay := 0) -> SC.PreflightSkin:
	_chara_tree()
	var skin := SC.PreflightSkin.new(_tree.sizes, _tree.root)
	skin.gated.delay = delay
	_pf.append(skin)
	return skin


func test_free_select_while_preflight_running_waits() -> void:
	var skin := _pf_skin(80)
	var ss := _chara_screen(null, true, skin)
	assert_eq(skin.jobs.size(), 1, "前提：setup 開了預檢")
	skin.gated.gate.post()
	remove_child(ss)   # _chara_screen 用 add_child_autofree；先拿出來
	ss.free()
	assert_eq(skin.gated.n_done(), 1, "free 會等預檢做完")
	assert_engine_error_count(0)


func test_setup_again_waits_the_old_chara_preflight() -> void:
	var skin := _pf_skin(1000)   # 要比 SongSelect.setup 本身久（80ms 時沒等也會碰巧做完）
	var ss := _chara_screen(null, true, skin)
	skin.gated.gate.post()
	ss.setup(ss.model, ss.lib, skin, true)   # 換掉 chara：舊的那件工作要先等完
	assert_eq(skin.gated.n_done(), 1, "重 setup 等舊 chara 的預檢做完")
	assert_eq(skin.jobs.size(), 2, "新的 chara 開了新的一件")
	assert_engine_error_count(0)


## 真的烘包：enso/core（名牌）與 chara/01.DonChan/select（loop 第 0 張），RGBA8
func _baked_pack_skin() -> SkinLoader:
	_chara_tree()
	var plate := Image.create_empty(338, 41, false, Image.FORMAT_RGBA8)
	plate.fill_rect(Rect2i(2, 2, 300, 30), Color.WHITE)
	var plate_path := _tree.root.path_join(FxTaikoPanel.NP_PLATE)
	DirAccess.make_dir_recursive_absolute(plate_path.get_base_dir())
	plate.save_png(plate_path)
	var packs := _tree.root.path_join("packs")
	DirAccess.make_dir_recursive_absolute(packs)
	var entries := []
	for spec: Dictionary in [{"group": "enso/core", "pack": "enso-core.tpk", "items": PackedStringArray([FxTaikoPanel.NP_PLATE])},
			{"group": SelectChara.GROUP, "pack": "chara-select.tpk", "items": PackedStringArray([CHARA_DIR.path_join("songselect_loop/0.png")])}]:
		entries.append(Bake.bake_group(_tree.root, spec, packs, "rgba8", "atlas")["entry"])
	assert_eq(Bake.write_manifest(packs, "rgba8", entries), OK)
	return SkinLoader.new(_tree.root, packs)


func test_select_screen_with_real_pack_frees_the_loader() -> void:
	var skin := _baked_pack_skin()
	var wr: WeakRef = weakref(skin)
	var ss := _chara_screen(null, true, skin)
	assert_not_null(ss.chara._preflight, "前提：真的開了預檢（還沒收）")
	assert_eq(skin.group_of(FxTaikoPanel.NP_PLATE), "enso/core")
	skin = null
	remove_child(ss)
	ss.free()
	assert_null(wr.get_ref(), "畫面 free 後沒人握著 SkinLoader（預檢工作只握副本）")
	assert_engine_error_count(0)


func test_real_pack_preflight_then_steps_use_the_pack() -> void:
	var skin := _baked_pack_skin()
	var ss := _chara_screen(null, true, skin)
	var k: int = skin._group_pack[SelectChara.GROUP]
	assert_eq(skin._packs[k]["state"], 0, "setup 不在主執行緒檢查")
	var deadline := Time.get_ticks_msec() + 3000
	while not ss.chara.plate_ready() and Time.get_ticks_msec() < deadline:
		_frame(ss)
		OS.delay_msec(1)
	assert_true(ss.chara.plate_ready(), "預檢收完 → 走①")
	assert_eq(skin._packs[k]["state"], 1, "預檢的結果寫回了")
	assert_true(skin.has_group_pack(SelectChara.GROUP))
	_frame(ss, 3)
	assert_true(ss.chara.loaded())
	assert_engine_error_count(0)


func _badge_skin() -> FakeSkin:
	var d := {"Image/02.SongSelect/Bar/0.png": Vector2i(938, 133)}
	for i in 5:
		d["Image/02.SongSelect/Difficulty_Select/CourseSymbol/%d.png" % i] = Vector2i(600, 1200)
	return FakeSkin.new(d)


func test_badge_texture_released_on_course_change_and_leaving() -> void:
	var skin := _badge_skin()
	var ss := _screen(null, skin)
	_tap(ss, _center(ss))
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(ss.model.course, "oni", "前提：游標在おに")
	assert_false(skin.released.has(SelectDraw.badge_texture("oni")), "進面板：還沒放")
	_tap(ss, SelectDraw.card_rect(ss.layout, 0).get_center())   # 游標移到 easy
	assert_eq(ss.model.course, "easy")
	assert_has(skin.released, SelectDraw.badge_texture("oni"), "換難度：放掉 oni 的徽章")
	assert_does_not_have(skin.released, SelectDraw.badge_texture("easy"))
	_back(ss)
	_frame(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_has(skin.released, SelectDraw.badge_texture("easy"), "回曲名層：放掉 easy 的徽章")


# ---- 中間條開闔、光暈、背景 ----

## 一直推幀、每幀自己算 SelectAnim.list_at_rest；推到它第一次成立之後 secs 秒為止。回第一次成立那一幀的 chara_time（推不到回 NAN）
func _until_rest_plus(ss: SongSelect, secs: float) -> float:
	var prev := ss.current_scroll().pos
	var t_rest := NAN
	for i in 2400:
		_frame(ss)
		var pos := ss.current_scroll().pos
		if is_nan(t_rest) and SelectAnim.list_at_rest(pos, prev):
			t_rest = ss.chara_time
		prev = pos
		if not is_nan(t_rest) and ss.chara_time >= t_rest + secs - 1e-9:
			return t_rest
	return NAN


## 點相鄰的下一條（按下、推一幀、放開）；回放開那一刻的 chara_time（吸附起點）
func _tap_neighbour(ss: SongSelect) -> float:
	var p := SelectDraw.bar_rect(ss.layout, 1.0).get_center()
	_touch(ss, p, true)
	_frame(ss)
	var t := ss.chara_time
	_touch(ss, p, false)
	return t


## 推到 chara_time ≥ t
func _until(ss: SongSelect, t: float) -> void:
	while ss.chara_time < t - 1e-9:
		_frame(ss)


## 曲名層、停在第一首、全開（推 1 秒）
func _songs_open(ss: SongSelect) -> void:
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_settle(ss)
	_frame(ss, 120)
	assert_eq(ss.anim_params()["e"], 1.0, "前提：全開")


func test_idle_frames_do_not_rebuild_the_list() -> void:
	var ss := _screen()   # _songs() 的歌只有 easy 與 oni：沒有おに／裏交替
	_songs_open(ss)
	var n := ss.build_count
	var x0: float = _shown(ss._bg_layer)[0]["dst"].position.x
	var low := 1.0
	for i in 240:
		_frame(ss)
		low = minf(low, ss._glow_layer.modulate.a)
	assert_eq(ss.build_count, n, "閒置 2 秒：清單不重建（光暈脈動與背景捲動都不算）")
	assert_lt(low, 0.6, "光暈層的透明度有脈動")
	var x1: float = _shown(ss._bg_layer)[0]["dst"].position.x
	assert_almost_eq(fposmod(x0 - x1, 960.0), 95.9 * 2.0, 0.05, "背景 2 秒往左捲 95.9×2 px")


func test_drag_closes_the_centre_bar_and_rest_reopens_it() -> void:
	var ss := _screen()
	_songs_open(ss)
	var c := _center(ss)
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, 40))
	_frame(ss, 24)   # 0.2 秒，按著不放
	assert_eq(ss.anim_params()["e"], 0.0, "拖曳中中間條收起")
	assert_eq(ss.anim_params()["frame_a"], 0.0, "黃框也收了")
	var t_rel := ss.chara_time
	_touch(ss, c - Vector2(0, 40), false)   # 放手＝吸附起點：起點＋move 0.145＋open_delay 0.43＝0.575 秒後才開
	var t_rest := _until_rest_plus(ss, 0.0)
	assert_false(is_nan(t_rest), "清單有停下")
	assert_lt(t_rest - t_rel, 0.565, "前提：吸附在 0.575 之前就停了")
	_until(ss, t_rel + 0.565)
	assert_eq(ss.anim_params()["e"], 0.0, "放手後 0.565 秒還在等")
	_until(ss, t_rel + 0.7)
	assert_eq(ss.anim_params()["e"], 1.0, "放手後 0.7 秒全開")


## 另一路：按著拖剛好一條停在整數位置（沒有吸附起點）→ 停住＋open_delay 才開
func test_held_drag_onto_a_bar_opens_delay_after_rest() -> void:
	var ss := _screen()
	_songs_open(ss)
	_until(ss, _tap_neighbour(ss) + 1.0)   # 先留下一個舊的吸附起點（按下拖曳要把它清掉）
	assert_eq(ss.anim_params()["e"], 1.0, "前提：全開")
	var c := _center(ss)
	var from := ss.current_scroll().pos
	_touch(ss, c, true)
	_frame(ss)
	_drag(ss, c - Vector2(0, ListScroll.PITCH))   # 往上拖一條
	var t_rest := _until_rest_plus(ss, 0.42)
	assert_eq(ss.current_scroll().pos, from + 1.0, "前提：按著停在下一條的整數位置")
	assert_eq(ss.anim_params()["e"], 0.0, "停住後 0.42 秒還在等（open_delay 0.43）")
	_until(ss, t_rest + 0.55)
	assert_eq(ss.anim_params()["e"], 1.0, "停住後 0.55 秒全開（按著也開）")


func test_press_without_moving_does_not_close() -> void:
	var ss := _screen()
	_songs_open(ss)
	_touch(ss, _center(ss), true)
	for i in 60:
		_frame(ss)
		assert_eq(ss.anim_params()["e"], 1.0, "按著不動：第 %d 幀仍全開" % i)


func test_tap_centre_while_waiting_still_enters() -> void:
	var ss := _screen()
	var t_rel := _tap_neighbour(ss)   # 曲種層：點下一個箱 → 捲過去
	_until(ss, t_rel + 0.55)   # 吸附已停（約 0.517）、還沒開（0.575）
	assert_lt(absf(ss.current_scroll().pos - 1.0) * ListScroll.PITCH, 1.0, "前提：清單看起來已停")
	assert_eq(ss.anim_params()["e"], 0.0, "前提：還在等（閉合）")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "還在等時點中間那條照樣進箱")
	assert_eq(ss.model.box, ss.model.box_ids()[1])


## 點擊照「按下那一刻」的展開量判：等待中（e＝0）按在「展開後才屬於中間條、閉合時什麼都不是」的位置，按著跨過展開再放開 → 不算點到中間條
func test_tap_uses_the_expansion_seen_at_press() -> void:
	var ss := _screen()
	_songs_open(ss)
	var t_rel := _tap_neighbour(ss)   # 下一首
	_until(ss, t_rel + 0.55)
	assert_eq(ss.anim_params()["e"], 0.0, "前提：還在等")
	var p := Vector2(960, SelectDraw.open_rect(ss.layout, 0.0, 1.0).position.y + 20.0)
	assert_false(SelectDraw.bar_rect(ss.layout, 0.0).has_point(p), "前提：不在閉合的中間條上")
	assert_eq(SelectDraw.hit(ss.model, ss.current_scroll().pos, ss.layout, p, 0.0)["kind"], "", "前提：e＝0 時那裡什麼都不是")
	assert_eq(SelectDraw.hit(ss.model, ss.current_scroll().pos, ss.layout, p, 1.0)["kind"], "center", "前提：全開時那裡是中間條")
	_touch(ss, p, true)
	_until(ss, t_rel + 0.8)
	assert_eq(ss.anim_params()["e"], 1.0, "前提：放開時已全開")
	_touch(ss, p, false)
	_frame(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "按下那一刻那裡不是中間條：不進難度面板")


func test_refresh_shows_the_open_bar_at_once() -> void:
	var ss := _screen()
	_songs_open(ss)
	var c := _center(ss)
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, 40))
	_frame(ss, 24)
	assert_eq(ss.anim_params()["e"], 0.0, "前提：收起來了")
	assert_ne(ss.current_scroll().pos, roundf(ss.current_scroll().pos), "前提：refresh 當下清單停在拖曳中的位置（和 refresh 後的位置不同）")
	ss.refresh()
	assert_eq(ss.anim_params()["e"], 1.0, "refresh 同一幀就是全開（不播動畫）")
	_assert_stays_open(ss, "refresh 之後")


## 推 24 幀（0.2 秒）：每幀中間條都全開（e、chip_a、frame_a 都 1）——不先收再開（refresh 要把 _prev_pos 對齊新的捲動位置）
func _assert_stays_open(ss: SongSelect, what: String) -> void:
	for i in 24:
		_frame(ss)
		var p := ss.anim_params()
		for k: String in ["e", "chip_a", "frame_a"]:
			assert_eq(p[k], 1.0, "%s第 %d 幀：%s" % [what, i + 1, k])


## 走 _act 進箱（refresh 換成曲名層的清單、捲動位置跟著換）：新的中間條一進來就是全開，不先收再等 0.43 秒
func test_enter_box_shows_the_open_bar_without_closing_first() -> void:
	var ss := _screen()
	_frame(ss, 120)
	var before := ss.current_scroll().pos
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "前提：進箱了")
	assert_ne(ss.current_scroll().pos, before, "前提：曲名層的捲動位置和曲種層不同")
	_assert_stays_open(ss, "進箱後")


func test_background_is_there_without_process() -> void:
	var ss := _screen()   # 沒呼叫 _process（出圖的靜態 state 也不跑）
	var bg := _shown(ss._bg_layer)
	assert_eq(bg.size(), 1)
	assert_true(bg[0].get("tile", false))


## 走 feed 點相鄰的條 → 從放開起算 select_anim_move＋select_anim_open_delay（0.575 秒）黃框出現，那一刻清單已到目標（<1px）
func test_tap_neighbour_opens_at_move_plus_delay() -> void:
	var ss := _screen()
	_songs_open(ss)
	var target := roundi(ss.current_scroll().pos) + 1
	var t_rel := _tap_neighbour(ss)
	var was := float(ss.anim_params()["frame_a"])
	var t_open := NAN
	for i in 400:
		_frame(ss)
		var fa := float(ss.anim_params()["frame_a"])
		if was == 0.0 and fa == 1.0:
			t_open = ss.chara_time
			break
		was = fa
	assert_false(is_nan(t_open), "黃框有出現")
	assert_almost_eq(t_open - t_rel, 0.575, 0.02, "放開到黃框出現")
	assert_lt(absf(ss.current_scroll().pos - float(target)) * ListScroll.PITCH, 1.0, "那一刻清單離目標 <1px")




## 曲種層展開時 Box 角色圖的 pop_dx 只在展開後 5 幀內變，之後清單不再每幀重建
func test_genre_idle_after_open_does_not_rebuild() -> void:
	var ss := _screen()
	_settle(ss)
	_until(ss, _tap_neighbour(ss) + 1.5)   # 曲種層：點下一個箱 → 吸附、等待、展開、Box 角色圖往外滑完
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "前提：還在曲種層")
	assert_eq(ss.anim_params()["e"], 1.0, "前提：全開")
	assert_eq(ss.anim_params()["pop_dx"], 0.0, "滑完停在 0")
	var n := ss.build_count
	_frame(ss, 120)
	assert_eq(ss.build_count, n, "全開之後 1 秒：清單不重建")


## 一般捲動（點相鄰的箱）展開途中，Box 角色圖就要淡入、往外滑（alpha＝e、帶 pop_dx），背景色也已換成新箱。
## 停住（list_at_rest）→ 展開 → settled 依序發生；舊程式要等 settled 才同步游標，角色圖到那時才整張跳出來
func test_box_art_shows_while_opening_after_scroll() -> void:
	var ss := _screen()
	_settle(ss)
	var b1: int = ss.model.box_ids()[1]
	assert_ne(SelectDraw.box_bar(ss.lib, b1), SelectDraw.current_bar(ss.model, ss.lib), "前提：下一箱是別的曲種色")
	var b0 := ss.model.box
	var big0 := ss._big
	_tap_neighbour(ss)
	_frame(ss, 2)
	assert_false(SelectAnim.list_at_rest(ss.current_scroll().pos, ss._prev_pos), "前提：還在吸附中")
	assert_eq(ss.model.box, b0, "還沒停住：游標仍是舊箱")
	assert_eq(ss._big, big0, "還沒停住：背景色不換")
	var closed := false
	for i in 240:   # 先收（e 到 0），再等它重新展開
		_frame(ss)
		var ei := float(ss.anim_params()["e"])
		closed = closed or ei == 0.0
		if closed and ei > 0.0:
			break
	_frame(ss, 2)
	var p := ss.anim_params()
	var e := float(p["e"])
	assert_true(e > 0.0 and e < 1.0, "前提：展開途中（e＝%s）" % e)
	assert_false(ss.current_scroll().settled(), "前提：清單還沒 settled（彈簧尾巴）")
	assert_ne(float(p["pop_dx"]), 0.0, "前提：pop_dx 還在動")
	var art := ss.current_items().filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Box_Pop/"))
	assert_eq(art.size(), 2, "展開途中就畫 Box 角色圖（左右兩隻）")
	if art.size() == 2:
		assert_eq(art[0]["tex"], SelectDraw.DIR + "Box_Pop/%d.png" % SelectDraw.box_bar(ss.lib, b1), "畫的是新箱的角色圖")
		assert_almost_eq(float(art[0]["mod"].a), e * float(p["box_a"]), 1e-6, "alpha＝e×box_a（< 1）")
		var box := ss.layout.rect("select_box")
		assert_almost_eq(float(art[1]["dst"].position.x), box.position.x + 672.0 + float(p["pop_dx"]), 1e-6, "右隻帶 pop_dx")
	assert_eq(ss._big, SelectDraw.box_bar(ss.lib, b1), "背景色已換成新箱")


## 另一面：手指按著慢慢拖過某一條（那幾幀 list_at_rest 成立、身體沒展開）不換游標、不換背景色（捲動中不讀大圖）
func test_slow_drag_across_a_bar_keeps_cursor() -> void:
	var ss := _screen()
	_settle(ss)
	var b0 := ss.model.box
	var big0 := ss._big
	var y := _center(ss).y
	_touch(ss, Vector2(960, y), true)
	var hit_rest := false
	for i in 700:   # 每幀 0.3px：走過整數 1 那一段時有幾幀 list_at_rest 成立
		y -= 0.3
		_drag(ss, Vector2(960, y))
		_frame(ss)
		hit_rest = hit_rest or (ss.current_scroll().center() == 1 and SelectAnim.list_at_rest(ss.current_scroll().pos, ss._prev_pos - 0.3 / ListScroll.PITCH))
		assert_eq(ss.model.box, b0, "拖曳中不換游標（第 %d 幀）" % i)
		if ss.model.box != b0:
			break
	assert_true(hit_rest, "前提：拖過整數 1 時有停住的幀")
	assert_gt(ss.current_scroll().pos, 1.5, "前提：拖過了第 1 條")
	assert_eq(ss._big, big0, "背景色不換")
	_touch(ss, Vector2(960, y), false)


## 手指按著停在新的一條，等到展開：那時同步游標，角色圖跟著展開畫（不等放開）
func test_hold_on_new_bar_syncs_when_body_opens() -> void:
	var ss := _screen()
	_settle(ss)
	var b1: int = ss.model.box_ids()[1]
	var c := _center(ss)
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, ListScroll.PITCH))   # 一次拖整整一條：停在整數 1、按著不放
	assert_almost_eq(ss.current_scroll().pos, 1.0, 1e-6, "前提：停在第 1 條")
	_frame(ss, 2)
	assert_ne(ss.model.box, b1, "身體還沒展開：按著不同步")
	for i in 240:
		_frame(ss)
		if float(ss.anim_params()["e"]) > 0.0:
			break
	assert_gt(float(ss.anim_params()["e"]), 0.0, "前提：按著也會展開")
	assert_eq(ss.model.box, b1, "展開那一幀同步游標")
	var art := ss.current_items().filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Box_Pop/"))
	assert_eq(art.size(), 2, "按著展開也畫 Box 角色圖")
	_touch(ss, c - Vector2(0, ListScroll.PITCH), false)


## 按下要清掉吸附起點。舊的起點留著時，同一幀按下、拖、放開（吸回同一條）會沿用舊起點 → 一停就開（早約 0.44 秒）
func test_press_clears_the_old_snap_start() -> void:
	var ss := _screen()
	_songs_open(ss)
	_until(ss, _tap_neighbour(ss) + 1.0)   # 第一次：點相鄰的條，吸到 T、全開（_snap_to＝T 留著）
	assert_eq(ss.anim_params()["e"], 1.0, "前提：全開")
	var c := _center(ss)
	var target := ss.current_scroll().pos
	_touch(ss, c, true)
	_drag(ss, c - Vector2(0, 40))   # 同一幀：按、拖 40px 再拖回只差 2px、放（沒有 _process 在中間）。
	_drag(ss, c - Vector2(0, 2))    # 淨位移 2px：速度低於 SNAP_SPEED → 吸回同一條；移動 40px ≥ TAP_SLOP → 不算點；位置離整數 → 清單算「動了」
	var t_rel := ss.chara_time
	_touch(ss, c - Vector2(0, 2), false)
	var t_rest := _until_rest_plus(ss, 0.0)
	assert_almost_eq(ss.current_scroll().pos, target, 1.0 / ListScroll.PITCH, "前提：吸回同一條（停住＝離整數 1px 內）")
	assert_lt(t_rest - t_rel, 0.565, "前提：吸附在 0.575 之前就停了")
	_until(ss, t_rel + 0.565)
	assert_eq(ss.anim_params()["frame_a"], 0.0, "第二次放開後 0.565 秒還在等（起點＝第二次放開）")
	_until(ss, t_rel + 0.6)
	assert_eq(ss.anim_params()["frame_a"], 1.0, "第二次放開後 0.6 秒黃框出現")


## 放開那一刻就記吸附起點（不是等下一幀 _process）。放開後的第一幀拉長成 0.05 秒：起點晚記的話展開會晚 0.05 秒
func test_release_records_the_snap_start_at_once() -> void:
	var ss := _screen()
	_songs_open(ss)
	var t_rel := _tap_neighbour(ss)
	ss.chara_time += 0.05
	ss._process(0.05)
	var was := float(ss.anim_params()["frame_a"])
	var t_open := NAN
	for i in 400:
		_frame(ss)
		var fa := float(ss.anim_params()["frame_a"])
		if was == 0.0 and fa == 1.0:
			t_open = ss.chara_time
			break
		was = fa
	assert_false(is_nan(t_open), "黃框有出現")
	assert_almost_eq(t_open - t_rel, 0.575, DT + 1e-6, "放開到黃框出現＝move＋open_delay（起點＝放開那一刻）")


## 點擊照按下時「畫出來的那一幀」的展開量判（_drawn_p），不是按下那一刻用時鐘重算的值：
## 最後畫的是等待中（e＝0），時鐘已走到展開之後但還沒畫下一幀就按 → 照 e＝0 判
func test_press_uses_the_drawn_expansion() -> void:
	var ss := _screen()
	_songs_open(ss)
	var t_rel := _tap_neighbour(ss)
	_until(ss, t_rel + 0.55)
	assert_eq(ss._drawn_p["e"], 0.0, "前提：畫出來的是等待中")
	ss.chara_time = t_rel + 0.8   # 時鐘到了全開，還沒 _process（畫面還是 e＝0 那一幀）
	assert_eq(ss.anim_params()["e"], 1.0, "前提：時鐘算的是全開")
	var p := Vector2(960, SelectDraw.open_rect(ss.layout, 0.0, 1.0).position.y + 20.0)   # 只有展開後才屬於中間條
	_touch(ss, p, true)
	_frame(ss)
	_touch(ss, p, false)
	_frame(ss)
	assert_false(ss.animating(), "按下時畫面上那裡不是中間條：沒有開始開難度面板")
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)

# ---- 進箱與返回曲種層：模型在翻的那一刻才翻；動畫中不收輸入 ----

func _count(ss: SongSelect, rel: String, from := 0) -> int:
	return _since(ss, from).count(rel)


func test_enter_box_flips_model_when_the_box_is_gone() -> void:
	var ss := _screen()
	var lib := ss.lib
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT   # 放開（開始動畫）那一刻
	assert_true(ss.animating(), "點了開始換層")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "點擊當下模型還沒翻")
	_until(ss, t0 + 1.10)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "空箱還沒收完：還是曲種層")
	assert_same(ss.current_scroll(), ss._genres)
	_until(ss, t0 + 1.12)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "寬度收成 0（1.1147 秒）：翻")
	assert_eq(ss.model.box, 0)
	assert_same(ss.current_scroll(), ss._songs)
	assert_eq(ss.model.song_ids().size(), lib.boxes[0]["songs"].size(), "清單是那箱的歌")
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1, "中間是 model.song 那條")
	_until(ss, t0 + 1.70)
	assert_true(ss.animating(), "新清單滑入中")
	_until(ss, t0 + 1.75)
	assert_false(ss.animating(), "1.733 秒播完")
	assert_eq(_count(ss, DECIDE), 0, "進箱沒有 DecideSong")
	assert_eq(_count(ss, DON), 1, "咚只有點擊當下那一聲")


func test_taps_and_drags_during_transition_are_ignored() -> void:
	var ss := _chara_screen()
	ss.chara_time = 10.0
	_frame(ss, 3)
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 0.3)
	_tap_now(ss, _center(ss))   # 再點中間（連點）
	assert_false(_pose_key(ss).begins_with(DECIDE_KEY + "0|"), "再點之後馬上看：決定動作沒有重播（回到第 0 格）")
	_tap_now(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())   # 點下一條
	assert_false(_pose_key(ss).begins_with(DECIDE_KEY + "0|"), "點下一條之後也沒有")
	var p := _center(ss)
	_touch(ss, p, true)
	_frame(ss)
	_drag(ss, p - Vector2(0, 100))
	_frame(ss)
	_drag(ss, p - Vector2(0, 200))
	_frame(ss)
	_touch(ss, p - Vector2(0, 200), false)
	_frame(ss)
	assert_eq(ss.current_scroll().pos, 0.0, "曲種層沒捲")
	_until(ss, t0 + 1.3)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "前提：已翻、新清單滑入中")
	assert_true(ss.animating())
	_tap_now(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())   # 滑入中點下一首
	var restarted := false
	for i in 2000:
		if not ss.animating():
			break
		if _pose_key(ss).begins_with(DECIDE_KEY + "0|"):
			restarted = true
		_frame(ss)
	assert_false(ss.animating())
	assert_false(restarted, "決定動作沒有回到第 0 格")
	_settle(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.model.box, 0, "是第一次點的那箱")
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1, "曲名層沒捲：停在 model.song")
	assert_eq(ss.model.song, ss.model.song_ids()[0])
	assert_eq(_count(ss, DECIDE, n), 0, "進箱沒有 DecideSong")
	assert_eq(_count(ss, DON, n), 1, "咚 1 筆")
	assert_false(ss.pressing())


func test_back_during_enter_box_is_swallowed() -> void:
	var ss := _screen()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 0.5)
	var n := ss.sfx.log.size()
	assert_true(ss.back(), "動畫中返回：吃掉（不交給呼叫端關 App）")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_eq(_count(ss, CANCEL, n), 0, "沒有 Cancel")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "進箱照常完成")
	_frame(ss, 30)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "沒有排進返回")
	assert_false(ss.animating())


func test_one_long_frame_crosses_flip_and_end() -> void:
	var ss := _screen()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	ss.chara_time += 3.0
	ss._process(3.0)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "跨過 flip：翻了")
	assert_false(ss.animating(), "跨過 done：播完")
	assert_same(ss.current_scroll(), ss._songs)
	assert_true(ss._flip_todo.is_empty(), "done 也處理了：待辦清掉")
	var p := ss.anim_params()
	assert_eq(p["e"], 1.0)
	assert_eq(p["frame_a"], 1.0)
	# 光暈相位從 done 那一刻起算（不是從這個延遲幀的 now）
	var ref := SelectAnim.from_layout(ss.layout)
	ref.reset(t0 + ref.secs("select_anim_enter_end"))
	var want := float(ref.params(ss.chara_time)["glow_a"])
	assert_lt(want, 0.99, "前提：從 done 起算的值和從 now 起算的（1.0）不同")
	assert_almost_eq(float(p["glow_a"]), want, 1e-6, "glow_a 從 done 起算")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "之後照常操作")


func test_exit_box_reverses_and_flips_midway() -> void:
	var ss := _screen()
	_tap(ss, SelectDraw.bar_rect(ss.layout, 2.0).get_center())
	_settle(ss)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.model.box, 2, "前提：在第 2 箱裡")
	var n := ss.sfx.log.size()
	var t := ss.chara_time
	assert_true(ss.back())
	assert_eq(_since(ss, n), [CANCEL], "Cancel 在按下當下")
	assert_true(ss.animating())
	_until(ss, t + 0.61)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "清單還在滑出")
	_until(ss, t + 0.635)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "0.6263 秒：翻")
	assert_same(ss.current_scroll(), ss._genres)
	assert_eq(ss.current_scroll().center(), 2, "游標在原本那箱")
	_until(ss, t + 1.155)
	assert_true(ss.animating())
	_until(ss, t + 1.175)
	assert_false(ss.animating(), "1.1665 秒播完")
	assert_eq(_count(ss, CANCEL, n), 1, "Cancel 只有一聲")


func test_close_bar_tap_plays_the_same_exit() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_tap(ss, SelectDraw.bar_rect(ss.layout, -1.0).get_center())
	_settle(ss)
	assert_eq(ss.current_scroll().center(), 0, "前提：停在とじる")
	_tap_now(ss, SelectDraw.bar_rect(ss.layout, 0.0).get_center())
	var t := ss.chara_time - DT
	assert_true(ss.animating(), "點とじる：播返回")
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_until(ss, t + 0.635)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	_finish(ss)
	assert_eq(ss.current_scroll().center(), 0)


func test_refresh_never_starts_an_animation() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	_frame(ss, 120)
	ss.model.set_text("a")
	ss.refresh()
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "前提：搜尋箱")
	assert_false(ss.animating())
	var p := ss.anim_params()
	for k: String in SelectAnim.REST:
		assert_eq(p[k], SelectAnim.REST[k], k)


## 曲名層手指按著時按返回鍵：返回照播，放開被吃掉也不會卡在按著
func test_back_while_pressing_does_not_leave_a_stuck_press() -> void:
	var ss := _screen()
	_tap(ss, _center(ss))
	var p := _center(ss)
	_touch(ss, p, true)
	_frame(ss)
	_drag(ss, p - Vector2(0, 40))
	_frame(ss)
	assert_true(ss.pressing(), "前提：按著")
	assert_true(_back(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_false(ss.pressing(), "翻的那一刻 refresh 收掉了按著的狀態")
	_touch(ss, p - Vector2(0, 40), false)
	_settle(ss)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "之後照常進箱")


# ---- 開難度面板與返回曲名層：清單淡完才翻、面板淡完才翻 ----

const CONTROLS := ["search", "filter", "sort", "settings"]


## 進第一箱、停在第一首、全開（不播放聲音檢查用）
func _on_first_song(ss: SongSelect) -> void:
	_tap(ss, _center(ss))
	_settle(ss)
	_frame(ss, 120)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(ss.current_scroll().center(), 1, "前提：停在第一首")


## 難度面板（動畫都播完）
func _on_courses(ss: SongSelect) -> void:
	_on_first_song(ss)
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	_frame(ss, 30)


func test_open_courses_flips_when_the_list_has_faded() -> void:
	var ss := _screen()
	_on_first_song(ss)
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	assert_true(ss.animating(), "點了開始動畫")
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "點擊當下模型還沒翻")
	assert_eq(_since(ss, n), [DON], "點擊當下只有咚（DecideSong 等面板淡入）")
	for key in CONTROLS:
		assert_true(ss.control_visible(key), key)
	_until(ss, t0 + 0.99)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "清單還沒淡完")
	assert_lt(float(ss.anim_params()["list_a"]), 0.1, "清單快淡完了")
	_until(ss, t0 + 1.01)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "1.0 秒清單淡完：翻")
	assert_same(ss.current_scroll(), ss._taps)
	for key in CONTROLS:
		assert_false(ss.control_visible(key), "翻的那一刻右上四顆鈕就藏起來：" + key)
	_until(ss, t0 + 2.00)
	assert_true(ss.animating(), "選中卡的游標還在淡入")
	_until(ss, t0 + 2.03)
	assert_false(ss.animating(), "2.0167 秒播完")
	assert_eq(_count(ss, DECIDE, n), 1, "DecideSong 只有一聲")


func test_open_courses_without_audio_does_not_animate() -> void:
	var lib := D.make_lib([[D.song("a/000.tja", 0, {"oni": 7}, "silent", false), D.song("a/001.tja", 0, {"oni": 7}, "loud")]])
	var ss := _screen(lib)
	_tap(ss, _center(ss))
	_settle(ss)
	ss.current_scroll().scroll_to(1)
	_settle(ss)
	assert_eq(ss.model.song, ss.model.song_ids()[0], "前提：停在沒音檔那首")
	var n := ss.sfx.log.size()
	_tap_now(ss, _center(ss))
	assert_false(ss.animating(), "不能開：沒有動畫")
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(_since(ss, n), [], "不出聲")
	assert_eq(ss._msg, SongSelect.MSG_NO_AUDIO, "照舊顯示訊息")


func test_card_tap_during_panel_fade_in_is_ignored() -> void:
	var ss := _screen()
	_on_first_song(ss)
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 1.5)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "前提：已翻、面板淡入中")
	assert_true(ss.animating())
	var cur := ss.model.course
	var cur_c := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[cur]).get_center()
	var other: String = "easy" if cur != "easy" else "oni"
	var other_c := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[other]).get_center()
	_tap_now(ss, cur_c)
	_tap_now(ss, cur_c)
	assert_signal_emit_count(ss, "chosen", 0)
	_tap_now(ss, other_c)
	_tap_now(ss, other_c)
	assert_eq(ss.model.course, cur, "游標沒被點動")
	assert_signal_emit_count(ss, "chosen", 0)
	_finish(ss)
	assert_eq(ss.model.course, cur)
	_tap(ss, other_c)
	assert_eq(ss.model.course, other, "播完之後：第一下移游標")
	assert_signal_emit_count(ss, "chosen", 0)
	_tap_now(ss, other_c)
	var t1 := ss.chara_time - DT
	assert_signal_emit_count(ss, "chosen", 0, "第二下開始決定動畫（還沒發）")
	assert_eq(ss.anim.kind(), SelectAnim.Kind.DECIDE)
	_until(ss, t1 + 2.5333 + DT)
	assert_signal_emit_count(ss, "chosen", 1, "2.5333 秒後才發")


func test_back_during_open_courses_is_swallowed() -> void:
	var ss := _screen()
	_on_first_song(ss)
	_tap_now(ss, _center(ss))
	var t0 := ss.chara_time - DT
	_until(ss, t0 + 0.5)
	var n := ss.sfx.log.size()
	assert_true(ss.back(), "動畫中返回：吃掉")
	assert_eq(_count(ss, CANCEL, n), 0, "沒有 Cancel")
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "開面板照常完成")
	_frame(ss, 30)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "沒有排進返回")
	_on_courses_back_swallowed(ss)


func _on_courses_back_swallowed(ss: SongSelect) -> void:
	var n := ss.sfx.log.size()
	assert_true(ss.back())
	_frame(ss, 5)
	assert_true(ss.back(), "返回動畫中再按返回：吃掉")
	assert_eq(_since(ss, n), [CANCEL], "只有第一次返回的 Cancel")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)


func test_course_back_fades_panel_then_list() -> void:
	for via_button: bool in [false, true]:
		var ss := _screen()
		_on_courses(ss)
		var n := ss.sfx.log.size()
		var t: float
		if via_button:
			_tap_now(ss, ss.layout.rect("select_back").get_center())
			t = ss.chara_time - DT
		else:
			t = ss.chara_time
			assert_true(ss.back(), "返回鍵回 true")
		assert_true(ss.animating())
		assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "按下當下模型還沒退")
		assert_eq(_since(ss, n), [CANCEL], "Cancel 在按下當下")
		_until(ss, t + 0.24)
		assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "面板還沒淡完")
		_until(ss, t + 0.26)
		assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "0.25 秒面板淡完：退")
		assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1, "游標在那首")
		for key in CONTROLS:
			assert_true(ss.control_visible(key), "退的那一刻四顆鈕回來：" + key)
		_until(ss, t + 0.49)
		assert_true(ss.animating(), "清單淡入中")
		_until(ss, t + 0.51)
		assert_false(ss.animating(), "0.5 秒播完")
		assert_eq(_count(ss, CANCEL, n), 1, "Cancel 只有一聲（via_button=%s）" % via_button)


## 一個很長的幀跨過 flip 與 done
func test_open_courses_one_long_frame_crosses_flip_and_end() -> void:
	var ss := _screen()
	_on_first_song(ss)
	_tap_now(ss, _center(ss))
	ss.chara_time += 5.0
	ss._process(5.0)
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "翻了")
	assert_false(ss.animating(), "播完")
	assert_true(ss._flip_todo.is_empty(), "待辦清掉")
	assert_same(ss.current_scroll(), ss._taps)
	var p := ss.anim_params()
	assert_eq(p["panel_a"], 1.0)
	assert_eq(p["list_a"], 1.0)
	assert_eq(p["best_big"], 1.0)
	assert_eq(p["cursor_a"], 1.0)
	assert_eq(p["cursor_dy"], 0.0)
	assert_eq(ss._drawn_layer, SelectModel.Layer.COURSES, "畫出來的是難度面板")
	assert_eq(ss._drawn_p["panel_a"], 1.0, "畫出來的面板已全不透明")
	assert_eq(ss._drawn_p["cursor_a"], 1.0)
	assert_eq(_translucent(ss), [], "沒有半透明的非 front 項（大徽章本來就 0.5）")
	for key in CONTROLS:
		assert_false(ss.control_visible(key), key)
	_tap(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center())
	assert_signal_emit_count(ss, "chosen", 1, "之後照常操作")


func test_close_courses_one_long_frame_crosses_flip_and_end() -> void:
	var ss := _screen()
	_on_courses(ss)
	var n := ss.sfx.log.size()
	assert_true(ss.back())
	ss.chara_time += 5.0
	ss._process(5.0)
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS, "退了")
	assert_false(ss.animating())
	assert_true(ss._flip_todo.is_empty())
	assert_same(ss.current_scroll(), ss._songs)
	assert_eq(ss.current_scroll().center(), ss.model.song_ids().find(ss.model.song) + 1)
	var p := ss.anim_params()
	assert_eq(p["list_a"], 1.0)
	assert_eq(p["best_a"], 1.0)
	assert_eq(p["panel_a"], 1.0)
	assert_eq(ss._drawn_layer, SelectModel.Layer.SONGS, "畫出來的是曲名層")
	assert_eq(ss._drawn_p["list_a"], 1.0, "畫出來的清單已全不透明")
	assert_eq(ss._drawn_p["best_a"], 1.0)
	assert_eq(_translucent(ss), [], "沒有半透明的非 front 項")
	for key in CONTROLS:
		assert_true(ss.control_visible(key), key)
	assert_eq(_count(ss, CANCEL, n), 1)
	_back(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "之後照常返回")


## 同一幀裡時鐘讀兩次以上（_process 給 advance 的那次、_redraw_if_changed 經 anim_params 重讀、update_chara 載一步後重畫），
## 第一次在 flip 之前、之後的在 flip 之後（甚至過了 done）：模型還沒翻，畫出來的必須是翻之前那一邊的參數
class SkewSelect extends SongSelect:
	var skew := 0.0   ## 這一幀第二次以後的讀多加這麼多秒
	var reads := 0

	func chara_now() -> float:
		reads += 1
		return chara_time + (skew if reads > 1 else 0.0)


func _skew_screen() -> SkewSelect:
	var lib := _lib()
	var m := SelectModel.new()
	m.setup(lib, {}, settings)
	var ss := SkewSelect.new()
	ss.layout = D.layout()
	ss.viewport_override = Vector2(1920, 1080)
	ss.chara_time = 0.0
	add_child_autofree(ss)
	ss.set_process(false)
	ss.setup(m, lib, _skin_with_bars(), true)
	watch_signals(ss)
	return ss


## 推到 flip 前一刻，再推一幀：這一幀第一次讀在 flip 前 0.5ms、之後的讀晚 skew 秒。
## 斷言：模型、畫出來的層都還是 old；畫出來的參數＝第一次讀那一刻的參數（光暈與交替相位除外）
func _assert_straddle_draws_old(ss: SkewSelect, skew: float, old: SelectModel.Layer, key: String, want: float) -> void:
	var flip: float = ss.anim._flip_t
	while ss.chara_time + DT < flip - 0.0005:
		_frame(ss)
	var t := flip - 0.0005
	ss.skew = skew
	ss.reads = 0
	var dt := t - ss.chara_time
	ss.chara_time = t
	ss._process(dt)
	ss.skew = 0.0
	assert_gt(ss.reads, 1, "前提：這一幀讀了不只一次時鐘")
	assert_eq(ss.model.layer, old, "前提：第一次讀在 flip 前，這一幀模型還沒翻（skew %s）" % skew)
	assert_eq(ss._drawn_layer, int(old), "畫的是舊的層")
	assert_almost_eq(float(ss._drawn_p[key]), want, 1e-3, "畫出來的 %s 是翻之前那一邊的（skew %s）" % [key, skew])
	var ref := ss.anim.params(t)
	for k: String in ref:
		if k != "glow_a" and k != "alt_ura":
			assert_almost_eq(float(ss._drawn_p[k]), float(ref[k]), 0.01, "%s（skew %s）" % [k, skew])   # 0.5ms 內連續變的量差 0.002
	_frame(ss)
	assert_ne(ss.model.layer, old, "下一幀照常翻")
	_finish(ss)


func test_open_courses_clock_straddling_flip_draws_the_list() -> void:
	for skew: float in [0.001, 1.1]:   # 1.1＞done−flip（2.0166−1.0）
		var ss := _skew_screen()
		_on_first_song(ss)
		_tap_now(ss, _center(ss))
		_assert_straddle_draws_old(ss, skew, SelectModel.Layer.SONGS, "list_a", 0.0)


func test_course_back_clock_straddling_flip_draws_the_panel() -> void:
	for skew: float in [0.001, 0.3]:   # 0.3＞done−flip（0.25）
		var ss := _skew_screen()
		_on_courses(ss)
		assert_true(ss.back())
		_assert_straddle_draws_old(ss, skew, SelectModel.Layer.COURSES, "panel_a", 0.0)


func test_enter_box_clock_straddling_flip_draws_the_genres() -> void:
	for skew: float in [0.001, 0.7]:   # 0.7＞done−flip（1.7333−1.1147）
		var ss := _skew_screen()
		_settle(ss)
		_tap_now(ss, _center(ss))
		_assert_straddle_draws_old(ss, skew, SelectModel.Layer.GENRES, "box_a", 0.0)


func test_exit_box_clock_straddling_flip_draws_the_songs() -> void:
	for skew: float in [0.001, 0.6]:   # 0.6＞done−flip（1.1665−0.6263）
		var ss := _skew_screen()
		_on_first_song(ss)
		assert_true(ss.back())
		_assert_straddle_draws_old(ss, skew, SelectModel.Layer.SONGS, "box_a", 1.0)


## 試聽：返回曲種層的動畫翻模型前，曲名層停著的歌 DWELL 照數、照讀檔、翻的那一刻又被 cancel → BGM 從頭重播。
## 返回動畫期間不開始新的試聽
func test_no_new_preview_during_exit_box() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	var fake: PreviewLoader = pair[1]
	_open_box_now(ss)
	_frame(ss, 12)   # 0.1 秒：DWELL（0.5）還沒滿
	assert_false(ss.preview.loading() or ss.preview.is_playing(), "前提：還沒開始")
	assert_true(ss.back())
	assert_eq(ss.anim.kind(), SelectAnim.Kind.EXIT_BOX)
	var started := -1
	for i in 600:
		if ss.model.layer != SelectModel.Layer.SONGS:
			break
		_frame(ss)
		if started < 0 and (ss.preview.loading() or ss.preview.is_playing()):
			started = i
		OS.delay_msec(1)
	assert_eq(started, -1, "翻之前不開始讀、不開播（第一次出現在第 %d 幀）" % started)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "前提：推到翻了")
	OS.delay_msec(30)
	_frame(ss)
	assert_signal_emit_count(ss.preview, "started", 0, "試聽 0 次開播")
	assert_eq(fake.calls.size(), 0, "也沒有讀檔")


## 返回曲種層時試聽已經在播：照舊（由翻那一刻的 cancel 停）。只擋新的、不擋進行中的
func test_exit_box_keeps_a_playing_preview_until_the_flip() -> void:
	var pair := _audible()
	var ss: SongSelect = pair[0]
	_open_box_now(ss)
	assert_true(_until_preview(ss), "前提：在播")
	assert_true(ss.back())
	_frame(ss, 6)
	assert_true(ss.preview.is_playing(), "翻之前照播")
	_finish(ss)
	assert_false(ss.preview.is_playing(), "翻了：停")


## 返回：慣性捲動中按返回，返回動畫期間清單不再捲（不出 ka、中間條不換）
func test_back_during_inertia_stops_the_list() -> void:
	var lib := D.make_lib([_songs(40, "a")])
	var ss := _screen(lib)
	_tap(ss, _center(ss))
	_settle(ss)
	var c := _center(ss)
	_touch(ss, c, true)
	for i in 4:
		_drag(ss, c - Vector2(0, 60.0 * (i + 1)))
		_frame(ss)
	_touch(ss, c - Vector2(0, 240), false)
	_frame(ss, 2)
	assert_false(ss.current_scroll().settled(), "前提：清單還在動")
	assert_true(ss.current_scroll().moving(), "前提：慣性中")
	var center := ss.current_scroll().center()
	var n := ss.sfx.log.size()
	assert_true(ss.back())
	assert_eq(ss.current_scroll().center(), center)
	var moved := -1
	for i in 600:
		_frame(ss)
		if ss.model.layer != SelectModel.Layer.SONGS:
			break
		if moved < 0 and ss.current_scroll().center() != center:
			moved = i
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES, "前提：推到翻了")
	assert_eq(moved, -1, "翻之前中間條沒換（第一次換在第 %d 幀）" % moved)
	assert_eq(_count(ss, KA, n), 0, "沒有 ka")
	assert_eq(_since(ss, n), [CANCEL], "只有 Cancel")


# ---- 決定開打：播完 2.5333 秒才發 chosen ----

## 難度面板上點游標所在的卡（第二下＝開打）；回點擊（放開）那一刻的 chara_time
func _decide_now(ss: SongSelect) -> float:
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[ss.model.course]).get_center())
	return ss.chara_time - DT


## 清單裡的大徽章（CourseSymbol 上格）與疊白（下格）
func _badges(ss: SongSelect) -> Array:
	return ss.current_items().filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).contains("Difficulty_Select/CourseSymbol/"))


func test_decide_waits_152_frames_before_chosen() -> void:
	var ss := _chara_screen(null, true, _chara_tree(["songselect_loop", "10combomax", "10combo"]))
	watch_signals(ss)
	_frame(ss, 5)
	assert_true(ss.chara.loaded(), "前提：咚醬四步載完")
	_on_courses(ss)
	var song: Dictionary = ss.lib.songs[ss.model.song]
	var course := ss.model.course
	assert_ne(ss.preview.focused(), "", "前提：難度面板上 focus 那首")
	var n := ss.sfx.log.size()
	var t0 := _decide_now(ss)
	assert_signal_emit_count(ss, "chosen", 0, "點下去不馬上發")
	assert_true(ss.animating(), "決定動畫在播")
	assert_eq(ss.anim.kind(), SelectAnim.Kind.DECIDE)
	assert_eq(_since(ss, n), [DON, START], "咚與開打音在點擊當下一起送")
	assert_eq(ss.preview.focused(), "", "試聽在點擊當下取消")
	assert_string_starts_with(_pose_key(ss), SelectCharaState.START + ":", "咚醬開打動作")
	assert_almost_eq(ss.anim.secs("select_anim_decide"), 2.5333, 1e-9, "152 幀＝2.5333 秒")
	_until(ss, t0 + 2.50)
	assert_signal_emit_count(ss, "chosen", 0, "2.50 秒還沒發")
	assert_true(ss.animating())
	_until(ss, t0 + 2.55)
	assert_signal_emit_count(ss, "chosen", 1, "2.5333 秒播完才發")
	assert_eq(get_signal_parameters(ss, "chosen", 0), [song, course])
	assert_false(ss.animating())
	assert_eq(_since(ss, n), [DON, START], "之間沒有別的聲音")


## 決定動畫播完之後參數停在末值：發了 chosen 之後畫面被換掉之前再推幾幀，大徽章仍不透明、沒有疊白、黃底不白（沒有閃回 0.5）
func test_decide_end_state_stays_after_chosen() -> void:
	var ss := _screen()
	_on_courses(ss)
	var t0 := _decide_now(ss)
	_until(ss, t0 + 0.2)
	assert_gt(float(ss._drawn_p["badge_white"]), 0.5, "前提：播放中畫了疊白")
	assert_eq(_badges(ss).size(), 2, "播放中：徽章＋疊白")
	_until(ss, t0 + 2.55)
	assert_signal_emit_count(ss, "chosen", 1)
	for i in 3:
		assert_eq(_badges(ss).size(), 1, "疊白退掉")
		assert_eq(_badges(ss)[0]["mod"].a, 1.0, "大徽章不透明（第 %d 幀）" % i)
		assert_eq(float(ss._drawn_p["badge_a"]), 1.0)
		assert_eq(float(ss._drawn_p["card_white"]), 0.0)
		_frame(ss, 10)
	assert_signal_emit_count(ss, "chosen", 1, "只發一次")


## 決定動畫中按返回：吃掉（回 true）、不出聲、不退層、不改難度；chosen 照發一次、參數是原本那個難度
func test_back_during_decide_keeps_course_and_chosen_once() -> void:
	var ss := _screen()
	_on_courses(ss)
	var course := ss.model.course
	var song: Dictionary = ss.lib.songs[ss.model.song]
	var t0 := _decide_now(ss)
	_until(ss, t0 + 1.0)
	var n := ss.sfx.log.size()
	assert_true(ss.back(), "決定中返回：吃掉")
	assert_eq(_count(ss, CANCEL, n), 0, "沒有 Cancel")
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "沒有退層")
	assert_eq(ss.model.course, course)
	assert_eq(ss.anim.kind(), SelectAnim.Kind.DECIDE, "沒有換成返回動畫")
	_finish(ss)
	_frame(ss, 30)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_eq(get_signal_parameters(ss, "chosen", 0), [song, course])
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)


## 一個很長的幀跨過整段決定動畫 → chosen 恰一次；畫出來的已是末值
func test_long_frame_during_decide_emits_chosen_once() -> void:
	var ss := _screen()
	_on_courses(ss)
	var song: Dictionary = ss.lib.songs[ss.model.song]
	var course := ss.model.course
	_decide_now(ss)
	ss.chara_time += 5.0
	ss._process(5.0)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_eq(get_signal_parameters(ss, "chosen", 0), [song, course])
	assert_false(ss.animating())
	assert_eq(float(ss._drawn_p["badge_a"]), 1.0, "畫出來的大徽章已是不透明")
	assert_eq(float(ss._drawn_p["badge_white"]), 0.0)
	assert_eq(float(ss._drawn_p["card_white"]), 0.0)
	assert_eq(_badges(ss).size(), 1)
	assert_eq(_badges(ss)[0]["mod"].a, 1.0)
	_frame(ss, 10)
	assert_signal_emit_count(ss, "chosen", 1, "之後再推也不再發")


## 決定中點別的卡、點↩、拖：chosen 的參數不變、沒有 ka／Cancel
func test_taps_during_decide_do_nothing() -> void:
	var ss := _screen()
	_on_courses(ss)
	var course := ss.model.course
	var song: Dictionary = ss.lib.songs[ss.model.song]
	var other: String = "easy" if course != "easy" else "oni"
	var t0 := _decide_now(ss)
	var n := ss.sfx.log.size()
	_until(ss, t0 + 0.5)
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[other]).get_center())
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[other]).get_center())
	assert_eq(ss.model.course, course, "游標沒動")
	_tap_now(ss, ss.layout.rect("select_back").get_center())
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "↩ 沒動作")
	var p := _center(ss)
	_touch(ss, p, true)
	_frame(ss)
	_drag(ss, p - Vector2(0, 200))
	_frame(ss)
	_touch(ss, p - Vector2(0, 200), false)
	_frame(ss)
	assert_false(ss.pressing())
	assert_eq(_count(ss, KA, n), 0, "沒有 ka")
	assert_eq(_count(ss, CANCEL, n), 0, "沒有 Cancel")
	assert_eq(_since(ss, n), [], "沒有任何聲音")
	_finish(ss)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_eq(get_signal_parameters(ss, "chosen", 0), [song, course])


## 畫出來的清單裡半透明（alpha＜1）的非 front 項；光暈項與難度大徽章（平時就 0.5）不算
func _translucent(ss: SongSelect) -> Array:
	var out := []
	for it: Dictionary in ss.current_items():
		if it.get("front", false) or it.get("glow", false) or str(it.get("tex", "")).contains("Difficulty_Select/CourseSymbol/"):
			continue
		var c: Color = it.get("mod", Color.WHITE) if it.has("tex") else it.get("color", Color.WHITE)
		if c.a < 1.0:
			out.append(it)
	return out


# ---- おに⇄裏交替接上時間：每 1.5 秒換相，換相時清單與 front 一起重建 ----

## 一箱：第一首有 oni 與 ura（交替）、第二首只有 oni
func _alt_lib() -> SongLibrary:
	return D.make_lib([[D.song("a/000.tja", 0, {"easy": 2, "oni": 7, "ura": 9}, "both"), D.song("a/001.tja", 0, {"easy": 2, "oni": 7}, "oni only")]])


## 畫出來的第四個難度格（曲名層展開條；Difficulty_Panel 的格）與小牌的難度圖示：回 [第四格的難度列, 小牌的難度列]（COURSES 的索引）
func _alt_shown(ss: SongSelect) -> Array:
	var chips := ss.current_items().filter(func(it: Dictionary) -> bool: return it.get("tex", "") == SelectDraw.DIR + "Difficulty_Panel.png")
	var sym := ss.current_items().filter(func(it: Dictionary) -> bool: return it.get("tex", "") == SelectDraw.DIR + "BestScorePanel/CourseSymbol.png")
	var chip := int(chips[3]["src"].position.x / SelectDraw.CHIP_SRC_W) if chips.size() == 4 else -1
	var small := int(sym[0]["src"].position.y / 40.0) if sym.size() > 0 else -1
	return [chip, small]


func test_alt_ura_follows_time_on_songs() -> void:
	var ss := _screen(_alt_lib())
	_songs_open(ss)
	assert_eq(ss.model.song, 0, "前提：停在有裏的那首")
	var ph: float = ss.anim._phase_t   # 這次黃框出現（全開）的時刻＝交替的相位起點
	_until(ss, ph + 0.75)
	assert_eq(_alt_shown(ss), [3, 3], "前 1.5 秒：おに（第四格、小牌）")
	var n := ss.build_count
	_until(ss, ph + 2.25)
	assert_eq(_alt_shown(ss), [4, 4], "1.5–3.0 秒：裏")
	assert_true(ss._drawn_p["alt_ura"])
	_until(ss, ph + 3.75)
	assert_eq(_alt_shown(ss), [3, 3], "3.0 秒起：回おに")
	assert_eq(ss.build_count, n + 2, "跨兩次換相：清單恰好重建 2 次")
	# 只有 oni 的歌：不因交替重建
	_tap(ss, SelectDraw.bar_rect(ss.layout, 1.0).get_center())
	_settle(ss)
	_frame(ss, 120)
	assert_eq(ss.model.song, 1, "前提：只有 oni 那首")
	assert_eq(ss.anim_params()["e"], 1.0, "前提：全開")
	var m := ss.build_count
	var t := ss.chara_time
	_until(ss, t + 3.0)
	assert_eq(ss.build_count, m, "只有 oni：3 秒不重建")
	assert_eq(_alt_shown(ss)[0], 3)


# ---- 2026-12-07：難度面板的成績牌おに／裏交替；交替的時鐘穿過開面板、面板停留、關面板、決定都不重設 ----

## _alt_lib 加上紀錄：第一首 おに 111111、裏 999999（大牌換難度時分數也要跟著換）；記住的難度＝おに（開面板時游標在おに）
func _alt_rec_screen() -> SongSelect:
	var lib := _alt_lib()
	settings.set_value(SelectModel.KEY_COURSE, "oni")
	var ss := _screen(lib)
	var recs := {}
	for c: String in ["oni", "ura"]:
		recs[SongLibrary.chart_key(lib.songs[0], c)] = {"score": 111111 if c == "oni" else 999999, "good": 1, "ok": 0, "bad": 0, "roll": 0, "plays": 1}
	ss.model.setup(lib, recs, settings)
	ss.refresh()
	return ss


## 畫出來的成績牌難度圖示（BestScorePanel/CourseSymbol）的難度列，依清單順序（交叉淡換時大牌在前、小牌在後）
func _best_rows(ss: SongSelect) -> Array:
	return ss.current_items().filter(func(it: Dictionary) -> bool: return it.get("tex", "") == SelectDraw.DIR + "BestScorePanel/CourseSymbol.png") \
			.map(func(it: Dictionary) -> int: return int(it["src"].position.y / 40.0))


## 畫出來的分數（1:1 的 Number 格）
func _big_score(ss: SongSelect) -> String:
	return "".join(ss.current_items().filter(func(it: Dictionary) -> bool:
		return it.get("tex", "") == SelectDraw.DIR + "BestScorePanel/Number.png" and it["dst"].size.x == 24.0) \
			.map(func(it: Dictionary) -> String: return str(int(it["src"].position.x / 24.0))))


## t0（曲名層展開的那一刻）起算的 1.5 秒時鐘現在該畫的難度列：裏 4、おに 3；離換相邊界不到 2ms 回 -1（不比）
func _clock_row(ss: SongSelect, t0: float) -> int:
	var k := (ss.chara_time - t0) / 1.5
	if absf(k - roundf(k)) * 1.5 < 0.002:
		return -1
	return 4 if posmod(floori(k), 2) == 1 else 3


## 推到 to 為止，每幀比對畫出來的每一張成績牌都是時鐘那一相；回不符的幀
func _rows_follow_clock(ss: SongSelect, t0: float, to: float) -> Array:
	var bad := []
	while ss.chara_time < to:
		_frame(ss)
		var want := _clock_row(ss, t0)
		var rows := _best_rows(ss)
		if want >= 0 and (rows.is_empty() or rows.any(func(r: int) -> bool: return r != want)):
			bad.append("%.3f 層%d 畫 %s 應 %d" % [ss.chara_time - t0, ss.model.layer, rows, want])
	return bad


## 裏相時點開面板：flip 前（曲名層小牌）、交叉淡換（大小牌同一幀同一相）、面板停留都照同一條時鐘，不跳回おに；
## 面板停留跨過邊界：大牌的圖示與分數換成另一個難度、清單真的重建；關面板回曲名層：小牌照同一條時鐘（沒重設）
func test_alt_clock_runs_through_open_courses_panel_and_close() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	assert_eq(ss.model.song, 0, "前提：停在有裏的那首")
	var t0: float = ss.anim._phase_t   # 這次展開的時刻（點面板之前讀；之後全照 t0＋1.5k 算）
	_until(ss, t0 + 1.6)
	assert_eq(_best_rows(ss), [4], "前提：裏相")
	_tap_now(ss, _center(ss))
	assert_eq(ss.anim.kind(), SelectAnim.Kind.OPEN_COURSES)
	var bad := []
	var pre_flip_ura := 0
	var fades := 0
	var pre_flip := 0
	var extra := 0
	while ss.animating():
		var n0 := ss.build_count
		bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + DT / 2.0))
		if ss.model.layer == SelectModel.Layer.SONGS:
			pre_flip += 1
			if ss.build_count - n0 != 1:
				extra += 1   # 翻之前：播放中本來每幀重建一次；多或少都算
		if ss.model.layer == SelectModel.Layer.SONGS and _best_rows(ss) == [4]:
			pre_flip_ura += 1
		if ss.model.layer == SelectModel.Layer.COURSES and _best_rows(ss).size() == 2:
			fades += 1
		if ss.chara_time > t0 + 10.0:
			fail_test("10 秒還沒播完")
			return
	assert_gt(pre_flip_ura, 30, "flip 之前的小牌是裏（不跳回おに）")
	assert_gt(pre_flip, 60, "前提：翻之前推了 1 秒左右")
	assert_eq(extra, 0, "翻之前每幀恰好重建一次")
	assert_gt(fades, 0, "前提：有交叉淡換的幀")
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(ss.model.course, "oni", "前提：游標在おに")
	# 面板停留，跨過下一個邊界
	var b := t0 + 1.5 * ceilf((ss.chara_time - t0) / 1.5 + 0.1)
	bad.append_array(_rows_follow_clock(ss, t0, b - 0.05))
	var r1 := _best_rows(ss)
	var s1 := _big_score(ss)
	var n := ss.build_count
	bad.append_array(_rows_follow_clock(ss, t0, b + 0.05))
	var r2 := _best_rows(ss)
	assert_eq(r1.size(), 1, "面板停留：只有大牌")
	assert_ne(r2, r1, "跨過邊界：大牌的難度圖示換了")
	assert_eq([s1, _big_score(ss)], ["111111", "999999"] if r1 == [3] else ["999999", "111111"], "分數跟著換")
	assert_gt(ss.build_count, n, "真的重建")
	# 關面板回曲名層
	assert_true(ss.back())
	assert_eq(ss.anim.kind(), SelectAnim.Kind.CLOSE_COURSES)
	bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + 4.0))
	assert_false(ss.animating())
	assert_eq(ss.model.layer, SelectModel.Layer.SONGS)
	assert_eq(bad, [], "每一幀都照 t0 起算的時鐘")


## 游標在かんたん → 大牌是かんたん、跨過邊界不變；游標在裏（外推）→ 也交替
func test_alt_panel_big_follows_cursor_course() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	var t0: float = ss.anim._phase_t
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT["easy"]).get_center())
	assert_eq(ss.model.course, "easy", "前提：游標在かんたん")
	var seen := {}
	var t := ss.chara_time
	while ss.chara_time < t + 3.2:   # 至少跨兩個邊界
		_frame(ss)
		seen[str(_best_rows(ss))] = true
	assert_eq(seen.keys(), ["[0]"], "游標在かんたん：大牌一直是かんたん")
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT["oni"]).get_center())
	_tap_now(ss, SelectDraw.flip_rect(ss.layout).get_center())
	assert_eq(ss.model.course, "ura", "前提：游標在裏")
	var bad := _rows_follow_clock(ss, t0, ss.chara_time + 3.2)
	assert_eq(bad, [], "游標在裏：大牌照時鐘交替")


## 篩選指定難度（おに）：不是兩相歌，曲名層小牌與面板大牌都不交替、不因換相重建
func test_alt_off_when_filter_names_a_course() -> void:
	var ss := _alt_rec_screen()
	ss.model.set_filter({"course": "oni", "level_min": 1, "level_max": 10, "played": "all", "text": ""})
	ss.refresh()
	_songs_open(ss)
	assert_eq(ss.model.song, 0)
	var t := ss.chara_time
	var seen := {}
	while ss.chara_time < t + 3.2:
		_frame(ss)
		seen[str(_best_rows(ss))] = true
	assert_eq(seen.keys(), ["[3]"], "曲名層小牌一直是おに")
	_tap(ss, _center(ss))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(ss.model.course, "oni")
	var n := ss.build_count
	seen = {}
	t = ss.chara_time
	while ss.chara_time < t + 3.2:
		_frame(ss)
		seen[str(_best_rows(ss))] = true
	assert_eq(seen.keys(), ["[3]"], "面板大牌一直是おに")
	assert_eq(ss.build_count, n, "沒有因換相重建")


## 決定動畫（2.53 秒）裡跨過邊界大牌照換；chosen 仍恰好一次
func test_alt_clock_runs_through_decide() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	var t0: float = ss.anim._phase_t
	_tap(ss, _center(ss))
	assert_eq(ss.model.course, "oni", "前提：游標在おに")
	_decide_now(ss)
	assert_eq(ss.anim.kind(), SelectAnim.Kind.DECIDE)
	var seen := {}
	var bad := []
	var t := ss.chara_time
	while ss.chara_time < t + 3.0:
		bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + DT / 2.0))
		if ss.animating():
			seen[str(_best_rows(ss))] = true
	assert_eq(bad, [], "決定動畫中與播完後都照時鐘")
	assert_eq(seen.size(), 2, "動畫中兩相都畫過（跨過邊界）")
	assert_signal_emit_count(ss, "chosen", 1, "chosen 恰好一次")


## OPEN_COURSES 翻之前跨過換相邊界（裏 → おに）——小牌照時鐘換，但每幀仍恰好重建一次（換相不會多重建）
func test_alt_open_courses_crossing_boundary_rebuilds_once_per_frame() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	var t0: float = ss.anim._phase_t
	_until(ss, t0 + 2.25)
	assert_eq(_best_rows(ss), [4], "前提：裏相")
	_tap_now(ss, _center(ss))
	assert_eq(ss.anim.kind(), SelectAnim.Kind.OPEN_COURSES)
	var frames := 0
	var extra := 0
	var seen := {}
	var bad := []
	while ss.model.layer == SelectModel.Layer.SONGS:
		var n := ss.build_count
		bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + DT / 2.0))
		frames += 1
		if ss.model.layer == SelectModel.Layer.SONGS:
			seen[str(_best_rows(ss))] = true
			if ss.build_count - n != 1:
				extra += 1
		if frames > 600:
			fail_test("600 幀還沒翻")
			return
	assert_gt(frames, 60, "前提：翻之前推了 1 秒左右")
	assert_eq(seen.size(), 2, "前提：翻之前跨過邊界（裏與おに都畫過）")
	assert_eq(extra, 0, "翻之前每幀恰好重建一次")
	assert_eq(bad, [], "翻之前照時鐘")


## 返回曲種層（EXIT_BOX）播放中凍結在上次畫的那一相——裏相時按返回，翻之前小牌與第四格一直是裏，
## 就算時鐘已跨過邊界（段內 params 的 alt_ura 固定 false，不凍結的話清單淡出時會跳回おに）
func test_alt_frozen_through_exit_box() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	var t0: float = ss.anim._phase_t
	_until(ss, t0 + 2.8)   # EXIT_BOX 翻得快（約 0.6 秒）：接近邊界才按，翻之前會跨過 3.0
	assert_eq(_alt_shown(ss), [4, 4], "前提：裏相")
	assert_true(ss.back())
	assert_eq(ss.anim.kind(), SelectAnim.Kind.EXIT_BOX)
	var frames := 0
	var past := 0
	var bad := []
	while ss.model.layer == SelectModel.Layer.SONGS:
		var rows := _best_rows(ss)
		if rows != [4] or (_alt_shown(ss)[0] != -1 and _alt_shown(ss)[0] != 4):
			bad.append("%.3f %s" % [ss.chara_time - t0, _alt_shown(ss)])
		if ss.chara_time > t0 + 3.0:
			past += 1
		_frame(ss)
		frames += 1
		if frames > 600:
			fail_test("600 幀還沒翻")
			return
	assert_eq(bad, [], "翻之前一直是裏")
	assert_gt(past, 0, "前提：翻之前時鐘已跨過 3.0 秒（照時鐘會是おに）")
	_finish(ss)
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)
	assert_false(ss._drawn_p["alt_ura"], "曲種層：有效相 false")


## 進箱（ENTER_BOX）段內與翻後到 done 前小牌都是おに；done 之後時鐘從 done 起算（1.5 秒後才第一次變裏）
func test_alt_enter_box_is_oni_and_clock_starts_at_done() -> void:
	var ss := _alt_rec_screen()
	_tap_now(ss, _center(ss))
	assert_eq(ss.anim.kind(), SelectAnim.Kind.ENTER_BOX)
	var bad := []
	var after_flip := 0
	while ss.animating():
		_frame(ss)
		if ss.animating() and ss.model.layer == SelectModel.Layer.SONGS:
			after_flip += 1
			var rows := _best_rows(ss)
			if not rows.is_empty() and rows != [3]:
				bad.append("%.3f %s" % [ss.chara_time, rows])
		if ss.chara_time > 10.0:
			fail_test("10 秒還沒播完")
			return
	assert_gt(after_flip, 0, "前提：有翻後、done 前的幀")
	assert_eq(bad, [], "段內一直是おに")
	assert_eq(ss.model.song, 0, "前提：中間是有裏的那首")
	var td := ss.chara_time   # done 落在上一幀與這一幀之間（差不到 DT）
	_until(ss, td + 1.5 - 0.05)
	assert_eq(_best_rows(ss), [3], "done＋1.45：仍是おに")
	_until(ss, td + 1.5 + 0.05)
	assert_eq(_best_rows(ss), [4], "done＋1.55：裏")


## 按在已展開的中間條上、抖 5px（清單離開整數條＝不是停住）、放開＝點一下 → 開難度面板；
## 段中清單吸附回整數條（list_update 停住那支）不可重設交替時鐘：開面板途中與面板上都照 t0 起算的時鐘
func test_alt_clock_survives_jitter_tap_into_open_courses() -> void:
	var ss := _alt_rec_screen()
	_songs_open(ss)
	var t0: float = ss.anim._phase_t
	_until(ss, t0 + 1.6)
	assert_eq(_best_rows(ss), [4], "前提：裏相")
	var p := _center(ss)
	_touch(ss, p, true)
	_frame(ss)
	_drag(ss, p - Vector2(0, 5))
	_frame(ss)
	var jitter_rows := [_best_rows(ss)]
	var rest_during_drag: bool = ss.anim._at_rest
	_touch(ss, p - Vector2(0, 5), false)
	_frame(ss)
	jitter_rows.append(_best_rows(ss))
	assert_false(rest_during_drag, "前提：抖動那幾幀清單不是停住")
	assert_eq(ss.anim.kind(), SelectAnim.Kind.OPEN_COURSES, "前提：放開＝點一下，開始開面板")
	assert_false(ss.anim._at_rest, "前提：段開始時清單還沒停住（之後會在段中停住）")
	gut.p("抖動那兩幀的小牌 %s" % [jitter_rows])
	var settled_in_segment := false
	var bad := []
	while ss.animating():
		bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + DT / 2.0))
		settled_in_segment = settled_in_segment or (ss.animating() and ss.anim._at_rest)
		if ss.chara_time > t0 + 10.0:
			fail_test("10 秒還沒播完")
			return
	assert_true(settled_in_segment, "前提：段中清單停住了（走到 list_update 停住那支）")
	bad.append_array(_rows_follow_clock(ss, t0, ss.chara_time + 3.2))
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_eq(bad, [], "開面板途中與面板上都照 t0 起算的時鐘")


## 開打之後（chosen 已發、AppMain 還沒換掉畫面）：再點卡、點別的卡、點↩、拖、返回鍵都不動作——animating() 已經 false，擋的是 _chosen
func test_after_chosen_input_and_back_do_nothing() -> void:
	var ss := _screen()
	_on_courses(ss)
	var course := ss.model.course
	var other: String = "easy" if course != "easy" else "oni"
	var t0 := _decide_now(ss)
	_until(ss, t0 + 2.55)
	assert_signal_emit_count(ss, "chosen", 1)
	assert_false(ss.animating(), "前提：決定動畫播完")
	var n := ss.sfx.log.size()
	var cur := SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[course]).get_center()
	_tap_now(ss, cur)
	_tap_now(ss, cur)
	_tap_now(ss, SelectDraw.card_rect(ss.layout, SelectDraw.COURSE_SLOT[other]).get_center())
	_tap_now(ss, ss.layout.rect("select_back").get_center())
	var p := _center(ss)
	_touch(ss, p, true)
	_frame(ss)
	_drag(ss, p - Vector2(0, 200))
	_frame(ss)
	_touch(ss, p - Vector2(0, 200), false)
	assert_true(ss.back(), "返回鍵：吃掉")
	var busy := false
	var t1 := ss.chara_time
	while ss.chara_time < t1 + 3.0:
		_frame(ss)
		busy = busy or ss.animating()
	assert_false(busy, "沒有再開始任何動畫")
	assert_signal_emit_count(ss, "chosen", 1, "chosen 仍只有一次")
	assert_eq(_since(ss, n), [], "沒有新的音效（含 Cancel）")
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES, "沒有退層")
	assert_eq(ss.model.course, course, "游標沒動")


# ---- 閃白 shader 預熱 ----

func _warm_items(ds: DrawSurface) -> Array:
	return _shown(ds).filter(func(it: Dictionary) -> bool: return it.get("fx", "") == FxWhite.FX)


## 前幾幀清單層多畫一筆看不見的 FxWhite 項目（1×1、alpha 0、不給 src；照 FxEndShow.warm），過了就拿掉（強制重建一次）
func test_fxwhite_prewarm_first_frames() -> void:
	var ss := _screen()
	var w := _warm_items(ss._surface)
	assert_eq(w.size(), 1, "setup 後清單層有一筆預熱項")
	if w.size() == 1:
		assert_eq(w[0]["dst"], Rect2(0, 0, 1, 1), "1×1")
		assert_eq(float(w[0]["mod"].a), 0.0, "alpha 0：看不見")
		assert_false(w[0].has("src"), "不給 src（包的圖帶 margin，src 落在裁掉的邊會整筆不畫）")
		assert_true(ss._skin.texture(w[0]["tex"]) != null, "貼圖拿得到（拿不到就不畫、不會編譯）")
	assert_false(ss.current_items().any(func(it: Dictionary) -> bool: return it.get("fx", "") == FxWhite.FX), "預熱項不進 current_items()")
	_frame(ss, SongSelect.WARM_FRAMES - 1)
	assert_eq(_warm_items(ss._surface).size(), 1, "預熱期間一直在")
	_frame(ss)
	assert_eq(_warm_items(ss._surface).size(), 0, "過了 WARM_FRAMES 幀就拿掉（閒置也重建一次）")
	_frame(ss, 30)
	assert_eq(_warm_items(ss._surface).size(), 0)


## 咚醬換色（CharaTint）的 shader 也在前幾幀預熱（同 FxWhite：清單層一筆 1×1、alpha 0、不給 src）；don（不換色、"fx" 為 ""）不放
func test_charatint_prewarm_first_frames() -> void:
	for chara: String in ["katsu", "don"]:
		settings.set_values({"chara": chara})
		var ss := _chara_screen()
		var w := _shown(ss._surface).filter(func(it: Dictionary) -> bool: return it.get("fx", "") == CharaTint.FX)
		if chara == "don":
			assert_eq(w.size(), 0, "don 不換色：不預熱")
			var px := _shown(ss._surface).filter(func(it: Dictionary) -> bool: return it.get("dst") == Rect2(0, 0, 1, 1))
			assert_eq(px.size(), 1, "don：1×1 預熱項只有 FxWhite 一筆（不多放 fx \"\" 的）")
			if px.size() == 1:
				assert_eq(px[0].get("fx", ""), FxWhite.FX)
			continue
		assert_eq(w.size(), 1, "setup 後清單層有一筆 CharaTint 預熱項")
		if w.size() == 1:
			assert_eq(w[0]["dst"], Rect2(0, 0, 1, 1), "1×1")
			assert_eq(float(w[0]["mod"].a), 0.0, "alpha 0：看不見")
			assert_false(w[0].has("src"), "不給 src")
			assert_true(ss._skin.texture(w[0]["tex"]) != null, "貼圖拿得到（拿不到就不畫、不會編譯）")
		assert_false(ss.current_items().any(func(it: Dictionary) -> bool: return it.get("fx", "") == CharaTint.FX), "預熱項不進 current_items()")
		_frame(ss, SongSelect.WARM_FRAMES - 1)
		assert_eq(_shown(ss._surface).filter(func(it: Dictionary) -> bool: return it.get("fx", "") == CharaTint.FX).size(), 1, "預熱期間一直在")
		_frame(ss)
		assert_eq(_shown(ss._surface).filter(func(it: Dictionary) -> bool: return it.get("fx", "") == CharaTint.FX).size(), 0, "過了 WARM_FRAMES 幀就拿掉")


func test_fxwhite_prewarm_not_in_plain_mode() -> void:
	var ss := _screen(null, FakeSkin.new({}))
	assert_eq(_warm_items(ss._surface).size(), 0, "plain 不用 FxWhite，也不預熱")


## 曲種層點相鄰的箱、停住後還在等展開（畫出來的 e＝0）時，點「全 N 曲」牌那塊空白不進箱（判定用按下那一幀畫出來的 e）
func test_tap_empty_pill_area_while_closed() -> void:
	var ss := _screen()
	_settle(ss)
	_tap_neighbour(ss)
	_until_rest_plus(ss, 0.05)
	assert_eq(float(ss._drawn_p["e"]), 0.0, "前提：停住了、還沒展開（畫出來的 e＝0）")
	var closed := SelectDraw.open_rect(ss.layout, 0.0, 0.0)
	var pill := SelectDraw.pill_rect(closed)
	var p := Vector2(pill.get_center().x, (pill.position.y + closed.position.y) / 2.0)
	_touch(ss, p, true)
	_touch(ss, p, false)
	assert_false(ss.animating(), "沒開始進箱動畫")
	assert_eq(ss.model.layer, SelectModel.Layer.GENRES)



# ---- 右下「曲を追加」鈕與匯入面板 ----

func test_import_button_rect_label_and_clear_of_bars() -> void:
	var ss := _screen()
	_settle(ss)
	assert_eq(ss.control_rect("import"), Rect2(1720, 968, 180, 96))
	assert_eq(ss.control_node("import").text, "曲を追加")
	assert_eq(ss.control_rect("import").end.x, ss.control_rect("settings").end.x, "右緣對齊設定")
	assert_eq(1080.0 - ss.control_rect("import").end.y, ss.control_rect("settings").position.y, "下邊距＝上邊距")
	for k in [1.0, 2.0, 3.0]:
		assert_false(ss.control_rect("import").intersects(SelectDraw.bar_rect(ss.layout, k)), "k=%s" % k)


func test_import_button_emits_with_don() -> void:
	var ss := _screen()
	var n := ss.sfx.log.size()
	_tap(ss, _ctrl(ss, "import"))
	assert_signal_emit_count(ss, "import_pressed", 1)
	assert_eq(_since(ss, n), [DON])


func test_import_button_visibility_like_top_buttons() -> void:
	var ss := _screen()
	assert_true(ss.control_visible("import"))
	_tap(ss, _center(ss)); _tap(ss, _center(ss))   # 進箱、開難度面板
	assert_eq(ss.model.layer, SelectModel.Layer.COURSES)
	assert_false(ss.control_visible("import"))
	var empty := _screen(D.make_lib([]))
	assert_true(empty.control_visible("import"), "空曲庫也有")


func test_import_panel_owns_input_and_forwards() -> void:
	var ss := _screen()
	_settle(ss)
	ss.show_import({"mode": "boxes", "boxes": [{"dir": "a", "title": "A"}, {"dir": "", "title": "未分類"}]})
	assert_true(ss.any_panel_open())
	var box := ss.model.box
	_tap(ss, ss.import_panel.rect_of("box:1").get_center())
	assert_signal_emitted_with_parameters(ss, "import_box_chosen", [""])
	assert_eq(ss.model.box, box, "底下的清單沒動")
	ss.show_import({"mode": "progress", "text": "x", "cancel": true})
	_tap(ss, ss.import_panel.rect_of("cancel").get_center())
	assert_signal_emit_count(ss, "import_cancel", 1)
	ss.show_import({"mode": "result", "text": "x"})
	_tap(ss, ss.import_panel.rect_of("ok").get_center())
	assert_signal_emit_count(ss, "import_ok", 1)
	ss.show_import({})
	assert_false(ss.any_panel_open())


func test_import_panel_is_modal_over_list_and_buttons() -> void:
	var ss := _screen()
	ss.show_import({"mode": "result", "text": "x"})
	var layer := ss.model.layer
	var n := ss.sfx.log.size()
	# 面板範圍外的點（右上四顆鈕、匯入鈕、清單中央）：result 模式面板外不動作，底下什麼都不能發生
	for p in [_ctrl(ss, "search"), _ctrl(ss, "filter"), _ctrl(ss, "sort"), _ctrl(ss, "settings"), _ctrl(ss, "import"), _center(ss)]:
		_tap(ss, p)
	assert_signal_emit_count(ss, "import_pressed", 0)
	assert_signal_emit_count(ss, "import_ok", 0)
	assert_eq(ss.model.layer, layer, "清單沒動")
	assert_false(ss.panel.visible, "篩選面板沒開")
	assert_false(ss.settings_panel.visible, "設定面板沒開")
	assert_eq(_since(ss, n), [], "沒出聲")
	assert_true(ss.import_panel.visible)


func test_import_panel_page_turn_ticks_and_buttons_sounds() -> void:
	var ss := _screen()
	var boxes := []
	for i in 20:
		boxes.append({"dir": "d%d" % i, "title": "B%d" % i})
	ss.show_import({"mode": "boxes", "boxes": boxes})
	var n := ss.sfx.log.size()
	_tap(ss, ss.import_panel.rect_of("page:+").get_center())
	assert_eq(ss.import_panel.page(), 1)
	assert_eq(_since(ss, n), [KA], "換頁＝tick")
	n = ss.sfx.log.size()
	_tap(ss, ss.import_panel.rect_of("page:+").get_center())   # 已是最後一頁：不變、不出聲
	assert_eq(ss.import_panel.page(), 1)
	assert_eq(_since(ss, n), [])
	_tap(ss, ss.import_panel.rect_of("box:18").get_center())
	assert_eq(_since(ss, n), [DON])
	ss.show_import({"mode": "progress", "text": "x", "cancel": true})
	n = ss.sfx.log.size()
	_tap(ss, ss.import_panel.rect_of("cancel").get_center())
	assert_eq(_since(ss, n), [CANCEL])
	ss.show_import({"mode": "result", "text": "x"})
	n = ss.sfx.log.size()
	_tap(ss, ss.import_panel.rect_of("ok").get_center())
	assert_eq(_since(ss, n), [DON])


func test_back_with_import_panel_never_returns_false() -> void:
	var ss := _screen()   # 曲種層：沒有面板時 back() 會回 false（＝關 App）
	for v in [{"mode": "boxes", "boxes": [{"dir": "", "title": "未分類"}]}, {"mode": "progress", "text": "x", "cancel": true},
			{"mode": "progress", "text": "取り込み中… 3 / 9", "cancel": false}, {"mode": "result", "text": "x"}]:
		ss.show_import(v)
		assert_true(ss.back(), str(v))
		assert_true(ss.back(), "連按第二下：" + str(v))
	assert_signal_emit_count(ss, "import_cancel", 4)   # boxes ×2、有取消鈕的進度 ×2
	assert_signal_emit_count(ss, "import_ok", 2)
