extends GutTest

# ResultCast：成績畫面的角色、對話框、名牌、曲名、頁尾。期望值自己抄（不 import 被測檔的常數）：
#   對話框曲線（s 與「正規化後」alpha）、位置中心 (654,788.5)；
#   角色換動作的時刻（過關 209、失敗 136）、整圈長度＝Config 毫秒；位置 (−70,538)×0.75＝Config resultX／resultY／resultScale；
#   名牌：白膠囊 (37,933)、1P 圓 (37,934)；曲名與頁尾置中 x＝959.5。
# 對話框用小貼圖（1 欄×4 列、3 欄×4 列，格寬高不是 536×350，dst 仍是固定 536×350 × s）；
# 角色是 Aup2Tree 底下寫的真 PNG：每動作 10 張、第 k 張在 (k, k＋該動作的基準) 有 2×2 不透明塊，從 dst 讀回取的是第幾張。

const R := "Image/05.Result/"
const BALLOON := R + "Speech_Balloon.png"
const BALLOON_TEXT := R + "Speech_Balloon_Text.png"
const NP_BASE := "Image/99.Common/NamePlate/NamePlate_Base.png"
const NP_PLATE := "Image/99.Common/NamePlate/Plates/00/Base.png"
const CHARA := "Image/99.Common/Chara/01.DonChan"
const FONT := "Font/Default.otf"
## 每個動作的 y 基準（辨認 dst 是哪個動作）
const BASE := {"result_loop": 0, "result_clear_loop": 100, "result_failed_in": 200, "result_failed_loop": 300, "normal": 400}
const MS := {"loop": 500, "clear": 700, "failed_in": 200, "failed_loop": 500}

var _tree: Aup2Tree
var _settings_path := ""


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_result_cast_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path
	_tree = Aup2Tree.new()
	_build(_tree)


func after_each() -> void:
	_tree.remove()
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


## 寫設定檔給 Settings.path
func _write_settings(d: Dictionary) -> void:
	var f := FileAccess.open(_settings_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


## 小貼圖：對話框 6×8（1 欄 × 4 列 → 格 6×2）、字 18×8（3 欄 × 4 列 → 格 6×2）
func _build(t: Aup2Tree, motions: Array = BASE.keys(), config: Variant = {}) -> void:
	t.sizes[BALLOON] = Vector2i(6, 8)
	t.sizes[BALLOON_TEXT] = Vector2i(18, 8)
	t.sizes[NP_BASE] = Vector2i(338, 560)
	t.sizes[NP_PLATE] = Vector2i(338, 41)
	for m: String in motions:
		var dir := t.root.path_join(CHARA).path_join(m)
		DirAccess.make_dir_recursive_absolute(dir)
		for k in 10:
			var img := Image.create_empty(16, 400 + 64, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(k, k + int(BASE[m]), 2, 2), Color.WHITE)
			img.save_png(dir.path_join("%d.png" % k))
	if config != null:
		t.config(CHARA, config)


## kind＝公開成績夾具（fail／fc／clear）；欄位原樣，只有 balloon_col 固定成 0（要別的欄用 _cast 的 col）
func _data(kind: String) -> ResultData:
	return ResultFixtures.data(kind)


func _skin() -> FakeSkin:
	var s := _tree.skin()
	var base := ThemeDB.fallback_font as FontFile
	var ff := FontFile.new()
	ff.data = base.data
	s.fonts[FONT] = ff
	return s


func _cast(kind: String, skin: SkinLoader = null, col := -2) -> ResultCast:
	var d := ResultFixtures.data(kind, 0 if col == -2 else col)
	var c := ResultCast.new()
	c.setup(d, skin if skin != null else _skin())
	return c


## 手造的合成輸入，不是遊玩紀錄（純函式 balloon_row／名牌測試用）
func _rd(gauge: float, norma: float, crown: String) -> ResultData:
	var d := ResultData.new()
	d.gauge = gauge
	d.norma = norma
	d.crown = crown
	return d


func _of(items: Array[Dictionary], part: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("tex") and it["tex"] is String and str(it["tex"]).contains(part):
			out.append(it)
	return out


func _charas(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("tex") and it["tex"] is Texture2D:
			out.append(it)
	return out


func _texts(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it.has("text"):
			out.append(it)
	return out


## 角色的清單項目 → [動作名, 第幾張]（dst 的 y 扣掉 (538, 位置) 的基準再除 0.75 ＝ k＋動作基準）
func _chara_of(it: Dictionary, pos := Vector2(-70, 538), sc := 0.75) -> Array:
	var off := ((it["dst"] as Rect2).position - pos) / sc
	var k := roundi(off.x)
	var base := roundi(off.y) - k
	for m: String in BASE:
		if BASE[m] == base:
			return [m, k]
	return ["?%d" % base, k]


# ---- chara_phase ----

func test_chara_phase_clear() -> void:
	var a := ResultCast.chara_phase(true, 100.0, MS)
	assert_eq(a["motion"], "result_loop")
	assert_almost_eq(float(a["t"]), 100.0 / 60.0, 1e-6)
	assert_almost_eq(float(a["dur"]), 0.5, 1e-9)
	assert_false(a["once"])
	var b := ResultCast.chara_phase(true, 209.0, MS)
	assert_eq(b["motion"], "result_clear_loop")
	assert_almost_eq(float(b["t"]), 0.0, 1e-9)
	assert_almost_eq(float(b["dur"]), 0.7, 1e-9)
	assert_eq(ResultCast.chara_phase(true, 208.9, MS)["motion"], "result_loop", "209 之前還是 result_loop")
	var c := ResultCast.chara_phase(true, 251.0, MS)
	assert_eq(c["motion"], "result_clear_loop")
	assert_almost_eq(float(c["t"]), 0.7, 1e-6, "整圈 42 幀之後 t＝0.7（取格由 index_at 對 dur 取餘）")


func test_chara_phase_clear_boundary_survives_float_error() -> void:
	# set_frame 來回可能把 209 算成 208.99999：仍算已換動作（同 FxComponent.anim_frame 的 1e-3）
	assert_eq(ResultCast.chara_phase(true, 208.99999, MS)["motion"], "result_clear_loop")
	assert_almost_eq(float(ResultCast.chara_phase(true, 208.99999, MS)["t"]), 0.0, 1e-9, "t 夾在 0")


func test_chara_phase_fail() -> void:
	assert_eq(ResultCast.chara_phase(false, 135.0, MS)["motion"], "result_loop")
	# 136 才換 failed_in，但格從 133.7 起算 → 136 的 t＝2.3/60
	var a := ResultCast.chara_phase(false, 136.0, MS)
	assert_eq(a["motion"], "result_failed_in")
	assert_almost_eq(float(a["t"]), 2.3 / 60.0, 1e-6)
	assert_almost_eq(float(a["dur"]), 0.2, 1e-9)
	assert_true(a["once"])
	var b := ResultCast.chara_phase(false, 145.0, MS)
	assert_eq(b["motion"], "result_failed_in")
	assert_almost_eq(float(b["t"]), 11.3 / 60.0, 1e-6)
	# 200ms＝12 幀 → 133.7＋12＝145.7 接 failed_loop
	assert_eq(ResultCast.chara_phase(false, 145.6, MS)["motion"], "result_failed_in")
	var c := ResultCast.chara_phase(false, 146.0, MS)
	assert_eq(c["motion"], "result_failed_loop")
	assert_almost_eq(float(c["t"]), 0.3 / 60.0, 1e-6)
	assert_almost_eq(float(c["dur"]), 0.5, 1e-9)
	assert_false(c["once"])
	assert_almost_eq(float(ResultCast.chara_phase(false, 175.7, MS)["t"]), 0.5, 1e-6)


func test_chara_phase_fail_in_length_follows_config() -> void:
	# failed_in 400ms＝24 幀 → 133.7＋24＝157.7 才接 failed_loop（結束點不是寫死的 145.7）
	var ms := {"loop": 500, "clear": 700, "failed_in": 400, "failed_loop": 500}
	assert_eq(ResultCast.chara_phase(false, 157.6, ms)["motion"], "result_failed_in")
	assert_eq(ResultCast.chara_phase(false, 157.7, ms)["motion"], "result_failed_loop")


func test_chara_phase_before_r0() -> void:
	for cleared in [true, false]:
		var p := ResultCast.chara_phase(cleared, -5.0, MS)
		assert_eq(p["motion"], "result_loop")
		assert_almost_eq(float(p["t"]), 0.0, 1e-9)


# ---- balloon_row／balloon_scale ----

func test_balloon_row() -> void:
	assert_eq(ResultCast.balloon_row(_rd(100.0, 80.0, "clear")), 0, "滿魂＝粉")
	assert_eq(ResultCast.balloon_row(_rd(100.0, 80.0, "perfect")), 0)
	assert_eq(ResultCast.balloon_row(_rd(85.0, 80.0, "clear")), 1, "過關未滿＝黃")
	assert_eq(ResultCast.balloon_row(_rd(60.0, 80.0, "")), 2, "失敗、魂槽 ≥ 過關線一半＝藍")
	assert_eq(ResultCast.balloon_row(_rd(40.0, 80.0, "")), 2, "剛好一半算藍")
	assert_eq(ResultCast.balloon_row(_rd(39.9, 80.0, "")), 3, "更低＝灰")


func test_balloon_scale_table() -> void:
	# s 0.58 0.82 0.98 1.10 1.17 1.20 1.18 1.13 1.03 1.00；alpha（正規化後）0.10 0.40 0.67 0.78 0.87 0.88 0.88 0.90 0.95 1.0
	var s := [0.58, 0.82, 0.98, 1.10, 1.17, 1.20, 1.18, 1.13, 1.03, 1.0]
	var a := [0.10, 0.40, 0.67, 0.78, 0.87, 0.88, 0.88, 0.90, 0.95, 1.0]
	for k in 10:
		var v := ResultCast.balloon_scale(float(k))
		assert_almost_eq(v.x, s[k], 1e-6, "s k=%d" % k)
		assert_almost_eq(v.y, a[k], 1e-6, "alpha k=%d" % k)
	assert_eq(ResultCast.balloon_scale(50.0), Vector2(1.0, 1.0))
	assert_eq(ResultCast.balloon_scale(9.0), Vector2(1.0, 1.0))
	assert_eq(ResultCast.balloon_scale(-1.0).y, 0.0, "k<0 不畫")
	assert_eq(ResultCast.balloon_scale(-0.5).y, 0.0)


func test_balloon_scale_holds_within_a_frame() -> void:
	# 一幀內的小數取該幀的格（含 1e-3 的容許：k＝4.99999 算第 5 格）
	assert_almost_eq(ResultCast.balloon_scale(4.5).x, 1.17, 1e-6)
	assert_almost_eq(ResultCast.balloon_scale(4.99999).x, 1.20, 1e-6)
	assert_almost_eq(ResultCast.balloon_scale(-0.00001).y, 0.10, 1e-6, "−1e-5 算第 0 格")


# ---- 對話框 ----

func test_balloon_clear_at_peak() -> void:
	var items := _cast("clear", null, 2).draw_list(215.0)
	var box := _of(items, "Speech_Balloon.png")
	var txt := _of(items, "Speech_Balloon_Text.png")
	assert_eq(box.size(), 1)
	assert_eq(txt.size(), 1)
	for it in [box[0], txt[0]]:
		assert_almost_eq((it["dst"] as Rect2).get_center().x, 654.0, 1e-3)
		assert_almost_eq((it["dst"] as Rect2).get_center().y, 788.5, 1e-3)
	assert_almost_eq((box[0]["dst"] as Rect2).size.x, 536.0 * 1.2, 1e-3)
	assert_almost_eq((box[0]["dst"] as Rect2).size.y, 350.0 * 1.2, 1e-3)
	assert_almost_eq((txt[0]["dst"] as Rect2).size.x, 536.0 * 1.2, 1e-3, "字跟框同大小同位置")
	assert_almost_eq((txt[0]["dst"] as Rect2).size.y, 350.0 * 1.2, 1e-3)
	assert_almost_eq((box[0]["mod"] as Color).a, 0.88, 1e-6)
	assert_almost_eq((txt[0]["mod"] as Color).a, 0.88, 1e-6)


func test_balloon_cell_is_row_and_col() -> void:
	# fc 局：過關（crown＝fc）且 gauge＝100 → 第 0 列（balloon_row：過關且 gauge ≥ 100）；balloon_col 2。框 1 欄 × 4 列（格 6×2）；字 3 欄 × 4 列（格 6×2）
	var items := _cast("fc", null, 2).draw_list(230.0)
	assert_eq(_of(items, "Speech_Balloon.png")[0]["src"], Rect2(0, 0, 6, 2))
	assert_eq(_of(items, "Speech_Balloon_Text.png")[0]["src"], Rect2(12, 0, 6, 2))
	# fail 局：失敗（crown＝""）、gauge 49.14 ≥ norma 80 × 0.5＝40 → 第 2 列；balloon_col 1
	var f := _cast("fail", null, 1).draw_list(160.0)
	assert_eq(_of(f, "Speech_Balloon.png")[0]["src"], Rect2(0, 4, 6, 2))
	assert_eq(_of(f, "Speech_Balloon_Text.png")[0]["src"], Rect2(6, 4, 6, 2))


func test_balloon_fail_starts_at_135() -> void:
	var c := _cast("fail", null, 0)
	assert_eq(_of(c.draw_list(134.0), "Speech_Balloon").size(), 0, "135 之前不畫")
	var k2 := _of(c.draw_list(137.0), "Speech_Balloon.png")[0]
	assert_almost_eq((k2["dst"] as Rect2).size.x, 536.0 * 0.98, 1e-3, "f=137＝k 2＝0.98")
	assert_almost_eq((k2["mod"] as Color).a, 0.67, 1e-6)
	var k0 := _of(c.draw_list(135.0), "Speech_Balloon.png")[0]
	assert_almost_eq((k0["dst"] as Rect2).size.x, 536.0 * 0.58, 1e-3)


func test_balloon_clear_starts_at_210() -> void:
	var c := _cast("clear", null, 0)
	assert_eq(_of(c.draw_list(209.0), "Speech_Balloon").size(), 0)
	assert_eq(_of(c.draw_list(210.0), "Speech_Balloon.png").size(), 1)
	assert_almost_eq((_of(c.draw_list(210.0), "Speech_Balloon.png")[0]["dst"] as Rect2).size.x, 536.0 * 0.58, 1e-3)


func test_balloon_col_random_is_fixed_per_object() -> void:
	var seen := {}
	for i in 40:
		var c := _cast("clear", null, -1)
		var a := _of(c.draw_list(230.0), "Speech_Balloon_Text.png")[0]["src"] as Rect2
		var b := _of(c.draw_list(231.0), "Speech_Balloon_Text.png")[0]["src"] as Rect2
		var col := roundi(a.position.x / 6.0)
		assert_between(col, 0, 2)
		assert_eq(a, b, "同一個物件每次 draw_list 欄都一樣")
		assert_eq(c.draw_list(230.0), c.draw_list(230.0), "純函式")
		seen[col] = true
	assert_gt(seen.size(), 1, "隨機：40 個物件不會全落在同一欄")


func test_balloon_skips_missing_art() -> void:
	var sizes := _tree.sizes.duplicate()
	sizes.erase(BALLOON_TEXT)
	var s := FakeSkin.new(sizes)
	s.root = _tree.root
	var items := _cast("clear", s, 0).draw_list(230.0)
	assert_eq(_of(items, "Speech_Balloon.png").size(), 1, "框照畫")
	assert_eq(_of(items, "Speech_Balloon_Text.png").size(), 0, "字不在就不畫")
	sizes.erase(BALLOON)
	var s2 := FakeSkin.new(sizes)
	s2.root = _tree.root
	assert_eq(_of(_cast("clear", s2, 0).draw_list(230.0), "Speech_Balloon").size(), 0)


# ---- 角色 ----

func test_chara_position_and_cell() -> void:
	_tree.config(CHARA, {"resultX": [-70, 1410], "resultY": [538, 538], "resultScale": 0.75,
			"resultLoopTime": 500, "resultClearLoopTime": 700, "resultFailedInTime": 200, "resultFailedLoopTime": 500})
	var items := _charas(_cast("clear").draw_list(104.0))
	assert_eq(items.size(), 1)
	# 10 張、整圈 0.5 秒、隔 3 張留 1 張：f=104 → t＝1.7333 → 取第 4 張 → 留的是第 3 張（塊在 (3,3)）
	var it := items[0]
	assert_eq((it["dst"] as Rect2).position, Vector2(-70, 538) + Vector2(3, 3) * 0.75)
	assert_eq((it["dst"] as Rect2).size, Vector2(2, 2) * 0.75, "大小＝該格貼圖 × 0.75（裁後）")
	assert_eq(it["fx"], "chara_tint", "跟演奏畫面同一個換色開關（CharaTint.FX）")
	assert_eq(it["fx"], CharaTint.FX)
	assert_false(it.has("blend"), "fx 不可與 blend 並用")
	assert_eq(_chara_of(it), ["result_loop", 3])


func test_chara_config_numbers_are_used() -> void:
	_tree.config(CHARA, {"resultX": [10, 99], "resultY": [20, 99], "resultScale": 0.5,
			"resultLoopTime": 1000, "resultClearLoopTime": 700, "resultFailedInTime": 200, "resultFailedLoopTime": 500})
	var it := _charas(_cast("clear").draw_list(104.0))[0]
	# 整圈 1.0 秒：t＝1.7333 → 取餘 0.7333 → 第 7 張 → 留第 6 張（塊在 (6,6)）
	assert_eq((it["dst"] as Rect2).position, Vector2(10, 20) + Vector2(6, 6) * 0.5)
	assert_eq((it["dst"] as Rect2).size, Vector2(2, 2) * 0.5)


func test_chara_config_scalar_y() -> void:
	# resultY 在測試用的皮膚是陣列：純數字也接
	_tree.config(CHARA, {"resultX": [10, 99], "resultY": 20, "resultScale": 0.5})
	var it := _charas(_cast("clear").draw_list(104.0))[0]
	assert_eq((it["dst"] as Rect2).position.y, 20.0 + 3 * 0.5)


func test_chara_without_config_uses_defaults() -> void:
	# 沒有 Config.json：−70／538／0.75 與 500／700／200／500
	var t := Aup2Tree.new()
	_build(t, BASE.keys(), null)
	var s := t.skin()
	var c := ResultCast.new()
	c.setup(_data("clear"), s)
	var items := _charas(c.draw_list(104.0))
	assert_eq(items.size(), 1)
	assert_eq((items[0]["dst"] as Rect2).position, Vector2(-70, 538) + Vector2(3, 3) * 0.75)
	# 過關 f=251：clear_loop 整圈 0.7 秒：t＝0.7 → 取餘 0 → 第 0 張
	var k0 := _charas(c.draw_list(251.0))[0]
	assert_eq(_chara_of(k0), ["result_clear_loop", 0])
	t.remove()


func test_chara_clear_switches_motion_at_209() -> void:
	var c := _cast("clear")
	assert_eq(_chara_of(_charas(c.draw_list(208.0))[0])[0], "result_loop")
	# f=212：t＝3/60＝0.05／0.7 × 10＝0.714 → 第 0 張
	assert_eq(_chara_of(_charas(c.draw_list(212.0))[0]), ["result_clear_loop", 0])
	# f=240：t＝31/60＝0.5167／0.7＝0.738 → 第 7 張 → 留第 6 張
	assert_eq(_chara_of(_charas(c.draw_list(240.0))[0]), ["result_clear_loop", 6])
	# f=0 前（黑蓋板下）也照畫第 0 張
	assert_eq(_chara_of(_charas(c.draw_list(-10.0))[0]), ["result_loop", 0])


func test_chara_fail_motions() -> void:
	var c := _cast("fail")
	assert_eq(_chara_of(_charas(c.draw_list(135.0))[0])[0], "result_loop")
	# 隔幀只留第 0、3、6、9 張（CharaMotion 的 every＝3）：第 i 張畫的是第 3·floor(i/3) 張
	# f=136：t＝2.3/60＝0.0383／0.2＝0.192 × 10 → 第 1 張 → 留第 0 張
	assert_eq(_chara_of(_charas(c.draw_list(136.0))[0]), ["result_failed_in", 0])
	# f=141：t＝7.3/60＝0.1217／0.2＝0.608 × 10 → 第 6 張（留下來的）（failed_in 從 133.7 起算）
	assert_eq(_chara_of(_charas(c.draw_list(141.0))[0]), ["result_failed_in", 6])
	# f=139：新原點 133.7 → t＝5.3/60／0.2×10＝4.42 → 第 4 張 → 留第 3 張；若原點是 136，就是 2.5 → 第 2 張 → 留第 0 張，上面 136／141 分不出
	assert_eq(_chara_of(_charas(c.draw_list(139.0))[0]), ["result_failed_in", 3])
	# f=145：t＝11.3/60 → 0.942 × 10 → 第 9 張（一次性，停在最後一格附近）
	assert_eq(_chara_of(_charas(c.draw_list(145.0))[0]), ["result_failed_in", 9])
	# f=146：t＝0.3/60／0.5 × 10＝0.06 → 第 0 張
	assert_eq(_chara_of(_charas(c.draw_list(146.0))[0]), ["result_failed_loop", 0])
	# f=158：t＝(158−145.7)/60＝0.205／0.5＝0.41 × 10 → 第 4 張 → 留第 3 張（隔幀 every＝3）
	assert_eq(_chara_of(_charas(c.draw_list(158.0))[0]), ["result_failed_loop", 3])
	# f=155：t＝9.3/60／0.5×10＝3.1 → 第 3 張；若 failed_loop 的原點還是 148（failed_in 從 136 起算）就是 2.33 → 第 2 張 → 留第 0 張
	assert_eq(_chara_of(_charas(c.draw_list(155.0))[0]), ["result_failed_loop", 3])


func test_chara_failed_in_does_not_wrap() -> void:
	# failed_in 是一次性：最後一幀（145.69，起點 133.7＋12）仍是最後一格，下一幀接 failed_loop 第 0 格，不會先繞回 failed_in 第 0 格
	var c := _cast("fail")
	var last := _chara_of(_charas(c.draw_list(145.69))[0])
	assert_eq(last, ["result_failed_in", 9])


func test_chara_failed_in_never_runs_past_its_duration() -> void:
	# 「不繞回」的真正條件：failed_in 這個動作出現的每一刻，t 都還沒到整段（到了就該已經換成 failed_loop）。掃 f 0..400、步長 0.05
	var seen := 0
	for step in 8000:
		var f := step * 0.05
		var p := ResultCast.chara_phase(false, f, MS)
		if p["motion"] == "result_failed_in":
			seen += 1
			assert_lt(float(p["t"]), float(p["dur"]), "f=%.2f：failed_in 的 t 不能 ≥ 整段" % f)
	assert_gt(seen, 100, "前提：掃到的 failed_in 不是空的（136–145.7 約 190 步）")


func test_chara_far_past_the_end_keeps_looping_with_a_valid_cell() -> void:
	# 時間線之外很久（f 遠大於終點）：過關接著 clear 循環、失敗接著 failed_loop 循環，格號取餘數、仍畫得出角色
	var far := {true: "result_clear_loop", false: "result_failed_loop"}
	for cleared: bool in [true, false]:
		var p := ResultCast.chara_phase(cleared, 100000.0, MS)
		assert_eq(p["motion"], far[cleared])
		var c := _cast("clear" if cleared else "fail")
		var items := _charas(c.draw_list(100000.0))
		assert_eq(items.size(), 1, "%s：f=100000 還畫得出角色（格號沒超出）" % far[cleared])
		if items.size() == 1:
			assert_eq(_chara_of(items[0])[0], far[cleared])


func test_chara_failed_in_shorter_than_the_switch_gap_starts_loop_at_136() -> void:
	# failed_in 整段比 133.7→136 的 2.3 幀還短（0 ms）：不能讓 failed_loop 的 t 從 133.7 起算（136 就已經是 2.3 幀進去），要從 136 起算
	var ms := {"loop": 500, "clear": 700, "failed_in": 0, "failed_loop": 500}
	var a := ResultCast.chara_phase(false, 136.0, ms)
	assert_eq(a["motion"], "result_failed_loop")
	assert_almost_eq(float(a["t"]), 0.0, 1e-9, "136 才露面、t 從 0 起")
	assert_almost_eq(float(ResultCast.chara_phase(false, 137.5, ms)["t"]), 1.5 / 60.0, 1e-6)


func test_chara_list_is_pure() -> void:
	var c := _cast("fail")
	var a := c.draw_list(150.0)
	c.draw_list(400.0)
	c.draw_list(20.0)
	assert_eq(c.draw_list(150.0), a, "同一個 f 回同樣內容")
	# 跳過＝時間直接跳到尾：一路播過去之後的 231 與一開始直接跳到 231 相同（同一個物件，沒有累加的狀態）
	var d := _cast("clear", null, 1)
	var jump := d.draw_list(231.0)
	for f in range(0, 232, 7):
		d.draw_list(float(f))
	assert_eq(d.draw_list(231.0), jump)


func test_chara_missing_motion_is_skipped() -> void:
	# 角色資料夾沒有 result_*：不畫角色，其餘（對話框、名牌）照畫
	var t := Aup2Tree.new()
	_build(t, ["normal"], {})
	var c := ResultCast.new()
	var s := t.skin()
	s.fonts[FONT] = _skin().fonts[FONT]
	c.setup(_data("clear"), s)
	var items := c.draw_list(230.0)
	assert_eq(_charas(items).size(), 0)
	assert_eq(_of(items, "Speech_Balloon.png").size(), 1)
	assert_eq(_of(items, "NamePlate_Base.png").size(), 2)
	t.remove()


func test_chara_missing_one_of_the_motions() -> void:
	# 過關但沒有 clear_loop：209 之後那個動作不畫（不退回別的動作）；之前照畫
	var t := Aup2Tree.new()
	_build(t, ["result_loop"], {})
	var c := ResultCast.new()
	c.setup(_data("clear"), t.skin())
	assert_eq(_charas(c.draw_list(100.0)).size(), 1)
	assert_eq(_charas(c.draw_list(230.0)).size(), 0)
	t.remove()


func test_chara_loads_only_what_the_result_needs() -> void:
	var s := _skin()
	_cast("clear", s)
	assert_not_null(s.cached_motion(CHARA + "/result_loop", 3))
	assert_not_null(s.cached_motion(CHARA + "/result_clear_loop", 3))
	assert_null(s.cached_motion(CHARA + "/result_failed_in", 3), "過關不載失敗的動作")
	assert_null(s.cached_motion(CHARA + "/result_failed_loop", 3))
	var s2 := _skin()
	_cast("fail", s2)
	assert_not_null(s2.cached_motion(CHARA + "/result_loop", 3))
	assert_not_null(s2.cached_motion(CHARA + "/result_failed_in", 3))
	assert_not_null(s2.cached_motion(CHARA + "/result_failed_loop", 3))
	assert_null(s2.cached_motion(CHARA + "/result_clear_loop", 3), "失敗不載過關的動作")


func test_chara_lite_png_draws_normal_first_cell_only() -> void:
	# 手機：lite_png 而且沒有 chara/01.DonChan/result 這一組的包 → 只畫 normal 第 0 格、不載 result_*
	var s := _skin()
	var c := ResultCast.new()
	c.lite_png = true
	c.setup(_data("clear"), s)
	for f in [10.0, 104.0, 230.0]:
		var items := _charas(c.draw_list(f))
		assert_eq(items.size(), 1, "f=%d" % f)
		assert_eq(_chara_of(items[0]), ["normal", 0])
	assert_null(s.cached_motion(CHARA + "/result_loop", 3))
	assert_null(s.cached_motion(CHARA + "/result_clear_loop", 3))
	assert_eq(_charas(c.draw_list(104.0))[0]["fx"], CharaTint.FX)


func test_no_skin_does_not_crash() -> void:
	var c := ResultCast.new()
	c.setup(_data("clear"), null)
	assert_eq(c.draw_list(230.0).size(), 0, "沒有皮膚：什麼都不畫、不崩潰")


# ---- 名牌／曲名／頁尾 ----

func test_nameplate_without_title_is_white_base_and_name() -> void:
	var items := _cast("clear", null, 0).draw_list(230.0)
	var base := _of(items, "NamePlate_Base.png")
	assert_eq(base.size(), 2)
	assert_eq(base[0]["src"], Rect2(0, 0, 338, 82), "白膠囊")
	assert_eq(base[0]["dst"], Rect2(37, 933, 338, 82), "縮放 1.0")
	assert_eq(base[1]["src"], Rect2(0, 82, 82, 82), "1P 圓")
	assert_eq(base[1]["dst"], Rect2(37, 934, 82, 82))
	assert_eq(_of(items, "Plates/00/Base.png").size(), 0, "沒有稱號：不畫金條")
	var texts := _texts(items)
	# 字的位置與演奏畫面同一組參數（名牌原點＋NAME_ONLY_AT，置中框 300）
	var name_pos := Vector2(37, 933) + FxTaikoPanel.NAME_ONLY_AT - Vector2(150, 0)
	var names := texts.filter(func(t: Dictionary) -> bool: return t["pos"] == name_pos)
	assert_eq(names.size(), 1, "名牌的字（data/player.json 的預設值）：只有名字")
	assert_eq(names[0]["text"], "Player")
	assert_eq(names[0]["size"], 24)
	assert_eq(names[0]["color"], Color.BLACK)


func test_nameplate_with_title_draws_plate_and_two_rows() -> void:
	# 有稱號時的輸出維持改版前的樣子：白膠囊、金條、1P 圓、名字＋稱號兩行（數字寫死）
	var c := ResultCast.new()
	c.setup(_rd(50.0, 80.0, ""), _skin())
	c._plate_texts = FxTaikoPanel.nameplate_texts(Vector2(37, 933), {"name": "Aki", "title": "Tester"})
	var items := c.draw_list(230.0)
	var base := _of(items, "NamePlate_Base.png")
	assert_eq(base.size(), 2)
	assert_eq(base[0]["src"], Rect2(0, 0, 338, 82), "白膠囊")
	assert_eq(base[0]["dst"], Rect2(37, 933, 338, 82))
	assert_eq(base[1]["src"], Rect2(0, 82, 82, 82), "1P 圓")
	assert_eq(base[1]["dst"], Rect2(37, 934, 82, 82))
	var plate := _of(items, "Plates/00/Base.png")
	assert_eq(plate.size(), 1, "有稱號：畫金條")
	assert_eq(plate[0]["dst"], Rect2(37, 933, 338, 41))
	var rows := _texts(items).filter(func(t: Dictionary) -> bool: return t["text"] == "Aki" or t["text"] == "Tester")
	assert_eq(rows.size(), 2)
	assert_eq(rows[0]["pos"], Vector2(79.5, 963), "名字：原點＋(192.5−150, 30)")
	assert_eq(rows[1]["pos"], Vector2(78, 995), "稱號：原點＋(191−150, 62)")
	assert_eq([rows[0]["size"], rows[0]["color"]], [24, Color.BLACK])
	assert_eq([rows[1]["size"], rows[1]["color"], int(rows[1]["outline"])], [24, Color.WHITE, 12])


func test_nameplate_needs_the_base() -> void:
	var sizes := _tree.sizes.duplicate()
	sizes.erase(NP_BASE)
	var s := FakeSkin.new(sizes)
	s.root = _tree.root
	s.fonts = _skin().fonts
	var items := _cast("clear", s, 0).draw_list(230.0)
	assert_eq(_of(items, "NamePlate").size(), 0, "底圖缺＝整個名牌不畫（同演奏畫面）")
	assert_eq(_texts(items).filter(func(t: Dictionary) -> bool: return t["text"] == "Player").size(), 0, "字不浮在畫面上")


func test_title_and_footer_are_centered() -> void:
	var items := _cast("clear", null, 0).draw_list(230.0)
	var want_title := _data("clear").title  # 畫出的曲名＝成績資料的 title
	var title: Array[Dictionary] = []
	var foot: Array[Dictionary] = []
	for t in _texts(items):
		if t["text"] == want_title:
			title.append(t)
		elif t["text"] == "フリープレイ":
			foot.append(t)
	assert_eq(title.size(), 1)
	assert_eq(foot.size(), 1)
	for t in [title[0], foot[0]]:
		assert_eq(t["align"], HORIZONTAL_ALIGNMENT_CENTER)
		assert_almost_eq(float(t["pos"].x) + float(t["width"]) / 2.0, 959.5, 1e-3, "置中 x＝959.5")
		assert_gt(int(t["outline"]), 0, "白字黑邊")
		assert_eq(t["color"], Color.WHITE)
		assert_eq(t["outline_color"], Color.BLACK)
	assert_lt(float(title[0]["pos"].y), 150.0, "曲名在頁首")
	assert_gt(float(foot[0]["pos"].y), 1000.0, "頁尾在畫面最下")


func test_title_and_footer_font_size_spacing_outline_and_baseline_are_pinned() -> void:
	# 這幾個數字沒有東西會替它們喊停：釘死，要改就連測試一起改
	var items := _cast("clear", null, 0).draw_list(230.0)
	var want_title := _data("clear").title  # 畫出的曲名＝成績資料的 title；字級等是畫面常數，與曲名內容無關
	var title: Dictionary = _texts(items).filter(func(t: Dictionary) -> bool: return t["text"] == want_title)[0]
	var foot: Dictionary = _texts(items).filter(func(t: Dictionary) -> bool: return t["text"] == "フリープレイ")[0]
	assert_eq([title["size"], title["outline"], (title["pos"] as Vector2).y, (title["font"] as FontVariation).spacing_glyph], [55, 24, 122.0, -3], "曲名：字級／描邊／基線／字距")
	assert_eq([foot["size"], foot["outline"], (foot["pos"] as Vector2).y, (foot["font"] as FontVariation).spacing_glyph], [40, 21, 1071.0, -2], "頁尾：字級／描邊／基線／字距")
	assert_eq((title["font"] as FontVariation).opentype_features, {"palt": 1}, "palt")


func test_long_title_is_squeezed() -> void:
	var demo_title := _data("clear").title  # 示範曲的曲名（Ice Cream Truck，短）：下面「短曲名不壓」用
	var d := ResultFixtures.synth("clear", {"title": "あ".repeat(60)})  # 合成輸入：只覆寫曲名
	var c := ResultCast.new()
	c.setup(d, _skin())
	var title := _texts(c.draw_list(230.0)).filter(func(t: Dictionary) -> bool: return t["text"] == d.title)
	assert_eq(title.size(), 1)
	assert_lt(float(title[0]["scale_x"]), 1.0, "超過上限就橫向壓扁")
	assert_eq(title[0]["pivot"], Vector2(959.5, float(title[0]["pos"].y)), "以置中 x 與基線為軸")
	var short := _texts(_cast("clear", null, 0).draw_list(230.0)).filter(func(t: Dictionary) -> bool: return t["text"] == demo_title)
	assert_eq(short.size(), 1, "前提：短曲名有畫出來（否則下面「不壓」是恆真）")
	assert_false(short[0].has("scale_x"), "短曲名不壓")


## 很長的曲名：不帶 width（帶了 Godot 會在套 scale_x 之前就把超過框寬的字串修剪成「…」），整串壓扁到上限寬、中心 x 不變
func test_very_long_title_is_not_trimmed_by_engine_and_squeezed_to_cap() -> void:
	var d := ResultFixtures.synth("clear", {"title": "あ".repeat(80)})  # 合成輸入：只覆寫曲名
	var c := ResultCast.new()
	c.setup(d, _skin())
	var title := _texts(c.draw_list(230.0)).filter(func(t: Dictionary) -> bool: return t["text"] == d.title)
	assert_eq(title.size(), 1, "字串完整、沒被改")
	if title.size() != 1:
		return
	var t: Dictionary = title[0]
	var w: float = (t["font"] as Font).get_string_size(d.title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(t["size"])).x
	assert_gt(w, 1600.0, "前提：比原本的框（1600）寬")
	assert_false(t.has("width"), "不帶 width：引擎不修剪")
	assert_almost_eq(w * float(t["scale_x"]), 960.0, 0.01, "壓到上限寬 960")
	assert_almost_eq(float(t["pos"].x) + w / 2.0, 959.5, 1e-3, "壓扁前的中心 x＝959.5")
	assert_eq(t["pivot"], Vector2(959.5, float(t["pos"].y)), "以置中 x 與基線為軸 → 壓扁後中心不動")


func test_layer_order() -> void:
	var items := _cast("clear", null, 0).draw_list(230.0)
	var idx := func(pred: Callable) -> int:
		for i in items.size():
			if pred.call(items[i]):
				return i
		return -1
	var chara: int = idx.call(func(it: Dictionary) -> bool: return it.has("tex") and it["tex"] is Texture2D)
	var box: int = idx.call(func(it: Dictionary) -> bool: return it.has("tex") and str(it["tex"]) == BALLOON)
	var box_text: int = idx.call(func(it: Dictionary) -> bool: return it.has("tex") and str(it["tex"]) == BALLOON_TEXT)
	var np: int = idx.call(func(it: Dictionary) -> bool: return it.has("tex") and str(it["tex"]) == NP_BASE)
	var np_text: int = idx.call(func(it: Dictionary) -> bool: return it.get("text", "") == "Player")
	var want_title := _data("clear").title
	var title: int = idx.call(func(it: Dictionary) -> bool: return it.get("text", "") == want_title)
	var foot: int = idx.call(func(it: Dictionary) -> bool: return it.get("text", "") == "フリープレイ")
	assert_true(chara >= 0 and chara < box, "角色 → 對話框")
	assert_true(box < box_text and box_text < np, "對話框 → 對話框的字 → 名牌")
	assert_true(np < np_text and np_text < title, "名牌（含字）→ 曲名")
	assert_true(title < foot, "曲名 → 頁尾")


func test_textures_are_skin_paths() -> void:
	var c := _cast("clear")
	var t := c.textures()
	for p in [BALLOON, BALLOON_TEXT, NP_BASE, NP_PLATE]:
		assert_true(t.has(p), p)


func test_don_setting_skips_tint_katsu_keeps_it() -> void:
	_write_settings({"chara": "don"})
	var items := _charas(_cast("clear").draw_list(104.0))
	assert_eq(items.size(), 1, "前提：一筆咚醬")
	assert_eq(items[0].get("fx", ""), "", "chara=don → 不換色")
	_write_settings({"chara": "katsu"})
	items = _charas(_cast("clear").draw_list(104.0))
	assert_eq(items[0].get("fx", ""), CharaTint.FX)
