extends GutTest

# 試聽：focus 之後過 DWELL 才在 WorkerThreadPool 載、載完才播；換路徑／cancel 停播；節點被 free 時不出錯。
# 時間由測試叫 advance(dt) 推（PreviewPlayer 沒有 _process：SongSelect 每幀叫它）。
# loader 換成假的：在 worker 執行緒被叫、記下路徑、回一段 1 秒的 AudioStreamWAV。gate 有給時先等號誌（測「載入中」用）。

const DT := 1.0 / 60.0
const DWELL := 0.5   # 不讀 PreviewPlayer.DWELL


class FakeLoader extends RefCounted:
	var calls: Array[String] = []
	var done: Array[String] = []
	var mutex := Mutex.new()
	var gate: Semaphore = null
	var result_null := false
	var delay_msec := 0

	func load_audio(path: String) -> AudioStream:
		mutex.lock()
		calls.append(path)
		mutex.unlock()
		if gate != null:
			gate.wait()
		if delay_msec > 0:
			OS.delay_msec(delay_msec)
		var out: AudioStream = null
		if not result_null:
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = 44100
			var data := PackedByteArray()
			data.resize(44100 * 2)  # 1 秒、單聲道、靜音
			w.data = data
			out = w
		mutex.lock()
		done.append(path)
		mutex.unlock()
		return out

	func n_calls() -> int:
		mutex.lock()
		var n := calls.size()
		mutex.unlock()
		return n

	func n_done() -> int:
		mutex.lock()
		var n := done.size()
		mutex.unlock()
		return n


var _gates: Array[Semaphore] = []


func after_each() -> void:
	# 紅的測試也不可以讓 worker 卡在號誌上（整套會掛住）
	for g in _gates:
		for i in 8:
			g.post()
	_gates.clear()


func _pp(fake: FakeLoader) -> PreviewPlayer:
	var p := PreviewPlayer.new()
	p.loader = fake.load_audio
	add_child_autofree(p)
	watch_signals(p)
	return p


func _gate(fake: FakeLoader) -> Semaphore:
	fake.gate = Semaphore.new()
	_gates.append(fake.gate)
	return fake.gate


func _run(p: PreviewPlayer, sec: float) -> void:
	var n := ceili(sec / DT)
	for i in n:
		p.advance(DT)


## worker 做完之前不推時間（推了就會被 advance 收走）
func _wait_done(fake: FakeLoader, n := 1) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while fake.n_done() < n and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)


## 等 WorkerThreadPool 真的把工作標成完成（fake 的 done 是在 return 之前記的，那時工作可能還沒結束）
func _wait_task(p: PreviewPlayer) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while not p.job_done() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	assert_true(p.job_done(), "前提：工作真的完成了、還沒被收")


## 讓 advance 收到結果：等 worker 做完再推一幀
func _finish_load(p: PreviewPlayer, fake: FakeLoader, n := 1) -> void:
	_wait_done(fake, n)
	var deadline := Time.get_ticks_msec() + 3000
	while p.loading() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		p.advance(DT)


func test_default_loader_and_bus() -> void:
	var p := PreviewPlayer.new()
	add_child_autofree(p)
	assert_eq(p.loader, Callable(SkinLoader.load_audio), "預設＝SkinLoader.load_audio")
	assert_eq(PreviewPlayer.DWELL, DWELL)
	assert_ne(p.player().bus, &"Music", "不可走 Music bus（演奏的時鐘讀那條）")


func test_no_load_before_dwell() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, 0.3)
	assert_false(p.loading(), "0.3 秒：還沒開始載")
	p.cancel()
	_run(p, 1.0)
	OS.delay_msec(50)
	assert_eq(fake.n_calls(), 0, "DWELL 之前 cancel → loader 沒被叫")
	# 對照：放滿 DWELL 才叫
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL - 0.05)
	OS.delay_msec(50)
	assert_eq(fake.n_calls(), 0, "還差一點")
	_run(p, 0.1)
	_finish_load(p, fake)
	assert_eq(fake.calls, ["/a.ogg"] as Array[String])
	assert_true(p.is_playing())


func test_only_the_last_focus_is_loaded() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, 0.3)
	p.focus("/b.ogg", 0.0)
	_run(p, 0.3)
	OS.delay_msec(50)
	assert_eq(fake.n_calls(), 0, "換路徑重新計時：B 才 0.3 秒")
	_run(p, 0.3)
	_finish_load(p, fake)
	assert_eq(fake.calls, ["/b.ogg"] as Array[String], "只載 B")
	assert_true(p.is_playing())
	assert_signal_emit_count(p, "started", 1)


func test_late_result_after_cancel_is_dropped() -> void:
	for how in ["cancel", "focus-empty", "other-path"]:
		var fake := FakeLoader.new()
		var gate := _gate(fake)
		# 每輪自己 free：不用 add_child_autofree／watch_signals（GUT 握著已 free 的物件會在收尾時卡住）
		var p := PreviewPlayer.new()
		p.loader = fake.load_audio
		add_child(p)
		var n := {"started": 0, "stopped": 0}
		p.started.connect(func() -> void: n["started"] += 1)
		p.stopped.connect(func() -> void: n["stopped"] += 1)
		p.focus("/a.ogg", 0.0)
		_run(p, DWELL + 0.05)
		assert_true(p.loading(), "%s：載入中" % how)
		match how:
			"cancel":
				p.cancel()
			"focus-empty":
				p.focus("", 0.0)
			"other-path":
				p.focus("/b.ogg", 0.0)
		gate.post()
		_wait_done(fake)
		_run(p, 0.1)   # 結果到了（B 還沒滿 DWELL）
		assert_false(p.is_playing(), "%s：晚到的結果不播" % how)
		assert_false(p.player().playing, "%s：player 沒在播" % how)
		assert_null(p.player().stream, "%s：解好的檔沒留著" % how)
		assert_eq(n["started"], 0, "%s：started 不發" % how)
		assert_eq(n["stopped"], 0, "%s：沒在播 → 不發 stopped" % how)
		if how == "other-path":
			gate.post()
			_run(p, DWELL)
			_finish_load(p, fake, 2)
			assert_eq(fake.calls, ["/a.ogg", "/b.ogg"] as Array[String])
			assert_true(p.is_playing(), "B 照常播")
		for i in 4:
			gate.post()   # free 會等 worker：紅的時候也不可以卡在號誌上
		remove_child(p)
		p.free()
	assert_engine_error_count(0)


func test_freed_while_loading_is_safe() -> void:
	# (1) worker 還在 loader 裡（號誌放行後還要 80 ms）就同步 free
	var fake := FakeLoader.new()
	var gate := _gate(fake)
	fake.delay_msec = 80
	var p := PreviewPlayer.new()
	p.loader = fake.load_audio
	add_child(p)
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL + 0.05)
	assert_true(p.loading(), "前提：載入中")
	gate.post()
	var u := Time.get_ticks_usec()
	remove_child(p)
	p.free()
	gut.p("free 等 worker：%.1f ms" % ((Time.get_ticks_usec() - u) / 1000.0))
	assert_eq(fake.n_done(), 1, "free 會等到 worker 做完（引擎結束時有沒收的工作會 abort）")
	# (2) 結果剛到（worker 做完、還沒被 advance 收）的同一幀同步 free
	var fake2 := FakeLoader.new()
	var gate2 := _gate(fake2)
	var p2 := PreviewPlayer.new()
	p2.loader = fake2.load_audio
	add_child(p2)
	p2.focus("/b.ogg", 0.0)
	_run(p2, DWELL + 0.05)
	gate2.post()
	_wait_task(p2)
	var wr: WeakRef = weakref(p2.player())
	remove_child(p2)
	p2.free()
	assert_null(wr.get_ref(), "player 跟著走")
	# (3) 延後的 free 也一樣
	var fake3 := FakeLoader.new()
	var gate3 := _gate(fake3)
	var p3 := PreviewPlayer.new()
	p3.loader = fake3.load_audio
	add_child(p3)
	p3.focus("/c.ogg", 0.0)
	_run(p3, DWELL + 0.05)
	p3.queue_free()
	gate3.post()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(p3))
	assert_engine_error_count(0)


func test_same_path_does_not_restart() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, 0.3)
	p.focus("/a.ogg", 0.0)
	_run(p, 0.25)
	_finish_load(p, fake)
	assert_true(p.is_playing(), "同一個路徑重複叫：計時不重來（0.3＋0.25 秒就開始）")
	var pos := p.player().get_playback_position()
	p.focus("/a.ogg", 0.0)
	_run(p, 0.1)
	assert_true(p.is_playing())
	assert_eq(fake.n_calls(), 1, "播著時再叫不重載")
	assert_signal_emit_count(p, "started", 1)
	assert_signal_emit_count(p, "stopped", 0)
	assert_gte(p.player().get_playback_position(), pos, "沒有從頭再來")


func test_missing_or_unreadable_audio_is_quiet() -> void:
	var fake := FakeLoader.new()
	fake.result_null = true
	var p := _pp(fake)
	p.focus("/missing.ogg", 0.0)
	_run(p, DWELL + 0.05)
	_finish_load(p, fake)
	assert_eq(fake.n_calls(), 1)
	assert_false(p.is_playing())
	assert_false(p.player().playing)
	assert_signal_emit_count(p, "started", 0)
	p.focus("/missing.ogg", 0.0)
	_run(p, DWELL * 2)
	assert_eq(fake.n_calls(), 1, "同一個讀不到的檔不重試")
	p.cancel()
	assert_signal_emit_count(p, "stopped", 0)
	assert_engine_error_count(0)
	# 真的 loader、不存在的路徑
	var p2 := PreviewPlayer.new()
	add_child_autofree(p2)
	p2.focus("/nonexistent/none.ogg", 0.0)
	_run(p2, DWELL + 0.05)
	var deadline := Time.get_ticks_msec() + 3000
	while p2.loading() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		p2.advance(DT)
	assert_false(p2.is_playing())
	assert_engine_error_count(0)


func test_plays_from_demostart_or_zero_and_loops_from_demostart() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.focus("/a.ogg", 0.6)
	_run(p, DWELL + 0.05)
	_finish_load(p, fake)
	assert_true(p.player().playing)
	assert_eq(p.start_pos(), 0.6, "從 demostart")
	assert_gte(p.player().get_playback_position(), 0.55)
	assert_signal_emit_count(p, "started", 1)
	# 播完 → 從 demostart 再來（WAV 1 秒；從 0.6 起約 0.4 秒播完）
	var deadline := Time.get_ticks_msec() + 2000
	var looped := false
	var last := p.player().get_playback_position()
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if not p.player().playing:
			continue   # 播完到 finished 之間（位置讀成 0、還沒重播）
		var now := p.player().get_playback_position()
		if now + 0.1 < last:
			looped = true
			break
		last = now
	assert_true(looped, "播完又從頭（位置往回跳）")
	assert_true(p.player().playing, "還在播")
	assert_gte(p.player().get_playback_position(), 0.55, "回到 demostart，不是 0")
	# demostart 超過長度 → 從 0
	p.focus("/b.ogg", 5.0)
	_run(p, DWELL + 0.05)
	_finish_load(p, fake, 2)
	assert_eq(p.start_pos(), 0.0, "demostart 超過長度 → 0")
	assert_signal_emit_count(p, "stopped", 1, "換路徑停掉 A 發一次")
	assert_signal_emit_count(p, "started", 2)


func test_cancel_stops_and_emits_stopped_once() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL + 0.05)
	_finish_load(p, fake)
	assert_true(p.is_playing())
	p.cancel()
	assert_false(p.is_playing())
	assert_false(p.player().playing)
	assert_null(p.player().stream, "一次最多留一個解好的音檔：停了就放掉")
	assert_signal_emit_count(p, "stopped", 1)
	p.cancel()
	assert_signal_emit_count(p, "stopped", 1, "沒在播 → 不再發")


func test_not_in_tree_does_not_play() -> void:
	var fake := FakeLoader.new()
	var gate := _gate(fake)   # 號誌擋住 worker：_run 的最後幾幀不會在樹上就把結果收走
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL + 0.05)
	gate.post()
	_wait_task(p)
	remove_child(p)
	p.advance(DT)
	assert_false(p.job_done(), "這一幀真的收了結果")
	assert_false(p.is_playing(), "結果到時節點不在樹上 → 不播")
	assert_signal_emit_count(p, "started", 0)
	add_child(p)


func test_silent_never_loads() -> void:
	var fake := FakeLoader.new()
	var p := _pp(fake)
	p.silent = true
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL * 3)
	OS.delay_msec(50)
	assert_eq(fake.n_calls(), 0)
	assert_eq(p.focused(), "/a.ogg", "silent 也記得目前停在哪（SongSelect 的測試看這個）")
	assert_false(p.is_playing())


func test_one_long_frame_does_not_skip_the_dwell() -> void:
	# setup 那一幀（讀皮膚、預載音效）可能很長：那一幀的 delta 不可以一口氣吃掉 DWELL
	var fake := FakeLoader.new()
	var gate := _gate(fake)   # 號誌擋住 worker：載完會被後面的幀收走，loading() 就變 false
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	p.advance(1.0)
	assert_false(p.loading(), "一幀 1 秒：夾成 0.1 秒")
	_run(p, DWELL - 0.15)
	assert_false(p.loading())
	_run(p, 0.1)
	assert_true(p.loading())
	gate.post()
	_finish_load(p, fake)


## 一次只有一個工作：舊的（A）還在跑時新路徑（B）的 DWELL 到了也不開第二個；A 收完才讀 B
func test_second_load_waits_for_the_first_job() -> void:
	var fake := FakeLoader.new()
	var gate := _gate(fake)
	var p := _pp(fake)
	p.focus("/a.ogg", 0.0)
	_run(p, DWELL + 0.05)
	assert_true(p.loading())
	p.focus("/b.ogg", 0.0)
	_run(p, DWELL + 0.2)
	OS.delay_msec(50)
	assert_eq(fake.n_calls(), 1, "A 沒收完：B 不開始讀")
	assert_true(p.loading(), "B 的 DWELL 過了、等著讀")
	assert_false(p.is_playing())
	gate.post()
	gate.post()
	_finish_load(p, fake, 2)
	assert_eq(fake.calls, ["/a.ogg", "/b.ogg"] as Array[String], "A 收完才讀 B")
	assert_true(p.is_playing())
	assert_signal_emit_count(p, "started", 1, "只有 B 開播")
