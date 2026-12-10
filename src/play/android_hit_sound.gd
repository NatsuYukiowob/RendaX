class_name AndroidHitSound
extends RefCounted
## Android 的打擊音走系統 SoundPool（JavaClassWrapper 直接呼叫，不用外掛）。
## Godot 4.7.2 在 Android 只有 OpenSL 驅動，打擊音要 130ms 才出聲；SoundPool 的 track 走
## fast track，S22+ 實測 21ms（dumpsys media.audio_flinger，2026-11-11）。
## 音樂還是走 Godot（要 PitchShift 與播放位置），只有打擊音（咚、咔、氣球破裂音：PlaySession.POOL_SOUNDS）換過來。

const MAX_STREAMS := 6

var _pool = null  # JavaObject android.media.SoundPool
var _ids: PackedInt32Array = []


## paths 依序是要播的音檔（絕對路徑）。不是 Android、或 SoundPool 建不起來 → null，呼叫端退回 Godot 的 player。
static func create(paths: PackedStringArray, os_name: String = OS.get_name()) -> AndroidHitSound:
	if os_name != "Android" or paths.is_empty():
		return null
	var cls := JavaClassWrapper.wrap("android.media.SoundPool")
	if cls == null:
		return null
	# SoundPool(maxStreams, AudioManager.STREAM_MUSIC, srcQuality)。fast track 全系統只有 7 格
	# （S22+ 實測 F1–F7），開 8 聲會有兩聲擠成一般 track（67ms）→ 留一格給系統。
	# 疊超過 6 聲時 SoundPool 會停掉最舊的那聲，連打聽不出來。
	var pool = cls.call("<init>", MAX_STREAMS, 3, 0)
	if pool == null:
		push_warning("SoundPool 建不起來：%s" % JavaClassWrapper.get_exception())
		return null
	var out := AndroidHitSound.new()
	out._pool = pool
	for p in paths:
		out._ids.append(int(pool.load(p, 1)))  # 非同步載入；載完前 play() 回 0
	return out


## load() 同步回了有效 id（>0）的音檔數／全部，給 log 看送進去幾個：`pool queued=<成功>/<總數>`。
## 載入與解碼是非同步的，所以這不代表已經載好，只代表 SoundPool 收下了
func report() -> String:
	var ok := 0
	for id in _ids:
		if id > 0:
			ok += 1
	return "pool queued=%d/%d" % [ok, _ids.size()]


## 播第 i 個音，volume 是 SoundPool 的線性音量（0～1，左右同值）。還沒載完或失敗回 false
## （呼叫端改用 Godot 的 player，晚一點總比沒聲音好）。
func play(i: int, volume := 1.0) -> bool:
	if _pool == null or i < 0 or i >= _ids.size() or _ids[i] <= 0:
		return false
	return int(_pool.play(_ids[i], volume, volume, 1, 0, 1.0)) != 0


func release() -> void:
	if _pool != null:
		_pool.release()
		_pool = null
