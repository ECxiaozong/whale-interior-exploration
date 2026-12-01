extends "res://scripts/room.gd"

var revealed := false
var ripple_left := 0.0
var fracture_left := 0.0

func _ready() -> void:
	super()
	$Interior/Gaze/AbyssEye.target = player
	for remains in [$Remains0, $Remains1, $Remains2]:
		remains.animation_finished.connect(remains.play.bind(&"skeleton_idle"))

func _physics_process(dt: float) -> void:
	super(dt)
	if not revealed and player.position.x >= 94:
		revealed = true
		get_node("/root/WRRun").record_event("mirror_remains")
		for remains in [$Remains0, $Remains1, $Remains2]:
			remains.play(&"skeleton_reveal")
	ripple_left -= dt
	if player.is_on_floor() and ripple_left <= 0.0 and player._ray(Vector2.DOWN, 0.15).get("collider") == $HiddenBone:
		FX.play(self, &"mirror_ripple", player.position)
		ripple_left = 0.4
	if fracture_left > 0.0:
		fracture_left -= dt
		if fracture_left <= 0.0:
			exit_reached.emit()

func _finish_room() -> void:
	leaving = true
	$Exit/Mark.hide()
	FX.play(self, &"rock_shatter", $Exit.position)
	_audio("shrimp_break_rock")
	_audio("whale_ghost_roar")
	fracture_left = 0.45
