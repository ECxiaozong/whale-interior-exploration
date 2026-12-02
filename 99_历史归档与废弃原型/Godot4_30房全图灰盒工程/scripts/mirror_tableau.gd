extends Node2D

var reflected := false
var elapsed := 0.0

func _ready() -> void:
	for actor in get_children():
		if actor.flip_v:
			actor.animation_finished.connect(actor.play.bind(&"skeleton_idle"))

func reveal(reverse: bool) -> void:
	reflected = reverse
	for actor in get_children():
		if actor.flip_v:
			actor.modulate = Color.WHITE if reverse else Color("#99aec0cf")
			actor.play(&"skeleton_reveal" if reverse else &"skeleton_idle")
		else:
			actor.modulate.a = 0.4 if reverse else 1.0
			actor.play(&"cheer" if reverse else &"idle")

func _process(dt: float) -> void:
	elapsed += dt
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-90, 0, 180, 44), Color("#272544aa"))
	for x in range(-90, 90, 3):
		var y := roundf(sin(x*0.07 + elapsed*2.2))
		draw_line(Vector2(x,y), Vector2(x+3,y), Color("#aedbe7"))
