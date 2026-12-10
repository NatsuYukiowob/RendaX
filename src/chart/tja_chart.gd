class_name TjaChart
extends RefCounted
## TjaParser 的輸出：一首歌的標頭與各難度 × 分岐路線的時間軸。時間單位秒，從該難度第一小節起算，不套 OFFSET。

var title: String = ""
var subtitle: String = ""
var bpm: float = 120.0
var wave: String = ""
var offset: float = 0.0
var demostart: float = 0.0
var headers: Dictionary = {}  # 大寫 key → 第一次出現的值
var courses: Dictionary = {}  # "easy"|"normal"|"hard"|"oni"|"ura" → Course
var warnings: PackedStringArray = []
var error: String = ""  # "" ＝ 可遊玩


class Note:
	var time: float = 0.0
	var type: int = 0  # 1–7、9
	var end_time: float = -1.0  # 5/6/7/9 的結束時間
	var balloon: int = 0  # 7/9 需打數
	var bpm: float = 0.0
	var scroll: float = 1.0
	var gogo: bool = false
	var bar: int = 0  # 所在小節在該路線 bars 的索引


class Bar:
	var time: float = 0.0
	var bpm: float = 0.0
	var scroll: float = 1.0
	var visible: bool = true
	var gogo: bool = false
	var section: bool = false
	var beats: float = 4.0  # 這一小節的長度（拍）：4 × #MEASURE 的分子／分母（3/4 ＝ 3）。演出的拍子時鐘用，判定不用


class BranchPoint:
	var bar: int = 0  # 以 N 路線計
	var time: float = 0.0
	var kind: String = ""  # "p" | "r"
	var e: float = 0.0
	var m: float = 0.0


class Path:
	var notes: Array[Note] = []
	var bars: Array[Bar] = []


class Course:
	var name: String = ""
	var level: int = 0
	var score_init: int = 0
	var score_diff: int = 0
	var paths: Dictionary = {}  # 無分岐只有 "N"；有分岐 "N"/"E"/"M"
	var branch_points: Array[BranchPoint] = []

	func has_branch() -> bool:
		return paths.size() == 3

	func master() -> Path:
		return paths.get("M", paths["N"])

	func hit_count(path: Path) -> int:
		var n := 0
		for note in path.notes:
			if note.type >= 1 and note.type <= 4:
				n += 1
		return n
