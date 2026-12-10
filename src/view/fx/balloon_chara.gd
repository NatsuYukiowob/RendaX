class_name FxBalloonChara
extends FxComponent
## 氣球演出的咚醬（選配素材：皮膚沒有就不畫）：第一下打中起，抱著大鼓吹氣球（balloon_breaking），打破時 balloon_broke、
## 時間到 balloon_miss。動作名 → CharaMotion（每幀已裁到不透明範圍、記下位移；breaking 不隔幀、broke／miss 隔 3，SkinPack.CHARA_EVERY），
## 譜面有打得破的氣球才載（皮膚包的 chara/01.DonChan/balloon 組；PNG 路徑 112 張、裁切後 RGBA8 47.0MB，10⁶；原本全幀 257 張 111.0MB）。**每局（setup）向 SkinLoader 取、不跨局握著**：
## 沒有氣球的譜 setup 時 release_group()，換曲就放得掉。
## 狀態取 BalloonShow（同 FxBalloonPopup）；事件只拿來取「這一下的時刻」（吹氣的動作）。
## 清單的 "tex" 直接放 CharaMotion 的 Texture2D（不在 SkinLoader.texture() 的快取裡，見 fx_component.gd 檔頭）。
##
## 畫出來的咚醬是紅身青臉，
## 素材是青身紅臉 → 清單項目帶 "fx": CharaTint.FX，畫的時候換色（規則在 chara_tint.gd）；"chara" 設定是 don 時不換色（"fx" 為 ""，setup 讀一次）。
## - 位置：角色 Config.json 的 ensoGameBalloonX/Y[0]＝(213,−8) 是 820×599 原畫布的左上，×ensoGameBalloonScale 0.95；
##   位移 (0,0)（每幀）。設定檔沒有的值用這組。
## - 吹氣（balloon_breaking 39 幀，第 18／19／38 幀是同一張「休息」姿勢）：每一下打中後第 0 幀第 0 張、第 1 幀第 22 張、第 2 幀起休息。BREAK_FRAMES。
##   皮膚沒有它的 *MotionBeat → 照實際時間（60fps 幀）。
## - 打破、失敗：動作在 Config 的 balloonBrokeMotionBeat／balloonMissMotionBeat（都是 1）拍內播完一輪（打破 123 張／失敗 95 張，
##   每幀前進 7.5／6 張 ＝ 一拍 16.36 幀播完），之後停在最後一張；從那一段開始起第 18 幀（≈1.1 拍，END_REF_FRAME）消失。
##   打破從打滿那一下起算、失敗從氣球的結束時間起算。
##   失敗的最後兩幀淡出 MISS_FADE（打破沒有）。時長用拍（Config 有 Beat 欄位），停住與淡出的長度也照拍換算。
## - 一下都沒打不出現（同 FxBalloonPopup）。
## - 圖層：咚醬蓋在軌道（音符）與太鼓面板上、在連打扇子之下 → EnsoView.COMPONENTS 排在 combo_banner 之後、roll_fan 之前（橫幅 → 咚醬 → 扇子 → 氣球彈出物）。

const CHARA_DIR := "Image/99.Common/Chara/01.DonChan"
const CHARA_MOTIONS := ["balloon_breaking", "balloon_broke", "balloon_miss"]
const GROUP := "chara/01.DonChan/balloon"

## Config.json 讀不到時用的（跟測試用的皮膚的設定一致）
const DEFAULT_POS := Vector2(213, -8)
const DEFAULT_SCALE := 0.95
const DEFAULT_MOTION_BEAT := 1.0
## 吹氣：每一下之後第 f 幀畫第幾張；表跑完就是休息那張
const BREAK_FRAMES: Array[int] = [0, 22]
const BREAK_REST := 38
## 打破、失敗的停住與淡出的數值以 BPM 220 的幀為基準；照拍換算：拍數 × REF_FRAMES_PER_BEAT ＝基準的第幾幀（ref 幀）
const REF_FRAMES_PER_BEAT := 3600.0 / 220.0
## 從那一段開始起第幾個 ref 幀消失（18 ≈ 1.1 拍）
const END_REF_FRAME := 18
## 失敗的淡出：第 16、17 個 ref 幀的不透明度
const MISS_FADE_FROM := 16
const MISS_FADE: Array[float] = [0.9, 0.76]

var _chara := {}
var _chara_conf := {}  # 角色的 Config.json（ensoGameBalloonX/Y、ensoGameBalloonScale、balloon*MotionBeat）
var _hit_t: float = 0.0  # 最近一個 balloon_hit 的譜面秒
var _hit_note: TjaChart.Note = null
var _has_balloons := false  # setup 時記下這張譜有沒有打得破的氣球：沒有就不每幀掃音符
var _tint_fx := CharaTint.FX  # 咚醬貼圖的 "fx"（setup 讀 chara 設定：katsu 換色、don ""）


func layer() -> int:
	return EnsoView.Layer.POPUP


## 每局重新向 SkinLoader 取（SkinLoader 依目錄快取：重打同一首不重讀）；不跨局握著，沒有氣球的譜放掉那一組。
## CharaMotion 建貼圖時就上傳了，不用另外預熱
func setup(c: FxContext) -> void:
	super(c)
	_tint_fx = CharaTint.fx_from_settings()
	_has_balloons = BalloonShow.has_breakable(c.judge)
	_chara = {}
	_chara_conf = {}
	if c.skin == null:
		return
	if not _has_balloons:
		c.skin.release_group(GROUP)
		return
	var t0 := Time.get_ticks_msec()
	_chara_conf = c.skin.config(CHARA_DIR)
	c.skin.load_group(GROUP)
	var frames := 0
	for m: String in CHARA_MOTIONS:
		_chara[m] = CharaMotion.load(c.skin, CHARA_DIR.path_join(m), SkinPack.chara_every(m))
		frames += (_chara[m] as CharaMotion).frames.size()
	print("chara: %d 幀，%d ms，材質記憶體 %.0f MB" % [frames, Time.get_ticks_msec() - t0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6])


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"balloon_hit":
		_hit_t = float(ev["t"])
		_hit_note = ev.get("note")


func reset() -> void:
	_hit_t = 0.0
	_hit_note = null


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ctx == null or ctx.judge == null or _chara.is_empty() or not _has_balloons:
		return out
	var st := show_at(ctx.judge.playlist.notes, ctx.judge, clock, _chara_conf)
	match int(st.get("phase", BalloonShow.Phase.NONE)):
		BalloonShow.Phase.BREAKING:
			var i := BREAK_REST
			var s: Dictionary = st["show"]
			if _hit_note != null and _hit_note == s["note"]:
				var f := anim_frame(clock.age_of(_hit_t))
				if f < BREAK_FRAMES.size():
					i = BREAK_FRAMES[f]
			_frame(out, "balloon_breaking", i, 1.0)
		BalloonShow.Phase.BROKE:
			_frame(out, "balloon_broke", _index("balloon_broke", float(st["beats"]) / _beat(_chara_conf, "balloonBrokeMotionBeat")), 1.0)
		BalloonShow.Phase.MISS:
			var k := int(st["ref_frame"]) - MISS_FADE_FROM
			var a: float = MISS_FADE[k] if k >= 0 and k < MISS_FADE.size() else 1.0
			_frame(out, "balloon_miss", _index("balloon_miss", float(st["beats"]) / _beat(_chara_conf, "balloonMissMotionBeat")), a)
	return out


## 這一刻氣球咚醬畫哪一段（純函式；FxChara 也用它判斷「氣球演出中、一般咚醬不畫」）。
## notes：要掃的音符（可以只給氣球；依時間排序）；conf：角色 Config.json（balloon*MotionBeat）。
## 回 {}（不畫）或 {"phase": BalloonShow.Phase, "show": BalloonShow.pick() 的結果, "beats": 進入打破／失敗幾拍, "ref_frame": 那一段的第幾個 ref 幀}
static func show_at(notes: Array[TjaChart.Note], judge: Judge, clock: FxClock, conf: Dictionary) -> Dictionary:
	# pick 的長度是譜面秒：照現在的 BPM 換、多留一倍（變速段落裡 BPM 會變），要不要畫再用拍數判斷
	var keep := END_REF_FRAME / REF_FRAMES_PER_BEAT * 60.0 / maxf(absf(clock.bpm), 1.0) * 2.0
	var s := BalloonShow.pick(notes, judge, clock.now, keep, keep)
	var phase := int(s["phase"])
	if phase == BalloonShow.Phase.NONE:
		return {}
	if phase == BalloonShow.Phase.BREAKING:
		return {"phase": phase, "show": s}
	var b := clock.beat - FxClock.make(judge, clock.now - float(s["age"]), 1.0).beat
	var rf := _ref_frame(b)
	if rf >= END_REF_FRAME:
		return {}
	return {"phase": phase, "show": s, "beats": b, "ref_frame": rf}


## 拍數 → 以 BPM 220 為基準的第幾幀；幀邊界加 eps，同 anim_frame()
static func _ref_frame(beats: float) -> int:
	return maxi(int(floor(beats * REF_FRAMES_PER_BEAT + 1e-3)), 0)


## 一輪播完的比例 → 第幾張（播完停在最後一張）
func _index(motion: String, progress: float) -> int:
	var n := (_chara[motion] as CharaMotion).count()
	return clampi(int(floor(progress * n)), 0, maxi(n - 1, 0))


static func _beat(conf: Dictionary, key: String) -> float:
	var v: float = float(conf.get(key, DEFAULT_MOTION_BEAT))
	return v if v > 0.0 else DEFAULT_MOTION_BEAT


func _frame(out: Array[Dictionary], motion: String, i: int, a: float) -> void:
	var m: CharaMotion = _chara.get(motion)
	var t: Texture2D = m.texture_at(i) if m != null else null
	if t == null:
		return
	var xs: Array = _chara_conf.get("ensoGameBalloonX", [])
	var ys: Array = _chara_conf.get("ensoGameBalloonY", [])
	var pos := Vector2(float(xs[0]) if not xs.is_empty() else DEFAULT_POS.x,
			float(ys[0]) if not ys.is_empty() else DEFAULT_POS.y)
	var sc := float(_chara_conf.get("ensoGameBalloonScale", DEFAULT_SCALE))
	var it := {"tex": t, "dst": Rect2(pos + m.offset_at(i) * sc, Vector2(t.get_size()) * sc), "fx": _tint_fx}
	if a < 1.0:
		it["mod"] = Color(1, 1, 1, a)
	out.append(it)
