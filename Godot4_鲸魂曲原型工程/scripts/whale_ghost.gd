extends Node2D
## Right-facing pursuit. The source atlas faces left. All body nodes are artwork.
const HEAD := preload("res://assets/npc/whale_ghost_boss/whale_ghost_head.tres")
const BODY := preload("res://assets/npc/whale_ghost_boss/whale_ghost_body_segments.png")
const SPEC := "res://assets/npc/whale_ghost_boss/whale_ghost_head.json"
const BODY_SPEC := "res://assets/npc/whale_ghost_boss/whale_ghost_body.json"
const CHAIN := ["shoulder","ribcage","ribcage","peduncle","flukes"]
@export var spectral_shader: Shader
var body_tracks: Dictionary
var frames: Dictionary
var head := AnimatedSprite2D.new()
var segments: Array[Sprite2D] = []
var touching_head := false
var touching_body := false
var held_left := 0.0
var beat := 0.0
var age := 0.0
var drifting_y := 0.0
@onready var player = get_parent().get_node("Player")

func _ready() -> void:
	frames = JSON.parse_string(FileAccess.get_file_as_string(SPEC)).animations
	body_tracks = JSON.parse_string(FileAccess.get_file_as_string(BODY_SPEC)).animations
	for kind in CHAIN:
		var segment := Sprite2D.new()
		segment.texture = BODY
		segment.hframes = 4
		segment.vframes = 4
		segment.frame = int(body_tracks[kind].row) * 4
		segment.flip_h = true
		segment.modulate.a = 0.62
		add_child(segment)
		var mat: ShaderMaterial = get_node("/root/AccessibilityManager").bind_effect(segment, spectral_shader, {"aura":0.86})
		mat.set_shader_parameter("head_mask", 0.0)
		segments.append(segment)
	head.sprite_frames = HEAD
	head.flip_h = true
	add_child(head)
	var head_mat: ShaderMaterial = get_node("/root/AccessibilityManager").bind_effect(head, spectral_shader, {"aura":0.86})
	head_mat.set_shader_parameter("head_mask", 1.0)
	reset_chase(player.position)

func reset_chase(feet: Vector2) -> void:
	touching_head = false
	touching_body = false
	position = feet - Vector2(116, 8)
	held_left = 0.0
	beat = 0.0
	drifting_y = position.y
	head.play(&"chase_glide")
	_pose_body()

func hold_boss() -> void:
	held_left = 1.25
	head.play(&"stunned_held")

func head_rect() -> Rect2:
	var r: Array = frames[head.animation].frames[head.frame].hurtbox_rect
	# The sprite origin is its center (48,32); horizontal reflection exchanges the left/right edges.
	return Rect2(global_position + Vector2(48 - r[0] - r[2], r[1] - 32), Vector2(r[2], r[3]))

func _physics_process(dt: float) -> void:
	age += dt
	if held_left > 0.0:
		held_left = maxf(0.0, held_left - dt)
		if held_left == 0.0:
			beat = 0.0
			head.play(&"chase_glide")
	else:
		beat = fmod(beat + dt, 8.0 * 60.0 / 145.0)
		var gap: float = player.position.x - position.x
		var speed := clampf(83.0 + (gap - 65.0) * 0.65, 40.0, 210.0)
		if beat > 7.0 * 60.0 / 145.0:
			head.play(&"chomp_lunge")
			speed += 95.0
		elif beat > 5.0 * 60.0 / 145.0:
			if head.animation != &"roar_telegraph":
				head.play(&"roar_telegraph")
				for event in frames.roar_telegraph.frames[0].events:
					if event.type == "audio":
						player.sound(String(event.file).get_file().get_basename())
			speed *= 0.3
		else:
			head.play(&"chase_glide")
		position.x = move_toward(position.x, player.position.x, speed * dt)
		drifting_y = move_toward(drifting_y, player.position.y - 6.0, 48.0 * dt)
		position.y = drifting_y + 2.0 * sin(age * 3.0)
	_pose_body()
	var hull: Rect2 = player.body_rect()
	var on_head := head_rect().intersects(hull)
	var on_body := false
	for segment in segments:
		# Transparent atlas padding belongs to neither contact surface.
		var local_center := segment.to_local(hull.get_center())
		if segment.get_rect().has_point(local_center) and segment.is_pixel_opaque(local_center):
			on_body = true
			break
	if on_head and not touching_head:
		get_parent().observed.emit("boss_contact", {"part":"head"})
	if on_body and not touching_body:
		get_parent().observed.emit("boss_contact", {"part":"body"})
	touching_head = on_head
	touching_body = on_body
	if on_head and player._invulnerable <= 0.0:
		player.sound("whale_ghost_roar")
		player.take_whale_hit()
		position.x = minf(position.x, player.position.x - 92.0)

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
