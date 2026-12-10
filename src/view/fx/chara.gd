class_name FxChara
extends FxComponent
## 左上的一般姿勢咚醬：normal／10combo／10combomax／gogostart／gogo／clearin／clear／soulin／miss_loop／combocut，
## 加滿魂的光暈 Chara/Max_Effect.png。演哪個動作由 CharaState（純邏輯，轉移表與優先序寫在那個檔頭）決定。
## 時鐘：咚醬照**拍**（clock.beat；皮膚 Config.json 的 *MotionBeat，練習變速時跟著變慢）；光暈的閃爍照**實際秒**（clock.real 系，跟背景同一個原點＋FxContext.phase_shift）。
##
## - 素材：Image/99.Common/Chara/01.DonChan/<動作>/ → CharaMotion（隔 3，SkinPack.chara_every），由 SkinLoader 依目錄快取、跟 FxBalloonChara 共用同一份。
##   **每局（setup）向 SkinLoader 取、不跨局握著**：core 組（8 動作）一律取；gogo 組（gogo、gogostart）只有譜面有 Go-Go 才取，沒有就 release_group()。
##   缺 Config.json → 整個不畫、不載（core、gogo 兩組都放掉）。缺某個動作資料夾 → 那個動作的時候不畫。
## - 位置：Config 的 ensoGameX／Y[0]＝(−83,−111) 是 820×599 畫布的左上，×ensoGameNormalScale 0.81。
## - 狀態從現況推：循環（gogo／clear／normal）看 clock.gogo 與 ctx.judge.summary().cleared；光暈看魂槽 ≥100。事件只取「這一下的時刻」（換成拍）：
##   combo（10 的倍數）、combo_cut（斷連）、gogo（開始：gogostart 從 clock.gogo_start 那條小節線起）、gauge（達標 clearin、滿魂 soulin）。
##   seek／A-B（reset）之後一次性動作不補播；循環的原點不知道 → gogo 從這段 Go-Go 開始的拍、其他從第 0 拍算。
## - 氣球演出時（FxBalloonChara 有畫）一般咚醬與光暈都不畫；Go-Go 開始那一刻氣球咚醬還在 → 不播 gogostart。
## - 滿魂：光暈 Max_Effect.png（440×320）以中心 GLOW_CENTER、×GLOW_SCALE、加算畫在咚醬上；不透明度是 1 秒一輪的三角波 GLOW_MIN–GLOW_MAX。
##   素材看起來「全身變白」就是這層加算（黑框 → 金、青臉 → 白）。Max_Effect_Star 沒畫。
## - 圖層：CHARA，排在判定數面板（半透明蓋在咚醬上）與加分字之前。光暈在面板之下。
## - 配色：素材是紅臉青身、畫面要青臉紅身 → 動作貼圖帶 "fx": CharaTint.FX，畫的時候換色（規則在 chara_tint.gd）；光暈不換。
##   "chara" 設定是 don 時不換色（"fx" 為 ""）；setup 讀一次。

const CHARA_DIR := "Image/99.Common/Chara/01.DonChan"
const CORE_GROUP := "chara/01.DonChan/core"
const GOGO_GROUP := "chara/01.DonChan/gogo"
const CORE_MOTIONS := ["normal", "10combo", "10combomax", "clearin", "clear", "soulin", "combocut", "miss_loop"]
const GOGO_MOTIONS := ["gogo", "gogostart"]
const MAX_EFFECT := SkinLoader.IMG + "Chara/Max_Effect.png"

## Config.json 缺鍵時用的（測試用皮膚的值）
const DEFAULT_POS := Vector2(-83, -111)
const DEFAULT_SCALE := 0.81
## 光暈：中心與縮放
const GLOW_CENTER := Vector2(256, 160)
const GLOW_SCALE := 1.04
## 不透明度三角波：峰值 GLOW_MAX、谷底 GLOW_MIN、一輪 GLOW_PERIOD 實際秒；峰值落在「從 FxBackground.PHASE_ORIGIN 起的實際秒」≡ GLOW_PEAK（對一輪取餘；
## 滿魂掉出又回來相位不重來 → 不是從滿魂那一刻起算）
const GLOW_MAX := 0.689
const GLOW_MIN := 0.395
const GLOW_PERIOD := 1.0
const GLOW_PEAK := 0.5817

## 手機上走 PNG（沒有皮膚包涵蓋）會放不下（RGBA8 比 ASTC 大 4 倍；PNG 路徑照樣裁切，但 10 個動作全載仍太大）：
## core 組沒有包 → 只載 normal 循環；core 有包但 gogo 組沒有包（例：gogo 包被截斷）→ 不載 gogo 組（Go-Go 中照沒有 gogo 動作的既有退路畫），警告一次。
## 旗標開在元件上，測試可改；桌面的 PNG 路徑照常載全部（桌面渲染工具靠它）
var lite_png := OS.has_feature("mobile")

## 這一局取到的動作（名稱 → CharaMotion）；空＝不畫
var _motions := {}
var _conf := {}
var _beats := {}
var _pos := DEFAULT_POS
var _scale := DEFAULT_SCALE
var _has_balloons := false
## 咚醬貼圖的 "fx"（setup 讀 chara 設定：katsu 換色、don ""）
var _tint_fx := CharaTint.FX
var _balloons: Array[TjaChart.Note] = []  # 這一局路線的氣球（FxBalloonChara.show_at 只掃它們）
var _balloons_rev := -1
## 一次性動作（CharaState 的 shot）
var _shot := {}
## 循環種類換掉的那一拍（NAN＝不知道：reset 之後）
var _loop_from := NAN
## 這一局只有 normal（見 lite_png）：一次性動作與其他循環都不演，一律 normal 循環
var _lite := false
## 上一個魂槽事件時的達標／滿魂（判斷「剛跨過」）
var _clear := false
var _full := false
## seek 後人在 Go-Go 中時的循環原點快取（鍵＝這段 Go-Go 的開始秒＋playlist.revision：分岐換線會就地重建小節）
var _fb_at := NAN
var _fb_rev := -1
var _fb_beat := 0.0


func layer() -> int:
	return EnsoView.Layer.CHARA


func setup(c: FxContext) -> void:
	super(c)
	_tint_fx = CharaTint.fx_from_settings()
	_motions = {}
	_conf = {}
	_lite = false
	_has_balloons = false
	_balloons = []
	if c.skin != null:
		_conf = c.skin.config(CHARA_DIR)
		var gogo := not _conf.is_empty() and c.has_gogo()
		if _conf.is_empty():
			c.skin.release_group(CORE_GROUP)
		else:
			_lite = lite_png and not c.skin.has_group_pack(CORE_GROUP)
			if _lite:
				push_warning("沒有皮膚包涵蓋咚醬：手機上只載 normal（%s）" % CORE_GROUP)
			_take(c.skin, CORE_GROUP, ["normal"] if _lite else CORE_MOTIONS)
		if gogo and not _lite and lite_png and not c.skin.has_group_pack(GOGO_GROUP):
			push_warning("沒有皮膚包涵蓋咚醬的 Go-Go 組：手機上不載 gogo／gogostart（%s）" % GOGO_GROUP)
			c.skin.release_group(GOGO_GROUP)
		elif gogo and not _lite:
			_take(c.skin, GOGO_GROUP, GOGO_MOTIONS)
		else:
			c.skin.release_group(GOGO_GROUP)
	if not _motions.is_empty():
		_beats = CharaState.beats_of(_conf)
		var xs: Array = _conf.get("ensoGameX", [])
		var ys: Array = _conf.get("ensoGameY", [])
		_pos = Vector2(float(xs[0]) if not xs.is_empty() else DEFAULT_POS.x, float(ys[0]) if not ys.is_empty() else DEFAULT_POS.y)
		_scale = float(_conf.get("ensoGameNormalScale", DEFAULT_SCALE))
		_has_balloons = BalloonShow.has_breakable(c.judge)
		if _has_balloons:
			_scan_balloons()
		tex(MAX_EFFECT)
	reset()


func _take(skin: SkinLoader, group: String, motions: Array) -> void:
	skin.load_group(group)
	for m: String in motions:
		_motions[m] = CharaMotion.load(skin, CHARA_DIR.path_join(m), SkinPack.chara_every(m))


func reset() -> void:
	_shot = {}
	_loop_from = NAN
	_fb_at = NAN
	_clear = false
	_full = false
	if ctx != null and ctx.judge != null:
		var s := ctx.judge.summary()
		_clear = s.cleared
		_full = s.gauge >= 100.0


func on_event(ev: Dictionary) -> void:
	if _motions.is_empty() or ctx.judge == null or _lite:
		return
	match ev["type"]:
		&"combo":
			var c := FxClock.make(ctx.judge, float(ev["t"]), 1.0)
			_push(CharaState.combo_shot(c.beat, c.gogo, _full))
		&"combo_cut":
			_push(CharaState.cut_shot(FxClock.make(ctx.judge, float(ev["t"]), 1.0).beat))
		&"gogo":
			var c := FxClock.make(ctx.judge, float(ev["t"]), 1.0)
			var edge := c.gogo_start if bool(ev["on"]) else c.gogo_end
			if is_inf(edge):
				edge = float(ev["t"])
			var at := FxClock.make(ctx.judge, edge, 1.0)
			_loop_from = at.beat
			if bool(ev["on"]) and not _balloon_showing(at):
				_push({"motion": "gogostart", "beat": at.beat})
		&"gauge":
			var c := FxClock.make(ctx.judge, float(ev["t"]), 1.0)
			var clear := bool(ev["clear"])
			var full := bool(ev["full"])
			if clear != _clear and not c.gogo:
				_loop_from = c.beat
			if clear and not _clear:
				_push({"motion": "clearin", "beat": c.beat})
			if full and not _full:
				_push({"motion": "soulin", "beat": c.beat})
			_clear = clear
			_full = full


func _push(shot: Dictionary) -> void:
	if CharaState.replaces(_shot, shot):
		_shot = shot


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _motions.is_empty() or ctx.judge == null:
		return out
	if _balloon_showing(clock):
		return out
	var s := ctx.judge.summary()
	var fallback := 0.0
	if is_nan(_loop_from) and clock.gogo and not is_inf(clock.gogo_start) and not _lite:
		if clock.gogo_start != _fb_at or ctx.judge.playlist.revision != _fb_rev:
			_fb_at = clock.gogo_start
			_fb_rev = ctx.judge.playlist.revision
			_fb_beat = FxClock.make(ctx.judge, _fb_at, 1.0).beat
		fallback = _fb_beat
	var p := CharaState.pick(clock.beat, _shot, "normal" if _lite else CharaState.loop_motion(clock.gogo, s.cleared), _loop_from, fallback, _beats)
	var m: CharaMotion = _motions.get(p["motion"])
	if m != null and m.count() > 0:
		var i := mini(int(float(p["progress"]) * m.count()), m.count() - 1)
		var t := m.texture_at(i)
		if t != null:
			out.append({"tex": t, "dst": Rect2(_pos + m.offset_at(i) * _scale, Vector2(t.get_size()) * _scale), "fx": _tint_fx})
	if s.gauge >= 100.0:
		var g := tex(MAX_EFFECT)
		if g != null:
			var size := Vector2(g.get_size()) * GLOW_SCALE
			out.append({"tex": MAX_EFFECT, "dst": Rect2(GLOW_CENTER - size / 2.0, size), "blend": "add",
					"mod": Color(1, 1, 1, glow_alpha(clock.age_of(FxBackground.PHASE_ORIGIN) + ctx.phase_shift))})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([MAX_EFFECT]) if not _motions.is_empty() else PackedStringArray()


## 光暈的不透明度：t＝從背景原點起的實際秒（＋變速的相位修正）
static func glow_alpha(t: float) -> float:
	var ph := fposmod(t - GLOW_PEAK, GLOW_PERIOD) / GLOW_PERIOD
	return GLOW_MIN + (GLOW_MAX - GLOW_MIN) * absf(1.0 - 2.0 * ph)


## 氣球咚醬這一刻有沒有畫（有就讓位）
func _balloon_showing(clock: FxClock) -> bool:
	if not _has_balloons:
		return false
	if ctx.judge.playlist.revision != _balloons_rev:
		_scan_balloons()  # 分岐換線：Playlist 就地重建，清單照新路線重掃一次（之後每幀不再掃整條譜）
	return not FxBalloonChara.show_at(_balloons, ctx.judge, clock, _conf).is_empty()


func _scan_balloons() -> void:
	_balloons = []
	for n in ctx.judge.playlist.notes:
		if n.type == 7 or n.type == 9:
			_balloons.append(n)
	_balloons_rev = ctx.judge.playlist.revision
