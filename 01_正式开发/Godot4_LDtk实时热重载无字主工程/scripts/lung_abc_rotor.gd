extends Node2D

var direction := 0
var tint := Color.WHITE
var rotating := false
var queued := 0

func turn(step: int) -> void:
	if rotating:
		if queued == 0:
			queued = step
		return
	rotating = true
	var tween := create_tween()
	tween.tween_property($FixedPivot/RotatingPlatform, "rotation", $FixedPivot/RotatingPlatform.rotation + step * PI / 4.0, .15)
	await tween.finished
	direction = posmod(direction + step, 8)
	rotating = false
	var pending := queued
	queued = 0
	if pending != 0:
		turn(pending)

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var angle: float = $FixedPivot/RotatingPlatform.rotation
	draw_set_transform(Vector2.ZERO, angle)
	var shadow := tint.darkened(0.57)
	var edge := tint.lightened(0.48)
	draw_rect(Rect2(-7,-8,12,16),Color("#121326"))
	draw_rect(Rect2(-5,-9,7,18),shadow)
	draw_rect(Rect2(-4,-8,2,16),tint)
	for y in [-6, 0, 6]:
		draw_rect(Rect2(1,y-3,9,6),Color("#151928"))
		draw_rect(Rect2(2,y-2,8,4),shadow)
		draw_rect(Rect2(3,y-2,6,2),tint)
		draw_rect(Rect2(9,y-2,2,4),edge)
		draw_rect(Rect2(11,y-1,2,2),Color(tint,0.65))
	draw_rect(Rect2(-8,-5,3,10),shadow)
	draw_rect(Rect2(-8,-3,1,6),edge)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(-3,-3,6,6),Color("#192336"))
	draw_rect(Rect2(-2,-2,4,4),tint)
	draw_rect(Rect2(-1,-2,2,2),Color.WHITE)
