extends GutTest

# 咚醬的狀態機：觸發 → 一次性動作、優先序、播完回哪個循環、斷連的半拍格。
# 期望值是測試自己的一份，不讀 CharaState 的常數。

## 皮膚的 *MotionBeat
const BEATS := {
	"normal": 4.0, "gogo": 4.0, "clear": 2.0, "miss_loop": 1.0,
	"10combo": 2.0, "10combomax": 2.0, "gogostart": 2.0, "clearin": 2.0, "soulin": 2.0, "combocut": 2.0,
}


func test_beats_from_config_with_defaults() -> void:
	assert_eq(CharaState.beats_of({}), BEATS, "沒有設定檔：皮膚的值")
	var b := CharaState.beats_of({"normalMotionBeat": 8, "goGoMotionMotionBeat": 3.5, "combo10MotionBeat": 1,
			"combo10MaxMotionBeat": 0, "goGoStartMotionBeat": "x", "clearInMotionBeat": 3, "clearMotionBeat": 6,
			"soulInMotionBeat": 4, "comboCutMotionBeat": 5, "missLoopMotionBeat": 0.5})
	assert_eq(b["normal"], 8.0)
	assert_eq(b["gogo"], 3.5)
	assert_eq(b["10combo"], 1.0)
	assert_eq(b["10combomax"], 2.0, "0 → 預設")
	assert_eq(b["gogostart"], 2.0, "不是數字 → 預設")
	assert_eq(b["clearin"], 3.0)
	assert_eq(b["clear"], 6.0)
	assert_eq(b["soulin"], 4.0)
	assert_eq(b["combocut"], 5.0)
	assert_eq(b["miss_loop"], 0.5)


func test_loop_follows_state() -> void:
	assert_eq(CharaState.loop_motion(false, false), "normal")
	assert_eq(CharaState.loop_motion(false, true), "clear", "達標（含滿魂）")
	assert_eq(CharaState.loop_motion(true, false), "gogo")
	assert_eq(CharaState.loop_motion(true, true), "gogo", "Go-Go 優先於達標")


func test_combo_shot() -> void:
	assert_eq(CharaState.combo_shot(12.5, false, false), {"motion": "10combo", "beat": 12.5})
	assert_eq(CharaState.combo_shot(12.5, false, true), {"motion": "10combomax", "beat": 12.5}, "滿魂")
	assert_eq(CharaState.combo_shot(12.5, true, false), {}, "Go-Go 中不播")
	assert_eq(CharaState.combo_shot(12.5, true, true), {}, "Go-Go 中滿魂也不播")


func test_cut_waits_for_a_half_beat_grid_at_least_half_a_beat_later() -> void:
	# 不可的那一拍 → combocut 的起點拍
	for c: Array in [[74.4344, 75.0], [76.9400, 77.5], [409.2011, 410.0], [10.0, 10.5], [10.49, 11.0], [10.51, 11.5]]:
		var s := CharaState.cut_shot(c[0])
		assert_almost_eq(float(s["beat"]), c[1], 1e-9, "不可在第 %s 拍" % c[0])
		assert_eq(s["motion"], "combocut")
		assert_eq(s["pre"], "miss_loop")
		assert_almost_eq(float(s["pre_beat"]), c[0], 1e-9)


func test_pick_one_shot_then_loop_restarts_from_zero() -> void:
	var shot := {"motion": "10combo", "beat": 10.5}  # 播完在 12.5：不是 normal 一輪（4 拍）的倍數
	var p := CharaState.pick(11.0, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "10combo")
	assert_almost_eq(float(p["progress"]), 0.25, 1e-9)
	p = CharaState.pick(12.499, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "10combo", "2 拍內")
	p = CharaState.pick(12.5, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "normal", "播完回循環")
	assert_almost_eq(float(p["progress"]), 0.0, 1e-9, "循環從第 0 張起（10combo 後 normal、clearin 後 clear、soulin 後 gogo／clear 都是）")
	p = CharaState.pick(13.5, shot, "normal", NAN, 0.0, BEATS)
	assert_almost_eq(float(p["progress"]), 0.25, 1e-9, "normal 一輪 4 拍")


func test_pick_loop_origin() -> void:
	# 循環種類換掉的那一刻（Go-Go 開始、結束、達標）比一次性動作播完晚 → 從那一刻起
	var p := CharaState.pick(21.0, {"motion": "10combo", "beat": 10.0}, "clear", 20.0, 0.0, BEATS)
	assert_almost_eq(float(p["progress"]), 0.5, 1e-9, "clear 一輪 2 拍、從第 20 拍起")
	# 一次性動作播完比較晚 → 從播完起（Go-Go 結束在 10combo 中）
	p = CharaState.pick(13.0, {"motion": "10combo", "beat": 10.5}, "normal", 11.0, 0.0, BEATS)
	assert_almost_eq(float(p["progress"]), 0.125, 1e-9, "從 12.5 拍起過了 0.5 拍")
	# 不知道（seek 之後）→ 後備原點
	p = CharaState.pick(7.0, {}, "gogo", NAN, 4.0, BEATS)
	assert_eq(p["motion"], "gogo")
	assert_almost_eq(float(p["progress"]), 0.75, 1e-9)
	p = CharaState.pick(7.0, {}, "normal", NAN, 0.0, BEATS)
	assert_almost_eq(float(p["progress"]), 0.75, 1e-9, "normal 後備＝第 0 拍（第一條小節線）")


func test_pick_cut_plays_miss_loop_first() -> void:
	var shot := CharaState.cut_shot(74.4344)  # combocut 從 75.0
	var p := CharaState.pick(74.4344, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "miss_loop", "不可那一刻起")
	assert_almost_eq(float(p["progress"]), 0.0, 1e-9)
	p = CharaState.pick(74.9, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "miss_loop")
	assert_almost_eq(float(p["progress"]), fposmod(74.9 - 74.4344, 1.0), 1e-9, "miss_loop 一輪 1 拍、從不可那一刻起")
	p = CharaState.pick(75.0, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "combocut", "半拍格上換 combocut")
	assert_almost_eq(float(p["progress"]), 0.0, 1e-9)
	p = CharaState.pick(77.0, shot, "normal", NAN, 0.0, BEATS)
	assert_eq(p["motion"], "normal", "combocut 2 拍後回循環")
	assert_almost_eq(float(p["progress"]), 0.0, 1e-9)


func test_later_trigger_interrupts() -> void:
	var c10 := {"motion": "10combo", "beat": 10.0}
	assert_true(CharaState.replaces({}, c10), "沒在播 → 播")
	assert_false(CharaState.replaces(c10, {}), "Go-Go 中的連段（{}）不打斷")
	assert_true(CharaState.replaces(c10, {"motion": "gogostart", "beat": 11.0}), "gogostart 打斷 10combo")
	assert_true(CharaState.replaces(c10, {"motion": "clearin", "beat": 11.6}), "clearin 打斷 10combo")
	assert_true(CharaState.replaces(CharaState.cut_shot(20.0), {"motion": "soulin", "beat": 21.1}), "soulin 打斷 combocut")
	assert_true(CharaState.replaces({"motion": "clearin", "beat": 10.0}, {"motion": "10combo", "beat": 11.0}), "後來的連段也打斷")
	assert_false(CharaState.replaces({"motion": "gogostart", "beat": 12.0}, {"motion": "10combo", "beat": 11.5}), "起點比較早的不取代")


func test_same_beat_priority() -> void:
	# 同一幀的事件派送順序是 連段 → Go-Go → 魂槽；優先序不靠順序：兩個方向都要對
	var pairs := [["10combo", "clearin"], ["10combo", "soulin"], ["clearin", "soulin"], ["10combomax", "gogostart"],
			["10combo", "combocut"], ["combocut", "gogostart"], ["gogostart", "clearin"]]
	for pr: Array in pairs:
		var lo := {"motion": pr[0], "beat": 5.0}
		var hi := {"motion": pr[1], "beat": 5.0}
		if pr[1] == "combocut":
			hi = CharaState.cut_shot(5.0)
			hi["pre_beat"] = 5.0
		if pr[0] == "combocut":
			lo = CharaState.cut_shot(5.0)
		assert_true(CharaState.replaces(lo, hi), "%s 在 %s 之後到 → %s" % [pr[1], pr[0], pr[1]])
		assert_false(CharaState.replaces(hi, lo), "%s 在 %s 之後到 → 還是 %s" % [pr[0], pr[1], pr[1]])
