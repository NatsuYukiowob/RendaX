class_name SongClock
extends RefCounted
## 音訊位置 → 譜面時間。每幀用 ticks 外推，再慢慢往音訊位置收斂（見 sync）。
## 時間單位：譜面秒（譜面時間 = 音訊秒數 + OFFSET）；output_latency、user_offset 是真實秒。
## 時鐘代表玩家「現在聽到」的位置：混音器的位置要再過 lead() 才到耳朵。所以開播時音樂要從
## 「時鐘對應的音訊位置＋lead()−since_mix×speed」放（PlaySession.tick），開播那一刻量到的位置才等於時鐘、不用往回跳。

## 誤差超過這個就直接跳（音訊卡頓、讀數跳掉）
const RESYNC := 0.1
## 每次 sync 修掉誤差的比例：120Hz 下時間常數約 0.3 秒。每幀最多修 RESYNC×GAIN＝3ms，
## 比 0.5x 時一幀推進的 4.2ms 還小 → 時鐘不會倒退
const GAIN := 0.03

var offset: float = 0.0
var output_latency: float = 0.0
var user_offset: float = 0.0
var speed: float = 1.0
var running: bool = false
var _anchor_chart: float = 0.0
var _anchor_usec: int = 0


func start(chart_time: float, now_usec: int) -> void:
	_anchor_chart = chart_time
	_anchor_usec = now_usec
	running = true


func stop(now_usec: int) -> void:
	_anchor_chart = time(now_usec)
	_anchor_usec = now_usec
	running = false


func set_speed(s: float, now_usec: int) -> void:
	_anchor_chart = time(now_usec)
	_anchor_usec = now_usec
	speed = s


func time(now_usec: int) -> float:
	if not running:
		return _anchor_chart
	return _anchor_chart + (now_usec - _anchor_usec) / 1e6 * speed


func audio_pos(chart_time: float) -> float:
	return chart_time - offset


## 聲音從混音器到耳朵的時間（譜面秒）：sync 從量到的位置扣掉它，開播時音樂要提早這麼多放。user_offset 可為負 → 可能為負
func lead() -> float:
	return (output_latency + user_offset) * speed


## stream_pos＝AudioStreamPlayer.get_playback_position()，since_mix＝AudioServer.get_time_since_last_mix()
## 每幀呼叫。音訊位置在 Android 上每幀抖 ±30ms（S22+ 實測），直接跳會讓音符前後抖 →
## 小誤差每幀只修 GAIN 的比例（等於對誤差做指數平均），超過 RESYNC 才跳。回傳誤差（量到的 − 時鐘，譜面秒）
func sync(stream_pos: float, since_mix: float, now_usec: int) -> float:
	if not running:
		return 0.0
	var measured := stream_pos + since_mix * speed - lead() + offset
	var err := measured - time(now_usec)
	_anchor_chart = measured if absf(err) > RESYNC else time(now_usec) + err * GAIN
	_anchor_usec = now_usec
	return err
