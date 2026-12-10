class_name DrumPad
extends RefCounted
## 觸控鼓面的命中測試。觸控配置（2026-11-11）：
## **打鼓面（圓內）是咚，圓外只要還在觸控區（zone）裡全部都是咔**，左右以圓心的垂直中線分。
## 鼓面素材是橢圓，所以距離先用各軸半徑正規化再跟 1 比。


## `{"hit": bool, "side": int（0 左 1 右）, "outer": bool（true ＝咔）}`。
## side 永遠有值，呼叫端只看 hit 為 true 的那次。
static func hit(pos: Vector2, pad: Rect2, zone: Rect2) -> Dictionary:
	var out := {"hit": false, "side": 0, "outer": false}
	if not zone.has_point(pos):
		return out
	var r := pad.size * 0.5
	if r.x <= 0.0 or r.y <= 0.0:
		return out
	var centre := pad.get_center()
	out["hit"] = true
	out["side"] = 0 if pos.x < centre.x else 1
	out["outer"] = ((pos - centre) / r).length() > 1.0
	return out


## 打到的這一區對應 MiniTaiko.png 的第幾格。實測各格的不透明 bbox（格寬 180、中線 90）：
## 格1 x 86..148＝**右**半、格2 x 31..93＝**左**半、格3 x 85..168＝右外圈、格4 x 11..94＝左外圈。
static func frame_of(side: int, outer: bool) -> int:
	return (3 if outer else 1) + (1 if side == 0 else 0)
