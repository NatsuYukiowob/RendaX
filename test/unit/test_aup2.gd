extends GutTest
## Anime.aup2 解譯器。fixture 是手寫的小檔（test/fixtures/aup2/），不是皮膚原檔。
##
## 各項語意的依據（AviUtl2 本體附的 aviutl2.txt／lua.txt／preset.params，v2.1.17；皮膚原檔＝測試用的皮膚的 92 個 aup2）：
## - 座標原點＝場景中心，Y 向下：皮膚原檔 Background/Lower/Normal/*/0 的 1920×540 圖放在 1920×540 場景的 X=0,Y=0
##   剛好填滿場景；Upper 的 1920×276 圖同理。AviUtl2 文件沒有明寫原點。
## - 透明度：0＝不透明、100＝全透明。皮膚原檔 Background/Lower/Normal/4/0：第 0 層底圖 透明度=0 是整張不透明的底，
##   第 1 層 100→0→100 淡入淡出；若 0 是全透明，底圖就永遠看不到。（lua.txt 的 obj.alpha 是「不透明度」，另一個量）
## - 直線移動：第 f 格的值＝起值＋(迄值−起值)×(f−起)/(迄−起)，迄格就等於迄值。皮膚原檔 Background/Lower/Normal/4/1
##   的櫻花瓣把一條軌跡切成相連的物件（[0] 0..14 格、[1] 15..41 格），用這個分母時第 14→15 格的位移
##   （Y +6.64）跟前後每格的速度（6.2、5.4）連續；分母若是 (迄−起+1)，接縫會跳兩格的量。AviUtl2 文件沒有明寫。
## - 直線移動(時間制御)：「|」後四個數是 preset.params 的 (vx0,vy0,vx1,vy1)＝開始點與終了點的
##   時間／值變化速度（x＝時間、y＝值；加速移動=0.5,0,0,0、減速移動=0,0,0.5,0），沒寫或全 0 是等速。
##   直接當三次貝茲控制點 P1=(vx0,vy0)、P2=(1−vx1,1−vy1)：方向由預設集推，倍率（直接當控制點 vs Hermite 切線 ÷3）
##   文件沒寫，採直接當控制點。
## - グループ制御：aviutl2.txt「下位のレイヤーにあるグループ制御の対象オブジェクトの描画座標…を調整」「対象レイヤー数で
##   下位のレイヤー範囲を指定」。対象レイヤー数=0＝下面全部：皮膚原檔 Background/Upper/1/Normal_1P/1 的群組是 0，
##   底下三層櫻花只有在「0＝全部」時才會動。多層群組疊加：lua.txt 的 getoption("group_info",index)「上位の影響している
##   グループ制御」可有多個；上面的烏賊就是兩層群組（Y 跳、X 走）疊起來。
## - グループ制御的拡大率：文件寫「X / Y のみ」，但 Upper/5/Clear_1P/7 的星星（群組拡大率 50→150）
##   實際有套用。子物件的位置與尺寸都乘上群組拡大率（AviUtl 群組當父座標系）。
## - 合成順序：layer 數字大的畫在上面（Lower/Normal/4/0 的淡入圖在第 1 層、底圖在第 0 層）。
## - 物件只在 frame=起,迄（含兩端）出現：單格物件寫成 frame=29,29（Lower/Clear/0/0）。
## - Z軸回転：度，**順時針為正**（Y 向下的畫面座標），繞 (X,Y) 轉。例：Upper/5/Normal_1P/3 的鯛魚
##   （Z軸回転 0→−55、−56→−130）。
## - 中心X/中心Y：圖往 −中心×拡大率 的方向移，(X,Y) 不動、也是旋轉中心（AviUtl1 的習慣）。**沒有文件可依**
##   （非 0 的只有 Dancer/2/0/In 的 中心Y=315）。
## - 合成モード：通常→""、加算→"add"、乗算→"mul"（文件「通常、加算、乗算のみ」）。原檔全是通常。
## - 反転：上下・左右只翻圖（dst 高／寬取負、位置不動，Godot 實測負尺寸的 dst 會就地翻轉）。

const FIX := "res://test/fixtures/aup2/"
## 皮膚原檔本身就引用了不存在的圖（測試用的皮膚，2026-11-13 查過）：draw_list 會略過這幾筆。
## coins.png 只在 Lower/Clear/0/0 的第 29 格出現一格；left/Right.png 是舞者 Loop 的物件。
const KNOWN_MISSING := [
	"Background/Lower/Clear/0/0/coins.png",
	"Dancer/0/0/Loop/left.png", "Dancer/0/0/Loop/Right.png",
	"Dancer/0/1/Loop/left.png", "Dancer/0/1/Loop/Right.png",
	"Dancer/0/3/Loop/left.png", "Dancer/0/3/Loop/Right.png",
	"Dancer/0/4/Loop/left.png", "Dancer/0/4/Loop/Right.png",
]


## test_unreadable_image_warns_once_and_retries_other_dir 的暫存目錄；after_each 一律清掉（斷言失敗或腳本錯誤中斷都一樣）
var _tmp_dir := OS.get_user_data_dir().path_join("test_aup2_sizes")


func after_each() -> void:
	if DirAccess.dir_exists_absolute(_tmp_dir):
		for f in DirAccess.get_files_at(_tmp_dir):
			DirAccess.remove_absolute(_tmp_dir.path_join(f))
		DirAccess.remove_absolute(_tmp_dir)


func _scene(name: String) -> Aup2Scene:
	var s := Aup2.load_file(FIX + name)
	s.image_sizes = {"a.png": Vector2(100, 50), "b.png": Vector2(40, 20)}
	return s


func _only(items: Array[Dictionary]) -> Dictionary:
	assert_eq(items.size(), 1, "應該剛好一筆")
	return items[0] if items.size() > 0 else {}


func test_parse_scene_header() -> void:
	var s := _scene("static.aup2")
	assert_eq(s.width, 1920)
	assert_eq(s.height, 276)
	assert_eq(s.rate, 60)
	assert_eq(s.length, 10, "frame=0,9 → 最後一格 9＋1")
	assert_eq(s.warnings.size(), 0)


func test_missing_file_is_empty_scene() -> void:
	var s := Aup2.load_file(FIX + "nope.aup2")
	assert_eq(s.length, 0)
	assert_eq(s.draw_list(0, "x").size(), 0)


func test_static_image_position() -> void:
	# 原點在場景中心（依據見檔頭）：100×50 的圖在 1920×276 場景 X=0,Y=0 → dst 中心 (960,138)
	var it := _only(_scene("static.aup2").draw_list(0, "Bg/5"))
	assert_eq(it["tex"], "Bg/5/a.png", "只取原檔路徑的檔名，接在 base_dir 後")
	assert_eq(it["dst"], Rect2(910, 113, 100, 50))
	assert_eq(it["src"], Rect2(0, 0, 100, 50))
	assert_eq(it["mod"], Color(1, 1, 1, 1))
	assert_eq(it["rot"], 0.0)
	assert_eq(it["pivot"], Vector2(960, 138))
	assert_eq(it["blend"], "")


func test_linear_move_midpoint() -> void:
	var s := _scene("motion.aup2")
	var at5: Dictionary = s.draw_list(5, "d")[0]
	assert_almost_eq((at5["dst"] as Rect2).get_center().x, 960.0 + 50.0, 0.001, "0→100、0..10 格的第 5 格")
	var at10: Dictionary = s.draw_list(10, "d")[0]
	assert_almost_eq((at10["dst"] as Rect2).get_center().x, 960.0 + 100.0, 0.001, "迄格等於迄值")


func test_time_control_endpoints() -> void:
	var s := _scene("motion.aup2")
	var xs: Array[float] = []
	for f in 11:
		var items := s.draw_list(f, "d")
		xs.append((items[1]["dst"] as Rect2).get_center().x - 960.0)
	assert_almost_eq(xs[0], 0.0, 0.001, "起格＝起值")
	assert_almost_eq(xs[10], 100.0, 0.001, "迄格＝迄值")
	for f in range(1, 11):
		assert_gt(xs[f], xs[f - 1], "第 %d 格要比前一格大（單調）" % f)
	# 曲線真的有套上：P1=(0.418,0.574)、P2=(0.737,1) 是先快後慢，中點不是 50
	assert_almost_eq(xs[5], 65.067, 0.01, "貝茲時間曲線在第 5 格的值（python 二分法算的）")


func test_scale_and_opacity() -> void:
	var items := _scene("scale_opacity.aup2").draw_list(0, "d")
	assert_eq(items.size(), 2)
	var half: Dictionary = items[0]
	assert_eq((half["dst"] as Rect2).size, Vector2(50, 25), "拡大率 50 → 尺寸減半")
	assert_eq((half["dst"] as Rect2).get_center(), Vector2(960, 540), "以中心縮放")
	assert_almost_eq((half["mod"] as Color).a, 0.75, 0.0001, "透明度 25 → 不透明度 0.75（0＝不透明，依據見檔頭）")
	var narrow: Dictionary = items[1]
	assert_eq((narrow["dst"] as Rect2).size, Vector2(50, 50), "拡大率效果 X=50 只縮橫向")


func test_group_control_offsets_children() -> void:
	var s := _scene("group.aup2")
	var items := s.draw_list(0, "d")
	assert_eq(items.size(), 4, "群組本身不畫")
	var cx: Array[float] = []
	for it in items:
		cx.append((it["dst"] as Rect2).get_center().x - 960.0)
	assert_eq(cx[0], 100.0, "第 2 層在第 1 層群組（対象レイヤー数 1）之內")
	assert_eq((items[0]["dst"] as Rect2).get_center().y - 540.0, 20.0)
	assert_eq(cx[1], 0.0, "第 3 層超出対象レイヤー数，不受影響")
	assert_eq(cx[2], -43.0, "第 6 層：第 4 層（0＝下面全部）-50 ＋ 第 5 層 +7")
	assert_eq(cx[3], -50.0, "第 7 層：只在第 4 層群組之內")
	var later := s.draw_list(5, "d")
	assert_eq((later[0]["dst"] as Rect2).get_center().x - 960.0, 0.0, "群組只在自己的 frame 範圍內作用")


func test_group_scale_scales_children() -> void:
	# 群組是子物件的父座標系：位置＝子位置×群組拡大率＋群組位置，尺寸也乘拡大率（依據見檔頭）
	var s := _scene("group_scale.aup2")
	var it := _only(s.draw_list(0, "d"))
	assert_eq((it["dst"] as Rect2).get_center().x - 960.0, 120.0, "40×0.5＋100")
	assert_eq((it["dst"] as Rect2).size, Vector2(50, 25))
	var end := _only(s.draw_list(10, "d"))
	assert_eq((end["dst"] as Rect2).get_center().x - 960.0, 160.0, "第 10 格拡大率 150：40×1.5＋100")
	assert_eq((end["dst"] as Rect2).size, Vector2(150, 75))


func test_rotation_static_and_animated() -> void:
	# 順時針為正、繞 (X,Y) 轉（依據見檔頭）
	var s := _scene("rotate.aup2")
	var items := s.draw_list(5, "d")
	assert_eq(items.size(), 2)
	for it in items:
		assert_eq(it["pivot"], Vector2(1060, 540), "旋轉中心是物件位置 X=100")
		assert_eq(it["dst"], Rect2(1010, 515, 100, 50), "旋轉不改 dst，由 rot＋pivot 表示")
	assert_almost_eq(float(items[0]["rot"]), deg_to_rad(30.0), 1e-6, "靜態 30 度 → 弧度、正號")
	assert_almost_eq(float(items[1]["rot"]), deg_to_rad(45.0), 1e-6, "0→90、0..10 格的第 5 格")
	assert_almost_eq(float(s.draw_list(10, "d")[1]["rot"]), PI / 2.0, 1e-6, "迄格 90 度")


func test_center_offset_around_pivot() -> void:
	# 中心X=10、中心Y=20、拡大率 200：圖往左上移 (20,40)，(X,Y)＝(0,0) 仍是旋轉中心（依據見檔頭：沒有權威，照 AviUtl1）
	var it := _only(_scene("center.aup2").draw_list(0, "d"))
	assert_eq(it["pivot"], Vector2(960, 540))
	assert_eq(it["dst"], Rect2(960 - 20 - 100, 540 - 40 - 50, 200, 100))
	assert_almost_eq(float(it["rot"]), PI / 2.0, 1e-6)


func test_blend_modes() -> void:
	var items := _scene("blend.aup2").draw_list(0, "d")
	assert_eq(items.map(func(it: Dictionary) -> String: return it["blend"]), ["add", "mul", ""],
			"加算→add、乗算→mul、通常→空字串（依 layer 順序）")


func test_flip_vertical() -> void:
	var it := _only(_scene("flip_v.aup2").draw_list(0, "d"))
	assert_eq(it["dst"], Rect2(910, 515, 100, -50), "上下反転=1 → dst 高度取負、位置不動")
	assert_eq(it["pivot"], Vector2(960, 540))


func test_unreadable_image_warns_once_and_retries_other_dir() -> void:
	# 量不到尺寸：記一筆 warning（寫完整路徑），同一路徑不重複記；換一個 base_dir 要重試，成功才記住
	var dir := _tmp_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var img := Image.create_empty(100, 50, false, Image.FORMAT_RGBA8)
	img.save_png(dir.path_join("a.png"))
	var s := Aup2.load_file(FIX + "static.aup2")  # fixture 目錄裡沒有 PNG → image_sizes 是空的
	assert_eq(s.warnings.size(), 0)
	var bad := dir.path_join("nope")
	assert_eq(s.draw_list(0, bad).size(), 0, "讀不到圖 → 不畫")
	assert_eq(s.warnings, PackedStringArray(["讀不到圖片尺寸：%s" % bad.path_join("a.png")]))
	s.draw_list(1, bad)
	assert_eq(s.warnings.size(), 1, "同一路徑只記一次")
	var good := s.draw_list(0, dir)
	assert_eq(good.size(), 1, "換成對的 base_dir 要畫得出來（失敗不能污染別的路徑）")
	assert_eq((good[0]["dst"] as Rect2).size, Vector2(100, 50))
	assert_eq(s.draw_list(0, bad).size(), 1, "成功量到的尺寸記住了，之後跟 base_dir 無關")


func test_disabled_group_control_is_no_group() -> void:
	var s := _scene("group_disabled.aup2")
	assert_eq(s.warnings.size(), 0, "停用的群組不是錯誤")
	var it := _only(s.draw_list(0, "d"))
	assert_eq((it["dst"] as Rect2).get_center(), Vector2(960, 540), "effect.disable=1 的グループ制御不位移下面的層")


func test_flip() -> void:
	# Godot 的 draw_texture_rect_region 遇到負寬的 dst 會左右翻轉、仍畫在 [x, x+|w|]（桌面實測），
	# 所以翻轉表示成 dst 寬度取負、位置不動；pivot 一律明寫，不靠 dst.get_center()
	var it := _only(_scene("flip.aup2").draw_list(0, "d"))
	var dst: Rect2 = it["dst"]
	assert_eq(dst.position, Vector2(910, 515))
	assert_eq(dst.size, Vector2(-100, 50), "左右反転=1 → dst 寬度取負")
	assert_eq(it["pivot"], Vector2(960, 540))


func test_frame_range_inclusive() -> void:
	var s := _scene("range.aup2")
	assert_eq(s.length, 6)
	for f in [2, 6]:
		assert_eq(s.draw_list(f, "d").size(), 0, "第 %d 格在 3..5 之外" % f)
	for f in [3, 4, 5]:
		assert_eq(s.draw_list(f, "d").size(), 1, "第 %d 格在 3..5 之內（含兩端）" % f)


func test_unknown_effect_skipped_with_warning() -> void:
	var s := _scene("unknown.aup2")
	assert_eq(s.warnings.size(), 2, "未支援的效果、未支援的移動方式各一筆：%s" % [s.warnings])
	var items := s.draw_list(0, "d")
	assert_eq(items.size(), 1, "有問題的物件整個跳過，其他照畫")
	assert_eq(items[0]["tex"], "d/b.png")


func test_hidden_layer_and_disabled_effect_ignored() -> void:
	var s := _scene("hidden.aup2")
	assert_eq(s.warnings.size(), 0)
	var it := _only(s.draw_list(0, "d"))
	assert_eq(it["tex"], "d/b.png", "[layer.0] hide=1 的層不畫")
	assert_eq((it["dst"] as Rect2).size, Vector2(40, 20), "effect.disable=1 的拡大率（X=0）不套用")


func test_clipping_crops_source() -> void:
	var items := _scene("clip.aup2").draw_list(0, "d")
	assert_eq(items.size(), 2)
	for it in items:
		assert_eq(it["src"], Rect2(0, 0, 70, 40), "右 30、下 10 從原圖裁掉")
	assert_eq(items[0]["dst"], Rect2(925, 520, 70, 40), "中心の位置を変更=1：裁完的圖以自己的中心對位")
	assert_eq(items[1]["dst"], Rect2(910, 515, 70, 40), "中心の位置を変更=0：留下的部分停在原處")


func test_real_skin_parses() -> void:
	var skin := OS.get_environment("TAIKO_REF_SKIN")
	if skin == "":
		pending("沒有設 TAIKO_REF_SKIN（參考皮膚資料夾；見 tools/local.env.example），略過")
		return
	var root := skin.path_join("Image/04.EnsoGame")
	if not DirAccess.dir_exists_absolute(root):
		pending("沒有皮膚（%s），略過" % root)
		return
	var files := _find_aup2(root)
	assert_eq(files.size(), 92, "測試用的皮膚有 92 個 aup2")
	var bad: Array[String] = []
	var drawn := 0
	for path in files:
		var s := Aup2.load_file(path)
		var dir := path.get_base_dir()
		if s.length <= 0 or s.width <= 0 or s.height <= 0 or s.rate != 60:
			bad.append("%s：場景資訊不對" % path)
		if not s.warnings.is_empty():
			bad.append("%s：%s" % [path, s.warnings])
		# 元件端傳的是相對皮膚根目錄的路徑：尺寸已由 load_file() 填好，筆數要跟絕對路徑一樣
		var rel_dir := dir.trim_prefix(skin + "/")
		if s.draw_list(0, rel_dir).size() != s.draw_list(0, dir).size():
			bad.append("%s：相對 base_dir 的筆數不同" % path)
		for it in s.draw_list(0, dir):
			drawn += 1
			if not FileAccess.file_exists(it["tex"]):
				bad.append("%s：缺圖 %s" % [path, it["tex"]])
		# 求值後的 warning 只能是已知缺圖（讀不到尺寸，路徑可能是絕對或相對皮膚根目錄）
		for w in s.warnings:
			var miss := w.trim_prefix("讀不到圖片尺寸：").trim_prefix(skin + "/").trim_prefix("Image/04.EnsoGame/")
			if not w.begins_with("讀不到圖片尺寸：") or not KNOWN_MISSING.has(miss):
				bad.append("%s：求值時的 warning %s" % [path, w])
		# draw_list 遇到量不到尺寸的圖會略過那一筆，只看第 0 格會漏掉缺圖 → 物件引用的檔名全部再查一次
		for f in s.files():
			var rel := dir.path_join(f).trim_prefix(root + "/")
			if not FileAccess.file_exists(dir.path_join(f)) and not KNOWN_MISSING.has(rel):
				bad.append("%s：缺圖 %s" % [path, f])
	assert_eq(bad, [] as Array[String])
	assert_gt(drawn, 92, "第 0 格總共要畫出東西")


func _find_aup2(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "aup2":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_find_aup2(dir.path_join(d)))
	return out
