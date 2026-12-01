extends Area2D

@export var role := ""
@export var caption := ""
var done := false

func _draw() -> void:
	if role == "orange":
		return
	var color := Color("#82c3ac") if done else Color("#f1d48c")
	draw_line(Vector2(-6,9), Vector2(6,9), color, 2)
	if role != "altar":
		draw_string(preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf"), Vector2(-28,-12), caption,
			HORIZONTAL_ALIGNMENT_CENTER, 56, 9, color)
