extends Node2D

signal observed(event: String, data: Dictionary)
signal exit_reached
signal save_requested
signal orange_found(id: String)
signal message(key: String)

const FX := preload("res://scripts/pixel_fx.gd")

@export_range(1,6) var number := 1
@export var width := 320
@onready var player := $Player
var plate_down := false
var anchor_exposed := false
var anchor_free := false
var gate_open := false
var altar_active := false
var candle_lit := false
var brittle_timer := -1.0
var leaving := false
var elapsed := 0.0
var at_exit := false
var wind_sideways := false

func _ready() -> void:
	var assist = get_node("/root/AccessibilityManager")
	if number < 6:
		var names := ["Caustics","AcidSurface","WindStream","HeartPulse","Reflection"]
		var levels := [{"strength":0.72}, {"strength":0.83}, {"strength":0.78},
			{"pressure":0.84}, {"ripple_px":2.0,"reveal":0.0}]
		var region: Sprite2D = get_node(names[number - 1])
		assist.bind_effect(region, region.material.shader, levels[number - 1])
	player.observed.connect(observed.emit)
	player.orange_taken.connect(_on_orange)
	player.altar_touched.connect(_on_altar)
	player.shot_impact.connect(_on_impact)
	player.tugged.connect(_observed_grip)
	player.heavy_released.connect(_on_heavy)
	player.room_reset_requested.connect(_reset_mechanisms)
	player.respawned_at_altar.connect(_restore_altar_gate)


func _audio(id: String) -> void:
	get_node("/root/AudioManager").effect(id)

func _on_orange(area: Area2D) -> void:
	observed.emit("orange_collect", {"id":String(area.name)})
	FX.play(self, &"orange_heal_sparkle", area.position)
	get_node("/root/WRRun").record_event("orange_eaten")
	orange_found.emit("%d/%s" % [number, area.name])

func _on_altar(_area: Area2D) -> void:
	altar_active = true
	FX.play(self, &"altar_purple_corrupt" if number == 5 else &"altar_white_cleanse", $Altar/Spawn.position + $Altar.position)
	save_requested.emit()

func _on_impact(target: Object, _point: Vector2) -> void:
	if target == null:
		return
	if target == get_node_or_null("Brittle"):
		_break_bone()
	elif target == get_node_or_null("Valve"):
		_set_wind(not wind_sideways)
	elif target == get_node_or_null("Candle") and not candle_lit:
		candle_lit = true
		$Candle/Art.set_frame_index(1)
		_audio("shrimp_ignite_candle")

func _set_wind(sideways: bool) -> void:
	wind_sideways = sideways
	$Updraft.set_meta("wind_velocity", Vector2(5, 0) if sideways else Vector2(0, -5))
	$WindStream.material.set_shader_parameter("wind", Vector2.RIGHT if sideways else Vector2.UP)
	$Valve/Art.set_frame_index(int(sideways))
	for wind in [$Wind0, $Wind1]:
		wind.rotation = PI / 2 if sideways else 0.0

func _break_bone() -> void:
	if not $Brittle.visible:
		return
	FX.play(self, &"rock_shatter", $Brittle.position)
	$Brittle.hide()
	$Brittle.collision_layer = 0
	brittle_timer = -1
	_audio("shrimp_break_rock")

func _restore_altar_gate() -> void:
	if number == 2 and altar_active:
		_seat_crate(false)

func _observed_grip(target: PhysicsBody2D) -> void:
	if target == get_node_or_null("Anchor"):
		_see_anchor()

func _see_anchor() -> void:
	if not anchor_exposed:
		anchor_exposed = true
		observed.emit("rule_seen", {"rule":"K17"})

func _on_heavy(target: PhysicsBody2D, _direction: Vector2) -> void:
	observed.emit("anchor_yank", {"id":String(target.name)})
	observed.emit("rule_solved", {"rule":"K17"})
	anchor_free = true
	get_node("/root/WRRun").record_event("anchor_pulled")
	FX.play(self, &"k17_anchor_spark", target.position)
	_audio("octo_k17_heavy_yank")
	_update_gate()

func _update_gate() -> void:
	var opened := plate_down if number == 2 else anchor_free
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
	if number == 3:
		_set_wind(false)
		$Brittle/OtherHalf.set_frame_index(0)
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
	if number in [4,6] and not anchor_free and player.octopus_unlocked and absf(player.position.x - $Anchor.position.x) <= 80:
		_see_anchor()
	$Camera.position.x = roundf(clampf(player.position.x, 160, width - 160))
	if altar_active:
		$Altar/Art.set_frame_index(1 if fmod(elapsed, 1.2) < 0.75 else 0)
	if has_node("Orange") and $Orange.visible:
		$Orange/Art.set_frame_index(1 if fmod(elapsed, 1.8) < 0.3 else 0)
	if number == 1 and candle_lit:
		$Candle/Art.set_frame_index(1 + int(elapsed * 7) % 3)
	if number == 2:
		_stomach()
	if number in [2,3]:
		_brittle_step(dt)
	if number in [1,3,4]:
		_shrine_step(dt)
	var touch: bool = $Exit.overlaps_body(player)
	if touch and not at_exit and not leaving:
		if number in [1,3,4] and not _gift_awake():
			message.emit("slice.shrine" if number == 1 else "slice.spirit")
		elif number in [2,4,6] and not gate_open:
			message.emit("slice.plate" if number == 2 else "slice.anchor")
		else:
			_finish_room()
	at_exit = touch

func _gift_awake() -> bool:
	match number:
		1: return player.shrimp_unlocked
		3: return player.puffer_unlocked
		4: return player.octopus_unlocked
	return true

func _shrine_step(dt: float) -> void:
	if _gift_awake():
		var target: Vector2 = player.position + Vector2(-23 * player.facing, -28 + 2*sin(elapsed*3))
		$Companion.position = $Companion.position.move_toward(target, 92.0*dt)
		return
	if not $Shrine.overlaps_body(player):
		return
	match number:
		1: player.shrimp_unlocked = true
		3: player.puffer_unlocked = true
		4: player.octopus_unlocked = true
	observed.emit("ability_unlock", {"ability":{1:"shrimp", 3:"puffer", 4:"octopus"}[number]})
	get_node("/root/WRRun").record_event({1:"gift_shrimp", 3:"gift_puffer", 4:"gift_octopus"}[number])
	$Shrine/Mark.active = true
	$Companion.play(&"cheer")
	FX.play(self, &"altar_white_cleanse", $Shrine.position)
	_audio("altar_save_chime")
	message.emit({1:"slice.unlock", 3:"lung.toggle", 4:"heart.grip"}[number])

func _finish_room() -> void:
	leaving = true
	if number in [1,6]:
		_audio("teeth_snap")
	exit_reached.emit()

func _stomach() -> void:
	if not plate_down and absf($Crate.position.x - $Plate.position.x) <= 5 and absf($Crate.position.y - 120) < 2:
		_seat_crate(true)
	if $Salt.visible and $Acid.overlaps_body($Salt):
		$Salt.hide()
		$Salt.collision_layer = 0
		_audio("salt_dissolve")

func _brittle_step(dt: float) -> void:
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
			return "lung.water" if x < 345 else "stomach.brittle"
		2:
			if x < 165:
				return "stomach.soft"
			return "slice.stones" if x < 282 else "slice.plate"
		3:
			if x < 230:
				return "lung.deep"
			return "slice.vane" if x < 360 else "lung.land"
		4:
			return "heart.ceiling" if x < 320 else "slice.anchor"
		5: return "brain.bridge"
		6:
			if x < 800:
				return "return.head"
			return "return.exit" if anchor_free else "slice.anchor"
	return "slice.controls"

func snapshot(at_altar: bool) -> Dictionary:
	return {"room": number, "altar": at_altar, "shrimp": player.shrimp_unlocked,
		"puffer": player.puffer_unlocked, "octopus": player.octopus_unlocked,
		"plate": plate_down, "anchor": anchor_free, "hearts": player.half_hearts}

func restore(state: Dictionary, gathered: Array) -> void:
	player.shrimp_unlocked = state.get("shrimp", number > 1)
	player.puffer_unlocked = state.get("puffer", number > 3)
	player.octopus_unlocked = state.get("octopus", number > 4)
	if has_node("Shrine"):
		$Shrine/Mark.active = _gift_awake()
		$Companion.play(&"cheer" if _gift_awake() else &"idle")
	if has_node("Orange") and gathered.has("%d/Orange" % number):
		$Orange.hide()
		$Orange.collision_layer = 0
	if number in [4,6] and state.get("anchor", false):
		anchor_free = true
		$Anchor.hide()
		$Anchor.collision_layer = 0
		_update_gate()
	if number == 2 and state.get("plate", false):
		_seat_crate(false)
	if state.get("altar", false):
		altar_active = true
		player.altar_spawn = $Altar/Spawn.global_position
		player.last_safe = player.altar_spawn
		player._respawn_at(player.altar_spawn)

