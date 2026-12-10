class_name FxScoreboard
extends FxComponent
## 判定數面板：演奏畫面左上的 良／可／不可／連打数 小窗（選配顯示）。
## 時鐘：不用（沒有動畫）。數字一律讀 ctx.judge.summary() 的現況，不靠事件累積 → seek／A-B 後第一幀就是現況。
##
## 數值（60fps）：
## - 底 Scoreboard/Base.png（244×320 ＝ 1P／2P 兩列 160 高）的第 0 列，原尺寸貼在 layout 的 scoreboard（左上）。
##   縮放 1.0；不另調不透明度：素材 alpha 165（底）／202（標籤）本身就是半透明。
## - 數字 Number.png（10 格 20×23）原尺寸，整串**置中**在 layout 的 scoreboard_number（中心 x、第一列格上緣 y），
##   位距 ADVANCE（格子互相疊 4px），四列的 y 位移 ROW_DY。
## - 數字跟格子、小鼓同一幀變；同一下的反應畫在同一幀，最多晚 0–1 幀，不補。
##   放過去的不可在不可窗到期那一刻登記。
## - 圖層：CHARA，排在咚醬之後、加分字之前（面板半透明地蓋在咚醬上）。
## 開關：user://settings.json 的 SETTING_KEY（bool，預設 true；設定畫面之後才有 UI），setup 時讀一次，
## 關掉時不載貼圖、清單空。不是 bool 的值當沒設。

const BASE := SkinLoader.IMG + "Scoreboard/Base.png"
const NUMBER := SkinLoader.IMG + "Scoreboard/Number.png"
const SETTING_KEY := "scoreboard"
## 數字位距（格子 20 寬）
const ADVANCE := 16.0
## 良／可／不可／連打数 四列的格上緣，相對第一列（110／136／161／187）
const ROW_DY: Array[float] = [0.0, 26.0, 51.0, 77.0]

## 這一局顯不顯示（setup 時讀設定）
var enabled := true


func layer() -> int:
	return EnsoView.Layer.CHARA


func setup(c: FxContext) -> void:
	super(c)
	enabled = Settings.clean_scoreboard(Settings.load_default().get_value(SETTING_KEY, true))
	if enabled:
		for p in textures():
			tex(p)


func draw_list(_clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not enabled or ctx.judge == null:
		return out
	var base := tex(BASE)
	if base != null:
		var h := base.get_height() / 2.0  # 1P／2P 兩列
		out.append({"tex": BASE, "dst": Rect2(ctx.layout.point("scoreboard"), Vector2(base.get_width(), h)),
				"src": Rect2(0, 0, base.get_width(), h)})
	var num := tex(NUMBER)
	if num == null:
		return out
	var s := ctx.judge.summary()
	var anchor := ctx.layout.point("scoreboard_number")
	var cell := Vector2(num.get_width() / 10.0, num.get_height())
	var vals := [s.good, s.ok, s.bad, s.roll_hits]
	for row in vals.size():
		var digits := str(vals[row])
		var x0 := anchor.x - ((digits.length() - 1) * ADVANCE + cell.x) / 2.0
		for i in digits.length():
			var d := int(digits[i])
			out.append({"tex": NUMBER, "dst": Rect2(Vector2(x0 + i * ADVANCE, anchor.y + ROW_DY[row]), cell),
					"src": Rect2(Vector2(d * cell.x, 0), cell)})
	return out


func textures() -> PackedStringArray:
	return PackedStringArray([BASE, NUMBER])
