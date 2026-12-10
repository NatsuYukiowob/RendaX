class_name FxMob
extends FxComponent
## 滿魂時下段兩側的觀眾。
## 皮膚：Mob/<組>/Anime.aup2（1920×1080 全畫面場景）＋Config.json（mobInEndFrame、mobLoopEndFrame）。用的那組是 **Mob/0**（神轎與人群，
## fever_effect1 01–16.png）；Mob/1 是另一批角色。
##
## - 時鐘：**實際時間**（clock.age_of），但速度不是 aup2 的 60fps：FPS＝72.9 格／秒。In 40 格約 2 拍（BPM 220 時 1.2222 格／幀）；
##   寫成實際時間的常數，跟拍子的關係未確認（換 BPM 可能不對）。
## - 段落（照 Config.json）：[0, mobInEndFrame) 是 In（滿魂那一刻起播一次），之後在 [mobInEndFrame, mobLoopEndFrame) 循環，
##   掉下來那一刻從 mobLoopEndFrame 播 End 到場景結尾，播完不畫。
##   Mob/0 的 End 80–99 格跟循環長得一樣（20 格＝16.5 幀）、End 播完就是 In 第 0 格：沒有「消失」的幀，End 剛好播完就接 In。
## - 持續狀態從 ctx.judge 推（魂槽 ≥ 100）；&"gauge" 事件只取時刻。seek／A-B 進滿魂中：直接循環、不補播 In（之後掉下來照播 End）；掉下來之後 seek：不補播 End。
##   In 播到一半掉下來、End 播到一半又滿：各自從頭（未確認）。
## - 位置：場景左上在畫面 (0,0)，超出畫面的部分由 Aup2Stack 裁掉。不透明鼓面也照畫（2026-11-14：只有舞者不載）。
## - 上下：LOWER 層、footer 之上、舞者之上；放在火柱下（未確認）。
## - 缺 Config.json（或沒有 aup2）→ 不載、不畫。

const MOB := SkinLoader.IMG + "Mob/"
## aup2 每實際秒幾格（見檔頭）
const FPS := 72.9

var _stack := Aup2Stack.new()
var _in_end := 0
var _loop_end := 0
var _full_t: float = -INF  # 最近一次滿魂（譜面秒）；-INF＝沒看到（seek 進來）
var _drop_t: float = -INF  # 最近一次從滿魂掉下來
var _in_loop := false  # reset 當下已經滿魂（seek 進來、不知道哪時開始的）→ 當成早就在循環；掉下來時還是要播 End


func layer() -> int:
	return EnsoView.Layer.LOWER


func uses_sets() -> bool:
	return true


## 滿魂才用，但它是曲中切換：開曲就載（有可以打的音符才可能滿魂）
func setup(c: FxContext) -> void:
	super(c)
	_stack = Aup2Stack.new()
	_in_end = 0
	_loop_end = 0
	reset()
	if c.skin == null or not c.can_reach_combo(1):
		return
	var dir := MOB + str(int(c.sets.get("mob", 0)))
	var cfg := c.skin.config(dir)
	if cfg.is_empty():
		return
	var st := Aup2Stack.from_dir(c.skin, dir)  # in_end 0：段落這裡自己算好再給格數
	if st.is_empty():
		return
	var length := st.scenes[0].length
	_in_end = clampi(int(cfg.get("mobInEndFrame", 0)), 0, length - 1)
	_loop_end = clampi(int(cfg.get("mobLoopEndFrame", length)), _in_end + 1, length)
	_stack = st
	for p in textures():
		tex(p)


func on_event(ev: Dictionary) -> void:
	if ev["type"] != &"gauge":
		return
	var t := float(ev["t"])
	if bool(ev["full"]):
		if _full_t == -INF or _drop_t > _full_t:
			_full_t = t
			_in_loop = false
	elif _full_t != -INF and _full_t > _drop_t:
		_drop_t = t
	elif _in_loop:
		_drop_t = t  # seek 進滿魂中、之後才掉：不知道何時滿的，End 照播
		_in_loop = false


func reset() -> void:
	_full_t = -INF
	_drop_t = -INF
	_in_loop = ctx != null and ctx.judge != null and ctx.judge.summary().gauge >= 100.0


func draw_list(clock: FxClock) -> Array[Dictionary]:
	if _stack.is_empty():
		return [] as Array[Dictionary]
	var full := ctx.judge != null and ctx.judge.summary().gauge >= 100.0
	var f := -1
	if full:
		var loop_len := _loop_end - _in_end
		if _full_t != -INF and _full_t > _drop_t:
			var a := _cell(clock.age_of(_full_t))
			f = a if a < _in_end else _in_end + posmod(a - _in_end, loop_len)
		else:
			f = _in_end + posmod(_cell(clock.real), loop_len)  # seek 進來：循環段，相位不重要
	elif _drop_t != -INF and _drop_t >= _full_t:
		var e := _loop_end + _cell(clock.age_of(_drop_t))
		if e < _stack.scenes[0].length:
			f = e
	if f < 0:
		return [] as Array[Dictionary]
	return _stack.draw_list(f, Vector2.ZERO)


func textures() -> PackedStringArray:
	return _stack.files()


## 實際秒 → 第幾格（負的夾 0；剛好在格邊界加 eps，同 anim_frame）
static func _cell(sec: float) -> int:
	return maxi(int(floor(sec * FPS + 1e-3)), 0)
