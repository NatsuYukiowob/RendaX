class_name FxNotes
extends FxComponent
## 軌道上的小節線、黃條、氣球、音符。位置用譜面時間 FxClock.now；音符表情用 face()（連段、FxClock.beat、gogo）。
##
## track() 回傳「軌道上這一瞬間有什麼」的純資料（kind ＋ 幾何 ＋ 音符），EnsoView.draw_list() 轉呼叫它，
## 測試靠它驗幾何而不必比對像素；draw_list() 再把它換成貼圖清單。

enum Kind { BAR, ROLL, BALLOON, NOTE }

## 音符表情的連段門檻（見 face()）：到這個數開始每拍開合一次、到 FACE_FAST_COMBO 起一拍兩次
const FACE_OPEN_COMBO := 10
const FACE_FAST_COMBO := 50
## 黃條每打一下，身與尾的綠、藍各降多少（見 roll_red()）：第 5 下起全紅
const ROLL_RED_STEP := 0.2

var _judge_x: float = 0.0
var _judge_y: float = 0.0
var _cull_left: float = 0.0
var _cull_right: float = 0.0
var _canvas: float = 195.0

var _note_culler: ScrollModel.Culler = null
var _bar_culler: ScrollModel.Culler = null
var _culler_rev: int = -1
var _culler_mult: float = -1.0
var _last_now: float = 0.0


func layer() -> int:
	return EnsoView.Layer.LANE


func setup(c: FxContext) -> void:
	super(c)
	var band := c.layout.rect("lane_band")
	_canvas = maxf(c.layout.number("note_canvas"), 1.0)
	_judge_x = c.layout.point("judge_circle").x
	_judge_y = c.layout.point("judge_circle").y
	# 左界不能用 judge_x − 大音符半徑：不可要到音符時間 +108ms 才登記，那時音符還整個在軌道上
	_cull_left = band.position.x - _canvas * 0.5
	_cull_right = band.end.x + _canvas


## Culler 留給下一次 track() 用正確的 now 建
func reset() -> void:
	_culler_rev = -1


## 軌道上這一瞬間要畫的東西，順序即繪製順序（先畫的在下層）
func track(now: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ctx == null or ctx.judge == null:
		return out
	_ensure_cullers(now)
	if now < _last_now - 0.001:
		# Culler.at() 只能往前走 → 時間倒退（音訊收斂把時鐘往回拉、seek、從頭再來）就得重掃，否則軌道會一直空白
		_note_culler.rebuild(now)
		_bar_culler.rebuild(now)
	_last_now = now
	var judge := ctx.judge
	var mult := ctx.speed_mult
	var pl := judge.playlist
	for i in _bar_culler.at(now):
		var b := pl.bars[i]
		if not b.visible:
			continue
		out.append({
			"kind": Kind.BAR,
			"x": ScrollModel.x_at(_judge_x, b.time, now, b.bpm, b.scroll, mult),
		})
	var rolls: Array[Dictionary] = []
	var balloons: Array[Dictionary] = []
	var notes: Array[Dictionary] = []
	var vis := _note_culler.at(now)
	# 索引遞增 → 反向跑，時間晚的先進清單（先畫＝在下層），先到的音符疊在上面
	for k in range(vis.size() - 1, -1, -1):
		var n := pl.notes[vis[k]]
		var res := judge.result_of(n)
		if res == Judge.Res.SKIPPED:
			continue
		var x := ScrollModel.x_at(_judge_x, n.time, now, n.bpm, n.scroll, mult)
		match n.type:
			5, 6:
				var tail := ScrollModel.x_at(_judge_x, n.end_time, now, n.bpm, n.scroll, mult)
				rolls.append({
					"kind": Kind.ROLL, "x": x, "tail_x": tail, "note": n, "big": n.type == 6,
					"active": now >= n.time and now <= n.end_time,
				})
			7, 9:
				var hits := judge.roll_hits_of(n)
				# 第一下打中就不畫：換成彈出物（FxBalloonPopup／FxBalloonChara；氣球第一下起被咚醬蓋住、之後也沒再出現，
				# 名稱列的字是第一下就收）。balloon == 0 的氣球（#BALLOON 數量不足）當成需要 1 下（Rules.balloon_need）
				if hits > 0:
					continue
				var running := now >= n.time and now <= n.end_time
				balloons.append({
					"kind": Kind.BALLOON, "x": _judge_x if running else x, "note": n,
					"hits": hits, "need": Rules.balloon_need(n), "active": running,
				})
			_:
				if res == Judge.Res.GOOD or res == Judge.Res.OK:
					continue  # 打掉的音符飛走了；不可的繼續往左捲，照太鼓的樣子
				notes.append({
					"kind": Kind.NOTE, "x": x, "note": n,
					"sheet": n.type - 1, "big": n.type == 3 or n.type == 4,
				})
	out.append_array(rolls)
	out.append_array(balloons)
	out.append_array(notes)
	return out


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var face := _face(clock)
	for item in track(clock.now):
		match int(item["kind"]):
			Kind.BAR:
				_bar(out, item)
			Kind.ROLL:
				_roll(out, item, face)
			Kind.BALLOON:
				_balloon(out, item, face)
			Kind.NOTE:
				_centered(out, SkinLoader.IMG + "Notes/Normal/%d/%d.png" % [face, int(item["sheet"])],
						Vector2(float(item["x"]), _judge_y))
	return out


func textures() -> PackedStringArray:
	var out := PackedStringArray([SkinLoader.IMG + "Bar.png"])
	for face in 3:
		for i in 11:
			out.append(SkinLoader.IMG + "Notes/Normal/%d/%d.png" % [face, i])
	return out


func _ensure_cullers(now: float) -> void:
	var rev := ctx.judge.playlist.revision
	if _note_culler != null and rev == _culler_rev and is_equal_approx(ctx.speed_mult, _culler_mult):
		return
	var pl := ctx.judge.playlist
	_note_culler = ScrollModel.Culler.new(pl.notes, _judge_x, _cull_left, _cull_right, ctx.speed_mult)
	_bar_culler = ScrollModel.Culler.new(pl.bars, _judge_x, _cull_left, _cull_right, ctx.speed_mult)
	_note_culler.rebuild(now)
	_bar_culler.rebuild(now)
	_culler_rev = rev
	_culler_mult = ctx.speed_mult
	_last_now = now


## 音符表情（Notes/Normal/<face>/：0 閉嘴、1 張嘴、2 Go-Go 的張嘴）：
## - 連段 < 10：一直閉嘴。10–49：每拍的後半拍張嘴。50 以上：每半拍的前一半張嘴（一拍開合兩次）。
## - Go-Go：跟 50 以上同一個節奏，張嘴那一段用 2、閉嘴用 0（Go-Go 的閉嘴是 0 的圓眼睛）。
## **假設**：開合跟著拍子（beat 的相位）走、不是固定秒數。
## 這個皮膚的咚醬與舞者是用拍子設定的，所以取拍子。Go-Go 中連段 < 50 照 Go-Go 的節奏。
## 已知限制：連段跨過 10／50 時新節奏有時晚到下一個半拍。
static func face(combo: int, beat: float, gogo: bool) -> int:
	if gogo or combo >= FACE_FAST_COMBO:
		if fposmod(beat * 2.0, 1.0) < 0.5:
			return 2 if gogo else 1
		return 0
	if combo >= FACE_OPEN_COMBO and fposmod(beat, 1.0) >= 0.5:
		return 1
	return 0


func _face(clock: FxClock) -> int:
	var combo := ctx.judge.summary().combo if ctx.judge != null else 0
	return face(combo, clock.beat, clock.gogo)


func _bar(out: Array[Dictionary], item: Dictionary) -> void:
	var t := tex(SkinLoader.IMG + "Bar.png")
	if t == null:
		return
	# 原尺寸、上緣 layout.json 的 bar_top（第 289–486 列＝Bar.png 3×198；
	# 以前拉成音符帶的 195 高、下緣差 4px）
	var w := float(t.get_width())
	out.append({"tex": SkinLoader.IMG + "Bar.png",
			"dst": Rect2(float(item["x"]) - w * 0.5, ctx.layout.number("bar_top"), w, float(t.get_height()))})


func _roll(out: Array[Dictionary], item: Dictionary, face: int) -> void:
	var base := 7 if bool(item["big"]) else 4
	var head := float(item["x"])
	var tail := float(item["tail_x"])
	var y := _judge_y - _canvas * 0.5
	var red := roll_red(ctx.judge.roll_hits_of(item["note"]))
	# 身體先畫（在頭尾下層），橫向拉伸。負 SCROLL／負 BPM 時尾在頭左邊 → 取絕對值，不然沒有身體
	var body := SkinLoader.IMG + "Notes/Normal/%d/%d.png" % [face, base + 1]
	if tex(body) != null and not is_equal_approx(head, tail):
		out.append(_tinted({"tex": body, "dst": Rect2(minf(head, tail), y, absf(tail - head), _canvas)}, red))
	var cap := SkinLoader.IMG + "Notes/Normal/%d/%d.png" % [face, base + 2]
	if tex(cap) != null:
		out.append(_tinted({"tex": cap, "dst": roll_cap_rect(tail, _judge_y, _canvas)}, red))
	_centered(out, SkinLoader.IMG + "Notes/Normal/%d/%d.png" % [face, base], Vector2(head, _judge_y))


## 黃條身與尾的顏色：這條黃條打了 hits 下 → mod (1, g, g)，g ＝ 1 − ROLL_RED_STEP × hits，到 0（全紅）為止、不恢復；頭不變。
## 尾端的綠色比 0.79／0.59／0.39／0.20／0，跟分數變化（＝這一下）同一幀換；
## 外框 (30,30,30) 在打數 2 時是 RGB (28,17,17)、全紅時 (28,0,0) → 綠與藍一起乘。狀態直接取 Judge 的打數：seek（清打數）後自然回黃
static func roll_red(hits: int) -> Color:
	var g := maxf(1.0 - ROLL_RED_STEP * hits, 0.0)
	return Color(1, g, g)


## 沒打過（白）就不加 mod，清單跟改之前一樣
func _tinted(item: Dictionary, mod: Color) -> Dictionary:
	if mod != Color.WHITE:
		item["mod"] = mod
	return item


## 黃條尾端圖的位置：圓頭只在畫布左側（測試用的皮膚 6.png 是左 53px、9.png 左 82px）→ 畫布左緣對齊 tail，
## 圓頭接在身體結束處。置中畫的話身體會從圓頭右邊凸出一截。
## skipped: 負 SCROLL（尾在頭左邊）時圓頭方向反了，譜面庫用到再處理
static func roll_cap_rect(tail: float, judge_y: float, canvas: float) -> Rect2:
	return Rect2(tail, judge_y - canvas * 0.5, canvas, canvas)


func _balloon(out: Array[Dictionary], item: Dictionary, face: int) -> void:
	var rel := SkinLoader.IMG + "Notes/Normal/%d/10.png" % face
	var t := tex(rel)
	if t == null:
		return
	# 390×195：圓頭中心在 (97,97)，右半是球身
	var x := float(item["x"]) - _canvas * 0.5
	out.append({"tex": rel, "dst": Rect2(x, _judge_y - _canvas * 0.5, t.get_width(), t.get_height())})


func _centered(out: Array[Dictionary], rel: String, center: Vector2) -> void:
	if tex(rel) != null:
		out.append({"tex": rel, "dst": Rect2(center - Vector2(_canvas, _canvas) * 0.5, Vector2(_canvas, _canvas))})
