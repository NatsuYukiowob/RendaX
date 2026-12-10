class_name FxTaikoPanel
extends FxComponent
## 左側太鼓面板：底、分數底板、難度圖示、名牌、小鼓（含打擊亮面）、連段（含彈跳與閃光）、分數（含彈跳）。
## 吃 &"input"（小鼓亮面）、&"hit"（連段與分數彈跳）、&"roll_hit"／&"balloon_hit"（分數彈跳）。
## 時鐘：FxClock.real（事件年齡一律 clock.age_of；閃光是全域週期，用 clock.real）。
##
## 數字（60fps；k＝判定字出現那一幀）：
## - 位置：小鼓 (310,308)、分數格 (113..233,287)；連段格上緣 332、
##   コンボ (338,401)。難度圖示 (27,351)；名牌原點 (−8,448)
##   （白底右端、1P 圈、金條右端同一個原點）。
## - 彈跳：只拉高、不拉寬，下緣釘在格子下緣。從打擊幀（k）起：連段 32 下、分數 24 下取多數（COMBO_SY／SCORE_SY）。
##   數字跟判定同一幀換。
##   分數連黃條、氣球的每一下都會重來（黃條每一下都回到原高再拉）；連段只有打擊音符。
## - 小鼓亮面：21 下（面 13、邊 8）。一般混色、平台不透明度 0.9，
##   6 幀後 3 幀淡掉、第 9 幀起不畫（DRUM_FLASH_A）。
## - 閃光（連段 >=50，銀與金都有，10–49 沒有）：MiniTaiko/Star.png 原尺寸，每一位同時一顆（位距 52，數字是 51）。全域週期 32.82 幀
##   （不跟拍子、不跟打擊、跨過 100 相位不變），一個週期三道（GLINT_PASSES），
##   每道 9 幀從格子上緣 +26 升到 +17。相位（GLINT_T0）只是個起點；
##   不透明度最後一幀約一半，其餘當 1；彈跳中的連段格上閃光的位置照沒彈的格子放。
## - 名牌：白底＋金條（Plates/00）＋1P 圈；字（有稱號兩行、沒有稱號只有名字一行）用皮膚的 Font/Default.otf 24px、置中。
##   上行（金條）黑字無邊、下行（白底）白字黑邊（Godot outline 12）。
##   上行沒做字距。金條上的星星動畫（Plates/00/Anime.aup2）沒做。

enum NumAlign { LEFT, CENTER, RIGHT }

## 小鼓亮面：按下那幀起每幀的不透明度；跑完不畫
const DRUM_FLASH_A: Array[float] = [0.9, 0.9, 0.9, 0.9, 0.9, 0.9, 0.62, 0.42, 0.21]
## 連段數字：打擊幀起每幀的垂直縮放（下緣不動）；跑完回 1
const COMBO_SY: Array[float] = [1.04, 1.12, 1.20, 1.18, 1.14, 1.10, 1.06, 1.04]
## 分數：同上
const SCORE_SY: Array[float] = [1.04, 1.08, 1.14, 1.12, 1.10, 1.08, 1.06, 1.03]
## 閃光從連段幾起
const GLINT_FROM := 50
## 閃光週期（實際秒）＝ 32.82 幀
const GLINT_PERIOD := 0.5470
## 第一道閃光的起點（實際秒的相位）：譜面 38.1252 秒
const GLINT_T0 := 38.1252
## 一個週期的三道：[第幾幀起, 中心離第一位格子左緣幾 px]
const GLINT_PASSES: Array = [[0, 32.0], [7, 49.0], [16, 21.0]]
## 每一位的星星間距：52，比數字的位距 51 寬 1px
const GLINT_PITCH := 52.0
## 每道每幀的中心離格子上緣幾 px；跑完消失
const GLINT_DY: Array[float] = [26.0, 25.0, 24.0, 22.0, 21.0, 20.0, 19.0, 18.0, 17.0]
## 每道每幀的不透明度（最後一幀約一半）
const GLINT_A: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5]

## 名牌的字（相對 nameplate 原點）：[置中框的中心 x, 基線 y]；Default.otf 24px
const NAME_AT := Vector2(192.5, 30.0)
const TITLE_AT := Vector2(191.0, 62.0)
## 沒有稱號時名牌只剩白底與名字：名字落在白底（82 高）正中的基線
const NAME_ONLY_AT := Vector2(192.5, 45.0)
const NAME_SIZE := 24
const TITLE_OUTLINE := 12
## 置中用的框寬（字比這個窄就好）
const TEXT_BOX := 300.0

const PANEL := SkinLoader.IMG + "MiniTaiko/Background_1P.png"
const SCORE_BG := SkinLoader.IMG + "MiniTaiko/Background_Score.png"
const MINI_TAIKO := SkinLoader.IMG + "MiniTaiko/MiniTaiko.png"
const COMBO_NUMBER := SkinLoader.IMG + "MiniTaiko/Combo_Number.png"
const COMBO_TEXT := SkinLoader.IMG + "MiniTaiko/Combo_MiniText.png"
const SCORE := SkinLoader.IMG + "MiniTaiko/Score.png"
## 5 列 × 90：かんたん、ふつう、むずかしい、おに、おに（紫＝裏）
const COURSE_SYMBOL := SkinLoader.IMG + "MiniTaiko/CourseSymbol.png"
const COURSE_ROWS := {"easy": 0, "normal": 1, "hard": 2, "oni": 3, "ura": 4}
const STAR := SkinLoader.IMG + "MiniTaiko/Star.png"
## NamePlate_Base 是不規則的拼圖：(0,0,338,82) 白底、(0,82,82,82) 1P 紅圈那一格（實測連通區域）
const NP_BASE := "Image/99.Common/NamePlate/NamePlate_Base.png"
const NP_WHITE := Rect2(0, 0, 338, 82)
const NP_1P := Rect2(0, 82, 82, 82)
const NP_PLATE := "Image/99.Common/NamePlate/Plates/00/Base.png"
const FONT := "Font/Default.otf"
const PLAYER := "res://data/player.json"
const PLAYER_DEFAULT := {"name": "Player", "title": ""}

var _flash := {}  # MiniTaiko 幀索引 → 按下時的譜面秒
var _combo_t := -INF  # 最後一次連段彈跳的譜面秒
var _score_t := -INF  # 最後一次分數彈跳的譜面秒
var _texts: Array[Dictionary] = []  # 名牌的字（有稱號兩行、沒有一行；setup 時組好，每幀重用）


func layer() -> int:
	return EnsoView.Layer.PANEL


func setup(c: FxContext) -> void:
	super(c)
	var at := c.layout.point("nameplate") if c.layout != null else Vector2.ZERO
	_texts = nameplate_texts(at, load_player())
	# 面板的圖每張譜都畫；Star 只有連段到 GLINT_FROM 才用 → 到不了的譜不載
	var glint := c.can_reach_combo(GLINT_FROM)
	for rel in textures():
		if rel != STAR or glint:
			tex(rel)


## 名牌的字：data/player.json（設定畫面接手）；讀不到或欄位不是字串就用預設
static func load_player(path := PLAYER) -> Dictionary:
	var out := PLAYER_DEFAULT.duplicate()
	var json := JSON.new()  # 不用 JSON.parse_string：壞檔會 push_error，這裡壞檔是正常情況（用預設）
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK:
		return out
	var data: Variant = json.data
	if data is Dictionary:
		for k: String in out:
			if data.get(k) is String:
				out[k] = data[k]
	return out


func on_event(ev: Dictionary) -> void:
	match ev["type"]:
		&"input":
			_flash[DrumPad.frame_of(int(ev["side"]), bool(ev["outer"]))] = float(ev["t"])
		&"hit":
			_combo_t = float(ev["t"])
			_score_t = _combo_t
		&"roll_hit", &"balloon_hit":
			_score_t = float(ev["t"])


func reset() -> void:
	_flash.clear()
	_combo_t = -INF
	_score_t = -INF


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ctx == null or ctx.layout == null:
		return out
	var l := ctx.layout
	if tex(PANEL) != null:
		out.append({"tex": PANEL, "dst": l.rect("taiko_panel")})
	# 分數的半透明黑底板（整張跟面板同尺寸、底板畫在 (0,8)–(304,64)）
	if tex(SCORE_BG) != null:
		out.append({"tex": SCORE_BG, "dst": l.rect("taiko_panel")})
	_course_symbol(out)
	_nameplate(out)
	var t := tex(MINI_TAIKO)
	if t != null:
		# 180×1000＝5 格同座標：0 鼓身、1 右面、2 左面、3 右邊、4 左邊（實測 bbox，見 DrumPad.frame_of）。
		# 鼓不是在面板正中央（皮膚擺在右半，左半留給分數與連擊）→ 位置由 layout 給。
		var w := float(t.get_width())
		var h := t.get_height() / 5.0
		var dest := Rect2(l.point("mini_taiko"), Vector2(w, h))
		out.append({"tex": MINI_TAIKO, "dst": dest, "src": Rect2(0, 0, w, h)})
		for frame: int in _flash:
			var f := anim_frame(clock.age_of(float(_flash[frame])))
			if f < DRUM_FLASH_A.size():
				out.append({"tex": MINI_TAIKO, "dst": dest, "src": Rect2(0, frame * h, w, h),
						"mod": Color(1, 1, 1, DRUM_FLASH_A[f])})
	if ctx.judge == null:
		return out
	var s := ctx.judge.summary()
	# 連擊：數字置中疊在鼓面上，下面再壓一行「コンボ」
	if s.combo >= 10:
		var first := out.size()
		_number(out, s.combo, COMBO_NUMBER, 10, 3, combo_row(s.combo), l.point("combo"),
				l.number("combo_advance"), NumAlign.CENTER, _sy(clock, _combo_t, COMBO_SY))
		var cells := out.slice(first)
		var mini := tex(COMBO_TEXT)
		if mini != null:
			out.append({"tex": COMBO_TEXT, "dst": Rect2(l.point("combo_text"), mini.get_size())})
		if s.combo >= GLINT_FROM:
			_glints(out, clock, cells, l.point("combo").y)
	# 分數用 Score.png（10×3＝39×50／格，白／橘／青），不是連擊的 Combo_Number（66×78，大一倍）。
	# 靠右：5 位數起點 113、6 位數起點 83 → 最後一格固定在 263
	_number(out, s.score, SCORE, 10, 3, 0, l.point("score"), l.number("score_advance"), NumAlign.RIGHT,
			_sy(clock, _score_t, SCORE_SY))
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([PANEL, SCORE_BG, MINI_TAIKO, COMBO_NUMBER, COMBO_TEXT, SCORE, COURSE_SYMBOL, STAR,
			NP_BASE, NP_PLATE])


## 連擊數字用 Combo_Number 的哪一列（2026-11-11：10~49 白、50~99 銀、100＋ 金）
static func combo_row(combo: int) -> int:
	if combo < 50:
		return 0
	return 1 if combo < 100 else 2


## 彈跳表的這一幀（沒有進行中的彈跳回 1）
static func _sy(clock: FxClock, t: float, table: Array[float]) -> float:
	if t == -INF:
		return 1.0
	var f := anim_frame(clock.age_of(t))
	return table[f] if f < table.size() else 1.0


func _course_symbol(out: Array[Dictionary]) -> void:
	var t := tex(COURSE_SYMBOL)
	if t == null or ctx.judge == null or not COURSE_ROWS.has(ctx.judge.course.name):
		return
	var h := t.get_height() / 5.0
	out.append({"tex": COURSE_SYMBOL, "dst": Rect2(ctx.layout.point("course_symbol"), Vector2(t.get_width(), h)),
			"src": Rect2(0, int(COURSE_ROWS[ctx.judge.course.name]) * h, t.get_width(), h)})


func _nameplate(out: Array[Dictionary]) -> void:
	var plate := tex(NP_PLATE)
	out.append_array(nameplate_items(tex(NP_BASE) != null, plate.get_size() if plate != null else Vector2.ZERO,
			ctx.layout.point("nameplate"), _texts))


## 名牌的字（相對 at＝名牌原點）；選曲、成績畫面共用。稱號是空的（或只有空白）時只回名字一項，置中在白底上
static func nameplate_texts(at: Vector2, p: Dictionary) -> Array[Dictionary]:
	if String(p["title"]).strip_edges() == "":
		return [
			{"text": p["name"], "font": FONT, "size": NAME_SIZE, "pos": at + NAME_ONLY_AT - Vector2(TEXT_BOX * 0.5, 0),
					"color": Color.BLACK, "align": HORIZONTAL_ALIGNMENT_CENTER, "width": TEXT_BOX},
		]
	return [
		{"text": p["name"], "font": FONT, "size": NAME_SIZE, "pos": at + NAME_AT - Vector2(TEXT_BOX * 0.5, 0),
				"color": Color.BLACK, "align": HORIZONTAL_ALIGNMENT_CENTER, "width": TEXT_BOX},
		{"text": p["title"], "font": FONT, "size": NAME_SIZE, "pos": at + TITLE_AT - Vector2(TEXT_BOX * 0.5, 0),
				"color": Color.WHITE, "align": HORIZONTAL_ALIGNMENT_CENTER, "width": TEXT_BOX,
				"outline": TITLE_OUTLINE, "outline_color": Color.BLACK},
	]


## 白底 → 金條 → 1P 圈（圈蓋在金條左端上）→ 字（有稱號兩行；texts 只有一項＝沒有稱號，不畫金條），全部同一個原點 at（1P 圈可另給位移 one_p_offset，演奏畫面不用）。
## 底圖讀不到（has_base＝false）就整個不畫（字不要浮在面板上）；金條讀不到（plate_size＝0）只略過金條
static func nameplate_items(has_base: bool, plate_size: Vector2, at: Vector2, texts: Array[Dictionary],
		one_p_offset := Vector2.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not has_base:
		return out
	out.append({"tex": NP_BASE, "dst": Rect2(at, NP_WHITE.size), "src": NP_WHITE})
	if plate_size != Vector2.ZERO and texts.size() >= 2:
		out.append({"tex": NP_PLATE, "dst": Rect2(at, plate_size)})
	out.append({"tex": NP_BASE, "dst": Rect2(at + one_p_offset, NP_1P.size), "src": NP_1P})
	out.append_array(texts)
	return out


## 連段每一位上的閃光；cells＝這一幀連段數字的清單項目（取第一位的格子左緣與位數），top＝沒彈跳時的格子上緣
func _glints(out: Array[Dictionary], clock: FxClock, cells: Array[Dictionary], top: float) -> void:
	var t := tex(STAR)
	if t == null:
		return
	# +1e-6：剛好在週期起點時 fposmod 可能算成 PERIOD − ε（整個週期的最後一幀），跟 anim_frame 的 eps 同一回事
	var f := anim_frame(fposmod(clock.real - GLINT_T0 + 1e-6, GLINT_PERIOD))
	var size := t.get_size()
	for p: Array in GLINT_PASSES:
		var g := f - int(p[0])
		if g < 0 or g >= GLINT_DY.size():
			continue
		for i in cells.size():
			var c := Vector2((cells[0]["dst"] as Rect2).position.x + float(p[1]) + i * GLINT_PITCH, top + GLINT_DY[g])
			out.append({"tex": STAR, "dst": Rect2(c - size * 0.5, size), "mod": Color(1, 1, 1, GLINT_A[g])})


## 數字一格一格往右排。advance＝每位推進的距離，給 0 就用整格寬；皮膚是把格裡的字緊排
## （分數格寬 39 推進 30、連擊格寬 66 推進 51），格的留白是透明的，讓相鄰格重疊即可。
## at 的意思隨對齊方式變：LEFT＝第一格左上角、RIGHT＝最後一格左上角、CENTER＝整串的中心 x。
## sy＝垂直縮放（彈跳），下緣不動。
func _number(out: Array[Dictionary], value: int, rel: String, cols: int, rows: int, row: int,
		at: Vector2, advance := 0.0, align := NumAlign.LEFT, sy := 1.0) -> void:
	var t := tex(rel)
	if t == null:
		return
	var w := t.get_width() / float(cols)
	var h := t.get_height() / float(rows)
	var step := advance if advance > 0.0 else w
	var text := str(maxi(value, 0))
	var span := (text.length() - 1) * step
	var x0 := at.x
	match align:
		NumAlign.RIGHT: x0 = at.x - span
		NumAlign.CENTER: x0 = at.x - (span + w) * 0.5
	var y := at.y + h - h * sy
	for i in text.length():
		var digit := text.unicode_at(i) - 48
		if digit < 0 or digit > 9:
			continue
		out.append({"tex": rel, "dst": Rect2(x0 + i * step, y, w, h * sy), "src": Rect2(digit * w, row * h, w, h)})
