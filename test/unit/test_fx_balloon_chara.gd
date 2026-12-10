extends GutTest

# 氣球演出的咚醬：第一下打中起抱鼓吹氣（每一下吹一口）、打破／失敗時換動作，約 1.1 拍後消失。
# 下面的數值是測試自己的一份，不讀元件的常數。
# 角色素材不進 repo → 動作用假的 CharaMotion（每張 10×10 空白、原始第 i 張的位移 (i, 2i)），先放進 SkinLoader 的動作快取（cache_motion），
# 元件 setup 時跟 SkinLoader 取到的就是它（元件每局取、不跨局握著）。
# 隔幀：breaking 不隔、broke／miss 隔 3 → 畫出來的是第 i − i % 3 張（下面的期望值是「畫出來的那張」）。

const DT := 1.0 / 60.0
## BPM 60（一拍 1 秒）、一小節 4 秒：氣球 1～3 秒（"0708,"），打數 4
const TJA := "BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n0708,\n#END\n"
## 三組動作的張數（測試用的皮膚）與隔幀
const COUNTS := {"balloon_breaking": 39, "balloon_broke": 123, "balloon_miss": 95}
const EVERY := {"balloon_breaking": 1, "balloon_broke": 3, "balloon_miss": 3}
const DIR := "Image/99.Common/Chara/01.DonChan/"
## Config.json 的 ensoGameBalloonX/Y[0]、Scale
const POS := Vector2(213, -8)
const SCALE := 0.95


func _judge(tja := TJA) -> Judge:
	var chart := TjaParser.parse(tja)
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


## 原始 n 張、每 every 張留 1：留下的第 k 張是原始第 k·every 張，位移 (k·every, 2·k·every)
func _motion(n: int, every: int) -> CharaMotion:
	var texs: Array[Texture2D] = []
	var offs: Array[Vector2] = []
	for i in range(0, n, every):
		texs.append(ImageTexture.create_from_image(Image.create_empty(10, 10, false, Image.FORMAT_RGBA8)))
		offs.append(Vector2(i, 2 * i))
	return CharaMotion.make(texs, offs, every, n)


func _seed(skin: SkinLoader) -> void:
	for k: String in COUNTS:
		skin.cache_motion(DIR + k, int(EVERY[k]), _motion(int(COUNTS[k]), int(EVERY[k])))


var _settings_path := ""


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_fx_balloon_chara_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


## 寫設定檔給 Settings.path
func _write_settings(d: Dictionary) -> void:
	var f := FileAccess.open(_settings_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _chara(j: Judge, conf := {}) -> FxBalloonChara:
	var fx := FxBalloonChara.new()
	var c := FxContext.new()
	c.skin = FakeSkin.new({})
	_seed(c.skin)
	c.layout = Layout.load_default()
	c.judge = j
	fx.setup(c)
	fx._chara_conf = conf  # 皮膚的 Config.json（假皮膚沒有）
	return fx


func _hit(fx: FxBalloonChara, j: Judge, t: float) -> void:
	j.hit(t, Judge.DON)
	var n: TjaChart.Note = j.playlist.notes[0]
	fx.on_event({"type": &"balloon_hit", "t": t, "count": j.roll_hits_of(n), "need": n.balloon, "note": n})


func _at(fx: FxBalloonChara, now: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, now, speed))


## 清單只有一筆、是 motion 的第 i 張（位移 (i, 2i) × 0.95 ＋ 原點、10×10 × 0.95），不透明度 a
func _check(items: Array, motion: String, i: int, a: float, tag: String) -> void:
	assert_eq(items.size(), 1, "%s：一筆" % tag)
	if items.size() != 1:
		return
	assert_true(items[0]["tex"] is Texture2D, "%s：直接放貼圖" % tag)
	var want := Rect2(POS + Vector2(i, 2 * i) * SCALE, Vector2(10, 10) * SCALE)
	assert_true((items[0]["dst"] as Rect2).is_equal_approx(want), "%s：%s 第 %d 張？dst %s，應為 %s" % [tag, motion, i, items[0]["dst"], want])
	var got_a: float = (items[0]["mod"] as Color).a if items[0].has("mod") else 1.0
	assert_almost_eq(got_a, a, 1e-6, "%s：不透明度" % tag)


## 同一張 dst 的位移分不出是哪組動作 → 另外看貼圖是不是那組的
func _is_motion(fx: FxBalloonChara, items: Array, motion: String) -> bool:
	return items.size() == 1 and (fx._chara[motion] as CharaMotion).frames.has(items[0]["tex"])


func test_nothing_before_the_first_hit() -> void:
	var j := _judge()
	var fx := _chara(j)
	assert_eq(_at(fx, 1.5).size(), 0)


func test_each_hit_puffs_then_rests() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	var want := [0, 22, 38, 38]
	for f in 4:
		var items := _at(fx, 1.2 + f * DT)
		assert_true(_is_motion(fx, items, "balloon_breaking"), "第 %d 幀：吹氣動作" % f)
		_check(items, "balloon_breaking", want[f], 1.0, "第一下後第 %d 幀" % f)
	_hit(fx, j, 1.5)
	_check(_at(fx, 1.5), "balloon_breaking", 0, 1.0, "下一下從頭吹")


func test_broke_plays_over_one_beat_then_vanishes() -> void:
	var j := _judge()
	var fx := _chara(j)
	for t in [1.1, 1.2, 1.3, 1.4]:
		_hit(fx, j, t)
	# BPM 60：一拍 1 秒，123 張在一拍內播完、停在最後一張，1.1 拍消失。隔 3：第 61／121／122 張畫的是第 60／120／120 張
	for e in [[0.0, 0], [0.5, 60], [0.99, 120], [1.05, 120]]:
		var items := _at(fx, 1.4 + float(e[0]))
		assert_true(_is_motion(fx, items, "balloon_broke"), "打破後 %.2f 拍" % e[0])
		_check(items, "balloon_broke", int(e[1]), 1.0, "打破後 %.2f 拍" % e[0])
	assert_eq(_at(fx, 1.4 + 1.1).size(), 0, "1.1 拍消失")


func test_miss_plays_from_the_end_time_and_fades_last_two_frames() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.5)
	# 結束 3 秒起：95 張一拍播完；BPM 220 的第 16、17 幀（拍數 ×3600/220）淡出 0.9、0.76，1.1 拍消失。
	# 隔 3：第 47／92／94 張畫的是第 45／90／93 張
	for e in [[0.0, 0, 1.0], [0.5, 45, 1.0], [0.97, 90, 1.0], [1.0, 93, 0.9], [1.05, 93, 0.76]]:
		var items := _at(fx, 3.0 + float(e[0]))
		assert_true(_is_motion(fx, items, "balloon_miss"), "失敗後 %.2f 拍" % e[0])
		_check(items, "balloon_miss", int(e[1]), float(e[2]), "失敗後 %.2f 拍" % e[0])
	assert_eq(_at(fx, 3.0 + 1.1).size(), 0, "1.1 拍消失")


func test_half_speed_beats_slow_down_puff_stays_real_time() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	# 吹氣照實際時間：0.5 倍速的第 1 幀在譜面 0.5 幀後
	_check(_at(fx, 1.2 + DT * 0.5, 0.5), "balloon_breaking", 22, 1.0, "0.5 倍速吹氣第 1 幀")
	for t in [1.3, 1.4, 1.5]:
		_hit(fx, j, t)
	# 打破照拍：拍數跟著譜面時間 → 0.5 倍速時同一個譜面時間同一張（實際時間長一倍）
	_check(_at(fx, 1.5 + 0.5, 0.5), "balloon_broke", 60, 1.0, "0.5 倍速：譜面半拍後還是第 61 張（隔 3 畫第 60 張）")
	assert_eq(_at(fx, 1.5 + 1.1, 0.5).size(), 0)


func test_reset_mid_balloon_rests_without_replaying_the_puff() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	fx.reset()
	_check(_at(fx, 1.2), "balloon_breaking", 38, 1.0, "reset 後是休息姿勢、不補吹")
	j.seek(2.0)
	fx.reset()
	assert_eq(_at(fx, 2.0).size(), 0, "seek 後不留")


func test_no_hits_no_chara() -> void:
	var j := _judge()
	var fx := _chara(j)
	for now in [1.5, 3.0, 3.5]:
		assert_eq(_at(fx, now).size(), 0, "%.1f 秒" % now)


func test_config_position_and_scale() -> void:
	var j := _judge()
	var fx := _chara(j, {"ensoGameBalloonX": [100, 900], "ensoGameBalloonY": [50, 400], "ensoGameBalloonScale": 0.5})
	_hit(fx, j, 1.2)
	var items := _at(fx, 1.2)
	assert_eq(items[0]["dst"], Rect2(Vector2(100, 50), Vector2(5, 5)), "照 Config 的 1P 位置與縮放")


func test_missing_motions_draw_nothing() -> void:
	var j := _judge()
	var fx := FxBalloonChara.new()
	var c := FxContext.new()
	c.skin = FakeSkin.new({})
	c.layout = Layout.load_default()
	c.judge = j
	fx.setup(c)  # 皮膚沒有角色 → 三組都是空動作
	assert_eq(fx._chara.size(), 3, "有氣球：三組都登記")
	j.hit(1.2, Judge.DON)
	assert_eq(_at(fx, 1.2).size(), 0)
	for t in [1.3, 1.4, 1.5]:
		j.hit(t, Judge.DON)
	assert_eq(_at(fx, 1.6).size(), 0)


func test_charts_without_breakable_balloons_load_nothing() -> void:
	var fx := FxBalloonChara.new()
	var c := FxContext.new()
	c.skin = FakeSkin.new({})
	c.layout = Layout.load_default()
	c.judge = _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	fx.setup(c)
	assert_true(fx._chara.is_empty(), "不載角色動作")
	assert_eq((c.skin as FakeSkin).asked.size(), 0, "也不要任何皮膚貼圖")


func test_balloon_without_count_loads_chara() -> void:
	# 沒有 BALLOON 行 → 打數 0：當成需要 1 下（Rules.balloon_need），打得破 → 要載角色動作
	var fx := FxBalloonChara.new()
	var c := FxContext.new()
	c.skin = FakeSkin.new({})
	c.layout = Layout.load_default()
	c.judge = _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n0708,\n#END\n")
	fx.setup(c)
	assert_false(fx._chara.is_empty())


func test_draw_asks_no_skin_texture() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	for f in 120:
		fx.draw_list(FxClock.make(j, 1.2 + f * DT, 1.0))
	assert_eq((fx.ctx.skin as FakeSkin).asked.size(), 0, "動作的貼圖在 setup 就建好，演奏中不跟皮膚要")


func test_same_now_same_list() -> void:
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	assert_eq(_at(fx, 1.2 + DT), _at(fx, 1.2 + DT))


func test_broke_window_survives_bpm_speedup_after_the_break() -> void:
	# 窗口取「現在的 BPM」換成秒、再多留一倍。BPM 60 的第 1 小節 3.7 秒打破（氣球 2～3.75 秒），
	# 第 2 小節起 BPM 240：4.1 秒時距打破 0.4 秒、拍數 0.7 拍 < 1.1 拍 → 還在畫；
	# 窗口只留 1.1 拍 ÷ 240 BPM ＝ 0.275 秒（沒有「多留一倍」）就會提早消失。
	var j := _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n0000000070000008,\n#BPMCHANGE 240\n1111,\n#END\n")
	var fx := _chara(j)
	for t in [3.4, 3.5, 3.6, 3.7]:
		_hit(fx, j, t)
	var items := _at(fx, 4.1)
	assert_true(_is_motion(fx, items, "balloon_broke"), "BPM 變快之後 0.7 拍還在畫")
	_check(items, "balloon_broke", 84, 1.0, "打破後 0.7 拍（floor(0.7 * 123) ＝ 86，隔 3 畫第 84 張）")
	assert_eq(_at(fx, 4.1 + 0.4).size(), 0, "1.1 拍（4.0 + 0.4 秒處，0.7 + 1.6 拍）已過")


func test_resetup_without_breakable_balloons_releases_the_motions() -> void:
	# 動作不跨局握著。換成沒有氣球的譜重新 setup → 元件放掉、SkinLoader 也放掉那一組 → 貼圖真的被釋放（WeakRef 取不到）；
	# 也記下「沒有」，每幀不掃音符
	var j := _judge()
	var fx := _chara(j)
	var skin: SkinLoader = fx.ctx.skin
	_hit(fx, j, 1.2)
	assert_eq(_at(fx, 1.2).size(), 1, "前提：有氣球的譜照畫")
	var drawn: WeakRef = weakref(_at(fx, 1.2)[0]["tex"])
	var c := FxContext.new()
	c.skin = skin
	c.layout = Layout.load_default()
	c.judge = _judge("BPM:60\nCOURSE:Oni\nLEVEL:9\n#START\n1111,\n#END\n")
	fx.setup(c)
	assert_true(fx._chara.is_empty(), "元件不留動作")
	for k: String in COUNTS:
		assert_null(skin.cached_motion(DIR + k, int(EVERY[k])), "SkinLoader 也放掉 %s" % k)
	assert_null(drawn.get_ref(), "沒有人握著 → 畫過的那張貼圖真的釋放了")
	c.judge = j  # 換回打到一半的氣球：沒去看譜才會是空的
	assert_eq(_at(fx, 1.2).size(), 0, "setup 時沒有氣球 → 不掃")
	_seed(skin)
	fx.setup(c)
	assert_eq(_at(fx, 1.2).size(), 1, "重新 setup 有氣球 → 向 SkinLoader 重取、照畫")


func test_all_phases_are_tinted() -> void:
	# 氣球咚醬跟一般咚醬同一份素材、同樣換色（CharaTint）：吹氣、打破、失敗（含淡出那兩幀）都帶標記
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	var breaking := _at(fx, 1.2)
	assert_true(_is_motion(fx, breaking, "balloon_breaking"), "前提：吹氣")
	assert_eq(breaking[0].get("fx"), CharaTint.FX, "吹氣")
	var miss := _at(fx, 3.0 + 1.05)
	assert_true(_is_motion(fx, miss, "balloon_miss"), "前提：失敗淡出那一幀")
	assert_eq(miss[0].get("fx"), CharaTint.FX, "失敗（淡出）")
	assert_almost_eq((miss[0]["mod"] as Color).a, 0.76, 1e-6, "淡出照舊")
	var j2 := _judge()
	var fx2 := _chara(j2)
	for t in [1.1, 1.2, 1.3, 1.4]:
		_hit(fx2, j2, t)
	var broke := _at(fx2, 1.9)
	assert_true(_is_motion(fx2, broke, "balloon_broke"), "前提：打破")
	assert_eq(broke[0].get("fx"), CharaTint.FX, "打破")


func test_don_setting_skips_tint_in_all_phases() -> void:
	_write_settings({"chara": "don"})
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	var breaking := _at(fx, 1.2)
	assert_true(_is_motion(fx, breaking, "balloon_breaking"), "前提：吹氣")
	assert_eq(breaking[0].get("fx", ""), "", "吹氣")
	var miss := _at(fx, 3.0 + 1.05)
	assert_true(_is_motion(fx, miss, "balloon_miss"), "前提：失敗淡出")
	assert_eq(miss[0].get("fx", ""), "", "失敗（淡出）")


func test_katsu_setting_keeps_tint() -> void:
	_write_settings({"chara": "katsu"})
	var j := _judge()
	var fx := _chara(j)
	_hit(fx, j, 1.2)
	assert_eq(_at(fx, 1.2)[0].get("fx", ""), CharaTint.FX)
