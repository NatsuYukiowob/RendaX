class_name FxBackground
extends FxComponent
## 上段、下段背景。
## 時鐘：**real**（aup2 是 60fps 實際時間：底紋 92.7 px/s；練習變速時背景照實際時間走，不跟拍子；變速那一刻相位接得上，見 frame_at）。
##
## - 組：ctx.sets 的 upper／lower／lower_clear（StageSets，EnsoView.setup() 每局抽一次）。
##   上段 Background/Upper/<u>/Normal_1P/<k>/，達標後 Clear_1P/<k>/（Upper/5）或 Clear/<k>/（Upper/0–4）；`*_2P` 不載。
##   下段 Background/Lower/Normal/<l>/<k>/，達標後 Background/Lower/Clear/<c>/<k>/（同目錄 Config.json 的 bgInEndFrame＝In 的格數）。
## - 相位：每層各自對自己的長度循環，全部從同一個原點起算：aup2 第 0 格＝譜面 PHASE_ORIGIN 秒。
##   上段 Upper/5 三種長度（321／108／960 格）的層：第 0 格在譜面 PHASE_ORIGIN（−4.033）秒（±1 幀）。
##   開演在譜面 −2.0s（PlaySession.LEAD_IN），
##   所以原點寫成譜面秒（不是「開演那一刻」）；其他曲子相位是多少都一樣好看。
## - 達標（ctx.judge 的現況；&"gauge" 事件只取時刻）：觸發那幀＝第 0 幀。
##   上段：Clear 接同一個相位（不從 0 起），蓋在 Normal 上淡入，第 f 幀 α＝min(1, (f+1)/8)。
##   下段：Clear 從 In 的**第 1 格**起播（第 0 幀就是第 1 格），In（bgInEndFrame 格）播完前 Normal 墊在底下、之後只畫 Clear。
##   seek／A-B 跳進達標後（沒有事件）：直接是 Clear 的循環段，不補播淡入與 In。掉回未達標：直接回 Normal。
## - 場景超出 276／540 的部分由 Aup2Stack 裁掉（見它的檔頭）。
## - 達標後 Normal 不再畫（上段淡入完成、下段 In 播完）就清掉它的逐層清單快取（Aup2Stack.drop_cache()，最壞約省 50MB heap）。
##   這是衍生資料，draw_list() 改它不影響畫什麼（同 Aup2Stack 的 memo）。
## - Clear 疊的逐層清單快取在達標**前**就每幀補一小批（Aup2Stack.prefill，每幀一格（約 8 筆）），達標那一刻起每一格都命中（不然第一輪每格現算 ≈120 筆、≈3.5ms）。
##   只在「這份譜的魂槽有機會到 norma」時補（全良也到不了的譜不補，見 _reachable）；補到達標就停、填完就停；seek／A-B 的 reset() 不丟已補的。
##   Normal 疊的第一輪沒有一起攤：開演前只有約 2 秒（240 幀 × 8 筆 ≈ 2000 筆）、Normal 有 2 萬筆，攤不完；要攤就得在 setup 先算、會多出約 0.5 秒開曲時間。
## - 沒有 aup2（皮膚缺檔）→ 退回靜態畫法：該組 Normal 目錄的第一張 PNG（上段平鋪，素材是 492 寬的 tile，拉伸會撐扁）；再沒有就畫底色。

const BG := SkinLoader.IMG + "Background/"
## aup2 第 0 格的譜面秒（譜面 0 秒前約 4.03 秒）。見檔頭〈相位〉
const PHASE_ORIGIN := -4.033033
## 上段 Normal → Clear 淡入的幀數（第 f 幀 α＝(f+1)/FADE）
const FADE := 8

var _upper := Aup2Stack.new()
var _upper_clear := Aup2Stack.new()
var _lower := Aup2Stack.new()
var _lower_clear := Aup2Stack.new()
## 靜態退路（沒有 aup2 時）
var _upper_tile: String = ""
var _upper_fg: String = ""
var _lower_still: String = ""
var _clear_t: float = -INF  # 最近一次達標的譜面秒（事件）；-INF＝沒看到（seek 進來或沒達標）
var _can_clear := false  # 這份譜的魂槽有機會到 norma（setup 時算一次）
var _prefill_real := -INF  # 上一次補快取的 clock.real：同一幀重複呼叫 draw_list 不重複補


func layer() -> int:
	return EnsoView.Layer.BG


func uses_sets() -> bool:
	return true


## 這一局的組全部在這裡讀進來並預熱：Clear 是曲中切換、不是延後載（演奏中不上傳貼圖）
func setup(c: FxContext) -> void:
	super(c)
	var sets: Dictionary = c.sets
	var u := int(sets.get("upper", 0))
	var l := int(sets.get("lower", 0))
	var lc := int(sets.get("lower_clear", 0))
	var up_dir := BG + "Upper/%d/" % u
	_upper = Aup2Stack.from_dir(c.skin, up_dir + "Normal_1P")
	var clear_dir := up_dir + "Clear_1P"
	if c.skin == null or not DirAccess.dir_exists_absolute(c.skin.root.path_join(clear_dir)):
		clear_dir = up_dir + "Clear"
	_upper_clear = Aup2Stack.from_dir(c.skin, clear_dir)
	_lower = Aup2Stack.from_dir(c.skin, BG + "Lower/Normal/%d" % l)
	var lc_dir := BG + "Lower/Clear/%d" % lc
	var in_end := 0
	if c.skin != null:
		in_end = int(c.skin.config(lc_dir).get("bgInEndFrame", 0))
	_lower_clear = Aup2Stack.from_dir(c.skin, lc_dir, in_end)
	_can_clear = _reachable(c.judge)
	_prefill_real = -INF
	_upper_tile = ""
	_upper_fg = ""
	_lower_still = ""
	if _upper.is_empty():
		var ups := _pngs_in(up_dir + "Normal_1P")
		_upper_tile = ups[0] if ups.size() > 0 else ""
		_upper_fg = ups[1] if ups.size() > 1 else ""
	if _lower.is_empty():
		var lows := _pngs_in(BG + "Lower/Normal/%d" % l)
		_lower_still = lows[0] if lows.size() > 0 else ""  # 下段是 1920×540 原生尺寸，不平鋪
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] != &"gauge":
		return
	if bool(ev["clear"]):
		if _clear_t == -INF:
			_clear_t = float(ev["t"])
	else:
		_clear_t = -INF


func reset() -> void:
	_clear_t = -INF


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := frame_at(clock, ctx.phase_shift)
	for st: Aup2Stack in [_upper, _lower]:
		st.trickle()  # drop_cache() 留下的舊清單分幀放（只動待釋放區，不影響畫什麼）
	var cleared := ctx.judge != null and ctx.judge.summary().cleared
	if _can_clear and not cleared and clock.real != _prefill_real:
		_prefill_real = clock.real
		_prefill_clear()
	var since := -1  # 達標後第幾幀；-1＝沒有事件（seek 進來）
	if cleared and _clear_t != -INF:
		since = anim_frame(clock.age_of(_clear_t))
	_draw_upper(out, f, cleared, since)
	_draw_lower(out, f, cleared, since)
	return out


## 達標前每幀替 Clear 疊補一小批快取（衍生資料，不影響畫什麼）。兩疊共用一份預算：上段先補、補完才輪到下段
func _prefill_clear() -> void:
	var left := Aup2Stack.PREFILL_ITEMS
	left -= _upper_clear.prefill(ctx.layout.rect("upper_bg").position, left)
	if left > 0:
		_lower_clear.prefill(ctx.layout.rect("lower_bg").position, left)


## 這份譜的魂槽全良打完到得了 norma 嗎（到不了的局不補 Clear 疊）。LEVEL 高、音符太多時良的步長會截到 0（Rules.gauge_steps）
static func _reachable(j: Judge) -> bool:
	if j == null:
		return false
	var c := j.course
	for key: String in c.paths:
		var n := c.hit_count(c.paths[key])
		if n > 0 and Rules.gauge_steps(c.level, n)[0] * n >= Rules.norma(c.name) - 1e-6:
			return true
	return false


## 全部的層共用的「第幾格」（見檔頭〈相位〉）。負的照樣循環。
## shift＝FxContext.phase_shift：變速時 (now−原點)÷speed 會一次跳到新的值，EnsoView.speed 的 setter 把差額記在這裡扣掉
static func frame_at(clock: FxClock, shift := 0.0) -> int:
	return int(floor((clock.age_of(PHASE_ORIGIN) + shift) * 60.0 + 1e-3))


func _draw_upper(out: Array[Dictionary], f: int, cleared: bool, since: int) -> void:
	var rect := ctx.layout.rect("upper_bg")
	if _upper.is_empty():
		_draw_upper_still(out, rect)
		return
	var a := 1.0 if since < 0 else minf(1.0, (since + 1) / float(FADE))
	var clear := cleared and not _upper_clear.is_empty()
	if not clear or a < 1.0:
		out.append_array(_upper.draw_list(f, rect.position))
	else:
		_upper.drop_cache()  # 淡入完成、Normal 不再畫：放掉它的逐層快取（掉回未達標時照樣重算）
	if clear:
		out.append_array(_upper_clear.draw_list(f, rect.position, false, a))


func _draw_lower(out: Array[Dictionary], f: int, cleared: bool, since: int) -> void:
	var rect := ctx.layout.rect("lower_bg")
	if cleared and not _lower_clear.is_empty():
		if since >= 0:
			var cf := since + 1  # 觸發那幀就是 In 的第 1 格
			if cf < _lower_clear.in_end:
				_draw_lower_normal(out, f, rect)
			out.append_array(_lower_clear.draw_list(cf, rect.position, true))
			if cf >= _lower_clear.in_end:
				_lower.drop_cache()
		else:
			out.append_array(_lower_clear.draw_list(f, rect.position))
			_lower.drop_cache()
		return
	_draw_lower_normal(out, f, rect)


func _draw_lower_normal(out: Array[Dictionary], f: int, rect: Rect2) -> void:
	if not _lower.is_empty():
		out.append_array(_lower.draw_list(f, rect.position))
	elif not _lower_still.is_empty() and tex(_lower_still) != null:
		out.append({"tex": _lower_still, "dst": rect})
	else:
		out.append({"rect": rect, "color": Color(0.08, 0.06, 0.06)})


## 靜態畫法：底色＋底紋（兩軸平鋪）＋紙垂（只鋪一列：素材 350 高，內容在上面 233）
func _draw_upper_still(out: Array[Dictionary], rect: Rect2) -> void:
	out.append({"rect": rect, "color": Color(0.05, 0.05, 0.08)})
	if not _upper_tile.is_empty() and tex(_upper_tile) != null:
		out.append({"tex": _upper_tile, "dst": rect, "tile": true})
	var t := tex(_upper_fg) if not _upper_fg.is_empty() else null
	if t != null:
		out.append({"tex": _upper_fg, "dst": Rect2(rect.position, Vector2(rect.size.x, t.get_height())), "tile": true})


func textures() -> PackedStringArray:
	var out := PackedStringArray()
	for st: Aup2Stack in [_upper, _upper_clear, _lower, _lower_clear]:
		out.append_array(st.files())
	for rel in [_upper_tile, _upper_fg, _lower_still]:
		if not rel.is_empty():
			out.append(rel)
	return out


## 目錄下（含子目錄）的 PNG 相對路徑，依檔名排序。上段背景靠這個順序分出底紋與前景：
## 測試用的皮膚裡 Background/Upper/0/Normal_1P/0/ 是 `0.png`（492×232 底紋）＋ `1_0..1_3.png`（492×350 紙垂動畫）
func _pngs_in(rel_dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if ctx.skin == null:
		return out
	var da := DirAccess.open(ctx.skin.root.path_join(rel_dir))
	if da == null:
		return out
	var names := da.get_files()
	names.sort()
	for f in names:
		if f.to_lower().ends_with(".png"):
			out.append(rel_dir.path_join(f))
	if not out.is_empty():
		return out
	var subs := da.get_directories()
	subs.sort()
	for sub in subs:
		out.append_array(_pngs_in(rel_dir.path_join(sub)))
		if not out.is_empty():
			return out
	return out
