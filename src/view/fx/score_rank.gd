class_name FxScoreRank
extends FxComponent
## 成績段位徽章：分數每跨過一級，咚醬左後方彈出一個段位徽章（粋白／粋銅／粋銀／雅金／雅桜／雅紫／極），約 2.7 秒後消失。
## 素材 Image/04.EnsoGame/ScoreRankSymbol.png 1400×200 ＝ 7 格 200×200，由左到右就是上面的順序。
## 時鐘：FxClock.real（年齡一律 clock.age_of；練習變速時動畫照實際秒、不變慢）。
## 段位的規則（門檻、極スコア的算法與常數）在 Rules（SCORE_RANK_PCTS、KIWAMI_HITS_PER_SEC、kiwami_score()、score_rank()）。
##
## 段位＝目前分數對「極スコア」M 的比例（Rules.kiwami_score()）：50／60／70／80／90／95／100%，整數比較 score×100 ≥ M×pct。
##
## 不為了對齊個別段位的觸發時機去調 Rules.KIWAMI_HITS_PER_SEC 或加延遲。
##
## 行為：
## - 觸發：分數事件（hit／roll_hit／balloon_hit）那一幀讀 judge 的現況分數，段位高於本局已觸發過的最高段位 → 從那一幀起播新段位（不另加延遲）。
##   一幀跨兩級以上只出最高的；前一級還在顯示時又升級 → 直接換成新的一級、動畫從頭播。
## - seek／A-B／變速／重開（reset()）：不播，「已觸發的最高段位」直接設成現況分數對應的段位（往回 seek 會降回去，之後再打過門檻會再播）。
## - 分岐換線（playlist.revision 變）：M 照新路線重算一次（下一個分數事件或 reset 時）；已觸發的最高段位不下降、也不補播
##   （新 M 下換線前的分數已經是更高段位的話，靜靜升上去）。
## - 圖層：CHARA，咚醬（含滿魂光暈）之上、判定數面板之下（COMPONENTS 在 chara.gd 之後、scoreboard.gd 之前）。不帶 "fx"（不換色）。
##   花瓣黑框壓在咚醬身上。
##
## 動畫（τ＝從「跨門檻那一下打擊」起算的幀數）：
## - 定住：縮放 1.0、格子左上 layout 的 score_rank (52,38)。
## - 彈入 τ −0.9 → 11.85：不透明度直線 0 → 1、由下方 19.2px 直線升到定位，縮放 1.0。
##   τ < 4（不透明度 < 0.38）的那幾幀照直線外插。
## - 彈跳 τ 12.43 → 23.13：以格子中心為軸，縮放 1＋0.165×sin（共用 L 10.7）。位置不動、不透明。
##   幅度 0.165（整段最小平方）；
##   曲線比正弦尖一點（升 5 幀、降 6 幀），以正弦近似。
## - 定住到 τ 144.1，之後每幀往上 2.38px、不透明度每幀 −1/17.2，τ 161.3 降到 0。
##   不透明度 < 0.25（τ 157 之後）的幾幀照直線外插。x、縮放全程不動。
## 逐幀表（第 f 幀＝τ f＋0.5；[y 位移, 縮放, 不透明度]）：
##   f 0 [17.1, 1, 0.11]、3 [12.6, 1, 0.35]、6 [8.1, 1, 0.58]、9 [3.5, 1, 0.82]、11 [0.5, 1, 0.97]、12 [0, 1.003, 1]、
##   14 [0, 1.094, 1]、17 [0, 1.164, 1]、20 [0, 1.115, 1]、22 [0, 1.030, 1]、23–143 [0, 1, 1]、
##   144 [−1.0, 1, 0.98]、148 [−10.5, 1, 0.74]、152 [−20.0, 1, 0.51]、156 [−29.5, 1, 0.28]、160 [−39.0, 1, 0.05]、161 起不畫。

const SYMBOL := SkinLoader.IMG + "ScoreRankSymbol.png"
## 素材的格數＝段位數（第 i 級〈1 起〉用第 i−1 格）
const CELLS := 7

## ---- 動畫（分段公式；τ＝從觸發那一下起的幀數，60fps）----
## 第 f 幀（anim_frame，觸發那一幀＝0）畫 τ＝f＋FRAME_PHASE 的樣子：原點是那一下打擊的時刻，
## 在打擊之後的第一幀才觸發（平均晚半幀）
const FRAME_PHASE := 0.5
## 彈入：τ IN_FROM → IN_FROM＋IN_LEN 不透明度 0 → 1，同時由下方 IN_DY px 直線升到定位（縮放 1.0）
const IN_FROM := -0.9
const IN_LEN := 12.75
const IN_DY := 19.2
## 彈跳：τ BUMP_FROM 起 BUMP_LEN 幀，以格子中心為軸 縮放 1＋BUMP_AMP×sin(π×進度)
const BUMP_FROM := 12.43
const BUMP_LEN := 10.7
const BUMP_AMP := 0.165
## 離場：τ OUT_FROM 起不透明度每幀 −1／OUT_LEN、每幀往上 OUT_VY px
const OUT_FROM := 144.1
const OUT_LEN := 17.2
const OUT_VY := -2.38
## 第幾幀起不畫：不透明度在 τ OUT_FROM＋OUT_LEN＝161.3 降到 0 → 第 160 幀（τ 160.5）是最後一幀
const END_FRAME := 161

## 本局已觸發過的最高段位（0＝還沒有）
var _best: int = 0
## 正在顯示的段位（0＝沒有）與觸發那一幀的譜面秒
var _shown: int = 0
var _t0: float = 0.0
## 這條路線的極スコア與算它時的 playlist.revision
var _m: int = 0
var _rev: int = -1
## 上一個分數事件時的分數（換線時用它補「靜靜升上去」）
var _last_score: int = 0


func layer() -> int:
	return EnsoView.Layer.CHARA


func setup(c: FxContext) -> void:
	super(c)
	_rev = -1
	_sync_m()
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	var type: StringName = ev["type"]
	if type != &"hit" and type != &"roll_hit" and type != &"balloon_hit":
		return
	if ctx == null or ctx.judge == null:
		return
	if _sync_m():
		_best = maxi(_best, Rules.score_rank(_last_score, _m))  # 換線：不下降、不補播
	var s := ctx.judge.summary().score
	_last_score = s
	var r := Rules.score_rank(s, _m)
	if r > _best:
		_best = r
		_shown = r
		_t0 = float(ev["t"])


func reset() -> void:
	_shown = 0
	if ctx == null or ctx.judge == null:
		_best = 0
		_last_score = 0
		return
	_sync_m()
	_last_score = ctx.judge.summary().score
	_best = Rules.score_rank(_last_score, _m)


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _shown == 0:
		return out
	var f := anim_frame(clock.age_of(_t0))
	if f >= END_FRAME:
		return out
	var t := tex(SYMBOL)
	if t == null:
		return out
	var p := pose(f)
	if p.w <= 0.0:
		return out
	var cell := Vector2(t.get_width() / float(CELLS), t.get_height())
	var size := cell * p.z
	var center := ctx.layout.point("score_rank") + cell / 2.0 + Vector2(p.x, p.y)
	out.append({"tex": SYMBOL, "dst": Rect2(center - size / 2.0, size),
			"src": Rect2(Vector2((_shown - 1) * cell.x, 0), cell), "mod": Color(1, 1, 1, p.w)})
	return out


## 第 f 幀的樣子：Vector4(格子中心的 x 位移, y 位移（px，往下為正）, 縮放, 不透明度)
static func pose(f: int) -> Vector4:
	var tau := f + FRAME_PHASE
	if f >= END_FRAME or tau < IN_FROM:
		return Vector4(0, 0, 1, 0)
	if tau < IN_FROM + IN_LEN:
		var a := (tau - IN_FROM) / IN_LEN
		return Vector4(0, IN_DY * (1.0 - a), 1, a)
	if tau >= BUMP_FROM and tau < BUMP_FROM + BUMP_LEN:
		return Vector4(0, 0, 1.0 + BUMP_AMP * sin(PI * (tau - BUMP_FROM) / BUMP_LEN), 1)
	if tau < OUT_FROM:
		return Vector4(0, 0, 1, 1)
	var o := tau - OUT_FROM
	return Vector4(0, OUT_VY * o, 1, maxf(0.0, 1.0 - o / OUT_LEN))


func textures() -> PackedStringArray:
	return PackedStringArray([SYMBOL])


## playlist.revision 變了（或還沒算過）就照現在的路線重算 M；有重算回 true
func _sync_m() -> bool:
	if ctx == null or ctx.judge == null:
		_m = 0
		return false
	var pl := ctx.judge.playlist
	if pl.revision == _rev:
		return false
	var first := _rev < 0
	_rev = pl.revision
	_m = Rules.kiwami_score(pl.notes, Rules.shinuchi_good(ctx.judge.course.master()))
	return not first
