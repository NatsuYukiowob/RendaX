class_name FxEndShow
extends FxComponent
## 曲終演出（過關「クリア成功」與失敗「クリア失敗」；全連「フルコンボ!!」與全良「ドンダフルコンボ!!」）。
## 跟 src/view/end_show.gd 的 EndShow（時間線：起點、淡黑、全黑）是兩個東西：這裡只畫，時間點都問 EndShow。
## 時鐘：FxClock.real。τ＝clock.age_of(EndShow.start_time(路線))（實際秒；練習變速時演出不變慢）。
## 「演出中」只看 ctx.end_result != &"" 而且 τ ≥ 0（結果比起點早最多一個輸出延遲就有值；seek／重開時 PlaySession 設回 &""）。
## 不呼叫 summary()、不用 session_end()。τ ≥ EndShow.BLACK_AT 之後只畫全黑色塊（「淡黑之後停在全黑」）。
##
## c4/c5 逐幀表：中心表 23 筆＝F+13–35、下落 y 6 筆＝F+36–41。
## 共用的（角色開場、淡黑、字的位置）只寫一份、以過關為準（失敗的字 809 → 用 810）。
##
## 幀與時間：表的「F+i」＝演出第 i 個看得到的幀，起點在它之前半幀 → τ＝(i＋0.5)／60。
## static 函式的 f＝τ×60（float）：
## - 連續量（位置、角度、縮放、不透明度）：表的第 i 筆放在 f＝i＋0.5，中間線性內插（_at()），表外夾住頭尾。
## - 換格（離散）：「F+k 起換」＝ f ≥ k（F+k−1 與 F+k 兩點的正中間）。
## - 閃白、淡黑直接用 τ（秒）。
##
## conf（static 函式的第二個參數；setup() 照皮膚建一次）：
##   "text_at": Vector2  Text.png 一格（800×150）在畫面上的左上（layout 的 end_show，(810,309)）
##   "text_cell": Vector2  Text.png 一格的尺寸（寬, 高÷2）       ← Text.png 讀不到（或沒有 layout）就沒有這兩個鍵，字略過
##   "chara_cell": Vector2  Chara.png 一格（寬÷6, 高÷3）         ← 同上，角色略過
##   "star": Vector2  Star.png 的尺寸                             ← 同上，星星略過
##   "fan_cell": Vector2  Fan.png 一格（寬÷2, 高÷6）、"conf_cell": Confetti.png 一格（寬÷10, 高÷5）
##   "fc_text_at"／"dfc_text_at": Vector2  字定住時的左上（layout 的 end_show_full_combo／end_show_donda）
##   "fc_text_cell"／"dfc_text_cell": Vector2  字一格（寬, 高÷2）
##   "dfc_bg": Rect2  金底（layout 的 end_show_donda_bg、原尺寸）   ← 各自的圖讀不到就沒有那個鍵、那一樣略過
## 包裡的圖裁過透明邊（帶 margin 的 AtlasTexture）：get_width()／get_height() 是原尺寸、"src" 照原圖座標切，
## draw_texture_rect_region 自己換算 → PNG 與包兩條路畫的一樣（同 score_rank.gd）。
##
## 層：EnsoView.Layer.END（最上面）。層內由下到上：文字 → 星星 → 角色 → 淡黑。
## 全連：紙花 → 扇子 → 文字 → 小星 → 角色 → 閃光星 → 淡黑；f 在 FAN_OVER_FROM–FAN_OVER_TO（角色在空中）扇子移到角色之後。
## 全良：金底 → 紙花 → 扇子 → 小星 → 文字 → 角色 → 閃光星 → 淡黑。
##
## 開演前（譜面 < WARM_BEFORE 秒）只畫一筆看不見的 FxWhite 項目（warm()），讓手機在載入的那幾秒就編譯閃白的 shader。
##
## End/Clear_Text.png：預熱清單（ALL）裡有、目前沒有任何演出畫它（過關的「クリア成功」用的是 Text.png 的下列）。
## 留著是因為「九張都預熱」照皮膚的 End/ 整組載；之後若有演出要用它，位置與時間要另外量。
##
## ---- 角色（Chara.png 6 欄×3 列、每格 200×250、列優先 c0..c17；偶數＝左（紫）、奇數＝右（綠））----
## 開場（四種共用）：c0 (1065,276)／c1 (1147,276) 淡入，α(F+0..8)＝.084 .147 .271 .410 .515 .609 .749 .848 .978
## 過關：F+9 起 c6/c7 外移 L.x＝1057−322·(1−(1−i/29)²)、i＝f−9.5 夾 0–29；
##   末端 2px 的回彈沒做，**近似**；R.x＝2212−L.x；F+42 c0/c1 (717,276)/(1495,276)；F+48 c12/c13 (732,236)/(1480,236)；
##   F+51 c2/c3 同位；F+54 c8/c9 (753,276)/(1458,276)；F+57 起 c14/c15 (775,276)/(1436,276) 定格。
##   左右 x 和 F+54 起是 2211、之前 2212：照表寫，不用單一鏡像常數。
## 失敗：F+7 起 c6/c7，L.x(F+7..12)＝1056 1022 1003 979 964 958、R.x＝1156 1190 1209 1233 1248 1254（y 276）；
##   F+13 起 c4/c5 **整格繞格中心旋轉**（左逆時針＝Godot rot 負、右順時針＝正），θ 與左格中心見 FAIL_TILT_*；
##   右格中心＝(2416−左 x, 左 y−5)（右邊一律比左邊高 5px）；F+35–41 定角 30° 往下掉；
##   F+42 起 c10/c11 x 776／1436、以格底邊 y 508 為錨縱向壓扁 sy(F+42..51)＝1 .96 .84 .74 .54 .68 .84 .92 .98 1（格距 .02）；
##   F+51 起 (776,258)/(1436,258) 定格。開場的 α 在 F+7（失敗局：.96）直接換成不透明的 c6/c7，沒有接著淡入。
##
## ---- 文字（Text.png 800×300＝上列クリア失敗、下列クリア成功；格子左上 conf.text_at）----
## 過關：下列，五字（切界 x＝149／248／293／423／538／650）各自同一套動畫，開始 F+17.0／19.6／21.5／24.4／27.3：
##   α 10 幀 0→1；y 縮放（x 不縮放）以畫面 y＝455（格內第 146 列）為軸 1.0→1.28（8 幀）→持平 4 幀→1.0（9.5 幀）。
##   曲線形狀是**近似**（線性）。
##   閃白：五字一起，τ 1.0 秒起 12 幀白度 0→1、再 12 幀 1→0，只一次（FxWhite；取三角形）。
## 失敗：上列整格一筆，α 在 F+17.8 起線性到 F+35.5 為 1（五字同步）；沒有拉伸、沒有閃白。
##   F+134–138 順時針傾斜 θ＝0.7 1.8 2.9 3.6 4.0°（之前 F+133 為 0）、之後定 4.0°；軸心 (981,435)（格子左上 +(171,126)）。
##
## ---- 星星（過關才有；Star.png 64×64）----
## 一輪 7 顆、每 90 幀一輪、第 1 輪 A 星 F+106、一直循環。每顆 17 幀：縮放 (i＝0..8) .18 .28 .42 .50 .60 .68 .82 .94 1.00（以星心為軸）、
## 之後 1.0；α (i＝9..16) .99 .85 .70 .54 .46 .31 .20 .06、i＝17 消失（i＝0..8 不透明）。中心與延遲見 STARS。
##
## ---- 全連／全良 ----
## 時間：全連「F+i」→ f＝i＋0.8（PH_0D；換格「F+k 起」＝f ≥ k＋0.3）；紙花、閃光星「＋x」→ f＝x；
##   全良的 PH_0E 表從整數 i0 起、第 j 筆在 f＝i0＋j＋0.9。
##   兩種對得上的（扇子、蹲跳落地、紙花、閃光星、淡黑）只寫一份、以全連為準；全良只多金底、彩虹字、和服角色。
## 前段：F+57 之前角色、「クリア成功」逐字同過關；過關的七顆星不照過關的時間出，改成 SMALL_STARS（G D E F C 各一次、F+70–83 起）。「クリア成功」照過關一樣在 τ 1.0 開始閃白，
##   但 α 乘 (1−白剪影升起的 α)，白剪影全不透明（f 68.9）就沒了 → 看不到過關的閃白峰值。
## 字（兩種同一套，只換貼圖與位置）：素材上列彩色字、下列白剪影（兩列同尺寸），兩列畫在同一個左上：
##   白剪影 α 照 SILH_A 先升（彩色字 α 跟著升）後降；兩列一起先浮起 35–45px 再落回（TEXT_DY），落到定位後以格底邊為軸壓扁一次
##   （TEXT_SQ）。「字靜止」「彩虹字再閃一次」是 f ≥ 105 之後的狀態與這個壓扁。
## 角色：c14/c15 在 (775,276) 以格底邊 526 為軸蹲（SQUAT_SY）→ F+73 起照 JUMP_X／JUMP_Y 跳（右 x＝2211−左 x）→
##   F+113.5 起落地壓扁（LAND_SY，x 475）→ 定格 (475,276)/(1736,276)；F+227 起每 156 幀原地小跳一次（HOP_SY／HOP_LIFT）到全黑。全良 f ≥ KIMONO_FROM 換 c16/c17，FxWhite 白度照 KIMONO_W。
## 扇子：Fan.png 2 欄 × 6 列（左欄左扇），FAN_ROWS 換列，F+117 起 r5／r4 每 3 幀交換到全黑；位置固定（r0 頭兩幀位置在動，沒做）。
## 紙花：Confetti.png 10 欄 × 5 列 50 格；右邊 dst 負寬（見 confetti()）。
## 閃光星：Star.png，SPARKS 6 組 × 102 幀循環、最大縮放 0.75；BIG_STARS 7 顆縮放 1.0 各一次（動畫同過關的星）。
## 小星：SMALL_STARS 5 顆在換字前後各一次（動畫同過關的星）；全連畫在字之上、全良畫在字之下。
## 金底：DondaFullCombo_Background.png 整塊 α 線性淡入、靜止。
##
## ---- 淡黑（四種共用）----
## τ ≥ EndShow.FADE_FROM 起畫全畫面黑色塊，alpha＝1−k，k 照 FADE_K 的 18 點分段線性內插（Δ＝(τ−FADE_FROM)×60 幀；
## Δ0 放在起點後 7.0 秒）；τ ≥ EndShow.BLACK_AT 之後 alpha＝1。

const DIR := SkinLoader.IMG + "End/"
const CHARA := DIR + "Chara.png"
const TEXT := DIR + "Text.png"
const STAR := DIR + "Star.png"
## 開曲時不知道結果 → 九張都在 setup() 預熱（有包時這九張就是 enso/end 整組）。Clear_Text.png 目前沒有演出畫它（見檔頭）
const ALL := ["Chara.png", "Clear_Text.png", "Confetti.png", "DondaFullCombo_Background.png", "DondaFullCombo_Text.png",
		"Fan.png", "FullCombo_Text.png", "Star.png", "Text.png"]

## ---- 角色 ----
## 開場淡入 α：第 i 筆在 f＝i＋0.5（F+0..8）；f＜0.5 從 0 直線升（α＝0 在 f≈0）
const INTRO_POS := [Vector2(1065, 276), Vector2(1147, 276)]
const INTRO_ALPHA := [0.084, 0.147, 0.271, 0.410, 0.515, 0.609, 0.749, 0.848, 0.978]

## 過關：外移的起點、距離、步數（F+9 起，i＝f−9.5）
const CLEAR_OUT_FROM := 9
const CLEAR_OUT_X0 := 1057.0
const CLEAR_OUT_DX := 322.0
const CLEAR_OUT_LEN := 29.0
## 過關外移之後：[從第幾幀起（f ≥）, 左格, 左 (x,y), 右 (x,y)]，右格＝左格＋1
const CLEAR_STEPS := [
	[42, 0, Vector2(717, 276), Vector2(1495, 276)],
	[48, 12, Vector2(732, 236), Vector2(1480, 236)],
	[51, 2, Vector2(732, 236), Vector2(1480, 236)],
	[54, 8, Vector2(753, 276), Vector2(1458, 276)],
	[57, 14, Vector2(775, 276), Vector2(1436, 276)],
]

## 失敗
const FAIL_OUT_FROM := 7
const FAIL_OUT_LX := [1056.0, 1022.0, 1003.0, 979.0, 964.0, 958.0]
const FAIL_OUT_RX := [1156.0, 1190.0, 1209.0, 1233.0, 1248.0, 1254.0]
const FAIL_OUT_Y := 276.0
## c4/c5 旋轉＋下落：F+13–41，第 i 筆＝F+(13+i)。θ（度，左逆時針）、左格中心
const FAIL_TILT_FROM := 13
const FAIL_TILT_DEG := [0, 2, 4, 6, 10, 12, 14, 16, 18, 20, 20, 22, 24, 24, 26, 26, 28, 28, 28, 30, 30, 30,
		30, 30, 30, 30, 30, 30, 30]
const FAIL_TILT_X := [989, 983, 972, 966, 957, 947, 938, 933, 925, 918, 910, 906, 900, 893, 888, 884, 881, 877, 874, 872, 871, 870,
		869, 869, 869, 869, 869, 869, 869]
const FAIL_TILT_Y := [406, 401, 395, 391, 385, 379, 373, 369, 364, 359, 354, 351, 347, 344, 340, 337, 335, 333, 331, 329, 329, 328,
		328, 329, 331, 336, 342, 351, 358]
## 左右格中心 x 的和、右格比左格高幾 px
const FAIL_TILT_XSUM := 2416.0
const FAIL_TILT_RDY := -5.0
## c10/c11 壓扁：F+42–51 的 sy、格左上 x、格底邊 y
const FAIL_LAND_FROM := 42
const FAIL_LAND_SY := [1.00, 0.96, 0.84, 0.74, 0.54, 0.68, 0.84, 0.92, 0.98, 1.00]
const FAIL_LAND_X := [776.0, 1436.0]
const FAIL_LAND_BOTTOM := 508.0

## ---- 文字 ----
const GLYPH_CUTS := [149, 248, 293, 423, 538, 650]
## 各字開始（α＝0）的 F+（第 i 字 f＝這個＋0.5）
const GLYPH_FROM := [17.0, 19.6, 21.5, 24.4, 27.3]
const GLYPH_FADE := 10.0
const GLYPH_SY := 1.28
const GLYPH_RISE := 8.0
const GLYPH_HOLD := 4.0
const GLYPH_FALL := 9.5
## 縱向縮放的軸：格內第幾列（畫面 y 455）
const GLYPH_PIVOT_Y := 146.0
## 閃白（τ 秒）：開始、升、降
const FLASH_FROM := 1.0
const FLASH_RISE := 12.0 / 60.0
const FLASH_FALL := 12.0 / 60.0
## 失敗：α 0 → 1 的 F+、傾斜（F+133..138，度，順時針）、軸心（格左上起）
const FAIL_TEXT_FROM := 17.8
const FAIL_TEXT_FULL := 35.5
const FAIL_TILT_TEXT_FROM := 133
const FAIL_TILT_TEXT_DEG := [0.0, 0.7, 1.8, 2.9, 3.6, 4.0]
const FAIL_TILT_PIVOT := Vector2(171, 126)

## ---- 星星 ----
const STARS_FROM := 106
const STARS_PERIOD := 90
## [比 A 晚幾幀, 中心]
const STARS := [
	[0, Vector2(1207, 313)], [6, Vector2(1390, 313)], [9, Vector2(1026, 313)], [14, Vector2(1089, 457)],
	[19, Vector2(1444, 435)], [25, Vector2(967, 430)], [30, Vector2(1311, 457)],
]
## 第 i 幀（i＝0..）的縮放、不透明度；i ≥ STAR_LEN 不畫
const STAR_SCALE := [0.18, 0.28, 0.42, 0.50, 0.60, 0.68, 0.82, 0.94, 1.00]
const STAR_ALPHA := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.99, 0.85, 0.70, 0.54, 0.46, 0.31, 0.20, 0.06, 0.0]
const STAR_LEN := 17.0

## ---- 全連／全良（檔頭〈全連／全良〉）----
const FAN := DIR + "Fan.png"
const CONFETTI := DIR + "Confetti.png"
const FC_TEXT := DIR + "FullCombo_Text.png"
const DFC_TEXT := DIR + "DondaFullCombo_Text.png"
const DFC_BG := DIR + "DondaFullCombo_Background.png"
## 表的相位：全連「F+i」在 f＝i＋0.8；全良的表從整數 i0 起寫成 f＝i0＋0.9
const PH_0D := 0.8
const PH_0E := 0.9
## 角色：F+57 起 c14/c15 在原地蹲（格底邊 y 526 不動、只縮 y），sy(F+57..73)
const FC_CHARA_FROM := 57
const SQUAT_SY := [0.98, 0.97, 0.95, 0.94, 0.93, 0.93, 0.92, 0.91, 0.91, 0.90, 0.90, 0.90, 0.90, 0.92, 0.94, 0.96, 1.00]
const CHARA_BOTTOM := 526.0
## 跳：F+73..113 的左格左上（右 x＝2211−左 x、y 同）
const JUMP_FROM := 73
const JUMP_X := [775, 764, 755, 748, 738, 729, 719, 712, 702, 693, 684, 677, 668, 659, 650, 647, 638, 629, 621, 615, 606,
		597, 589, 583, 575, 567, 559, 553, 545, 538, 530, 525, 518, 511, 506, 502, 495, 489, 483, 480, 475]
const JUMP_Y := [276, 252, 231, 217, 198, 181, 164, 152, 139, 125, 114, 106, 97, 89, 82, 80, 75, 71, 68, 67, 66,
		67, 68, 70, 74, 80, 86, 91, 100, 110, 121, 129, 142, 157, 168, 179, 197, 216, 236, 250, 272]
const JUMP_XSUM := 2211.0
## 落地：F+113..125 的 sy（格底邊 526、x 475）；F+119–121 填 .98 1.00 1.00
const LAND_FROM := 113
const LAND_SY := [1.00, 0.98, 0.93, 0.88, 0.83, 0.97, 0.98, 1.00, 1.00, 1.00, 1.04, 1.02, 1.00]
## 落地後的週期小跳：
## F+227..283 一輪（照全連的值），之後每 156 幀重來到全黑。sy＝以格底 526 為軸的縱向縮放、LIFT＝格底離地幾 px
const HOP_FROM := 227
const HOP_PERIOD := 156.0
const HOP_SY := [1.00, 0.98, 0.94, 0.92, 0.92, 0.90, 0.90, 0.90, 0.90, 0.90, 0.90, 0.90, 0.92, 0.92, 0.94, 0.98,
		1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00,
		1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.96, 0.92, 0.92, 0.90, 0.90, 0.92, 0.92, 0.96, 1.00, 1.00]
const HOP_LIFT := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		2, 6, 11, 16, 20, 23, 27, 30, 33, 34, 36, 38, 39, 40, 40, 40, 40, 39, 38, 37, 35, 33, 31, 29, 25, 23, 19, 14, 11, 6,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
## 全良：c16/c17（f ≥ 98.4），白度 w
const KIMONO_FROM := 98.4
const KIMONO_W := [0.96, 0.84, 0.75, 0.68, 0.55, 0.42, 0.30, 0.22, 0.09, 0.02, 0.0]
## KIMONO_W 表的整數起點 i0（第 0 筆＝f 98＋PH_0E）；換格時刻 KIMONO_FROM（98.4）是另一個量
const KIMONO_W_FROM := 98
## 扇子：[F+ 起, 列]；F+117 起 r5／r4 每 3 幀交換（r5 先）
const FAN_POS := [Vector2(557, 295), Vector2(1502, 295)]
const FAN_ROWS := [[66, 0], [72, 1], [75, 2], [76, 3], [78, 4]]
const FAN_FLAP_FROM := 117
const FAN_FLAP := 3.0
## 全連：扇子畫在角色上面的區間（f）：起跳後第一個重疊幀 F+74 就是扇子在上；F+98 起角色回到上面
## 全良不套：全良在這段角色、字都在扇子上，全程 扇子 → 字 → 角色
const FAN_OVER_FROM := 74.0
const FAN_OVER_TO := 98.3
## 字：全良的白剪影 α、兩列一起的 y（相對定住的 289）、落地的 sy（格底邊不動）
const SILH_A_FROM := 61
const SILH_A := [0.0, 0.05, 0.12, 0.30, 0.40, 0.55, 0.78, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		1.0, 1.0, 1.0, 1.0, 1.0, 0.96, 0.93, 0.89, 0.87, 0.80, 0.74, 0.65, 0.56, 0.44, 0.28, 0.14, 0.08, 0.0]
## 白剪影 α 到 1 的那一幀：之前「クリア成功」×(1−α)、彩色那列 ×α
const SILH_PEAK := 68.9
const TEXT_DY_FROM := 67
const TEXT_DY := [-35, -37, -38, -39, -40, -41, -42, -43, -43.5, -44, -44.5, -45, -45, -45, -44.5, -44, -43.5, -43, -41.5,
		-40, -38, -35, -33, -32, -29, -27, -23, -18, -12, -8, -4, 0]
const TEXT_SQ_FROM := 98
const TEXT_SQ := [1.0, 0.96, 0.92, 0.80, 0.91, 1.0]
## 金底：α 線性 0（f 65.9）→ 1（f 83.2）
const DFC_BG_FROM := 65.9
const DFC_BG_TO := 83.2
## 紙花：n＝floor(((f−69.5) mod 96)／1.92)、格＝(n%5)*10＋n/5；f ≥ 122.8 起畫、α 0.3 → 1（10 幀）
const CONF_PHASE := 69.5
const CONF_LOOP := 96.0
const CONF_STEP := 1.92
const CONF_FROM := 122.8
const CONF_FADE := 10.0
const CONF_A0 := 0.3
const CONF_POS := [Vector2(580, 200), Vector2(1306, 200)]
## 閃光星：6 組 [比 S1 晚幾幀, 左中心, 右中心]，S1 在 f 122.8、每 102 幀一輪
const SPARK_FROM := 122.8
const SPARK_PERIOD := 102.0
const SPARKS := [
	[0, Vector2(804, 375), Vector2(1615, 375)], [18, Vector2(699, 396), Vector2(1719, 396)],
	[31, Vector2(789, 328), Vector2(1629, 328)], [49, Vector2(816, 449), Vector2(1602, 328)],
	[65, Vector2(855, 349), Vector2(1563, 349)], [83, Vector2(668, 432), Vector2(1749, 432)],
]
## 單顆第 i 幀（i＝0..）的縮放、α；i ≥ SPARK_LEN 不畫
const SPARK_SCALE := [0.15, 0.20, 0.25, 0.35, 0.45, 0.50, 0.65, 0.70, 0.75]
const SPARK_ALPHA := [0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.85, 0.76, 0.69, 0.56, 0.42, 0.30, 0.21, 0.06, 0.0]
const SPARK_LEN := 17.0
## 換字前後的小星：位置是過關七顆的 G D E F C、各一次，
## 動畫同過關的星（STAR_SCALE／STAR_ALPHA，最大 1.0）；[f 起, 中心]。
## 層序：全連在字之上、全良在字之下。
## A、B 在字的不透明處下面（看不到），不畫
const SMALL_STARS := [
	[70.8, Vector2(1311, 457)], [72.8, Vector2(1089, 457)], [76.8, Vector2(1444, 435)], [78.8, Vector2(967, 430)],
	[83.8, Vector2(1026, 313)],
]
## 大星（縮放 1.0、各一次；動畫同過關的星 STAR_SCALE／STAR_ALPHA）：[f 起, 中心]
const BIG_STARS := [
	[112.8, Vector2(891, 385)], [120.8, Vector2(1292, 452)], [127.3, Vector2(1109, 315)], [134.8, Vector2(1041, 452)],
	[136.8, Vector2(1527, 412)], [148.8, Vector2(1414, 314)], [157.8, Vector2(891, 385)],
]
## 閃白 shader 預熱：譜面時間在這之前（PlaySession 從 −2 秒以前開始）每幀放一筆看不見的 FxWhite 項目
const WARM_BEFORE := 0.0

## ---- 淡黑 ----
const FADE_DT := [0, 6, 12, 18, 24, 30, 36, 42, 48, 54, 60, 72, 84, 96, 108, 113, 117, 119]
const FADE_K := [0.984, 0.896, 0.810, 0.737, 0.665, 0.605, 0.547, 0.499, 0.456, 0.414, 0.373, 0.296, 0.233, 0.161, 0.080, 0.037, 0.010, 0.0]
const SCREEN := Rect2(0, 0, 1920, 1080)

var _conf: Dictionary = {}
## 起點快取（EndShow.start_time 是 O(n)）：哪一條路線、哪一版
var _pl: Playlist = null
var _rev := -1
var _start := INF


func layer() -> int:
	return EnsoView.Layer.END


func setup(c: FxContext) -> void:
	super(c)
	_pl = null
	for p in textures():
		tex(p)
	_conf = {}
	var t := tex(TEXT)
	if t != null and c.layout != null:
		_conf["text_at"] = c.layout.point("end_show")
		_conf["text_cell"] = Vector2(t.get_width(), t.get_height() / 2.0)
	t = tex(CHARA)
	if t != null:
		_conf["chara_cell"] = Vector2(t.get_width() / 6.0, t.get_height() / 3.0)
	t = tex(STAR)
	if t != null:
		_conf["star"] = Vector2(t.get_size())
	t = tex(FAN)
	if t != null:
		_conf["fan_cell"] = Vector2(t.get_width() / 2.0, t.get_height() / 6.0)
	t = tex(CONFETTI)
	if t != null:
		_conf["conf_cell"] = Vector2(t.get_width() / 10.0, t.get_height() / 5.0)
	for k: Array in [["fc_text", FC_TEXT, "end_show_full_combo"], ["dfc_text", DFC_TEXT, "end_show_donda"]]:
		t = tex(k[1])
		if t != null and c.layout != null:
			_conf[k[0] + "_at"] = c.layout.point(k[2])
			_conf[k[0] + "_cell"] = Vector2(t.get_width(), t.get_height() / 2.0)
	t = tex(DFC_BG)
	if t != null and c.layout != null:
		_conf["dfc_bg"] = Rect2(c.layout.point("end_show_donda_bg"), t.get_size())


func textures() -> PackedStringArray:
	var out := PackedStringArray()
	for n: String in ALL:
		out.append(DIR + n)
	return out


func draw_list(clock: FxClock) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ctx == null:
		return out
	if clock.now < WARM_BEFORE:
		return warm(_conf)
	if ctx.judge == null or ctx.end_result == &"":
		return out
	var tau := clock.age_of(_start_time())
	if not (tau >= 0.0):
		return out
	var f := tau * 60.0
	if tau < EndShow.BLACK_AT:  # 全黑之後只剩色塊
		if ctx.end_result == &"fail":
			out.append_array(text_fail(f, _conf))
			out.append_array(chara_fail(f, _conf))
		elif ctx.end_result == &"fc" or ctx.end_result == &"dfc":
			out.append_array(full_combo(f, _conf, ctx.end_result == &"dfc"))
		else:
			out.append_array(text_clear(f, _conf))
			out.append_array(stars_clear(f, _conf))
			out.append_array(chara_clear(f, _conf))
	out.append_array(fade(f))
	return out


## 閃白 shader 預熱（手機 Compatibility 第一次真的用那個材質畫東西才編譯 shader，實測卡 142ms）：
## 開演前每幀一筆 FxWhite 項目，整張星星縮成 1×1 px 畫在畫面左上、mod alpha 0 → 畫出來的 alpha＝0、看不見。
## 不給 "src"：包的圖是帶 margin 的 AtlasTexture，src 落在裁掉的透明邊會整筆不畫（就不會編譯）。
## 皮膚缺 Star.png 就不預熱（沒有可借的圖）：那種皮膚第一次閃白可能還是會卡一下
static func warm(conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if conf.has("star"):
		out.append({"tex": STAR, "dst": Rect2(0, 0, 1, 1), "mod": Color(1, 1, 1, 0), "fx": FxWhite.FX})
	return out


## 全連／全良的層序（兩種不同，見檔頭）：
## 全連：紙花 → 扇子 → 字 → 小星 → 角色 → 閃光星（f 在 FAN_OVER_FROM–FAN_OVER_TO 時扇子移到角色之後）
## 全良：金底 → 紙花 → 扇子 → 小星 → 字 → 角色 → 閃光星
static func full_combo(f: float, conf: Dictionary, dfc: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if dfc:
		out.append_array(donda_bg(f, conf))
	out.append_array(confetti(f, conf))
	var fan := fans(f, conf)
	var over := not dfc and f >= FAN_OVER_FROM and f < FAN_OVER_TO
	if not over:
		out.append_array(fan)
	var small := _star_once(f, conf, SMALL_STARS)
	if dfc:
		out.append_array(small)
	var key := "dfc_text" if dfc else "fc_text"
	# 換成全連的字：「クリア成功」照白剪影升起淡掉；皮膚缺全連的字就一直留著過關的字
	var keep := 1.0 - _rise(f) if conf.has(key + "_cell") else 1.0
	if keep > 0.0:
		for it in text_clear(f, conf):
			var m: Color = it["mod"]
			it["mod"] = Color(m.r, m.g, m.b, m.a * keep)
			out.append(it)
	out.append_array(text_full(f, conf, key))
	if not dfc:
		out.append_array(small)
	out.append_array(chara_full(f, conf, dfc))
	if over:
		out.append_array(fan)
	out.append_array(sparkles(f, conf))
	return out


## 白剪影升起的 α（到 SILH_PEAK 為止；之後 1）
static func _rise(f: float) -> float:
	return 1.0 if f >= SILH_PEAK else clampf(_at(SILH_A, SILH_A_FROM, f, PH_0E), 0.0, 1.0)


## 「フルコンボ!!」／「ドンダフルコンボ!!」：上列彩色字、下列白剪影，兩列同一個 y（先浮起再落回、落地壓扁），白剪影漸退
static func text_full(f: float, conf: Dictionary, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has(key + "_cell"):
		return out
	var a_text := _rise(f)
	if a_text <= 0.0:
		return out
	var tx := FC_TEXT if key == "fc_text" else DFC_TEXT
	var at: Vector2 = conf[key + "_at"]
	var cell: Vector2 = conf[key + "_cell"]
	var dy := _at(TEXT_DY, TEXT_DY_FROM, f, PH_0E)
	var sy := _at(TEXT_SQ, TEXT_SQ_FROM, f, PH_0E)
	var dst := Rect2(at + Vector2(0, dy), cell)
	if sy != 1.0:
		dst = Rect2(at.x, at.y + dy + cell.y * (1.0 - sy), cell.x, cell.y * sy)
	out.append({"tex": tx, "src": Rect2(Vector2.ZERO, cell), "dst": dst, "mod": Color(1, 1, 1, a_text)})
	var a := _at(SILH_A, SILH_A_FROM, f, PH_0E)
	if a > 0.0:
		out.append({"tex": tx, "src": Rect2(Vector2(0, cell.y), cell), "dst": dst, "mod": Color(1, 1, 1, a)})
	return out


## 全連／全良的角色：F+57 前同過關；之後 c14/c15 蹲 → 跳 → 落地壓扁 → 定格；全良頂點後換 c16/c17（白剪影漸回原色）
static func chara_full(f: float, conf: Dictionary, dfc: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("chara_cell"):
		return out
	if f < FC_CHARA_FROM:
		return chara_clear(f, conf)
	var cell: Vector2 = conf["chara_cell"]
	var x := float(JUMP_X[0])
	var y := float(JUMP_Y[0])
	var sy := 1.0
	if f < JUMP_FROM + PH_0D:
		sy = _at(SQUAT_SY, FC_CHARA_FROM, f, PH_0D)
	elif f < LAND_FROM + PH_0D + 0.5:  # 落地從 F+113 與 F+114 的正中間起（F+113 還是跳的最後一格 y 272）
		x = _at(JUMP_X, JUMP_FROM, f, PH_0D)
		y = _at(JUMP_Y, JUMP_FROM, f, PH_0D)
	else:
		x = JUMP_X[-1]
		sy = _at(LAND_SY, LAND_FROM, f, PH_0D)
	var lift := 0.0
	if f >= HOP_FROM + PH_0D:
		var u := fposmod(f - HOP_FROM - PH_0D, HOP_PERIOD)
		sy = _at(HOP_SY, 0, u, 0.0)
		lift = _at(HOP_LIFT, 0, u, 0.0)
	if sy != 1.0 or f >= LAND_FROM + PH_0D + 0.5:
		y = CHARA_BOTTOM - lift - cell.y * sy
	var kimono := dfc and f >= KIMONO_FROM
	var w := _at(KIMONO_W, KIMONO_W_FROM, f, PH_0E) if kimono else 0.0
	for k in 2:
		var px := x if k == 0 else JUMP_XSUM - x
		var it := _cell(conf, (16 if kimono else 14) + k, Vector2(px, y), 1.0)
		if sy != 1.0:
			it["dst"] = Rect2(px, y, cell.x, cell.y * sy)
		if w > 0.0:
			it["mod"] = Color(w, w, w, 1.0)
			it["fx"] = FxWhite.FX
		out.append(it)
	return out


## 兩把扇子（左欄左扇、右欄右扇）
static func fans(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("fan_cell") or f < FAN_ROWS[0][0] + PH_0D - 0.5:
		return out
	var row := 0
	for r: Array in FAN_ROWS:
		if f >= r[0] + PH_0D - 0.5:
			row = r[1]
	var u := f - (FAN_FLAP_FROM + PH_0D - 0.5)
	if u >= 0.0:
		row = 5 if int(floor(u / FAN_FLAP)) % 2 == 0 else 4
	var cell: Vector2 = conf["fan_cell"]
	for k in 2:
		out.append({"tex": FAN, "src": Rect2(Vector2(k, row) * cell, cell), "dst": Rect2(FAN_POS[k], cell)})
	return out


## 紙花：50 格動畫循環，左右各一。右邊水平翻轉＝dst 負寬：Godot 的 draw_texture_rect_region 把負寬當「同一個左上、翻過來畫」
## （畫在 x 1306–1826）。PNG 與包（帶 margin 的 AtlasTexture）兩條路桌面實畫都跟左邊的鏡像 0 差；負寬 src 在包路徑會報 Rect2 負尺寸錯，不用
static func confetti(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("conf_cell") or f < CONF_FROM:
		return out
	var n := int(floor(fposmod(f - CONF_PHASE, CONF_LOOP) / CONF_STEP)) % 50
	var i := (n % 5) * 10 + floori(n / 5.0)
	var cell: Vector2 = conf["conf_cell"]
	var src := Rect2(Vector2(i % 10, floori(i / 10.0)) * cell, cell)
	var m := Color(1, 1, 1, minf(1.0, CONF_A0 + (1.0 - CONF_A0) * (f - CONF_FROM) / CONF_FADE))
	out.append({"tex": CONFETTI, "src": src, "dst": Rect2(CONF_POS[0], cell), "mod": m})
	out.append({"tex": CONFETTI, "src": src, "dst": Rect2(CONF_POS[1].x, CONF_POS[1].y, -cell.x, cell.y), "mod": m})
	return out


## 閃光星（6 組循環）＋大星（各一次）
static func sparkles(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("star"):
		return out
	var size: Vector2 = conf["star"]
	out.append_array(_star_once(f, conf, BIG_STARS))
	for s: Array in SPARKS:
		var i: float = f - SPARK_FROM - s[0]
		if i >= 0.0:
			for c: Vector2 in [s[1], s[2]]:
				_star(out, fmod(i, SPARK_PERIOD), c, size, SPARK_SCALE, SPARK_ALPHA, SPARK_LEN)
	return out


## 各出現一次的星（[f 起, 中心]，動畫同過關的星）
static func _star_once(f: float, conf: Dictionary, stars: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("star"):
		return out
	var size: Vector2 = conf["star"]
	for s: Array in stars:
		_star(out, f - s[0], s[1], size, STAR_SCALE, STAR_ALPHA, STAR_LEN)
	return out


## 一顆星（過關的七顆、小星、大星、閃光星共用）：亮起後第 i 幀（呼叫的人算好相位與循環），中心 center、原尺寸 size。
## 縮放／α 表的第 j 筆在 i＝j，中間線性內插；i 不在 [0, length) 或 α ≤ 0 就不畫
static func _star(out: Array[Dictionary], i: float, center: Vector2, size: Vector2, scale_tab: Array, alpha_tab: Array,
		length: float) -> void:
	if i < 0.0 or i >= length:
		return
	var a := _at(alpha_tab, 0, i + 0.5)
	if a <= 0.0:
		return
	var d := size * _at(scale_tab, 0, i + 0.5)
	out.append({"tex": STAR, "dst": Rect2(center - d / 2.0, d), "mod": Color(1, 1, 1, a)})


## 全良的金底：整塊 α 淡入、靜止
static func donda_bg(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := clampf((f - DFC_BG_FROM) / (DFC_BG_TO - DFC_BG_FROM), 0.0, 1.0)
	if not conf.has("dfc_bg") or a <= 0.0:
		return out
	var r: Rect2 = conf["dfc_bg"]
	out.append({"tex": DFC_BG, "dst": r, "mod": Color(1, 1, 1, a)})
	return out


## 這條路線的演出起點（譜面秒），照 playlist.revision 快取
func _start_time() -> float:
	var pl := ctx.judge.playlist
	if pl != _pl or pl.revision != _rev:
		_pl = pl
		_rev = pl.revision
		_start = EndShow.start_time(pl)
	return _start


## 四種共用的開場：c0/c1 淡入（呼叫的人自己決定什麼時候換掉）
static func chara_intro(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("chara_cell"):
		return out
	var a := clampf(INTRO_ALPHA[0] * f / 0.5 if f < 0.5 else _at(INTRO_ALPHA, 0, f), 0.0, 1.0)
	if a <= 0.0:
		return out
	out.append(_cell(conf, 0, INTRO_POS[0], a))
	out.append(_cell(conf, 1, INTRO_POS[1], a))
	return out


## 過關：外移 → c0 → c12 → c2 → c8 → c14 定格
static func chara_clear(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("chara_cell"):
		return out
	if f < CLEAR_OUT_FROM:
		return chara_intro(f, conf)
	if f < CLEAR_STEPS[0][0]:
		var u := clampf(f - CLEAR_OUT_FROM - 0.5, 0.0, CLEAR_OUT_LEN) / CLEAR_OUT_LEN
		var lx := CLEAR_OUT_X0 - CLEAR_OUT_DX * (1.0 - (1.0 - u) * (1.0 - u))
		out.append(_cell(conf, 6, Vector2(lx, 276), 1.0))
		out.append(_cell(conf, 7, Vector2(2212.0 - lx, 276), 1.0))
		return out
	var step: Array = CLEAR_STEPS[0]
	for s: Array in CLEAR_STEPS:
		if f >= s[0]:
			step = s
	out.append(_cell(conf, step[1], step[2], 1.0))
	out.append(_cell(conf, step[1] + 1, step[3], 1.0))
	return out


## 失敗：外移 → c4/c5 旋轉落下 → c10/c11 壓扁定格
static func chara_fail(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("chara_cell"):
		return out
	if f < FAIL_OUT_FROM:
		return chara_intro(f, conf)
	var cell: Vector2 = conf["chara_cell"]
	if f < FAIL_TILT_FROM:
		out.append(_cell(conf, 6, Vector2(_at(FAIL_OUT_LX, FAIL_OUT_FROM, f), FAIL_OUT_Y), 1.0))
		out.append(_cell(conf, 7, Vector2(_at(FAIL_OUT_RX, FAIL_OUT_FROM, f), FAIL_OUT_Y), 1.0))
		return out
	if f < FAIL_LAND_FROM:
		var th := deg_to_rad(_at(FAIL_TILT_DEG, FAIL_TILT_FROM, f))
		var lc := Vector2(_at(FAIL_TILT_X, FAIL_TILT_FROM, f), _at(FAIL_TILT_Y, FAIL_TILT_FROM, f))
		var rc := Vector2(FAIL_TILT_XSUM - lc.x, lc.y + FAIL_TILT_RDY)
		var l := _cell(conf, 4, lc - cell / 2.0, 1.0)
		var r := _cell(conf, 5, rc - cell / 2.0, 1.0)
		if th != 0.0:
			l["rot"] = -th  # 左逆時針（畫面 y 朝下，Godot 的正角度是順時針）
			r["rot"] = th
		out.append(l)
		out.append(r)
		return out
	var sy := _at(FAIL_LAND_SY, FAIL_LAND_FROM, f)
	for k in 2:
		var it := _cell(conf, 10 + k, Vector2(FAIL_LAND_X[k], FAIL_LAND_BOTTOM - cell.y), 1.0)
		if sy != 1.0:
			it["dst"] = Rect2(FAIL_LAND_X[k], FAIL_LAND_BOTTOM - cell.y * sy, cell.x, cell.y * sy)
		out.append(it)
	return out


## 過關的字：逐字淡入＋縱向拉伸，τ 1.0 秒閃白一次
static func text_clear(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("text_cell"):
		return out
	var at: Vector2 = conf["text_at"]
	var cell: Vector2 = conf["text_cell"]
	var w := _flash(f / 60.0)
	for k in GLYPH_FROM.size():
		var u: float = f - (GLYPH_FROM[k] + 0.5)
		var a := clampf(u / GLYPH_FADE, 0.0, 1.0)
		if a <= 0.0:
			continue
		var sy := 1.0
		if u < GLYPH_RISE:
			sy = 1.0 + (GLYPH_SY - 1.0) * u / GLYPH_RISE
		elif u < GLYPH_RISE + GLYPH_HOLD:
			sy = GLYPH_SY
		elif u < GLYPH_RISE + GLYPH_HOLD + GLYPH_FALL:
			sy = GLYPH_SY - (GLYPH_SY - 1.0) * (u - GLYPH_RISE - GLYPH_HOLD) / GLYPH_FALL
		var x0: float = GLYPH_CUTS[k]
		var gw: float = GLYPH_CUTS[k + 1] - x0
		var it := {"tex": TEXT, "src": Rect2(x0, cell.y, gw, cell.y),
				"dst": Rect2(at.x + x0, at.y + GLYPH_PIVOT_Y - GLYPH_PIVOT_Y * sy, gw, cell.y * sy)}
		if w > 0.0:
			it["mod"] = Color(w, w, w, a)
			it["fx"] = FxWhite.FX
		else:
			it["mod"] = Color(1, 1, 1, a)
		out.append(it)
	return out


## 失敗的字：五字同步淡入，F+134 起順時針傾斜到 4°
static func text_fail(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("text_cell"):
		return out
	var a := clampf((f - FAIL_TEXT_FROM - 0.5) / (FAIL_TEXT_FULL - FAIL_TEXT_FROM), 0.0, 1.0)
	if a <= 0.0:
		return out
	var at: Vector2 = conf["text_at"]
	var cell: Vector2 = conf["text_cell"]
	var it := {"tex": TEXT, "src": Rect2(Vector2.ZERO, cell), "dst": Rect2(at, cell), "mod": Color(1, 1, 1, a)}
	var th := _at(FAIL_TILT_TEXT_DEG, FAIL_TILT_TEXT_FROM, f)
	if th > 0.0:
		it["rot"] = deg_to_rad(th)
		it["pivot"] = at + FAIL_TILT_PIVOT
	out.append(it)
	return out


## 過關的星星：一輪 7 顆、每 90 幀一輪
static func stars_clear(f: float, conf: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not conf.has("star"):
		return out
	var size: Vector2 = conf["star"]
	for s: Array in STARS:
		var i: float = f - 0.5 - STARS_FROM - s[0]
		if i >= 0.0:
			_star(out, fmod(i, STARS_PERIOD), s[1], size, STAR_SCALE, STAR_ALPHA, STAR_LEN)
	return out


## 四種共用的淡黑：全畫面黑色塊
static func fade(f: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tau := f / 60.0
	if tau < EndShow.FADE_FROM:
		return out
	var a := 1.0
	if tau < EndShow.BLACK_AT:
		var dt := (tau - EndShow.FADE_FROM) * 60.0
		var k: float = FADE_K[-1]
		for j in range(1, FADE_DT.size()):
			if dt < FADE_DT[j]:
				k = lerpf(FADE_K[j - 1], FADE_K[j], (dt - FADE_DT[j - 1]) / float(FADE_DT[j] - FADE_DT[j - 1]))
				break
		a = 1.0 - k
	out.append({"rect": SCREEN, "color": Color(0, 0, 0, a)})
	return out


## 閃白的白度（τ 秒）：三角形，一次
static func _flash(tau: float) -> float:
	var u := tau - FLASH_FROM
	if u <= 0.0 or u >= FLASH_RISE + FLASH_FALL:
		return 0.0
	return u / FLASH_RISE if u < FLASH_RISE else 1.0 - (u - FLASH_RISE) / FLASH_FALL


## 逐幀表 vals 的第 j 筆是 F+(i0+j)（f＝i0＋j＋ph；過關／失敗的表 ph＝0.5，全連 PH_0D、全良 PH_0E），中間線性內插、表外夾住頭尾
static func _at(vals: Array, i0: int, f: float, ph := 0.5) -> float:
	var x := f - ph - i0
	if x <= 0.0:
		return float(vals[0])
	var j := int(floor(x))
	if j >= vals.size() - 1:
		return float(vals[-1])
	return lerpf(float(vals[j]), float(vals[j + 1]), x - j)


## Chara.png 第 n 格畫在左上 pos（1:1）
static func _cell(conf: Dictionary, n: int, pos: Vector2, a: float) -> Dictionary:
	var cell: Vector2 = conf["chara_cell"]
	return {"tex": CHARA, "src": Rect2(Vector2(n % 6, floori(n / 6.0)) * cell, cell), "dst": Rect2(pos, cell), "mod": Color(1, 1, 1, a)}
