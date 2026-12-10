extends GutTest
## Aup2Scene 的格索引與 Aup2Stack 的逐層快取：優化只改「怎麼算」，畫出來的清單要逐格相同。
## 對照組＝Aup2Scene.draw_list_by_scan（掃全部物件）與 Aup2Stack.draw_list_uncached（不經快取）。
## 真皮膚（測試用的皮膚的 Background 全部組）沒裝就略過那幾條；假樹那幾條照跑。

const FIX := "res://test/fixtures/aup2/"
const B := "Image/04.EnsoGame/Background/"
var _tree: Aup2Tree


func after_each() -> void:
	if _tree != null:
		_tree.remove()
		_tree = null


func _skin_root() -> String:
	return OS.get_environment("TAIKO_REF_SKIN")


## 兩份清單逐筆逐欄相同（Array == 對字典是逐值比較）
func _same(a: Array[Dictionary], b: Array[Dictionary], what: String) -> bool:
	if a != b:
		fail_test("%s：清單不同（%d 筆 vs %d 筆）" % [what, a.size(), b.size()])
		return false
	return true


func test_index_matches_scan_on_group_fixtures() -> void:
	var bad := 0
	for name in ["group.aup2", "group_scale.aup2", "group_disabled.aup2", "range.aup2", "motion.aup2", "hidden.aup2"]:
		var s := Aup2.load_file(FIX + name)
		s.image_sizes = {"a.png": Vector2(100, 50), "b.png": Vector2(40, 20)}
		for f in range(-3, s.length + 70):  # 超出長度與負格也要一樣（桶邊界在 64）
			if s.draw_list(f, "d") != s.draw_list_by_scan(f, "d"):
				bad += 1
	assert_eq(bad, 0, "索引與掃描不同的格數")


func test_index_rebuilds_after_add_object() -> void:
	var s := Aup2.load_file(FIX + "static.aup2")
	s.image_sizes = {"a.png": Vector2(100, 50), "b.png": Vector2(40, 20)}
	var before := s.draw_list(0, "d").size()
	s.add_object({"kind": "image", "layer": 99, "start": 0, "end": 5, "file": "b.png", "tracks": {}, "resize": [],
			"clip": [0, 0, 0, 0], "recenter": true, "flip_h": false, "flip_v": false, "blend": ""})
	assert_eq(s.draw_list(0, "d").size(), before + 1, "後加的物件要進索引")
	assert_eq(s.draw_list(0, "d"), s.draw_list_by_scan(0, "d"))


## 數 _build_index 被叫幾次的場景（_build_index 是私有的、但 GDScript 子類別可以覆寫它來計數）
class CountingScene extends Aup2Scene:
	var builds := 0

	func _build_index() -> void:
		builds += 1
		super()


func _counting_scene() -> CountingScene:
	var s := CountingScene.new()
	s.image_sizes = {"a.png": Vector2(100, 50)}
	s.add_object({"kind": "image", "layer": 1, "start": 0, "end": 5, "file": "a.png", "tracks": {}, "resize": [],
			"clip": [0, 0, 0, 0], "recenter": true, "flip_h": false, "flip_v": false, "blend": ""})
	return s


func test_build_index_is_idempotent_until_the_scene_changes() -> void:
	# 場景是 SkinLoader.aup2_scene() 共用的：Aup2Stack 每次載入都叫 build_index()，建過就不能再建（共用的場景被重複建索引＝白費、還可能在演奏中卡）
	var s := _counting_scene()
	s.build_index()
	s.build_index()
	assert_eq(s.builds, 1, "叫兩次只建一次")
	s.draw_list(0, "d")
	assert_eq(s.builds, 1, "draw_list 也不重建")
	s.add_object({"kind": "image", "layer": 2, "start": 0, "end": 5, "file": "a.png", "tracks": {}, "resize": [],
			"clip": [0, 0, 0, 0], "recenter": true, "flip_h": false, "flip_v": false, "blend": ""})
	s.build_index()
	assert_eq(s.builds, 2, "add_object 之後索引作廢、要重建")
	s.build_index()
	assert_eq(s.builds, 2)


func test_real_skin_scenes_index_matches_scan() -> void:
	if _skin_root() == "":
		pending("沒有設 TAIKO_REF_SKIN（參考皮膚資料夾；見 tools/local.env.example），略過")
		return
	var root := _skin_root().path_join(B)
	if not DirAccess.dir_exists_absolute(root):
		pending("沒有皮膚（%s），略過" % root)
		return
	var checked := 0
	var bad: Array[String] = []
	for path in _find_aup2(root):
		var s := Aup2.load_file(path)
		var dir := path.get_base_dir()
		# 每個場景取約 60 格（含頭尾與桶邊界附近），長的 12840 格也涵蓋到
		var step := maxi(1, s.length / 60)
		var frames: Array[int] = [0, 1, 63, 64, 65, s.length - 1]
		for f in range(0, s.length, step):
			frames.append(f)
		for f in frames:
			checked += 1
			if s.draw_list(f, dir) != s.draw_list_by_scan(f, dir):
				bad.append("%s 第 %d 格" % [path, f])
	assert_eq(bad, [] as Array[String])
	assert_gt(checked, 3000)


func test_real_skin_stacks_cached_matches_uncached() -> void:
	if _skin_root() == "":
		pending("沒有設 TAIKO_REF_SKIN（參考皮膚資料夾；見 tools/local.env.example），略過")
		return
	var skin := SkinLoader.new(_skin_root())
	var base := skin.root.path_join(FxBackground.BG)
	if not DirAccess.dir_exists_absolute(base):
		pending("沒有皮膚（%s），略過" % base)
		return
	var dirs: Array[String] = []
	for u in DirAccess.get_directories_at(base.path_join("Upper")):
		for sub in DirAccess.get_directories_at(base.path_join("Upper").path_join(u)):
			if not sub.ends_with("2P"):
				dirs.append("Upper/%s/%s" % [u, sub])
	for k in ["Normal", "Clear"]:
		for l in DirAccess.get_directories_at(base.path_join("Lower").path_join(k)):
			dirs.append("Lower/%s/%s" % [k, l])
	assert_eq(dirs.size(), 19, "測試用的皮膚的背景組（上段 6×2、下段 7）")
	var bad: Array[String] = []
	var compared := 0
	for d in dirs:
		var rel := FxBackground.BG + d
		var in_end := int(skin.config(rel).get("bgInEndFrame", 0)) if d.begins_with("Lower/Clear") else 0
		var st := Aup2Stack.from_dir(skin, rel, in_end)
		if st.is_empty():
			continue
		# 每格連叫兩次（第二次走快取、換 play_in 與 alpha）；格數涵蓋 In、一整圈以上、超過快取上限的長層
		var frames: Array[int] = []
		for f in range(0, 300, 17):
			frames.append(f)
		for f in range(300, 14000, 977):
			frames.append(f)
		for f in frames:
			for pass_i in 2:
				var pi := pass_i == 1
				var a := 0.375 if pass_i == 1 else 1.0
				var origin := Vector2(0, 540) if f % 2 == 0 else Vector2(0, 0)  # 換 origin 要清快取
				compared += 1
				if st.draw_list(f, origin, pi, a) != st.draw_list_uncached(f, origin, pi, a):
					bad.append("%s f=%d in=%s a=%s" % [d, f, pi, a])
	assert_eq(bad, [] as Array[String])
	assert_gt(compared, 1000)


func _long_tree() -> Aup2Stack:
	_tree = Aup2Tree.new()
	# 第 0 層：Aup2Stack.CACHE_MAX_LENGTH 格、10 個物件各自直線移動（每格 10 筆，合計 10240 筆）；
	# 第 1 層：比 CACHE_MAX_LENGTH 長 1 格、1 個物件（不記）；第 2 層：7 格（1 筆）
	var n := Aup2Stack.CACHE_MAX_LENGTH
	var objs: Array = []
	for k in 10:
		objs.append(Aup2Tree.obj("a%d.png" % k, 20, 10, [0, n - 1], "0.00,%d.00,直線移動,0" % (n - 1), "%d.00" % k))
	_tree.scene(B + "X/0", 3000, 50, objs)
	_tree.scene(B + "X/1", 3000, 50, [Aup2Tree.obj("l.png", 20, 10, [0, n], "0.00,%d.00,直線移動,0" % n)])
	_tree.scene(B + "X/2", 3000, 50, [Aup2Tree.obj("b.png", 20, 10, [0, 6], "0.00,6.00,直線移動,0")])
	return Aup2Stack.from_dir(_tree.skin(), B + "X")


func test_cache_only_short_layers_and_is_bounded() -> void:
	var st := _long_tree()
	var n := Aup2Stack.CACHE_MAX_LENGTH
	assert_eq(st.scenes.size(), 3)
	assert_eq(st.scenes[0].length, n)
	assert_eq(st.scenes[1].length, n + 1)
	for f in n + 1:
		assert_eq(st.draw_list(f, Vector2.ZERO), st.draw_list_uncached(f, Vector2.ZERO), "第 %d 格" % f)
	assert_eq((st._cache[0] as Dictionary).size(), n, "短層每格都記")
	assert_eq((st._cache[1] as Dictionary).size(), 0, "超過 CACHE_MAX_LENGTH 的層不記")
	assert_eq((st._cache[2] as Dictionary).size(), 7)
	assert_eq(st._cached_items, n * 10 + 7)
	assert_lt(st._cached_items, Aup2Stack.CACHE_ITEMS)
	for f in n + 1:  # 第二圈走快取
		assert_eq(st.draw_list(f, Vector2.ZERO), st.draw_list_uncached(f, Vector2.ZERO), "第二圈第 %d 格" % f)
	assert_eq(st._cached_items, n * 10 + 7, "第二圈不再增加")


func test_cache_stops_at_item_budget() -> void:
	# 3 個 CACHE_MAX_LENGTH 格的層、每格 10 筆＝30720 筆 > CACHE_ITEMS：記到上限就停，結果仍相同
	_tree = Aup2Tree.new()
	var n := Aup2Stack.CACHE_MAX_LENGTH
	for layer in 3:
		var objs: Array = []
		for k in 10:
			objs.append(Aup2Tree.obj("a%d.png" % k, 20, 10, [0, n - 1], "0.00,%d.00,直線移動,0" % (n - 1), "%d.00" % k))
		_tree.scene(B + "Y/%d" % layer, 3000, 50, objs)
	var st := Aup2Stack.from_dir(_tree.skin(), B + "Y")
	assert_gt(3 * n * 10, Aup2Stack.CACHE_ITEMS, "測試場景要大過上限才有意義")
	for f in n:
		assert_eq(st.draw_list(f, Vector2.ZERO), st.draw_list_uncached(f, Vector2.ZERO), "第 %d 格" % f)
	assert_lte(st._cached_items, Aup2Stack.CACHE_ITEMS)
	assert_gt(st._cached_items, Aup2Stack.CACHE_ITEMS - 10 * 3, "上限附近才停")
	for f in n:
		assert_eq(st.draw_list(f, Vector2.ZERO), st.draw_list_uncached(f, Vector2.ZERO), "第二圈第 %d 格" % f)
	assert_lte(st._cached_items, Aup2Stack.CACHE_ITEMS)


func test_cache_follows_origin_and_alpha_is_not_cached() -> void:
	var st := _long_tree()
	var at_a := st.draw_list(5, Vector2(0, 100))
	assert_gt(st._cached_items, 0, "第 5 格有記進快取（下面才驗得到換 origin）")
	var at_b := st.draw_list(5, Vector2(30, 200))
	assert_eq(at_b, st.draw_list_uncached(5, Vector2(30, 200)), "換 origin 後不能拿到舊位置的快取")
	assert_ne(at_a, at_b)
	var back := st.draw_list(5, Vector2(0, 100))
	assert_eq(back, st.draw_list_uncached(5, Vector2(0, 100)))
	var faded := st.draw_list(5, Vector2(0, 100), false, 0.25)
	assert_almost_eq((faded[0]["mod"] as Color).a, 0.25, 1e-6)
	assert_eq((st.draw_list(5, Vector2(0, 100))[0]["mod"] as Color).a, 1.0, "淡入的 alpha 不可以留在快取裡")
	assert_eq((back[0]["mod"] as Color).a, 1.0)


func test_memo_key_includes_alpha() -> void:
	# 同一格、同一 origin、不同 alpha（淡入中 alpha 在同一格內也會變）：不可拿到上一次的結果
	var st := _long_tree()
	var o := Vector2(0, 100)
	var full := st.draw_list(7, o, false, 1.0)
	var half := st.draw_list(7, o, false, 0.5)
	assert_eq((half[0]["mod"] as Color).a, 0.5, "alpha 換了要重算")
	assert_eq((full[0]["mod"] as Color).a, 1.0)
	assert_eq((st.draw_list(7, o, false, 1.0)[0]["mod"] as Color).a, 1.0, "換回來也是")
	assert_eq(st.draw_list(7, o, false, 0.5), half, "同參數連叫：同一份")


func test_drop_cache_frees_in_slices_and_never_touches_the_new_cache() -> void:
	# drop_cache() 不同步釋放整份清單（達標後第 8 幀 ≈14ms），換成空表、舊的放進待釋放區，之後每幀放固定數量的鍵
	var st := _long_tree()
	var n := Aup2Stack.CACHE_MAX_LENGTH
	for f in n:
		st.draw_list(f, Vector2.ZERO)
	assert_eq(st.cached_items(), n * 10 + 7, "1024 格 × 10 筆＋7 格 × 1 筆")
	var keys := st.grave_keys()
	assert_eq(keys, 0, "還沒 drop：待釋放區是空的")
	st.drop_cache()
	assert_eq(st.cached_items(), 0, "drop 之後記的筆數照舊歸零")
	assert_eq(st._cache.size(), 0)
	var total := n + 7
	assert_eq(st.grave_keys(), total, "舊的每一格（鍵）都等著放")
	var before := st.draw_list(5, Vector2.ZERO)  # 馬上又要用：畫對、記進新的快取
	assert_eq(before, st.draw_list_uncached(5, Vector2.ZERO))
	assert_eq(st.cached_items(), 11, "第 5 格：長層 10 筆＋短層 1 筆")
	st.trickle(Aup2Stack.GRAVE_PER_FRAME)
	assert_eq(st.grave_keys(), total - Aup2Stack.GRAVE_PER_FRAME, "一次最多放 GRAVE_PER_FRAME 個鍵")
	var frames := 1
	while st.grave_keys() > 0 and frames < 10000:
		st.trickle(Aup2Stack.GRAVE_PER_FRAME)
		frames += 1
	assert_eq(st.grave_keys(), 0, "放完")
	assert_eq(frames, ceili(total / float(Aup2Stack.GRAVE_PER_FRAME)), "幀數＝鍵數 ÷ 每幀個數")
	assert_eq(st.cached_items(), 11, "放舊的不可動到新的快取")
	assert_eq(st.draw_list(5, Vector2.ZERO), before)
	st.drop_cache()
	st.drop_cache()
	assert_eq(st.grave_keys(), 2, "兩層各一格；重複 drop 不會再放進空字典")


func test_prefill_fills_in_budgeted_slices_then_every_frame_hits() -> void:
	# prefill() 每次最多多算 budget 筆（外加跨過預算的那一格），填完之後 draw_list() 走一輪不再新增任何快取筆數
	var st := _long_tree()
	var n := Aup2Stack.CACHE_MAX_LENGTH
	var o := Vector2(0, 100)
	var calls := 0
	var biggest := 0
	while calls < 5000:
		var before := st.cached_items()
		var added := st.prefill(o, 25)
		assert_eq(st.cached_items() - before, added, "回傳＝這次新增的筆數")
		biggest = maxi(biggest, added)
		if added == 0:
			break
		calls += 1
	assert_lte(biggest, 25 + 10, "一次最多＝預算＋一格（長層一格 10 筆）")
	assert_gt(calls, 100, "分很多次填、不是一次填完")
	assert_eq(st.cached_items(), n * 10 + 7, "長度 ≤ CACHE_MAX_LENGTH 的層全填；超過的層不填")
	assert_eq(st.prefill(o, 25), 0, "填完是空操作")
	for f in n + 1:
		st.draw_list(f, o)
		assert_eq(st.cached_items(), n * 10 + 7, "第 %d 格命中、沒有新增" % f)
		assert_eq(st.draw_list(f, o), st.draw_list_uncached(f, o), "第 %d 格結果與不經快取相同" % f)


func test_prefill_stops_at_item_budget_and_follows_origin() -> void:
	_tree = Aup2Tree.new()
	var n := Aup2Stack.CACHE_MAX_LENGTH
	for layer in 3:
		var objs: Array = []
		for k in 10:
			objs.append(Aup2Tree.obj("a%d.png" % k, 20, 10, [0, n - 1], "0.00,%d.00,直線移動,0" % (n - 1), "%d.00" % k))
		_tree.scene(B + "Y/%d" % layer, 3000, 50, objs)
	var st := Aup2Stack.from_dir(_tree.skin(), B + "Y")
	var calls := 0
	while st.prefill(Vector2.ZERO, 200) > 0 and calls < 5000:
		calls += 1
	assert_lte(st.cached_items(), Aup2Stack.CACHE_ITEMS, "整疊上限照舊")
	assert_gt(st.cached_items(), Aup2Stack.CACHE_ITEMS - 10, "上限附近才停；滿了就不再試（不會每次呼叫都重算同一格）")
	assert_eq(st.prefill(Vector2.ZERO, 200), 0)
	assert_gt(st.prefill(Vector2(5, 5), 200), 0, "換 origin 之後重新填（舊 origin 的清單作廢）")
	assert_eq(st.draw_list(3, Vector2(5, 5)), st.draw_list_uncached(3, Vector2(5, 5)))


func test_skin_loader_parses_each_aup2_once_and_follows_the_file() -> void:
	# 依目錄快取解析結果；同一個 SkinLoader 重新 setup（apply_sets）沒換的那組拿到同一個場景，檔案變了才重新解析，release_dirs 放掉
	_tree = Aup2Tree.new()
	_tree.scene(B + "Z/0", 400, 100, [Aup2Tree.obj("a.png", 20, 10, [0, 9])])
	_tree.scene(B + "W/0", 400, 100, [Aup2Tree.obj("b.png", 20, 10, [0, 9])])
	var skin := _tree.skin()
	var first := skin.aup2_scene(B + "Z/0")
	assert_eq(first.length, 10)
	assert_same(skin.aup2_scene(B + "Z/0"), first, "同一個目錄：同一個場景（不再解析）")
	assert_same(Aup2Stack.from_dir(skin, B + "Z").scenes[0], first, "Aup2Stack 也走同一份")
	assert_same(Aup2Stack.from_dir(skin, B + "Z").scenes[0], first, "重新 setup 也是")
	assert_eq(first.image_sizes.get("a.png"), Vector2(20, 10), "尺寸在第一次就讀進來")
	assert_eq(skin.aup2_scene(B + "Nope/0").length, 0, "沒有檔：空場景、不出錯")
	var other := skin.aup2_scene(B + "W/0")
	assert_not_same(other, first)
	_tree.scene(B + "Z/0", 400, 100, [Aup2Tree.obj("a.png", 20, 10, [0, 19])])  # 檔案內容變了
	var changed := skin.aup2_scene(B + "Z/0")
	assert_eq(changed.length, 20, "內容變了就重新解析（不吃舊的）")
	skin.release_dirs(PackedStringArray([B + "Z/"]))
	assert_true(skin._aup2.has(B + "Z/0") == false, "release_dirs 放掉前綴底下的")
	assert_same(skin.aup2_scene(B + "W/0"), other, "別的組不受影響")
	_tree.scene(B + "D", 400, 100, [Aup2Tree.obj("d.png", 20, 10, [0, 9])])  # Anime.aup2 直接放在組目錄（測試用的皮膚的 Mob/0、Mob/1）
	_tree.scene(B + "DX", 400, 100, [Aup2Tree.obj("e.png", 20, 10, [0, 9])])
	skin.aup2_scene(B + "D")
	skin.aup2_scene(B + "DX")
	skin.release_dirs(PackedStringArray([B + "D/"]))
	assert_false(skin._aup2.has(B + "D"), "直接放在組目錄的也放掉（鍵沒有尾端斜線）")
	assert_true(skin._aup2.has(B + "DX"), "名字只是同開頭的別組不放")
	assert_engine_error_count(0)


func test_skin_loader_caches_each_aup2_file_in_a_dir_separately() -> void:
	# 同一個目錄裡 Anime.aup2 與 BloomAnime.aup2（file 參數）：各拿各的場景、各解析一次（快取鍵分開）
	_tree = Aup2Tree.new()
	var dir := "Image/05.Result/Player_Bloom"
	_tree.scene(dir, 400, 100, [Aup2Tree.obj("a.png", 20, 10, [0, 9])])
	_tree.scene(dir, 600, 400, [Aup2Tree.obj("b.png", 20, 10, [0, 19])], "BloomAnime.aup2")
	for bloom_first in [false, true]:
		var skin := _tree.skin()
		var anime: Aup2Scene = null
		var bloom: Aup2Scene = null
		if bloom_first:
			bloom = skin.aup2_scene(dir, "BloomAnime.aup2")
			anime = skin.aup2_scene(dir)
		else:
			anime = skin.aup2_scene(dir)
			bloom = skin.aup2_scene(dir, "BloomAnime.aup2")
		var what := "先 Bloom" if bloom_first else "先 Anime"
		assert_eq([anime.width, anime.length], [400, 10], what)
		assert_eq([bloom.width, bloom.length], [600, 20], what)
		assert_same(skin.aup2_scene(dir), anime, "%s：Anime.aup2 不被另一個檔擠掉（不重新解析）" % what)
		assert_same(skin.aup2_scene(dir, "BloomAnime.aup2"), bloom, "%s：BloomAnime.aup2 也是" % what)
		assert_same(Aup2Stack.from_dir(skin, dir, 0, "BloomAnime.aup2").scenes[0], bloom, "%s：Aup2Stack 走同一份" % what)
		skin.release_dirs(PackedStringArray([dir + "/"]))
		assert_true(skin._aup2.is_empty(), "%s：release_dirs 兩個都放掉" % what)
	assert_engine_error_count(0)


func _find_aup2(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "aup2":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_find_aup2(dir.path_join(d)))
	return out
