class_name DrawSurface
extends Control
## 把一份繪製清單（FxComponent 的格式）畫滿整個畫面：成績畫面與讀取卡用。
## 一次給一整幀的清單（show_list）：依順序切成連續同混色、同 fx 的段（DrawPainter.blend_runs），
## 每段一個子 Node2D（CanvasItemMaterial 是整個 CanvasItem 的屬性），節點重複使用、只增不減。
## 畫法與 EnsoView 同一份（DrawPainter）。

var _painter := DrawPainter.new()
var _nodes: Array[Node2D] = []  # 段節點（依清單順序＝由下到上）
var _node_items := {}  # 段節點 → 這一幀要畫的清單


## layout 省略＝跟 PlaySession 給 EnsoView 的同一種載法（Layout.load_default()）
func setup(skin: SkinLoader, layout: Layout = null) -> void:
	_painter.skin = skin
	_painter.layout = layout if layout != null else Layout.load_default()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 這一幀要畫的清單。段數變少時多的節點畫成空的（不然凍在上一幀）；全部排隊重畫
func show_list(items: Array[Dictionary]) -> void:
	var runs := DrawPainter.blend_runs(items)
	while _nodes.size() < runs.size():
		var n := Node2D.new()
		n.draw.connect(_draw_run.bind(n))
		add_child(n)
		_nodes.append(n)
	for i in _nodes.size():
		var n := _nodes[i]
		if i < runs.size():
			var blend: String = runs[i]["blend"]
			n.material = _painter.material_for(blend, runs[i]["fx"])
			if blend == "mul":
				_painter.check_mul(runs[i]["items"])
			_node_items[n] = runs[i]["items"]
		else:
			_node_items[n] = []
		n.queue_redraw()


func _draw_run(n: Node2D) -> void:
	_painter.paint(n, _node_items.get(n, []), get_viewport_rect().size)
