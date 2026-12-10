class_name SelectChara
extends RefCounted
## 選曲畫面左下角的咚醬與名牌：載素材、出繪製項（項目格式同成績畫面：{"tex", "dst", "fx"}）。
## 咚醬畫布左上 (-185, 436)、縮放 1.0＝Config.json 的 songSelectX[0]／songSelectY[0]／songSelectScale（缺鍵用這組）。
## 動作：songselect_loop（selectGroup）→ 決定時播一次 10combomax（core 組，只經 CharaMotion.load 取需要的頁，不 load_group(core)）；
##   決定開打時 10combo（同 core 組）走到第 66 格停住；在 core 包第 4–6 頁（第 6 頁與 10combomax 共用），
##   選曲期間多握 2 頁（astc4 8.39MB／rgba8 33.6MB）。
##   成本＝10combomax 在 core 包佔的頁（測試用的皮膚 4 頁；rgba8 每頁 16.78MB、astc4 4.19MB），前提是 core 包用動作目錄排版烘的（skin_bake.gd 的 pack() keys），
##   舊排法的包會散在 core 的 16 頁、選曲期間等於握著整包 core。
## 幀號：SelectCharaState.pose 給原始格號（張數用 CharaMotion.count()＝原始張數），直接交給 texture_at／offset_at（它們自己做隔幀）→ 只在一處換算，不會差一格。
## 手機沒有 GROUP 的包（lite）：只畫 songselect_loop/0.png 整張畫布，不載動作、決定也不換圖。
## 手機有 GROUP 的包但 core 包不可用：不載 10combomax 與 10combo（同 FxChara 的守衛；PNG 路徑會同一幀解 85 張 820×599），決定與開打時 loop 照走。
## Config.json 讀不到（config() 回 {}）：不畫咚醬、不載動作，名牌照畫（同 FxChara）。
## 載入分步：setup() 只讀 Config 與玩家資料，不碰包與貼圖；load_step() 一次一步——①判 lite＋名牌貼圖 ②loop（lite：那一張圖）③決定動作 ④開打動作。
##   還沒到的步：plate_items()／chara_items() 回空、pose_key() 回 ""、frames() 回 0、loaded() 回 false。
## 背景預檢：setup() 最後對 PREFLIGHT_GROUPS＋名牌所在的組開 SkinLoader.preflight()（來源 PNG 的檔案檢查在
##   WorkerThreadPool 做）；load_step() 在收完之前回 false、不前進、不記毫秒。工作一定要有人 wait：再 setup 先等舊的，SongSelect 的 PREDELETE 叫 wait_preflight()。
## 名牌：原點 (51, 923)、縮放 1.0、1P 圓不另外位移；字（有稱號兩行、沒有一行）沿用 FxTaikoPanel.nameplate_texts()。

const GROUP := "chara/01.DonChan/select"
const NAME_PLATE_AT := Vector2(51, 923)
const DEFAULT_POS := Vector2(-185, 436)
const DEFAULT_SCALE := 1.0
const LITE_PNG := "songselect_loop/0.png"
## 選曲畫面開著時會碰到、要在背景先檢查的組（GROUP、FxChara.CORE_GROUP；名牌所在的組由 setup() 用 skin.group_of(FxTaikoPanel.NP_PLATE) 補上）
## "result"：自己ベスト大牌的王冠（05.Result/Crown.png）不在 songselect 組（04.EnsoGame 的段位徽章在 enso/core，已在名單）
const PREFLIGHT_GROUPS: Array[String] = ["chara/01.DonChan/select", "chara/01.DonChan/core", "result"]

## 手機沒有 GROUP 的包 → 只畫 songselect_loop/0.png（同 FxChara.lite_png；測試可改）
var lite_png := OS.has_feature("mobile")
var state := SelectCharaState.new()

var _skin: SkinLoader = null
var _tint_fx := CharaTint.FX
var _pos := DEFAULT_POS
var _scale := DEFAULT_SCALE
var _lite := false
var _lite_tex: Texture2D = null
var _motions := {}  # 動作名 → CharaMotion
var _next := 0  # 下一步（0 名牌、1 loop、2 決定、3 開打；4＝走完）
var _plate_texts: Array[Dictionary] = []
var _plate: Array[Dictionary] = []  # ①之後的名牌繪製項
var _has_conf := false
var _step_ms: Array[int] = [0, 0, 0, 0]  # 各步自己花的毫秒（跳過的步 0）
var _preflight: SkinLoader.Preflight = null  # 還沒收的背景預檢
var _preflight_ms := 0  # 預檢在背景花的毫秒


## 讀 Config 與玩家資料；不碰包、不讀貼圖、不載動作（要快：選曲畫面 setup 時呼叫，在 select: ready 之前）。
## 重呼叫會換掉 `state`（呼叫端不要存舊的參考）
func setup(skin: SkinLoader, tint_fx: String) -> void:
	SkinLoader.preflight_wait(_preflight)
	_preflight = null
	_preflight_ms = 0
	_skin = skin
	_tint_fx = tint_fx
	_pos = DEFAULT_POS
	_scale = DEFAULT_SCALE
	_lite = false
	_lite_tex = null
	_motions = {}
	_next = 0
	_plate_texts = []
	_plate = []
	_has_conf = false
	_step_ms = [0, 0, 0, 0]
	state = SelectCharaState.new()
	if skin == null:
		return
	var conf := skin.config(FxChara.CHARA_DIR)
	_has_conf = not conf.is_empty()
	_pos = Vector2(_num(conf.get("songSelectX"), DEFAULT_POS.x), _num(conf.get("songSelectY"), DEFAULT_POS.y))
	_scale = _num(conf.get("songSelectScale"), DEFAULT_SCALE)
	if _scale <= 0.0:
		_scale = DEFAULT_SCALE  # 0 或負數會把咚醬縮不見／翻面
	state.setup(conf)
	_plate_texts = FxTaikoPanel.nameplate_texts(NAME_PLATE_AT, FxTaikoPanel.load_player())
	var groups := PackedStringArray(PREFLIGHT_GROUPS)
	var plate_group := skin.group_of(FxTaikoPanel.NP_PLATE)
	if not plate_group.is_empty():
		groups.append(plate_group)
	_preflight = skin.preflight(groups)


## 走下一步（①判 lite＋名牌 ②loop／lite 那一張 ③決定動作 ④開打動作；跳過的步不佔一次呼叫）；回 true＝全部走完。
## 背景預檢還沒做完：回 false、不前進、不記毫秒；做完的那一次收結果（寫回包的狀態）並接著走①
func load_step() -> bool:
	if _skin == null or loaded():
		return true
	var t0 := Time.get_ticks_usec()
	if _preflight != null:
		if not _skin.preflight_collect(_preflight):
			return false
		_preflight_ms = _preflight.usec / 1000
		_preflight = null
	var k := _next
	match _next:
		0:
			var plate := _skin.texture(FxTaikoPanel.NP_PLATE)
			_plate = FxTaikoPanel.nameplate_items(_skin.texture(FxTaikoPanel.NP_BASE) != null,
					Vector2(plate.get_size()) if plate != null else Vector2.ZERO, NAME_PLATE_AT, _plate_texts)
			if _has_conf:
				_lite = lite_png and not _skin.has_group_pack(GROUP)
			_next = 1 if _has_conf else 4
		1:
			if _lite:
				_lite_tex = _skin.texture(FxChara.CHARA_DIR.path_join(LITE_PNG))
			else:
				_skin.load_group(GROUP)  # 握住頁（沒有包時什麼都不做，CharaMotion 讀 PNG）
				_load(SelectCharaState.LOOP)
			_next = 4 if _lite else 2
		2:
			if lite_png and not _skin.has_group_pack(FxChara.CORE_GROUP):   # 同 FxChara：手機 core 包不可用 → ③④都不載
				_next = 4
			else:
				_load(SelectCharaState.DECIDE)
				_next = 3
		3:
			_load(SelectCharaState.START)
			_next = 4
	_step_ms[k] = (Time.get_ticks_usec() - t0) / 1000
	return loaded()


func loaded() -> bool:
	return _skin == null or _next >= 4


## SongSelect 的 PREDELETE 呼叫：預檢還在跑就等它做完（不寫回）
func wait_preflight() -> void:
	SkinLoader.preflight_wait(_preflight)
	_preflight = null


## 預檢工作在背景花的毫秒；沒有預檢＝0
func preflight_ms() -> int:
	return _preflight_ms


## 各步自己花的毫秒（①名牌 ②loop ③決定 ④開打；沒走的步 0）
func step_ms() -> Array[int]:
	return _step_ms.duplicate()


## 決定動作是從皮膚包拿的嗎（沒載＝false）
func decide_pack() -> bool:
	var m: CharaMotion = _motions.get(SelectCharaState.DECIDE)
	return m != null and m.from_pack


## ①走過了沒（名牌出現；SongSelect 用它重畫前景層）
func plate_ready() -> bool:
	return _next >= 1


## 已載的貼圖張數（log 用）
func frames() -> int:
	if _lite:
		return 1 if _lite_tex != null else 0
	var n := 0
	for m: CharaMotion in _motions.values():
		n += m.frames.size()
	return n


## 開打（SongSelect 點卡兩下那一刻呼叫；dur＝anim.secs("select_anim_start_motion")）
func start(now: float, dur: float) -> void:
	state.start(now, dur)


func set_tint(fx: String) -> void:
	_tint_fx = fx


## 咚醬貼圖現在的 "fx"（CharaTint.FX 或 ""）：SongSelect 預熱 shader 用
func tint() -> String:
	return _tint_fx


## 咚醬的繪製項（0 或 1 項；還沒載到 loop 之前是空的）
func chara_items(now: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _lite:
		if _lite_tex != null:
			out.append({"tex": _lite_tex, "dst": Rect2(_pos, Vector2(_lite_tex.get_size()) * _scale), "fx": _tint_fx})
		return out
	var p := _pose(now)
	var m: CharaMotion = _motions.get(p["motion"])
	if m == null:
		return out
	var i: int = p["frame"]
	var t := m.texture_at(i)
	if t != null:
		out.append({"tex": t, "dst": Rect2(_pos + m.offset_at(i) * _scale, Vector2(t.get_size()) * _scale), "fx": _tint_fx})
	return out


## 名牌的繪製項（load_step 第①步之後才有，不等咚醬）
func plate_items() -> Array[Dictionary]:
	return _plate


## 現在畫的是哪一張（動作名＋隔幀後索引＋換色）：呼叫端用它判斷要不要重畫。
## 保證：key 相同 ⇔ chara_items(now) 畫出來相同；沒東西可畫（還沒載到、缺動作）回 ""
func pose_key(now: float) -> String:
	if _lite:
		return "lite|%s" % _tint_fx if _lite_tex != null else ""
	var p := _pose(now)
	var m: CharaMotion = _motions.get(p["motion"])
	if m == null or m.texture_at(p["frame"]) == null:
		return ""
	return "%s:%d|%s" % [p["motion"], int(p["frame"]) / m.every, _tint_fx]


func _pose(now: float) -> Dictionary:
	var counts := {}
	for k: String in _motions:
		counts[k] = (_motions[k] as CharaMotion).count()
	return state.pose(now, counts)


func _load(motion: String) -> void:
	_motions[motion] = CharaMotion.load(_skin, FxChara.CHARA_DIR.path_join(motion), SkinPack.chara_every(motion))


## Config 的數字：陣列取第 0 個（songSelectX[0]），純數字照用，其他用預設
static func _num(v: Variant, default: float) -> float:
	if v is Array:
		v = (v as Array)[0] if not (v as Array).is_empty() else null
	if v is float or v is int:
		return float(v)
	return default
