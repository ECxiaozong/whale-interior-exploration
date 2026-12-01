extends Node2D

signal exit_reached
signal save_requested
signal orange_found(id: String)
signal message(key: String)

@export_range(1,3) var number := 1
@export var width := 320
@onready var player := $Player
var plate_down := false
var anchor_free := false
var gate_open := false
var altar_active := false
var candle_lit := false
var brittle_timer := -1.0
var leaving := false
var elapsed := 0.0
var at_exit := false
var deep_mirror := false

func _ready() -> void:
	player.orange_taken.connect(_on_orange)
	player.altar_touched.connect(_on_altar)
	player.shot_impact.connect(_on_impact)
	player.heavy_released.connect(_on_heavy)
	player.room_reset_requested.connect(_reset_mechanisms)
	player.respawned_at_altar.connect(_restore_altar_gate)
	if number == 3:
		$Interior/Gaze/AbyssEye.target = player

func _audio(id: String) -> void:
	get_node("/root/AudioManager").effect(id)

func _on_orange(area: Area2D) -> void:
	orange_found.emit("%d/%s" % [number, area.name])

func _on_altar(_area: Area2D) -> void:
	altar_active = true
	save_requested.emit()

func _on_impact(target: Object, _point: Vector2) -> void:
	if target == null:
		return
	if target == get_node_or_null("Brittle"):
		_break_bone()
	elif target == get_node_or_null("Candle") and not candle_lit:
		candle_lit = true
		$Candle/Art.set_frame_index(1)
		_audio("shrimp_ignite_candle")

func _break_bone() -> void:
	if not $Brittle.visible:
		return
	$Brittle.hide()
	$Brittle.collision_layer = 0
	brittle_timer = -1
	_audio("shrimp_break_rock")

func _restore_altar_gate() -> void:
	if number == 2 and altar_active and anchor_free:
		_seat_crate(false)

func _on_heavy(_target: PhysicsBody2D, _direction: Vector2) -> void:
	anchor_free = true
	_audio("octo_k17_heavy_yank")
	_update_gate()

func _update_gate() -> void:
	var opened := plate_down and anchor_free
	if opened == gate_open:
		return
	gate_open = opened
	$Gate.visible = not opened
	$Gate.collision_layer = 0 if opened else 1
	if opened:
		_audio("gate_open")
		message.emit("slice.clear")

func _seat_crate(play_sound: bool) -> void:
	$Crate.position = Vector2($Plate.position.x, 120)
	$Crate.set_meta("seated", true)
	player._box_slides.erase($Crate)
	plate_down = true
	$Plate/Mark.active = true
	if play_sound:
		_audio("plate_press")
		_audio("plate_timer_tick")
	_update_gate()

func _reset_mechanisms() -> void:
	brittle_timer = -1
	if has_node("Brittle"):
		$Brittle.show()
		$Brittle.collision_layer = 1
		$Brittle/Art.set_frame_index(0)
	if number == 1:
		$Plug.position.y = 121
		$Plug.collision_layer = 1
		$Plug/Art.set_frame_index(0)
		candle_lit = false
		$Candle/Art.set_frame_index(0)
	if number == 2:
		$Salt.show()
		$Salt.collision_layer = 1
		$Crate.set_meta("seated", false)
		plate_down = false
		$Plate/Mark.active = false
		$Brittle/OtherHalf.set_frame_index(0)
		_update_gate()

func _physics_process(dt: float) -> void:
	elapsed += dt
	$Camera.position.x = roundf(clampf(player.position.x, 160, width - 160))
	if altar_active:
		$Altar/Art.set_frame_index(1 if fmod(elapsed, 1.2) < 0.75 else 0)
	if number == 1:
		$Orange/Art.set_frame_index(1 if fmod(elapsed, 1.8) < 0.3 else 0)
		if $Shrine.overlaps_body(player) and not player.shrimp_unlocked:
			player.shrimp_unlocked = true
			$Shrine/Mark.active = true
			player._flash(&"ring_solid", $Shrine.position, Vector2.RIGHT)
			message.emit("slice.unlock")
		if candle_lit:
			$Candle/Art.set_frame_index(1 + int(elapsed * 7) % 3)
	if number == 2:
		_stomach(dt)
	if number == 3 and player.position.x > 108:
		deep_mirror = true
	var touch: bool = $Exit.overlaps_body(player)
	if touch and not at_exit and not leaving:
		if number == 1 and not player.shrimp_unlocked:
			message.emit("slice.shrine")
		elif number == 2 and not gate_open:
			message.emit("slice.door")
		else:
			leaving = true
			if number == 1:
				_audio("teeth_snap")
			elif number == 3:
				_audio("whale_ghost_roar")
			exit_reached.emit()
	at_exit = touch

func _stomach(dt: float) -> void:
	if not plate_down and absf($Crate.position.x - $Plate.position.x) <= 5 and absf($Crate.position.y - 120) < 2:
		_seat_crate(true)
	if $Salt.visible and $Acid.overlaps_body($Salt):
		$Salt.hide()
		$Salt.collision_layer = 0
		_audio("salt_dissolve")
	if $Brittle.visible and player.is_on_floor() and absf(player.position.x - $Brittle.position.x) < 22 and absf(player.position.y - ($Brittle.position.y - 4)) < 1.0:
		if brittle_timer < 0.0:
			brittle_timer = 0.42
			$Brittle/Art.set_frame_index(1)
			$Brittle/OtherHalf.set_frame_index(1)
			message.emit("slice.crack")
	if brittle_timer >= 0:
		brittle_timer -= dt
		if brittle_timer <= 0:
			_break_bone()

func hint_key() -> String:
	var x: float = player.position.x
	match number:
		1:
			if not player.shrimp_unlocked:
				return "slice.shrine"
			if x < 152:
				return "stomach.aim"
			if x < 202:
				return "mouth.bone"
			if x < 268:
				return "stomach.candle"
			return "lung.float" if x < 345 else "stomach.brittle"
		2:
			if x < 150:
				return "heart.grip"
			if x < 216:
				return "lung.acid"
			if x < 284:
				return "lung.lift"
			if not plate_down:
				return "slice.plate"
			return "slice.anchor" if not anchor_free else "slice.clear"
	return "brain.rule" if deep_mirror else "act.05"

func snapshot(at_altar: bool) -> Dictionary:
	return {"room": number, "altar": at_altar, "shrimp": player.shrimp_unlocked,
		"plate": plate_down, "anchor": anchor_free, "hearts": player.half_hearts}

func restore(state: Dictionary, gathered: Array) -> void:
	player.shrimp_unlocked = state.get("shrimp", number > 1)
	if number == 1:
		$Shrine/Mark.active = player.shrimp_unlocked
		if gathered.has("1/Orange"):
			$Orange.hide()
			$Orange.collision_layer = 0
	if number == 2:
		anchor_free = state.get("anchor", false)
		if anchor_free:
			$Anchor.hide()
			$Anchor.collision_layer = 0
		if state.get("plate", false):
			_seat_crate(false)
	if state.get("altar", false):
		altar_active = true
		player.altar_spawn = $Altar/Spawn.global_position
		player.last_safe = player.altar_spawn
		player._respawn_at(player.altar_spawn)

