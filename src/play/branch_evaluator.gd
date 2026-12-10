class_name BranchEvaluator
extends RefCounted
## 分岐條件判定：p＝(良＋0.5×可)/(良＋可＋不可)×100；r＝連打＋氣球打數；>= 門檻、先比達人。


static func choose(bp: TjaChart.BranchPoint, good: int, ok: int, bad: int, rolls: int) -> String:
	var v := 0.0
	if bp.kind == "r":
		v = rolls
	else:
		var total := good + ok + bad
		v = 0.0 if total == 0 else (good + 0.5 * ok) / total * 100.0
	if v >= bp.m:
		return "M"
	if v >= bp.e:
		return "E"
	return "N"
