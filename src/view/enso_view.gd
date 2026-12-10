class_name EnsoView
extends Control
## 演奏畫面。只做三件事：
## 1. 每幀用 PlayEvents 比對 Judge 產生事件，派給所有演出元件（COMPONENTS）；
## 2. 收集各元件的繪製清單，依圖層（Layer）畫到各自的子 CanvasItem；
## 3. 每幀對所有子 CanvasItem queue_redraw()（子 CanvasItem 不會跟著父節點重畫，漏掉的那層會凍在第一幀）。
##
## 每個圖層一個子 Node2D；圖層底下依清單順序把「連續同一種混色（與同一種 "fx"）」切成一段（blend_runs），
## 每段一個孫 Node2D（CanvasItemMaterial 是整個 CanvasItem 的屬性），節點重複使用。
## 清單項目的 "fx"（可省）：畫的時候套的 shader。CharaTint.FX（咚醬換色）與 FxWhite.FX（曲終的閃白）；材質在第一次有那一段時才建（沒有咚醬的局不建），
## 套了 shader 的段一律一般混色（項目同時帶 "blend" 的，blend 不生效）。
## 座標一律 1920×1080 基準，_paint() 開頭套 Layout.transform_for()。
##
## 清單在 advance() 時算好、draw callback 只照單畫：段數要先知道才能配節點，
## 而 Godot 不允許在別的 CanvasItem 的 draw callback 裡畫到這一個。
## drum_hit() 只派事件不重算：重播一幀可能送好幾下，由這一幀的 advance() 一次算完。

## 圖層（由下到上）。FLYING 在 GAUGE 與 EXPLOSION 之間：飛行音符
## 被爆炸、判定字、連段橫幅、連打扇子蓋住，自己蓋在魂槽上（原本 FLYING 在 POPUP 之上）。
## SONG_INFO（曲名）緊接在 FLYING 之上：曲名蓋在飛行音符與煙火上，右上角碰不到爆炸
enum Layer { BG, LOWER, CHARA, LANE, GAUGE, FLYING, SONG_INFO, EXPLOSION, PANEL, JUDGE_TEXT, POPUP, END }

## 軌道清單（draw_list()）的種類，定義在 FxNotes
const Kind = FxNotes.Kind

## 演出元件註冊表：一行一個。同一圖層內照這裡的順序畫（先列的在下面）。
## POPUP 層內的順序：連段橫幅 → 咚醬 → 連打扇子 → 氣球彈出物（對話框、氣球、剩餘打數）。
## LOWER 層內：舞者 → footer → 觀眾 → Go-Go 火柱。
## CHARA 層內：咚醬（含滿魂光暈）→ 成績段位徽章 → 判定數面板（半透明蓋在咚醬與徽章上）→ 加分字。
const COMPONENTS: Array = [
	preload("res://src/view/fx/background.gd"),
	preload("res://src/view/fx/dancers.gd"),
	preload("res://src/view/fx/footer.gd"),
	preload("res://src/view/fx/mob.gd"),
	preload("res://src/view/fx/gogo_splash.gd"),
	preload("res://src/view/fx/lane.gd"),
	preload("res://src/view/fx/gogo_fire.gd"),
	preload("res://src/view/fx/lane_flash.gd"),
	preload("res://src/view/fx/hit_disc.gd"),
	preload("res://src/view/fx/notes.gd"),
	preload("res://src/view/fx/se_notes.gd"),
	preload("res://src/view/fx/gauge.gd"),
	preload("res://src/view/fx/explosion.gd"),
	preload("res://src/view/fx/taiko_panel.gd"),
	preload("res://src/view/fx/judge_text.gd"),
	preload("res://src/view/fx/combo_banner.gd"),
	preload("res://src/view/fx/balloon_chara.gd"),
	preload("res://src/view/fx/roll_fan.gd"),
	preload("res://src/view/fx/balloon_popup.gd"),
	preload("res://src/view/fx/flying_notes.gd"),
	preload("res://src/view/fx/song_title.gd"),
	preload("res://src/view/fx/chara.gd"),
	preload("res://src/view/fx/score_rank.gd"),
	preload("res://src/view/fx/scoreboard.gd"),
	preload("res://src/view/fx/score_add.gd"),
	preload("res://src/view/fx/end_show.gd"),
]

## 魂槽格數。數值在 FxGauge，這裡留給既有的呼叫者（test_layout.gd）
const GAUGE_CELLS := FxGauge.GAUGE_CELLS

## 派給元件的每一個演出事件（PlayEvents 的格式；含 drum_hit 的 &"input"）也從這裡發一份：PlaySession 接去播聲音
signal fx_event(ev: Dictionary)

## 譜面秒
var now: float = 0.0
## 音符捲動倍率（使用者的音符速度設定）
var speed_mult: float = 1.0
## 練習速度（PlaySession 設，變速後要 reset()）。FxClock.real ＝ now ／ speed
## 變速當下背景的相位要接得上（照實際時間走、不隨速度跳）：改 speed 時把差額記進 FxContext.phase_shift
var speed: float = 1.0:
	set(v):
		var from := speed if speed > 0.0 else 1.0
		var to := v if v > 0.0 else 1.0
		_ctx.phase_shift += (now - FxBackground.PHASE_ORIGIN) * (1.0 / from - 1.0 / to)
		speed = v

var skin: SkinLoader
var layout: Layout
var judge: Judge

## 最近的判定紀錄 [{res: Judge.Res, big: bool, passed: bool, t0: 譜面秒}]（含漏打；畫面只畫最後一筆不是漏打的），由測試讀（判定字元件持有）
var effects: Array[Dictionary]:
	get:
		return _judge_text.effects if _judge_text != null else ([] as Array[Dictionary])

var _ctx := FxContext.new()
var _events := PlayEvents.new()
var _clock: FxClock = FxClock.new()
var _components: Array[FxComponent] = []
var _notes: FxNotes = null  # draw_list() 轉呼叫它
var _judge_text: FxJudgeText = null  # effects 讀它

var _layers: Array[Node2D] = []  # 依 Layer
var _runs: Array = []  # 每層的段節點 Array[Node2D]（只增不減，多的畫空清單）
var _run_items := {}  # 段節點 → 這一幀要畫的清單
var _painter := DrawPainter.new()  # 畫法（與成績畫面共用）；skin／layout 每次用之前從這裡同步
var _fx_materials: Dictionary:  # fx → ShaderMaterial（第一次用到才建；在 DrawPainter 裡，測試讀這個名字）
	get:
		return _painter._fx_materials
var _reported := {}  # 已經 push_error 過的元件字串（每個只報一次）


func _init() -> void:
	for cls: Script in COMPONENTS:
		var c: FxComponent = cls.new()
		_components.append(c)
		if c is FxNotes:
			_notes = c
		elif c is FxJudgeText:
			_judge_text = c
	# 圖層節點在建構時就建好：桌面截圖工具在 SceneTree._init() 裡 add_child 後馬上 advance()，
	# 那時 _ready() 還沒跑，放在 _ready() 的話第一次算出來的清單沒有節點可以掛
	for l in Layer.size():
		var n := Node2D.new()
		n.name = Layer.keys()[l]
		add_child(n)
		_layers.append(n)
		_runs.append([])


## info：這一局的資訊（可省）。"sets"＝選組（StageSets.roll() 的結果；沒給就在這裡抽）；"title"＝曲名（沒給＝""）；
## "drum_mode"＝鼓面模式（PlayHud.DrumMode，沒給＝輪廓線；不透明時舞者不載）。
## 元件 setup 之前抄進 FxContext。
func setup(s: SkinLoader, l: Layout, j: Judge, info: Dictionary = {}) -> void:
	skin = s
	layout = l
	judge = j
	if s != null:
		s.reset_pack_stats()  # 每局一份（見 SkinLoader.reset_pack_stats）
	# 這一層只負責畫。不設 IGNORE 的話 Control 預設 STOP，會把觸控吃掉，
	# 疊在上面的 PlayHud 就收不到 _unhandled_input。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.skin = s
	_ctx.layout = l
	_ctx.judge = j
	_ctx.speed_mult = speed_mult
	_ctx.phase_shift = 0.0  # 這一局的背景相位從頭算（現在的 speed 就是這局的速度）
	var root := s.root if s != null else ""
	var old_sets := _ctx.sets
	_ctx.sets = StageSets.resolve(root, info["sets"]) if info.has("sets") else StageSets.roll(root)
	_ctx.song_title = str(info.get("title", ""))
	_ctx.drum_mode = int(info.get("drum_mode", PlayHud.DrumMode.OUTLINE))
	# 元件跨 setup 留著（氣球咚醬的動作載一次就好），只重新 setup
	for c in _components:
		c.setup(_ctx)
	_release_sets(old_sets, _ctx.sets)
	_print_pack_report()
	reset()  # Culler 留給第一次 advance() 用正確的 now 建
	_clock = FxClock.make(judge, now, speed)


## 掛上重播腳本時換成它記的組（開演前：PlaySession.start()、桌面渲染工具）。沒給的類別、皮膚沒有的組 → 0（StageSets.resolve）。
## 只重新 setup 跟選組有關的元件（uses_sets()）；組沒變就什麼都不做。上一組的貼圖從 SkinLoader 放掉（_release_sets）。
func apply_sets(sets: Dictionary) -> void:
	if skin == null:
		return
	var resolved := StageSets.resolve(skin.root, sets)
	if resolved == _ctx.sets:
		return
	var old_sets := _ctx.sets
	_ctx.sets = resolved
	for c in _components:
		if c.uses_sets():
			c.setup(_ctx)
			c.reset()
	_release_sets(old_sets, resolved)
	_print_pack_report()  # 重播腳本換了組：第一次 setup() 印的是隨機抽的組，這一行才是實際用的


## 這一局現在用的組（{類別: n}，StageSets.resolve 的結果）；給呼叫端存檔用，回的是副本
func current_sets() -> Dictionary:
	return _ctx.sets.duplicate()


## 手機 logcat 用這一行（命中／退回 PNG）確認沒有漏包；SkinLoader.pack_report() 的說明見該檔
func _print_pack_report() -> void:
	if skin == null:
		return
	print(skin.pack_report())
	if not skin.motion_report().is_empty():
		print(skin.motion_report())


## 曲終結果交給元件（ctx.end_result）。由 PlaySession 設；reset() 不清（seek／重開時 PlaySession 會設回 &""）
func set_end_result(r: StringName) -> void:
	_ctx.end_result = r


## 清掉演出與快照；**下一次 advance() 只建快照不發事件**（否則 seek 後會把過去的判定全噴出來）。
## seek、變速、重開之後要呼叫。沒 setup 過也可以呼叫。
func reset() -> void:
	_events.reset()
	for c in _components:
		c.reset()


## 每幀由 PlaySession 呼叫（它已經先做過 judge.update(t)）
func advance(t: float) -> void:
	now = t
	_ctx.speed_mult = speed_mult
	_clock = FxClock.make(judge, now, speed)
	if judge != null:
		for ev in _events.poll(judge, now):
			_dispatch(ev)
	_refresh()


## 一下輸入（左側太鼓面板的打擊動畫等）。side：0 左 1 右；outer：true ＝邊（咔）；t：這一下的譜面秒。
## 只派 &"input" 事件、不重算清單：下一次 advance() 才畫得出來（桌面截圖工具按完會再 advance 一次）
func drum_hit(side: int, outer: bool, t: float) -> void:
	_dispatch(_events.input(side, outer, t))


## 軌道上這一瞬間要畫的東西（FxNotes.track()），順序即繪製順序（先畫的在下層）
func draw_list() -> Array[Dictionary]:
	_ctx.speed_mult = speed_mult
	return _notes.track(now)


## 把清單依順序切成連續同混色、同 fx 的段（實作在 DrawPainter）
static func blend_runs(items: Array[Dictionary]) -> Array[Dictionary]:
	return DrawPainter.blend_runs(items)


func _dispatch(ev: Dictionary) -> void:
	for c in _components:
		c.on_event(ev)
	fx_event.emit(ev)


## 算好各層的清單、配到段節點上、全部排隊重畫
func _refresh() -> void:
	var by_layer: Array = []
	for l in Layer.size():
		by_layer.append([] as Array[Dictionary])
	if skin != null and layout != null:
		for c in _components:
			var l := c.layer()
			if l < 0 or l >= Layer.size():
				# 忘了覆寫 layer()（基底回 -1）或回了不存在的層：報一次、整個元件不畫，不要默默畫到別層
				if not _reported.has(c):
					_reported[c] = true
					var who: String = c.get_script().resource_path
					push_error("EnsoView：%s 的 layer() 回 %d，不是 EnsoView.Layer 的值，略過不畫" % [who if not who.is_empty() else str(c), l])
				continue
			(by_layer[l] as Array[Dictionary]).append_array(c.draw_list(_clock))
	for l in Layer.size():
		_assign(l, blend_runs(by_layer[l]))


func _assign(l: int, runs: Array[Dictionary]) -> void:
	var nodes: Array = _runs[l]
	while nodes.size() < runs.size():
		var n := Node2D.new()
		n.draw.connect(_draw_run.bind(n))
		_layers[l].add_child(n)
		nodes.append(n)
	for i in nodes.size():
		var n: Node2D = nodes[i]
		if i < runs.size():
			var blend: String = runs[i]["blend"]
			_sync_painter()
			n.material = _painter.material_for(blend, runs[i]["fx"])
			if blend == "mul":
				_painter.check_mul(runs[i]["items"])
			_run_items[n] = runs[i]["items"]
		else:
			_run_items[n] = []  # 這一幀段數變少：多的節點也要重畫成空的，不然凍在上一幀
		n.queue_redraw()


func _sync_painter() -> void:
	_painter.skin = skin
	_painter.layout = layout


func _draw_run(n: Node2D) -> void:
	_paint(n, _run_items.get(n, []))


## 照清單畫到 ci 上（清單格式見 FxComponent；實作在 DrawPainter）。ci 故意不標 CanvasItem：測試要塞記錄呼叫的假物件
func _paint(ci, items: Array) -> void:
	_sync_painter()
	_painter.paint(ci, items, get_viewport_rect().size)


## 繪製清單項目的 "tex" → 貼圖：Texture2D 直接用（不問皮膚），否則當皮膚相對路徑
func _texture_of(it: Dictionary) -> Texture2D:
	_sync_painter()
	return _painter.texture_of(it)


## 文字項目的 "font" → 字型：Font 直接用（不問皮膚；例：FxSongTitle 的 FontVariation），否則當皮膚相對路徑
func _font_of(it: Dictionary) -> Font:
	_sync_painter()
	return _painter.font_of(it)


## 文字項目的局部變形：有 "scale_x" 就以 "pivot"（可省＝pos）為軸橫向縮放（長曲名），否則不變形
static func text_transform(it: Dictionary) -> Transform2D:
	return DrawPainter.text_transform(it)


## 換組（新的一局、或 apply_sets()）之後：上一局抽到、這一局沒抽到的組（背景上段／下段／下段 Clear、舞者、觀眾）的貼圖從 SkinLoader 放掉。
## 依 StageSets.DIRS 的目錄前綴放，不靠元件列清單（舞者、觀眾元件只呼叫 texture()）。footer 不放（每組 1 張 0.5MB，不值得）：
## footer.gd 自己依組在 setup 預熱（Footer/0 不再在 SkinLoader.REQUIRED），沒抽到的組的那一張留在快取裡。元件 setup 已經跑完，這一局要的都已經在快取裡。
const RELEASE_KINDS := ["upper", "lower", "lower_clear", "dancer", "mob"]


func _release_sets(old_sets: Dictionary, new_sets: Dictionary) -> void:
	if skin == null or old_sets.is_empty():
		return
	var dirs := PackedStringArray()
	for kind: String in RELEASE_KINDS:
		if old_sets.has(kind) and old_sets.get(kind) != new_sets.get(kind):
			dirs.append("%s/%d/" % [StageSets.DIRS[kind], int(old_sets[kind])])
	skin.release_dirs(dirs)
