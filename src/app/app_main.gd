class_name AppMain
extends Node
## 主場景：開 App → 掃曲庫 → 選曲畫面（SongSelect）↔ 演奏（PlayMain，hosted）；返回鍵由這裡分派。
##
## - _start()（_ready 只叫它）：files/play.json（PlayMain.take_play_config，讀到就用掉）非空 → 直進 _play({}, cfg)，不掃曲庫、不出選曲
##   （手機自動化腳本靠這條路；cfg 整份交給 PlayMain.preset_cfg）。例外：cfg 有 record＝true 而沒有 song → 不直進，
##   照一般啟動選曲，之後選曲來的每一局都帶 "record": true 給 PlayMain（_record）；其他鍵一律不採用（push_warning 列出鍵名）。否則 _begin_scan（_start 與直進的局結束後的 _on_left 都走它）：
##   - 先信快取：SongLibrary.load_cached(Songs/) 成立 → 不碰 Songs/、同一個呼叫內就 _show_select（Android 上每次檔案／目錄呼叫都過 JNI，
##     2979 首的完整比對要 10 秒以上）。印 `library: cached songs=… boxes=… ms=<讀快取＋建表>`。比對在背景（見下）。
##   - 快取讀不到／版本不對／沒有箱資料 → 逐幀掃描：SongLibrary.begin(Songs/)，之後每幀 step(scan_budget_usec) 直到回 true；
##     掃了超過 progress_delay_usec 還沒完才顯示「曲を読み込み中 n/總數」。掃完印 `library: songs=… boxes=… skipped=… scanned=<這輪真的掃了檔頭的檔數>
##     ms=<含 begin 的走目錄與讀快取> walk= cache= check= build=<各段毫秒，SongLibrary.timing>` → _show_select。這一輪算「已完成比對」。
##   開頭印 `app: start <引擎啟動起的毫秒>`；`select: ready <引擎啟動起的毫秒>`（手機 logcat 直接看得到開 App 到選曲出現）。
## - 背景比對（_start_verify，_show_select 的最後）：這次執行還沒有一輪比對完成就開一個新的 SongLibrary 在 Thread 裡 verify()
##   （begin()＋step() 到完成；那個實例照舊在 _dirty 時寫快取）。_process 輪詢到執行緒結束就 join，印
##   `library: verify changed=<bool> scanned=<重掃的檔數> ms=<整趟> walk= check=`。changed 看內容（boxes／songs／skipped 與 lib 不相等），
##   不看 _dirty（_dirty＝快取要重寫）。有變 → 留在 _fresh，等選曲畫面空著（沒有篩選面板、搜尋欄、難度面板、手指按著、換層動畫、_choosing 是 false）
##   才重建：lib 換成新的、SelectModel 與 SongSelect 重建、游標回到原本那首（用路徑找；不在了停曲種層）、顯示「曲リストを更新しました」。
##   搜尋字／篩選／排序照 Settings 還原。只在選曲畫面開著時跑：chosen（_on_chosen）、關 App（_leave）、NOTIFICATION_PREDELETE →
##   設 SongLibrary.cancelled、wait_to_finish()，印 `library: verify cancelled`；被取消的那輪不算完成，下次 _show_select 從頭再跑。
##   有變但開打前沒等到空檔：結果留著，回選曲時（_show_select）直接換上；那時有 left 的訊息就顯示它，沒有才顯示更新的那句。
##   空檔時換的話，舊畫面還在顯示的訊息沿用（不顯示更新的那句）。關 App（_leave）時不換。
##   已知限制：每次都在比對跑完前開打 → 這次執行一直比對不完（取消就整輪重來）；換清單時整個 SongSelect
##   重建（BGM 從頭、試聽切斷、貼圖重讀；一次執行最多一次）；讀／寫快取中途不能取消，開打或關 App 的 join 最多多等一次讀寫。
## - _show_select(message)：每次新建 SkinLoader（SkinPick.pick：排序後第一個有必要素材的資料夾（沒素材的被略過往下找）；沒有玩家皮膚就用內建 Default，這次啟動第一次用到時印 `skin: builtin`；
##   內建關閉或展不開 → Skins 根本身，SongSelect 走 plain）與 SongSelect、讀一次成績檔；SelectModel 只建一次
##   （之後 refresh_records：同一次執行裡回來時箱、歌、搜尋字都還在；層回到曲名層、游標在剛打的那首（打之前是難度面板））。印 `select: ready <引擎啟動起的毫秒>`。
##   開場語音（SelectStart）：_intro_next 旗標放在這裡（AppMain 活得比 SongSelect 久；SongSelect 的 static 會跨測試洩漏）：開 App 第一次建的畫面與從演奏回來（_on_left，含直進的局）建的畫面 intro_voice＝true，換清單等其他重建一律 false。
##   SkinLoader 只是區域變數：選曲畫面 free 之後沒有人握著它 → 選曲的貼圖不會留到演奏中（SongSelect 本身不放快取）。
## - chosen 發了到延後的 handler 跑之前（同一幀）返回鍵不動作（不然模型退一層、譜面照開）。
## - chosen → 選曲畫面同步 free → _play({"tja": 絕對路徑, "course": c}, {})；left → 演奏節點同步 free →
##   選曲來的回 _show_select(message)（開不起來的原因原樣顯示）；直進的局（play.json 只用一次）離開（打完、放棄、開不起來）後不再開，
##   照一般啟動走：曲庫沒掃過就掃、掃完 _show_select(message)，掃過就直接 _show_select(message)。
##   這兩個訊號都用 CONNECT_DEFERRED 接：它們是從要被 free 的節點自己的呼叫堆疊裡發的。延後的 handler 仍在下一幀畫之前跑，
##   兩邊的貼圖不會同時在記憶體。演奏節點只在它自己發 left 時 free（讀取卡在的時候不從外面拿掉）。
## - 返回鍵：NOTIFICATION_WM_GO_BACK_REQUEST（project.godot 的 quit_on_go_back=false，引擎不自己關 App）；桌面另認 ui_cancel（Esc），
##   Android 上不認（一次按鍵兩邊都到的話一按就暫停加離開）。→ back()：演奏中交給 PlayMain.back()（暫停 → 再按離開，不記成績）；
##   選曲畫面的 back() 回 false（已在曲種層）→ 關 App（換層動畫中它回 true、什麼都不做，不會關 App）；掃描中 → 關 App（_leave：先收匯入與比對執行緒再 _quit）。
## - 匯入：狀態、執行緒、選擇器回呼都在這裡（換清單會整個重建 SongSelect，掛在它上面的會跟著消失）；SongSelect 只顯示 show_import(view)。
##   phase（import_phase()）：
##     ""       沒在匯入
##     pick     選擇器開著。點「曲を追加」（_on_import_pressed，phase 不是 ""／pick 不理）先 _stop_verify()（進行中的比對——含上一次匯入後
##              那輪——取消；_fresh 留著），再 _open_picker()：IMPORT_ENV 有值（zip 絕對路徑，| 分隔）→ 直接當選了這幾包；Android → 系統選擇器
##              （多選、只列 zip）；其餘（桌面沒設變數）→ 當取消。取消或空 → ""、_start_verify()（補跑被取消的那輪；跑完過就不動作）
##              pick 中又按到鈕：距上次開選擇器不到 PICK_REPRESS_MSEC（2 秒）＝選擇器蓋住畫面前的連點，不理；滿了＝選擇器其實沒開
##              （選擇器開著時 App 在它後面按不到；show_file_picker 沒開起來也回 OK，Android 又不回呼 OK／CANCELED 以外的結果）→ 照取消收（_pick_abandoned：補跑的比對在選擇器開著時照跑，start_import 會先停掉它）、
##              不再 _stop_verify 就再開一次選擇器。晚到的舊回呼：phase 已不是 pick 就不理；還在 pick 就當這次的答案（同一個 pick 只處理一次）。
##     analyze  start_import(paths)：背景執行緒跑 ZipImporter.analyze。取消了或沒有歌 → 結果；有散歌而且曲庫有 dir 非空的箱 → boxes；否則 write（box ""）
##     boxes    問曲種箱（箱清單只在進來時推一次）。選了 → write；取消 → ""、關面板、_start_verify()（不出結果面板，同選擇器取消）
##     write    背景執行緒跑 ZipImporter.write(Songs/, box)
##     result   結果面板（_finish_import：印 import: done 行）。按 OK → ""、關面板
##   執行緒結束由 _process 的 _poll_import 收（join 後才看 phase）；analyze／write 期間整個 view 字典變了才重推（進度、取消後取消鈕消失）。
##   取消（キャンセル鈕或返回鍵；面板開著時 SongSelect.back() 一定回 true）＝設 ZipImporter.cancelled，做完手上那個檔就停，已寫的留著，照樣進結果。
##   結束時重新比對：written > 0 → _reverify()（_verified／_fresh 清掉、_start_verify：結果面板開著時就在背景跑；換清單照 _can_swap，面板開著就等，
##   OK 關掉後才換；內容沒變不換）；written == 0 → 只 _start_verify()（補跑點鈕時取消的那輪，_fresh 不丟）。
##   四個訊號（import_pressed／import_box_chosen／import_cancel／import_ok）都 CONNECT_DEFERRED：同 chosen，不在 SongSelect 自己的呼叫堆疊裡改這裡的狀態
##   （_on_import_box 之後可能同步開執行緒、_on_import_ok 之後下一幀就換掉 SongSelect）。
##   收尾：_leave、開打（_on_chosen）、NOTIFICATION_PREDELETE 先 _stop_import()（有執行緒就 cancelled＋wait_to_finish；phase 回 ""，晚到的選擇器回呼不理）。
##   log：`import: start zips=<n>`、`import: done added= written= same= lfs= failed=<打不開的包> empty=<0 位元組略過的 entry> stop= ms= unreadable=<讀不到而略過的檔>`。
##   測試縫：import_threaded（false＝analyze／write 在呼叫者裡同步跑完並推進到下一個 phase）、_open_picker、_new_importer。

const PlayMain := preload("res://src/play/play_main.gd")
const PLAY_SCENE := preload("res://src/play/play_main.tscn")
const PROGRESS_TEXT := "曲を読み込み中 %d/%d"
const UPDATED_TEXT := "曲リストを更新しました"
## 桌面與工具：zip 絕對路徑（| 分隔），有值就不開選擇器
const IMPORT_ENV := "TAIKO_IMPORT_ZIPS"
const IMPORT_PREPARING := "準備中…"
const IMPORT_PROGRESS := "取り込み中… %d / %d"
## pick 中又收到「曲を追加」：距上次開選擇器不到這麼久＝選擇器還沒蓋住畫面前的連點，不理；
## 滿了＝選擇器其實沒開（沒開起來也回 OK、Android 又不回呼），照取消收、重開（見檔頭「匯入」pick）
const PICK_REPRESS_MSEC := 2000

## 每幀給 SongLibrary.step() 的時間（微秒）；測試改小
var scan_budget_usec := 8000
## 掃了多久還沒完才顯示進度字（微秒）
var progress_delay_usec := 300_000
## 測試縫：false＝背景比對在 _start_verify 裡同步跑完（不開執行緒）
var verify_threaded := true
## 測試縫：false＝匯入的 analyze／write 在呼叫者裡同步跑完（不開執行緒）
var import_threaded := true

var lib := SongLibrary.new()
var model: SelectModel = null
## 目前的畫面：兩個最多只有一個不是 null（都是 null＝掃描中）
var screen: SongSelect = null
var play_node: PlayMain = null

var _label: Label = null
var _scanning := false
var _scanned := false   # 這次執行掃過曲庫了
var _scan_usec := 0
var _scan_message := ""  # 掃完交給 _show_select 的訊息
var _record := false  # play.json 只有 record（沒有 song）：之後每一局（選曲來的）都帶 "record": true 給 PlayMain
var _direct := false  # 目前（或剛結束）的這一局是直進的（request 空）
var _choosing := false  # chosen 已發、延後的 _on_chosen 還沒跑
var _intro_next := true  # 下一個建的選曲畫面播開場語音：開 App 時 true、_show_select 用掉、演奏離開（_on_left）再設回 true
var _verified := false  # 這次執行有一輪比對（或逐幀掃描）跑完了：之後不再比對
var _verify_lib: SongLibrary = null   # 比對中的那個（執行緒結束、join 之前都在）
var _verify_thread: Thread = null
var _fresh: SongLibrary = null        # 比對完、內容跟畫面上的不同：等空檔換上
var _import_phase := ""               # 見檔頭「匯入」
var _importer: ZipImporter = null
var _import_thread: Thread = null
var _import_shown := {}               # 上次推給面板的 view
var _import_usec := 0
var _skin_logged := false             # 這次啟動已印過 `skin: builtin`
var _pick_msec := 0                   # 上次開選擇器的時間（_now_msec）


func _ready() -> void:
	_start()


func _start() -> void:
	_log("app: start %d" % Time.get_ticks_msec())
	var cfg := PlayMain.take_play_config(
		Paths.external_files_dir(Paths.PACKAGE).path_join(PlayMain.PLAY_CONFIG), PlayMain.PLAY_CONFIG_USED)
	if not cfg.is_empty():
		if cfg.get("record", false) == true and not cfg.has("song"):
			_record = true  # 沒指定曲子：照一般選曲，只把 record 帶進之後每一局
			var ignored := cfg.keys().filter(func(k: Variant) -> bool: return str(k) != "record")
			if not ignored.is_empty():
				push_warning("play.json 沒有 song，只採用 record，忽略：%s" % ", ".join(ignored.map(str)))
		else:
			_play({}, cfg)
			return
	_begin_scan("")


## 開始掃曲庫；掃完 _show_select(message)。快取能用就直接從快取建、同一個呼叫內 _show_select（比對在背景）
func _begin_scan(message: String) -> void:
	_scan_message = message
	_scan_usec = Time.get_ticks_usec()  # begin() 也算進去（走目錄、讀快取）
	var root := Paths.songs_dir(Paths.PACKAGE)
	if lib.load_cached(root):
		_scanned = true
		_log("library: cached songs=%d boxes=%d ms=%d" % [lib.songs.size(), lib.boxes.size(), (Time.get_ticks_usec() - _scan_usec) / 1000])
		_show_select(message)
		return
	lib.begin(root)
	_scanning = true


func scanning() -> bool:
	return _scanning


func progress_label() -> Label:
	if _label == null:
		_label = Label.new()
		_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 40)
		_label.hide()
		add_child(_label)
	return _label


func _process(_delta: float) -> void:
	_poll_import()
	_poll_verify()
	if not _scanning:
		return
	if not lib.step(scan_budget_usec):
		if Time.get_ticks_usec() - _scan_usec > progress_delay_usec:
			var l := progress_label()
			l.text = PROGRESS_TEXT % [lib.total() - lib.pending(), lib.total()]
			l.show()
		return
	_scanning = false
	_scanned = true
	_verified = true
	if _label != null:
		_label.hide()
	_log("library: songs=%d boxes=%d skipped=%d scanned=%d ms=%d walk=%d cache=%d check=%d build=%d" % [
		lib.songs.size(), lib.boxes.size(), lib.skipped, lib.rescanned(), (Time.get_ticks_usec() - _scan_usec) / 1000,
		lib.timing["walk"], lib.timing["cache"], lib.timing["check"], lib.timing["build"]])
	_show_select(_scan_message)


func _show_select(message: String) -> void:
	var skin := SkinLoader.new(_skin_root())
	var records := ScoreStore.load_default().all_records()
	if _fresh != null:
		# 比對出來的曲庫換上：模型重建（篩選／排序照設定檔；搜尋字不存設定檔，從舊模型帶過來），游標放回原本那首
		var cursor := _cursor()
		var text: String = model.filter["text"]
		lib = _fresh
		_fresh = null
		model = SelectModel.new()
		model.setup(lib, records, Settings.load_default())
		if not text.is_empty():
			model.set_text(text)
		_place_cursor(cursor)
		if message.is_empty():
			message = UPDATED_TEXT
	elif model == null:
		model = SelectModel.new()
		model.setup(lib, records, Settings.load_default())
	else:
		model.refresh_records(records)
	screen = SongSelect.new()
	screen.intro_voice = _intro_next   # 開場語音：開 App 第一次的畫面與打完回來的畫面播；換清單等其他重建不播
	_intro_next = false
	screen.setup(model, lib, skin, false)  # 不靜音：跟演奏畫面同一個決定（PlayMain 的 session.start、成績畫面的 Sfx 都傳 false）
	screen.chosen.connect(func(_s: Dictionary, _c: String) -> void: _choosing = true)
	screen.chosen.connect(_on_chosen, CONNECT_DEFERRED)
	screen.import_pressed.connect(_on_import_pressed, CONNECT_DEFERRED)
	screen.import_box_chosen.connect(_on_import_box, CONNECT_DEFERRED)
	screen.import_cancel.connect(_on_import_cancel, CONNECT_DEFERRED)
	screen.import_ok.connect(_on_import_ok, CONNECT_DEFERRED)
	add_child(screen)
	if not message.is_empty():
		screen.show_message(message)
	_log("select: ready %d" % Time.get_ticks_msec())
	_start_verify()


## 目前游標：那首歌的路徑（曲種層是 ""）、所在箱的資料夾、是不是搜尋箱。
## 停在「とじる」時 model.song 仍是上一首（模型記不了とじる）→ 換完游標落在那首（維持）
## 清單還在動（還沒停住）時模型的游標是舊的：_can_swap 等它 settled
func _cursor() -> Dictionary:
	var c := {"path": "", "dir": "", "has_box": model.box >= 0, "search": model.box == SelectModel.SEARCH_BOX,
		"genres": model.layer == SelectModel.Layer.GENRES}
	if model.layer != SelectModel.Layer.GENRES and model.song >= 0:
		c["path"] = lib.songs[model.song]["path"]
	if model.box >= 0:
		c["dir"] = lib.boxes[model.box]["dir"]
	return c


## 新的 lib／model（搜尋字已帶過來）上把游標放回 c（_cursor() 記的）：
## - 原本在曲種層 → 留在曲種層，游標停在原本那一條：搜尋結果那條（有搜尋字才有，0 筆也在）或原本的箱（用資料夾找）。
##   SongSelect.setup → refresh 用 box_ids().find(model.box) 放曲種層的捲動位置
## - 那首還在 → 原本在搜尋箱而且它還在搜尋結果裡就留在搜尋箱，否則它所在的箱；游標在它上面
## - 那首不在（或原本沒停在歌上）、原本在搜尋箱 → 搜尋箱（新加的歌可能剛好被搜到），第一首
## - 其餘 → 曲種層，游標停在原本那個箱（用資料夾找；箱也不在了就 -1）
func _place_cursor(c: Dictionary) -> void:
	model.close_box()
	model.box = -1
	if c["genres"]:
		if c["search"] and model.box_ids().has(SelectModel.SEARCH_BOX):
			model.box = SelectModel.SEARCH_BOX
		elif c["has_box"]:
			for i in lib.boxes.size():
				if lib.boxes[i]["dir"] == c["dir"]:
					model.box = i
		return
	var idx := lib.find(c["path"]) if c["path"] != "" else -1
	if idx >= 0:
		var tries: Array[int] = [int(lib.songs[idx]["box"])]
		if c["search"]:
			tries.push_front(SelectModel.SEARCH_BOX)
		for b in tries:
			if model.open_box(b) and model.song_ids().has(idx):
				model.song = idx
				return
		model.close_box()
		model.box = -1
	if c["search"] and model.open_box(SelectModel.SEARCH_BOX):
		return
	if c["has_box"]:
		for i in lib.boxes.size():
			if lib.boxes[i]["dir"] == c["dir"]:
				model.box = i


## 這次執行還沒有一輪比對完成、也沒有在跑 → 開一個新的 SongLibrary 在背景比對
func _start_verify() -> void:
	if _verified or _verify_lib != null or _fresh != null:
		return
	_verify_lib = _new_verify_lib()
	var root := Paths.songs_dir(Paths.PACKAGE)
	if not verify_threaded:
		_verify_done(_verify_lib.verify(root))
		return
	# 執行緒跑的是 SongLibrary 的方法（不是這個節點的）：跑著的時候這個節點不被鎖住
	_verify_thread = Thread.new()
	_verify_thread.start(_verify_lib.verify.bind(root))


## 測試縫：背景比對用的曲庫
func _new_verify_lib() -> SongLibrary:
	return SongLibrary.new()


## 每幀：比對執行緒結束了就收；有新曲庫而且畫面空著就換上
func _poll_verify() -> void:
	if _verify_thread != null and not _verify_thread.is_alive():
		_join_verify()
	if _fresh != null and _can_swap():
		var msg := screen.message()   # 還在顯示的訊息（例如回選曲時「開不起來」的原因）沿用，不被更新訊息蓋掉
		remove_child(screen)
		screen.free()
		screen = null
		_show_select(msg)


## 選曲畫面空著才換：沒有篩選面板、設定面板、搜尋欄、難度面板、手指按著、換層動畫（模型等動畫翻，換了會丟掉待翻的那一下）、_choosing，而且清單停住了
## （settled：慣性／吸附中模型的游標還是滑動前的，換了會跳回去；不用 moving()：吸附尾巴 moving 是 false 但離整數還超過 1px 時游標還沒同步。
##  SongSelect 在 list_at_rest 就同步游標，settled 一定已同步——這裡比它嚴，照舊）
func _can_swap() -> bool:
	return screen != null and not _choosing and not screen.pressing() and not screen.animating() and not screen.search_open() \
		and not screen.any_panel_open() and model.layer != SelectModel.Layer.COURSES and screen.current_scroll().settled()


func _join_verify() -> void:
	var ms: int = _verify_thread.wait_to_finish()
	_verify_thread = null
	_verify_done(ms)


func _verify_done(ms: int) -> void:
	var v := _verify_lib
	_verify_lib = null
	if ms < 0:
		_log("library: verify cancelled")
		return
	_verified = true
	var changed := not (v.boxes == lib.boxes and v.songs == lib.songs and v.skipped == lib.skipped)
	_log("library: verify changed=%s scanned=%d ms=%d walk=%d check=%d" % [changed, v.rescanned(), ms, v.timing["walk"], v.timing["check"]])
	if changed:
		_fresh = v


## 比對中就取消並等執行緒收掉（開打、關 App、AppMain 被 free 之前）
func _stop_verify() -> void:
	if _verify_thread == null:
		return
	_verify_lib.cancelled = true
	_join_verify()


## 讓背景比對再跑一輪（匯入寫了檔）：之前的結果與待換的都不算
func _reverify() -> void:
	_verified = false
	_fresh = null
	_start_verify()


func importing() -> bool:
	return _import_phase != ""


func import_phase() -> String:
	return _import_phase


func _on_import_pressed() -> void:
	if screen == null:
		return
	if _import_phase == "pick":   # 見檔頭「匯入」pick：連點不理；滿 PICK_REPRESS_MSEC＝選擇器其實沒開
		if _now_msec() - _pick_msec < PICK_REPRESS_MSEC:
			return
		_pick_abandoned()
		_import_phase = "pick"
		_pick_msec = _now_msec()
		_open_picker()
		return
	if _import_phase != "":
		return
	_stop_verify()   # 不和匯入同時讀寫曲庫；_fresh 留著（沒匯入成就照常換）
	_import_phase = "pick"
	_pick_msec = _now_msec()
	_open_picker()


## 測試縫：選擇器（結果都回 _on_picked）
func _open_picker() -> void:
	var env := OS.get_environment(IMPORT_ENV)
	if not env.is_empty():
		_on_picked(true, env.split("|", false), 0)
	elif OS.get_name() == "Android":
		var err := DisplayServer.file_dialog_show("", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES,
			PackedStringArray(["*.zip;Zip Files;application/zip,application/x-zip-compressed"]), _on_picked)
		if err != OK:
			_on_picked(false, PackedStringArray(), 0)
	else:
		_on_picked(false, PackedStringArray(), 0)


func _on_picked(status: bool, paths: PackedStringArray, _idx: int) -> void:
	if _import_phase != "pick":
		return
	if not status or paths.is_empty():
		_pick_abandoned()
		return
	start_import(paths)


## 測試縫：現在的毫秒數
func _now_msec() -> int:
	return Time.get_ticks_msec()


## 選擇器取消（或其實沒開）：phase 回 ""，補跑點鈕時取消的那輪
func _pick_abandoned() -> void:
	_import_phase = ""
	_start_verify()


func start_import(paths: PackedStringArray) -> void:
	if _import_phase != "" and _import_phase != "pick":
		return
	_stop_verify()
	_import_phase = "analyze"
	_importer = _new_importer()
	_import_usec = Time.get_ticks_usec()
	_log("import: start zips=%d" % paths.size())
	_push_import_view()
	_run_import(_importer.analyze.bind(paths))


## 測試縫
func _new_importer() -> ZipImporter:
	return ZipImporter.new()


## 執行緒跑 ZipImporter 的方法（不是這個節點的）；同步模式就地跑完並推進
func _run_import(job: Callable) -> void:
	if not import_threaded:
		job.call()
		_import_job_done()
		return
	_import_thread = Thread.new()
	_import_thread.start(job)


func _poll_import() -> void:
	if _import_thread != null and not _import_thread.is_alive():
		_import_thread.wait_to_finish()
		_import_thread = null
		_import_job_done()
	if _import_phase == "analyze" or _import_phase == "write":
		_push_import_view()


## analyze／write 跑完（執行緒已 join）→ 下一個 phase
func _import_job_done() -> void:
	match _import_phase:
		"analyze":
			if _importer.cancelled and _importer.result["stop"] == "":
				_importer.result["stop"] = "cancelled"   # analyze 只在每包開頭查旗標：最後一包讀完才按的取消也要算
			if _importer.result["stop"] != "" or not _importer.has_songs():
				_finish_import()
			elif _importer.needs_box() and not _box_choices().is_empty():
				_import_phase = "boxes"
				_push_import_view()
			else:
				_begin_write("")
		"write":
			_finish_import()
		_:
			_import_phase = ""   # 不該發生（_stop_import 自己 join）：不留卡住的畫面
			_importer = null
			_push_import_view()


## lib 裡 dir 非空的箱（選箱清單，不含未分類）
func _box_choices() -> Array:
	var out := []
	for b: Dictionary in lib.boxes:
		if b["dir"] != "":
			out.append({"dir": b["dir"], "title": b["title"]})
	return out


func _on_import_box(dir: String) -> void:
	if _import_phase != "boxes":
		return
	_begin_write(dir)


func _begin_write(dir: String) -> void:
	_import_phase = "write"
	_push_import_view()
	_run_import(_importer.write.bind(Paths.songs_dir(Paths.PACKAGE), dir))


func _finish_import() -> void:
	var r := _importer.result
	_log("import: done added=%d written=%d same=%d lfs=%d failed=%d empty=%d stop=%s ms=%d unreadable=%d" % [r["added"], r["written"], r["same"],
		r["lfs_songs"], r["open_failed"], _importer.empty_skipped.size(), r["stop"], (Time.get_ticks_usec() - _import_usec) / 1000, r["unreadable"]])
	_import_phase = "result"
	_push_import_view()
	if r["written"] > 0:
		_reverify()
	else:
		_start_verify()   # 只補跑點鈕時取消的那輪


func _on_import_cancel() -> void:
	match _import_phase:
		"boxes":
			_import_phase = ""
			_importer = null
			_push_import_view()
			_start_verify()
		"analyze", "write":
			_importer.cancelled = true
			_push_import_view()   # 取消鈕當下就消失


func _on_import_ok() -> void:
	if _import_phase != "result":
		return
	_import_phase = ""
	_importer = null
	_push_import_view()


func _import_view() -> Dictionary:
	match _import_phase:
		"analyze":
			return {"mode": "progress", "text": IMPORT_PREPARING, "cancel": not _importer.cancelled}
		"boxes":
			return {"mode": "boxes", "boxes": _box_choices() + [{"dir": "", "title": SongLibrary.UNSORTED}]}
		"write":   # 寫入執行緒還沒算出總數（total == 0）時顯示準備中，不顯示「0 / 0」
			var t := IMPORT_PREPARING if _importer.total == 0 else IMPORT_PROGRESS % [_importer.done, _importer.total]
			return {"mode": "progress", "text": t, "cancel": not _importer.cancelled}
		"result":
			return {"mode": "result", "text": "\n".join(ZipImporter.result_lines(_importer.result))}
	return {}


## 整個 view 字典跟上次推的不同才推
func _push_import_view() -> void:
	var v := _import_view()
	if v == _import_shown or screen == null:
		return
	_import_shown = v
	screen.show_import(v)


## 匯入中就取消並等執行緒收掉；phase 回 ""（開打、關 App、AppMain 被 free 之前）
func _stop_import() -> void:
	if _import_thread != null:
		_importer.cancelled = true
		_import_thread.wait_to_finish()
		_import_thread = null
	_import_phase = ""
	_importer = null
	_import_shown = {}


func _on_chosen(song: Dictionary, course: String) -> void:
	_choosing = false
	_stop_import()   # 選擇器開著時開打：晚到的回呼不理
	_stop_verify()   # 演奏中不留比對執行緒
	if screen == null:
		return
	remove_child(screen)
	screen.free()
	screen = null
	_play({"tja": lib.abs_path(song), "course": course}, {})


func _play(request: Dictionary, cfg: Dictionary) -> void:
	_direct = request.is_empty()
	var p: PlayMain = _make_play()
	p.hosted = true
	p.preset_cfg = cfg
	if _record:
		p.preset_cfg = cfg.duplicate()
		p.preset_cfg["record"] = true
	p.request = request
	p.left.connect(_on_left, CONNECT_DEFERRED)
	play_node = p
	add_child(p)


## 測試縫：演奏節點（進樹前由 _play 設好 hosted／preset_cfg／request）
func _make_play() -> Node:
	return PLAY_SCENE.instantiate()


func _on_left(message: String) -> void:
	if play_node == null:
		return
	_intro_next = true   # 從演奏回來（含直進的局打完）：回到選曲播開場語音
	remove_child(play_node)
	play_node.free()
	play_node = null
	if not _direct:
		_show_select(message)
		return
	_direct = false
	if _scanned:
		_show_select(message)
	else:
		_begin_scan(message)


func back() -> void:
	if _choosing:
		return  # 選曲畫面馬上要換成演奏：不退層、不關 App
	if play_node != null:
		play_node.back()
	elif screen != null:
		if not screen.back():
			_leave()
	else:
		_leave()


## 關 App：先收掉匯入與比對執行緒
func _leave() -> void:
	_stop_import()
	_stop_verify()
	_fresh = null   # join 時剛好比對完、有變：要關了，不再換清單（不然同一幀還會多建一次選曲畫面）
	_quit()


## 測試縫
func _quit() -> void:
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()
	elif what == NOTIFICATION_PREDELETE:
		_stop_import()
		_stop_verify()


func _unhandled_input(event: InputEvent) -> void:
	if OS.get_name() != "Android" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


## 選曲用的皮膚根：玩家皮膚 → 內建 Default → Skins 根本身（沒有任何皮膚：SongSelect 走 plain）。用到內建時每次啟動印一次 `skin: builtin`
func _skin_root() -> String:
	var skins := Paths.skins_dir(Paths.PACKAGE)
	var picked := SkinPick.pick(skins)
	if picked["builtin"] and not _skin_logged:
		_skin_logged = true
		_log("skin: builtin")
	return picked["root"] if not String(picked["root"]).is_empty() else skins


## 測試縫：log 行（手機上看 logcat）
func _log(line: String) -> void:
	print(line)
