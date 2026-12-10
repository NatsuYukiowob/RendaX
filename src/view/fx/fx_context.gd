class_name FxContext
extends RefCounted
## 演出元件 setup() 拿到的共用資料。EnsoView 持有一個、所有元件共用同一份：
## speed_mult 會在執行中改（使用者調音符速度），EnsoView 每幀同步，元件不要自己留副本。

var skin: SkinLoader
var layout: Layout
var judge: Judge
## 音符捲動倍率（EnsoView.speed_mult）；不是練習速度，練習速度在 FxClock.speed
var speed_mult: float = 1.0
## 這一局用皮膚的哪一組（StageSets.roll()／resolve() 的結果）：{"upper", "lower", "lower_clear", "dancer", "mob", "footer": n}。
## EnsoView.setup() 每局抽一次（seek／A-B／變速不重抽），apply_sets() 換成重播腳本記的組
var sets: Dictionary = {}
## 背景相位的修正（實際秒）：EnsoView.speed 變速時累加，讓 (譜面秒−原點)÷速度＋這個值 在變速那一刻不跳（FxBackground.frame_at）。
## 每局 setup() 歸零
var phase_shift: float = 0.0
## 曲名（chart.title；EnsoView.setup() 的 info["title"]，沒給＝""）。FxSongTitle 畫
var song_title: String = ""
## 觸控鼓面的畫法（PlayHud.DrumMode；這一局的資訊，開曲時從設定檔讀一次、演奏中不換）。不透明＝不要舞者（FxDancers 不載）
var drum_mode: int = 0
## 曲終結果（EndShow.result_of：&"fail"／&"clear"／&"fc"／&"dfc"；還沒到、練習局沒過關＝&""）。
## PlaySession 在 起點 − output_latency×speed 那一幀設（EnsoView.set_end_result），seek／重開／換線設回 &""。
## 比起點早最多一個輸出延遲就有值 → 元件要自己看 clock.age_of(EndShow.start_time(...)) ≥ 0 才開始畫
var end_result: StringName = &""


## 任一路線有沒有這幾種音符（TjaChart.Note.type）。setup() 用它決定只有特定音符才用的貼圖要不要預熱；沒有 Judge 回 false
func has_note_type(types: Array[int]) -> bool:
	if judge == null:
		return false
	for path: TjaChart.Path in judge.course.paths.values():
		for n in path.notes:
			if n.type in types:
				return true
	return false


## 任一路線有沒有 Go-Go 區間（看小節線的 gogo：FxClock.gogo 也是照小節線取的，同一小節裡開了又關的 Go-Go 畫面上不會出現）。
## setup() 用它決定 Go-Go 的大圖要不要預熱；沒有 Judge 回 false
func has_gogo() -> bool:
	if judge == null:
		return false
	for path: TjaChart.Path in judge.course.paths.values():
		for b in path.bars:
			if b.gogo:
				return true
	return false


## 任一路線的咚咔（不含黃條、氣球）有 n 顆以上，也就是連段到不到得了 n；沒有 Judge 回 false。
## 已知限制：分岐中途換線的連段可能比任一條路線都長，那種譜不預熱、第一次到才由 tex() 現載
func can_reach_combo(n: int) -> bool:
	if judge == null:
		return false
	for path: TjaChart.Path in judge.course.paths.values():
		if judge.course.hit_count(path) >= n:
			return true
	return false
