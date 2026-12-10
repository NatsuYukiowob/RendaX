class_name FxSeNotes
extends FxComponent
## 軌道下方的音符名稱列（ドン／カッ／ド／コ／カ／連打ーっ!!／ふうせん）。哪顆用哪一列由 SeRule.kinds() 決定。
## 不用時鐘的 real／beat：位置跟音符一樣用譜面時間 FxClock.now。
##
## 位置與「這一瞬間軌道上有什麼」直接借 FxNotes.track()（自己持有一份 FxNotes，不另算捲動），
## 所以字一定在音符正下方，打掉的音符（track() 不給）字也跟著消失。
## 行為：
## - 字：SENotes.png 一列 130×40，格子置中在音符 x（字 − 音符 −0.5／+0.5 px，10 個）、上緣 y ＝ se_row.y
##   （489）。
## - 打掉：字跟音符同一幀消失。放過去（不可）：字跟著音符往左捲。
## - 黃條：連打在頭 x、っ!! 在尾 x，連打照樣捲過判定圈（不停）。SENotes_Rolling.png（1×40）從頭 x 拉到尾 x、
##   y 比字低 1px（起訖約頭 +1～+6、尾 −2～−5 px，取頭尾），畫在兩個字下面。
##   這裡不做線中間白、兩端灰（1px 貼圖雙線性取樣到透明邊界的效果），畫成一整條。
## - 氣球：ふうせん 跟著球頭，進行中停在判定圈（619），**第一下打中就消失**（FxNotes 的氣球要打滿才消失）。
## - 重疊時誰在上面：照音符的順序（先到的在上）。

const SHEET := SkinLoader.IMG + "SENotes.png"
const LINE := SkinLoader.IMG + "SENotes_Rolling.png"
## SENotes.png 一格的寬、高（130×440 ＝ 11 列 × 40）
const CELL_W := 130.0
const CELL_H := 40.0
## 延伸線比字低幾 px（線的白芯在第 18–21 列，素材是 17–20）
const LINE_DY := 1.0

## 借位置與剔除用（不畫）
var _track: FxNotes = null
## Note → SENotes.png 的列；playlist 重建（分岐換路線）時在 draw_list() 裡重算（只由 playlist 決定，重複呼叫結果一樣）
var _kinds: Dictionary = {}
var _kinds_rev: int = -1
var _kinds_pl: Playlist = null


func layer() -> int:
	return EnsoView.Layer.LANE


func setup(c: FxContext) -> void:
	super(c)
	_track = FxNotes.new()
	_track.setup(c)
	# 連打線只有黃條（5、6）才畫；每張譜都有的字表一定要
	var roll := c.has_note_type([5, 6])
	for p in textures():
		if p != LINE or roll:
			tex(p)


func reset() -> void:
	if _track != null:
		_track.reset()


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _track == null:
		return out
	_ensure_kinds()
	var y := ctx.layout.rect("se_row").position.y
	for item in _track.track(clock.now):
		match int(item["kind"]):
			FxNotes.Kind.ROLL:
				_line(out, float(item["x"]), float(item["tail_x"]), y)
				_glyph(out, SeRule.ROLL, float(item["x"]), y)
				_glyph(out, SeRule.ROLL_TAIL, float(item["tail_x"]), y)
			FxNotes.Kind.BALLOON:
				if int(item["hits"]) == 0:
					_glyph(out, int(_kinds.get(item["note"], -1)), float(item["x"]), y)
			FxNotes.Kind.NOTE:
				_glyph(out, int(_kinds.get(item["note"], -1)), float(item["x"]), y)
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([SHEET, LINE])


func _ensure_kinds() -> void:
	var pl := ctx.judge.playlist if ctx.judge != null else null
	if pl == null:
		_kinds = {}
		return
	if pl == _kinds_pl and pl.revision == _kinds_rev:
		return
	_kinds = {}
	var k := SeRule.kinds(pl.notes)
	for i in pl.notes.size():
		_kinds[pl.notes[i]] = k[i]
	_kinds_pl = pl
	_kinds_rev = pl.revision


func _glyph(out: Array[Dictionary], row: int, x: float, y: float) -> void:
	if row < 0 or tex(SHEET) == null:
		return
	out.append({"tex": SHEET, "src": Rect2(0, row * CELL_H, CELL_W, CELL_H),
			"dst": Rect2(x - CELL_W * 0.5, y, CELL_W, CELL_H)})


## 負 SCROLL 時尾在頭左邊 → 取左右
func _line(out: Array[Dictionary], head: float, tail: float, y: float) -> void:
	var t := tex(LINE)
	if t == null or is_equal_approx(head, tail):
		return
	out.append({"tex": LINE, "dst": Rect2(minf(head, tail), y + LINE_DY, absf(tail - head), t.get_height())})
