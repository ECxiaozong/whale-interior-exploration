extends Node2D

@export var span := 230
var phase := 0.0

func _process(dt: float) -> void:
	phase = fmod(phase + dt * 1.25, 1.0)
	queue_redraw()

func _draw() -> void:
	for x in range(0,span,2):
		var y := roundf(2.0*sin(x*0.13) + sin(x*0.3))
		var wave := fposmod(phase - float(x)/span, 1.0)
		var pulse := maxf(0.0, 1.0-wave*7.0)
		var color := Color("#6f374f").lerp(Color("#ff9d91"), pulse)
		draw_rect(Rect2(x,y,2,2),color)
		if x%26 == 0:
			draw_line(Vector2(x,y+1),Vector2(x+5,y+6),color)
