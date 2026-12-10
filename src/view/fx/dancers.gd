class_name FxDancers
extends FxComponent
## 下段的舞者。
## 時鐘：**beat**（clock.beat，譜面拍；練習變速時跟著變慢）。照設定檔的「小節數」寫成拍。
##
## 皮膚：Dancer/<組>/MainConfig.json（dancerShowCount、dancerTypeLock、dancerGaugePercent）＋ Dancer/<組>/<型>/Config.json 與 In/、Loop/。
## Dancer/3 只有型 0；最大的一組 Dancer/0（五型、進場 120 張逐幀圖、循環用 aup2）的 PNG 路徑下被防護擋掉（見 PNG_SET_BYTES_MAX）。
##
## - 幾隻：第 i 隻在魂槽 ≥ dancerGaugePercent[i] ÷ 100 × norma 時在場。
##   50% 是 norma 80 的一半，不是魂槽的一半。持續狀態從 ctx.judge 現況推；事件只取「跨過門檻那一刻」。
## - 位置：設定檔的 dancerLoopX/Y（循環）、dancerInX/Y（進場）、dancerOutX/Y（退場）。
##   逐幀圖照 *MotionBasePoint 對齊（0–8 是 3×3 格、由左上起一列一列：0＝左上、7＝下中），aup2 場景一律左上對齊。
## - 進場：目錄有 Anime.aup2 就播它（Dancer/3 是 aup2：場景 500×630，圖從畫面下方跳上來落在循環位置），整段 L 格平均攤在
##   inMotionMeasureCount 小節（×4 拍）上、從跨過門檻那一刻起算（每幀 4.2–4.4 格；設定檔算 4.4）。
##   沒有 aup2 就照 dancerInMotionIndex 逐筆放 In/<n>.png（Dancer/0 的形狀）。播完接循環。
## - 循環：dancerLoopMotionIndex 的 n 筆，一筆＝loopMotionMeasureCount 小節 ÷ n，但**只輪前 n−1 筆**（24 筆的表
##   23 筆一輪、最後一筆從沒出現）。相位全部的舞者同一個、原點 LOOP_ORIGIN＝譜面 −4.025 秒
##   （第 −14.758 拍）。
##   模型：P＝4×23/24、原點 −4.025。Loop 目錄有 Anime.aup2 就播它（Dancer/0）。
## - 退場（掉回門檻以下）：照設定檔：outMotionMeasureCount 小節、放在 dancerOutX/Y；
##   進場是 aup2 而 Out/ 沒有 aup2 時把進場 aup2 倒著播（useSameMotionForInOut），否則照 dancerOutMotionIndex（useSameImageForInOut＝用 In/ 的圖）。
## - seek／A-B 之後（reset）：在場的直接循環、不在的不畫；進場／退場不補播。reset 後第一個事件只記現況。
##   開場（三隻一起跳上來）在開演之前，**沒做**。
## - 型：dancerTypeLock[i] ≥ 0 且有那一型就用它，否則每次 setup 從有的型裡隨機抽（reset 不重抽）。只載用到的型；一型只被門檻 0 的槽用（開場就在場上、不進退場）時只載 Loop，不載 In／Out。
## - 過大的組：這一組**不在皮膚包裡**、而且 PNG 磁碟位元組超過 PNG_SET_BYTES_MAX 就整組不載、不畫（見常數；Dancer/0 在 PNG 路徑要 929MB）。
##   在包裡（SkinLoader.has_group_pack("dancer/<n>")）就不受限：逐張 skin.texture() 取用得到的 In／Out，包只讀那幾頁（不 load_group 整組）。
## - 不透明鼓面（ctx.drum_mode）：完全不碰 Dancer/（2026-11-14）。
## - 上下（LOWER 層）：舞者 → footer → 觀眾 → 火柱。舞者進場時被 footer 蓋住、
##   被火柱的亮點蓋過、被觀眾蓋住。

const DANCER := SkinLoader.IMG + "Dancer/"
## 設定檔的 *MotionMeasureCount 是小節數；一小節 4 拍（4/4、BPM 220：0.5 小節＝2 拍＝32.7 幀）
const BEATS_PER_MEASURE := 4.0
## 循環的原點（譜面秒；見檔頭「循環」）
const LOOP_ORIGIN := -4.025
## 一組舞者的 PNG 磁碟位元組超過這個數就整組不載、不畫（push_warning 一次）。
## 這是「沒有皮膚包時」的防護：SkinLoader 的 PNG 路徑不裁切，Dancer/0 要載 682 張全畫布 RGBA＝928.9MB（磁碟 41.6MB），
## 手機的曲中預算 520MB 放不下；測試用的皮膚其餘各組磁碟 ≤6.9MB。皮膚包涵蓋這一組（裁切＋ASTC）時不受此限。
## 選組規則本身不排除大組。
const PNG_SET_BYTES_MAX := 10_000_000

## 這一組資料夾底下 PNG 的磁碟位元組（setup 算過才有；-1＝沒算：不透明鼓面、沒有皮膚、這一組在皮膚包裡）。超過 PNG_SET_BYTES_MAX 時是下界（累加超過就停）
var set_bytes := -1
## 隨機選型用；null＝每次 setup 新建一個亂數（測試注入固定種子）
var rng: RandomNumberGenerator = null


## 一段動作：每一步要畫的清單（相對於這隻的位置），整段 beats 拍；循環時只輪前 cycle 步
class Motion:
	var steps: Array = []
	var beats := 0.0
	var cycle := 0

	func usable() -> bool:
		return not steps.is_empty() and beats > 0.0 and cycle > 0

	## 播一次的第幾步（age 拍；超出夾在頭尾）
	func once(age: float) -> Array:
		return steps[clampi(int(floor(age / beats * steps.size() + 1e-6)), 0, steps.size() - 1)]

	## 循環的第幾步（since 拍＝距相位原點）
	func looped(since: float) -> Array:
		return steps[posmod(int(floor(since / beats * steps.size() + 1e-6)), cycle)]

	func reversed() -> Motion:
		var m := Motion.new()
		m.steps = steps.duplicate()
		m.steps.reverse()
		m.cycle = cycle
		return m


## 每隻：{"gauge": 魂槽門檻, "in"／"loop"／"out": Motion, "in_pos"／"loop_pos"／"out_pos": Vector2}
var _slots: Array[Dictionary] = []
var _files := PackedStringArray()
var _origin_beat := 0.0
var _seen: Array[bool] = []  # 上一個事件時每隻在不在；空＝不知道（reset 之後）
var _in_beat := PackedFloat64Array()  # 進場那一刻的拍數；NAN＝沒有
var _out_beat := PackedFloat64Array()


func layer() -> int:
	return EnsoView.Layer.LOWER


func uses_sets() -> bool:
	return true


## 這一組用到的型全部在這裡讀進來並預熱：第 4／5 隻、退場是曲中切換，不是延後載
func setup(c: FxContext) -> void:
	super(c)
	_slots.clear()
	_files = PackedStringArray()
	set_bytes = -1
	if c.skin == null or c.drum_mode == PlayHud.DrumMode.OPAQUE:
		reset()
		return
	var set_no := int(c.sets.get("dancer", 0))
	var set_dir := DANCER + str(set_no)
	var base := c.skin.root.path_join(set_dir)
	# 先問包、包沒有才掃 PNG（手機上 PNG 資料夾還在，順序反了就會被防護擋掉走包的組）；走包的組不算 PNG 位元組（set_bytes 留 -1）
	if not c.skin.has_group_pack("dancer/%d" % set_no) and DirAccess.dir_exists_absolute(base):  # 先看目錄在不在：不存在時 DirAccess 會報引擎錯誤
		set_bytes = _png_bytes(base, PNG_SET_BYTES_MAX)
		if set_bytes > PNG_SET_BYTES_MAX:
			push_warning("%s：PNG 至少 %d bytes 超過 %d，這一局不載舞者（沒有皮膚包涵蓋這一組的防護）" % [set_dir, set_bytes, PNG_SET_BYTES_MAX])
			reset()
			return
	var main := _json(c.skin.root.path_join(set_dir).path_join("MainConfig.json"))
	var types := _types(set_dir)
	if not main.is_empty() and not types.is_empty():
		var norma := Rules.norma(c.judge.course.name) if c.judge != null else 100.0
		var locks: Array = _array(main, "dancerTypeLock")
		var pcts: Array = _array(main, "dancerGaugePercent")
		var r := rng
		if r == null:
			r = RandomNumberGenerator.new()
			r.randomize()
		# 先把每隻的型定下來（亂數照槽的順序抽），再看每一型有沒有「會進場／退場」的槽（門檻 > 0）：
		# 門檻 0 的槽開場就在場上、不會播進退場，只用到 Loop，那一型的 In／Out 圖不載（Dancer/0 的型 0–2：省 490MB）
		var plan: Array[Dictionary] = []
		var enters := {}  # 型 → 有門檻 > 0 的槽
		for i in int(main.get("dancerShowCount", 0)):
			var lock := int(locks[i]) if i < locks.size() else -1
			var ty: int = lock if types.has(lock) else types[r.randi_range(0, types.size() - 1)]
			var pct := float(pcts[i]) if i < pcts.size() else 0.0
			plan.append({"i": i, "ty": ty, "pct": pct})
			if pct > 0.0:
				enters[ty] = true
		var loaded := {}  # 型 → {"cfg", "in", "loop", "out"}；畫不出來的型是 {}
		for e in plan:
			var ty: int = e["ty"]
			if not loaded.has(ty):
				loaded[ty] = _load_type(set_dir.path_join(str(ty)), enters.has(ty))
			var m: Dictionary = loaded[ty]
			if m.is_empty() or not (m["loop"] as Motion).usable():
				continue
			var i: int = e["i"]
			_slots.append({"gauge": float(e["pct"]) / 100.0 * norma, "in": m["in"], "loop": m["loop"], "out": m["out"],
					"in_pos": _pos(m["cfg"], "In", i), "loop_pos": _pos(m["cfg"], "Loop", i), "out_pos": _pos(m["cfg"], "Out", i)})
		_origin_beat = FxClock.make(c.judge, LOOP_ORIGIN, 1.0).beat
		for s in _slots:
			for k: String in ["in", "loop", "out"]:
				for step: Array in (s[k] as Motion).steps:
					for it: Dictionary in step:
						if not _files.has(it["tex"]):
							_files.append(it["tex"])
	reset()
	for p in _files:
		tex(p)


func on_event(ev: Dictionary) -> void:
	if _slots.is_empty():
		return
	var now := _present()
	if _seen.is_empty():
		_seen = now
		return
	var at := NAN
	for i in _slots.size():
		if now[i] == _seen[i]:
			continue
		if is_nan(at):
			at = FxClock.make(ctx.judge, float(ev["t"]), 1.0).beat
		if now[i]:
			_in_beat[i] = at
			_out_beat[i] = NAN
		else:
			_out_beat[i] = at
			_in_beat[i] = NAN
	_seen = now


func reset() -> void:
	_seen = []
	_in_beat = PackedFloat64Array()
	_out_beat = PackedFloat64Array()
	_in_beat.resize(_slots.size())
	_out_beat.resize(_slots.size())
	_in_beat.fill(NAN)
	_out_beat.fill(NAN)


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _slots.is_empty():
		return out
	var now := _present()
	for i in _slots.size():
		var s := _slots[i]
		if now[i]:
			var m_in: Motion = s["in"]
			if not is_nan(_in_beat[i]) and m_in.usable() and clock.beat - _in_beat[i] < m_in.beats:
				_emit(out, m_in.once(maxf(clock.beat - _in_beat[i], 0.0)), s["in_pos"])
			else:
				_emit(out, (s["loop"] as Motion).looped(clock.beat - _origin_beat), s["loop_pos"])
		elif not is_nan(_out_beat[i]):
			var m_out: Motion = s["out"]
			if m_out.usable() and clock.beat - _out_beat[i] < m_out.beats:
				_emit(out, m_out.once(maxf(clock.beat - _out_beat[i], 0.0)), s["out_pos"])
	return out


func textures() -> PackedStringArray:
	return _files


## 每隻現在在不在（魂槽現況）
func _present() -> Array[bool]:
	var g := ctx.judge.summary().gauge if ctx.judge != null else 0.0
	var out: Array[bool] = []
	for s in _slots:
		out.append(g >= float(s["gauge"]))
	return out


func _emit(out: Array[Dictionary], step: Array, pos: Vector2) -> void:
	for it: Dictionary in step:
		var moved := it.duplicate()
		var dst: Rect2 = it["dst"]
		moved["dst"] = Rect2(dst.position + pos, dst.size)
		if it.has("pivot"):
			moved["pivot"] = (it["pivot"] as Vector2) + pos
		out.append(moved)


## 一型：{"cfg", "in", "loop", "out": Motion}；循環畫不出來（缺 loopMotionMeasureCount、表是空的…）回 {}，圖不載。
## with_inout＝false：只載 Loop，in／out 給空的 Motion（用不到：見 setup）
func _load_type(rel: String, with_inout: bool) -> Dictionary:
	var cfg := ctx.skin.config(rel)
	if not _can_build(rel.path_join("Loop"), cfg, "loop"):
		return {}
	var m_loop := _motion(rel.path_join("Loop"), cfg, "loop", true)
	var m_in := Motion.new()
	var m_out := Motion.new()
	if with_inout:
		m_in = _motion(rel.path_join("In"), cfg, "in", false)
		var in_is_aup2 := _has_aup2(rel.path_join("In"))
		if in_is_aup2 and not _has_aup2(rel.path_join("Out")) and bool(cfg.get("useSameMotionForInOut", true)):
			m_out = m_in.reversed()
			m_out.beats = float(cfg.get("outMotionMeasureCount", 0)) * BEATS_PER_MEASURE
		else:
			var out_dir := rel.path_join("In" if bool(cfg.get("useSameImageForInOut", true)) else "Out")
			m_out = _motion(out_dir, cfg, "out", false)
	return {"cfg": cfg, "in": m_in, "loop": m_loop, "out": m_out}


## 這一段動作建得出來嗎（先看設定檔與 aup2 檔頭，不載圖）：小節數 > 0，而且有 aup2 的格子或動作表有筆
func _can_build(dir: String, cfg: Dictionary, kind: String) -> bool:
	if float(cfg.get(kind + "MotionMeasureCount", 0)) <= 0.0:
		return false
	if _has_aup2(dir) and Aup2.load_file(ctx.skin.root.path_join(dir).path_join("Anime.aup2")).length > 0:
		return true
	return not _array(cfg, "dancer%sMotionIndex" % kind.capitalize()).is_empty()


## kind：in／loop／out（設定檔鍵的前綴）。目錄有 Anime.aup2 就攤 aup2 的每一格，否則照 dancer<Kind>MotionIndex 逐筆放 <dir>/<n>.png
func _motion(dir: String, cfg: Dictionary, kind: String, loop: bool) -> Motion:
	var m := Motion.new()
	m.beats = float(cfg.get(kind + "MotionMeasureCount", 0)) * BEATS_PER_MEASURE
	if _has_aup2(dir):
		var sc := Aup2.load_file(ctx.skin.root.path_join(dir).path_join("Anime.aup2"))
		if sc.length > 0:
			sc.build_index()
			for f in sc.length:
				m.steps.append(sc.draw_list(f, dir))
			m.cycle = sc.length
			return m
	var idx := _array(cfg, "dancer%sMotionIndex" % kind.capitalize())
	var n := idx.size()
	m.cycle = maxi(n - 1, 1) if loop else n  # 循環只輪前 n−1 筆（見檔頭）
	var bp := int(cfg.get(kind + "MotionBasePoint", 0))
	for e in n:
		var rel := dir.path_join("%d.png" % int(idx[e]))
		var t := tex(rel) if e < m.cycle else null  # 輪不到的最後一筆不載
		if t == null:
			m.steps.append([])
			continue
		var size := Vector2(t.get_width(), t.get_height())
		m.steps.append([{"tex": rel, "dst": Rect2(-_anchor(bp, size), size)}])
	return m


## 基準點在圖上的位置：0–8 是 3×3 格、由左上起一列一列（0 左上、1 上中、…、7 下中、8 右下）
static func _anchor(bp: int, size: Vector2) -> Vector2:
	var b := clampi(bp, 0, 8)
	return Vector2(size.x * (b % 3) / 2.0, size.y * (b / 3) / 2.0)


func _pos(cfg: Dictionary, kind: String, i: int) -> Vector2:
	var xs := _array(cfg, "dancer%sX" % kind)
	var ys := _array(cfg, "dancer%sY" % kind)
	return Vector2(float(xs[i]) if i < xs.size() else 0.0, float(ys[i]) if i < ys.size() else 0.0)


func _has_aup2(rel_dir: String) -> bool:
	return FileAccess.file_exists(ctx.skin.root.path_join(rel_dir).path_join("Anime.aup2"))


## 這一組有哪幾型（有 Config.json 的整數目錄），由小到大
func _types(set_dir: String) -> Array[int]:
	var out: Array[int] = []
	var base := ctx.skin.root.path_join(set_dir)
	if not DirAccess.dir_exists_absolute(base):
		return out
	for d in DirAccess.get_directories_at(base):
		if d.is_valid_int() and FileAccess.file_exists(base.path_join(d).path_join("Config.json")):
			out.append(int(d))
	out.sort()
	return out


## 資料夾底下（含子資料夾）.png 檔的磁碟位元組總和。limit ≥ 0：累加超過 limit 就提早回（回的是已累加的，> limit；
## Dancer/0 在 USB HDD 冷快取掃完整個資料夾要 1.2 秒）
static func _png_bytes(dir: String, limit := -1) -> int:
	var total := 0
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "png":
			var h := FileAccess.open(dir.path_join(f), FileAccess.READ)
			if h != null:
				total += h.get_length()
				if limit >= 0 and total > limit:
					return total
	for d in DirAccess.get_directories_at(dir):
		total += _png_bytes(dir.path_join(d), -1 if limit < 0 else limit - total)
		if limit >= 0 and total > limit:
			return total
	return total


static func _array(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, [])
	return v if v is Array else []


## MainConfig.json（UTF-8 BOM；SkinLoader.config() 只讀 Config.json）；沒有或格式不對回 {}
static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path).trim_prefix("﻿"))
	return data if data is Dictionary else {}
