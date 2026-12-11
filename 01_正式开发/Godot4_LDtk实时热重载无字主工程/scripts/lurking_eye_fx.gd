extends Node2D

const RANGE_PX := 128.0
var openness := 0.0
var fright_left := 0.0
var pupil := Vector2i.ZERO

func spook(seconds: float) -> void:
	fright_left = seconds
	openness = 0.0
	queue_redraw()

func track(dt: float, hero: Vector2, mirror_y: float) -> void:
	var offset := hero - position
	var opposite := mirror_y > 0 and (hero.y > mirror_y) != (position.y > mirror_y)
	var awake_time := maxf(0.0, dt - fright_left)
	fright_left = maxf(0.0, fright_left - dt)
	if opposite or offset.length_squared() > RANGE_PX * RANGE_PX or fright_left > 0:
		openness = 0.0
	else:
		openness = move_toward(openness, 1.0, awake_time * 4)
		pupil = Vector2i((offset.normalized() * Vector2(2, 1)).round())
	queue_redraw()

func _draw() -> void:
	var shadow := Color("#100409")
	var well := Color("#2a0a16")
	draw_rect(Rect2(-3, -1, 7, 3), shadow)
	draw_rect(Rect2(-2, -2, 5, 5), shadow)
	draw_rect(Rect2(-4, 0, 9, 1), shadow)
	draw_rect(Rect2(-3, 0, 7, 1), well)
	if openness < 0.35:
		return
	var iris := Color("#9c1b36")
	draw_rect(Rect2(-2, -1, 5, 1), well)
	draw_rect(Rect2(-2, 0, 5, 1), iris)
	if openness >= 0.7:
		draw_rect(Rect2(-2, 1, 5, 1), well)
	var y := pupil.y if openness >= 0.7 else mini(0, pupil.y)
	draw_rect(Rect2(pupil.x - 1, y, 3, 1), Color("#d93855"))
	draw_rect(Rect2(pupil.x, y, 1, 1), Color("#ffdad4"))
