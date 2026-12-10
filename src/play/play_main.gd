extends Node
## 一局演奏：開 request 指定的那一張（沒有 request 時掃 Songs/、照 play.json 與排序挑第一首能玩的）、套 Skins/ 排序後第一套有必要素材的皮膚（SkinPick.pick）、開打。
## 主場景是 app_main.tscn（AppMain），PlayMain 由它以 hosted 建出來（選曲畫面來的、play.json 直進的都是）。
## 一局結束（session.run_ended）：練習局直接離開；其餘存成績（正式局）、蓋上 ResultScreen，點一下離開。
## 離開＝_leave()（只在這裡）：hosted 發 left("")、由 AppMain 換畫面；非 hosted 重載整個場景、照同一套規則重新選曲開打。
## hosted（進樹前設）：不讀 play.json、改用 preset_cfg；request（{"tja", "course"}）非空時只開那一張
##   （要的難度沒有就是開不起來，不換難度）；離開不重載場景、改成延後發 left("")（仍只生效一次；host 在接收端 free 這個節點）。
##   request 開不起來（找不到皮膚、解析錯、沒有那個難度、session.start() 非 OK）→ 拿掉讀取卡、延後發 left(MSG_*)（日文、只分原因類別；
##   中文細節進 push_warning），不走 _fail()。
##   hosted 沒有 request（AppMain 的 play.json 直進：手機自動化腳本走這條，preset_cfg＝play.json 整份）開不起來照舊 _fail()：
##   顯示失敗字樣、返回鍵才離開。
##   返回鍵由 host 轉給 back()：成績畫面／讀取卡在 → 吃掉；演奏中 → 暫停；暫停中 → 離開（不結算、不寫成績）。
## 皮膚（SkinPick.pick）：Skins/ 底下有玩家皮膚（排序後第一個有必要素材的子資料夾，沒素材的略過往下找）→ 用它，missing() 有缺項就印「皮膚缺 N 項」（也掛在 HUD 上）；沒有 → 內建 Default
##   （BuiltinSkin 展開在內部儲存；環境變數 TAIKO_NO_BUILTIN_SKIN 有設就關）。用內建時一樣呼叫 missing()（預熱快取，載入路徑與玩家皮膚相同）但不印、不顯示缺項；
##   只在非 hosted（單獨跑）時印一行 `skin: builtin`；hosted 交給 AppMain 在選曲時印，所以 play.json 直進那局要回到選曲才看得到那一行。
##   內建也展不開（或被關掉）→ 找不到皮膚：request 開局＝發 left(MSG_NO_SKIN)，其他＝_fail()。
##   hosted＝false 只剩開發用的實驗場景（直接載 play_main.tscn）：自己讀 play.json、流程與 stdout 跟以前一樣。
##
## 啟動設定檔 files/play.json（手機自動化腳本推上來；沒有這個檔時行為不變）：
##   {"song": "<Songs 底下的資料夾名>", "course": "oni", "auto": true, "perf": true, "prev_best": 12300}，每個鍵都可省。
##   song 找不到、course 沒有這個難度 → push_warning 後照原本規則；檔案讀不到或 JSON 壞掉 → 當作沒有這個檔。
##   **只用一次**：讀到就刪（見 take_play_config）。PC 端斷線沒收尾，手機主人下一次正常啟動也不受影響。
##   auto：開自動演奏，並藏起除錯 HUD（它蓋在時間碼上）。perf：演奏中每幀把幀間隔餵給 PerfLog，曲終與每 PERF_WRITE_USEC 把 summary() 覆寫到 files/perf.json。
##   prev_best：成績畫面當作「有一筆舊紀錄、分數是這個值」來決定ベストスコア更新（只影響顯示、不寫成績檔）。
##   record（開發用）：每一個正式局結束時把重播與成績寫到 files/records/<yyyymmdd-hhmmss>-<course>.replay.json／.result.json
##   （時間是本地時間；同名已存在就在 course 後接 -2、-3…）。replay 檔可直接當 Replay 腳本讀；result 檔是 ResultData.to_dict()。
##   只記正式局：局的種類在查曲終結果那一刻定下，那之前暫停或 seek 過的是練習局、自動演奏是 auto，都不寫；
##   結果查出之後才暫停的局仍是正式局、照寫（那個階段繼續不 seek、暫停中不收輸入，紀錄完整）。寫不進去（資料夾、開檔、寫完大小不對）只 push_warning，不影響成績與成績畫面。
##   寫成才印 `record: wrote <replay 檔名>`；沒開 record 時不配置、不寫、不印。AppMain 在 play.json 只有 record（沒有 song）時，
##   改走選曲並把 record 帶進之後每一局（其他鍵不採用，push_warning 列出被忽略的鍵名）。
## 讀取卡（LoadCard，皮膚有 Image/03.SongLoading/ 才出現）：找到能開的候選 → 蓋上卡片、等它畫出一幀（frame_post_draw）再多等一幀（process_frame：
##   手機的 swap 在 step() 返回之後，不多等的話卡片還沒上屏就被載入卡住；未在實機驗證）→ 才建 PlaySession 並同步載入
##   （卡片顯示的期間沒有 session：輸入一律擋掉）→ 成功就讓卡片退場（在演奏畫面上面播，預備段照常走），播完拿掉；
##   失敗換下一個候選（卡片換上那一首的曲名再等一幀）；全部失敗拿掉卡片、照舊 _fail()。沒有卡片素材時不等、流程照舊。
## stdout（手機看 logcat）：每次開局 `load: begin`（session.start() 前；有讀取卡時在建卡片前）、
##   `load: card <毫秒>`（有讀取卡時：從 load: begin 到卡片建好（含查素材時讀進五張滿版圖），＝卡片多花的時間；之後等一幀才開始載入）、
##   `load: ready <毫秒>`（session.start() 成功，從 load: begin 起算）；
##   成績畫面出現時 `result: ready <毫秒>`（ResultScreen.setup() 花的時間）與 `result: kind=<k> result=<r> score=<n> best_shown=<b> saved=<b> plays=<n>`
##   （saved＝這一局真的寫進成績檔；plays＝剛從磁碟讀的 store 結算後這張譜的遊玩次數：saved=true 或非正式局時才等於成績檔裡的次數
##   （重開 App 後有接續＝成績檔還在），正式局 saved=false 時是記憶體裡加過 1、沒進磁碟的數字）。
## 成績畫面的聲音：PlayMain 自己一個 Sfx 子節點（跟場景一起釋放）。cue → play(rel, 0 dB)（cue_lead＝輸出延遲，
##   Android 0.13 秒）；skipped → 播 don（不停別的，BGM 補發與 skipped 同一幀到也不會被蓋掉）；leaving → 先 stop_all 再播 don（離場硬切）。
##   BGM（Result.ogg）循環播放（Sfx.loop）。皮膚沒有 Sound/BGM/Result.ogg 等檔 → Sfx 不播、每個缺檔一局只印一行。每次播放印 `sfx: <相對路徑>`。
## 演奏畫面：成績畫面出現前放掉（release_view_then → release_play_view）：run_ended 時 session 已 stop()、離開是整個場景重載，不會再畫到它。
##   節點 free、session.view＝null、SkinLoader 放掉 Image/04.EnsoGame/ 與 Image/99.Common/ 底下的快取與咚醬三組（core／gogo／balloon）；
##   成績畫面要用的少數素材（魂槽、名牌）setup 時重新載入。成績畫面 setup 後印 `skin pack(result): …`（走包／退回 PNG 的張數）。

const COURSE_ORDER := ["oni", "ura", "hard", "normal", "easy"]
## S 鍵循環的練習速度
const SPEEDS := [1.0, 0.75, 0.5]
const PLAY_CONFIG := "play.json"
## play.json 刪不掉時，記下用過的那一份的指紋
const PLAY_CONFIG_USED := "user://play_json_used.txt"
const DON := "Sound/Taiko/0.Taiko/don.ogg"
const PERF_FILE := "perf.json"
## record 寫檔的資料夾（files/ 底下）
const RECORD_DIR := "records"
## hosted＋request 開不起來時給玩家看的訊息（left 的參數；選曲畫面原樣顯示）
const MSG_NO_SKIN := "この譜面はプレイできません（スキンが見つかりません）"
const MSG_BAD_CHART := "この譜面はプレイできません（譜面を読み込めません）"
const MSG_NO_COURSE := "この譜面はプレイできません（この難易度は使えません）"
const MSG_NO_AUDIO := "この譜面はプレイできません（音源を再生できません）"
const MSG_CANT_PLAY := "この譜面はプレイできません"
const PERF_WRITE_USEC := 10_000_000
## PerfLog 掉幀的格寬：目標 120Hz。不跟 DisplayServer 要：它回報的是模式的標稱值（S22+ 回 120.00001，實測週期 8.351ms），
## 而且開 App 那一刻可能還是 24Hz（實測）。T 偏短 0.2% 時 PerfLog 每局多算 0～3 格（實測）；離線重算腳本另用實測 T 重算。
const PERF_PERIOD_USEC := 1000000.0 / 120.0

signal left(message: String)

var hosted: bool = false
var preset_cfg: Dictionary = {}
var request: Dictionary = {}
var session: PlaySession = null

var _label: Label = null
var _hud: Label = null
var _speed_index: int = 0
var _presses: int = 0  # 實機驗收用：觸控鼓面真的有進來幾次
var _skin_warning: String = ""
var _perf: PerfLog = null  # null ＝ play.json 沒開 perf
var _perf_last_usec: int = -1  # 上一幀的時間；-1 ＝ 下一幀只記起點（剛開始、暫停剛結束）
var _perf_written_usec: int = 0
var _perf_done: bool = false  # 曲終寫過最後一次，之後不再記
var _perf_start_chart_s: float = NAN  # 第一個起點那一刻的譜面秒（逐幀序列第 k 個間隔的結束 ＝ 這裡＋前 k 個間隔的和）
var _perf_refresh_hz: Array = []  # DisplayServer.screen_get_refresh_rate()：開始一次、之後每次寫檔一次
var _cfg: Dictionary = {}
var _chart: TjaChart = null
var _course: String = ""
var _chart_key: String = ""  # ChartKey.of_file()；tja 讀不到是 ""（不寫成績；正式局結束時 push_warning）
var _tja_path: String = ""  # 這一局的 tja（只給上面那行警告用）
var _result: ResultScreen = null
var _result_sfx: Sfx = null
var _card: LoadCard = null  # 讀取卡（開局到退場播完）；皮膚沒有素材時一直是 null
var _leaving := false


func _ready() -> void:
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.add_theme_font_size_override("font_size", 40)
	add_child(_label)

	var picked := SkinPick.pick(Paths.skins_dir(Paths.PACKAGE))
	var skin_root: String = picked["root"]
	if skin_root.is_empty():
		var why := "找不到皮膚：%s/<皮膚名>/" % Paths.skins_dir(Paths.PACKAGE)
		if hosted and not request.is_empty():
			_give_up(null, MSG_NO_SKIN, why)  # 選曲來的：跟譜面開不起來一樣回選曲、顯示原因（選曲畫面沒皮膚也能用 plain）
		else:
			_fail(why)
		return
	var skin := SkinLoader.new(skin_root)
	# 內建與玩家皮膚走同一條載入路徑：missing() 會順便把素材預熱進快取，內建也要照做，只是缺項不報
	var missing := skin.missing()
	if picked["builtin"]:
		# hosted 時 `skin: builtin` 由 AppMain 選曲那邊印，這裡只在單獨跑時印
		if not hosted:
			_log("skin: builtin")
	elif not missing.is_empty():
		# 缺檔要列出來。手機上看不到 stdout，所以也掛在畫面上。
		_skin_warning = "皮膚缺 %d 項，最先缺的是 %s" % [missing.size(), missing[0]]
		print("皮膚缺 %d 項：%s" % [missing.size(), ", ".join(missing)])

	# 解析失敗、沒難度、音檔讀不到的曲子一律跳過，繼續找下一首
	var songs_root := Paths.songs_dir(Paths.PACKAGE)
	var cfg := preset_cfg if hosted else _play_config()
	var strict := not request.is_empty()  # 指定的那一張：要的難度沒有就是開不起來，不照 COURSE_ORDER 換
	var skipped := PackedStringArray()
	var give_up_msg := MSG_CANT_PLAY  # request 那一張開不起來時給玩家看的（日文）；中文細節在 skipped
	var with_card: Variant = null  # 皮膚有沒有讀取卡素材：第一次 load: begin 之後才查（會讀五張滿版圖，算進 load: card）
	for cand in candidates(songs_root, cfg, request):
		var dir: String = cand["dir"]
		var f: String = cand["file"]
		var want_course: String = cand["course"]
		var tja_path := dir.path_join(f)
		var chart := TjaParser.load_file(tja_path)
		if not chart.error.is_empty():
			skipped.append("%s：%s" % [f, chart.error])
			give_up_msg = MSG_BAD_CHART
			continue
		if strict and not chart.courses.has(want_course):
			skipped.append("%s：沒有 %s 這個難度" % [f, want_course])
			give_up_msg = MSG_NO_COURSE
			continue
		var course := want_course if chart.courses.has(want_course) else ""
		if course.is_empty() and not want_course.is_empty():
			push_warning("play.json 的 course=%s 在 %s 沒有，照原本順序選難度" % [want_course, f])
		for key in COURSE_ORDER if course.is_empty() else []:
			if chart.courses.has(key):
				course = key
				break
		if course.is_empty():
			skipped.append("%s：沒有可玩的難度" % f)
			give_up_msg = MSG_NO_COURSE
			continue
		print("load: begin")
		var load_usec := Time.get_ticks_usec()
		if with_card == null:
			with_card = LoadCard.is_available(skin)
		if with_card:
			_show_card(skin, chart)
			print("load: card %d" % ((Time.get_ticks_usec() - load_usec) / 1000))
			# 同步載入會卡住畫面 → 先讓卡片畫出一幀。這一幀還沒有 session：輸入由 session == null 擋掉
			await RenderingServer.frame_post_draw
			if _leaving or not is_inside_tree():
				return
			# 再等一幀才載入：Android＋gl_compatibility 的 buffer swap 在 GodotLib.step() 返回之後才做，
			# frame_post_draw 是在那之前發的——這時就同步載入的話，卡片那一幀還沒上屏就被卡住，玩家看到的是凍住的上一幀，
			# 載完才看到卡片。多等一幀，上一幀的 swap 已經做完（桌面／xvfb 在發訊號前就 swap，所以不用這一幀也正常；手機未在實機驗證）
			await get_tree().process_frame
			if _leaving or not is_inside_tree():
				return
		session = PlaySession.new()
		if cfg.get("record", false) == true:
			session.record = RunRecord.new()  # start() 之前設好：開局就清、之後每一下都收
		add_child(session)
		_raise_card()
		if cfg.get("auto", false) == true:
			session.auto = true  # start() 之前設好：start() 才會套重播腳本記的組（之後才 set_auto 是「中途開 AUTO」，不換組）
		var err := session.start(chart, course, dir, skin)
		if err != OK:
			skipped.append("%s：開不起來（%d，WAVE=%s）" % [f, err, chart.wave])
			give_up_msg = MSG_NO_AUDIO if err == ERR_CANT_OPEN or err == ERR_FILE_UNRECOGNIZED else MSG_CANT_PLAY
			session.queue_free()  # 開不起來的不留著：下一個候選等卡片那一幀也不可以有 session
			session = null
			continue
		print("load: ready %d" % ((Time.get_ticks_usec() - load_usec) / 1000))
		_cfg = cfg
		_chart = chart
		_course = course
		_chart_key = ChartKey.of_file(tja_path, course)
		_tja_path = tja_path
		session.run_ended.connect(_on_run_ended.bind(skin))
		_label.hide()
		session.hud.drum_pressed.connect(func(_side: int, _outer: bool) -> void: _presses += 1)
		_add_hud()
		if _card != null:
			_raise_card()
			_card.finished.connect(_drop_card.bind(skin))
			_card.start_exit()
		if cfg.get("auto", false) == true:
			session.set_auto(true)
			# 除錯 HUD 的字會蓋住時間碼第二列與遊戲畫面左上角，藏起來
			_hud.hide()
		if cfg.get("perf", false) == true:
			_perf = PerfLog.new(PERF_PERIOD_USEC)
			_perf_written_usec = Time.get_ticks_usec()
			_perf_refresh_hz.append(DisplayServer.screen_get_refresh_rate())
			session.finished.connect(func(_s: Judge.Summary) -> void:
				_write_perf(true)
				_perf_done = true
				print("perf final %s" % JSON.stringify(_perf.summary())))
		print("playing %s [%s] wave=%s auto=%s perf=%s" % [chart.title, course, chart.wave, session.auto, _perf != null])
		print("settings: %s applied_offset_ms=%.2f" % [Settings.summary(Settings.load_default().values), session.clock.user_offset * 1000.0])
		if not skipped.is_empty():
			print("跳過 %d 首：%s" % [skipped.size(), ", ".join(skipped)])
		return
	if hosted and strict:
		_give_up(skin, give_up_msg, ", ".join(skipped))
		return
	if _card != null:
		_drop_card(skin)
	_fail("%s 下找不到可玩的譜面\n跳過了 %d 首：\n%s" % [songs_root, skipped.size(), "\n".join(skipped)])


## 蓋上讀取卡（第一次建、之後換曲名）。畫在最上層
func _show_card(skin: SkinLoader, chart: TjaChart) -> void:
	if _card == null:
		_card = LoadCard.new()
		add_child(_card)
	_card.setup(skin, chart.title, chart.subtitle)  # 跟演奏畫面的曲名同一個欄位（TjaParser 已經 *JA 優先）
	_raise_card()


## 讀取卡一直排在最後（PlayMain 不是 CanvasItem，子節點照樹的順序畫：後加的 session、HUD 會蓋在卡片上）
func _raise_card() -> void:
	if _card != null:
		move_child(_card, -1)


## 拿掉讀取卡（退場播完，或全部候選都開不起來），連同它在皮膚快取裡的貼圖
func _drop_card(skin: SkinLoader) -> void:
	if _card == null:
		return
	_card.queue_free()
	_card = null
	release_card_textures(skin)


## 放掉讀取卡的貼圖：有包放 songloading 組，沒包（或包不能用）放五個 PNG 路徑（LoadCard.FILES）。
## SkinLoader.release() 註明「演奏中不要呼叫」，是怕演奏畫面要用的圖被拿掉、下一幀重讀（卡頓）。這裡安全：
## 演奏畫面與成績畫面都不用 Image/03.SongLoading/，之後不會再有人要 → 不會重讀；
## 拿掉只是從快取字典刪鍵，圖跟著卡片一起釋放（約 35MB，四張 1920×1080＋Plate）
static func release_card_textures(skin: SkinLoader) -> void:
	if skin.has_group_pack(SkinPack.GROUP_SONGLOADING):
		skin.release_group(SkinPack.GROUP_SONGLOADING)
	else:
		skin.release(LoadCard.FILES)


## 實機驗收用的小 HUD（看得到速度與判定有沒有進來）。
func _add_hud() -> void:
	_hud = Label.new()
	_hud.position = Vector2(20, 20)
	_hud.add_theme_font_size_override("font_size", 36)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 8)
	add_child(_hud)
	set_process(true)


func _process(_delta: float) -> void:
	if _perf != null:
		_perf_tick(Time.get_ticks_usec())
	if _hud == null or session == null or session.judge == null or session.view == null:
		return  # view 是 null＝演奏畫面已放掉（release_play_view），成績畫面期間 HUD 也是藏的
	var s := session.judge.summary()
	_hud.text = "%.2fx  t=%.1f  combo=%d  good=%d ok=%d bad=%d  roll=%d  tap=%d%s" % [
		session.speed, session.view.now, s.combo, s.good, s.ok, s.bad, s.roll_hits, _presses,
		"  [暫停]" if session.paused else ""]
	if not _skin_warning.is_empty():
		_hud.text += "\n" + _skin_warning


## 一局結束（PlaySession.run_ended，在 tick_at() 的 finished 之後同步發）。這個呼叫堆疊上不可換場景 → _leave() 延後
func _on_run_ended(kind: StringName, result: StringName, summary: Judge.Summary, skin: SkinLoader) -> void:
	if kind == &"practice":
		_leave()
		return
	session.set_input_enabled(false)
	var store := ScoreStore.load_default()
	var kiwami := Rules.kiwami_score(session.judge.playlist.notes, Rules.shinuchi_good(session.judge.course.master()))
	var data := ResultData.settle(store, _chart_key, kind, result, summary, kiwami,
		Time.get_date_string_from_system(), int(_cfg.get("prev_best", -1)))
	if kind == &"formal" and _chart_key.is_empty():
		push_warning("算不出譜面鍵（tja 讀不到），這一局沒有記成績：%s" % _tja_path)
	var plays := int(store.get_record(_chart_key).get("plays", 0))
	data.title = _chart.title
	data.subtitle = _chart.subtitle
	data.course = _course
	data.level = session.judge.course.level
	data.norma = Rules.norma(_course)
	if kind == &"formal" and session.record != null:
		_write_record(data)  # 要看演奏畫面的組，所以在放掉之前
	if _hud != null:
		_hud.hide()
	# 先放、再建成績畫面：它要用的少數素材（魂槽、名牌）setup 時重新載入
	release_view_then(session, skin, func() -> void:
		_result = ResultScreen.new()
		var setup_usec := Time.get_ticks_usec()
		_result.setup(data, skin)
		print("result: ready %d" % ((Time.get_ticks_usec() - setup_usec) / 1000)))
	# 成績畫面用到的貼圖有沒有漏包：演奏畫面放掉之後快取裡剩的幾乎只有成績畫面的
	print(skin.pack_report().replace("skin pack:", "skin pack(result):"))
	if not skin.motion_report().is_empty():
		print(skin.motion_report().replace("skin pack:", "skin pack(result):"))
	_result.cue_lead = PlaySession.output_latency(AudioServer.get_output_latency(), OS.get_name())
	_result_sfx = Sfx.new()
	add_child(_result_sfx)
	_result_sfx.setup(skin, false)
	var rels := PackedStringArray([DON])
	for c in ResultScreen.cues(data):
		rels.append(c["rel"])
	_result_sfx.preload_streams(rels)
	_result_sfx.loop(ResultScreen.BGM)  # 停在成績畫面比 BGM（約 31 秒）久也不沉默
	_result.cue.connect(func(rel: String) -> void: _result_sfx.play(rel, 0.0))
	_result.skipped.connect(func() -> void: _result_sfx.play(DON, 0.0))
	_result.leaving.connect(func() -> void:
		_result_sfx.stop_all()
		_result_sfx.play(DON, 0.0))
	_result.closed.connect(_leave)
	add_child(_result)
	print("result: kind=%s result=%s score=%d best_shown=%s saved=%s plays=%d" % [kind, result, data.score, data.best_shown, data.saved, plays])


## <dir>/<stamp>-<course>[-n].replay.json 與 .result.json；兩個檔任一個已存在就把 n 加到 2、3… 直到兩個都不存在
static func record_paths(dir: String, stamp: String, course: String) -> PackedStringArray:
	var n := 1
	var paths := PackedStringArray()
	while paths.is_empty() or FileAccess.file_exists(paths[0]) or FileAccess.file_exists(paths[1]):
		var base := dir.path_join("%s-%s%s" % [stamp, course, "" if n == 1 else "-%d" % n])
		paths = PackedStringArray([base + ".replay.json", base + ".result.json"])
		n += 1
	return paths


## 把這一局寫成 records/ 底下的兩個檔。失敗只 push_warning、什麼都不影響。stamp 空＝現在的本地時間（測試固定它）
func _write_record(data: ResultData, stamp := "") -> void:
	var dir := Paths.external_files_dir(Paths.PACKAGE).path_join(RECORD_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):
		push_warning("record 寫不進去：建不起資料夾 %s" % dir)
		return
	if stamp.is_empty():
		var t := Time.get_datetime_dict_from_system(false)
		stamp = "%04d%02d%02d-%02d%02d%02d" % [t["year"], t["month"], t["day"], t["hour"], t["minute"], t["second"]]
	var meta := {
		"chart": _tja_path.get_file(),
		"course": _course,
		# 實際套在時鐘上的延遲校正（毫秒）；乘除會帶浮點尾巴，取到 0.01ms
		"audio_offset_ms": snappedf(session.clock.user_offset * 1000.0, 0.01),
		"sets": session.view.current_sets() if session.view != null else {},
	}
	if session.judge.playlist.segments.size() > 1:
		# replay 檔的 notes／rolls 照局末的路線輸出，重播遇到換線又改用全良 → 這個檔重播不出原本的成績
		push_warning("record：這一局分岐換過線，錄到的檔不能重播：%s" % _tja_path.get_file())
	var back := session.record.time_regressions()
	if back["count"] > 0:
		push_warning("record：輸入時間回跳了 %d 次（最大 %.3f 秒），重播結果可能與原局不同：%s" % [back["count"], back["max_back"], _tja_path.get_file()])
	var paths := record_paths(dir, stamp, _course)
	var replay := JSON.stringify(session.record.to_replay_dict(session.judge, meta), "\t")
	var result := JSON.stringify(data.to_dict(), "\t")
	for entry in [[paths[0], replay], [paths[1], result]]:
		var problem := _store_checked(entry[0], entry[1])
		if not problem.is_empty():
			push_warning("record 寫不進去：%s（%s）" % [entry[0], problem])
			for p in paths:  # 不留半套：已寫好的與大小不對的殘檔都清掉
				if FileAccess.file_exists(p):
					DirAccess.remove_absolute(p)
			return
	print("record: wrote %s" % paths[0].get_file())


## 寫檔後確認：Android 上 FileAccess.get_error() 不反映寫入失敗，所以關檔後讀回大小對。成功回 ""，否則原因
static func _store_checked(path: String, text: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	f.store_string(text)
	f.close()
	return _size_problem(path, text.to_utf8_buffer().size())


## 檔案讀回來的位元組數不等於 want 回原因，否則 ""
static func _size_problem(path: String, want: int) -> String:
	var got := FileAccess.get_file_as_bytes(path).size()
	return "" if got == want else "寫出 %d 位元組、讀回 %d" % [want, got]


## 成績畫面出現前放掉演奏畫面：節點、它握的貼圖、這一局載的組與目錄（Image/04.EnsoGame/、Image/99.Common/＝名牌與咚醬），
## 放完才呼叫 setup（成績畫面 setup 時兩份貼圖不會同時在記憶體；測試靠這個順序釘住）。
## 之後 session.view 是 null：PlaySession.tick_at()／press_at() 開頭有 `view == null` 的提早返回（seek_to() 會把 process 開回來，
## 所以不能只靠 stop()＋set_input_enabled(false)）；那兩道（曲終時 tick_at 已 stop()、_on_run_ended 開頭 set_input_enabled(false)）照舊在。
## set_speed／seek／pause／重開等其他碰 view 的地方有 `view != null` 或 `_finished` 檢查。
## 同步 free，不 queue_free：後者要等這一幀結束。呼叫它的堆疊（PlaySession.tick_at 發 run_ended）不在 view 裡。
static func release_view_then(session: Node, skin: SkinLoader, setup: Callable) -> void:
	release_play_view(session, skin)
	setup.call()


## session 要有 view 屬性（PlaySession）；測試用假的 Node
static func release_play_view(session: Node, skin: SkinLoader) -> void:
	var view: Node = session.view
	if view == null:
		return
	session.view = null
	session.remove_child(view)
	view.free()
	skin.release_dirs(PackedStringArray([SkinLoader.IMG, "Image/99.Common/"]))
	for g in [FxChara.CORE_GROUP, FxChara.GOGO_GROUP, FxBalloonChara.GROUP]:
		skin.release_group(g)


## 離開這一局：重載整個場景（hosted 時改成發 left("")，由 host 換畫面）。只生效一次（成績畫面連點、練習局的 run_ended 後又點）。
## 延後到這一幀的呼叫堆疊結束：練習局是 tick_at() 裡 finished → run_ended 同步叫到這裡的（host 會在 left 的接收端 free 這個節點）
func _leave() -> void:
	if hosted:
		_emit_left("")
		return
	if _leaving:
		return
	_leaving = true
	get_tree().reload_current_scene.call_deferred()


## 要依序試的 tja：[{"dir", "file", "course"}]，course 空＝照 COURSE_ORDER 挑（_ready() 逐一解析、開不起來就換下一個）。
## req 非空（{"tja": 絕對路徑, "course": 難度鍵}）→ 只有那一張，cfg 的 song／course 不看。
## 否則：cfg.song 有且資料夾在 → 只有那個資料夾（找不到就 push_warning、照全部）；每個資料夾裡副檔名 .tja（不分大小寫）的檔，
## course 一律是 cfg.course（沒有就 ""；那張譜有沒有這個難度由 _ready() 判斷）。
static func candidates(songs_root: String, cfg: Dictionary, req: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not req.is_empty():
		var tja := str(req.get("tja", ""))
		out.append({"dir": tja.get_base_dir(), "file": tja.get_file(), "course": str(req.get("course", ""))})
		return out
	var dirs := _dirs(songs_root)
	var want_song := str(cfg.get("song", ""))
	if not want_song.is_empty():
		if DirAccess.dir_exists_absolute(songs_root.path_join(want_song)):
			dirs = PackedStringArray([songs_root.path_join(want_song)])
		else:
			push_warning("play.json 的 song 找不到：%s，照原本規則選曲" % songs_root.path_join(want_song))
	var want_course := str(cfg.get("course", ""))
	for dir in dirs:
		for f in _files(dir):
			if f.to_lower().ends_with(".tja"):
				out.append({"dir": dir, "file": f, "course": want_course})
	return out


## 返回鍵（host 轉來的；回 true＝吃掉）。成績畫面顯示中、讀取卡還在（含退場播放中）→ 不動作；
## 演奏中沒暫停 → 暫停；暫停中 → 離開（不走 run_ended：不結算、不寫成績、不出成績畫面；音樂 pause() 已停，
## host 收到 left 後 free 整棵，AudioStreamPlayer 是 session 的子節點、一起走）。
## 沒有 session（_fail() 的錯誤字樣）也離開，host 才回得去。
func back() -> bool:
	if _result != null or _card != null:
		return true
	if session != null and not session.paused:
		session.pause()
		return true
	_leave()
	return true


## hosted＋request 那一張開不起來：拿掉讀取卡、延後發 left(message)，不走 _fail()。跟 _leave() 共用只生效一次。
## message 給玩家看（日文，MSG_*）；detail 是中文細節，只進 log
func _give_up(skin: SkinLoader, message: String, detail: String) -> void:
	if _card != null and skin != null:
		_drop_card(skin)
	push_warning("選曲來的譜面開不起來：%s" % detail)
	_emit_left(message)


func _emit_left(message: String) -> void:
	if _leaving:
		return
	_leaving = true
	left.emit.call_deferred(message)


func _unhandled_input(event: InputEvent) -> void:
	if _result != null:
		return  # 成績畫面顯示中：S 鍵不變速
	if session == null or not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	if (event as InputEventKey).keycode == KEY_S:
		_speed_index = (_speed_index + 1) % SPEEDS.size()
		session.set_speed(SPEEDS[_speed_index])
		print("speed=%.2f" % session.speed)


## 幀間隔用 ticks 自己算，不用 _process 的 delta（引擎預設的 delta_smoothing 會把抖動抹平）。
## 暫停中不記，繼續後的第一幀只當起點（不然暫停的那段會被記成一個超長幀）。
func _perf_tick(now: int) -> void:
	if _perf_done or session.paused:
		_perf_last_usec = -1
		return
	if _perf_last_usec >= 0:
		_perf.add(now - _perf_last_usec)
	elif is_nan(_perf_start_chart_s):
		_perf_start_chart_s = session.clock.time(now)  # view.now 在第一幀還沒更新（實測 0.0）
	_perf_last_usec = now
	if now - _perf_written_usec >= PERF_WRITE_USEC:
		_write_perf()
		_perf_written_usec = now


## final：曲終那一次另附逐幀序列（約 15000 筆，只在曲終寫，演奏中每 10 秒那幾次只寫統計）
func _write_perf(final: bool = false) -> void:
	_perf_refresh_hz.append(DisplayServer.screen_get_refresh_rate())
	var out := _perf.summary()
	out["refresh_hz"] = _perf_refresh_hz
	out["start_chart_s"] = null if is_nan(_perf_start_chart_s) else _perf_start_chart_s  # JSON 寫不出 NaN
	if final:
		out["deltas_usec"] = Array(_perf.deltas())
		# 最後一個間隔結束那一刻的譜面秒。報告用它往回推：用 start_chart_s 往後加，實測整段偏晚 0.1～0.13 秒
		# （推測是開頭 SongClock 第一次對上音訊時跳了一下（>RESYNC），未確認）
		out["end_chart_s"] = session.clock.time(_perf_last_usec) if _perf_last_usec >= 0 else null
	var path := Paths.external_files_dir(Paths.PACKAGE).path_join(PERF_FILE)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("perf.json 寫不進去：%s（%s）" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(out, "\t" if not final else ""))


func _play_config() -> Dictionary:
	return take_play_config(Paths.external_files_dir(Paths.PACKAGE).path_join(PLAY_CONFIG), PLAY_CONFIG_USED)


## 讀 play.json 並把它用掉（只用一次）。讀不到、壞掉、不是物件 → 空字典（＝沒有這個檔），壞的也照樣用掉。
## 用掉＝刪檔；刪不掉（權限、儲存空間怪狀況）就把這一份的指紋（md5＋修改時間）寫進 used_marker，
## 之後再看到同一份一律忽略，換一份新的（下一次比對）才照用。
## 不用 JSON.parse_string：壞檔時它會印 ERROR，這裡壞檔是預期內的情況。
static func take_play_config(path: String, used_marker: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var mark := "%s %d" % [FileAccess.get_md5(path), FileAccess.get_modified_time(path)]
	var text := FileAccess.get_file_as_string(path)
	var used := FileAccess.file_exists(used_marker) and FileAccess.get_file_as_string(used_marker) == mark
	if DirAccess.remove_absolute(path) != OK:
		push_warning("play.json 刪不掉，記下指紋、下次忽略同一份：%s" % path)
		var f := FileAccess.open(used_marker, FileAccess.WRITE)
		if f == null:
			push_warning("play.json 的指紋也寫不進去：%s（%s）" % [used_marker, error_string(FileAccess.get_open_error())])
		else:
			f.store_string(mark)
	if used:
		push_warning("play.json 這一份已經用過，忽略：%s" % path)
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("play.json 讀不懂，當作沒有：%s" % path)
		return {}
	print("play.json（已用掉）：%s" % JSON.stringify(json.data))
	return json.data


func _fail(msg: String) -> void:
	push_error(msg)
	_label.text = msg


static func _dirs(root: String) -> PackedStringArray:
	var out := PackedStringArray()
	var da := DirAccess.open(root)
	if da == null:
		return out
	for d in da.get_directories():
		out.append(root.path_join(d))
	return out


static func _files(dir: String) -> PackedStringArray:
	var da := DirAccess.open(dir)
	return PackedStringArray() if da == null else da.get_files()


## 測試縫：log 行（手機上看 logcat）
func _log(line: String) -> void:
	print(line)
