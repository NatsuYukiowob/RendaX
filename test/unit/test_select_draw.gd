extends GutTest

# SelectDraw（選曲畫面的清單與點擊判定，全 static）。不讀 data/layout.json：
# 版面自己建，數字照起始值；位置一律透過 SelectDraw 的幾何函式取，期望值只在 test_bar_positions 手算。

var _settings_path := ""
var settings: Settings
var font: Font


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_select_draw_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path
	settings = Settings.load_default()
	font = ThemeDB.fallback_font


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


static func layout() -> Layout:
	var l := Layout.new()
	l.values = {
		"base": [1920, 1080], "select_bar_x": 493, "select_center_dx": 50, "select_bar_dx": 40, "select_center_y": 541.5, "select_center_gap": 255,
		"select_open": [493, 381, 938, 321], "select_box": [288, 292, 1344, 486],
		"select_panel": [339, 48, 1242, 779], "select_card0": [647, 406, 196, 354], "select_card_dx": 215,
		"select_back": [382, 405, 116, 114], "select_title": [960, 194], "select_subtitle": [960, 254], "select_best": [16, 572],
	}
	# 動畫時間鍵併真檔（不在測試放第二份數字）
	var real := Layout.load_default()
	for k: String in real.values:
		if k.begins_with("select_anim_"):
			l.values[k] = real.values[k]
	return l


static func song(path: String, box: int, courses: Dictionary, title := "", audio := true) -> Dictionary:
	var cs := {}
	for c: String in courses:
		cs[c] = {"level": courses[c], "branch": false}
	return {"path": path, "hash": "h_" + path, "title": title if title != "" else path, "subtitle": "--sub " + path,
		"search": path, "wave": "x.ogg", "has_audio": audio, "demostart": 0.0, "courses": cs, "box": box}


## boxes：每個箱的歌（song() 的結果）。曲種色依序 6, 1, 2…
static func make_lib(boxes: Array) -> SongLibrary:
	var l := SongLibrary.new()
	for bi in boxes.size():
		var ids: Array[int] = []
		for s: Dictionary in boxes[bi]:
			var d := s.duplicate(true)
			d["box"] = bi
			ids.append(l.songs.size())
			l._index[d["path"]] = l.songs.size()
			l.songs.append(d)
		l.boxes.append({"dir": "d%d" % bi, "title": "箱%d" % bi, "genre": "", "bar": [6, 1, 2, 3, 4, 5][bi % 6],
			"explain": PackedStringArray(["説明 %d" % bi]), "songs": ids})
	return l


func _model(lib: SongLibrary, records := {}) -> SelectModel:
	var m := SelectModel.new()
	m.setup(lib, records, settings)
	return m


func _songs(n: int, prefix: String) -> Array:
	var out := []
	for i in n:
		out.append(song("%s/%03d.tja" % [prefix, i], 0, {"oni": 5}, "Song %03d" % i))
	return out


## 文字項目實際畫出來的左右緣（含 scale_x 與描邊；描邊從字的邊往外算整個 outline 寬，保守）
func _text_extent(it: Dictionary) -> Vector2:
	var w := (it["font"] as Font).get_string_size(it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, it["size"]).x
	var s := float(it.get("scale_x", 1.0))
	var pivot: Vector2 = it.get("pivot", it["pos"])
	var left: float = pivot.x + (it["pos"].x - pivot.x) * s
	var o := float(it.get("outline", 0))
	return Vector2(left - o, left + w * s + o)


func _texts(items: Array[Dictionary]) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return it.has("text")).map(func(it: Dictionary) -> String: return it["text"])


func test_bar_positions() -> void:
	var l := layout()
	# 四個整數槽位（槽位不吃 e）
	assert_eq(SelectDraw.bar_pos(l, -2.0), Vector2(403, 85))
	assert_eq(SelectDraw.bar_pos(l, -1.0), Vector2(443, 220))
	assert_eq(SelectDraw.bar_pos(l, 1.0), Vector2(543, 730))
	assert_eq(SelectDraw.bar_pos(l, 2.0), Vector2(583, 865))
	# k＝0.5 內插：x 493＋25、中心 y 541.5＋127.5
	assert_eq(SelectDraw.bar_pos(l, 0.5), Vector2(518, 541.5 + 127.5 - 66.5))
	# k＝1 兩側連續
	assert_almost_eq(SelectDraw.bar_pos(l, 0.999).x, SelectDraw.bar_pos(l, 1.001).x, 0.5)
	assert_almost_eq(SelectDraw.bar_pos(l, 0.999).y, SelectDraw.bar_pos(l, 1.001).y, 0.5)
	assert_almost_eq(SelectDraw.bar_pos(l, 2.0).y - SelectDraw.bar_pos(l, 1.0).y, ListScroll.PITCH, 0.01)
	assert_almost_eq(SelectDraw.bar_pos(l, -2.0).y - SelectDraw.bar_pos(l, -3.0).y, ListScroll.PITCH, 0.01)
	assert_eq(ListScroll.PITCH, 135.0)
	# 中間條身體：只有高度跟 e，中心 y 不變
	assert_eq(SelectDraw.open_rect(l, 0.0, 1.0), Rect2(493, 381, 938, 321))
	assert_eq(SelectDraw.open_rect(l, 0.0, 0.0), SelectDraw.bar_rect(l, 0.0))
	var half := SelectDraw.open_rect(l, 0.0, 0.5)
	assert_almost_eq(half.size.y, (133.0 + 321.0) / 2.0, 0.01)
	assert_almost_eq(half.get_center().y, 541.5, 0.01)
	assert_eq(half.position.x, 493.0, "x 與寬同 bar_rect，不動畫")
	assert_eq(half.size.x, 938.0)


func test_fit_scale_never_exceeds_width() -> void:
	var long := "Wide title ".repeat(20)  # 220 個字
	var s := SelectDraw.fit_scale(font, long, 44, 700.0)
	assert_lt(s, 1.0)
	assert_gt(s, 0.0)
	var w := font.get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	assert_lte(w * s, 700.0 + 0.01)
	assert_eq(SelectDraw.fit_scale(font, "ab", 44, 700.0), 1.0)
	# 同一串第二次（快取）結果一樣
	assert_eq(SelectDraw.fit_scale(font, long, 44, 700.0), s)


func test_hit_center_and_neighbours() -> void:
	var lib := make_lib([_songs(3, "a"), _songs(3, "b"), _songs(3, "c"), _songs(3, "d"), _songs(3, "e")])
	var m := _model(lib)
	var l := layout()
	m.box = 2
	var center := SelectDraw.open_rect(l, 0.0, 1.0)
	assert_eq(SelectDraw.hit(m, 2.0, l, center.get_center()), {"kind": "center", "index": 2, "course": ""})
	# 展開的箱的上緣附近（沒展開的條高度以外）也算中間；箱上面的「全 N 曲」牌也算（它疊在上一條的下緣上）
	assert_eq(SelectDraw.hit(m, 2.0, l, Vector2(center.get_center().x, center.position.y + 5))["kind"], "center")
	assert_eq(SelectDraw.hit(m, 2.0, l, Vector2(center.get_center().x, center.position.y - 40))["kind"], "center")
	assert_eq(SelectDraw.hit(m, 2.0, l, SelectDraw.bar_rect(l, -1.0).get_center()), {"kind": "bar", "index": 1, "course": ""})
	assert_eq(SelectDraw.hit(m, 2.0, l, SelectDraw.bar_rect(l, 1.0).get_center()), {"kind": "bar", "index": 3, "course": ""})
	assert_eq(SelectDraw.hit(m, 2.0, l, SelectDraw.bar_rect(l, 2.0).get_center()), {"kind": "bar", "index": 4, "course": ""})
	# 中間的箱與下一條之間的縫、畫面左邊空白、條的右端外面
	var gap := Vector2(center.get_center().x, (center.end.y + SelectDraw.bar_rect(l, 1.0).position.y) / 2.0)
	assert_eq(SelectDraw.hit(m, 2.0, l, gap)["kind"], "")
	assert_eq(SelectDraw.hit(m, 2.0, l, Vector2(100, 540))["kind"], "")
	assert_eq(SelectDraw.hit(m, 2.0, l, Vector2(SelectDraw.bar_rect(l, 1.0).end.x + 5, SelectDraw.bar_rect(l, 1.0).get_center().y))["kind"], "")
	# 清單外（第一條之上沒有條）
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.bar_rect(l, -1.0).get_center())["kind"], "")
	# 曲名層：第 0 條是「とじる」：在中間＝close、不在中間＝bar；歌在中間＝center
	assert_true(m.open_box(0))
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.bar_rect(l, 0.0).get_center()), {"kind": "close", "index": 0, "course": ""})
	assert_eq(SelectDraw.hit(m, 1.0, l, SelectDraw.bar_rect(l, -1.0).get_center()), {"kind": "bar", "index": 0, "course": ""})
	assert_eq(SelectDraw.hit(m, 1.0, l, center.get_center()), {"kind": "center", "index": 1, "course": ""})
	assert_eq(SelectDraw.hit(m, 1.0, l, SelectDraw.bar_rect(l, 1.0).get_center()), {"kind": "bar", "index": 2, "course": ""})


func test_hit_uses_the_expansion_the_press_saw() -> void:
	var lib := make_lib([_songs(3, "a")])
	var m := _model(lib)
	var l := layout()
	assert_true(m.open_box(0))
	var body := SelectDraw.open_rect(l, 0.0, 1.0)
	var p := Vector2(body.get_center().x, body.position.y + 10)   # 展開時在身體裡、收成條時在條的上緣之外
	assert_eq(SelectDraw.hit(m, 1.0, l, p)["kind"], "center", "預設＝靜止（e＝1）")
	assert_eq(SelectDraw.hit(m, 1.0, l, p, 0.0)["kind"], "", "按下時畫的是條（e＝0）：身體上緣以外不算")
	assert_eq(SelectDraw.hit(m, 1.0, l, SelectDraw.bar_rect(l, 0.0).get_center(), 0.0)["kind"], "center")


func test_text_colours() -> void:
	assert_eq(SelectDraw.CREAM, Color8(254, 252, 242))
	assert_eq(SelectDraw.ink_of(6), Color8(127, 30, 5), "ナムコ（bar 6）的描邊色是紅棕")
	assert_eq(SelectDraw.ink_of(1), SelectDraw.BAR_COLORS[1].darkened(0.65))
	var lib := make_lib([_songs(3, "a"), [song("b/0.tja", 0, {"oni": 5}, "NoAudio", false)]])
	var m := _model(lib)
	var l := layout()
	# 曲種層：中間箱（bar 6）、鄰箱（bar 1）的名字與說明＝奶油白填色＋ink_of 描邊
	var g := SelectDraw.genre_items(m, lib, 0.0, l, font, false)
	var by_text := func(items: Array[Dictionary], t: String) -> Dictionary:
		return items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == t)[0]
	var center: Dictionary = by_text.call(g, "箱0")
	assert_eq(center["color"], SelectDraw.CREAM)
	assert_eq(center["outline_color"], SelectDraw.ink_of(6))
	var near: Dictionary = by_text.call(g, "箱1")
	assert_eq(near["color"], SelectDraw.CREAM)
	assert_eq(near["outline_color"], SelectDraw.ink_of(1))
	var expl: Dictionary = by_text.call(g, "説明 0")
	assert_eq(expl["color"], SelectDraw.CREAM)
	assert_eq(expl["outline_color"], SelectDraw.ink_of(6))
	assert_eq(expl["outline"], 18)
	# 曲名層：條名、展開條曲名、副標
	assert_true(m.open_box(0))
	var s := SelectDraw.song_items(m, lib, 2.0, l, font, false)
	var bar_t: Dictionary = by_text.call(s, "Song 000")
	assert_eq(bar_t["color"], SelectDraw.CREAM)
	assert_eq(bar_t["outline_color"], SelectDraw.ink_of(6))
	var open_t: Dictionary = by_text.call(s, "Song 001")
	assert_eq(open_t["color"], SelectDraw.CREAM)
	assert_eq(open_t["outline_color"], SelectDraw.ink_of(6))
	var sub := s.filter(func(it: Dictionary) -> bool: return it.has("text") and it["size"] == SelectDraw.OPEN_SUB_SIZE)
	assert_eq(sub.size(), 1)
	assert_eq(sub[0]["color"], SelectDraw.CREAM)
	assert_eq(sub[0]["outline_color"], SelectDraw.ink_of(6))
	assert_eq(sub[0]["outline"], 18)
	assert_eq(by_text.call(s, "とじる")["color"], SelectDraw.INK, "とじる條不變")
	# 沒音檔：兩個顏色都壓暗
	m.close_box()
	assert_true(m.open_box(1))
	var d := SelectDraw.song_items(m, lib, 1.0, l, font, false)
	var dim_t: Dictionary = by_text.call(d, "NoAudio")
	assert_eq(dim_t["color"], SelectDraw._dim(SelectDraw.CREAM, true))
	assert_eq(dim_t["outline_color"], SelectDraw._dim(SelectDraw.ink_of(1), true))


## 條上字的字級、基線、描邊（填色 CREAM 與描邊色不改）
func test_bar_text_sizes_and_outlines() -> void:
	var lib := make_lib([_songs(3, "a"), _songs(2, "b"), _songs(2, "c")])
	var m := _model(lib)
	var l := layout()
	var by_text := func(items: Array[Dictionary], t: String) -> Dictionary:
		return items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == t)[0]
	# 曲種層：閉合箱、中間箱名（e＝1）、說明字
	var g := SelectDraw.genre_items(m, lib, 1.0, l, font, false)
	var near: Dictionary = by_text.call(g, "箱0")
	var r0 := SelectDraw.bar_rect(l, -1.0)
	assert_eq([near["size"], near["outline"]], [54, 28], "閉合箱")
	assert_almost_eq(float(near["pos"].y), r0.position.y + 86.0, 1e-3, "閉合箱的基線")
	var center: Dictionary = by_text.call(g, "箱1")
	assert_eq([center["size"], center["outline"]], [52, 28], "中間箱名")
	assert_eq(by_text.call(g, "説明 1")["outline"], 18, "說明字")
	# 中間箱 e＝0：跟閉合箱一樣
	var g0 := SelectDraw.genre_items(m, lib, 1.0, l, font, false, {"e": 0.0})
	var c0: Dictionary = by_text.call(g0, "箱1")
	assert_eq([c0["size"], c0["outline"]], [54, 28])
	assert_almost_eq(float(c0["pos"].y), SelectDraw.bar_rect(l, 0.0).position.y + 86.0, 1e-3)
	# 曲名層：閉合條、展開條曲名（e＝1；e＝0 跟閉合條一樣）、副標、とじる不變
	assert_true(m.open_box(0))
	var s := SelectDraw.song_items(m, lib, 2.0, l, font, false)
	var bar_t: Dictionary = by_text.call(s, "Song 000")
	assert_eq([bar_t["size"], bar_t["outline"]], [40, 20], "閉合條")
	assert_almost_eq(float(bar_t["pos"].y), SelectDraw.bar_rect(l, -1.0).position.y + 81.0, 1e-3)
	var open_t: Dictionary = by_text.call(s, "Song 001")
	assert_eq([open_t["size"], open_t["outline"]], [41, 20], "展開條曲名")
	assert_almost_eq(float(open_t["pos"].y), SelectDraw.open_rect(l, 0.0, 1.0).position.y + 102.0, 1e-3, "展開條曲名的基線")
	var s0 := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 0.0})
	var o0: Dictionary = by_text.call(s0, "Song 001")
	assert_eq([o0["size"], o0["outline"]], [40, 20])
	assert_almost_eq(float(o0["pos"].y), SelectDraw.bar_rect(l, 0.0).position.y + 81.0, 1e-3)
	var sub := s.filter(func(it: Dictionary) -> bool: return it.has("text") and it["size"] == SelectDraw.OPEN_SUB_SIZE)
	assert_eq(sub[0]["outline"], 18, "副標")
	assert_eq(by_text.call(SelectDraw.song_items(m, lib, 1.0, l, font, false), "とじる")["outline"], 10, "とじる不變")


const _D := "Image/02.SongSelect/"


func _tex_items(items: Array[Dictionary], file: String) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + file)


func _index_of(items: Array[Dictionary], pred: Callable) -> int:
	for i in items.size():
		if pred.call(items[i]):
			return i
	return -1


## 難度面板用：一首歌 easy 3、oni 10，oni 有紀錄（王冠 fc、段位 5）
func _course_setup(plain := false) -> Dictionary:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 3, "oni": 10}, "Title")]])
	var recs := {SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	assert_true(m.open_song(0))
	assert_eq(m.course, "oni", "前提：游標在おに（第四格）")
	return {"lib": lib, "m": m, "items": SelectDraw.course_items(m, lib, layout(), font, plain)}


func test_course_panel_static_geometry() -> void:
	var setup := _course_setup()
	var items: Array[Dictionary] = setup["items"]
	var card := _tex_items(items, "Difficulty_Select/Difficulty_Panel.png").filter(func(it: Dictionary) -> bool: return it["src"].position.x == 910.0)
	assert_eq(card.size(), 1)
	assert_eq(card[0]["dst"], Rect2(1292, 406, 196, 354), "おに卡 1:1")
	assert_eq(card[0]["src"], Rect2(910, 1, 196, 354))
	var ci := items.find(card[0])
	# 選中卡黃底：Cursor_Effect 第 0 格的不透明部分，畫在卡之前；拿掉 8px 方框
	var glow := _tex_items(items, "Difficulty_Select/Cursor_Effect.png")
	assert_eq(glow.size(), 1)
	assert_eq(glow[0]["src"], Rect2(12, 6, 216, 388))
	assert_eq(glow[0]["dst"], Rect2(1282, 396, 216, 374))
	assert_lt(items.find(glow[0]), ci, "黃底在那張卡之前")
	assert_eq(items.filter(func(it: Dictionary) -> bool: return it.has("rect") and it["color"] == Color("ffe600")).size(), 0, "沒有 8px 黃方框")
	# 1P 游標
	var pin := _tex_items(items, "Difficulty_Select/Player_Cursor.png")
	assert_eq(pin.size(), 1)
	assert_eq(pin[0]["dst"], Rect2(1322, 313, 136, 130))
	assert_eq(pin[0]["src"], Rect2(0, 0, 136, 130))
	# ↩
	var back := _tex_items(items, "Difficulty_Select/Difficulty_Panel.png").filter(func(it: Dictionary) -> bool: return it["src"].position.x == 0.0)
	assert_eq(back.size(), 1)
	assert_eq(back[0]["dst"], Rect2(382, 405, 116, 114))
	assert_eq(back[0]["src"], Rect2(0, 0, 116, 114))
	# 面板大框
	var frame := _tex_items(items, "Difficulty_Select/Background/6.png")
	assert_eq(frame[0]["dst"].position.y, 48.0)
	# plain：黃底是同一塊的色塊、在卡之前
	var plain_items: Array[Dictionary] = _course_setup(true)["items"]
	var pi := _index_of(plain_items, func(it: Dictionary) -> bool: return it.get("rect", Rect2()) == Rect2(1282, 396, 216, 374))
	assert_gte(pi, 0, "plain 的黃底")
	assert_eq(plain_items[pi]["color"], Color("ffe600"))
	assert_lt(pi, _index_of(plain_items, func(it: Dictionary) -> bool: return it.get("rect", Rect2()) == Rect2(1292, 406, 196, 354)))


func test_card_crown_rank_stars_and_level() -> void:
	var items: Array[Dictionary] = _course_setup()["items"]
	var crown := _tex_items(items, "Difficulty_Select/Crown.png").filter(func(it: Dictionary) -> bool: return it["dst"].position.x > 1292)
	assert_eq(crown.size(), 1)
	assert_eq(crown[0]["dst"], Rect2(1307, 426, 50, 40))
	assert_eq(crown[0]["src"].position.x, 100.0, "fc＝第 2 格")
	var rank := _tex_items(items, "Difficulty_Select/ScoreRank.png")
	assert_eq(rank.size(), 1)
	assert_eq(rank[0]["dst"], Rect2(1344, 426, 50, 40))
	var stars := _tex_items(items, "Difficulty_Select/Difficulty_Level_Star.png").filter(func(it: Dictionary) -> bool: return it["dst"].position.x > 1292)
	assert_eq(stars.size(), 10, "level 10 → 10 顆")
	assert_eq(stars[0]["dst"].get_center(), Vector2(1322.5, 698))
	assert_eq(stars[9]["dst"].get_center(), Vector2(1457.5, 698))
	assert_eq(stars[0]["dst"].size, Vector2(16, 16))
	# ★ 數字：Difficulty_Level_Number.png 的「1」「0」，整串字形置中 x＝卡.x＋113＝1405、字形上緣 y＝卡.y＋252
	var digs := _tex_items(items, "Difficulty_Select/Difficulty_Level_Number.png").filter(func(it: Dictionary) -> bool: return it["dst"].position.x > 1292)
	assert_eq(digs.size(), 2)
	assert_eq(digs[0]["src"], Rect2(23, 0, 23, 28), "「1」")
	assert_eq(digs[1]["src"], Rect2(0, 0, 23, 28), "「0」")
	assert_eq(digs[0]["dst"].size, Vector2(23, 28))
	assert_eq(digs[0]["dst"].position.y, 406.0 + 252.0 - 1.0, "字形上緣＝cell 的第 1 列")
	# 字形範圍：「1」x 3–16、「0」x 2–21；相鄰字形間 1px
	var left: float = digs[0]["dst"].position.x + 3.0
	var right: float = digs[1]["dst"].position.x + 21.0 + 1.0
	assert_almost_eq((left + right) / 2.0, 1405.0, 1.0)
	assert_almost_eq(digs[1]["dst"].position.x + 2.0 - (digs[0]["dst"].position.x + 16.0 + 1.0), 1.0, 0.001)
	# 沒有字型畫的 ★ 數字
	assert_eq(items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == "10").size(), 0)


func test_open_bar_frame_glow_and_side_icons() -> void:
	var lib := make_lib([_songs(3, "a")])
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	assert_true(m.open_box(0))
	var items := SelectDraw.song_items(m, lib, 2.0, l, font, false)   # 第 2 條＝a/1 在中間
	var body := SelectDraw.open_rect(l, 0.0, 1.0)
	# 光暈：清單最前面一段（背景在背景層、不在清單裡）、帶 "glow"，Selected 第 1 格整格的九宮格；項目本身不透明（脈動＝光暈層的透明度）、在所有條之前
	assert_false(items.any(func(it: Dictionary) -> bool: return it.get("tile", false)), "背景不在清單裡")
	var glow := items.filter(func(it: Dictionary) -> bool: return it.get("glow", false))
	assert_eq(glow.size(), 9, "光暈＝第 1 格的九宮格")
	assert_eq(items.slice(0, 9), glow, "光暈是清單最前面一段")
	for it in glow:
		assert_eq(it["tex"], _D + "Bar/Selected.png")
		assert_true(Rect2(0, 210, 1008, 210).encloses(it["src"]), "src 在第 1 格內")
		assert_eq(it["mod"], Color(1, 1, 1, 1))
	var first_bar := _index_of(items, func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(_D + "Bar/") and it["tex"] != _D + "Bar/Selected.png")
	assert_gt(first_bar, 8)
	# 黃框：第 0 格、九宮格各項 dst 的聯集＝(474,363,972,354)；在光暈之後、身體之前
	var frame := _tex_items(items, "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0)
	assert_eq(frame.size(), 9, "四角、四邊、中央")
	var u: Rect2 = frame[0]["dst"]
	for it in frame:
		u = u.merge(it["dst"])
		assert_true(Rect2(18, 22, 972, 166).encloses(it["src"]), "src 在第 0 格不透明範圍內")
	assert_eq(u, Rect2(474, 363, 972, 354))
	for it in frame:
		if it["dst"].size == Vector2(44, 44):
			assert_eq(it["src"].size, Vector2(44, 44), "圓角 1:1 不拉變形")
	var body_first := _index_of(items, func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/6.png" and it["dst"].position.x == 493.0)
	assert_lt(items.find(frame[-1]), body_first, "黃框在身體之前")
	assert_gt(items.find(frame[0]), 0)
	for it in frame:
		assert_false(it.has("fx"), "靜止（frame_white 0）不帶閃白")
	# 光暈的外緣在黃框外面（四邊都更外面：柔邊露在框外），黃色核心和黃框同一個範圍
	var gu: Rect2 = glow[0]["dst"]
	for it in glow:
		gu = gu.merge(it["dst"])
	assert_lt(gu.position.x, u.position.x, "左")
	assert_lt(gu.position.y, u.position.y, "上")
	assert_gt(gu.end.x, u.end.x, "右")
	assert_gt(gu.end.y, u.end.y, "下")
	assert_eq(gu, u.grow_individual(18, 22, 18, 22), "第 1 格的柔邊（左右 18、上下 22）1:1 長在黃框外")
	for it in glow:
		if it["src"].size.x == 62.0 and it["src"].size.y == 66.0:
			assert_eq(it["dst"].size, Vector2(62, 66), "光暈四角 1:1")
	# 左側王冠與段位：80×80 1:1
	var cr := _tex_items(items, "ClearType_Symbol.png")
	assert_eq(cr.size(), 1)
	assert_eq(cr[0]["dst"], Rect2(495, 386, 80, 80))
	var rk := _tex_items(items, "ScoreRank_Symbol.png")
	assert_eq(rk.size(), 1)
	assert_eq(rk[0]["dst"], Rect2(495, 458, 80, 80))
	# とじる在中間：不展開、沒有光暈與黃框
	assert_eq(_tex_items(SelectDraw.song_items(m, lib, 0.0, l, font, false), "Bar/Selected.png").size(), 0)
	# 曲種層：光暈同樣是 items[0]（帶 glow）、在所有鄰條之前
	var lib2 := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c")])
	var m2 := _model(lib2)
	var g := SelectDraw.genre_items(m2, lib2, 1.0, l, font, false)
	var gglow := g.filter(func(it: Dictionary) -> bool: return it.get("glow", false))
	assert_eq(g.slice(0, 9), gglow, "曲種層的光暈也是最前面一段九宮格")
	var gframe := _tex_items(g, "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0)
	var ggu: Rect2 = gglow[0]["dst"]
	for it in gglow:
		ggu = ggu.merge(it["dst"])
	var gfu: Rect2 = gframe[0]["dst"]
	for it in gframe:
		gfu = gfu.merge(it["dst"])
	assert_eq(ggu, gfu.grow_individual(18, 22, 18, 22), "曲種層光暈也長在黃框外")
	var first_genre_bar := _index_of(g, func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(_D + "Bar/") and it["tex"] != _D + "Bar/Selected.png")
	assert_gt(first_genre_bar, 8, "光暈在所有鄰條之前")
	assert_eq(_tex_items(g, "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0).size(), 9, "曲種層也有黃框")
	# plain：光暈（色塊）一樣是第一項、帶 glow；色塊本身不透明（兩個模式的脈動都只靠光暈層的 glow_a）
	var gp := SelectDraw.genre_items(m2, lib2, 1.0, l, font, true)
	assert_true(gp[0].has("rect") and gp[0].get("glow", false) and is_equal_approx(gp[0]["color"].g, 0.9), "plain 的光暈色塊在 items[0]")
	var pframe := gp.filter(func(it: Dictionary) -> bool: return it.has("rect") and it["rect"] == SelectDraw.open_rect(l, 0.0, 1.0).grow(SelectDraw.PLAIN_FRAME))
	assert_eq(pframe.size(), 1, "前提：plain 黃框色塊")
	var pg: Rect2 = gp[0]["rect"]
	var pf: Rect2 = pframe[0]["rect"]
	assert_true(pg.position.x < pf.position.x and pg.position.y < pf.position.y and pg.end.x > pf.end.x and pg.end.y > pf.end.y, "plain 光暈比黃框大一圈（四邊都更外面）")
	assert_gt(pf.position.x - pg.position.x, 10.0, "露出的那一圈看得到（>10px）")
	assert_eq(gp[0]["color"].a, 1.0, "plain 光暈項不透明（不再用 e 當 alpha）")
	assert_eq(SelectDraw.genre_items(m2, lib2, 1.0, l, font, true, {"e": 0.5})[0]["color"].a, 1.0, "展開到一半也不吃 e")


func test_song_chips_fixed_four_slots() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 1, "oni": 8}), song("a/1.tja", 0, {"easy": 1, "ura": 9}), song("a/2.tja", 0, {"easy": 1})]])
	var recs := {SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	assert_true(m.open_box(0))
	var items := SelectDraw.song_items(m, lib, 1.0, l, font, false)
	var chips := _tex_items(items, "Difficulty_Panel.png")
	assert_eq(chips.size(), 4, "固定 4 格")
	var xs := [596.0, 778.0, 960.0, 1142.0]
	for j in 4:
		assert_eq(chips[j]["dst"], Rect2(xs[j], 570, 182, 90), "格 %d" % j)
		assert_eq(chips[j]["src"], Rect2(182.0 * j, 0, 182, 90))
	var dim := SelectDraw._dim(Color.WHITE, true)
	assert_eq(chips[0]["mod"], Color.WHITE, "easy 有")
	assert_eq(chips[1]["mod"], dim, "normal 沒有→壓暗")
	assert_eq(chips[2]["mod"], dim, "hard 沒有→壓暗")
	assert_eq(chips[3]["mod"], Color.WHITE, "oni 有")
	assert_eq(_tex_items(items, "Difficulty_Select/Crown.png").size(), 0, "格上不畫王冠")
	assert_eq(_tex_items(items, "Difficulty_Select/ScoreRank.png").size(), 0, "格上不畫段位")
	# 有 ura 沒有 oni：第四格是 ura
	var u := _tex_items(SelectDraw.song_items(m, lib, 2.0, l, font, false), "Difficulty_Panel.png")
	assert_eq(u.size(), 4)
	assert_eq(u[3]["src"].position.x, 182.0 * 4.0)
	assert_eq(u[3]["mod"], Color.WHITE)
	# 兩個都沒有：第四格還是畫、壓暗
	var n := _tex_items(SelectDraw.song_items(m, lib, 3.0, l, font, false), "Difficulty_Panel.png")
	assert_eq(n.size(), 4)
	assert_eq(n[3]["src"].position.x, 182.0 * 3.0)
	assert_eq(n[3]["mod"], dim)


func test_genre_pill_is_drawn_with_polygons() -> void:
	var lib := make_lib([_songs(2, "a"), _songs(2, "b")])
	var m := _model(lib)
	var l := layout()
	var items := SelectDraw.genre_items(m, lib, 0.0, l, font, false)
	assert_eq(_tex_items(items, "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y == 420.0).size(), 0, "不再用第 2 格")
	var polys := items.filter(func(it: Dictionary) -> bool: return it.has("poly"))
	assert_gte(polys.size(), 6, "4 層膠囊＋2 個三角")
	var bb := Rect2(polys[0]["poly"][0], Vector2.ZERO)
	var low := -INF
	for pt: Vector2 in polys[0]["poly"]:
		bb = bb.expand(pt)
	for it in polys:
		for pt: Vector2 in it["poly"]:
			low = maxf(low, pt.y)
	assert_almost_eq(bb.position.x, 569.0, 0.01)
	assert_almost_eq(bb.position.y, 313.0, 0.01)
	assert_almost_eq(bb.size.x, 783.0, 0.01)
	assert_almost_eq(bb.size.y, 78.0, 0.01)
	assert_almost_eq(low, 400.0, 0.01, "下緣小三角的尖")
	assert_eq(polys[0]["color"], Color.WHITE)
	assert_eq(polys[1]["color"], Color.BLACK)
	assert_eq(polys[3]["color"], Color8(244, 244, 244), "內面")
	assert_eq(SelectDraw.pill_rect(SelectDraw.open_rect(l, 0.0, 1.0)), Rect2(569, 313, 783, 78))
	assert_eq(SelectDraw.hit(m, 0.0, l, Vector2(960, 320))["kind"], "center")
	assert_eq(SelectDraw.hit(m, 0.0, l, Vector2(960, 300))["kind"], "", "牌上緣之外")
	# 膠囊：兩端半圓、沒有重複的點
	var cap := SelectDraw.capsule(Rect2(0, 0, 100, 20), 4)
	assert_eq(cap.size(), 10, "每端 segs＋1 點")
	for i in cap.size():
		for j in range(i + 1, cap.size()):
			assert_ne(cap[i], cap[j])


func test_panel_text_colours() -> void:
	var items: Array[Dictionary] = _course_setup()["items"]
	var title := items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == "Title")
	assert_eq(title.size(), 1)
	assert_eq(title[0]["color"], Color.WHITE)
	assert_eq(title[0]["outline_color"], Color.BLACK)
	var sub := items.filter(func(it: Dictionary) -> bool: return it.get("size", 0) == SelectDraw.PANEL_SUB_SIZE)
	assert_eq(sub.size(), 1)
	assert_eq(sub[0]["color"], Color.WHITE)
	assert_eq(sub[0]["outline_color"], Color.BLACK)
	assert_eq(sub[0]["outline"], 8)


func test_hit_cards_only_existing_courses() -> void:
	var lib := make_lib([[song("a/x.tja", 0, {"hard": 6, "oni": 8})], [song("b/y.tja", 0, {"easy": 1, "oni": 8, "ura": 9})]])
	var m := _model(lib)
	var l := layout()
	assert_true(m.open_box(0))
	assert_true(m.open_song(0))
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 0).get_center())["kind"], "")
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 1).get_center())["kind"], "")
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 2).get_center()), {"kind": "card", "index": 2, "course": "hard"})
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 3).get_center()), {"kind": "card", "index": 3, "course": "oni"})
	assert_eq(SelectDraw.hit(m, 0.0, l, l.rect("select_back").get_center())["kind"], "back")
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.flip_rect(l).get_center())["kind"], "", "沒有裏：沒有切換鈕")
	assert_eq(SelectDraw.hit(m, 0.0, l, Vector2(1800, 1000))["kind"], "")
	# 有裏的歌：第四格是目前顯示的那一個、切換鈕有作用
	m.close_song()
	m.close_box()
	assert_true(m.open_box(1))
	assert_true(m.open_song(1))
	var fourth: String = m.cards()[-1]
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 3).get_center())["course"], fourth)
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.card_rect(l, 0).get_center())["course"], "easy")
	assert_eq(SelectDraw.hit(m, 0.0, l, SelectDraw.flip_rect(l).get_center())["kind"], "flip")


func test_song_items_have_no_text_wider_than_its_bar() -> void:
	var long := "とても長い曲名のテスト Long Title ".repeat(8)
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 5}, long), song("a/1.tja", 0, {"oni": 5}, long), song("a/2.tja", 0, {"easy": 1, "oni": 5}, "short")]])
	var m := _model(lib)
	var l := layout()
	assert_true(m.open_box(0))
	for pos in [1.0, 2.0, 1.4]:  # 長曲名在中間（展開）、在上一條、捲到一半（捲動中中間條閉合：e＝0）
		var e := 1.0 if pos == roundf(pos) else 0.0
		var items := SelectDraw.song_items(m, lib, pos, l, font, false, {"e": e})
		var n := 0
		for it: Dictionary in items:
			if not it.has("text") or it["text"] != long:
				continue
			n += 1
			var ext := _text_extent(it)
			var y: float = it["pos"].y - 10.0
			var inside := false
			var c: int = clampi(roundi(pos), 0, 3)
			for i in 4:
				var k: float = float(i) - pos
				var r := SelectDraw.open_rect(l, k, e) if i == c else SelectDraw.bar_rect(l, k)
				if r.has_point(Vector2((ext.x + ext.y) / 2.0, y)):
					inside = ext.x >= r.position.x and ext.y <= r.end.x
			assert_true(inside, "pos %s：曲名 %.1f–%.1f 超出條" % [pos, ext.x, ext.y])
		assert_eq(n, 2, "兩條長曲名都有畫")


func test_no_audio_label_does_not_overlap_long_title() -> void:
	var long := "とても長い曲名のテスト Long Title ".repeat(8)
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 5}, long, false), song("a/1.tja", 0, {"oni": 5}, "short", false)]])
	var m := _model(lib)
	assert_true(m.open_box(0))
	for pos in [1.0, 2.0]:
		var items := SelectDraw.song_items(m, lib, pos, layout(), font, false)
		var labels := items.filter(func(it: Dictionary) -> bool: return it.has("text") and it["text"] == "音源なし")
		var titles := items.filter(func(it: Dictionary) -> bool: return it.has("text") and it["text"] == lib.songs[int(pos) - 1]["title"] and it["size"] == SelectDraw.OPEN_TITLE_SIZE)
		assert_eq(labels.size(), 1, "展開的沒音檔的歌標「音源なし」")
		assert_eq(titles.size(), 1)
		var a := _text_extent(labels[0])
		var b := _text_extent(titles[0])
		assert_true(a.y <= b.x or a.x >= b.y, "pos %s：音源なし %.0f–%.0f 與曲名 %.0f–%.0f 重疊" % [pos, a.x, a.y, b.x, b.y])


func test_plain_mode_uses_no_textures() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 1, "oni": 5, "ura": 7}), song("a/1.tja", 0, {"oni": 5}, "", false)], []])
	var recs := {SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 900000, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	var all: Array[Dictionary] = []
	all.append_array(SelectDraw.genre_items(m, lib, 0.0, l, font, true))
	assert_true(m.open_box(0))
	all.append_array(SelectDraw.song_items(m, lib, 1.0, l, font, true))
	assert_true(m.open_song(0))
	all.append_array(SelectDraw.course_items(m, lib, l, font, true))
	assert_gt(all.size(), 10)
	for it in all:
		assert_false(it.has("tex"), "plain 模式不可有貼圖：%s" % str(it))
	# 對照：皮膚模式有貼圖
	assert_true(SelectDraw.course_items(m, lib, l, font, false).any(func(it: Dictionary) -> bool: return it.has("tex")))


func test_empty_list_shows_message_item() -> void:
	var lib := make_lib([_songs(3, "a")])
	var m := _model(lib)
	m.set_text("zzzz-no-such-song")
	assert_eq(m.layer, SelectModel.Layer.SONGS)
	assert_true(m.song_ids().is_empty())
	var texts := _texts(SelectDraw.song_items(m, lib, 0.0, layout(), font, false))
	assert_has(texts, "条件に合う曲がありません")
	assert_has(texts, "とじる")
	# 有歌的時候沒有這一行
	m.set_text("")
	assert_true(m.open_box(0))
	assert_does_not_have(_texts(SelectDraw.song_items(m, lib, 1.0, layout(), font, false)), "条件に合う曲がありません")


func test_empty_library_genre_items_show_hint() -> void:
	var lib := make_lib([])
	var m := _model(lib)
	assert_has(_texts(SelectDraw.genre_items(m, lib, 0.0, layout(), font, false)), "曲がありません。右下の「曲を追加」から zip を取り込めます")


func test_song_items_window_does_not_grow_with_list() -> void:
	var big := make_lib([_songs(600, "a")])
	var small := make_lib([_songs(20, "a")])
	var mb := _model(big)
	var ms := _model(small)
	assert_true(mb.open_box(0))
	assert_true(ms.open_box(0))
	for pos in [10.0, 10.5, 1.0]:
		var nb := SelectDraw.song_items(mb, big, pos, layout(), font, false).size()
		var ns := SelectDraw.song_items(ms, small, pos, layout(), font, false).size()
		assert_eq(nb, ns, "pos %s" % pos)
		assert_lt(nb, 120, "只畫看得到的條")


func test_genre_layer_titles_counts_and_dimmed_empty_box() -> void:
	var lib := make_lib([_songs(3, "a"), [song("b/0.tja", 0, {"easy": 1})]])
	var m := _model(lib)
	m.set_filter({"course": "oni", "level_min": 1, "level_max": 10, "played": "all", "text": ""})
	var items := SelectDraw.genre_items(m, lib, 0.0, layout(), font, false)
	var texts := _texts(items)
	assert_has(texts, "箱0")
	assert_has(texts, "箱1")
	assert_has(texts, "全 3 曲")
	# 0 首的箱（箱1，在下一條）壓暗：它的條貼圖帶 mod，比白暗
	var dim := items.filter(func(it: Dictionary) -> bool: return it.has("tex") and str(it["tex"]).begins_with("Image/02.SongSelect/Bar/") and it.has("mod") and (it["mod"] as Color).r < 0.8)
	assert_gt(dim.size(), 0)
	# 有搜尋字：検索結果 在最前面
	m.set_text("a/")
	m.back()
	assert_has(_texts(SelectDraw.genre_items(m, lib, 0.0, layout(), font, false)), "検索結果")


func test_big_textures_are_the_three_genre_images() -> void:
	assert_eq(SelectDraw.big_textures(6), PackedStringArray([
		"Image/02.SongSelect/Background/6.png", "Image/02.SongSelect/Box_Pop/6.png",
		"Image/02.SongSelect/Difficulty_Select/Background/6.png"]))


# ---- 選曲咚醬：蓋在咚醬上面的項目標 "front": true（SongSelect 把它們搬到咚醬層之上） ----

func _front(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("front", false))


func _front_lib() -> SongLibrary:
	return make_lib([[song("a/0.tja", 0, {"easy": 1, "oni": 5}), song("a/1.tja", 0, {"oni": 5}), song("a/2.tja", 0, {"oni": 6})]])


func test_best_small_items_are_front_and_nothing_else_on_songs() -> void:
	var lib := _front_lib()
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 900000, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	for plain: bool in [false, true]:
		var m := _model(lib, recs)
		assert_true(m.open_box(0))
		m.song = 1
		var items := SelectDraw.song_items(m, lib, 2.0, layout(), font, plain)   # 第 2 條＝a/1（0＝とじる）
		var best: Array[Dictionary] = []
		SelectDraw._stat_panel(best, m, plain, font)
		var n_stat := best.size()
		SelectDraw._best_small(best, m, 1, layout(), font, plain)
		assert_gt(best.size() - n_stat, 2, "前提：自己ベスト牌有底、難度記號、分數")
		assert_gt(n_stat, 1, "前提：統計牌有底與數字")
		assert_eq(_front(items), best, "plain=%s：front 項＝統計牌＋自己ベスト牌的全部項目" % plain)
		assert_false(items.any(func(it: Dictionary) -> bool: return it.get("tile", false)), "清單裡沒有背景（tile）項")
		var bars := items.filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Bar/"))
		if not plain:
			assert_gt(bars.size(), 0)
		for it in bars:
			assert_false(it.get("front", false), "曲名條不是 front")
		# front 項在清單尾端連成一段（搬到上層不改變它們跟別的項目的相對順序）
		assert_eq(items.slice(items.size() - best.size()), best, "plain=%s：front 項是清單最後一段" % plain)


func test_best_panel_items_are_front_on_courses() -> void:
	var lib := _front_lib()
	for plain: bool in [false, true]:
		var m := _model(lib)
		assert_true(m.open_box(0))
		assert_true(m.open_song(1))
		var items := SelectDraw.course_items(m, lib, layout(), font, plain)
		var best: Array[Dictionary] = []
		SelectDraw._stat_panel(best, m, plain, font)
		SelectDraw._best_panel(best, m, layout(), font, plain)
		assert_gt(best.size(), 3)
		assert_eq(_front(items), best, "plain=%s：front 項＝統計牌＋難度層大牌的全部項目" % plain)
		assert_eq(items.slice(items.size() - best.size()), best, "plain=%s：front 項是清單最後一段" % plain)
		for it in items:
			if str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Difficulty_Select/"):
				assert_false(it.get("front", false), "面板底板、卡不是 front")


func test_box_art_is_front_on_genres() -> void:
	var lib := _front_lib()
	var m := _model(lib)
	var items := SelectDraw.genre_items(m, lib, 0.0, layout(), font, false)
	var box := items.filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Box_Pop/"))
	assert_eq(box.size(), 2, "前提：停住的箱畫了 Box 角色圖（左右兩隻各一項）")
	var front: Array[Dictionary] = []
	front.append_array(box)
	SelectDraw._stat_panel(front, m, false, font)
	assert_eq(_front(items), front, "front 項＝Box 角色圖＋統計牌")
	assert_eq(items.slice(items.size() - front.size()), front, "它們是清單最後一段（Box 角色圖在前、統計牌在後）")


# ---- 成績牌 ----

const _E := "Image/04.EnsoGame/ScoreRankSymbol.png"
const _R := "Image/05.Result/Crown.png"
## Number.png 各數字字形在 24×28 格內的右緣（alpha>0）
const _GLYPH_RIGHT: Array[float] = [23, 20, 24, 22, 24, 23, 23, 23, 23, 23]


func _best_setup(plain := false) -> Dictionary:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 3, "oni": 10, "ura": 10}, "Title")]])
	var recs := {SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 913457, "good": 590, "ok": 102, "bad": 19, "roll": 108,
		"max_combo": 777, "plays": 31, "crown": "clear", "kiwami": 1000000}}
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	assert_true(m.open_song(0))
	m.course = "oni"
	var items := SelectDraw.course_items(m, lib, layout(), font, plain)
	return {"lib": lib, "m": m, "items": items, "front": _front(items)}


func _number_items(items: Array[Dictionary], big: bool) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool:
		return it.get("tex", "") == _D + "BestScorePanel/Number.png" and (it["dst"].size.x == 24.0) == big)


func test_best_panel_geometry_and_number_digits() -> void:
	var s := _best_setup()
	var f: Array[Dictionary] = s["front"]
	var panel := _tex_items(f, "BestScorePanel/Panel.png")
	assert_eq(panel.map(func(it: Dictionary) -> Rect2: return it["dst"]), [Rect2(16, 572, 340, 46), Rect2(16, 618, 340, 97), Rect2(16, 715, 340, 47)])
	assert_eq(panel.map(func(it: Dictionary) -> Rect2: return it["src"]), [Rect2(0, 0, 340, 46), Rect2(0, 46, 340, 12), Rect2(0, 58, 340, 47)])
	var sym := _tex_items(f, "BestScorePanel/CourseSymbol.png")
	assert_eq(sym.size(), 1)
	assert_eq(sym[0]["dst"], Rect2(54, 610, 54, 40))
	assert_eq(sym[0]["src"].position.y, 40.0 * 3)
	# 分數：6 個 1:1 的格，字距 20，最後一位左緣 r.x+252
	var score := _number_items(f, true)
	assert_eq(score.size(), 6)
	var want_x := [168.0, 188.0, 208.0, 228.0, 248.0, 268.0]
	var want_d := [9, 1, 3, 4, 5, 7]
	for i in 6:
		assert_eq(score[i]["dst"], Rect2(want_x[i], 619, 24, 28), "分數第 %d 位" % i)
		assert_eq(score[i]["src"], Rect2(24 * want_d[i], 0, 24, 28))
	assert_eq(_tex_items(f, "BestScorePanel/Overlay.png")[0]["dst"], Rect2(46, 650, 130, 84))
	# 表格：縮 0.66，四列；每列字形右緣 169.75、第 i 列字形上緣 651.5+21i
	var tab := _number_items(f, false)
	var vals := [590, 102, 19, 108]
	var k := 0
	for i in 4:
		var txt := str(vals[i])
		var last: Dictionary = tab[k + txt.length() - 1]
		var d := int(txt[-1])
		assert_eq(last["src"], Rect2(24 * d, 0, 24, 28))
		assert_almost_eq(last["dst"].size.x, 15.84, 0.01)
		assert_almost_eq(last["dst"].size.y, 18.48, 0.01)
		assert_almost_eq(last["dst"].position.x + _GLYPH_RIGHT[d] * 0.66, 169.75, 0.01, "第 %d 列字形右緣" % i)
		assert_almost_eq(last["dst"].position.y, 651.5 + 21.0 * i, 0.01, "第 %d 列字形上緣" % i)
		for j in txt.length():
			assert_eq(tab[k + j]["src"].position.x, 24.0 * int(txt[j]), "第 %d 列第 %d 位" % [i, j])
			assert_almost_eq(tab[k + j]["dst"].position.x, last["dst"].position.x - 13.0 * (txt.length() - 1 - j), 0.01, "字距 13")
		k += txt.length()
	assert_eq(tab.size(), k, "表格數字只有 590／102／19／108")
	# 沒有 max_combo／plays 的列與字
	for it in f:
		assert_false(str(it.get("text", "")).contains("最大") or str(it.get("text", "")).contains("プレイ"), "沒有 最大コンボ／プレイ回数")
	# 段位徽章（段位 5）與王冠（clear＝第 0 欄）
	var badge := f.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _E)
	assert_eq(badge.size(), 1)
	assert_eq(badge[0]["dst"], Rect2(181, 656, 76, 76))
	assert_eq(badge[0]["src"], Rect2(800, 0, 200, 200))
	var crown := f.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _R)
	assert_eq(crown.size(), 1)
	assert_eq(crown[0]["dst"], Rect2(255, 660, 71, 67))
	assert_eq(crown[0]["src"], Rect2(0, 0, 170, 160))


func test_best_panel_without_record_draws_zeros_and_no_badges() -> void:
	var s := _best_setup()
	var m: SelectModel = s["m"]
	m.course = "ura"
	# 裏沒有紀錄。游標在裏時大牌照おに／裏交替（2026-12-07），所以給裏那一相
	var f := _front(SelectDraw.course_items(m, s["lib"], layout(), font, false, {"alt_ura": true}))
	var sym := _tex_items(f, "BestScorePanel/CourseSymbol.png")
	assert_eq(sym[0]["src"].position.y, 40.0 * 4)
	var score := _number_items(f, true)
	assert_eq(score.size(), 1)
	assert_eq(score[0]["dst"], Rect2(268, 619, 24, 28))
	assert_eq(score[0]["src"].position.x, 0.0)
	var tab := _number_items(f, false)
	assert_eq(tab.size(), 4, "四列各一個 0")
	for i in 4:
		assert_eq(tab[i]["src"].position.x, 0.0)
		assert_almost_eq(tab[i]["dst"].position.y, 651.5 + 21.0 * i, 0.01)
	assert_eq(f.filter(func(it: Dictionary) -> bool: return it.get("tex", "") in [_E, _R]).size(), 0, "沒有徽章、王冠")


func test_best_panel_plain_has_no_textures_and_shows_zero() -> void:
	var s := _best_setup(true)
	for it in s["front"]:
		assert_false(it.has("tex"), "plain 不畫貼圖")
	var texts: Array = (s["front"] as Array).filter(func(it: Dictionary) -> bool: return it.has("text")).map(func(it: Dictionary) -> String: return it["text"])
	for want in ["913457", "590", "102", "19", "108"]:
		assert_true(texts.has(want), want)


func test_best_small_panel_geometry() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 5}), song("a/1.tja", 0, {"oni": 5}, "S1")]])
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	for have: bool in [true, false]:
		var f := _front(SelectDraw.song_items(m, lib, 2.0 if have else 1.0, layout(), font, false))
		var p := _tex_items(f, "BestScorePanel/Panel.png")
		assert_eq(p.size(), 1)
		assert_eq(p[0]["dst"], Rect2(16, 572, 340, 105))
		var sym := _tex_items(f, "BestScorePanel/CourseSymbol.png")
		assert_eq(sym[0]["dst"], Rect2(54, 610, 54, 40))
		assert_eq(sym[0]["src"].position.y, 40.0 * 3)
		var score := _number_items(f, true)
		assert_eq(score.size(), 6 if have else 1)
		assert_eq(score[-1]["dst"].position, Vector2(268, 619))
		assert_eq(_tex_items(f, "BestScorePanel/Overlay.png").size(), 0, "小牌沒有表格")
		assert_eq(_number_items(f, false).size(), 0)


func test_shown_course_rule() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 1, "hard": 3, "oni": 8, "ura": 9}), song("a/1.tja", 0, {"oni": 8}), song("a/2.tja", 0, {"ura": 9})]])
	var m := _model(lib)
	assert_true(m.open_box(0))
	assert_eq(SelectDraw.shown_course(m, 0), "oni")
	assert_eq(SelectDraw.shown_course(m, 0, true), "ura")
	assert_eq(SelectDraw.shown_course(m, 1), "oni")
	assert_eq(SelectDraw.shown_course(m, 1, true), "oni")
	assert_eq(SelectDraw.shown_course(m, 2), "ura")
	assert_eq(SelectDraw.shown_course(m, 2, true), "ura")
	var f := SongFilter.default_filter()
	f["course"] = "hard"
	assert_true(m.set_filter(f))
	assert_eq(SelectDraw.shown_course(m, 0), "hard")
	assert_eq(SelectDraw.shown_course(m, 0, true), "hard")


func test_alternating_song_uses_shown_course_on_small_panel_side_icons_and_fourth_chip() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 8, "ura": 9})]])
	var recs := {SongLibrary.chart_key(lib.songs[0], "ura"): {"score": 500000, "crown": "fc", "kiwami": 1000000, "plays": 1}}
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	var items := SelectDraw.song_items(m, lib, 1.0, layout(), font, false)
	var f := _front(items)
	assert_eq(_tex_items(f, "BestScorePanel/CourseSymbol.png")[0]["src"].position.y, 40.0 * 3, "小牌圖示＝おに列")
	var score := _number_items(f, true)
	assert_eq(score.size(), 1, "おに沒紀錄→分數 0")
	# 左側王冠與段位不跟交替：おに那一相也是有成績的裏
	assert_eq(_tex_items(items, "ClearType_Symbol.png").size(), 1, "左側王冠＝裏的紀錄（不跟おに那一相）")
	assert_eq(_tex_items(items, "ClearType_Symbol.png")[0]["src"].position.y, 80.0 * 4)
	var chips := _tex_items(items, "Difficulty_Panel.png")
	assert_eq(chips[3]["src"].position.x, 182.0 * 3)
	# alt_ura＝true：第四格換成裏；左側王冠照舊是裏
	var side: Array[Dictionary] = []
	SelectDraw._open_song(side, m, lib, 0, SelectDraw.open_rect(layout(), 0.0, 1.0), 1.0, font, false, SelectAnim.REST, true)
	assert_eq(_tex_items(side, "ClearType_Symbol.png").size(), 1)
	assert_eq(_tex_items(side, "ClearType_Symbol.png")[0]["src"].position.y, 80.0 * 4)
	assert_eq(_tex_items(side, "Difficulty_Panel.png")[3]["src"].position.x, 182.0 * 4)


# ---- 統計牌與難度大徽章 ----

const _SP := "Image/02.SongSelect/ScorePanel.png"
const _SN := "Image/02.SongSelect/ScorePanel_Number.png"


func _stat_model(lib: SongLibrary) -> SelectModel:
	# 極（段位 7）5 筆、雅金（段位 4）14 筆、王冠 銀 71 筆：鍵不在曲庫裡（只看 records）
	var recs := {}
	for i in 5:
		recs["x%d:oni" % i] = {"score": 1000000, "kiwami": 1000000, "crown": ""}
	for i in 14:
		recs["y%d:ura" % i] = {"score": 800000, "kiwami": 1000000, "crown": "clear"}
	for i in 57:
		recs["z%d:oni" % i] = {"score": 0, "kiwami": 1000000, "crown": "clear"}
	return _model(lib, recs)


## 清單裡 ScorePanel_Number 的項目（依位置順序）
func _stat_digits(items: Array[Dictionary]) -> Array[Dictionary]:
	return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _SN)


func _digit_at(items: Array[Dictionary], x: float, y: float) -> int:
	for it in _stat_digits(items):
		if is_equal_approx(it["dst"].position.x, x) and is_equal_approx(it["dst"].position.y, y):
			return int(it["src"].position.x / 18.0)
	return -1


func _stat_layers(m: SelectModel, lib: SongLibrary, pos := 0.0) -> Array:
	var out := []
	out.append(SelectDraw.genre_items(m, lib, pos, layout(), font, false))
	assert_true(m.open_box(0))
	out.append(SelectDraw.song_items(m, lib, pos + 1.0, layout(), font, false))
	assert_true(m.open_song(1))
	out.append(SelectDraw.course_items(m, lib, layout(), font, false))
	return out


func test_stat_panel_on_all_three_layers() -> void:
	var lib := _front_lib()
	var m := _stat_model(lib)
	var st := m.score_stats()
	assert_eq(st["rank"][6], 5, "前提：極 5")
	assert_eq(st["rank"][3], 14, "前提：雅金 14")
	assert_eq(st["rank"][0], 0, "前提：粋白 0")
	for pos in [0.0, 0.4]:   # 0.4＝捲動中（沒有展開條、沒有 Box 角色圖）
		var layers := _stat_layers(_stat_model(lib), lib, pos)
		for li in layers.size():
			var items: Array[Dictionary] = layers[li]
			var panel := items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _SP)
			assert_eq(panel.size(), 1, "層 %d pos %s：一張統計牌" % [li, pos])
			assert_eq(panel[0]["src"], Rect2(0, 800, 340, 200))
			assert_eq(panel[0]["dst"], Rect2(15, 309, 340, 200))
			assert_true(panel[0].get("front", false))
			assert_eq(_digit_at(items, SelectDraw.STAT_CELLS[6].x, SelectDraw.STAT_CELLS[6].y), 5, "極 5：一位數＝STAT_CELLS[6]")
			assert_eq(_digit_at(items, SelectDraw.STAT_CELLS[0].x, SelectDraw.STAT_CELLS[0].y), 0, "0 的格畫「0」")
			# 兩位數 14：置中＝第一位在 cell.x−7、第二位在 cell.x+7（93、107；一位數在 100）
			var c3: Vector2 = SelectDraw.STAT_CELLS[3]
			assert_eq(_digit_at(items, c3.x - 7.0, c3.y), 1, "14 的十位")
			assert_eq(_digit_at(items, c3.x + 7.0, c3.y), 4, "14 的個位")
			assert_eq(_stat_digits(items).size(), 12, "段位 0、0、0、14、0、0、5、王冠 71、0、0 → 3+2+2+1+2+2 位")
			for it in _stat_digits(items):
				assert_true(it.get("front", false))
				assert_eq(it["dst"].size, Vector2(18, 22))
			# 統計牌排在自己ベスト牌之前（前景段：統計牌 → 自己ベスト牌）
			var first_front := items.find_custom(func(it: Dictionary) -> bool: return it.get("front", false) and not str(it.get("tex", "")).begins_with(SelectDraw.DIR + "Box_Pop/"))
			assert_eq(items[first_front].get("tex", ""), _SP, "層 %d：front 段從統計牌開始（Box 角色圖若有就在它前面）" % li)


func test_course_badge_under_the_panel() -> void:
	var lib := _front_lib()
	var m := _model(lib)
	assert_true(m.open_box(0))
	assert_true(m.open_song(1))
	m.course = "oni"
	var items := SelectDraw.course_items(m, lib, layout(), font, false)
	var b := items.filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).contains("CourseSymbol/") and str(it.get("tex", "")).contains("Difficulty_Select"))
	assert_eq(b.size(), 1)
	assert_eq(b[0]["tex"], SelectDraw.DIR + "Difficulty_Select/CourseSymbol/3.png")
	assert_eq(b[0]["src"], Rect2(0, 0, 600, 600))
	assert_eq(b[0]["dst"], Rect2(-100, 110, 600, 600))
	assert_eq(b[0]["mod"].a, 0.5)
	assert_false(b[0].get("front", false))
	var bi := items.find(b[0])
	var frame := items.find_custom(func(it: Dictionary) -> bool: return str(it.get("tex", "")).contains("Difficulty_Select/Background/"))
	assert_gt(frame, -1)
	assert_lt(bi, frame, "徽章在面板大框之前")
	assert_eq(bi, 0, "清單第一項（背景在背景層，不在清單裡）")
	m.course = "ura"
	var ura := SelectDraw.course_items(m, lib, layout(), font, false)
	assert_true(ura.any(func(it: Dictionary) -> bool: return it.get("tex", "") == SelectDraw.DIR + "Difficulty_Select/CourseSymbol/4.png"))
	# 曲名層、曲種層沒有
	m.back()
	for its: Array[Dictionary] in [SelectDraw.song_items(m, lib, 2.0, layout(), font, false), SelectDraw.genre_items(m, lib, 0.0, layout(), font, false)]:
		assert_false(its.any(func(it: Dictionary) -> bool: return str(it.get("tex", "")).contains("CourseSymbol/") and str(it.get("tex", "")).contains("Difficulty_Select")))
	# plain：色塊、沒有貼圖
	m.open_song(1)
	var plain := SelectDraw.course_items(m, lib, layout(), font, true)
	assert_true(plain.any(func(it: Dictionary) -> bool: return it.get("rect", Rect2()) == Rect2(-100, 110, 600, 600) and it["color"].a == 0.5))


func test_badge_texture_maps_each_course() -> void:
	assert_eq(SelectDraw.badge_texture("easy"), SelectDraw.DIR + "Difficulty_Select/CourseSymbol/0.png")
	assert_eq(SelectDraw.badge_texture("normal"), SelectDraw.DIR + "Difficulty_Select/CourseSymbol/1.png")
	assert_eq(SelectDraw.badge_texture("hard"), SelectDraw.DIR + "Difficulty_Select/CourseSymbol/2.png")
	assert_eq(SelectDraw.badge_texture("oni"), SelectDraw.DIR + "Difficulty_Select/CourseSymbol/3.png")
	assert_eq(SelectDraw.badge_texture("ura"), SelectDraw.DIR + "Difficulty_Select/CourseSymbol/4.png")
	assert_eq(SelectDraw.badge_texture(""), "")
	assert_eq(SelectDraw.badge_texture("nope"), "")


# ---- 動畫參數包 ----

## 一般的條（Bar/N、Back，938×133 整張）的 dst，不含中間那條（槽位 k＝0）
func _side_bar_dsts(items: Array[Dictionary], l: Layout) -> Array:
	var centre := SelectDraw.bar_rect(l, 0.0)
	return items.filter(func(it: Dictionary) -> bool:
		var t := str(it.get("tex", ""))
		return t.begins_with(_D + "Bar/") and not t.ends_with("Overlay.png") and not t.ends_with("Selected.png") \
			and it["dst"].size == Vector2(SelectDraw.BAR_W, SelectDraw.BAR_H) and it["dst"] != centre
	).map(func(it: Dictionary) -> Rect2: return it["dst"])


func test_params_drive_the_centre_bar() -> void:
	var lib := make_lib([_songs(4, "a")])
	var m := _model(lib)
	var l := layout()
	assert_true(m.open_box(0))
	var full := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 1.0})
	var shut := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 0.0})
	# e＝0：中間那條畫成一般的條（沒有 Selected.png 項：光暈與黃框都沒有），在槽位 0 的 bar_rect
	assert_eq(_tex_items(shut, "Bar/Selected.png").size(), 0, "e＝0 沒有光暈與黃框")
	assert_true(shut.any(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/6.png" and it["dst"] == SelectDraw.bar_rect(l, 0.0)), "中間條＝一般的條")
	assert_false(shut.any(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Difficulty_Panel.png"), "e＝0 沒有難度格")
	# 鄰條位置與 e＝1 時相同（槽位不吃 e）
	var side := _side_bar_dsts(full, l)
	assert_gt(side.size(), 2, "前提：上下都有鄰條")
	assert_eq(_side_bar_dsts(shut, l), side, "鄰條位置不隨 e 變")
	# chip_a → 難度格 mod.a
	var half := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 1.0, "chip_a": 0.5})
	var chips := _tex_items(half, "Difficulty_Panel.png")
	assert_eq(chips.size(), 4)
	for it in chips:
		assert_almost_eq(float(it["mod"].a), 0.5, 1e-6, "難度格 alpha＝chip_a")
	# frame_a 0 → 沒有黃框（Selected 第 0 格）
	var noframe := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"frame_a": 0.0})
	assert_eq(_tex_items(noframe, "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0).size(), 0, "frame_a 0：沒有黃框")
	var halfframe := _tex_items(SelectDraw.song_items(m, lib, 2.0, l, font, false, {"frame_a": 0.25}), "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0)
	assert_eq(halfframe.size(), 9)
	assert_eq(halfframe[0]["mod"], Color(1, 1, 1, 0.25), "黃框 alpha＝frame_a、不閃時 rgb 白、不帶 fx")
	assert_false(halfframe[0].has("fx"))
	# frame_white 1 → 黃框帶閃白（FxWhite：w 放 mod.rgb）
	var white := _tex_items(SelectDraw.song_items(m, lib, 2.0, l, font, false, {"frame_white": 1.0}), "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0)
	assert_eq(white.size(), 9)
	for it in white:
		assert_eq(it.get("fx", ""), FxWhite.FX, "黃框項 fx＝white")
		assert_eq(float(it["mod"].r), 1.0)
	# frame_white 0.5：w 放在 rgb 三個通道、alpha 是 frame_a（1.0 分不出 w 放在哪個通道）
	var half_white := _tex_items(SelectDraw.song_items(m, lib, 2.0, l, font, false, {"frame_white": 0.5}), "Bar/Selected.png").filter(func(it: Dictionary) -> bool: return it["src"].position.y < 210.0)
	assert_eq(half_white.size(), 9)
	for it in half_white:
		assert_eq(it.get("fx", ""), FxWhite.FX)
		assert_eq(it["mod"], Color(0.5, 0.5, 0.5, 1.0), "w 0.5 → mod.rgb 0.5、a＝frame_a 1")
	# 曲名：e 0.5 → 字級 round(lerp(40,41,0.5))＝41、基線上緣＋lerp(81,102,0.5)＝91.5；sub_a 0 → 沒有副標
	var mid := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 0.5, "sub_a": 0.0})
	var body := SelectDraw.open_rect(l, 0.0, 0.5)
	var title := mid.filter(func(it: Dictionary) -> bool: return it.get("text", "") == lib.songs[1]["title"] and it["pos"].y < body.end.y and it["pos"].y > body.position.y)
	assert_eq(title.size(), 1)
	assert_eq(title[0]["size"], 41)
	assert_almost_eq(float(title[0]["pos"].y), body.position.y + 91.5, 1e-4)
	assert_false(mid.any(func(it: Dictionary) -> bool: return str(it.get("text", "")).contains("sub a/001")), "sub_a 0：沒有副標")
	assert_true(full.any(func(it: Dictionary) -> bool: return str(it.get("text", "")).contains("sub a/001")), "前提：全開時有副標")
	# plain：黃框色塊在黃與白之間插值、alpha＝frame_a
	var pw := SelectDraw.song_items(m, lib, 2.0, l, font, true, {"frame_white": 1.0, "frame_a": 0.5})
	var pf := pw.filter(func(it: Dictionary) -> bool: return it.has("rect") and it["rect"] == SelectDraw.open_rect(l, 0.0, 1.0).grow(SelectDraw.PLAIN_FRAME))
	assert_eq(pf.size(), 1, "plain 有黃框色塊")
	assert_eq(pf[0]["color"], Color(1, 1, 1, 0.5))


func test_background_items_scroll() -> void:
	var bg := SelectDraw.background_items(6, false, 100.0)
	assert_eq(bg.size(), 1)
	assert_true(bg[0].get("tile", false))
	assert_eq(bg[0]["tex"], _D + "Background/6.png")
	assert_eq(bg[0]["dst"], Rect2(-100, 0, 2880, 1080))
	var pl := SelectDraw.background_items(6, true, 100.0)
	assert_eq(pl.size(), 1)
	assert_true(pl[0].has("rect"))
	assert_false(pl[0].has("tex"))


# ---- 開闔時哪些東西淡（淡色板一直在、王冠段位隨身體（縮放、不淡）；說明字與牌晚於身體淡入） ----

func test_open_close_fades_only_chips_and_text() -> void:
	var lib := make_lib([_songs(3, "a")])
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	assert_true(m.open_box(0))
	var inner := func(items: Array[Dictionary]) -> Array[Dictionary]:
		return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/Overlay.png" and it.get("src", Rect2()) == SelectDraw.OVERLAY_SRC)
	var icons := func(items: Array[Dictionary]) -> Array[Dictionary]:
		return _tex_items(items, "ClearType_Symbol.png") + _tex_items(items, "ScoreRank_Symbol.png")
	var faded := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 1.0, "chip_a": 0.0})
	assert_eq(inner.call(faded).size(), 1, "chip_a 0 也有內面淡色板")
	assert_eq(float(inner.call(faded)[0]["mod"].a), 1.0, "淡色板不乘 chip_a")
	assert_eq(icons.call(faded).size(), 2, "chip_a 0 也有王冠與段位")
	for it in icons.call(faded):
		assert_eq(float(it["mod"].a), 1.0, "王冠段位不乘 chip_a")
	assert_eq(_tex_items(faded, "Difficulty_Panel.png").size(), 0, "難度格照舊跟 chip_a（0＝不畫）")
	var half := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": 0.5})
	assert_eq(icons.call(half).size(), 2)
	for it in icons.call(half):
		assert_eq(float(it["mod"].a), 1.0, "王冠段位不淡（隨 e 縮放）")
	assert_eq(float(inner.call(half)[0]["mod"].a), 1.0, "淡色板跟著身體縮放、不淡")


func test_genre_box_text_fades_with_chip_and_box() -> void:
	var lib := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c")])
	var m := _model(lib)
	var l := layout()
	for c: Array in [[{"chip_a": 0.5, "box_a": 0.5}, 0.25], [{"chip_a": 0.5}, 0.5]]:
		var items := SelectDraw.genre_items(m, lib, 1.0, l, font, false, c[0])
		var ex := items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == "説明 1")
		assert_eq(ex.size(), 1, "說明字")
		assert_almost_eq(float(ex[0]["color"].a), c[1], 1e-6, "%s：說明字 alpha" % str(c[0]))
		var pill := items.filter(func(it: Dictionary) -> bool: return str(it.get("text", "")).begins_with("全 "))
		assert_eq(pill.size(), 1, "「全 N 曲」")
		assert_almost_eq(float(pill[0]["color"].a), float(SelectDraw.INK.a) * c[1], 1e-6, "%s：「全 N 曲」字 alpha" % str(c[0]))
		var polys := items.filter(func(it: Dictionary) -> bool: return it.has("poly"))
		assert_gt(polys.size(), 0, "牌的色塊")
		for it in polys:
			assert_almost_eq(float(it["color"].a), c[1], 1e-6, "%s：牌的色塊 alpha" % str(c[0]))



# ---- 進箱與返回 ----

## 某張條圖（整張 938×133 的 Bar/N）的 dst；沒有回 Rect2()
func _bar_dst(items: Array[Dictionary], bar: int) -> Rect2:
	for it in items:
		if it.get("tex", "") == _D + "Bar/%d.png" % bar and it["dst"].size == Vector2(SelectDraw.BAR_W, SelectDraw.BAR_H):
			return it["dst"]
	return Rect2()


func test_enter_box_params_move_neighbours_and_shrink_the_box() -> void:
	# 五個箱、停在第 2 箱（曲種色 6,1,2,3,4 → k＝−2..+2 的條各一色）
	var lib := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c"), _songs(2, "d"), _songs(2, "e")])
	var m := _model(lib)
	m.box = 2
	var l := layout()
	var still := SelectDraw.genre_items(m, lib, 2.0, l, font, false)
	assert_eq(_bar_dst(still, 3).position, Vector2(543, 730), "前提：k＝+1 的槽位")
	assert_eq(_bar_dst(still, 1).position, Vector2(443, 220), "前提：k＝−1 的槽位")
	# away_inner：|k|＝1 往畫面外移 away×（完全出畫面的距離），x 沿階梯方向（dx＝dy×bar_dx／PITCH）
	var inner := SelectDraw.genre_items(m, lib, 2.0, l, font, false, {"away_inner": 0.5})
	var dn := _bar_dst(inner, 3)
	assert_almost_eq(dn.position.y, 730.0 + 0.5 * 350.0, 1e-3, "k＝+1：1080−上緣＝350")
	assert_almost_eq(dn.position.x, 543.0 + 0.5 * 350.0 * 40.0 / 135.0, 1e-3)
	var up := _bar_dst(inner, 1)
	assert_almost_eq(up.position.y, 220.0 - 0.5 * 353.0, 1e-3, "k＝−1：下緣＝353")
	assert_almost_eq(up.position.x, 443.0 - 0.5 * 353.0 * 40.0 / 135.0, 1e-3)
	assert_eq(_bar_dst(inner, 4), _bar_dst(still, 4), "away_inner 不動外圈")
	# away_outer：|k|≥2
	var outer := SelectDraw.genre_items(m, lib, 2.0, l, font, false, {"away_outer": 0.5})
	assert_almost_eq(_bar_dst(outer, 4).position.y, 865.0 + 0.5 * 215.0, 1e-3, "k＝+2：1080−865")
	assert_eq(_bar_dst(outer, 3), _bar_dst(still, 3), "away_outer 不動內圈")
	# box_w：中間箱身體寬 BAR_W×box_w、中心 x 不變
	var narrow := SelectDraw.genre_items(m, lib, 2.0, l, font, false, {"box_w": 0.5})
	var body := narrow.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/2.png")
	assert_eq(body.size(), 3, "身體三段")
	for it in body:
		assert_almost_eq(float(it["dst"].size.x), 469.0, 1e-3, "身體寬")
		assert_almost_eq(float(it["dst"].get_center().x), 962.0, 1e-3, "中心 x 不變")
	var frame := _tex_items(narrow, "Bar/Selected.png")
	assert_gt(frame.size(), 0, "前提：黃框與光暈")
	for it in frame:
		assert_gt(float(it["dst"].position.x), 962.0 - 469.0 / 2.0 - 60.0, "黃框跟著身體收")
	# box_a 0：說明字、牌、Box 角色圖都沒有；箱名照 title_a 還在
	var gone := SelectDraw.genre_items(m, lib, 2.0, l, font, false, {"box_a": 0.0})
	var art := func(items: Array[Dictionary]) -> Array: return items.filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(_D + "Box_Pop/"))
	assert_true(art.call(still).size() == 2 and _texts(still).has("説明 2"), "前提：靜止時有角色圖（左右兩隻）與說明字")
	assert_false(_texts(gone).has("説明 2"), "沒有說明字")
	assert_false(gone.any(func(it: Dictionary) -> bool: return it.has("poly")), "沒有牌")
	assert_eq(art.call(gone).size(), 0, "沒有 Box 角色圖")
	assert_true(_texts(gone).has("箱2"), "箱名不歸 box_a")
	assert_false(_texts(SelectDraw.genre_items(m, lib, 2.0, l, font, false, {"title_a": 0.0})).has("箱2"), "箱名跟 title_a")
	# 曲名層同一套：鄰條 away、中間身體與とじる都照 box_w
	assert_true(m.open_box(0))
	var sl := SelectDraw.song_items(m, lib, 1.0, l, font, false, {"away_inner": 0.5, "box_w": 0.5})
	var back := sl.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/Back.png")
	assert_eq(back.size(), 1, "k＝−1 是とじる")
	assert_almost_eq(float(back[0]["dst"].position.y), 220.0 - 0.5 * 353.0, 1e-3, "とじる（k＝−1）往上飛")
	var sbody := sl.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/6.png" and it.has("src"))
	assert_eq(sbody.size(), 3, "中間曲名條身體三段")
	for it in sbody:
		assert_almost_eq(float(it["dst"].size.x), 469.0, 1e-3, "曲名層身體寬")
	var close := SelectDraw.song_items(m, lib, 0.0, l, font, false, {"box_w": 0.5})
	var cb := close.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/Back.png")
	assert_eq(cb.size(), 1)
	assert_almost_eq(float(cb[0]["dst"].size.x), 469.0, 1e-3, "中間是とじる：とじる照 box_w 收")
	assert_almost_eq(float(cb[0]["dst"].get_center().x), 962.0, 1e-3)


## 箱子收合／長回時內面淡色板留著（不乘 box_a）、寬度跟身體等比縮（板寬／框寬恆約 0.85）
func test_inner_panel_stays_and_scales_with_box_w() -> void:
	var lib := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c")])
	var m := _model(lib)
	m.box = 1
	var l := layout()
	var panel := func(items: Array[Dictionary]) -> Array[Dictionary]:
		return items.filter(func(it: Dictionary) -> bool: return it.get("tex", "") == _D + "Bar/Overlay.png" and it.get("src", Rect2()) == SelectDraw.OVERLAY_SRC)
	var full: Array[Dictionary] = panel.call(SelectDraw.genre_items(m, lib, 1.0, l, font, false))
	assert_eq(full.size(), 1, "前提：靜止時有內面板")
	assert_eq(full[0]["dst"].size.x, 792.0)
	var half: Array[Dictionary] = panel.call(SelectDraw.genre_items(m, lib, 1.0, l, font, false, {"box_a": 0.0, "box_w": 0.5}))
	assert_eq(half.size(), 1, "box_a 0 也有內面板")
	assert_eq(float(half[0]["mod"].a), 1.0, "內面板不乘 box_a")
	assert_almost_eq(float(half[0]["dst"].size.x), 396.0, 1e-3, "寬＝792×box_w（等比）")
	assert_almost_eq(float(half[0]["dst"].get_center().x), 962.0, 1e-3, "中心不變")
	assert_eq(half[0]["dst"].position.y, full[0]["dst"].position.y, "高度方向不變")
	var plain := SelectDraw.genre_items(m, lib, 1.0, l, font, true, {"box_a": 0.0, "box_w": 0.5}).filter(func(it: Dictionary) -> bool:
		return it.has("rect") and it["color"] == Color(1, 1, 1, 0.45))
	assert_eq(plain.size(), 1, "plain 也留著、alpha 不乘 box_a")
	assert_almost_eq(float(plain[0]["rect"].size.x), 396.0, 1e-3)
	# 曲名層（長回時）：中間曲名條的內面板同樣等比（800×box_w）
	assert_true(m.open_box(0))
	var song: Array[Dictionary] = panel.call(SelectDraw.song_items(m, lib, 1.0, l, font, false, {"box_w": 0.5, "chip_a": 0.0, "title_a": 0.0}))
	assert_eq(song.size(), 1)
	assert_almost_eq(float(song[0]["dst"].size.x), 400.0, 1e-3, "曲名條內面板寬＝800×box_w")
	assert_almost_eq(float(song[0]["dst"].get_center().x), 962.0, 1e-3)


# ---- 開難度面板與返回的動畫參數 ----

## 一個項目的不透明度：有 mod 看 mod.a，否則看 color.a；兩者都沒有（沒帶 alpha 的 tex）＝1
func _alpha(it: Dictionary) -> float:
	if it.has("mod"):
		return it["mod"].a
	if it.has("color"):
		return it["color"].a
	return 1.0


func _is_cursor_item(it: Dictionary) -> bool:
	var t: String = it.get("tex", "")
	return t.ends_with("Cursor_Effect.png") or t.ends_with("Player_Cursor.png") or (it.has("color") and it["color"].is_equal_approx(Color("ffe600")) and it.has("rect") and it["rect"].size == Vector2(216, 374))


func test_course_items_follow_panel_params() -> void:
	var s := _course_setup()
	var lib: SongLibrary = s["lib"]
	var m: SelectModel = s["m"]
	var rest: Array[Dictionary] = s["items"]
	# panel_a：大框、曲名、卡、↩ 都乘；徽章、游標、統計牌、成績牌不跟
	var items := SelectDraw.course_items(m, lib, layout(), font, false, {"panel_a": 0.5})
	var bg := _tex_items(items, "Difficulty_Select/Background/%d.png" % SelectDraw.current_bar(m, lib))
	assert_eq(bg.size(), 1)
	assert_eq(bg[0]["mod"].a, 0.5, "大框乘 panel_a")
	var cards := _tex_items(items, "Difficulty_Select/Difficulty_Panel.png")
	assert_eq(cards.size(), 3, "前提：↩ ＋ 兩張卡")
	for c in cards:
		assert_eq(c["mod"].a, 0.5, "卡與 ↩ 乘 panel_a")
	var title := items.filter(func(it: Dictionary) -> bool: return it.get("text", "") == "Title")
	assert_eq(title.size(), 1)
	assert_eq(title[0]["color"].a, 0.5, "曲名乘 panel_a")
	assert_eq(title[0]["outline_color"].a, 0.5, "曲名描邊也乘")
	var front_rest := _front(rest)
	var front_now := _front(items)
	assert_eq(front_now, front_rest, "統計牌與成績牌不吃 panel_a")
	for it in items:
		if _is_cursor_item(it):
			assert_eq(_alpha(it), 1.0, "游標只跟 cursor_a")
	# badge_a：徽章只用它（不再乘 BADGE_ALPHA、不乘 panel_a）
	items = SelectDraw.course_items(m, lib, layout(), font, false, {"panel_a": 0.5, "badge_a": 0.25})
	var badge := _tex_items(items, "Difficulty_Select/CourseSymbol/3.png")
	assert_eq(badge.size(), 1)
	assert_eq(badge[0]["mod"].a, 0.25)
	assert_eq(_tex_items(rest, "Difficulty_Select/CourseSymbol/3.png")[0]["mod"].a, 0.5, "沒給參數：0.5")
	var plain_badge := SelectDraw.course_items(m, lib, layout(), font, true, {"badge_a": 0.25}).filter(
		func(it: Dictionary) -> bool: return it.has("rect") and it["rect"] == SelectDraw.BADGE_DST)
	assert_eq(plain_badge.size(), 1)
	assert_eq(plain_badge[0]["color"].a, 0.25, "plain 的徽章也一樣")
	# cursor_a／cursor_dy：黃底與 1P
	items = SelectDraw.course_items(m, lib, layout(), font, false, {"cursor_a": 0.5, "cursor_dy": -35.0})
	var pin := _tex_items(items, "Difficulty_Select/Player_Cursor.png")
	assert_eq(pin.size(), 1)
	assert_eq(pin[0]["dst"].position.y, 313.0 - 35.0, "1P 的 y 加 cursor_dy")
	assert_eq(pin[0]["mod"].a, 0.5)
	var under := _tex_items(items, "Difficulty_Select/Cursor_Effect.png")
	assert_eq(under.size(), 1)
	assert_eq(under[0]["mod"].a, 0.5, "黃底乘 cursor_a")
	assert_eq(under[0]["dst"], Rect2(1282, 396, 216, 374), "黃底不跟著掉")
	for c in _tex_items(items, "Difficulty_Select/Difficulty_Panel.png"):
		assert_eq(_alpha(c), 1.0, "卡不吃 cursor_a")
	# best_big：大牌乘 best_big·best_a，另外同位置畫小牌 (1−best_big)·best_a
	items = SelectDraw.course_items(m, lib, layout(), font, false, {"best_big": 0.5})
	var panel := _tex_items(items, "BestScorePanel/Panel.png")
	assert_eq(panel.size(), 4, "大牌三段＋小牌一張")
	for i in 3:
		assert_eq(panel[i]["mod"].a, 0.5, "大牌第 %d 段" % i)
		assert_true(panel[i].get("front", false))
	assert_eq(panel[3]["dst"], Rect2(16, 572, 340, 105), "小牌在同一個位置")
	assert_eq(panel[3]["mod"].a, 0.5)
	assert_true(panel[3].get("front", false))
	var stat := _tex_items(items, "ScorePanel.png")
	assert_eq(stat.size(), 1)
	assert_eq(_alpha(stat[0]), 1.0, "統計牌不淡")
	items = SelectDraw.course_items(m, lib, layout(), font, false, {"best_big": 0.5, "best_a": 0.5})
	panel = _tex_items(items, "BestScorePanel/Panel.png")
	assert_eq(panel[0]["mod"].a, 0.25, "大牌＝best_big·best_a")
	assert_eq(panel[3]["mod"].a, 0.25, "小牌＝(1−best_big)·best_a")
	assert_eq(SelectDraw.course_items(m, lib, layout(), font, false, {"best_big": 1.0, "best_a": 0.5}).filter(
		func(it: Dictionary) -> bool: return it.get("tex", "").ends_with("BestScorePanel/Panel.png")).size(), 3, "best_big＝1：不畫小牌")


func test_song_items_list_alpha_spares_front() -> void:
	var lib := _front_lib()
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 900000, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	for plain: bool in [false, true]:
		var m := _model(lib, recs)
		assert_true(m.open_box(0))
		m.song = 1
		var items := SelectDraw.song_items(m, lib, 2.0, layout(), font, plain, {"list_a": 0.0})
		var rest := SelectDraw.song_items(m, lib, 2.0, layout(), font, plain)
		assert_eq(items.size(), rest.size(), "plain=%s：項目數不變" % plain)
		var n_back := 0
		for i in items.size():
			if items[i].get("front", false):
				assert_eq(items[i], rest[i], "plain=%s：統計牌與小牌不動" % plain)
			else:
				assert_eq(_alpha(items[i]), 0.0, "plain=%s：非 front 項 alpha 0（第 %d 項 %s）" % [plain, i, items[i].get("tex", items[i].get("text", ""))])
				if items[i].has("outline_color"):
					assert_eq(items[i]["outline_color"].a, 0.0)
				n_back += 1
		assert_gt(n_back, 3, "前提：有一堆條")
		# best_a：只乘小牌（統計牌不淡）
		var half := SelectDraw.song_items(m, lib, 2.0, layout(), font, plain, {"best_a": 0.5})
		var fronts := _front(half)
		var small_n := 0
		var n_stat: Array[Dictionary] = []
		SelectDraw._stat_panel(n_stat, m, plain, font)
		for i in fronts.size():
			var want := 1.0 if i < n_stat.size() else 0.5
			var base_a := _alpha(_front(rest)[i])
			assert_almost_eq(_alpha(fronts[i]), base_a * want, 1e-6, "plain=%s：front 第 %d 項" % [plain, i])
			small_n += 1 if i >= n_stat.size() else 0
		assert_gt(small_n, 2, "前提：小牌有底、難度記號、分數")


# ---- 決定開打：黃底閃白、大徽章疊白 ----

func test_decide_params_whiten_card_and_badge() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"easy": 1, "oni": 8})]])
	var m := _model(lib)
	assert_true(m.open_box(0))
	assert_true(m.open_song(0))
	var rest := SelectDraw.course_items(m, lib, layout(), font, false)
	var white := SelectDraw.course_items(m, lib, layout(), font, false, {"card_white": 1.0})
	var under0 := _tex_items(rest, "Difficulty_Select/Cursor_Effect.png")
	var under1 := _tex_items(white, "Difficulty_Select/Cursor_Effect.png")
	assert_eq(under1.size(), 1)
	assert_false(under0[0].has("fx"), "不閃：不帶 fx")
	assert_eq(under1[0].get("fx", ""), FxWhite.FX, "閃白：帶 FxWhite")
	assert_eq(under1[0]["mod"].r, 1.0, "w 放 mod.rgb")
	assert_eq(under1[0]["mod"].a, 1.0)
	var cards0 := _tex_items(rest, "Difficulty_Select/Difficulty_Panel.png")
	var cards1 := _tex_items(white, "Difficulty_Select/Difficulty_Panel.png")
	assert_eq(cards1, cards0, "卡片本體不變（沒有 fx、mod 與不閃時相同）")
	assert_eq(_tex_items(rest, "Difficulty_Select/CourseSymbol/3.png").size(), 1, "平時只有徽章一項")
	var b := _tex_items(SelectDraw.course_items(m, lib, layout(), font, false, {"badge_white": 0.5, "badge_a": 1.0}), "Difficulty_Select/CourseSymbol/3.png")
	assert_eq(b.size(), 2, "徽章＋疊白")
	assert_eq(b[0]["src"], Rect2(0, 0, 600, 600))
	assert_eq(b[0]["mod"].a, 1.0, "徽章 alpha＝badge_a")
	assert_eq(b[1]["src"], Rect2(0, 600, 600, 600), "下格的白剪影")
	assert_eq(b[1]["dst"], b[0]["dst"])
	assert_eq(b[1]["mod"].a, 0.5, "疊白 alpha＝badge_white")
	# plain：黃底的色以 card_white 插值、疊白是白色塊；沒有任何貼圖
	var pr := SelectDraw.course_items(m, lib, layout(), font, true, {"card_white": 0.5, "badge_white": 0.25})
	assert_false(pr.any(func(it: Dictionary) -> bool: return it.has("tex")))
	var cr := SelectDraw.card_rect(layout(), SelectDraw.COURSE_SLOT[m.course])
	var under := Rect2(cr.position - Vector2(10, 10), Vector2(216, 374))
	var u := pr.filter(func(it: Dictionary) -> bool: return it.get("rect", Rect2()) == under)
	assert_eq(u.size(), 1)
	assert_true(u[0]["color"].is_equal_approx(Color("ffe600").lerp(Color.WHITE, 0.5)))
	assert_true(pr.any(func(it: Dictionary) -> bool: return it.get("rect", Rect2()) == SelectDraw.BADGE_DST and it["color"] == Color(1, 1, 1, 0.25)))


# ---- 閉合條左端的王冠與段位：60×60 於條 (+12,+8)／(+12,+62)，展開時以 e 內插到 80×80、不淡；
# 難度＝有成績（王冠或段位＞0）的最高難度（裏＞おに＞むずかしい＞ふつう＞かんたん），不跟おに／裏交替 ----

func _icons(items: Array[Dictionary]) -> Array[Dictionary]:
	return _tex_items(items, "ClearType_Symbol.png") + _tex_items(items, "ScoreRank_Symbol.png")


func test_closed_song_bars_draw_icons_of_the_highest_scored_course() -> void:
	var lib := make_lib([_songs(4, "a")])
	var recs := {SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 913457, "crown": "clear", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	assert_true(m.open_box(0))
	# 中間＝a/2（第 3 條）：a/0 在 k＝−2、閉合；a/1、a/3 沒紀錄
	var items := SelectDraw.song_items(m, lib, 3.0, l, font, false)
	var bar := SelectDraw.bar_rect(l, -2.0)
	var cr := _tex_items(items, "ClearType_Symbol.png")
	var rk := _tex_items(items, "ScoreRank_Symbol.png")
	assert_eq(cr.size(), 1, "只有有成績的那條")
	assert_eq(rk.size(), 1)
	assert_eq(cr[0]["dst"], Rect2(bar.position + Vector2(12, 8), Vector2(60, 60)), "王冠 (+12,+8) 60×60")
	assert_eq(rk[0]["dst"], Rect2(bar.position + Vector2(12, 62), Vector2(60, 60)), "段位 (+12,+62) 60×60")
	assert_eq(cr[0]["src"], Rect2(0, 80 * 3, 80, 80), "clear＝第 0 欄、おに＝第 3 列")
	var rank := ScoreStore.rank_of(recs.values()[0])
	assert_gt(rank, 0, "前提：913457 有段位")
	assert_eq(rk[0]["src"], Rect2(80 * (rank - 1), 80 * 3, 80, 80))
	for it in cr + rk:
		assert_eq(float(it.get("mod", Color.WHITE).a), 1.0, "不透明")
	# 中間是とじる：とじる沒有；曲種層的箱沒有
	var top := SelectDraw.song_items(m, lib, 0.0, l, font, false)
	assert_eq(_icons(top).size(), 2, "a/0 在 k＝1：閉合也畫")
	m.back()
	assert_eq(_icons(SelectDraw.genre_items(m, lib, 0.0, l, font, false)).size(), 0, "曲種層的箱不畫")


func test_side_icons_lerp_with_e_and_do_not_fade() -> void:
	var lib := make_lib([_songs(3, "a")])
	var recs := {SongLibrary.chart_key(lib.songs[1], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 2}}
	var m := _model(lib, recs)
	var l := layout()
	assert_true(m.open_box(0))
	var bar := SelectDraw.bar_rect(l, 0.0)
	var full := SelectDraw.open_rect(l, 0.0, 1.0)
	var closed := [Rect2(bar.position + Vector2(12, 8), Vector2(60, 60)), Rect2(bar.position + Vector2(12, 62), Vector2(60, 60))]
	var opened := [Rect2(full.position + Vector2(2, 5), Vector2(80, 80)), Rect2(full.position + Vector2(2, 77), Vector2(80, 80))]
	for e: float in [0.0, 0.5, 1.0]:
		var items := SelectDraw.song_items(m, lib, 2.0, l, font, false, {"e": e})
		var ic := _icons(items)
		assert_eq(ic.size(), 2, "e＝%s" % e)
		for j in 2:
			var want: Rect2 = Rect2(closed[j].position.lerp(opened[j].position, e), closed[j].size.lerp(opened[j].size, e))
			assert_true(ic[j]["dst"].is_equal_approx(want), "e＝%s 第 %d 個：%s ≠ %s" % [e, j, ic[j]["dst"], want])
			assert_eq(float(ic[j]["mod"].a), 1.0, "e＝%s：不淡（只縮放）" % e)
	# 換層的 title_a 照舊乘
	var faded := _icons(SelectDraw.song_items(m, lib, 2.0, l, font, false, {"title_a": 0.5}))
	for it in faded:
		assert_almost_eq(float(it["mod"].a), 0.5, 1e-6, "換層中跟曲名一起淡")


func test_side_icons_course_ignores_alt_ura() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 8, "ura": 9}), song("a/1.tja", 0, {"oni": 8, "ura": 9})]])
	var only_ura := {SongLibrary.chart_key(lib.songs[0], "ura"): {"score": 500000, "crown": "fc", "kiwami": 1000000, "plays": 1}}
	var both := only_ura.duplicate()
	both[SongLibrary.chart_key(lib.songs[0], "oni")] = {"score": 900000, "crown": "clear", "kiwami": 1000000, "plays": 1}
	for recs: Dictionary in [only_ura, both]:
		var m := _model(lib, recs)
		assert_true(m.open_box(0))
		for pos: float in [1.0, 2.0]:   # a/0 在中間（展開）／在 k＝−1（閉合）
			var outs := []
			for alt: bool in [false, true]:
				var ic := _icons(SelectDraw.song_items(m, lib, pos, layout(), font, false, {"alt_ura": alt}))
				assert_eq(ic.size(), 2, "pos %s alt %s" % [pos, alt])
				assert_eq(ic[0]["src"].position.y, 80.0 * 4, "列＝裏（有成績的最高難度）")
				outs.append(ic)
			assert_eq(outs[0], outs[1], "alt_ura true／false 輸出相同（pos %s、紀錄 %d 筆）" % [pos, recs.size()])


## 失敗的正式局也會建紀錄（crown ""、分數低 → 段位 0）。這種紀錄不算「有成績」，
## 不可蓋掉較低難度的王冠：裏只打過一次失敗、おに全連 → 左側畫おに的王冠與段位
func test_failed_ura_record_does_not_hide_lower_course_icons() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 8, "ura": 9}), song("a/1.tja", 0, {"oni": 8, "ura": 9})]])
	var recs := {
		SongLibrary.chart_key(lib.songs[0], "ura"): {"score": 120000, "crown": "", "kiwami": 1000000, "plays": 1},
		SongLibrary.chart_key(lib.songs[0], "oni"): {"score": 913457, "crown": "fc", "kiwami": 1000000, "plays": 3},
	}
	assert_eq(ScoreStore.rank_of(recs.values()[0]), 0, "前提：裏的分數沒有段位")
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	for pos: float in [1.0, 2.0]:   # a/0 在中間（展開）／在 k＝−1（閉合）
		var ic := _icons(SelectDraw.song_items(m, lib, pos, layout(), font, false))
		assert_eq(ic.size(), 2, "pos %s：おに的王冠與段位都畫" % pos)
		for it in ic:
			assert_eq(it["src"].position.y, 80.0 * 3, "pos %s：列＝おに" % pos)
		assert_eq(ic[0]["src"].position.x, 80.0 * 1, "fc＝第 1 欄")
	# 只有失敗的紀錄（王冠、段位都 0）→ 不畫
	var only_fail := {SongLibrary.chart_key(lib.songs[0], "ura"): recs.values()[0]}
	var m2 := _model(lib, only_fail)
	assert_true(m2.open_box(0))
	assert_eq(_icons(SelectDraw.song_items(m2, lib, 2.0, layout(), font, false)).size(), 0, "只有失敗紀錄：不畫")

## 參數包的 alt_ura 傳到 shown_course（曲名層小牌、第四格；難度面板淡入中的小牌）。左側王冠不吃 alt_ura，這裡只確認它還在
func test_alt_ura_param_reaches_shown_course() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"oni": 8, "ura": 9})]])
	var recs := {SongLibrary.chart_key(lib.songs[0], "ura"): {"score": 500000, "crown": "fc", "kiwami": 1000000, "plays": 1}}
	var m := _model(lib, recs)
	assert_true(m.open_box(0))
	var items := SelectDraw.song_items(m, lib, 1.0, layout(), font, false, {"alt_ura": true})
	assert_eq(_tex_items(_front(items), "BestScorePanel/CourseSymbol.png")[0]["src"].position.y, 40.0 * 4, "小牌＝裏列")
	assert_eq(_tex_items(items, "Difficulty_Panel.png")[3]["src"].position.x, 182.0 * 4, "第四格＝裏")
	assert_eq(_tex_items(items, "ClearType_Symbol.png").size(), 1, "左側王冠：裏的紀錄（有成績的最高難度）")
	# 2026-12-07：難度面板淡入中的小牌也吃 alt_ura（有效相），游標在おに也畫裏那一相（見 test_course_panel_best_follows_alt_phase）
	assert_true(m.open_song(0))
	m.course = "oni"
	var ci := SelectDraw.course_items(m, lib, layout(), font, false, {"best_big": 0.5, "alt_ura": true})
	assert_eq(_tex_items(ci, "BestScorePanel/CourseSymbol.png")[-1]["src"].position.y, 40.0 * 4, "游標在おに、alt_ura＝true：小牌畫裏")


## 2026-12-07：難度面板的大牌與交叉淡換中的小牌照おに／裏交替。
## 兩相歌（shown_course 兩相不同：有おに與裏、篩選沒指定難度）而且游標在おに或裏 → 大牌＝alt_ura 那一相（游標在裏也交替＝外推）；
## 其餘 → 大牌＝游標難度（游標在かんたん～むずかしい、沒有裏的歌、篩選指定難度＝外推）。小牌一律 shown_course(alt_ura)；會交替時與大牌同一相
func test_course_panel_best_follows_alt_phase() -> void:
	var lib := make_lib([[song("a/0.tja", 0, {"hard": 6, "oni": 8, "ura": 9}), song("a/1.tja", 0, {"hard": 6, "oni": 8})]])
	var row := func(c: String) -> float: return 40.0 * SelectDraw.COURSES.find(c)
	# [大牌, 小牌]（best_big 0.5：大牌在前、小牌在後）
	var rows := func(mm: SelectModel, alt: bool) -> Array:
		var sym := _tex_items(SelectDraw.course_items(mm, lib, layout(), font, false, {"best_big": 0.5, "alt_ura": alt}), "BestScorePanel/CourseSymbol.png")
		return [sym[0]["src"].position.y, sym[-1]["src"].position.y]
	var m := _model(lib)
	assert_true(m.open_box(0))
	assert_true(m.open_song(0))
	for alt: bool in [false, true]:
		var ph: String = "ura" if alt else "oni"
		m.course = "oni"
		assert_eq(rows.call(m, alt), [row.call(ph), row.call(ph)], "兩相歌、游標在おに：大小牌都是 %s" % ph)
		m.course = "ura"
		assert_eq(rows.call(m, alt), [row.call(ph), row.call(ph)], "兩相歌、游標在裏：也交替 %s" % ph)
		m.course = "hard"
		assert_eq(rows.call(m, alt), [row.call("hard"), row.call(ph)], "兩相歌、游標在むずかしい：大牌不交替（alt %s）" % alt)
		# 大牌單獨畫（best_big 1，面板停留）也一樣
		var big: Array[Dictionary] = []
		m.course = "oni"
		SelectDraw._best_panel(big, m, layout(), font, false, 1.0, alt)
		assert_eq(_tex_items(big, "BestScorePanel/CourseSymbol.png")[0]["src"].position.y, row.call(ph), "_best_panel 直接呼叫（alt %s）" % alt)
	var m2 := _model(lib)
	assert_true(m2.open_box(0))
	assert_true(m2.open_song(1))
	m2.course = "oni"
	assert_eq(rows.call(m2, true), [row.call("oni"), row.call(m2.bar_course(1))], "沒有裏的歌：大牌＝游標難度、不交替")
	var m3 := _model(lib)
	assert_true(m3.set_filter({"course": "oni", "level_min": 1, "level_max": 10, "played": "all", "text": ""}))
	assert_true(m3.open_box(0))
	assert_true(m3.open_song(0))
	m3.course = "oni"
	assert_eq(SelectDraw.shown_course(m3, 0, true), SelectDraw.shown_course(m3, 0, false), "前提：篩選指定難度＝不是兩相歌")
	assert_eq(rows.call(m3, true), [row.call("oni"), row.call("oni")], "篩選指定おに：alt_ura true 也不交替")
	# 篩選指定おに、在面板按「裏 ⇄ おに」鈕（can_flip 不看篩選）→ 游標在裏。不是兩相歌 → 大牌＝游標的裏、小牌＝篩選的おに
	m3.course = "ura"
	for alt: bool in [false, true]:
		assert_eq(rows.call(m3, alt), [row.call("ura"), row.call("oni")], "篩選指定おに、游標在裏：大牌裏、小牌おに（alt %s）" % alt)


## Box 角色圖展開一開始就畫、alpha＝e×box_a；左右兩隻各畫素材的一半，pop_dx 往外滑（右 +、左 −）
func test_box_art_fades_in_with_e_and_pops_out() -> void:
	var lib := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c")])
	var m := _model(lib)
	var l := layout()
	var art := func(items: Array[Dictionary]) -> Array: return items.filter(func(it: Dictionary) -> bool: return str(it.get("tex", "")).begins_with(_D + "Box_Pop/"))
	assert_eq(art.call(SelectDraw.genre_items(m, lib, 0.0, l, font, false, {"e": 0.0})).size(), 0, "e＝0（閉合）不畫")
	var box := l.rect("select_box")
	var half: Array = art.call(SelectDraw.genre_items(m, lib, 0.0, l, font, false, {"e": 0.5}))
	assert_eq(half.size(), 2, "e＞0 就畫：左右兩隻")
	for it in half:
		assert_almost_eq(float(it["mod"].a), 0.5, 1e-6, "alpha＝e")
		assert_almost_eq(float(it["dst"].position.y), box.position.y, 1e-6, "身體上下對稱長，角色圖的 y 不動")
	for it in art.call(SelectDraw.genre_items(m, lib, 0.0, l, font, false, {"e": 0.5, "box_a": 0.5})):
		assert_almost_eq(float(it["mod"].a), 0.25, 1e-6, "alpha＝e×box_a")
	# 靜止：兩半拼回整張、不位移
	var still: Array = art.call(SelectDraw.genre_items(m, lib, 0.0, l, font, false))
	assert_eq(still.size(), 2)
	assert_eq(still[0]["src"], Rect2(0, 0, 672, 486), "左半")
	assert_eq(still[0]["dst"], Rect2(box.position, Vector2(672, 486)))
	assert_eq(still[1]["src"], Rect2(672, 0, 672, 486), "右半")
	assert_eq(still[1]["dst"], Rect2(box.position + Vector2(672, 0), Vector2(672, 486)))
	for it in still:
		assert_eq(it["mod"], Color(1, 1, 1, 1))
		assert_true(it.get("front", false))
	# pop_dx：右隻 +dx、左隻 −dx（往外為正）
	for dx: float in [10.0, -40.0]:
		var pop: Array = art.call(SelectDraw.genre_items(m, lib, 0.0, l, font, false, {"pop_dx": dx}))
		assert_almost_eq(float(pop[0]["dst"].position.x), box.position.x - dx, 1e-6, "左隻 dx %s" % dx)
		assert_almost_eq(float(pop[1]["dst"].position.x), box.position.x + 672.0 + dx, 1e-6, "右隻 dx %s" % dx)


## 「全 N 曲」牌只在中間箱展開（e＞0）時畫，所以它的範圍只在 e＞0 時算點到中間箱；e＝0 時那塊空白（中間條上緣之上）不命中
func test_pill_hit_needs_open_body() -> void:
	var lib := make_lib([_songs(2, "a"), _songs(2, "b"), _songs(2, "c")])
	var m := _model(lib)
	var l := layout()
	var closed := SelectDraw.open_rect(l, 0.0, 0.0)
	var pill0 := SelectDraw.pill_rect(closed)
	var p0 := Vector2(pill0.get_center().x, (pill0.position.y + closed.position.y) / 2.0)
	assert_true(pill0.has_point(p0) and not closed.has_point(p0), "前提：點在 e＝0 的牌範圍內、中間條外")
	assert_false(SelectDraw.bar_rect(l, -1.0).has_point(p0), "前提：也不在上一條")
	assert_eq(SelectDraw.hit(m, 0.0, l, p0, 0.0)["kind"], "", "e＝0：沒畫牌，點那塊空白不進箱")
	for e: float in [0.5, 1.0]:
		var body := SelectDraw.open_rect(l, 0.0, e)
		var pill := SelectDraw.pill_rect(body)
		var p := Vector2(pill.get_center().x, pill.position.y + 10.0)
		assert_false(body.has_point(p), "前提：e＝%s 的點在身體外" % e)
		assert_eq(SelectDraw.hit(m, 0.0, l, p, e)["kind"], "center", "e＝%s：點牌＝點中間箱" % e)

