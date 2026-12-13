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
	draw_rect(Rect2(-4,-10,5,20), tint.darkened(.55))
	draw_rect(Rect2(1,-7,4,14), tint)
	for y in [-7, -2, 3]:
		draw_rect(Rect2(5,y,5,4), tint.lightened(.22))
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(-2,-2,4,4), Color.WHITE)
