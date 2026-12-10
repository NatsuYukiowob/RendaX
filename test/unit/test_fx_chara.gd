extends GutTest

# 咚醬全動作：左上的一般姿勢咚醬（normal／10combo／10combomax／gogostart／gogo／clearin／clear／soulin／miss_loop／combocut）與滿魂光暈 Max_Effect。
# 下面的期望值是測試自己的一份，不讀元件的常數。
# 譜面 BPM 60 → 一拍 1 秒，拍數＝譜面秒。角色素材不進 repo → 動作用假的 CharaMotion（每張 10×10、原始第 i 張的位移 (i, 2i)、隔 3），
# 先放進 SkinLoader 的動作快取（cache_motion），元件 setup 時跟 SkinLoader 取到的就是它。設定檔用測試裡的 ConfSkin 給。

const DIR := "Image/99.Common/Chara/01.DonChan/"
const MAX_EFFECT := "Image/04.EnsoGame/Chara/Max_Effect.png"
## 測試用的皮膚的張數
const COUNTS := {"normal": 471, "gogo": 478, "gogostart": 215, "clearin": 175, "clear": 236, "soulin": 279,
		"10combo": 175, "10combomax": 255, "combocut": 235, "miss_loop": 117}
const BALLOON := {"balloon_breaking": [39, 1], "balloon_broke": [123, 3], "balloon_miss": [95, 3]}
## Config.json（測試用的皮膚的值）
const CONF := {"ensoGameX": [-83, -83], "ensoGameY": [-111, 690], "ensoGameNormalScale": 0.81,
		"normalMotionBeat": 4, "goGoMotionMotionBeat": 4, "combo10MotionBeat": 2, "combo10MaxMotionBeat": 2, "goGoStartMotionBeat": 2,
		"clearInMotionBeat": 2, "clearMotionBeat": 2, "soulInMotionBeat": 2, "comboCutMotionBeat": 2, "missLoopMotionBeat": 1,
		"balloonBrokeMotionBeat": 1, "balloonMissMotionBeat": 1, "ensoGameBalloonX": [213, 213], "ensoGameBalloonY": [-8, 440], "ensoGameBalloonScale": 0.95}
const CORE_COUNT := 8
const POS := Vector2(-83, -111)
const SCALE := 0.81
## 光暈：中心、縮放、不透明度三角波（1 秒一輪；峰值在「從背景原點 −4.033033 起的實際秒」≡ 0.5817）
const GLOW_RECT := Rect2(27.2, -6.4, 457.6, 332.8)
const GLOW_MAX := 0.689
const GLOW_MIN := 0.395
const GLOW_PEAK := 0.581666
const ORIGIN := -4.033033
const HEAD := "BPM:60\nCOURSE:Oni\nLEVEL:9\n"
## 4 小節咚、第 3 小節（8–12 秒）Go-Go、再 6 小節咚
const GOGO_BODY := "1111,\n1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n"
## 第 3 小節只有 3 拍 → Go-Go 從第 11 拍開始（不是 gogo 一輪 4 拍的倍數）、第 15 拍結束
const GOGO_ODD_BODY := "1111,\n1111,\n#MEASURE 3/4\n111,\n#MEASURE 4/4\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n"
## 第 2 小節（4–8 秒）：自動分岐（p,0,0＝一定進 M）；M 路線是氣球（5–7 秒、要 4 下）、N／E 路線是 4 顆咚
const BRANCH_BALLOON_BODY := "0000,\n#BRANCHSTART p,0,0\n#N\n1111,\n#E\n1111,\n#M\n0708,\n#BRANCHEND\n1111,\n"
## 第 1 小節（0–4 秒）：N／E 路線 4 拍（BPM 60）、M 路線 6 拍（BPM 90）；之後 BPM 60、4–8 秒 Go-Go → 第 4 秒的拍 N＝4、M＝6（差不是 gogo 一輪 4 拍的倍數）
const BRANCH_TEMPO_BODY := "#BRANCHSTART p,0,0\n#N\n1111,\n#E\n1111,\n#M\n#MEASURE 6/4\n#BPMCHANGE 90\n111111,\n#MEASURE 4/4\n#BRANCHEND\n#BPMCHANGE 60\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n1111,\n"
const PLAIN_BODY := "1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n1111,\n"


class ConfSkin extends FakeSkin:
	var confs := {}

	func _init(sizes: Dictionary) -> void:
		super(sizes)

	func config(rel_dir: String) -> Dictionary:
		return confs.get(rel_dir, {})


func _judge(body: String, head := "") -> Judge:
	var chart := TjaParser.parse(HEAD + head + "#START\n" + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	return Judge.new(chart.courses["oni"])


func _motion(n: int, every: int) -> CharaMotion:
	var texs: Array[Texture2D] = []
	var offs: Array[Vector2] = []
	for i in range(0, n, every):
		texs.append(ImageTexture.create_from_image(Image.create_empty(10, 10, false, Image.FORMAT_RGBA8)))
		offs.append(Vector2(i, 2 * i))
	return CharaMotion.make(texs, offs, every, n)


## 記下向動作快取要過哪些動作；packed＝這個皮膚「有包涵蓋咚醬」
class PackSkin extends ConfSkin:
	var packed := false
	var gogo_packed := true  # packed 為真時，gogo 組有沒有包（假＝core 包可用、gogo 包壞掉）
	var asked_motions := {}

	func _init(sizes: Dictionary) -> void:
		super(sizes)

	func has_group_pack(group: String) -> bool:
		return packed and (group == FxChara.CORE_GROUP or (gogo_packed and group == FxChara.GOGO_GROUP))

	func cached_motion(rel_dir: String, every: int) -> CharaMotion:
		asked_motions[rel_dir.get_file()] = true
		return super(rel_dir, every)


func _skin(conf := CONF, skip: Array = []) -> ConfSkin:
	var s := ConfSkin.new({MAX_EFFECT: Vector2i(440, 320)})
	if not conf.is_empty():
		s.confs[DIR.trim_suffix("/")] = conf
	for m: String in COUNTS:
		if not m in skip:
			s.cache_motion(DIR + m, 3, _motion(int(COUNTS[m]), 3))
	for m: String in BALLOON:
		s.cache_motion(DIR + m, int(BALLOON[m][1]), _motion(int(BALLOON[m][0]), int(BALLOON[m][1])))
	return s


func _chara(j: Judge, skin: SkinLoader = null) -> FxChara:
	var fx := FxChara.new()
	var c := FxContext.new()
	c.skin = skin if skin != null else _skin()
	c.layout = Layout.load_default()
	c.judge = j
	fx.setup(c)
	return fx


## 手機＋PNG 路徑的防護（lite_png 旗標）：packed＝皮膚包有沒有涵蓋咚醬
func _lite_chara(j: Judge, lite: bool, packed: bool, gogo_packed := true) -> FxChara:
	var skin := PackSkin.new({MAX_EFFECT: Vector2i(440, 320)})
	skin.confs[DIR.trim_suffix("/")] = CONF
	skin.packed = packed
	skin.gogo_packed = gogo_packed
	for m: String in COUNTS:
		skin.cache_motion(DIR + m, 3, _motion(int(COUNTS[m]), 3))
	var fx := FxChara.new()
	fx.lite_png = lite
	var c := FxContext.new()
	c.skin = skin
	c.layout = Layout.load_default()
	c.judge = j
	fx.setup(c)
	return fx


func _at(fx: FxChara, now: float, speed := 1.0) -> Array[Dictionary]:
	return fx.draw_list(FxClock.make(fx.ctx.judge, now, speed))


func _ev(type: StringName, t: float, extra := {}) -> Dictionary:
	var e := {"type": type, "t": t}
	e.merge(extra)
	return e


## 清單的第一筆是 motion 的原始第 i 張（隔 3：畫的是第 i − i % 3 張，位移 (k, 2k)×0.81＋原點、10×10×0.81）
func _check(fx: FxChara, items: Array, motion: String, i: int, tag: String) -> void:
	assert_gt(items.size(), 0, "%s：有畫" % tag)
	if items.is_empty():
		return
	var m: CharaMotion = fx.ctx.skin.cached_motion(DIR + motion, 3)
	assert_not_null(m, "%s：%s 有載" % [tag, motion])
	if m == null:
		return
	var k := i - i % 3
	assert_true(m.frames.has(items[0]["tex"]), "%s：畫的是 %s 的貼圖" % [tag, motion])
	assert_eq(items[0]["tex"], m.frames[k / 3], "%s：%s 第 %d 張（畫第 %d 張）" % [tag, motion, i, k])
	var want := Rect2(POS + Vector2(k, 2 * k) * SCALE, Vector2(10, 10) * SCALE)
	assert_true((items[0]["dst"] as Rect2).is_equal_approx(want), "%s：dst %s，應為 %s" % [tag, items[0]["dst"], want])


func _glow_alpha(now: float, speed := 1.0) -> float:
	var ph := fposmod((now - ORIGIN) / speed - GLOW_PEAK, 1.0)
	return GLOW_MIN + (GLOW_MAX - GLOW_MIN) * absf(1.0 - 2.0 * ph)


func _glow(items: Array) -> Dictionary:
	for it: Dictionary in items:
		if it.get("tex") is String and it["tex"] == MAX_EFFECT:
			return it
	return {}


## 照譜面時間一顆一顆打良，直到 pred 成立；回最後一顆的時間（打不到回 -1）
func _hit_until(j: Judge, pred: Callable) -> float:
	for n in j.playlist.notes:
		if n.type < 1 or n.type > 4:
			continue
		j.hit(n.time, Judge.DON)
		if pred.call(j.summary()):
			return n.time
	return -1.0


func test_normal_loops_by_beat() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	_check(fx, _at(fx, 1.0), "normal", 117, "第 1 拍：4 拍一輪的 1/4（471 × 0.25 ＝ 117.75）")
	_check(fx, _at(fx, 4.5), "normal", 58, "第 4.5 拍：第二輪的 1/8")
	assert_eq(_at(fx, 1.0).size(), 1, "沒滿魂：只有咚醬一筆")


func test_combo_plays_10combo_then_normal_restarts() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	fx.on_event(_ev(&"combo", 2.5, {"n": 10}))  # 不在整拍上：播完（4.5）不是 normal 一輪（4 拍）的倍數，「從第 0 張起」才分得出來
	_check(fx, _at(fx, 2.5), "10combo", 0, "觸發那一刻")
	_check(fx, _at(fx, 3.0), "10combo", 43, "2 拍一輪的 1/4（175 × 0.25）")
	_check(fx, _at(fx, 4.49), "10combo", 174, "最後（175 × 0.995）")
	_check(fx, _at(fx, 4.5), "normal", 0, "播完回 normal、從第 0 張起")
	_check(fx, _at(fx, 5.5), "normal", 117, "之後照循環")


func test_combo_in_gogo_is_skipped() -> void:
	var fx := _chara(_judge(GOGO_BODY))
	fx.on_event(_ev(&"combo", 9.0, {"n": 30}))
	_check(fx, _at(fx, 9.0), "gogo", 119, "Go-Go 中不播 10combo（gogo 從 Go-Go 開始的第 8 拍起：478 × 0.25）")


func test_combo_when_full_is_10combomax() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	fx.on_event(_ev(&"gauge", 1.0, {"clear": true, "full": true}))
	fx.on_event(_ev(&"combo", 5.0, {"n": 10}))
	_check(fx, _at(fx, 5.5), "10combomax", 63, "滿魂：10combomax（255 × 0.25）")
	fx.on_event(_ev(&"gauge", 6.0, {"clear": true, "full": false}))
	fx.on_event(_ev(&"combo", 9.0, {"n": 20}))
	_check(fx, _at(fx, 9.5), "10combo", 43, "掉出滿魂之後回 10combo")


func test_gogostart_from_the_bar_then_gogo_from_zero() -> void:
	var fx := _chara(_judge(GOGO_BODY))
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))  # 偵測到的那一幀比小節線晚
	_check(fx, _at(fx, 8.02), "gogostart", 2, "起點是 Go-Go 開始的小節線（第 8 拍），不是事件那一幀（215 × 0.01）")
	_check(fx, _at(fx, 8.5), "gogostart", 53, "2 拍一輪的 1/4")
	_check(fx, _at(fx, 10.0), "gogo", 0, "播完接 gogo、從第 0 張起")
	_check(fx, _at(fx, 11.0), "gogo", 119, "gogo 4 拍一輪")
	fx.on_event(_ev(&"gogo", 12.02, {"on": false}))
	_check(fx, _at(fx, 13.0), "normal", 117, "Go-Go 結束：normal 從結束的小節線（第 12 拍）起")


func test_gogostart_interrupts_10combo() -> void:
	var fx := _chara(_judge(GOGO_BODY))
	fx.on_event(_ev(&"combo", 7.5, {"n": 30}))
	_check(fx, _at(fx, 7.9), "10combo", 35, "前提：10combo 播到一半")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	_check(fx, _at(fx, 8.5), "gogostart", 53, "gogostart 打斷 10combo")


func test_balloon_hides_chara_and_skips_gogostart() -> void:
	# 氣球 5–7 秒（"0708"）打 1 下沒破 → 失敗的咚醬演到 7 + 1.1 拍；Go-Go 在第 8 拍開始時氣球咚醬還在 → 不播 gogostart
	var j := _judge("0000,\n0708,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n", "BALLOON:4\n")
	var fx := _chara(j)
	j.hit(5.5, Judge.DON)
	assert_eq(_at(fx, 5.6), [] as Array[Dictionary], "吹氣中：一般咚醬不畫")
	assert_eq(_at(fx, 8.05), [] as Array[Dictionary], "失敗的咚醬還在：不畫")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	_check(fx, _at(fx, 8.2), "gogo", 23, "氣球咚醬消失後直接 gogo、從 Go-Go 開始算（478 × 0.05）")
	assert_eq(_at(fx, 4.9).size(), 1, "氣球之前照畫")


func test_clear_plays_clearin_then_clear_loop() -> void:
	# clear 一輪改成 3 拍（測試用的皮膚是 2，跟 clearin 一樣長 → 「播完從第 0 張起」跟「從達標那一拍起」分不出來）
	var conf := CONF.duplicate()
	conf["clearMotionBeat"] = 3
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j, _skin(conf))
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.cleared)
	assert_gt(t, 0.0, "前提：打得到達標")
	fx.on_event(_ev(&"gauge", t, {"clear": true, "full": false}))
	_check(fx, _at(fx, t + 1.0), "clearin", 87, "clearin 2 拍的一半（175 × 0.5）")
	_check(fx, _at(fx, t + 2.0), "clear", 0, "播完接 clear、從第 0 張起")
	_check(fx, _at(fx, t + 2.75), "clear", 59, "clear 3 拍一輪（236 × 0.25）")


func test_full_soul_plays_soulin_and_glow_pulses() -> void:
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	assert_gt(t, 0.0, "前提：打得到滿魂")
	fx.on_event(_ev(&"gauge", t, {"clear": true, "full": true}))
	var items := _at(fx, t + 0.5)
	_check(fx, items, "soulin", 69, "soulin（279 × 0.25）")
	var g := _glow(items)
	assert_false(g.is_empty(), "滿魂：有光暈")
	if not g.is_empty():
		assert_eq(items.find(g), items.size() - 1, "光暈蓋在咚醬上（加算）")
		assert_eq(g.get("blend"), "add")
		assert_true((g["dst"] as Rect2).is_equal_approx(GLOW_RECT), "光暈位置 %s" % g["dst"])
		assert_almost_eq((g["mod"] as Color).a, _glow_alpha(t + 0.5), 1e-4)
	# 峰值與谷底
	var peak := ORIGIN + GLOW_PEAK + 107.0
	assert_almost_eq((_glow(_at(fx, peak))["mod"] as Color).a, GLOW_MAX, 1e-4, "峰值")
	assert_almost_eq((_glow(_at(fx, peak + 0.5))["mod"] as Color).a, GLOW_MIN, 1e-4, "半秒後谷底")
	assert_almost_eq((_glow(_at(fx, peak + 0.25))["mod"] as Color).a, (GLOW_MAX + GLOW_MIN) / 2.0, 1e-4, "三角波（線性）")
	_check(fx, _at(fx, t + 2.5), "clear", 59, "滿魂、Go-Go 外：soulin 播完接 clear")
	# 掉出滿魂：光暈立刻消失
	var nxt: float = -1.0
	for n in j.playlist.notes:
		if n.time > t + 0.01 and n.type >= 1 and n.type <= 4:
			nxt = n.time
			break
	j.update(nxt + 0.2)  # 下一顆漏掉
	assert_lt(j.summary().gauge, 100.0, "前提：掉出滿魂")
	assert_true(_glow(_at(fx, nxt + 0.2)).is_empty(), "掉出滿魂：沒有光暈")


func test_glow_follows_real_time_at_half_speed() -> void:
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	_hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	var now := 30.0
	assert_almost_eq((_glow(_at(fx, now, 0.5))["mod"] as Color).a, _glow_alpha(now, 0.5), 1e-4, "0.5 倍速：照實際秒")
	assert_almost_eq((_glow(_at(fx, now + 0.25, 0.5))["mod"] as Color).a, _glow_alpha(now + 0.25, 0.5), 1e-4)


func test_combo_cut_plays_miss_loop_then_combocut() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	fx.on_event(_ev(&"combo_cut", 2.3, {"n": 12}))
	_check(fx, _at(fx, 2.3), "miss_loop", 0, "不可那一刻起嘟嘴")
	_check(fx, _at(fx, 2.4), "miss_loop", 11, "miss_loop 1 拍一輪（117 × 0.1）")
	_check(fx, _at(fx, 2.99), "miss_loop", 80, "第 3 拍（再過半拍以上的第一個半拍格）之前都是 miss_loop")
	_check(fx, _at(fx, 3.0), "combocut", 0, "半拍格上換 combocut")
	_check(fx, _at(fx, 3.5), "combocut", 58, "combocut 2 拍（235 × 0.25）")
	_check(fx, _at(fx, 5.0), "normal", 0, "播完回 normal")


func test_soulin_interrupts_combocut() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	fx.on_event(_ev(&"combo_cut", 2.3, {"n": 12}))
	fx.on_event(_ev(&"gauge", 3.2, {"clear": true, "full": true}))
	_check(fx, _at(fx, 3.7), "soulin", 69, "soulin 打斷 combocut")


func test_same_frame_events_resolve_by_priority() -> void:
	# 同一幀：連段（先派）與達標（後派）→ clearin；反過來派也一樣
	for order: Array in [[&"combo", &"gauge"], [&"gauge", &"combo"]]:
		var fx := _chara(_judge(PLAIN_BODY))
		for ty: StringName in order:
			fx.on_event(_ev(ty, 3.0, {"n": 10} if ty == &"combo" else {"clear": true, "full": false}))
		_check(fx, _at(fx, 3.5), "clearin", 43, "%s 順序" % str(order))


func test_seek_into_gogo_keeps_loop_without_one_shots() -> void:
	# Go-Go 從第 11 拍開始（不是 4 的倍數）：「從這段 Go-Go 開始算」與「從第 0 拍算」才分得出來
	var fx := _chara(_judge(GOGO_ODD_BODY))
	fx.on_event(_ev(&"combo", 10.9, {"n": 30}))
	fx.reset()  # seek 到 Go-Go 裡
	_check(fx, _at(fx, 11.5), "gogo", 59, "不補播 gogostart、10combo；gogo 從這段 Go-Go 開始（第 11 拍）算（478 × 0.125；從第 0 拍算會是 418）")
	_check(fx, _at(fx, 14.0), "gogo", 358, "第 3 拍（478 × 0.75）；從第 0 拍算會是第 239 張")
	_check(fx, _at(fx, 17.0), "normal", 117, "Go-Go 之後（還沒有事件）：normal 照第一條小節線算")


func test_seek_after_clear_and_full_keeps_loop_and_glow() -> void:
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	fx.reset()  # 達標、滿魂之後 seek：不補播 clearin／soulin
	var items := _at(fx, t + 0.5)
	_check(fx, items, "clear", int(fposmod(t + 0.5, 2.0) / 2.0 * 236), "clear 循環照第一條小節線算")
	assert_false(_glow(items).is_empty(), "光暈從現況推")
	fx.on_event(_ev(&"gauge", t + 1.0, {"clear": true, "full": true}))
	_check(fx, _at(fx, t + 1.5), "clear", int(fposmod(t + 1.5, 2.0) / 2.0 * 236), "reset 後狀態沒變的事件不觸發 soulin")


func test_half_speed_follows_beat() -> void:
	var fx := _chara(_judge(PLAIN_BODY))
	fx.on_event(_ev(&"combo", 2.5, {"n": 10}))
	_check(fx, _at(fx, 3.0, 0.5), "10combo", 43, "0.5 倍速：同一個譜面時間同一張（照拍）")
	_check(fx, _at(fx, 4.49, 0.5), "10combo", 174, "0.5 倍速：一樣 2 拍（實際 4 秒）")
	_check(fx, _at(fx, 4.5, 0.5), "normal", 0, "0.5 倍速：播完回 normal")
	_check(fx, _at(fx, 5.5, 0.5), "normal", 117, "0.5 倍速：normal 也照拍")


func test_no_gogo_chart_does_not_load_gogo_motions() -> void:
	var skin := _skin()
	var fx := _chara(_judge(PLAIN_BODY), skin)
	assert_false(fx._motions.has("gogo") or fx._motions.has("gogostart"), "沒有 Go-Go 的譜不取 gogo、gogostart")
	assert_null(skin.cached_motion(DIR + "gogo", 3), "gogo 組放掉（release_group）")
	assert_null(skin.cached_motion(DIR + "gogostart", 3))
	assert_not_null(skin.cached_motion(DIR + "normal", 3), "core 組留著")
	var skin2 := _skin()
	var fx2 := _chara(_judge(GOGO_BODY), skin2)
	assert_true(fx2._motions.has("gogo") and fx2._motions.has("gogostart"), "有 Go-Go 的譜才取")


func test_missing_config_draws_and_loads_nothing() -> void:
	var skin := _skin({})
	var fx := _chara(_judge(GOGO_BODY), skin)
	assert_eq(_at(fx, 1.0), [] as Array[Dictionary], "沒有 Config.json：不畫")
	fx.on_event(_ev(&"combo", 2.0, {"n": 10}))
	assert_eq(_at(fx, 2.5), [] as Array[Dictionary])
	assert_false(skin.asked.has(MAX_EFFECT), "不載光暈")
	assert_null(skin.cached_motion(DIR + "normal", 3), "不取、而且放掉 core 組")


func test_missing_motion_dir_skips_that_motion() -> void:
	var skin := _skin(CONF, ["10combo"])
	var fx := _chara(_judge(PLAIN_BODY), skin)
	fx.on_event(_ev(&"combo", 2.0, {"n": 10}))
	assert_eq(_at(fx, 2.5), [] as Array[Dictionary], "缺 10combo 資料夾：那 2 拍不畫、不噴錯")
	_check(fx, _at(fx, 4.5), "normal", 58, "其他動作照畫")


func test_draw_list_is_repeatable() -> void:
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	_hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	fx.on_event(_ev(&"combo_cut", 30.3, {"n": 5}))
	var c := FxClock.make(j, 30.4, 1.0)
	var a := fx.draw_list(c)
	assert_eq(fx.draw_list(c), a, "同一個時鐘呼叫兩次同一份清單")
	assert_eq(a.size(), 2, "咚醬＋光暈")
	assert_eq(fx.layer(), EnsoView.Layer.CHARA)


func test_without_skin_or_judge_draws_nothing() -> void:
	var fx := FxChara.new()
	assert_eq(fx.draw_list(FxClock.make(null, 1.0, 1.0)), [] as Array[Dictionary], "沒 setup")
	fx.reset()
	fx.on_event(_ev(&"combo", 1.0, {"n": 10}))
	var c := FxContext.new()
	c.layout = Layout.load_default()
	fx.setup(c)
	assert_eq(fx.draw_list(FxClock.make(null, 1.0, 1.0)), [] as Array[Dictionary], "沒有皮膚")


func test_branch_switch_rescans_balloons() -> void:
	# 分岐換線時 Playlist 就地重建（revision++）：氣球要照新路線掃，不然換到沒有氣球的路線後一般咚醬還讓位給舊路線的氣球咚醬
	var j := _judge(BRANCH_BALLOON_BODY, "BALLOON:4\n")
	j.update(4.1)  # 分岐結算 → M 路線（有氣球）
	assert_eq(j.playlist.path_at(5.0), "M", "前提：進了 M")
	var fx := _chara(j)
	j.hit(5.5, Judge.DON)
	assert_eq(_at(fx, 6.0), [] as Array[Dictionary], "前提：M 路線吹氣中，一般咚醬讓位")
	j.playlist.switch("N", 0.0)
	_check(fx, _at(fx, 6.0), "normal", 235, "換到沒有氣球的 N 路線：一般咚醬照畫（舊路線的氣球不算；471 × 0.5）")
	j.playlist.switch("M", 4.0)
	assert_eq(_at(fx, 6.0), [] as Array[Dictionary], "換回 M：又讓位")


func test_branch_switch_rebuilds_balloon_list_once() -> void:
	# 換線（revision 變了）後氣球清單重建一次，之後每幀不再重掃；清單跟著新路線（不然每幀都掃整條 playlist.notes）
	var j := _judge(BRANCH_BALLOON_BODY, "BALLOON:4\n")
	j.update(4.1)
	var fx := _chara(j)
	assert_eq(fx._balloons.size(), 1, "前提：M 路線有一顆氣球")
	j.hit(5.5, Judge.DON)
	j.playlist.switch("N", 0.0)
	assert_ne(fx._balloons_rev, j.playlist.revision, "前提：換線後 revision 變了、元件還沒重建")
	_at(fx, 6.0)
	assert_eq(fx._balloons_rev, j.playlist.revision, "畫一幀就跟上新的 revision")
	assert_eq(fx._balloons.size(), 0, "N 路線沒有氣球")
	var list := fx._balloons
	_at(fx, 6.1)
	_at(fx, 6.2)
	assert_same(fx._balloons, list, "之後每幀不重建")
	j.playlist.switch("M", 4.0)
	assert_eq(_at(fx, 6.0), [] as Array[Dictionary], "換回 M：重建後氣球判斷仍正確（讓位）")
	assert_eq(fx._balloons.size(), 1)


func test_dropping_out_of_clear_restarts_normal_loop() -> void:
	# 達標後掉回未達標：normal 從掉出那一刻起算（照循環規則；原點不能還留在達標那一刻）
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.cleared)
	assert_gt(t, 0.0, "前提：打得到達標")
	fx.on_event(_ev(&"gauge", t, {"clear": true, "full": false}))
	j.update(39.0)  # 其餘全漏打 → 掉出達標
	assert_false(j.summary().cleared, "前提：掉出達標")
	var out := 30.3  # 不在整拍上、也不是 clearin 播完（t + 2）起算的整輪
	fx.on_event(_ev(&"gauge", out, {"clear": false, "full": false}))
	_check(fx, _at(fx, out + 1.0), "normal", 117, "掉出達標那一刻起 normal 從第 0 張算：1 拍＝一輪的 1/4（471 × 0.25）")
	_check(fx, _at(fx, out + 3.0), "normal", 353, "3 拍（471 × 0.75）")


func test_seek_into_gogo_origin_follows_branch_switch() -> void:
	# seek 後的 Go-Go 原點有快取：鍵要含 playlist.revision（換線就地重建小節：同一個 Go-Go 開始秒、但那一刻的拍數不同）
	var j := _judge(BRANCH_TEMPO_BODY)
	var fx := _chara(j)
	fx.reset()
	assert_eq(j.playlist.path_at(5.0), "N", "前提：在 N 路線")
	_check(fx, _at(fx, 5.0), "gogo", 119, "N：第 4 拍起的 Go-Go 過了 1 拍（478 × 0.25）")
	assert_almost_eq(fx._fb_at, 4.0, 1e-6, "原點存了快取")
	j.playlist.switch("M", 0.0)
	assert_eq(FxClock.make(j, 5.0, 1.0).beat, 7.0, "前提：M 路線第 5 秒是第 7 拍")
	_check(fx, _at(fx, 5.0), "gogo", 119, "換到 M：Go-Go 開始是第 6 拍，仍過了 1 拍（用舊快取會是 (7 − 4) ÷ 4）")


func test_lite_png_loads_only_normal_and_always_draws_normal() -> void:
	# 手機＋沒有皮膚包涵蓋咚醬：只載 normal；其他動作觸發時維持 normal 循環（gogo、10combo、clearin、combocut 都一樣）
	var j := _judge(GOGO_BODY)
	var fx := _lite_chara(j, true, false)
	assert_push_warning("沒有皮膚包涵蓋咚醬：手機上只載 normal", "警告一次，寫明原因")
	assert_eq(fx._motions.keys(), ["normal"], "只取 normal")
	var asked := (fx.ctx.skin as PackSkin).asked_motions
	assert_eq(asked.keys(), ["normal"], "只向動作快取要 normal（gogo 組、其他動作都不要）")
	_check(fx, _at(fx, 1.0), "normal", 117, "平常照 normal 循環")
	fx.on_event(_ev(&"combo", 2.5, {"n": 10}))
	_check(fx, _at(fx, 3.0), "normal", 353, "10combo 觸發：維持 normal（3 拍 471 × 0.75）")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	_check(fx, _at(fx, 9.0), "normal", 117, "Go-Go：維持 normal、不播 gogostart／gogo（第 9 拍 471 × 0.25）")
	fx.on_event(_ev(&"gauge", 9.5, {"clear": true, "full": true}))
	fx.on_event(_ev(&"combo_cut", 10.3, {"n": 12}))
	_check(fx, _at(fx, 10.5), "normal", 294, "達標、滿魂、斷連：維持 normal（第 10.5 拍：2.5 拍 471 × 0.625）")
	fx.reset()
	_check(fx, _at(fx, 9.0), "normal", 117, "seek 進 Go-Go 後也是 normal")


func test_lite_png_in_pack_loads_everything() -> void:
	var fx := _lite_chara(_judge(GOGO_BODY), true, true)
	assert_push_warning_count(0)
	assert_eq(fx._motions.size(), CORE_COUNT + 2, "包涵蓋咚醬：全部照常（8 ＋ gogo、gogostart）")
	fx.on_event(_ev(&"combo", 2.5, {"n": 10}))
	_check(fx, _at(fx, 3.0), "10combo", 43, "一次性動作照常")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	_check(fx, _at(fx, 8.5), "gogostart", 53, "gogostart 照常")


func test_lite_png_with_core_pack_only_skips_gogo_group() -> void:
	# core 包可用、gogo 包壞掉（has_group_pack 假）：手機上 gogo 組不走 PNG（約 115MB）→ 不載、警告一次；core 照常
	var fx := _lite_chara(_judge(GOGO_BODY), true, true, false)
	assert_push_warning_count(1, "警告一次")
	assert_eq(fx._motions.size(), CORE_COUNT, "只有 core 組（8 個動作）")
	assert_false(fx._motions.has("gogo"), "沒載 gogo")
	assert_false(fx._motions.has("gogostart"), "沒載 gogostart")
	assert_false(fx._lite, "core 包可用：不是只載 normal 的模式")
	assert_false((fx.ctx.skin as PackSkin).asked_motions.has("gogo"), "也沒向動作快取要 gogo")
	fx.on_event(_ev(&"combo", 2.5, {"n": 10}))
	_check(fx, _at(fx, 3.0), "10combo", 43, "core 的一次性動作照常")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	assert_eq(_at(fx, 9.0), [] as Array[Dictionary], "Go-Go 中沒有 gogo 動作：照「缺動作就不畫」的既有退路（不炸）")


func test_desktop_png_loads_gogo_even_without_gogo_pack() -> void:
	# 桌面（lite_png 假）：gogo 組走 PNG 是現況，不受 gogo 包有沒有影響
	var fx := _lite_chara(_judge(GOGO_BODY), false, true, false)
	assert_push_warning_count(0)
	assert_eq(fx._motions.size(), CORE_COUNT + 2, "桌面照舊全載")


func test_png_on_desktop_loads_everything() -> void:
	var fx := _lite_chara(_judge(GOGO_BODY), false, false)
	assert_push_warning_count(0)
	assert_eq(fx._motions.size(), CORE_COUNT + 2, "桌面 PNG 路徑（現況）：全部照常")
	fx.on_event(_ev(&"gogo", 8.02, {"on": true}))
	_check(fx, _at(fx, 8.5), "gogostart", 53, "gogostart 照常")
	_check(fx, _at(fx, 11.0), "gogo", 119, "gogo 照常")
	assert_false(fx._lite)


var _settings_path := ""


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_fx_chara_%d.json" % Time.get_ticks_usec())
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


func test_default_lite_flag_follows_mobile_feature() -> void:
	assert_eq(FxChara.new().lite_png, OS.has_feature("mobile"), "預設值：在手機上才開")


func test_motion_items_are_tinted_glow_is_not() -> void:
	# 咚醬的動作貼圖畫的時候換色（CharaTint：素材紅臉青身 → 青臉紅身）；滿魂光暈照原色加算（光暈不換色）
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	var items := _at(fx, 1.0)
	assert_eq(items.size(), 1, "前提：normal 一筆")
	assert_eq(items[0].get("fx"), CharaTint.FX, "動作貼圖帶換色標記")
	assert_false(items[0].has("blend"), "換色走一般混色")
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	fx.on_event(_ev(&"gauge", t, {"clear": true, "full": true}))
	items = _at(fx, t + 0.5)
	var g := _glow(items)
	assert_false(g.is_empty(), "前提：滿魂有光暈")
	assert_eq(items[0].get("fx"), CharaTint.FX, "滿魂時咚醬也換色")
	assert_false(g.has("fx"), "光暈不換色")


func test_lite_png_normal_is_tinted() -> void:
	# 手機 PNG 路徑只載 normal（lite_png）：也一樣換色（換色在畫的時候做，跟走包或 PNG 無關）
	var fx := _lite_chara(_judge(GOGO_BODY), true, false)
	assert_push_warning("沒有皮膚包涵蓋咚醬：手機上只載 normal", "前提：lite 模式")
	var items := _at(fx, 1.0)
	assert_eq(items.size(), 1)
	assert_eq(items[0].get("fx"), CharaTint.FX)


func test_don_setting_skips_tint_on_motion_but_katsu_keeps_it() -> void:
	_write_settings({"chara": "don"})
	var items := _at(_chara(_judge(PLAIN_BODY)), 1.0)
	assert_eq(items.size(), 1, "前提：normal 一筆")
	assert_eq(items[0].get("fx", ""), "", "chara=don → 不換色")
	_write_settings({"chara": "katsu"})
	items = _at(_chara(_judge(PLAIN_BODY)), 1.0)
	assert_eq(items[0].get("fx", ""), CharaTint.FX, "chara=katsu → 換色")


func test_don_setting_skips_tint_with_glow_too() -> void:
	_write_settings({"chara": "don"})
	var j := _judge(PLAIN_BODY)
	var fx := _chara(j)
	var t := _hit_until(j, func(s: Judge.Summary) -> bool: return s.gauge >= 100.0)
	fx.on_event(_ev(&"gauge", t, {"clear": true, "full": true}))
	var items := _at(fx, t + 0.5)
	assert_false(_glow(items).is_empty(), "前提：滿魂有光暈")
	assert_eq(items[0].get("fx", ""), "", "咚醬不換色")
	assert_false(_glow(items).has("fx"), "光暈本來就不換色")


func test_chara_setting_read_once_at_setup() -> void:
	# setup 讀一次：演奏中改設定檔不影響這一局（draw_list 不讀檔）
	_write_settings({"chara": "don"})
	var fx := _chara(_judge(PLAIN_BODY))
	assert_eq(_at(fx, 1.0)[0].get("fx", ""), "", "前提：setup 時 chara=don → 不換色")
	_write_settings({"chara": "katsu"})
	assert_eq(_at(fx, 2.0)[0].get("fx", ""), "", "改檔之後這一局照舊")
	_write_settings({"chara": "katsu"})
	var fx2 := _chara(_judge(PLAIN_BODY))
	_write_settings({"chara": "don"})
	assert_eq(_at(fx2, 1.0)[0].get("fx", ""), CharaTint.FX, "反方向也一樣")
