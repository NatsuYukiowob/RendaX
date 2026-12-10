class_name SeRule
extends RefCounted
## 軌道下方音符名稱列（SENotes.png）的規則：每顆音符用第幾列。純函式，不碰場景。
##
## 骨架：以「16 分音符」為單位，看這顆到前後
## 第 1～3 顆的距離，有三條規則。下面 b1／a1 ＝ 到前一顆／下一顆的距離，g2 ＝ a2 − a1（下一顆到下下一顆）。
## 1. a1 > 3 就長形。
##    會影響的拍型：a1 ＝ 3 時現在要靠規則 3 才長形，所以 2／3／3、3／3／3（均勻附點 8 分）、3／3／4 這類都給短形；
##    a1 在 3–4 之間（例如 3.33、3.5）給長形（選 ≥4 的話會是短形）。
## 2. a1 ≥ 1.4 且 b1 ≤ 1.4（16 分以內的連打最後一顆、後面空出來）→ 長形。
##    會影響的拍型：16 分後接附點 16 分、3 連的最後一顆後面隔 1.67 都給長形。
## 3. a1 ≥ 2 且 g2 < a1（再下一顆比下一顆更密）→ 長形。
##    實際只影響 a1 在 2–3 之間（a1 > 3 已經被規則 1 給長形）。
##    會影響的拍型：2／2／1.5（8 分後接附點 16 分）給長形；a1 < 2 的（例如 2／1.5／1）不看這條、給短形。
## 沒有「a1 ≥ 2 且下一顆是大音符就長形」這條：
## a1 在 2–3 之間、規則 2／3 都不成立、下一顆是大音符的（例如均勻 8 分接大咚、附點 8 分接大咚）全給短形。
## 距離用**拍數**、不乘 SCROLL：SCROLL 0.5 與 1.0 同樣拍型給同樣的字。
##
## BPM < 120 時：前後都隔 8 分以上的咚給ドン、前後都 8 分的咔給カッ、8 分的ドコドン三顆都給ドン。

## SENotes.png 的列（130×440 ＝ 11 列 × 40）
const DON := 0
const DO := 1
const KO := 2
const KA := 3
const KATSU := 4
const DON_BIG := 5
const KATSU_BIG := 6
const ROLL := 7
## っ!!：不是任何一顆音符的列，FxSeNotes 畫在黃條尾端
const ROLL_TAIL := 8
const BALLOON := 9
const KUSUDAMA := 10

## 拍數比較的容許誤差（16 分音符單位）：音符時間是秒、換回拍數會有 1e-6 級的誤差，== 不能直接比
const EPS := 0.01
## 慢歌門檻
const SLOW_BPM := 120.0
const FAR := 1e9


## 每顆音符用 SENotes.png 的第幾列；不顯示的給 -1。notes 是實際在打的序列（Playlist.notes，時間遞增）
static func kinds(notes: Array[TjaChart.Note]) -> PackedInt32Array:
	var n := notes.size()
	var out := PackedInt32Array()
	out.resize(n)
	# 每顆音符的位置（16 分音符數）。間隔用前一顆的 BPM 換算：#BPMCHANGE 夾在兩顆中間時是近似值
	var pos := PackedFloat64Array()
	pos.resize(n)
	for i in n:
		out[i] = _fixed(notes[i].type)
		if i > 0:
			pos[i] = pos[i - 1] + (notes[i].time - notes[i - 1].time) * absf(notes[i - 1].bpm) / 60.0 * 4.0
	var i := 0
	while i < n:
		var t := notes[i].type
		i += _small(notes, pos, out, i) if t == 1 or t == 2 else 1
	return out


## 不看前後的種類
static func _fixed(type: int) -> int:
	match type:
		3:
			return DON_BIG
		4:
			return KATSU_BIG
		5, 6:
			return ROLL
		7:
			return BALLOON
		9:
			return KUSUDAMA
	return -1


## 小咚／小咔。回傳往後跳幾顆（樣式一次定了後面幾顆時 > 1）
static func _small(notes: Array[TjaChart.Note], pos: PackedFloat64Array, out: PackedInt32Array, i: int) -> int:
	var b1 := _d(pos, i, -1)
	var b2 := _d(pos, i, -2)
	var b3 := _d(pos, i, -3)
	var a1 := _d(pos, i, 1)
	var a2 := _d(pos, i, 2)
	var a3 := _d(pos, i, 3)
	var slow := absf(notes[i].bpm) < SLOW_BPM
	if notes[i].type == 1:
		# 8 分的ドコドン：前後都隔開的 8 分三連咚。i+1 一併定掉、不再重算
		# （會重算 i+1 的做法靠「後隔超過 8 分就長形」維持ドン；那條在這裡改成附點 8 分了）
		if b2 >= 4.1 and _eq(b1, 2) and _eq(a1, 2) and a2 >= 4.1 and _is(notes, i - 1, 1) and _is(notes, i + 1, 1):
			out[i - 1] = DON if slow else DO
			out[i] = DON if slow else KO
			out[i + 1] = DON
			return 2
		# 慢歌的 8 分
		if slow and b1 >= 2 - EPS and a1 >= 2 - EPS:
			out[i] = DON
			return 1
		# ドコドコドン：前後都隔開的 16 分五連咚
		if b3 >= 3.4 and _eq(b2, 2) and _eq(b1, 1) and _eq(a1, 1) and _eq(a2, 2) and a3 >= 3.4 \
				and _is(notes, i - 2, 1) and _is(notes, i - 1, 1) and _is(notes, i + 1, 1) and _is(notes, i + 2, 1):
			out[i - 2] = DO
			out[i - 1] = KO
			out[i] = DO
			out[i + 1] = KO
			out[i + 2] = DON
			return 3
		# ドコドン：前後都隔開的 16 分三連咚的中間那顆
		if b2 >= 2.4 and _eq(b1, 1) and _eq(a1, 1) and a2 >= 2.4 and _is(notes, i - 1, 1) and _is(notes, i + 1, 1):
			out[i] = KO
			return 1
	elif slow and _eq(b1, 2) and _eq(a1, 2) \
			and absf(notes[i - 1].bpm) < SLOW_BPM and absf(notes[i + 1].bpm) < SLOW_BPM:
		# 慢歌的 8 分咔
		out[i] = KATSU
		return 1
	var long := (
		a1 > 3 + EPS  # 下一顆隔超過附點 8 分（3/4 拍）
		or (a1 >= 1.4 and b1 <= 1.4)  # 16 分（含以內）的連打最後一顆、後面空出來
		or (a1 >= 2 - EPS and a2 - a1 < a1 - EPS)  # 後隔至少 8 分、而再下一顆比它更密
	)
	if notes[i].type == 1:
		out[i] = DON if long else DO
	else:
		out[i] = KATSU if long else KA
	return 1


## 這顆到第 i+k 顆的距離（16 分音符數，取絕對值）；沒有那一顆給 FAR
static func _d(pos: PackedFloat64Array, i: int, k: int) -> float:
	var j := i + k
	if j < 0 or j >= pos.size():
		return FAR
	return absf(pos[j] - pos[i])


static func _eq(a: float, b: float) -> bool:
	return absf(a - b) < EPS


static func _is(notes: Array[TjaChart.Note], j: int, type: int) -> bool:
	return j >= 0 and j < notes.size() and notes[j].type == type
