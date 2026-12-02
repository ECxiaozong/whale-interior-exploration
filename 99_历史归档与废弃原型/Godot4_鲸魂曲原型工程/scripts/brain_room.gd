extends "res://scripts/room.gd"

var reveal_left := 0.0
var revealed := false
var crossed := false
var bridge_entry_x := INF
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
		observed.emit("rule_seen", {"rule":"K13"})
		revealed = true
		reveal_left = 0.35
		get_node("/root/WRRun").record_event("mirror_remains")
		for remains in [$Remains0, $Remains1, $Remains2]:
			remains.play(&"skeleton_reveal")
	if reveal_left > 0.0:
		var levels: Dictionary = $Reflection.get_meta("effect_levels")
		reveal_left = maxf(0.0, reveal_left - dt)
		levels.reveal = reveal_left / 0.35
		get_node("/root/AccessibilityManager").refresh_effect($Reflection)
	ripple_left -= dt
	if player.is_on_floor() and player._ray(Vector2.DOWN, 0.15).get("collider") == $HiddenBone:
		if is_inf(bridge_entry_x):
			bridge_entry_x = player.position.x
		if not crossed and absf(player.position.x - bridge_entry_x) >= player.tile:
			crossed = true
			observed.emit("mirror_cross", {})
			observed.emit("rule_solved", {"rule":"K13"})
		if ripple_left <= 0.0:
			FX.play(self, &"mirror_ripple", player.position)
			ripple_left = 0.4
	else:
		bridge_entry_x = INF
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
