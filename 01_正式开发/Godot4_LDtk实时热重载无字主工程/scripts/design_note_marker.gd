extends Node2D

var box_size := Vector2(16, 16)

func configure(sz: Vector2) -> void:
	box_size = sz
	z_index = 3

func _draw() -> void:
	if box_size.x > 48.0 or box_size.y > 48.0:
		# 雾区、风区这类大范围标注只留中心锚点，否则虚线框会横穿整个房间。
		draw_rect(Rect2(-1.0, -1.0, 2.0, 2.0), Color(1.0, 0.90, 0.56, 0.75))
		return
	var o := -box_size * 0.5
	var w := roundi(box_size.x)
	var h := roundi(box_size.y)
	var c := Color(0.98, 0.78, 0.34, 0.52)
	var pin := Color(1.0, 0.90, 0.56, 0.75)
	for x in range(0, w, 4):
		var seg := minf(2.0, float(w - x))
		draw_rect(Rect2(o.x + x, o.y, seg, 1.0), c)
		draw_rect(Rect2(o.x + x, o.y + h - 1.0, seg, 1.0), c)
	for y in range(2, h - 1, 4):
		var seg := minf(2.0, float(h - 1 - y))
		draw_rect(Rect2(o.x, o.y + y, 1.0, seg), c)
		draw_rect(Rect2(o.x + w - 1.0, o.y + y, 1.0, seg), c)
	draw_rect(Rect2(-1.0, -1.0, 2.0, 2.0), pin)
