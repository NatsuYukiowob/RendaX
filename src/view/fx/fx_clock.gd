class_name FxClock
extends RefCounted
## 演出元件用的時鐘。每幀由 EnsoView 用 make() 建一個，交給所有元件的 draw_list()。
##
## - real：跟實際時間走的演出（爆炸、判定字…）。real ＝ now ／ speed，speed 是**練習速度**
##   （EnsoView.speed，不是音符捲動倍率 speed_mult）。沒有另外的牆鐘：暫停時 now 不動 real 也不動；
##   seek、變速都會 reset()，進行中的演出直接清掉。
## - beat：跟譜面拍子走的演出（咚醬、舞者），從第一條小節線起累計的拍數。小節線上的值＝前面各小節
##   長度（拍，4/4＝4、#MEASURE 3/4＝3）的總和，不管小節裡速度怎麼變；小節內照時間線性內插。

## 譜面秒
var now: float = 0.0
## 實際秒（＝ now ／ speed）
var real: float = 0.0
## 練習速度。元件算事件的年齡用 age_of()，不要自己除
var speed: float = 1.0
## 當下的 BPM（取 now 之前最後一條小節線的）
var bpm: float = 120.0
## 從第一條小節線起累計的拍數（見檔頭）
var beat: float = 0.0
## 當下是否在 Go-Go 區間
var gogo: bool = false
## Go-Go 的邊界（譜面秒：Go-Go 底的開場延遲與淡出、火焰的開場與淡出照它算，不吃事件 → seek／倒退照樣對）。
## gogo_start：在 Go-Go 中＝這段開始的小節線；不在＝最近結束的那段的開始。gogo_end：不在 Go-Go 中＝最近結束的那段的結束小節線。
## 不知道（還沒有過 Go-Go、在 Go-Go 中的 gogo_end、沒有譜）是 -INF：age_of(-INF) ＝ INF，元件當成早就在穩態
var gogo_start: float = -INF
var gogo_end: float = -INF


## 從譜面時間 t_chart（事件的 t 就是譜面秒）到現在，過了幾秒**實際**時間。
## 時鐘被音訊收斂往回拉時可能是小小的負值，要用到的地方自己夾。
func age_of(t_chart: float) -> float:
	return (now - t_chart) / speed


static func make(judge: Judge, now: float, speed: float) -> FxClock:
	var c := FxClock.new()
	c.now = now
	c.speed = speed if speed > 0.0 else 1.0
	c.real = now / c.speed
	if judge == null:
		return c
	# gogo 與 BPM 的取法照搬 EnsoView._sync_state()：bars 可能因負 #DELAY 不單調 → 全掃，
	# 取「時間 <= now 的最晚一條」；一條都沒有（前奏）就是第一條的 BPM、非 gogo
	var bars := judge.playlist.bars
	if bars.is_empty():
		c.beat = now * c.bpm / 60.0
		return c
	# bpm 是小節線上的值（搬家前的取法；音符表情改用 beat，不再用它）
	c.bpm = bars[0].bpm
	var best := -INF
	var chosen: TjaChart.Bar = null
	for b in bars:
		if b.time <= now and b.time >= best:
			best = b.time
			chosen = b
	if chosen != null:
		c.gogo = chosen.gogo
		c.bpm = chosen.bpm
		_set_gogo_bounds(c, judge, bars.find(chosen))
	c.beat = _beat_at(bars, now)
	return c


## 每段（gogo 相同的連續小節線）第一條的索引，算一次、同一個 Judge 的同一版 bars 重複用（make 每幀呼叫，不要每幀回走整首）。
## 分岐換線時 Playlist 就地重建 bars（revision++）→ 版次也要比
static var _runs_of: Judge = null
static var _runs_rev := -1
static var _runs := PackedInt32Array()


## gogo_start／gogo_end：依譜面順序把 gogo 相同的連續小節線看成一段（Go-Go 段與非 Go-Go 段交替），
## 被選中的第 i 條在第 r 段：Go-Go 中＝這段的第一條；不在＝最近結束的那段（r-1）的第一條與這段的第一條
static func _set_gogo_bounds(c: FxClock, judge: Judge, i: int) -> void:
	var bars := judge.playlist.bars
	if _runs_of != judge or _runs_rev != judge.playlist.revision:
		_runs_of = judge
		_runs_rev = judge.playlist.revision
		_runs = PackedInt32Array([0])
		for k in range(1, bars.size()):
			if bars[k].gogo != bars[k - 1].gogo:
				_runs.append(k)
	var r := _runs.bsearch(i, false) - 1
	if c.gogo:
		c.gogo_start = bars[_runs[r]].time
	elif r > 0:
		c.gogo_end = bars[_runs[r]].time
		c.gogo_start = bars[_runs[r - 1]].time


## t 時的拍數。節點是各條小節線（時間, 前面各小節長度的總和），依譜面順序走，取第一段「結束時間 > t」的
## 那一段內插。小節線時間可能因負 #DELAY 倒退，但被選中那一段的起點（上一段的結束）一定 <= t，
## 而且 t 越大選到的段只會越後面 → 拍數不會倒退。第一條之前、最後一條之後用最近那條的 BPM 外插。
static func _beat_at(bars: Array[TjaChart.Bar], t: float) -> float:
	var kt := bars[0].time
	var kb := 0.0
	if t < kt:
		return (t - kt) * absf(bars[0].bpm) / 60.0
	for i in range(1, bars.size()):
		var nt := bars[i].time
		var nb := kb + bars[i - 1].beats
		if nt > t:
			return kb + (t - kt) / (nt - kt) * (nb - kb)  # kt <= t < nt，分母不為 0
		kt = nt
		kb = nb
	return kb + (t - kt) * absf(bars[-1].bpm) / 60.0
