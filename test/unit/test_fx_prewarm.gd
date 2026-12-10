extends GutTest

# 貼圖只在 setup 預熱、演奏中不再要新的（演奏中不上傳貼圖）。
# 每個元件兩條：setup 之後、第一個事件之前，FakeSkin 已被要過它會用的路徑；
# 之後送事件、畫很多幀，被要過的路徑集合不再變大。路徑是測試自己的一份。

const IMG := SkinLoader.IMG
const FLY := IMG + "Notes/Flying/"
const FLUSH := IMG + "Effects/Note_Flush.png"
const SOUL := IMG + "Effects/Soul_Explosion.png"
const FIREWORKS := IMG + "Effects/FireWorks.png"
const RED := IMG + "Lane/Red.png"
const BLUE := IMG + "Lane/Blue.png"
const YELLOW := IMG + "Lane/Yellow.png"
const EXPLOSION := IMG + "Effects/Hit_Explosion.png"
const EXPLOSION_BIG := IMG + "Effects/Hit_Explosion_Big.png"
const DISC := IMG + "Effects/Hit_Effects.png"
const JUDGE := IMG + "Judge.png"
const SCORE := IMG + "MiniTaiko/Score.png"
const SE_SHEET := IMG + "SENotes.png"
const SE_LINE := IMG + "SENotes_Rolling.png"
const PANEL_PATHS := [
	IMG + "MiniTaiko/Background_1P.png", IMG + "MiniTaiko/Background_Score.png", IMG + "MiniTaiko/MiniTaiko.png",
	IMG + "MiniTaiko/Combo_Number.png", IMG + "MiniTaiko/Combo_MiniText.png", SCORE, IMG + "MiniTaiko/CourseSymbol.png",
	"Image/99.Common/NamePlate/NamePlate_Base.png", "Image/99.Common/NamePlate/Plates/00/Base.png"]
const STAR := IMG + "MiniTaiko/Star.png"
const SCORE_RANK := IMG + "ScoreRankSymbol.png"
const HEAD := "BPM:120\nCOURSE:Oni\nLEVEL:9\n#START\n"
const DT := 1.0 / 60.0


## 譜面 body（#START 之後）→ 掛 FakeSkin（每個要過的路徑都給一張 64×64）的 context
func _ctx(body: String, paths: Array) -> FxContext:
	var chart := TjaParser.parse(HEAD + body + "#END\n")
	assert_eq(chart.error, "", "fixture 譜面要可遊玩")
	var sizes := {}
	for p: String in paths:
		sizes[p] = Vector2i(64, 64)
	var c := FxContext.new()
	c.skin = FakeSkin.new(sizes)
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	return c


func _asked(c: FxContext) -> Array:
	var out: Array = (c.skin as FakeSkin).asked.keys()
	out.sort()
	return out


func _sorted(paths: Array) -> Array:
	var out := paths.duplicate()
	out.sort()
	return out


func _note(t: float, big := false) -> TjaChart.Note:
	var n := TjaChart.Note.new()
	n.time = t
	n.type = 3 if big else 1
	return n


## 送一串事件、每幀畫清單，回傳之後被要過的路徑
func _play(fx: FxComponent, events: Array, t0: float, frames: int) -> Array:
	var c := fx.ctx
	var before := _asked(c)
	for ev: Dictionary in events:
		fx.on_event(ev)
	for f in frames:
		fx.draw_list(FxClock.make(c.judge, t0 + f * DT, 1.0))
	assert_eq(_asked(c), before, "setup 之後演奏中不再要新的貼圖")
	return before


func _hit(t: float, big := false) -> Dictionary:
	return {"type": &"hit", "t": t, "res": Judge.Res.GOOD, "big": big, "kind": Judge.DON, "note": _note(t, big)}


func _tap(t: float) -> Dictionary:
	return {"type": &"input", "side": 0, "outer": false, "t": t}


func test_flying_notes() -> void:
	var small := [FLY + "0.png", FLY + "1.png", FLY + "2.png", FLY + "3.png", FLUSH, SOUL]
	var c := _ctx("1,\n", small + [FIREWORKS])
	var fx := FxFlyingNotes.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted(small), "沒有大音符的譜：不載 FireWorks（約 3MB）")
	c = _ctx("3,\n", small + [FIREWORKS])
	fx = FxFlyingNotes.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted(small + [FIREWORKS]), "有大音符的譜：setup 就載 FireWorks")
	_play(fx, [_hit(0.0, true), _hit(0.2), {"type": &"roll_hit", "t": 0.3, "kind": Judge.DON}], 0.0, 120)


func test_lane_flash() -> void:
	var c := _ctx("1,\n", [RED, BLUE, YELLOW])
	var fx := FxLaneFlash.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([RED, BLUE, YELLOW]))
	var ev := {"type": &"input", "side": 0, "outer": true, "t": 0.0}
	_play(fx, [ev, _hit(0.0)], 0.0, 30)


func test_explosion() -> void:
	var c := _ctx("1,\n", [EXPLOSION, EXPLOSION_BIG])
	var fx := FxExplosion.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([EXPLOSION, EXPLOSION_BIG]), "兩張都小，每張譜都用 → 直接預熱")
	_play(fx, [_hit(0.0, true), _hit(0.1)], 0.0, 60)


func test_hit_disc() -> void:
	var c := _ctx("1,\n", [DISC])
	var fx := FxHitDisc.new()
	fx.setup(c)
	assert_eq(_asked(c), [DISC])
	_play(fx, [_hit(0.0)], 0.0, 30)


func test_judge_text() -> void:
	var c := _ctx("1,\n", [JUDGE])
	var fx := FxJudgeText.new()
	fx.setup(c)
	assert_eq(_asked(c), [JUDGE])
	_play(fx, [_hit(0.0)], 0.0, 30)


func test_score_add() -> void:
	var c := _ctx("1,\n", [SCORE])
	var fx := FxScoreAdd.new()
	fx.setup(c)
	assert_eq(_asked(c), [SCORE])
	_play(fx, [_hit(0.0)], 0.0, 60)


func test_se_notes() -> void:
	var c := _ctx("1,\n", [SE_SHEET, SE_LINE])
	var fx := FxSeNotes.new()
	fx.setup(c)
	assert_eq(_asked(c), [SE_SHEET], "沒有黃條的譜：不載連打線")
	c = _ctx("5,\n0,\n8,\n", [SE_SHEET, SE_LINE])
	fx = FxSeNotes.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([SE_SHEET, SE_LINE]), "有黃條：setup 就載連打線")
	_play(fx, [], -1.0, 240)


## 連段固定 60 的 Judge：面板才會畫連段閃光（Star）
class ComboJudge extends Judge:
	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		var s := Judge.Summary.new()
		s.combo = 60
		return s


func test_taiko_panel() -> void:
	var short := _ctx("1111,\n".repeat(12), PANEL_PATHS + [STAR])  # 48 顆：連段到不了 50
	var fx := FxTaikoPanel.new()
	fx.setup(short)
	assert_eq(_asked(short), _sorted(PANEL_PATHS), "到不了 50 連段：不載 Star")
	var long := _ctx("1111,\n".repeat(12) + "11,\n", PANEL_PATHS + [STAR])  # 50 顆
	fx = FxTaikoPanel.new()
	fx.setup(long)
	assert_eq(_asked(long), _sorted(PANEL_PATHS + [STAR]), "到得了 50 連段：setup 就載 Star")
	long.judge = ComboJudge.new(long.judge.course)
	_play(fx, [_hit(0.0), _tap(0.0), {"type": &"combo", "t": 0.0, "n": 50}], 0.0, 120)


func test_balloon_popup() -> void:
	var paths := [IMG + "Popup/Balloon_Base.png", IMG + "Popup/Balloon_Number.png",
			IMG + "Popup/Balloon_Anime.png", IMG + "Popup/Balloon_Miss.png"]
	var head := "BPM:60\nCOURSE:Oni\nLEVEL:9\nBALLOON:4\n#START\n"
	var none := _ctx("1111,\n", paths)
	FxBalloonPopup.new().setup(none)
	assert_eq(_asked(none), [], "沒有氣球：一張都不載")
	var zero := _ctx("0708,\n", paths)  # 有氣球但沒給打數 → 當成需要 1 下（Rules.balloon_need），打得破
	FxBalloonPopup.new().setup(zero)
	assert_eq(_asked(zero), _sorted(paths), "打數 0 的氣球也打得破：setup 就載四張")
	var chart := TjaParser.parse(head + "0708,\n#END\n")
	var c := _ctx("1,\n", paths)
	c.judge = Judge.new(chart.courses["oni"])
	var fx := FxBalloonPopup.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted(paths), "有氣球：setup 就載四張")
	var n: TjaChart.Note = c.judge.playlist.notes[0]
	var events := []
	for t in [1.1, 1.2, 1.3]:
		c.judge.hit(t, Judge.DON)
		events.append({"type": &"balloon_hit", "t": t, "count": events.size() + 1, "need": 4, "note": n})
	# 1.1 秒起畫 150 幀（到 3.6 秒）：吹大、對話框、數字、失敗的倒著播與小氣球都畫過
	_play(fx, events, 1.1, 150)


const SOUL_FIRE := IMG + "Lane/GoGoSoul.png"
const SPLASH := IMG + "Effects/GoGoSplash.png"
const GOGO_BODY := "1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n"


func test_gogo_fire() -> void:
	var c := _ctx("1111,\n1111,\n", [SOUL_FIRE])
	var fx := FxGogoFire.new()
	fx.setup(c)
	assert_eq(_asked(c), [], "沒有 Go-Go 的譜：一張都不要（GoGoSoul 9.2MB）")
	_play(fx, [], 0.0, 240)
	c = _ctx(GOGO_BODY, [SOUL_FIRE])
	fx = FxGogoFire.new()
	fx.setup(c)
	assert_eq(_asked(c), [SOUL_FIRE], "有 Go-Go：setup 就載")
	_play(fx, [{"type": &"gogo", "t": 2.0, "on": true}], 1.5, 240)


func test_gogo_fire_branch_only_gogo() -> void:
	# 只有達人路線有 Go-Go：也要預熱（看所有路線，不是只看開局的普通路線）
	var body := "#BRANCHSTART p,0,1\n#N\n1111,\n#E\n1111,\n#M\n#GOGOSTART\n1111,\n#GOGOEND\n#BRANCHEND\n1111,\n"
	var c := _ctx(body, [SOUL_FIRE])
	assert_true(c.judge.course.has_branch(), "fixture 要是分岐譜")
	var fx := FxGogoFire.new()
	fx.setup(c)
	assert_eq(_asked(c), [SOUL_FIRE])


const LANE_BG := IMG + "Lane/Background_1P.png"
const LANE_GOGO := IMG + "Lane/GoGo.png"
const LANE_FRAME := IMG + "Notes/JudgementFrame.png"


func test_lane() -> void:
	# 軌道底與判定框每張譜都用；Go-Go 底（有開場延遲與淡出）只有 Go-Go 的譜才載
	var c := _ctx("1111,\n1111,\n", [LANE_BG, LANE_GOGO, LANE_FRAME])
	var fx := FxLane.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([LANE_BG, LANE_FRAME]), "沒有 Go-Go 的譜：不要 GoGo.png")
	_play(fx, [], 0.0, 240)
	c = _ctx(GOGO_BODY, [LANE_BG, LANE_GOGO, LANE_FRAME])
	fx = FxLane.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([LANE_BG, LANE_GOGO, LANE_FRAME]), "有 Go-Go：setup 就載")
	_play(fx, [], 1.5, 240)  # 1.5–5.5 秒：開始（2.0）的延遲、結束（4.0）的淡出都畫過

func test_gogo_splash() -> void:
	var c := _ctx("1111,\n1111,\n", [SPLASH])
	var fx := FxGogoSplash.new()
	fx.setup(c)
	assert_eq(_asked(c), [], "沒有 Go-Go 的譜：一張都不要（GoGoSplash 18.3MB）")
	_play(fx, [], 0.0, 120)
	c = _ctx(GOGO_BODY, [SPLASH])
	fx = FxGogoSplash.new()
	fx.setup(c)
	assert_eq(_asked(c), [SPLASH], "有 Go-Go：setup 就載")
	_play(fx, [{"type": &"gogo", "t": 2.0, "on": true}], 2.0, 90)


## 背景：這一局的組（上段 Normal＋Clear、下段 Normal＋Clear）在 setup 全部預熱——Clear 是曲中切換，不是延後載。
## 皮膚是 user:// 下的假樹（Aup2Tree）。summary() 回固定值，才能在中途切成達標。
class ClearJudge extends Judge:
	var fixed := Judge.Summary.new()

	func _init(c: TjaChart.Course) -> void:
		super(c)

	func summary() -> Judge.Summary:
		return fixed


const BGD := IMG + "Background/"


func _bg_tree() -> Aup2Tree:
	var t := Aup2Tree.new()
	t.scene(BGD + "Upper/1/Normal_1P/0", 1920, 276, [Aup2Tree.obj("a.png", 100, 50, [0, 99], "0.00,-99.00,直線移動,0")])
	t.scene(BGD + "Upper/1/Normal_1P/1", 1920, 276, [Aup2Tree.obj("b.png", 40, 20, [0, 6])])
	t.scene(BGD + "Upper/1/Normal_2P/0", 1920, 276, [Aup2Tree.obj("p2.png", 40, 20, [0, 6])])
	t.scene(BGD + "Upper/1/Clear_1P/0", 1920, 276, [Aup2Tree.obj("c.png", 60, 30, [0, 99])])
	t.scene(BGD + "Upper/1/Clear_2P/0", 1920, 276, [Aup2Tree.obj("p2c.png", 60, 30, [0, 99])])
	t.scene(BGD + "Upper/2/Normal_1P/0", 1920, 276, [Aup2Tree.obj("other.png", 60, 30, [0, 9])])
	t.scene(BGD + "Lower/Normal/0/0", 1920, 540, [Aup2Tree.obj("n.png", 1920, 540, [0, 59])])
	# 皮膚原檔引用了不存在的圖（Lower/Clear/0/0 的 coins.png）：不預熱、不報錯
	t.scene(BGD + "Lower/Clear/0/0", 1920, 540, [Aup2Tree.obj("i.png", 20, 10, [0, 9]),
			Aup2Tree.obj("k.png", 20, 10, [10, 39]), Aup2Tree.obj("coins.png", 20, 10, [9, 9])])
	DirAccess.remove_absolute(t.root.path_join(BGD + "Lower/Clear/0/0/coins.png"))
	t.sizes.erase(BGD + "Lower/Clear/0/0/coins.png")
	t.config(BGD + "Lower/Clear/0", {"bgInEndFrame": 10})
	return t


func _bg_ctx(t: Aup2Tree) -> FxContext:
	var chart := TjaParser.parse(HEAD + "1111,\n#END\n")
	var c := FxContext.new()
	c.skin = t.skin()
	c.layout = Layout.load_default()
	c.judge = ClearJudge.new(chart.courses["oni"])
	c.sets = {"upper": 1, "lower": 0, "lower_clear": 0}
	return c


func test_background_prewarms_normal_and_clear() -> void:
	var t := _bg_tree()
	var c := _bg_ctx(t)
	var fx := FxBackground.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([BGD + "Upper/1/Normal_1P/0/a.png", BGD + "Upper/1/Normal_1P/1/b.png",
			BGD + "Upper/1/Clear_1P/0/c.png", BGD + "Lower/Normal/0/0/n.png",
			BGD + "Lower/Clear/0/0/i.png", BGD + "Lower/Clear/0/0/k.png"]),
			"選中那組的 Normal 與 Clear 全部；_2P、別組、不存在的 coins.png 不要")
	t.remove()


## 照 EnsoView._paint 的做法向皮膚要清單裡的每張貼圖（背景的清單只放路徑，貼圖是畫的時候才向皮膚要）
func _paint_bg(fx: FxComponent, now: float) -> void:
	for it in fx.draw_list(FxClock.make(null, now, 1.0)):
		if it.has("tex") and it["tex"] is String:
			fx.ctx.skin.texture(it["tex"])


func test_background_draws_clear_without_loading() -> void:
	var t := _bg_tree()
	var c := _bg_ctx(t)
	var fx := FxBackground.new()
	fx.setup(c)
	var before := _asked(c)
	for f in 60:
		_paint_bg(fx, f * DT)
	(c.judge as ClearJudge).fixed.cleared = true
	fx.on_event({"type": &"gauge", "t": 1.0, "clear": true, "full": false})
	for f in 120:  # 淡入、In、循環都走過
		_paint_bg(fx, 1.0 + f * DT)
	fx.reset()  # seek 進達標後
	for f in 60:
		_paint_bg(fx, 5.0 + f * DT)
	assert_eq(_asked(c), before, "達標換 Clear、seek 進來都不再要新的貼圖")
	t.remove()


const SB_BASE := IMG + "Scoreboard/Base.png"
const SB_NUMBER := IMG + "Scoreboard/Number.png"


var _sb_path := OS.get_user_data_dir().path_join("test_prewarm_sb_%d.json" % Time.get_ticks_usec())


## 還原放這裡：test_scoreboard 中途出錯也會還原
func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_sb_path):
		DirAccess.remove_absolute(_sb_path)


func test_scoreboard() -> void:
	# 判定數面板：每張譜都用、兩張都小 → 開關打開就在 setup 載；關掉一張都不載。
	# 設定檔改指不存在的暫存路徑（預設顯示），不吃到真的 user://settings.json
	Settings.path = _sb_path
	var c := _ctx("1,\n", [SB_BASE, SB_NUMBER])
	var fx := FxScoreboard.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted([SB_BASE, SB_NUMBER]))
	_play(fx, [_hit(0.0), {"type": &"bad", "t": 0.2, "passed": true, "note": _note(0.1)}], 0.0, 60)
	Settings.load_default().set_value("scoreboard", false)
	c = _ctx("1,\n", [SB_BASE, SB_NUMBER])
	fx = FxScoreboard.new()
	fx.setup(c)
	assert_eq(_asked(c), [], "關掉：一張都不載")
	_play(fx, [_hit(0.0)], 0.0, 30)


func test_footer_prewarms_its_own_set() -> void:
	# Footer/0 不在 SkinLoader.REQUIRED：選到哪組、setup 就要哪組那一張，演奏中不再要
	var paths := [IMG + "Footer/0/0.png", IMG + "Footer/1/0.png", IMG + "Footer/2/0.png"]
	for set_no in [0, 2]:
		var c := _ctx("1,\n", paths)
		c.sets = {"footer": set_no}
		var fx := FxFooter.new()
		fx.setup(c)
		assert_eq(_asked(c), [IMG + "Footer/%d/0.png" % set_no], "第 %d 組：setup 就載、別組不載" % set_no)
		_play(fx, [], 0.0, 30)


const GAUGE_PATHS := [IMG + "Gauge/Gauge_Base.png", IMG + "Gauge/Gauge_Light.png", IMG + "Gauge/Soul_Text.png",
	IMG + "Gauge/Gauge_Clear_Text.png"]
const GAUGE_BIG := [IMG + "Gauge/Rainbow.png", IMG + "Gauge/Soul_Anime.png", IMG + "Gauge/Gauge_Light_Glow.png"]


func test_gauge_with_glow() -> void:
	# 魂槽（連底、格子、字也在 setup 載）：有音符的譜連彩虹、魂火、新亮一格的光暈一起載；
	# 之後打中亮新格、畫光暈，不再要新的
	var c := _ctx("1111,\n", GAUGE_PATHS + GAUGE_BIG)
	var fx := FxGauge.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted(GAUGE_PATHS + GAUGE_BIG))
	# 只打第一顆：亮了新格、還沒滿（滿了彩虹不透明，格子與光暈那段不畫，就測不到光暈）
	var n0: TjaChart.Note = c.judge.playlist.notes[0]
	c.judge.hit(n0.time, Judge.DON)
	var gauge := c.judge.summary().gauge
	assert_true(gauge >= 2.0 and gauge < 100.0, "fixture：第一下亮了新格、沒滿（%s）" % gauge)
	_play(fx, [{"type": &"hit", "t": n0.time}], n0.time, 60)
	var drew := fx.draw_list(FxClock.make(c.judge, n0.time + 2 * DT, 1.0))
	assert_true(drew.any(func(it: Dictionary) -> bool: return it.get("tex", "") == GAUGE_BIG[2]), "有畫到光暈")
	var empty := _ctx("5008,\n", GAUGE_PATHS + GAUGE_BIG)
	fx = FxGauge.new()
	fx.setup(empty)
	assert_eq(_asked(empty), _sorted(GAUGE_PATHS), "只有黃條（魂槽不會動）：大圖與光暈都不載")
	_play(fx, [], 0.0, 30)


# ---- 曲名：字形也是貼圖。第一次畫一串新字會點陣化字形並上傳字形貼圖 → setup 時先畫一次 ----
# 填色與描邊是兩份快取（(字級, 0) 與 (字級, 描邊)），只量字串寬（shaping）只會點陣化填色那份。
# 桌面 GL 實測：沒預熱的第一次畫 ≈4.9ms、只 shaping ≈3.5ms、畫到暫時的 canvas item ≈20µs

const TITLE_FONT := "Font/Default.otf"


## 曲名元件 setup 好；字型是 Godot 內建字型的新複本（字形快取是空的）
func _title(title: String) -> FxSongTitle:
	var skin := FakeSkin.new({})
	var f := FontFile.new()
	f.data = (ThemeDB.fallback_font as FontFile).data
	skin.fonts[TITLE_FONT] = f
	var c := FxContext.new()
	c.skin = skin
	c.layout = Layout.load_default()
	c.song_title = title
	var fx := FxSongTitle.new()
	fx.setup(c)
	return fx


## 字型快取的 [(字級, 描邊), 字形數] 清單
func _glyphs(f: FontFile) -> Dictionary:
	var out := {}
	for sz: Vector2i in f.get_size_cache_list(0):
		out[sz] = f.get_glyph_list(0, sz).size()
	return out


## 照 EnsoView._paint 對文字項目的畫法（先描邊再填色）畫到暫時的 canvas item：皮膚的字型路徑或 Font 物件都照它的規則解
func _paint_text(skin: SkinLoader, items: Array) -> void:
	var ci := RenderingServer.canvas_item_create()
	for it: Dictionary in items:
		if not it.has("text"):
			continue
		var font: Font = it["font"] if it["font"] is Font else skin.font(it["font"])
		if font == null:
			continue
		if int(it.get("outline", 0)) > 0:
			font.draw_string_outline(ci, it["pos"], it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, it["size"], it["outline"])
		font.draw_string(ci, it["pos"], it["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, it["size"])
	RenderingServer.free_rid(ci)


func test_song_title_prewarms_fill_and_outline_glyphs() -> void:
	var fx := _title("Test Song")
	var skin := fx.ctx.skin as FakeSkin
	assert_eq(_asked(fx.ctx), [TITLE_FONT], "setup 時就要了字型")
	var g := _glyphs(skin.fonts[TITLE_FONT])
	# 期望自己的一份：字級 53、描邊 24；"Test Song" 不重複的字 9 個：T、e、s、t、空白、S、o、n、g（空白也算一個字形；大小寫是不同字形）
	assert_eq(int(g.get(Vector2i(53, 0), 0)), 9, "填色的字形已點陣化：%s" % g)
	assert_eq(int(g.get(Vector2i(53, 24), 0)), 9, "描邊的字形也已點陣化（shaping 不會做這份）：%s" % g)
	var empty := _title("")
	assert_eq(_asked(empty.ctx), [], "沒有曲名：連字型都不要")


func test_song_title_draws_without_new_glyphs() -> void:
	# 演奏中照 _paint 畫 60 幀：不再要新的字型、字形快取不再變大
	var fx := _title("Test Song")
	var skin := fx.ctx.skin as FakeSkin
	var before_asked := _asked(fx.ctx)
	var before := _glyphs(skin.fonts[TITLE_FONT])
	for f in 60:
		_paint_text(skin, fx.draw_list(FxClock.make(null, f * DT, 1.0)))
	assert_eq(_asked(fx.ctx), before_asked, "演奏中不再要新的字型")
	assert_eq(_glyphs(skin.fonts[TITLE_FONT]), before, "演奏中不再點陣化新的字形")


## 舞者／觀眾：第 4／5 隻、退場、滿魂的觀眾都是曲中切換 → 這一局的組在 setup 全部預熱。
const DAN := IMG + "Dancer/"
const MOB := IMG + "Mob/"


func _crowd_tree() -> Aup2Tree:
	var t := Aup2Tree.new()
	var dir := t.root.path_join(DAN + "1")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("MainConfig.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"dancerShowCount": 5, "dancerTypeLock": [0, 0, 0, 0, 0], "dancerGaugePercent": [0, 0, 0, 50, 100]}))
	f.close()
	t.config(DAN + "1/0", {"inMotionMeasureCount": 0.5, "loopMotionMeasureCount": 1, "outMotionMeasureCount": 0.5,
		"dancerInX": [0, 0, 0, 0, 0], "dancerInY": [0, 0, 0, 0, 0], "dancerLoopX": [0, 0, 0, 0, 0], "dancerLoopY": [0, 0, 0, 0, 0],
		"dancerOutX": [0, 0, 0, 0, 0], "dancerOutY": [0, 0, 0, 0, 0],
		"dancerInMotionIndex": [0], "dancerOutMotionIndex": [0], "dancerLoopMotionIndex": [0, 1, 2]})
	t.scene(DAN + "1/0/In", 40, 40, [Aup2Tree.obj("0.png", 10, 10, [0, 3]), Aup2Tree.obj("1.png", 10, 10, [4, 7])])
	for i in 3:
		t.png(DAN + "1/0/Loop/%d.png" % i, 10, 10)
	t.png(DAN + "2/0/Loop/0.png", 10, 10)  # 別組：不要
	t.scene(MOB + "1", 1920, 1080, [Aup2Tree.obj("i.png", 20, 10, [0, 3]), Aup2Tree.obj("l.png", 20, 10, [4, 7]),
			Aup2Tree.obj("e.png", 20, 10, [8, 9])])
	t.config(MOB + "1", {"mobInEndFrame": 4, "mobLoopEndFrame": 8})
	return t


func _crowd_ctx(t: Aup2Tree) -> FxContext:
	var chart := TjaParser.parse(HEAD + "1111,\n1111,\n#END\n")
	var c := FxContext.new()
	c.skin = t.skin()
	c.layout = Layout.load_default()
	c.judge = ClearJudge.new(chart.courses["oni"])
	c.sets = {"dancer": 1, "mob": 1}
	return c


## 照 EnsoView._paint 要清單裡的每張貼圖；時鐘帶 Judge（舞者照拍子，沒有 Judge 的時鐘拍數不動）
func _paint_crowd(fx: FxComponent, now: float) -> void:
	for it in fx.draw_list(FxClock.make(fx.ctx.judge, now, 1.0)):
		if it.has("tex") and it["tex"] is String:
			fx.ctx.skin.texture(it["tex"])


## 魂槽 0 → 45（第 4 隻進場）→ 85（第 5 隻）→ 100（觀眾）→ 30（退場、觀眾 End）→ seek 進 90，每幀照 EnsoView._paint 要貼圖
func _crowd_play(fx: FxComponent) -> void:
	var j := fx.ctx.judge as ClearJudge
	var t := 0.0
	for g: float in [0.0, 45.0, 85.0, 100.0, 30.0]:
		j.fixed.gauge = g
		fx.on_event({"type": &"gauge", "t": t, "clear": g >= 80.0, "full": g >= 100.0})
		for f in 90:
			_paint_crowd(fx, t + f * DT)
		t += 1.5
	fx.reset()
	j.fixed.gauge = 90.0
	for f in 60:
		_paint_crowd(fx, t + f * DT)


func test_dancers_prewarm_the_whole_set() -> void:
	var t := _crowd_tree()
	var c := _crowd_ctx(t)
	FxDancers.new().setup(c)
	assert_eq(_asked(c), _sorted([DAN + "1/0/In/0.png", DAN + "1/0/In/1.png", DAN + "1/0/Loop/0.png", DAN + "1/0/Loop/1.png"]),
			"進場 aup2 的圖＋循環輪得到的圖；第 4／5 隻與退場用同一批、別組不要")
	t.remove()


func test_dancers_draw_without_loading() -> void:
	var t := _crowd_tree()
	var c := _crowd_ctx(t)
	var fx := FxDancers.new()
	fx.setup(c)
	var before := _asked(c)
	_crowd_play(fx)
	assert_gt(before.size(), 0)
	assert_eq(_asked(c), before, "進場、退場、seek 都不再要新的貼圖")
	t.remove()


func test_mob_prewarms_in_loop_and_end() -> void:
	var t := _crowd_tree()
	var c := _crowd_ctx(t)
	FxMob.new().setup(c)
	assert_eq(_asked(c), _sorted([MOB + "1/e.png", MOB + "1/i.png", MOB + "1/l.png"]))
	t.remove()


func test_mob_draws_without_loading() -> void:
	var t := _crowd_tree()
	var c := _crowd_ctx(t)
	var fx := FxMob.new()
	fx.setup(c)
	var before := _asked(c)
	_crowd_play(fx)
	assert_eq(_asked(c), before, "滿魂 In、循環、End、seek 都不再要新的貼圖")
	t.remove()


## 咚醬用：FakeSkin＋角色 Config.json（假皮膚的 config() 讀不到檔）
class CharaSkin extends FakeSkin:
	## 向動作快取要過幾次（CharaMotion.load() 每次都先問它）：演奏中不能再變
	var motion_asks := 0

	func _init(sizes: Dictionary) -> void:
		super(sizes)

	func cached_motion(rel_dir: String, every: int) -> CharaMotion:
		motion_asks += 1
		return super(rel_dir, every)

	func config(rel_dir: String) -> Dictionary:
		return {"ensoGameX": [-83], "ensoGameY": [-111], "ensoGameNormalScale": 0.81} if rel_dir == CHARA_DIR else {}


const CHARA_DIR := "Image/99.Common/Chara/01.DonChan"
const CHARA_MOTIONS := ["normal", "10combo", "10combomax", "clearin", "clear", "soulin", "combocut", "miss_loop", "gogo", "gogostart"]
const MAX_EFFECT := IMG + "Chara/Max_Effect.png"


func _chara_ctx() -> FxContext:
	var chart := TjaParser.parse(HEAD + "1111,\n#GOGOSTART\n1111,\n#GOGOEND\n1111,\n#END\n")
	var c := FxContext.new()
	c.skin = CharaSkin.new({MAX_EFFECT: Vector2i(64, 64)})
	for m: String in CHARA_MOTIONS:
		var tex: Array[Texture2D] = [ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))]
		c.skin.cache_motion(CHARA_DIR.path_join(m), 3, CharaMotion.make(tex, [Vector2.ZERO] as Array[Vector2], 3, 3))
	c.layout = Layout.load_default()
	c.judge = Judge.new(chart.courses["oni"])
	return c


func _chara_motions(c: FxContext) -> Array:
	var out: Array = []
	for m: String in CHARA_MOTIONS:
		out.append(c.skin.cached_motion(CHARA_DIR.path_join(m), 3))
	return out


func test_chara_prewarms_glow() -> void:
	# 光暈只在滿魂才畫，但滿魂是曲中切換 → setup 就載；動作（CharaMotion）在 setup 取，不經 texture()
	var c := _chara_ctx()
	var fx := FxChara.new()
	fx.setup(c)
	assert_eq(_asked(c), [MAX_EFFECT])
	assert_eq(fx._motions.size(), CHARA_MOTIONS.size(), "有 Go-Go 的譜：10 個動作都在 setup 取")


func test_chara_draws_without_loading() -> void:
	var c := _chara_ctx()
	var fx := FxChara.new()
	fx.setup(c)
	var asks: int = (c.skin as CharaSkin).motion_asks
	var motions := _chara_motions(c)
	asks += CHARA_MOTIONS.size()  # _chara_motions() 自己問的
	for n in c.judge.playlist.notes:
		c.judge.hit(n.time, Judge.DON)  # 全良 → 達標、滿魂（光暈要畫）
	var evs := [{"type": &"combo", "t": 0.5, "n": 10}, {"type": &"gogo", "t": 2.0, "on": true},
			{"type": &"gauge", "t": 3.0, "clear": true, "full": true}, {"type": &"combo_cut", "t": 4.0, "n": 3},
			{"type": &"gogo", "t": 4.0, "on": false}]
	_play(fx, evs, 0.0, 400)
	fx.reset()
	_play(fx, [], 3.0, 60)
	assert_eq((c.skin as CharaSkin).motion_asks, asks, "演奏中不再呼叫 CharaMotion.load()")
	assert_eq(_chara_motions(c), motions, "動作快取沒換")


func test_score_rank() -> void:
	# 成績段位徽章：每張譜都可能出、1400×200 一張 → setup 就載；演奏中（觸發、換級、reset 後再觸發）不再要新的
	var c := _ctx("1111,\n", [SCORE_RANK])
	var fx := FxScoreRank.new()
	fx.setup(c)
	assert_eq(_asked(c), [SCORE_RANK])
	fx.reset()
	var before := _asked(c)
	for i in 4:
		c.judge.hit(i * 0.5, Judge.DON)  # 4 顆全良：第 2 下 50%、第 3 下 75%、第 4 下 100%（每下都換級）
		fx.on_event(_hit(i * 0.5))
		for f in 30:
			fx.draw_list(FxClock.make(c.judge, i * 0.5 + f * DT, 1.0))
	assert_gt(fx.draw_list(FxClock.make(c.judge, 1.5 + 10 * DT, 1.0)).size(), 0, "前提：徽章有畫")
	fx.reset()
	_play(fx, [_hit(2.0)], 2.0, 200)
	assert_eq(_asked(c), before, "setup 之後演奏中不再要新的貼圖")


## 曲終演出：開曲時不知道結果 → End/ 九張都在 setup 預熱
const END_PATHS := [IMG + "End/Chara.png", IMG + "End/Clear_Text.png", IMG + "End/Confetti.png",
		IMG + "End/DondaFullCombo_Background.png", IMG + "End/DondaFullCombo_Text.png", IMG + "End/Fan.png",
		IMG + "End/FullCombo_Text.png", IMG + "End/Star.png", IMG + "End/Text.png"]


func test_end_show_prewarms_all_nine() -> void:
	var c := _ctx("1111,\n", END_PATHS)
	var fx := FxEndShow.new()
	fx.setup(c)
	assert_eq(_asked(c), _sorted(END_PATHS), "setup 後九張都要過（還沒有結果）")


func test_end_show_draws_without_loading() -> void:
	# 四種結果、演出整段（起點 3.5 秒＝最後一顆 2.0＋1.5，到全黑之後）每幀都畫，不再要新的貼圖
	var c := _ctx("1111,\n", END_PATHS)
	var fx := FxEndShow.new()
	fx.setup(c)
	var before := _asked(c)
	var drawn := 0
	for r: StringName in [&"clear", &"fail", &"fc", &"dfc"]:
		c.end_result = r
		for f in range(0, 600, 3):
			drawn += fx.draw_list(FxClock.make(c.judge, 3.5 + f * DT, 1.0)).size()
	assert_gt(drawn, 0, "前提：有畫")
	assert_eq(_asked(c), before, "setup 之後演奏中不再要新的貼圖")
