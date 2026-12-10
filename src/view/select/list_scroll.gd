class_name ListScroll
extends RefCounted
## 選曲清單的捲動模型（純數值，不碰節點）。
## pos＝中間那條的索引（可小數，永遠在 [0, count-1]）；往上拖（y 變小）pos 變大。
## 畫面端：觸控事件呼叫 press/drag/release，每個 frame 呼叫 advance(delta)。

## 中間那條換了（一次換一條發一次，reset() 不發）。
signal stepped(index: int)

const PITCH := 135.0     ## 基準座標，一條的間距
const TAP_SLOP := 24.0   ## 按下到放開移動小於這個距離算點一下

# --- 手感常數（最後手調；都在這裡）---
const FRICTION := 3.0        ## 慣性速度衰減率（1/s）；越小滑越遠。滑行距離約 速度/FRICTION 條
const MAX_SPEED := 80.0      ## 放手速度上限（條/秒），避免一甩衝到底
const VELOCITY_BLEND := 0.35 ## 拖曳時速度的平滑係數（每 frame 取新樣本的比例）；越大越跟手、越雜
const SNAP_SPEED := 2.0      ## 慣性降到這個速度（條/秒）就改用吸附
const SNAP_OMEGA := 14.0     ## 吸附彈簧的自然頻率（rad/s），臨界阻尼；越大吸得越快
const MAX_DELTA := 0.1       ## advance 的 delta 上限（秒）
const SUBSTEP := 1.0 / 240.0 ## 吸附彈簧的積分步長，大 delta 也穩定
const EPS_POS := 0.001       ## 距目標小於這個就視為到了
const EPS_VEL := 0.01        ## 速度小於這個就視為停了
const DEFAULT_FRAME := 1.0 / 120.0 ## 還沒 advance 過時，放手那刻估速度用的 frame 長度

enum Mode { IDLE, DRAG, INERTIA, SNAP }

var count := 0
var pos := 0.0

var _mode := Mode.IDLE
var _vel := 0.0          # 條/秒
var _target := 0.0       # SNAP 的目標索引
var _last_y := 0.0
var _start_y := 0.0
var _moved := 0.0        # 這次按下以來離按下點的最大距離（像素）
var _last_delta := DEFAULT_FRAME ## 最近一次 advance 的 delta
var _pending := 0.0      # 上個 advance 以來拖了幾條

func reset(count_: int, index: int) -> void:
	count = maxi(count_, 0)
	pos = clampf(float(index), 0.0, float(maxi(count - 1, 0)))
	_mode = Mode.IDLE
	_vel = 0.0
	_pending = 0.0
	_target = pos

func center() -> int:
	if count == 0:
		return -1
	return clampi(roundi(pos), 0, count - 1)

func settled() -> bool:
	return _mode == Mode.IDLE

## 唯讀：正在吸附（朝某個整數位置收）時回那個目標索引，否則 NAN（選曲畫面拿來偵測「吸附開始」；不影響任何行為）
func snap_target() -> float:
	return _target if _mode == Mode.SNAP else NAN

## 真的在動：慣性滑行中，或吸附／scroll_to 離目標還超過半條。這時按下去只是讓它停（畫面端不觸發點擊）。
## 拖曳中、停著、吸附的最後半條都是 false（吸附尾巴要 0.5 秒以上才 settled，看起來早就停了）
func moving() -> bool:
	return _mode == Mode.INERTIA or (_mode == Mode.SNAP and absf(_target - pos) > 0.5)

func press(y: float) -> void:
	_mode = Mode.DRAG
	_vel = 0.0
	_pending = 0.0
	_last_y = y
	_start_y = y
	_moved = 0.0

func drag(y: float) -> void:
	if _mode != Mode.DRAG:
		return
	var d := (_last_y - y) / PITCH
	_last_y = y
	_moved = maxf(_moved, absf(y - _start_y))
	var before := pos
	_set_pos(pos + d)
	_pending += pos - before

## true＝這次按下到放開移動不到 TAP_SLOP（算點一下）。
func release() -> bool:
	if _mode != Mode.DRAG:
		return false
	var tap := _moved < TAP_SLOP
	# 放手那個 frame 還沒被 advance 折進速度的拖曳，也要算進去
	if _pending != 0.0:
		_vel = lerpf(_vel, _pending / _last_delta, VELOCITY_BLEND)
		_pending = 0.0
	_vel = clampf(_vel, -MAX_SPEED, MAX_SPEED)
	if tap:
		_vel = 0.0  # 點一下的小抖動不當慣性
	if absf(_vel) >= SNAP_SPEED:
		_mode = Mode.INERTIA
	else:
		_begin_snap(roundf(pos))
	return tap

func scroll_to(index: int) -> void:
	if count == 0:
		return
	_vel = 0.0
	_begin_snap(float(clampi(index, 0, count - 1)))

func advance(delta: float) -> void:
	delta = minf(delta, MAX_DELTA)
	if delta <= 0.0 or count == 0:
		return
	_last_delta = delta
	match _mode:
		Mode.DRAG:
			var inst := _pending / delta
			_vel = lerpf(_vel, inst, VELOCITY_BLEND)
			_pending = 0.0
		Mode.INERTIA:
			_advance_inertia(delta)
		Mode.SNAP:
			_advance_snap(delta)

func _advance_inertia(delta: float) -> void:
	var k := exp(-FRICTION * delta)
	_set_pos(pos + _vel * (1.0 - k) / FRICTION)  # 速度衰減的積分，不受 delta 影響
	_vel *= k
	# 頂到邊就不再往外推
	if (_vel > 0.0 and pos >= float(count - 1)) or (_vel < 0.0 and pos <= 0.0):
		_vel = 0.0
	if absf(_vel) < SNAP_SPEED:
		_begin_snap(roundf(pos))

func _begin_snap(target: float) -> void:
	_target = target
	_mode = Mode.SNAP
	if absf(pos - _target) < EPS_POS and absf(_vel) < EPS_VEL:
		_finish()

func _advance_snap(delta: float) -> void:
	var t := delta
	while t > 0.0:
		var h := minf(t, SUBSTEP)
		t -= h
		# 臨界阻尼彈簧（半隱式 Euler）
		var acc := SNAP_OMEGA * SNAP_OMEGA * (_target - pos) - 2.0 * SNAP_OMEGA * _vel
		_vel += acc * h
		_set_pos(pos + _vel * h)
	if absf(pos - _target) < EPS_POS and absf(_vel) < EPS_VEL:
		_finish()

func _finish() -> void:
	_set_pos(_target)
	_vel = 0.0
	_mode = Mode.IDLE

## 改 pos（夾進範圍），中間那條換了就一條一條發 stepped。
func _set_pos(p: float) -> void:
	if count == 0:
		pos = 0.0
		return
	var old := center()
	pos = clampf(p, 0.0, float(count - 1))
	var now := center()
	var dir := signi(now - old)
	var i := old
	while i != now:
		i += dir
		stepped.emit(i)
