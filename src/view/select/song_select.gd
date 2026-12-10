class_name SongSelect
extends Control
## 選曲畫面：曲種層 → 曲名層 → 難度面板。狀態在 SelectModel，捲動在 ListScroll，畫法與點擊判定在 SelectDraw。
## 結構照 ResultScreen：這個 Control（全螢幕，_draw 塗黑＝寬螢幕的黑邊）→ _clip（clip_contents＝1920×1080 遊戲區）→ DrawSurface。
##
## - 每層一個 ListScroll：曲種層的條＝model.box_ids()；曲名層＝「とじる」＋model.song_ids()；難度面板沒有捲動（_taps 只用來分辨點與拖）。
##   _process 每幀 advance 目前那層；**停下時**（SelectAnim.list_at_rest：離整數條 <1px、這一幀移動 <0.5px，不等吸附尾巴 settled；
##   手指按著時要等中間條已展開）把中間那條同步給模型（model.box／model.song），曲種色（背景、角色、面板的大圖）也只在這時換，
##   換色時 skin.release(SelectDraw.big_textures(舊色))——捲動中不讀大圖。
## - 會改清單的模型呼叫（open_box、close_box、back、open_song、close_song、set_filter、set_sort、set_text、clear_conditions、refresh_records）
##   之後呼叫 refresh()：重設捲動的條數與位置、換大圖、重畫。
## - 清單只在有變（捲動位置、層、refresh、訊息、動畫參數包裡 glow_a／alt_ura 以外的鍵、おに⇄裏的有效相）時重建；SelectDraw 只算看得到的條。
## - おに⇄裏交替：畫的時候 p["alt_ura"] 換成「有效相」（_alt_phase）——曲名層中間那首／難度面板的 model.song
##   是 shown_course 兩相不同的歌（有 oni 與 ura、篩選沒指定難度）才跟 SelectAnim 的 alt_ura，其餘（とじる、只有 oni、曲種層）false。
##   開／關難度面板與決定動畫播放中也照 SelectAnim 的時鐘走（2026-12-07：一條 1.5 秒的時鐘穿過這三段，不重設）；
##   進箱／返回曲種層播放中凍結在上次畫的值（這兩段的 alt_ura 固定 false），flip 那一刻歸 false。
##   有效相和上次畫的不同 → 清單與 front 一起重建（第四個難度格是清單項，小牌、大牌是 front 項；每 1.5 秒一次）。
## - 動畫：時間一律 chara_now()。anim（SelectAnim）每幀收「清單停住了沒」與中間索引，
##   anim_params() 是這一幀的參數包：清單一動中間條就收、停下等 select_anim_open_delay 才展開。refresh() 與 setup() 重設成靜止全開（不播動畫）。
##   _clip 底下由下到上 _bg_layer（背景一項，每幀只改捲動位移、不算 build_count）→ _glow_layer（清單裡帶 "glow" 的光暈；脈動只改這一層的
##   modulate.a＝glow_a，不重建）→ _surface → _chara_layer → _front → _ui。
##   展開時刻：這次移動有吸附起點（ListScroll 開始朝整數位置收的那一刻；點相鄰的條＝放開當下）→ max(停住, 起點＋move＋open_delay)，
##   沒有（按著停在整數位置）→ 停住＋open_delay。吸附起點只讀 ListScroll.snap_target() 偵測（_watch_snap），不改捲動行為；按下時清掉、放開時當下記。
##   點擊照按下時畫面上那一幀的展開量 e 判定（_press_e＝_drawn_p["e"]；還在等或正在展開時點中間那條照樣算點到）。
## - 換層動畫：點曲種層中間那箱（model.can_open_box）或曲名層的とじる／back() → 當下出聲（決定動作也在當下）、
##   記待辦 _flip_todo、anim.start(ENTER_BOX／EXIT_BOX)；模型等到 anim.advance() 回 &"flip"（舊內容完全看不到的那一刻）才
##   open_box／back，接著 refresh()（存篩選、換大圖、試聽都跟著這一刻；這個 refresh 不 reset anim）；&"done" 清待辦。
##   一個延遲幀跨過 flip 與 done 時兩個事件依序各處理一次。animating() 期間點擊、拖曳、返回都吃掉不動作，清單每幀重建。
##   同一套接到：點曲名層中間那首（model.can_open_song）→ OPEN_COURSES（清單淡完才 open_song）；難度面板的 back()（↩ 與返回鍵）→
##   CLOSE_COURSES（面板淡完才退一層）。曲名層的 back() 在開始 EXIT_BOX 前先讓清單停在當下的中間（慣性中不再捲）。
## - 觸控：只認 index 0 的 InputEventScreenTouch／ScreenDrag 與滑鼠左鍵（第二根手指：標成已處理、不動作）。先 to_base()；
##   按下落在遊戲區外不處理（拖曳、放開照送給按下時的那個捲動，不然清單卡在拖曳狀態）。
##   放開時 ListScroll.release() 回 true、按下以來（含放開點）離按下點 x 與 y 都沒超過 TAP_SLOP、而且**按下那一刻清單沒有真的在動**
##   （ListScroll.moving()：慣性中、或離吸附目標還超過半條；那一下只是讓它停下吸附）才算點；
##   點的位置用按下時的捲動位置判定（使用者看到的那一幀）。
## - chosen 一個實例只發一次。決定開打：點卡第二下那一刻 _chosen＝true（之後不再收輸入、不再播 BGM）、
##   開打音、試聽停、咚醬開打動作、anim.start(DECIDE)，記下 _decide_args；DECIDE 播完（anim.advance 回 &"done"，一個延遲幀跨過也只一次）
##   才發 chosen。播放中 back() 吃掉（animating()）、AppMain._can_swap 擋住。done 之後參數停在末值（大徽章不透明）：發了 chosen 之後
##   到 AppMain 換掉畫面之間不可以有 refresh()（會 anim.reset 清回去）。
## - 閃白 shader 預熱：前 WARM_FRAMES 幀清單層（_surface）多一筆 1×1、alpha 0 的 FxWhite 項目（不在 _items 裡；plain 不畫），
##   新 shader 第一次畫在手機上會卡（S22+ 142ms），不能等到第一次進箱／開面板的閃爍那一幀才編譯。
##   咚醬換色的 CharaTint 同一段多一筆（咚醬不換色＝tint "" 時不放）：咚醬要載完第一張才畫。
## - 皮膚沒有 Bar/0.png（is_available false）→ plain：色塊＋字，操作相同。字型＝skin.font()（皮膚的 Font/Default.otf，沒有就是 SkinLoader 的系統字型）；skin 是 null 才用 ThemeDB.fallback_font。
##
## 操作介面：_clip → _ui（照 layout.scale_for() 縮放、子節點座標＝1920×1080 基準）底下放
##   右上四個鈕「検索」「絞り込み」「並び替え」「設定」與右下的「曲を追加」（UI_RECTS；COURSES 層隱藏）、條件列＋✕（篩選不是預設或排序不是 name 才出現；
##   ✕＝clear_conditions()＋set_sort("name")：列出的就是會清掉的）、半透明蓋板 _dim、搜尋欄 _field（LineEdit）＋右邊的「OK」（＝Enter）、FilterPanel、SettingsPanel（「設定」鈕開；OK＝applied → Settings.set_values() 只併那四個鍵；選項與步進真的有變才 ka）、
##   ImportPanel（AppMain 呼叫 show_import(view) 開／更新／藏；「曲を追加」鈕只發 import_pressed；面板的選箱／取消／OK 出聲後轉成 import_box_chosen／import_cancel／import_ok；換頁 ka）。
## - **指標只有一條路**：這些內建控制項只用來畫、排版、打字，全部 MOUSE_FILTER_IGNORE、Button 不拿焦點，引擎從不按它們。
##   feed() 在按下那一刻決定這一下歸誰（_press_ui）：面板（篩選、設定或匯入，any_panel_open()）開著 → 面板（modal：底下的清單與所有鈕都點不到）；搜尋欄開著 → 搜尋欄；按在看得到的鈕／條件列上 → 那個控制項；
##   其餘 → 清單（原本的路）。歸控制項的按下不碰清單（不捲、不停）；放開時離按下點沒超過 TAP_SLOP（同條的規則）才算點，
##   照**按下點**動作（_tap_ui）。從清單開始拖到鈕上放開不算按鈕。觸控與滑鼠同一段程式。
## - 鍵盤事件（打字、Enter、Backspace、Esc）不是指標：feed() 回 false，照引擎原路送到有焦點的 LineEdit。
##   Enter（text_submitted）→ model.set_text()、關欄；Esc 被 LineEdit 吃掉、結束編輯（editing_toggled(false)）→ 關欄不套用。
## - back()：換層動畫中、開打之後（_chosen）吃掉；匯入面板看得到 → import_panel.back()（照模式發取消／OK 或不動作，一律回 true）；面板（篩選或設定）開著先關面板（不套用）；搜尋欄開著先關搜尋欄（不改字）；其餘照舊（曲名層播返回動畫）。
##
## 聲音與試聽：子節點 sfx（Sfx，Hit bus，全部 0 dB、皮膚沒有那個檔就不播）與 preview（PreviewPlayer）跟著這個畫面生死。
## - BGM（Sfx.loop，循環）進畫面就播（setup 在進樹之前的話等 _ready）；試聽 started → sfx.stop(BGM)，stopped → BGM 從頭再播（開打之後不播）。
## - 音效（2026-12-07）：進曲種箱＝don（沒有語音）；點曲名開難度面板＝點下去 don，面板開始淡入那一刻（SelectAnim 的
##   select_anim_panel_in_at，點下起 1.2667 秒÷倍率）DecideSong（語音，只在這次點擊開的面板才播；到期時不在難度面板＝不播）；
##   決定開打＝don 與 DecideDifficulty 同一幀。右上的検索／絞り込み／並び替え／設定鈕、面板 OK、搜尋送出＝don；
##   返回（model.back() 有動作、面板不套用就關、搜尋欄不套用就關、×）Cancel；曲種層的 back()（＝關 App）不出聲。
##   捲過一條、難度面板移游標、面板裡的選項與 −／＋（真的有變才算）ka；切換裏 UraFlip。沒動作的點不出聲。
## - 語音（SelectStart、Genre/N、DecideSong）一條聲道：新的開始時停掉還在播的那一句（_voice）；進曲種箱也停（don、ka、Cancel、UraFlip 不受影響）。
##   曲種語音：曲種層「使用者捲動」讓 model.box 換到另一個 bar 1–8 的箱並停下（_sync_cursor）→ 播它的 Genre/<bar>.ogg；
##   _user_scrolled 由 stepped 設、refresh() 清掉 → 還原位置、返回曲種層、換清單、篩選／搜尋造成的游標變動不播。
##   開場語音 SelectStart：AppMain 在「開 App 第一次建畫面」與「從演奏回來建畫面」把 intro_voice 設 true（換清單等其他重建不設）；BGM 開始後 INTRO_DELAY 秒到才播，之前使用者做了決定動作就不播。
##   捲過一條的 ka（ListScroll.stepped）同一幀最多一聲、兩聲至少隔 TICK_GAP（快甩不疊幾十個聲音）。ka 一律走 sfx.play_quiet()：不印「sfx: …」。
## - 開打：preview.cancel()、sfx.stop_all()，DecideDifficulty 用 sfx.play_detached() 掛在**這個畫面的父節點**底下（決定動畫播完 AppMain 就把畫面
##   同步 free，掛在畫面底下的 player 會跟著走、被切掉）；那個 player 只握 stream、播完自己 free，不握畫面也不握 SkinLoader。
## - 試聽跟著「歌」：曲名層看起來停了（沒按著、moving() false）在一首有音檔的歌 → preview.focus(那首的音檔, demostart)；
##   難度面板上的目標＝開著的那首（何時點進來都一樣 focus，同一首不重來）；回曲名層同一首照播。
##   打完回來是曲名層、游標在剛打的那首（SelectModel.refresh_records 把難度面板退回曲名層），照曲名層的規則重新計時。
##   停：清單往別條動（stepped、moving()）、中間是とじる或沒音檔的歌、回曲種層、篩選面板 OK／搜尋送出／× 改了清單、開打。
##   篩選／設定面板或搜尋欄開著時正在播的照播，但不在它們後面開始新的（還沒開播的取消，關掉之後重新計時）。
## - silent（測試、出圖）：sfx 不載不播（log 照記），preview 不讀不播（focus 照記）。
##
## 選曲咚醬與名牌（SelectChara）：_clip 底下由下到上（背景層、光暈層之上）_surface（清單）→ _chara_layer（咚醬 0–1 項）→ _front（清單裡標 "front" 的項目
##   ＝統計牌、自己ベスト牌與 Box 角色圖 → 名牌 → 訊息）→ _ui。_front 只在清單重建時重畫；_chara_layer 只在 chara.pose_key(now) 變了才重畫
##   （咚醬換幀不重建清單、build_count 不加）。setup 不碰包、不讀名牌貼圖、不載動作：之後每幀 load_step() 一步（①名牌 ②loop ③決定 ④開打），
##   ①走完重建一次清單（名牌比清單晚一幀以上出現）；全部走完印
##   `select: chara ready <ms> frames=<n> pack=<bool> decide_pack=<bool> steps=<ms1>/<ms2>/<ms3>/<ms4> preflight=<ms>`（ms 從 setup() 結束起算＝AppMain 印
##   select: ready 的同一刻；steps＝各步自己花的毫秒，跳過的步 0；preflight＝皮膚包來源檢查在背景執行緒花的毫秒（沒有預檢 0）；
##   前綴到 pack= 為止不可改，工具與文件在 grep）。
##   背景預檢：chara.setup() 在 WorkerThreadPool 開皮膚包的來源檢查；畫面被 free（PREDELETE）或重 setup 換掉 chara 時
##   先 chara.wait_preflight()（WorkerThreadPool 的工作一定要有人 wait；工作不握 SkinLoader）。
##   決定動作只掛在使用者操作（_act 的進箱、點曲名開難度面板）：還原層、換清單重建、refresh()、back()、捲動、換難度卡、面板都不觸發。
##   開打動作（10combo，chara.start）只掛在點卡第二下。
##   設定面板 OK 寫檔成功 → chara.set_tint() 立刻換色（下一幀 pose_key 自己會變）；寫檔失敗不動。

signal chosen(song: Dictionary, course: String)
## 匯入：「曲を追加」鈕、匯入面板的三個動作（出聲之後才發；AppMain 接）
signal import_pressed
signal import_box_chosen(dir: String)
signal import_cancel
signal import_ok

const FONT := "Font/Default.otf"
const MESSAGE_SECONDS := 3.0
const MSG_NO_AUDIO := "音源がありません"
const MSG_SAVE_FAILED := "設定を保存できませんでした"
## 操作介面的版面（基準座標）：右上四個鈕、下一行條件列＋✕、搜尋欄（每個可點的東西 ≥ 96 高）
const UI_RECTS := {
	"search": Rect2(1348, 16, 108, 96), "filter": Rect2(1468, 16, 150, 96), "sort": Rect2(1630, 16, 150, 96),
	"settings": Rect2(1792, 16, 108, 96), "row": Rect2(1384, 128, 408, 96), "clear": Rect2(1804, 128, 96, 96),
	"field": Rect2(344, 16, 864, 96), "search_ok": Rect2(1220, 16, 116, 96),
	"import": Rect2(1720, 968, 180, 96),
}
## ✕ 用 ×（U+00D7）：皮膚的 Default.otf 沒有 ✕（U+2715），手機上不一定有後備字型
const UI_LABELS := {"search": "検索", "filter": "絞り込み", "sort": "並び替え", "settings": "設定", "clear": "×", "search_ok": "OK", "import": "曲を追加"}
const UI_FONT := 36
const UI_FONT_MIN := 12
const ROW_FONT := 28
const ROW_FONT_MIN := 20
const FIELD_FONT := 40
const DIM_COLOR := Color(0, 0, 0, 0.5)
## 聲音
const BGM := "Sound/BGM/SongSelect.ogg"
const SE_TICK := "Sound/Taiko/0.Taiko/ka.ogg"
const SE_BUTTON := "Sound/Taiko/0.Taiko/don.ogg"
const SE_DECIDE := "Sound/SongSelect/DecideSong.ogg"
const SE_START := "Sound/SongSelect/DecideDifficulty.ogg"
const SE_INTRO := "Sound/SongSelect/SelectStart.ogg"
const GENRE_VOICE := "Sound/SongSelect/Genre/%d.ogg"
## 曲種語音的 bar 範圍（9–11 是系統箱；0 是未分類）
const GENRE_VOICE_MAX := 8
## 開場語音：BGM 起點 1.17 秒、語音 3.04 秒
const INTRO_DELAY := 1.87
const SE_CANCEL := "Sound/Cancel.ogg"
const SE_FLIP := "Sound/SongSelect/UraFlip.ogg"
const SE := {&"tick": SE_TICK, &"button": SE_BUTTON, &"cancel": SE_CANCEL, &"flip": SE_FLIP}
## 捲動的 ka：同一幀最多一聲，兩聲至少隔這麼久（秒）
const TICK_GAP := 0.05
## 閃白 shader 預熱（先例 FxEndShow.warm）：前這麼多幀清單層多畫一筆看不見的 FxWhite 項目
const WARM_FRAMES := 10

var model: SelectModel = null
var lib: SongLibrary = null
## 這個畫面要播開場語音（AppMain 在第一次建畫面與從演奏回來時設；setup() 前設；預設不播）
var intro_voice := false
## setup 前可以換（測試）；null＝Layout.load_default()
var layout: Layout = null
## 測試縫：非零就當成視窗大小（headless 的視窗不是 2340 寬）
var viewport_override := Vector2.ZERO
## 清單重建過幾次（測試用）
var build_count := 0
## 選曲咚醬與名牌（setup() 建；silent／沒有皮膚時也建，缺素材它自己處理）
var chara: SelectChara = null
## 測試與出圖用的開關：false＝不建咚醬層與前景層的名牌（畫面與加這個功能之前逐像素相同）；setup() 前設
var show_chara := true
## 測試與出圖用：非 NAN 時咚醬與動畫用這個時間（秒），不吃真實時間
var chara_time := NAN
## 動畫時間軸（setup() 建）
var anim: SelectAnim = null
## 出圖用：背景在 setup 那一刻的相位（px）；平常 0。setup() 前設
var bg_phase0 := 0.0

var _skin: SkinLoader = null
var _plain := false
var _font: Font = null
var _genres := ListScroll.new()
var _songs := ListScroll.new()
var _taps := ListScroll.new()
var _surface: DrawSurface = null
var _bg_layer: DrawSurface = null     # 背景一項（每幀只改位移）
var _glow_layer: DrawSurface = null   # 清單裡帶 "glow" 的項（脈動＝這一層的 modulate.a）
var _prev_pos := 0.0                  # 上一幀的捲動位置（SelectAnim.list_at_rest 用）
var _drawn_p := {}                    # 上次重建清單時的參數包
var _snap_t := NAN                    # 這次移動的吸附起點（chara_now；拖曳或慣性中、refresh 後清成 NAN）
var _snap_to := NAN                   # 那次吸附的目標索引（目標換了＝新的起點）
var _flip_todo := {}                  # 換層動畫翻的那一刻要做的：{"do": "open_box", "box": b}／{"do": "open_song", "song": sid}／{"do": "back"}；沒有＝{}
var _flipping := false                # 正在處理 &"flip"：這時的 refresh() 不 reset anim
var _panel_cue_t := NAN               # 使用者點曲名開難度面板：面板開始淡入（播 DecideSong）的時刻；沒有＝NAN
var _intro_t := NAN                   # 開場語音要播的時刻；沒有（已播、取消、不播）＝NAN
var _user_scrolled := false           # 曲種層的捲動是使用者動的（stepped）而且還沒交給模型；refresh() 清掉
var _decide_args := []                # 決定開打：DECIDE 播完要發的 chosen 參數 [song, course]；沒有＝[]
var _alt_drawn := false               # 上次畫的おに⇄裏有效相（_alt_phase）
var _chara_layer: DrawSurface = null   # 咚醬那 0–1 項（pose_key 變了才重畫）
var _front: DrawSurface = null         # 清單的 front 項 → 名牌 → 訊息（清單重建時才重畫）
var _chara_key := "-"                  # _chara_layer 上次畫的 pose_key（"-"＝還沒畫過：換皮膚重 setup 時 "" 也要清掉舊圖）
var _setup_ms := 0
var _clip: Control = null
var _items: Array[Dictionary] = []
var _dirty := true
var _drawn_pos := NAN
var _drawn_layer := -1
var _press: ListScroll = null   # 按下時那一層的捲動；null＝沒在按
var _press_stops := false       # 按下那一刻清單真的在動（ListScroll.moving()）→ 這一下只停
var _press_moved := 0.0         # 這次按下以來離按下點最遠多少（基準座標，x 與 y 都算）
var _press_at := Vector2.ZERO   # 按下的基準座標
var _press_pos := 0.0           # 按下時的捲動位置
var _press_e := 1.0             # 按下那一刻中間條的展開量（點擊判定用）
var _badge := ""                # 目前握著的難度大徽章路徑（只有難度面板握一張；"" ＝沒握）
var _big := -1                  # 目前握著大圖的曲種色；-1＝還沒載
var _msg := ""
var _msg_left := 0.0
var _chosen := false
var _synced_pos := NAN          # 上次把游標交給模型時的捲動位置（沒動就不再對一次）
var _refreshed_layer := -1      # 上次 refresh 時的層與箱：同一層同一箱、停在とじる的話 refresh 不把它拉回某首歌
var _refreshed_box := -1
## 篩選／排序面板（setup 後才有）
var panel: FilterPanel = null
## 設定面板（setup 後才有）：太鼓・キャラクター・判定数・遅延調整。值存在設定檔，SongSelect 只負責開、存
var settings_panel: SettingsPanel = null
var import_panel: ImportPanel = null
var _ui: Control = null
var _dim: ColorRect = null
var _ctrls: Dictionary = {}     # UI_RECTS 的鍵 → 控制項（Button／Label／LineEdit）
var _field: LineEdit = null
var _search_open := false
var _panel_tex_loaded := false
var _settings_tex_loaded := false
var _import_tex_loaded := false
var _press_ui := false          # 這次按下歸操作介面（面板、搜尋欄、鈕）：不碰清單
var _row_src := ""              # 條件列上次排版的字（同一串不重排：捲動中每幀都會經過 _sync_controls）
## 音效（測試看 sfx.log）與試聽（setup 後才有）
var sfx: Sfx = null
var preview: PreviewPlayer = null
var _bgm_pending := false       # setup 在進樹之前：BGM 等 _ready 再播
var _clock := 0.0               # _process 累計的秒數（捲動 ka 的間隔用）
var _frame_no := 0
var _tick_frame := -1
var _tick_at := -INF


static func is_available(skin: SkinLoader) -> bool:
	return skin != null and skin.texture(SelectDraw.DIR + "Bar/0.png") != null


## 螢幕座標 → 1920×1080 基準座標
static func to_base(l: Layout, viewport: Vector2, screen_pos: Vector2) -> Vector2:
	return l.transform_for(viewport).affine_inverse() * screen_pos


## 畫面被 free：咚醬的背景預檢還在跑就等它做完（WorkerThreadPool 的工作一定要有人 wait）
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and chara != null:
		chara.wait_preflight()


## silent ＝ 不載不播任何聲音（測試、出圖；log 與試聽的 focus 照記）
func setup(m: SelectModel, l: SongLibrary, skin: SkinLoader, silent := false) -> void:
	if sfx == null:
		sfx = Sfx.new()
		add_child(sfx)
		preview = PreviewPlayer.new()
		add_child(preview)
		preview.started.connect(_on_preview_started)
		preview.stopped.connect(_on_preview_stopped)
		_genres.stepped.connect(_on_stepped.bind(_genres))
		_songs.stepped.connect(_on_stepped.bind(_songs))
	_chosen = true   # 下面 cancel 發的 stopped 不播 BGM
	preview.cancel()
	preview.silent = silent
	sfx.setup(skin, silent)
	if not silent:
		sfx.preload_streams(PackedStringArray([BGM, SE_TICK, SE_BUTTON, SE_DECIDE, SE_START, SE_CANCEL, SE_FLIP]))
		sfx.loop(BGM)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	model = m
	lib = l
	_skin = skin
	_plain = not is_available(skin)
	_font = skin.font(FONT) if skin != null else null
	if _font == null:
		_font = ThemeDB.fallback_font
	_chosen = false
	_press = null
	if layout == null:
		layout = Layout.load_default()
	if _surface == null:
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_clip)
		_bg_layer = DrawSurface.new()
		_clip.add_child(_bg_layer)
		_glow_layer = DrawSurface.new()
		_clip.add_child(_glow_layer)
		_surface = DrawSurface.new()
		_clip.add_child(_surface)
		_chara_layer = DrawSurface.new()
		_clip.add_child(_chara_layer)
		_front = DrawSurface.new()
		_clip.add_child(_front)
		_build_ui()
		resized.connect(_fit)
	_bg_layer.setup(skin, layout)
	_glow_layer.setup(skin, layout)
	_surface.setup(skin, layout)
	_chara_layer.setup(skin, layout)
	_front.setup(skin, layout)
	if chara != null:
		chara.wait_preflight()   # 舊的 chara 要被換掉：它的預檢工作先等完
	chara = null
	if show_chara:
		chara = SelectChara.new()
		chara.setup(skin, CharaTint.fx_from_settings())
	_chara_key = "-"
	_chara_layer.show_list([])   # 同一個節點重新 setup 而 show_chara 變成 false 時，update_chara 不再碰這層
	_ui.theme = FilterPanel.make_theme(_font)
	_fit_labels()
	_row_src = ""
	panel.setup(_font)
	settings_panel.setup(_font)
	_panel_tex_loaded = false
	_settings_tex_loaded = false
	import_panel.setup(_font)
	_import_tex_loaded = false
	_search_open = false
	_press_ui = false
	_field.visible = false
	anim = SelectAnim.from_layout(layout)
	_flip_todo = {}
	_decide_args = []
	_panel_cue_t = NAN
	_intro_t = NAN
	_user_scrolled = false
	anim.start_bg(chara_now(), bg_phase0)
	_fit()
	refresh()   # 裡面 anim.reset、畫背景（出圖的靜態 state 不跑 _process）
	update_chara(false)
	_setup_ms = Time.get_ticks_msec()
	if is_inside_tree():
		_start_bgm()
	else:
		_bgm_pending = true


func _ready() -> void:
	if _bgm_pending:
		_start_bgm()


func _start_bgm() -> void:
	_bgm_pending = false
	sfx.play(BGM, 0.0)
	if intro_voice:
		_intro_t = chara_now() + INTRO_DELAY


## 模型的清單變了之後：捲動的條數與位置照模型重設、換大圖、重畫
func refresh() -> void:
	var ids := model.box_ids()
	_genres.reset(ids.size(), maxi(ids.find(model.box), 0))
	if model.layer != SelectModel.Layer.GENRES:
		var sids := model.song_ids()
		# 使用者停在とじる（同一層同一箱）就留在とじる：模型沒辦法記「とじる」（set_filter 等會把 song -1 補成第一首），所以由這裡記
		var keep_close := model.layer == SelectModel.Layer.SONGS and _refreshed_layer == SelectModel.Layer.SONGS \
			and _refreshed_box == model.box and _songs.count > 0 and _songs.center() == 0
		_songs.reset(sids.size() + 1, 0 if keep_close else sids.find(model.song) + 1)  # 沒有游標（-1 或不在清單）＝とじる
	_refreshed_layer = int(model.layer)
	_refreshed_box = model.box
	_taps.reset(0, 0)
	_press = null
	_press_ui = false
	_synced_pos = NAN
	_user_scrolled = false   # 清單重設之後游標的變動不是使用者捲的（曲種語音不播）
	if not _flipping and not animating():
		anim.reset(chara_now())   # 不啟動動畫：直接是靜止全開。翻模型那一刻與動畫中不 reset（相位、進行中的段要留著）
	_prev_pos = current_scroll().pos
	_snap_t = NAN
	_snap_to = NAN
	_update_big()
	_dirty = true
	_redraw_if_changed()
	_update_layers(chara_now())
	queue_redraw()
	_update_preview()


## 返回：換層動畫中吃掉（回 true、什麼都不做）；面板開著先關面板、搜尋欄開著先關搜尋欄；曲名層、難度面板 → 播返回動畫（模型在 flip 那一刻才退）；
## 曲種層再退回 false（交給呼叫端）
func back() -> bool:
	if animating():
		return true   # 換層中：吃掉、什麼都不做（不交給 AppMain 關 App）
	if _chosen:
		return true   # 開打了（決定動畫播完、畫面還沒被換掉）：吃掉、不出聲、不退層
	if import_panel != null and import_panel.visible:
		import_panel.back()
		return true
	if panel != null and panel.visible:
		panel.dismiss()
		return true
	if settings_panel != null and settings_panel.visible:
		settings_panel.dismiss()
		return true
	if _search_open:
		_close_search()
		return true
	match model.layer:
		SelectModel.Layer.SONGS:
			_sfx(&"cancel")
			# 慣性中按返回：先讓清單停在當下的中間，返回動畫期間才不會繼續捲（ka、中間條一直換）
			_songs.reset(_songs.count, _songs.center())
			_prev_pos = _songs.pos
			_snap_t = NAN
			_snap_to = NAN
			_start_anim(SelectAnim.Kind.EXIT_BOX, {"do": "back"})   # 模型在 flip 那一刻才退
			return true
		SelectModel.Layer.COURSES:
			_sfx(&"cancel")
			_start_anim(SelectAnim.Kind.CLOSE_COURSES, {"do": "back"})   # 面板淡完那一刻才退
			return true
	return false


func show_message(text: String) -> void:
	_msg = text
	_msg_left = MESSAGE_SECONDS
	_dirty = true
	_redraw_if_changed()


## 目前這一層的捲動（難度面板是只用來分辨點的那個）
func current_scroll() -> ListScroll:
	match model.layer:
		SelectModel.Layer.GENRES:
			return _genres
		SelectModel.Layer.SONGS:
			return _songs
	return _taps


## 開篩選／排序面板。focus 傳給 FilterPanel.open()：「並び替え」開的（"sort"）把並び替え的標題轉紅；"filter" 沒有對應的標題、不強調
func open_panel(focus := "filter") -> void:
	if not _panel_tex_loaded:
		_panel_tex_loaded = true
		panel.set_background(_skin.texture(FilterPanel.TEX) if _skin != null else null)
	panel.open(model.filter, model.sort, focus)
	_sync_controls()


## 開設定面板：顯示設定檔現在的值（面板自己不讀檔）
func open_settings() -> void:
	if not _settings_tex_loaded:
		_settings_tex_loaded = true
		settings_panel.set_background(_skin.texture(FilterPanel.TEX) if _skin != null else null)
	settings_panel.open(Settings.load_default().values)
	_sync_controls()


## 轉交匯入面板的 view（形狀見 ImportPanel；{} 藏起來）。第一次顯示時才載底圖（同設定面板）
func show_import(view: Dictionary) -> void:
	if not _import_tex_loaded:
		_import_tex_loaded = true
		import_panel.set_background(_skin.texture(FilterPanel.TEX) if _skin != null else null)
	import_panel.show_view(view)
	_sync_controls()


## 篩選、設定或匯入面板看得到
func any_panel_open() -> bool:
	return (panel != null and panel.visible) or (settings_panel != null and settings_panel.visible) \
			or (import_panel != null and import_panel.visible)


## 開搜尋欄：帶出目前的搜尋字、拿焦點進入編輯（手機上叫出鍵盤）
func open_search() -> void:
	if _search_open:
		return
	_search_open = true
	_field.text = model.filter["text"]
	_field.caret_column = _field.text.length()
	_field.visible = true
	_focus_field()
	_sync_controls()


func search_open() -> bool:
	return _search_open


## 目前顯示中的訊息（show_message 的；顯示時間到了是 ""）
func message() -> String:
	return _msg


## 有手指（或左鍵）按著：清單或操作介面
func pressing() -> bool:
	return _press != null or _press_ui


func search_field() -> LineEdit:
	return _field


## 操作介面某個控制項在基準座標的範圍（UI_RECTS 的鍵）
func control_rect(key: String) -> Rect2:
	var c: Control = _ctrls[key]
	return Rect2(c.position, c.size)


## 操作介面的控制項本身（測試看它實際畫在哪）
func control_node(key: String) -> Control:
	return _ctrls[key]


func control_visible(key: String) -> bool:
	return _ctrls[key].visible


## 條件列目前的字（換行還原成空白）
func condition_text() -> String:
	return String(_ctrls["row"].text).replace("\n", " ")


## 目前畫的清單（測試用；唯讀）
func current_items() -> Array[Dictionary]:
	return _items


## 這一幀的參數包（_process 與出圖都用它；＝anim.params(chara_now())）
func anim_params() -> Dictionary:
	return anim.params(chara_now()) if anim != null else SelectAnim.REST.duplicate()


## 換層或決定的動畫在播（＝anim.busy()）：這段期間點擊、拖曳、返回都不處理
func animating() -> bool:
	return anim != null and anim.busy()


func _process(delta: float) -> void:
	if model == null:
		return
	_frame_no += 1
	if _frame_no == WARM_FRAMES:
		_dirty = true   # 預熱結束：重建一次把預熱項拿掉（閒置時不會自己重建）
	_clock += delta
	var now := chara_now()
	for ev in anim.advance(now):   # 先於捲動：翻了之後 current_scroll() 是新的那層
		if ev == &"flip":
			_flip()
		elif ev == &"done":
			_flip_todo = {}
			if not _decide_args.is_empty():   # 決定開打播完：發 chosen（advance 的 done 每段只回一次）
				var args := _decide_args
				_decide_args = []
				chosen.emit(args[0], args[1])
	if not is_nan(_panel_cue_t) and now >= _panel_cue_t:   # 難度面板開始淡入
		_panel_cue_t = NAN
		if model.layer == SelectModel.Layer.COURSES and not _chosen:
			_voice(SE_DECIDE)
	if not is_nan(_intro_t) and now >= _intro_t:
		_intro_t = NAN
		_voice(SE_INTRO)
	if animating():
		_dirty = true   # 換層中每幀重建
	var s := current_scroll()
	s.advance(delta)
	_watch_snap(s, now)
	var at_rest := SelectAnim.list_at_rest(s.pos, _prev_pos)
	anim.list_update(now, at_rest, s.center(), _snap_t)
	_prev_pos = s.pos
	var p := anim.params(now)
	if _list_params_changed(p) or _alt_phase(p) != _alt_drawn:
		_dirty = true
	if _msg_left > 0.0:
		_msg_left -= minf(delta, ListScroll.MAX_DELTA)   # 卡頓的一幀（載咚醬動作等）不吃掉訊息的顯示時間
		if _msg_left <= 0.0:
			_msg = ""
			_dirty = true
	# 停住（list_at_rest）就同步，不等彈簧尾巴 settled：展開時 Box 角色圖與背景色已是中間那一箱。
	# 手指按著時只在身體已經展開（e＞0）才同步：慢慢拖過某條的那幾幀不換游標、不讀大圖
	if (s.settled() or (at_rest and (_press != s or float(p["e"]) > 0.0))) and (s.pos != _synced_pos or _dirty):
		_synced_pos = s.pos
		_sync_cursor()
	if preview != null:
		preview.advance(delta)
		_update_preview()
	_redraw_if_changed()
	_update_layers(now)
	update_chara()


## 吸附起點：ListScroll 進入吸附（或換了吸附目標）的那一刻記下；拖曳、慣性中清掉（那次移動還沒有起點）；停住後留著給 list_update 用
func _watch_snap(s: ListScroll, now: float) -> void:
	var t := s.snap_target()
	if is_nan(t):
		if not s.settled():
			_snap_t = NAN
			_snap_to = NAN
	elif t != _snap_to:
		_snap_t = now
		_snap_to = t


## 參數包裡會改清單的鍵（glow_a 只改光暈層透明度；alt_ura 另看有效相 _alt_phase）和上次重建時不同
func _list_params_changed(p: Dictionary) -> bool:
	for k: String in p:
		if k != "glow_a" and k != "alt_ura" and p[k] != _drawn_p.get(k):
			return true
	return false


## おに⇄裏的有效相（檔頭）：曲名層中間那首／難度面板的 model.song 是 shown_course 兩相不同的歌 → p["alt_ura"]；
## 進箱／返回曲種層播放中＝上次畫的值；其餘 false
func _alt_phase(p: Dictionary) -> bool:
	var k := anim.kind()
	if k == SelectAnim.Kind.ENTER_BOX or k == SelectAnim.Kind.EXIT_BOX:
		return _alt_drawn
	var sid := model.song
	if model.layer == SelectModel.Layer.SONGS:
		var c := _songs.center()
		var sids := model.song_ids()
		if c < 1 or c > sids.size():
			return false   # とじる
		sid = sids[c - 1]
	elif model.layer != SelectModel.Layer.COURSES or sid < 0:
		return false
	if SelectDraw.shown_course(model, sid, true) == SelectDraw.shown_course(model, sid, false):
		return false
	return bool(p["alt_ura"])


## 背景層（一項，只改捲動位移）與光暈層的透明度：每幀，不重建清單、不算 build_count
func _update_layers(now: float) -> void:
	if _bg_layer == null:
		return
	_glow_layer.modulate.a = float(anim.params(now)["glow_a"])
	_bg_layer.show_list(SelectDraw.background_items(_big, _plain, anim.bg_offset(now)))


## 試聽跟著曲名層停住的那首歌（檔頭「聲音與試聽」）
func _update_preview() -> void:
	if _chosen or preview == null or model == null:
		return
	match model.layer:
		SelectModel.Layer.GENRES:
			preview.cancel()
		SelectModel.Layer.COURSES:
			# 難度面板上的目標＝開著的那首（同一首 focus 不重來；何時點進來都一樣）
			if model.song < 0:
				preview.cancel()
			else:
				_focus_song(lib.songs[model.song])
		SelectModel.Layer.SONGS:
			# 面板／搜尋欄開著、返回曲種層的動畫中（翻的那一刻模型就離開曲名層，現在開始的試聽一定被 cancel）：不開始新的、在播的照播。
			# 只擋 EXIT_BOX：進箱（ENTER_BOX）動畫期間模型還在曲種層，翻了之後才有曲名層；開難度面板（OPEN_COURSES）翻了仍是同一首歌的試聽；
			# 返回曲名層（CLOSE_COURSES）翻了就是要聽的那首
			if any_panel_open() or _search_open or anim.kind() == SelectAnim.Kind.EXIT_BOX:
				if not preview.is_playing():
					preview.cancel()
				return
			if _songs.moving():
				preview.cancel()
				return
			if _press == _songs:
				return   # 手指按著：不開始新的（正在播的照播；換條由 stepped 停）
			# 看起來停了（沒按著、moving() false＝離目標不到半條、中間那條不會再換）就開始數 DWELL，不等彈簧尾巴 settled
			var c := _songs.center()
			var sids := model.song_ids()
			if c < 1 or c > sids.size():
				preview.cancel()
				return
			_focus_song(lib.songs[sids[c - 1]])


## 有音檔 → focus 那首（同一個路徑不重來）；沒有 → cancel
func _focus_song(song: Dictionary) -> void:
	if not song.get("has_audio", false):
		preview.cancel()
		return
	preview.focus(lib.abs_path(song).get_base_dir().path_join(song["wave"]), float(song.get("demostart", 0.0)))


func _on_preview_started() -> void:
	sfx.stop(BGM)


func _on_preview_stopped() -> void:
	if not _chosen:
		sfx.play(BGM, 0.0)


## 中間那條換了（目前這層的捲動）：曲名層先停試聽；ka 同一幀最多一聲、隔至少 TICK_GAP
func _on_stepped(_index: int, scroll: ListScroll) -> void:
	if model == null or scroll != current_scroll():
		return
	if scroll == _genres:
		_user_scrolled = true
	if scroll == _songs and preview != null:
		preview.cancel()
	if _frame_no == _tick_frame or _clock - _tick_at < TICK_GAP:
		return
	_tick_frame = _frame_no
	_tick_at = _clock
	_sfx(&"tick")


## 停住（list_at_rest 或 settled）時把中間那條交給模型
func _sync_cursor() -> void:
	match model.layer:
		SelectModel.Layer.GENRES:
			var c := _genres.center()
			if c >= 0:
				var b: int = model.box_ids()[c]
				if model.box != b:
					model.box = b
					_dirty = true
					if _user_scrolled:
						_genre_voice(b)
			_user_scrolled = false
		SelectModel.Layer.SONGS:
			var c := _songs.center()
			if c >= 1:
				var sid: int = model.song_ids()[c - 1]
				if model.song != sid:
					model.song = sid
					_dirty = true
	_update_big()


## 曲種色換了：放掉舊色的三張大圖（同色不動）
func _update_big() -> void:
	var nb := SelectDraw.current_bar(model, lib)
	if nb == _big:
		return
	if _big >= 0 and _skin != null:
		_skin.release(SelectDraw.big_textures(_big))
	_big = nb
	_dirty = true


## 難度大徽章（五張 600×1200）只握目前難度那一張：清單重建後，難度面板上的目標路徑和握著的不同就放掉舊的
func _update_badge() -> void:
	var want := ""
	if model.layer == SelectModel.Layer.COURSES and model.song >= 0 and not _plain:
		want = SelectDraw.badge_texture(model.course)
	if want == _badge:
		return
	if _badge != "" and _skin != null:
		_skin.release([_badge])
	_badge = want


func _redraw_if_changed() -> void:
	if _surface == null:
		return
	var pos := current_scroll().pos
	if not _dirty and pos == _drawn_pos and int(model.layer) == _drawn_layer:
		return
	_dirty = false
	_drawn_pos = pos
	_drawn_layer = int(model.layer)
	var p := anim_params()
	p["alt_ura"] = _alt_phase(p)   # SelectDraw 讀的是有效相
	_alt_drawn = p["alt_ura"]
	_drawn_p = p
	match model.layer:
		SelectModel.Layer.GENRES:
			_items = SelectDraw.genre_items(model, lib, pos, layout, _font, _plain, p)
		SelectModel.Layer.SONGS:
			_items = SelectDraw.song_items(model, lib, pos, layout, _font, _plain, p)
		_:
			_items = SelectDraw.course_items(model, lib, layout, _font, _plain, p)
	var glow: Array[Dictionary] = []
	var back: Array[Dictionary] = []
	var front: Array[Dictionary] = []
	if not _plain and _frame_no < WARM_FRAMES:
		# 兩處閃白（黃框、選中卡黃底）都是清單層的一般貼圖項 → 一筆就預熱到同一個 shader。不給 src、不進 _items（同 FxEndShow.warm）
		back.append({"tex": SelectDraw.DIR + "Bar/0.png", "dst": Rect2(0, 0, 1, 1), "mod": Color(1, 1, 1, 0), "fx": FxWhite.FX})
		if chara != null and chara.tint() != "":
			back.append({"tex": SelectDraw.DIR + "Bar/0.png", "dst": Rect2(0, 0, 1, 1), "mod": Color(1, 1, 1, 0), "fx": chara.tint()})
	for it in _items:
		if it.get("glow", false):
			glow.append(it)
		else:
			(front if it.get("front", false) else back).append(it)
	if chara != null:
		front.append_array(chara.plate_items())
	if _msg != "":
		var msg := SelectDraw.message_items(_font, _msg)
		_items.append_array(msg)
		front.append_array(msg)
	build_count += 1
	_glow_layer.show_list(glow)
	_surface.show_list(back)
	_front.show_list(front)
	_update_badge()
	_sync_controls()


## 咚醬的時間（秒）：chara_time（測試、出圖）或真實時間
func chara_now() -> float:
	return chara_time if not is_nan(chara_time) else Time.get_ticks_msec() / 1000.0


## 咚醬：load＝true 時還沒走完就走一步（_process 每幀一次；出圖工具自己呼叫到 loaded()）；畫的那一張換了才重畫 _chara_layer
func update_chara(load := true) -> void:
	if chara == null or _chara_layer == null:
		return
	if load and not chara.loaded():
		var had_plate := chara.plate_ready()
		var done := chara.load_step()
		if not had_plate and chara.plate_ready():
			_dirty = true   # 名牌在前景層：重建一次
			_redraw_if_changed()
		if done:
			print("select: chara ready %d frames=%d pack=%s decide_pack=%s steps=%s preflight=%d" % [Time.get_ticks_msec() - _setup_ms, chara.frames(),
				_skin != null and _skin.has_group_pack(SelectChara.GROUP), chara.decide_pack(), "/".join(chara.step_ms()), chara.preflight_ms()])
	var now := chara_now()
	var key := chara.pose_key(now)
	if key == _chara_key:
		return
	_chara_key = key
	_chara_layer.show_list(chara.chara_items(now))


func _input(event: InputEvent) -> void:
	if feed(event):
		get_viewport().set_input_as_handled()


## 處理一個輸入事件；是這個畫面管的（觸控、滑鼠左鍵）就回 true
func feed(event: InputEvent) -> bool:
	var kind := ""
	var at := Vector2.ZERO
	if event is InputEventScreenTouch:
		if event.index != 0:
			return true
		kind = "press" if event.pressed else "release"
		at = event.position
	elif event is InputEventScreenDrag:
		if event.index != 0:
			return true
		kind = "drag"
		at = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		kind = "press" if event.pressed else "release"
		at = event.position
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		kind = "drag"
		at = event.position
	else:
		return false
	if _chosen or model == null or animating():
		return true   # 換層中：吃掉不動作（指標路徑開始動畫的那一下已經放開，_press 是 null；返回鍵路徑可能還按著，由 flip 時的 refresh 收掉）
	var p := to_base(layout, _vp(), at)
	match kind:
		"press":
			if not _inside(p):
				return true
			if _ui_owns(p):
				_press_ui = true
				_press = null
				_press_at = p
				_press_moved = 0.0
				return true
			var s := current_scroll()
			_press_stops = s.moving()  # 要在 press() 之前讀：press 會把它設成拖曳中
			_press_moved = 0.0
			_press = s
			_press_at = p
			_press_pos = s.pos
			_press_e = float(_drawn_p.get("e", 1.0))   # 按下時畫面上那一幀的展開量（點到的是看到的；還在等或正在展開時點中間那條照樣算點到）
			_snap_t = NAN   # 按下＝這次移動還沒有吸附起點（同一幀按下又放開、吸回同一條時不可沿用舊的起點）
			_snap_to = NAN
			s.press(p.y)
		"drag":
			if _press_ui:
				_press_moved = maxf(_press_moved, p.distance_to(_press_at))
			elif _press != null:
				_press_moved = maxf(_press_moved, p.distance_to(_press_at))
				_press.drag(p.y)
		"release":
			var canceled := event.is_canceled()  # 系統取消的觸控（來電、手勢）：只結束這一下，不算點、不出聲
			if _press_ui:
				_press_ui = false
				_press_moved = maxf(_press_moved, p.distance_to(_press_at))
				if _press_moved < ListScroll.TAP_SLOP and not canceled:
					_tap_ui(_press_at)
				return true
			if _press == null:
				return true
			var s := _press
			_press = null
			_press_moved = maxf(_press_moved, p.distance_to(_press_at))
			var tap := s.release() and _press_moved < ListScroll.TAP_SLOP and not canceled  # 橫向拖也不算點（ListScroll 只看 y）
			_dirty = true
			if tap and not _press_stops and s == current_scroll():
				_act(SelectDraw.hit(model, _press_pos, layout, _press_at, _press_e))
			_watch_snap(current_scroll(), chara_now())   # 放開就開始吸附（點相鄰的條、拖完放手）：起點＝放開當下
			_redraw_if_changed()
	return true


func _act(h: Dictionary) -> void:
	match h["kind"]:
		"center":
			if model.layer == SelectModel.Layer.GENRES:
				var b: int = model.box_ids()[h["index"]]
				if model.can_open_box(b):
					_sfx(&"button")
					_stop_voices()
					_decide()
					_start_anim(SelectAnim.Kind.ENTER_BOX, {"do": "open_box", "box": b})   # 模型在 flip 那一刻才開
				elif model.box_count(b) == 0:
					show_message(SelectDraw.MSG_EMPTY_LIST)
			else:
				var sid: int = model.song_ids()[int(h["index"]) - 1]
				if model.can_open_song(sid):
					_sfx(&"button")
					_decide()
					if _start_anim(SelectAnim.Kind.OPEN_COURSES, {"do": "open_song", "song": sid}):   # 模型在 flip 那一刻才開
						_panel_cue_t = chara_now() + anim.secs("select_anim_panel_in_at")   # 面板開始淡入的時刻（隨倍率）：DecideSong
				else:
					show_message(MSG_NO_AUDIO)
		"bar":
			current_scroll().scroll_to(h["index"])
		"close", "back":
			back()
		"card":
			var before := model.course
			if model.tap_course(h["course"]):
				_chosen = true
				_intro_t = NAN
				_panel_cue_t = NAN
				preview.cancel()
				sfx.stop_all()
				sfx.play_detached(SE_BUTTON, 0.0, get_parent())   # 畫面播完決定動畫就被 free：兩個都掛在外面（檔頭）；同一幀送出
				sfx.play_detached(SE_START, 0.0, get_parent())
				if chara != null:
					chara.start(chara_now(), anim.secs("select_anim_start_motion"))
				_decide_args = [lib.songs[model.song], h["course"]]
				_start_anim(SelectAnim.Kind.DECIDE, {})   # 播完（&"done"）才發 chosen
			elif model.course != before:
				_sfx(&"tick")
			_dirty = true
		"flip":
			if model.can_flip():
				model.flip()
				_sfx(&"flip")
			_dirty = true


## 使用者那一下操作進箱／開難度面板：咚醬播決定動作（播到一半再觸發＝從第 0 格重播）
func _decide() -> void:
	_intro_t = NAN   # 使用者已經做了決定動作：開場語音這次不播
	if chara != null:
		chara.state.decide(chara_now())


## 開始換層動畫：todo＝flip 那一刻要做的（_flip）
func _start_anim(kind: SelectAnim.Kind, todo: Dictionary) -> bool:
	if not anim.start(kind, chara_now()):
		return false
	_flip_todo = todo
	_dirty = true
	_redraw_if_changed()
	return true


## 換層動畫翻的那一刻：照待辦翻模型，refresh（不 reset anim）
func _flip() -> void:
	match _flip_todo.get("do", ""):
		"open_box":
			model.open_box(int(_flip_todo["box"]))
		"open_song":
			model.open_song(int(_flip_todo["song"]))
		"back":
			model.back()
	var k := anim.kind()
	if k == SelectAnim.Kind.ENTER_BOX or k == SelectAnim.Kind.EXIT_BOX:
		_alt_drawn = false   # 進出箱：翻進曲種層＝false；翻進曲名層時這段的 alt_ura 也是 false。開／關面板不歸零（交替照時鐘走）
	_flipping = true
	refresh()
	_flipping = false


## 按下點歸操作介面嗎：面板或搜尋欄開著時整個畫面都歸它（點外面＝關）；否則看得到的鈕與條件列
func _ui_owns(p: Vector2) -> bool:
	if any_panel_open() or _search_open:
		return true
	for key: String in ["search", "filter", "sort", "settings", "clear", "row", "import"]:
		if _ctrls[key].visible and control_rect(key).has_point(p):
			return true
	return false


## 一次「點」落在操作介面（p＝按下點，基準座標）
func _tap_ui(p: Vector2) -> void:
	if import_panel.visible:
		var page := import_panel.page()
		import_panel.tap_at(p)   # 選箱／取消／OK 由三個訊號出聲
		if import_panel.visible and import_panel.page() != page:
			_sfx(&"tick")
		return
	if panel.visible:
		var before := _panel_state()
		panel.tap_at(p)
		if panel.visible and _panel_state() != before:
			_sfx(&"tick")   # 選項、−／＋：真的有變才出聲（OK、關面板由 applied／closed 出聲）
		return
	if settings_panel.visible:
		var before := settings_panel.result()
		settings_panel.tap_at(p)
		if settings_panel.visible and settings_panel.result() != before:
			_sfx(&"tick")   # 選項、步進：真的有變才出聲（OK、關面板由 applied／closed 出聲）
		return
	if _search_open:
		if control_rect("field").has_point(p):
			_focus_field()
		elif control_rect("search_ok").has_point(p):
			_on_search_submitted(_field.text)
		else:
			_close_search()
		return
	for key: String in ["search", "filter", "sort", "settings", "clear", "import"]:
		if _ctrls[key].visible and control_rect(key).has_point(p):
			_on_button(key)
			return


func _on_button(key: String) -> void:
	_sfx(&"cancel" if key == "clear" else &"button")
	match key:
		"search":
			open_search()
		"filter", "sort":
			open_panel(key)
		"settings":
			open_settings()
		"import":
			import_pressed.emit()
		"clear":
			preview.cancel()
			var ok := model.clear_conditions()
			ok = model.set_sort("name") and ok   # 兩個都要叫，不能短路
			refresh()
			if not ok:
				_report_save_failed("clear")


func _on_panel_applied(f: Dictionary, s: String) -> void:
	preview.cancel()
	var ok := model.set_filter(f)
	ok = model.set_sort(s) and ok   # 兩個都要叫，不能短路
	if ok:
		_sfx(&"button")
	else:
		_sfx(&"cancel")
	refresh()
	if not ok:
		_report_save_failed("filter")


## 條件存檔失敗（設定檔那邊已留一則 push_warning）：照設定面板的做法印 log＋訊息；這一次執行期間條件照樣生效
func _report_save_failed(what: String) -> void:
	print("select: %s save failed" % what)
	show_message(MSG_SAVE_FAILED)


func _on_panel_closed() -> void:
	_sfx(&"cancel")
	_sync_controls()


func _on_settings_applied(values: Dictionary) -> void:
	if Settings.load_default().set_values(values):
		_sfx(&"button")
		print("settings: saved " + Settings.summary(values))
		if chara != null:
			chara.set_tint(CharaTint.fx_for(values[Settings.KEY_CHARA]))   # 下一幀 pose_key 變了就重畫
	else:
		_sfx(&"cancel")
		print("settings: save failed")
		show_message(MSG_SAVE_FAILED)
	_sync_controls()


func _on_settings_closed() -> void:
	_sfx(&"cancel")
	_sync_controls()


func _on_search_submitted(t: String) -> void:
	if not _search_open:
		return
	_sfx(&"button")
	_close_search(false)
	preview.cancel()
	model.set_text(t.strip_edges())
	refresh()


## Esc（LineEdit 自己吃掉）、失去焦點：關欄不套用。送出時 text_submitted 先到、這裡收到的是已關的欄
func _on_search_editing(on: bool) -> void:
	if not on:
		_close_search()


func _close_search(cancel := true) -> void:
	if not _search_open:
		return
	_search_open = false   # 先設：下面 release_focus 會再觸發 editing_toggled(false)
	if cancel:
		_sfx(&"cancel")
	if _field.has_focus():
		_field.release_focus()
	_field.visible = false
	_sync_controls()


func _focus_field() -> void:
	if not _field.is_inside_tree():
		return
	var was_editing := _field.has_focus() and _field.is_editing()   # 4.7 的 grab_focus 本身就會進入編輯：開欄時不重複要鍵盤
	_field.grab_focus()
	if not _field.is_editing():
		_field.edit()
	elif was_editing and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) and _field.virtual_keyboard_enabled:
		# 已在編輯但鍵盤可能被使用者收掉：只重新要鍵盤，不切換編輯狀態（不用 unedit()+edit()：任何 editing_toggled(false) 都會關欄、丟掉打的字；
		# 4.7.2 實測 unedit() 本身不發這個訊號，但不靠它）
		DisplayServer.virtual_keyboard_show(_field.text, _field.get_global_rect(), int(_field.virtual_keyboard_type) as DisplayServer.VirtualKeyboardType,
			_field.max_length, _field.caret_column, _field.caret_column)


## 聲音的接點：kind＝&"button"／&"cancel"／&"tick"／&"flip"（SE）。tick（ka）走 play_quiet：一條一聲，不印 log 行
func _sfx(kind: StringName) -> void:
	if sfx == null or not SE.has(kind):
		return
	if kind == &"tick":
		sfx.play_quiet(SE[kind], 0.0)
	else:
		sfx.play(SE[kind], 0.0)


## 語音一條聲道：停掉三種語音（SelectStart、DecideSong、Genre/1..8）還在播的；沒載過的檔不會建 player
func _stop_voices() -> void:
	if sfx == null:
		return
	sfx.stop(SE_INTRO)
	sfx.stop(SE_DECIDE)
	for n in range(1, GENRE_VOICE_MAX + 1):
		sfx.stop(GENRE_VOICE % n)


## 播一句語音：先停舊的（_stop_voices）；檔不存在就不播（Sfx.play 回 false、印一次「找不到」）
func _voice(rel: String) -> void:
	if sfx == null:
		return
	_stop_voices()
	sfx.play(rel, 0.0)


## 曲種層使用者捲到箱 b 並停下：播 bar 1–8 的曲種語音（搜尋結果箱、bar 0、系統箱不播）
func _genre_voice(b: int) -> void:
	if b < 0 or b >= lib.boxes.size():
		return
	var n := int(lib.boxes[b]["bar"])
	if n >= 1 and n <= GENRE_VOICE_MAX:
		_voice(GENRE_VOICE % n)


## 面板裡看得到的狀態（每個鈕按下沒、兩個等級數字）：點了之後有沒有變
func _panel_state() -> Array:
	var out := []
	for key: String in panel.keys():
		out.append(panel.button(key).button_pressed)
	out.append(panel.value_label("lo").text)
	out.append(panel.value_label("hi").text)
	return out


## 鈕、條件列、蓋板的顯示照目前的層與條件
func _sync_controls() -> void:
	if _ui == null or model == null:
		return
	var on := model.layer != SelectModel.Layer.COURSES
	for key: String in ["search", "filter", "sort", "settings", "import"]:
		_ctrls[key].visible = on
	var cond := on and (not SongFilter.is_default(model.filter) or model.sort != "name")
	_ctrls["row"].visible = cond
	_ctrls["clear"].visible = cond
	if cond:
		_set_row(FilterPanel.summary(model.filter, model.sort))
	_dim.visible = any_panel_open() or _search_open
	_ctrls["search_ok"].visible = _search_open


## 條件列：條件之間（空白）才換行，最多兩行；放不下就縮字（最小 ROW_FONT_MIN），再放不下才由 Label 截成「…」
func _set_row(text: String) -> void:
	if text == _row_src:
		return
	_row_src = text
	var row: Label = _ctrls["row"]
	var w: float = UI_RECTS["row"].size.x - 32.0   # 左右 content_margin
	var words := text.split(" ")
	var lines := PackedStringArray()
	var size := ROW_FONT
	while size >= ROW_FONT_MIN:
		lines = _pack(words, size, w)
		if lines.size() <= 2:
			break
		size -= 2
	row.add_theme_font_size_override("font_size", maxi(size, ROW_FONT_MIN))
	row.text = "\n".join(lines)


func _pack(words: PackedStringArray, size: int, w: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var cur := ""
	for word in words:
		var next := word if cur == "" else cur + " " + word
		if cur != "" and _font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w:
			lines.append(cur)
			cur = word
		else:
			cur = next
	if cur != "":
		lines.append(cur)
	return lines


func _build_ui() -> void:
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_ui)
	for key: String in ["search", "filter", "sort", "settings", "clear", "import"]:
		var b := FilterPanel.make_button(UI_LABELS[key], false)
		b.add_theme_font_size_override("font_size", UI_FONT)
		_place(b, key)
	var row := Label.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override("font_size", ROW_FONT)
	row.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	row.add_theme_stylebox_override("normal", sb)
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.max_lines_visible = 2
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.clip_text = true
	_place(row, "row")
	_dim = ColorRect.new()
	_dim.color = DIM_COLOR
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.position = Vector2.ZERO
	_dim.size = layout.base()
	_dim.visible = false
	_ui.add_child(_dim)
	_field = LineEdit.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.context_menu_enabled = false   # Menu 鍵會開引擎自己的彈出選單（要引擎送的滑鼠事件才能操作）
	_field.add_theme_font_size_override("font_size", FIELD_FONT)
	_field.placeholder_text = "曲名・アーティスト"
	_field.text_submitted.connect(_on_search_submitted)
	_field.editing_toggled.connect(_on_search_editing)
	_place(_field, "field")
	var ok := FilterPanel.make_button(UI_LABELS["search_ok"], false)   # 蓋板之上（搜尋欄開著時才顯示）
	ok.add_theme_font_size_override("font_size", UI_FONT)
	_place(ok, "search_ok")
	panel = FilterPanel.new()
	_ui.add_child(panel)
	panel.applied.connect(_on_panel_applied)
	panel.closed.connect(_on_panel_closed)
	settings_panel = SettingsPanel.new()
	_ui.add_child(settings_panel)
	settings_panel.applied.connect(_on_settings_applied)
	settings_panel.closed.connect(_on_settings_closed)
	import_panel = ImportPanel.new()
	_ui.add_child(import_panel)
	import_panel.box_chosen.connect(func(dir: String) -> void:
		_sfx(&"button")
		import_box_chosen.emit(dir))
	import_panel.cancel_pressed.connect(func() -> void:
		_sfx(&"cancel")
		import_cancel.emit())
	import_panel.ok_pressed.connect(func() -> void:
		_sfx(&"button")
		import_ok.emit())


## 右上的鈕與 OK：字放不下鈕的內寬（扣掉 stylebox 左右邊距）就一級一級縮（最小 UI_FONT_MIN），不讓 clip_text 截字。
## 字型隨皮膚換（皮膚沒有字型檔＝SkinLoader 的系統字型；沒有皮膚物件才是引擎後備字型），setup 每次重算。邊距直接讀 _ui.theme：AppMain 在進樹之前 setup，那時鈕的
## get_theme_stylebox() 還拿不到這個 theme（回預設的、邊距 0）
func _fit_labels() -> void:
	var sb := _ui.theme.get_stylebox("normal", "Button")
	var pad := sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
	for key: String in ["search", "filter", "sort", "settings", "clear", "search_ok", "import"]:
		var b: Button = _ctrls[key]
		var room: float = UI_RECTS[key].size.x - pad
		var size := UI_FONT
		while size > UI_FONT_MIN and _font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
			size -= 1
		b.add_theme_font_size_override("font_size", size)


func _place(c: Control, key: String) -> void:
	var r: Rect2 = UI_RECTS[key]
	_ui.add_child(c)
	c.position = r.position
	c.size = r.size
	c.visible = false
	_ctrls[key] = c


func _inside(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, layout.base()).has_point(p)


func _vp() -> Vector2:
	if viewport_override != Vector2.ZERO:
		return viewport_override
	return get_viewport_rect().size


## 遊戲區的裁切框（做法同 ResultScreen._fit）
func _fit() -> void:
	if _clip == null or not is_inside_tree():
		return
	_fit_to(_vp())


func _fit_to(vp: Vector2) -> void:
	var r := LoadCard.clip_rect(layout, vp)
	_clip.position = r.position - global_position
	_clip.size = r.size
	for ds: DrawSurface in [_bg_layer, _glow_layer, _surface, _chara_layer, _front]:
		ds.set_anchors_preset(Control.PRESET_TOP_LEFT)
		ds.position = -r.position
		ds.size = vp
	var s := layout.scale_for(vp)
	_ui.position = Vector2.ZERO
	_ui.scale = Vector2(s, s)
	_ui.size = layout.base()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
