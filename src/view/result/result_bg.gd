class_name ResultBg
extends RefCounted
## 成績畫面的背景疊、星效、花環。時鐘 f＝ResultScreen.frame()（R0 起算的 60fps 幀，小數）。
## 皮膚相對路徑的根是 Image/05.Result/（不是演奏畫面的 SkinLoader.IMG）。
##
## - 未過關疊：Background.png 上半＋Background/0/Normal_1P（山，靜止）＋Background/1/Normal_1P（雲），格＝floor(f)，整段循環。
##   過關局溶接完（f ≥ 219，α＝1）就不畫。
## - 過關疊（crown != ""）：Background_Clear.png＋Background/0/Clear_1P（山）＋1/Clear（雲）＋2/Clear_1P（煙火）＋3/Clear（星光），由下往上。
##   每層各一個 Aup2Stack（各自的 in_end＝Background/<k>/Config.json 的 clearBgInEndFrame，讀不到用 in_end_default；play_in）；
##   各層的「f 起算」見 layer_frame：山 163、其餘 209（差 46 的原因沒解開，照數字寫死）。整疊乘 dissolve_alpha(f)，f < 209 不畫。
## - 星效：StarEffect/ScoreRank 第 0 格＝f 118（rank > 0 才有）、StarEffect/Crown 第 0 格＝f 135（有王冠才有）；
##   只在 [0, 長度) 畫，不循環。
## - 花環：Player_Bloom/BloomAnime.aup2（600×400 場景），場景左上角在畫面 (0, 615.5)，第 0 格＝f 210，對長度循環；f < 210 不畫；
##   失敗沒有花環。**不裁切**：用 Aup2Scene 的清單自己平移（Aup2Stack 會裁到場景框）。

const DIR := "Image/05.Result/"
const BG_NORMAL := DIR + "Background.png"
const BG_CLEAR := DIR + "Background_Clear.png"
## 過關疊各層的目錄（k＝0..3，由下往上）
const CLEAR_LAYERS: PackedStringArray = ["Background/0/Clear_1P", "Background/1/Clear", "Background/2/Clear_1P", "Background/3/Clear"]
const NORMAL_LAYERS: PackedStringArray = ["Background/0/Normal_1P", "Background/1/Normal_1P"]
## Background/<k>/Config.json 讀不到時的 clearBgInEndFrame（測試用的皮膚的值）
const IN_END_DEFAULT: Array[int] = [90, 0, 39, 0]
## 過關疊各層第 0 格的 f：山 163、雲／煙火／星光 209
const MOUNTAIN_ORIGIN := 163.0
const CLEAR_ORIGIN := 209.0
## 溶接 α 表（f 209..218，219 起 1.0）。整疊單一 α 是近似
const DISSOLVE: Array[float] = [0.0, 0.056, 0.244, 0.396, 0.536, 0.659, 0.733, 0.823, 0.921, 0.972]
const DISSOLVE_START := 209
const RANK_STAR_ORIGIN := 118.0
const CROWN_STAR_ORIGIN := 135.0
const BLOOM_DIR := DIR + "Player_Bloom"
const BLOOM_FILE := "BloomAnime.aup2"
const BLOOM_ORIGIN := 210.0
const BLOOM_POS := Vector2(0, 615.5)
const SCREEN := Rect2(0, 0, 1920, 1080)
## 取格時加的量：set_frame() 來回可能把 209 算成 208.99999，floor 會掉一格（同 FxComponent.anim_frame）
const EPS := 1e-3

var _clear := false  # 過關類（有王冠）
var _rank := 0
var _crown := ""
var _normal: Array[Aup2Stack] = []
var _clear_layers: Array[Aup2Stack] = []
var _rank_star := Aup2Stack.new()
var _crown_star := Aup2Stack.new()
var _bloom := Aup2Stack.new()
var _skin: SkinLoader = null


func setup(data: ResultData, skin: SkinLoader) -> void:
	_skin = skin
	_crown = data.crown
	_clear = data.crown != ""
	_rank = data.rank
	_normal.clear()
	_clear_layers.clear()
	for d in NORMAL_LAYERS:
		_normal.append(Aup2Stack.from_dir(skin, DIR + d))
	if _clear:
		for k in CLEAR_LAYERS.size():
			var in_end := in_end_default(k)
			if skin != null:
				in_end = int(skin.config(DIR + "Background/%d" % k).get("clearBgInEndFrame", in_end))
			_clear_layers.append(Aup2Stack.from_dir(skin, DIR + CLEAR_LAYERS[k], in_end))
	_rank_star = Aup2Stack.from_dir(skin, DIR + "StarEffect/ScoreRank") if _rank > 0 else Aup2Stack.new()
	_crown_star = Aup2Stack.from_dir(skin, DIR + "StarEffect/Crown") if _clear else Aup2Stack.new()
	_bloom = Aup2Stack.from_dir(skin, BLOOM_DIR, 0, BLOOM_FILE) if _clear else Aup2Stack.new()


## 會用到的貼圖（皮膚相對路徑）；ResultScreen.setup() 預熱
func textures() -> PackedStringArray:
	var out := PackedStringArray([BG_NORMAL])
	if _clear:
		out.append(BG_CLEAR)
	var stacks: Array[Aup2Stack] = []
	stacks.append_array(_normal)
	stacks.append_array(_clear_layers)
	stacks.append_array([_rank_star, _crown_star, _bloom])
	for st in stacks:
		for p in st.files():
			if not out.has(p):
				out.append(p)
	return out


## 背景疊（未過關疊在下、過關疊溶上來）
func draw_list(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := dissolve_alpha(f) if _clear else 0.0
	if a < 1.0:
		if _tex_ok(BG_NORMAL):
			out.append({"tex": BG_NORMAL, "dst": SCREEN, "src": SCREEN, "mod": Color.WHITE})  # 1920×2160 的上半（紅）
		var g := int(floor(f + EPS))
		for st in _normal:
			out.append_array(st.draw_list(g, Vector2.ZERO))
	if a > 0.0:
		if _tex_ok(BG_CLEAR):
			out.append({"tex": BG_CLEAR, "dst": SCREEN, "mod": Color(1, 1, 1, a)})
		for k in _clear_layers.size():
			out.append_array(_clear_layers[k].draw_list(int(floor(layer_frame(k, f) + EPS)), Vector2.ZERO, true, a))
	return out


## 星效：徽章的在下、王冠的在上（層序：徽章 → … → 王冠 → 星效）
func star_list(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(_once(_rank_star, f - RANK_STAR_ORIGIN))
	out.append_array(_once(_crown_star, f - CROWN_STAR_ORIGIN))
	return out


## 花環（不裁切，見檔頭）
func bloom_list(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _bloom.is_empty() or f + EPS < BLOOM_ORIGIN:
		return out
	var sc: Aup2Scene = _bloom.scenes[0]
	var local := posmod(int(floor(f - BLOOM_ORIGIN + EPS)), sc.length)
	for it in sc.draw_list(local, _bloom.dirs[0]):
		var moved := it.duplicate()
		moved["dst"] = Rect2((it["dst"] as Rect2).position + BLOOM_POS, (it["dst"] as Rect2).size)
		moved["pivot"] = (it["pivot"] as Vector2) + BLOOM_POS
		out.append(moved)
	return out


## 溶接 α（DISSOLVE 的表；表內幀之間線性內插）
static func dissolve_alpha(f: float) -> float:
	var x := f - DISSOLVE_START
	if x <= 0.0:
		return 0.0
	var n := DISSOLVE.size()
	if x >= n:
		return 1.0
	var i := int(floor(x))
	var lo: float = DISSOLVE[i]
	var hi: float = DISSOLVE[i + 1] if i + 1 < n else 1.0
	return lerpf(lo, hi, x - i)


## 過關疊第 k 層在時鐘 f 的「f 起算」（第幾格之前的值；呼叫端取 floor）
static func layer_frame(k: int, f: float) -> float:
	return f - (MOUNTAIN_ORIGIN if k == 0 else CLEAR_ORIGIN)


static func in_end_default(k: int) -> int:
	return IN_END_DEFAULT[k] if k >= 0 and k < IN_END_DEFAULT.size() else 0


## 只播一次的場景：第 local 格在 [0, 長度) 才畫
static func _once(st: Aup2Stack, local: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if st.is_empty():
		return out
	var g := int(floor(local + EPS))
	if g < 0 or g >= st.scenes[0].length:
		return out
	return st.draw_list(g, Vector2.ZERO)


func _tex_ok(rel: String) -> bool:
	return _skin != null and _skin.texture(rel) != null
