extends Area2D

signal crossed(door: Area2D)
@export var edge: Dictionary
var available := false
var matches_phase := false

func _ready() -> void:
	body_entered.connect(_entered)
	z_index = 3

func _entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		crossed.emit(self)

func _draw() -> void:
	if not matches_phase:
		return
	var tint := Color("#7de3c0") if available else Color("#bd8b72")
	draw_rect(Rect2(-7, -11, 14, 21), Color(tint, 0.18))
	draw_rect(Rect2(-7, -11, 14, 21), tint, false, 1)
	var sign_x := -1 if position.x < 40 else 1
	draw_line(Vector2(-4*sign_x, 0), Vector2(4*sign_x, 0), tint, 2)
	draw_line(Vector2(sign_x, -3), Vector2(4*sign_x, 0), tint, 2)
	draw_line(Vector2(sign_x, 3), Vector2(4*sign_x, 0), tint, 2)
	var label := str(edge.to)
	if edge.lane != null:
		label = str(edge.lane) + " " + label
	draw_string(preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf"), Vector2(-24 if sign_x > 0 else -7, -14),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, tint)
