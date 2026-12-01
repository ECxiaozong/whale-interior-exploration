@tool
extends Node2D

@export_enum("Passage","Shrimp","Plate","Wind","Finish") var kind := 0
var active := false
var elapsed := 0.0

func _process(dt: float) -> void:
	elapsed += dt
	queue_redraw()

func _draw() -> void:
	var ink := Color("#172134")
	var bone := Color("#cfbda5")
	var glow := Color("#87e7d5")
	var gold := Color("#ffbf70")
	match kind:
		0:
			draw_rect(Rect2(-8, -30, 16, 30), ink)
			draw_rect(Rect2(-9, -30, 2, 30), bone)
			draw_rect(Rect2(-9, -31, 18, 2), bone)
			draw_rect(Rect2(7, -30, 2, 30), bone)
			draw_line(Vector2(-3,-16), Vector2(3,-16), glow)
			draw_line(Vector2(0,-19), Vector2(3,-16), glow)
			draw_line(Vector2(0,-13), Vector2(3,-16), glow)
		1,4:
			draw_colored_polygon(PackedVector2Array([Vector2(-8,0),Vector2(-6,-23),Vector2(-1,-29),Vector2(6,-24),Vector2(8,0)]), ink)
			draw_line(Vector2(-6,-22),Vector2(-1,-28),bone)
			draw_rect(Rect2(-9,-2,19,2),bone)
			var light := glow if active or kind == 4 else gold
			if kind == 1:
				draw_polyline(PackedVector2Array([Vector2(-3,-19),Vector2(0,-15),Vector2(4,-17),Vector2(4,-21)]),light,1)
				draw_line(Vector2(0,-15),Vector2(-3,-11),light)
			else:
				draw_arc(Vector2(0,-18),4,0,TAU,8,light)
				draw_line(Vector2(0,-14),Vector2(0,-8),light)
			draw_rect(Rect2(-1,-34-roundi(sin(elapsed*2)),2,2),light)
		2:
			draw_rect(Rect2(-12,-2,24,3),ink)
			draw_rect(Rect2(-11,-2 if active else -4,22,2),glow if active else gold)
		3:
			for i in range(12):
				var y := -fmod(elapsed * 22 + i * 11, 84.0)
				var x := roundf(sin(i * 7 + elapsed) * 10)
				draw_line(Vector2(x,y),Vector2(x,y+3),Color(0.64,0.94,0.85,0.55))

