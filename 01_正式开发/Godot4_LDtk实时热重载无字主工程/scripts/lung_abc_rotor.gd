extends Node2D

const Art := preload("res://scripts/mechanism_art.gd")
var brass_vents := false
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
	if brass_vents:
		_draw_brass_vents()
		return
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
	draw_rect(Rect2(-1,-1,1,1),Color.WHITE)

# 三道骨鳃与转盘同步旋转，开口的釉色亮边朝着有效风向。
func _draw_brass_vents() -> void:
	var dark := tint.darkened(0.53)
	var edge := tint.lightened(0.55)
	draw_rect(Rect2(-8,-6,12,12), Art.INK)
	draw_rect(Rect2(-6,-9,8,18), Art.INK)
	draw_rect(Rect2(-7,-6,8,12), Art.BRONZE)
	draw_rect(Rect2(-6,-8,6,16), dark)
	draw_rect(Rect2(-5,-8,3,16), tint)
	draw_rect(Rect2(-5,-7,1,14), edge)
	for y in [-6,0,6]:
		var lip := 12 if y == 0 else 9
		draw_rect(Rect2(-1,y-3,lip+2,6),Art.INK)
		draw_rect(Rect2(1,y-2,lip-1,4),dark)
		draw_rect(Rect2(2,y-2,lip-2,3),tint)
		draw_rect(Rect2(3,y-2,lip-5,1),edge)
		draw_rect(Rect2(lip-3,y-2,1,4),dark)
		draw_rect(Rect2(lip-1,y-3,2,6),Art.BRONZE)
		draw_rect(Rect2(lip-1,y-3,1,5),Art.EDGE)
		draw_rect(Rect2(lip,y-2,1,4),Art.WELL)
		draw_rect(Rect2(lip+1,y-2,1,4),tint)
		draw_rect(Rect2(lip+1,y-1,1,2),edge)
		draw_rect(Rect2(lip+3,y-1,1,2),Color(tint,0.75))
	for i in [-1,1]:
		draw_rect(Rect2(-9,i*4-1,3,2),Art.INK)
		draw_rect(Rect2(-9,i*4-1,2,1),Art.EDGE)
	draw_set_transform(Vector2.ZERO)
	for y in range(-4,5):
		var r := roundi(sqrt(19-y*y))
		draw_rect(Rect2(-r,y,r*2+1,1),Art.INK)
		draw_rect(Rect2(1-r,y,r*2-1,1),Art.EDGE if y<=0 else Art.BRONZE)
		if abs(y)<3:
			draw_rect(Rect2(2-r,y,r*2-3,1),dark)
		if abs(y)<=1:
			draw_rect(Rect2(3-r,y,r*2-5,1),tint)
	draw_rect(Rect2(-1,-1,1,1),Color.WHITE)
