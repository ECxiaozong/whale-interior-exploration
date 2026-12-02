extends Node2D
## Right-facing pursuit. The source atlas faces left. All body nodes are artwork.
const HEAD := preload("res://assets/npc/whale_ghost_boss/whale_ghost_head.tres")
const BODY := preload("res://assets/npc/whale_ghost_boss/whale_ghost_body_segments.png")
const SPEC := "res://assets/npc/whale_ghost_boss/whale_ghost_head.json"
const BODY_SPEC := "res://assets/npc/whale_ghost_boss/whale_ghost_body.json"
const CHAIN := ["shoulder","ribcage","ribcage","peduncle","flukes"]
const MAX_CHASE_SPEED := 240.0
const ACCELERATION := 540.0
const MAX_STEP := 1.0 / 30.0
const TELEPORT_DISTANCE := 256.0
const TELEPORT_GRACE := 0.35
var speed_px := 83.0
var chase_sign := 1
const SPECTRAL := preload("res://assets/shaders/06_whale_ghost_spectral_aura.gdshader")
var body_tracks: Dictionary
var frames: Dictionary
var head: AnimatedSprite2D
var _echo: Sprite2D
var _pressure := 0.0
var _breath_phase := 0.0
var _velocity_x := 0.0
var _previous_feet := Vector2.ZERO
var _grace_left := 0.0
var _recoil_left := 0.0
var segments: Array[Sprite2D] = []
var touching_head := false
var held_left := 0.0
var beat := 0.0
var age := 0.0
var drifting_y := 0.0
var player

func _ready() -> void:
	frames = JSON.parse_string(FileAccess.get_file_as_string(SPEC)).animations
	body_tracks = JSON.parse_string(FileAccess.get_file_as_string(BODY_SPEC)).animations
	# One translucent impression of the current head frame, behind all hurtboxes.
	_echo = Sprite2D.new()
	_echo.flip_h = true
	add_child(_echo)
	for kind in CHAIN:
		var segment := Sprite2D.new()
		segment.texture = BODY
		segment.hframes = 4
		segment.vframes = 4
		segment.frame = int(body_tracks[kind].row) * 4
		segment.flip_h = true
		segment.modulate.a = 0.62
		add_child(segment)
		var mat: ShaderMaterial = spectral(segment)
		mat.set_shader_parameter("head_mask", 0.0)
		segments.append(segment)
	head = AnimatedSprite2D.new()
	head.sprite_frames = HEAD
	head.flip_h = true
	add_child(head)
	var head_mat: ShaderMaterial = spectral(head)
	head_mat.set_shader_parameter("head_mask", 1.0)
	reset_chase(player.position if is_instance_valid(player) else Vector2.ZERO)

func reset_chase(feet: Vector2) -> void:
	# Keep the current origin if a spawn is outside the subpixel-accurate world.
	if not feet.is_finite() or maxf(absf(feet.x), absf(feet.y)) > 4194304.0:
		feet = position + Vector2(116 * chase_sign, 8)
	touching_head = false
	_previous_feet = feet
	_grace_left = 0.0
	_recoil_left = 0.0
	_velocity_x = 0.0
	_pressure = 0.0
	_breath_phase = 0.0
	_echo.position = Vector2.ZERO
	transform = Transform2D(Vector2(chase_sign,0),Vector2.DOWN,feet-Vector2(116*chase_sign,8))
	held_left = 0.0
	beat = 0.0
	drifting_y = position.y
	head.play(&"chase_glide")
	_pose_body()
	_update_aura(Vector2.ZERO, 0.0)

func hold_boss() -> void:
	held_left = 1.25
	_velocity_x = 0.0
	_recoil_left = 0.0
	head.play(&"stunned_held")

func head_rect() -> Rect2:
	var r: Array = frames[head.animation].frames[head.frame].hurtbox_rect
	# The sprite origin is its center (48,32); horizontal reflection exchanges the left/right edges.
	return Rect2(to_global(Vector2(48-r[0]-r[2],r[1]-32)),Vector2(chase_sign*r[2],r[3])).abs()

func _physics_process(dt: float) -> void:
	if not is_instance_valid(player) or not is_finite(dt) or dt < 0.0:
		return
	var feet: Vector2 = player.position
	if not feet.is_finite():
		_grace_left = TELEPORT_GRACE
		return
	dt = minf(dt, MAX_STEP)
	var distance := position.distance_to(feet)
	if distance <= 96.0 and _previous_feet.distance_squared_to(feet) > TELEPORT_DISTANCE * TELEPORT_DISTANCE:
		_grace_left = TELEPORT_GRACE
	else:
		_grace_left = maxf(0.0, _grace_left - dt)
	_previous_feet = feet
	var target_pressure := 1.0 - smoothstep(32.0, 192.0, distance)
	_pressure = move_toward(_pressure, target_pressure, 4.0 * dt)
	_breath_phase = fmod(_breath_phase + (2.6 + _pressure) * dt, TAU)
	age += dt
	var before := position
	if held_left > 0.0:
		held_left = maxf(0.0, held_left - dt)
		if held_left == 0.0:
			beat = 0.0
			head.play(&"chase_glide")
	else:
		_chase(feet, dt)
	_pose_body()
	_update_aura(position - before, dt)
	if _grace_left > 0.0 or distance > 96.0:
		touching_head = false
		return
	var hull: Rect2 = player.body_rect()
	var on_head := head_rect().intersects(hull)
	if on_head and not touching_head:
		get_parent().observed.emit("boss_contact", {"part":"head"})
	touching_head = on_head
	if on_head and held_left <= 0.0 and _recoil_left <= 0.0 and player._invulnerable <= 0.0:
		player.sound("whale_ghost_roar")
		player.take_whale_hit()
		_recoil_left = 0.42
		_velocity_x = -180.0 * chase_sign

func _chase(feet: Vector2, dt: float) -> void:
	beat = fmod(beat + dt, 8.0 * 60.0 / 145.0)
	var dx := feet.x - position.x
	var base := speed_px if is_finite(speed_px) else 83.0
	var speed := clampf(base + (dx * chase_sign - 65.0) * 0.65, 40.0, 210.0)
	if beat > 7.0 * 60.0 / 145.0:
		head.play(&"chomp_lunge")
		speed = minf(speed + 95.0, MAX_CHASE_SPEED)
	elif beat > 5.0 * 60.0 / 145.0:
		if head.animation != &"roar_telegraph":
			head.play(&"roar_telegraph")
			for event in frames.roar_telegraph.frames[0].events:
				if event.type == "audio":
					player.sound(String(event.file).get_file().get_basename())
		speed *= 0.3
	else:
		head.play(&"chase_glide")
	if _recoil_left > 0.0:
		position.x += _velocity_x * minf(dt, _recoil_left)
		_recoil_left = maxf(0.0, _recoil_left - dt)
	else:
		_velocity_x = move_toward(_velocity_x, signf(dx) * speed, ACCELERATION * dt)
		var step_x := _velocity_x * dt
		position.x += clampf(step_x, -absf(dx), absf(dx))
	drifting_y = move_toward(drifting_y, feet.y - 6.0, 48.0 * dt)
	position.y = move_toward(position.y, drifting_y + (1.0 + 1.25 * _pressure) * sin(_breath_phase), 60.0 * dt)

func _update_aura(motion: Vector2, dt: float) -> void:
	# Carry the previous silhouette forward with a short lag in local coordinates.
	var local_motion := Vector2(motion.x * chase_sign, motion.y)
	_echo.position = (_echo.position - local_motion).limit_length(18.0) * exp(-7.0 * dt)
	_echo.texture = head.sprite_frames.get_frame_texture(head.animation, head.frame)
	_echo.modulate = Color(0.19, 0.40, 0.49, 0.06 + 0.26 * _pressure)
	var aura := 0.40 + 0.55 * _pressure
	head.material.set_shader_parameter("aura", aura)
	for segment in segments:
		segment.material.set_shader_parameter("aura", aura)

func _pose_body() -> void:
	var socket := Vector2(-48, 0)
	for i in segments.size():
		var sprite := segments[i]
		var track: Dictionary = body_tracks[CHAIN[i]]
		var phase: int = (int(age * float(track.fps)) + i) % 4
		var frame_data: Dictionary = track.frames[phase]
		sprite.frame = int(track.row) * 4 + phase
		sprite.rotation = sin(age * 3.5 - i * 0.8) * (0.025 + i * 0.012)
		# The mirrored inlet is measured from the center of the 64-pixel sprite.
		var inlet: Array = frame_data.socket_in_px
		var inlet_offset := Vector2(32-inlet[0], inlet[1]-32).rotated(sprite.rotation)
		sprite.position = socket - inlet_offset
		if frame_data.socket_out_px != null:
			var outlet: Array = frame_data.socket_out_px
			socket = sprite.position + Vector2(32-outlet[0], outlet[1]-32).rotated(sprite.rotation)

func spectral(sprite: CanvasItem) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SPECTRAL
	sprite.material = mat
	return mat
