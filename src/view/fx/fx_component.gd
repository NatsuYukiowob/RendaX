class_name FxComponent
extends RefCounted
## 演出元件的基底。一個演出一個檔（src/view/fx/<name>.gd），在 EnsoView.COMPONENTS 登記一行。
##
## 繪製清單（draw_list() 回傳）的一筆是 Dictionary，四種（多邊形只有選曲畫面用）：
## - 貼圖：{"tex": 相對路徑（或 Texture2D：皮膚快取以外的貼圖，例：FxBalloonChara 的角色動作）, "dst": Rect2, "src": Rect2（可省＝整張）, "mod": Color（可省＝白）,
##         "rot": float（弧度，可省）, "pivot": Vector2（可省＝dst 中心）,
##         "tile": bool（可省；true＝照原尺寸平鋪填滿 dst）, "blend": "add"｜"mul"（可省＝一般）,
##         "fx": String（可省）：畫的時候套的 shader，值只有兩種：CharaTint.FX（咚醬換色，FxChara／FxBalloonChara 專用；其他元件不要用）、
##         FxWhite.FX（閃白 rgb＝lerp(rgb, 白, w)、alpha 不變；**w 放在 "mod" 的 rgb**（三通道都放 w），mod 的 alpha 照常；w＝0 時不要帶，見 fx_white.gd）。
##         **不可與 "blend" 並用**：套 shader 的段一律一般混色，blend 會被忽略（EnsoView 遇到會 push_warning 一次）。
##         不認得的值 EnsoView 報錯一次、照一般混色畫；任何圖形項目（貼圖、色塊、文字）都可以帶，但目前只有貼圖用到}
## - 色塊：{"rect": Rect2, "color": Color}
## - 多邊形：{"poly": PackedVector2Array（凸多邊形的頂點，不重複），"color": Color}（DrawPainter 用 draw_colored_polygon）
## - 文字：{"text": String, "font": 相對路徑（或 Font：皮膚快取以外的字型，例：FxSongTitle 的 FontVariation）, "size": int, "pos": Vector2（基線左端）, "color": Color,
##         "align": HorizontalAlignment, "width": float, "outline": int（可省；>0 先畫這個粗細的描邊）,
##         "outline_color": Color（可省＝黑）, "scale_x": float（可省＝1；以 "pivot"（可省＝pos）為軸橫向縮放）}
##   字形也是貼圖：第一次畫一串新字會點陣化並上傳，演奏中才第一次出現的字串要在 setup() 先畫一次（FxSongTitle.prewarm）
## 座標一律 1920×1080 基準。貼圖讀不到（皮膚缺圖）的那一筆元件自己略過，不要放進清單。
##
## 子類在檔頭註明用哪一種時鐘（FxClock.real 或 beat）。
##
## 給寫元件的人：
## - 事件的 t 是**譜面秒**。要算「事件發生後過了多久（實際秒）」一律用 clock.age_of(ev["t"])；
##   拿譜面秒直接跟 clock.real 相減在練習變速時是錯的，而在 1.0 倍速下看起來是對的。
## - draw_list() 同一個 clock.now 可能被呼叫不只一次（同一個時間 advance() 兩次，例如桌面渲染工具），
##   所以裡面不可以推進「不是由時鐘算出來」的狀態；狀態只在 on_event()／reset() 裡改。
## - &"input" 的 t 是那一下輸入自己的時間，可能比這一幀的 clock.now 早（重播一幀送好幾下）。
## - clock.now／clock.real 會倒退：平常是幾毫秒（音訊收斂把時鐘往回拉），但音訊位置與時鐘的誤差超過 SongClock.RESYNC（0.1 秒）時
##   時鐘一次往回跳 0.1 秒以上 → 最近這一段的事件年齡是負的（EnsoView 不會 reset）→ 會出問題的地方自己夾（anim_frame() 夾成第 0 幀）。
## - EnsoView.Layer 只能在函式本體裡引用（例如 layer() 的 return）。寫在 const 或成員的初始值裡
##   會跟 EnsoView.COMPONENTS 互相引用，整個 EnsoView 編譯失敗。

## setup() 存下來的共用資料（子類覆寫 setup() 時先呼叫 super(c)）
var ctx: FxContext = null


## 畫在哪一層（EnsoView.Layer）。子類一定要覆寫：基底回 -1，EnsoView 會報錯並略過這個元件
func layer() -> int:
	return -1


func setup(c: FxContext) -> void:
	ctx = c


## 收事件（PlayEvents 的格式）。只記狀態，不要在這裡算畫面
func on_event(_ev: Dictionary) -> void:
	pass


## 這一瞬間要畫什麼。先畫的在下層
func draw_list(_clock: FxClock) -> Array[Dictionary]:
	return []


## seek、變速、重開時清掉進行中的演出（不補播）
func reset() -> void:
	pass


## 畫什麼依這一局的選組（ctx.sets）而定的元件回 true：EnsoView.apply_sets()（掛上重播腳本的組）只重新 setup 這些
func uses_sets() -> bool:
	return false


## 會用到的素材相對路徑。**不會自動預載**：用到大圖的元件在 setup() 自己 tex() 它們（範例 combo_banner.gd）
func textures() -> PackedStringArray:
	return PackedStringArray()


## 實際秒的年齡 → 第幾幀（60fps，事件那一幀是 0），給逐幀表演的元件查表用。
## 負的（時鐘被音訊收斂往回拉）夾成 0；加 1e-3 幀：剛好在幀邊界的 (now − t)／speed 可能算成 f − 1e-12，
## 不加會整幀往前錯
static func anim_frame(age: float) -> int:
	return maxi(int(floor(age * 60.0 + 1e-3)), 0)


## 皮膚的貼圖；沒有 setup 或皮膚缺圖時回 null
func tex(rel: String) -> Texture2D:
	if ctx == null or ctx.skin == null:
		return null
	return ctx.skin.texture(rel)
