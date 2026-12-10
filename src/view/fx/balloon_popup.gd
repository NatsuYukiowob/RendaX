class_name FxBalloonPopup
extends FxComponent
## 氣球的彈出物：第一下打中起，判定圈上方出現吹大中的氣球（Popup/Balloon_Anime 390×2880 ＝ 1 欄 × 8 列，格子 390×360）、
## 對話框（Balloon_Base 284×253）與剩餘打數（Balloon_Number 720×86 ＝ 10 欄，格子 72×86）；打破時換炸開那格淡出，
## 時間到沒打破時氣球倒著縮回最小、再換 Balloon_Miss（119×72，跟第 0 格一樣的小氣球）邊轉邊掉。咚醬另由 FxBalloonChara 畫。
## 狀態取 BalloonShow（Judge 的打數、打破時間＋譜面時間）：變速 reset 後照樣畫得出對話框；事件只拿來取「這一下的時刻」（數字彈跳）。
## 時鐘：FxClock.real（年齡一律 clock.age_of 或 ÷ clock.speed）。皮膚設定檔沒有對話框與氣球的時長欄位（角色 Config.json 的
## balloon*MotionBeat 是咚醬的動作）→ 照實際時間（60fps 幀）演。
##
## - 出現＝第一下（分數 +100 的那幀，同幀換數字、換氣球格）；第一下之前什麼都沒有。
## - 位置：對話框左上 (589,37)（layout.json 的 balloon_base）；氣球格左上 (642,204)（balloon_anime，
##   8 格都是同一個原點）；數字一位數左上 (693,106)、下緣 192 → 以 x 729 置中、上緣 106（balloon_number）。兩位數以上
##   照格寬 72 排。
## - 吹大：BalloonShow.inflate_of()（已打 × 6 ÷ 需要，捨去）。打數是奇數時氣球右移 4px、偶數回原位。
## - 數字每一下從頭彈一次：只往上拉高、下緣與寬不變，倍率 NUM_SY（第 0–5 幀 10／10／7／6／4／1 下；第 6–7 幀
##   借連打扇子的 1.04／1.02）。
## - 打破（打滿那一下起）：對話框與數字同幀消失；氣球換炸開那格（第 7 格，原點不變）照 BROKE_A 淡出，第 10 幀起不畫。
## - 失敗（氣球結束時間起）：對話框同幀消失；第 0–6 幀氣球從第 6 格倒著一幀一格縮回第 0 格（不管吹到哪格），
##   第 7–15 幀換 Balloon_Miss 照 MISS_FLY 邊轉邊掉，第 16 幀起不畫。
## - 一下都沒打的氣球：照「第一下才出」→ 什麼都不畫。
## - 圖層：對話框蓋在連打扇子上、氣球蓋在咚醬的嘴上 → EnsoView.COMPONENTS 排在 balloon_chara 與 roll_fan 之後（橫幅 → 咚醬 → 扇子 → 氣球彈出物）。
##   對話框與氣球彼此沒有重疊，先畫氣球。
## - Effects/Balloon_Rainbow.png 不畫也不載（可能是くすだま用的）。

## 數字每一下的縱向倍率（那一下的幀起；之後 1.0）
const NUM_SY: Array[float] = [1.02, 1.05, 1.08, 1.09, 1.08, 1.06, 1.04, 1.02]
## 打數是奇數時氣球右移多少
const JIGGLE_DX := 4.0
## 打破：炸開那格（第 7 格）每幀的不透明度；表跑完就不畫
const BROKE_A: Array[float] = [1.0, 0.95, 0.82, 0.69, 0.62, 0.47, 0.39, 0.26, 0.13, 0.04]
const BURST_CELL := 7
## 失敗：第 0–6 幀氣球格倒著播（6→0），之後 Balloon_Miss 邊轉邊掉
const MISS_SHRINK := 7
## Balloon_Miss 的中心（相對氣球格左上）與順時針角度（度），失敗第 7 幀起一幀一筆；表跑完就不畫
const MISS_FLY: Array[Vector3] = [
	Vector3(84.5, 185, 6), Vector3(114.5, 201, 18), Vector3(140.5, 221, 30), Vector3(151.5, 234, 36),
	Vector3(160.5, 256, 48), Vector3(158.5, 277, 60), Vector3(160.5, 259, 72), Vector3(186.5, 241, 81),
	Vector3(245.5, 234, 93),
]

const BASE := SkinLoader.IMG + "Popup/Balloon_Base.png"
const NUMBER := SkinLoader.IMG + "Popup/Balloon_Number.png"
const ANIME := SkinLoader.IMG + "Popup/Balloon_Anime.png"
const MISS := SkinLoader.IMG + "Popup/Balloon_Miss.png"

var _hit_t: float = 0.0  # 最近一個 balloon_hit 的譜面秒
var _hit_note: TjaChart.Note = null  # 那一下打的是哪顆（數字只為同一顆彈）
var _has_balloons := false  # setup 時記下這張譜有沒有打得破的氣球：沒有就不每幀掃音符（BalloonShow.pick 曲尾 2084 顆約 0.4ms）


func layer() -> int:
	return EnsoView.Layer.POPUP


## 有打得破的氣球才在 setup 載四張圖（Balloon_Anime 390×2880 約 4.5MB），不要等到演奏中才解碼
func setup(c: FxContext) -> void:
	super(c)
	_has_balloons = BalloonShow.has_breakable(c.judge)
	if _has_balloons:
		for p in textures():
			tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] == &"balloon_hit":
		_hit_t = float(ev["t"])
		_hit_note = ev.get("note")


func reset() -> void:
	_hit_t = 0.0
	_hit_note = null


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ctx == null or ctx.judge == null or not _has_balloons:
		return out
	var s := BalloonShow.pick(ctx.judge.playlist.notes, ctx.judge, clock.now,
			BROKE_A.size() / 60.0 * clock.speed, (MISS_SHRINK + MISS_FLY.size()) / 60.0 * clock.speed)
	var origin := ctx.layout.point("balloon_anime")
	match int(s["phase"]):
		BalloonShow.Phase.BREAKING:
			var dx := JIGGLE_DX if int(s["hits"]) % 2 == 1 else 0.0
			_cell(out, int(s["inflate"]), origin + Vector2(dx, 0), 1.0)
			var b := tex(BASE)
			if b != null:
				out.append({"tex": BASE, "dst": Rect2(ctx.layout.point("balloon_base"), b.get_size())})
			_number(out, int(s["remaining"]), _sy(clock, s["note"]))
		BalloonShow.Phase.BROKE:
			var f := anim_frame(float(s["age"]) / clock.speed)
			if f < BROKE_A.size():
				_cell(out, BURST_CELL, origin, BROKE_A[f])
		BalloonShow.Phase.MISS:
			var f := anim_frame(float(s["age"]) / clock.speed)
			if f < MISS_SHRINK:
				_cell(out, BalloonShow.INFLATE_FRAMES - 1 - f, origin, 1.0)
			elif f < MISS_SHRINK + MISS_FLY.size():
				var m := tex(MISS)
				if m != null:
					var p := MISS_FLY[f - MISS_SHRINK]
					var center := origin + Vector2(p.x, p.y)
					out.append({"tex": MISS, "dst": Rect2(center - m.get_size() * 0.5, m.get_size()),
							"rot": deg_to_rad(p.z), "pivot": center})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BASE, NUMBER, ANIME, MISS])


## Balloon_Anime 第 i 格貼在 at（格子左上）
func _cell(out: Array[Dictionary], i: int, at: Vector2, a: float) -> void:
	var t := tex(ANIME)
	if t == null:
		return
	var cell := Vector2(t.get_width(), t.get_height() / 8.0)
	var it := {"tex": ANIME, "dst": Rect2(at, cell), "src": Rect2(Vector2(0, i * cell.y), cell)}
	if a < 1.0:
		it["mod"] = Color(1, 1, 1, a)
	out.append(it)


## 剩餘打數：以 balloon_number 的 x 置中、上緣 y；彈跳時下緣不動、往上拉高
func _number(out: Array[Dictionary], n: int, sy: float) -> void:
	var t := tex(NUMBER)
	if t == null:
		return
	var cw := t.get_width() / 10.0
	var ch := float(t.get_height())
	var anchor := ctx.layout.point("balloon_number")
	var bottom := anchor.y + ch
	var s := str(n)
	var left := anchor.x - s.length() * cw / 2.0
	for i in s.length():
		var d := s.unicode_at(i) - 48
		out.append({"tex": NUMBER, "dst": Rect2(left + i * cw, bottom - ch * sy, cw, ch * sy),
				"src": Rect2(d * cw, 0, cw, ch)})


## 數字的縱向倍率：同一顆氣球最近一下之後第幾幀查 NUM_SY；沒有（reset 後接著打、別顆的）就是 1
func _sy(clock: FxClock, note: TjaChart.Note) -> float:
	if _hit_note == null or _hit_note != note:
		return 1.0
	var f := anim_frame(clock.age_of(_hit_t))
	return NUM_SY[f] if f < NUM_SY.size() else 1.0
