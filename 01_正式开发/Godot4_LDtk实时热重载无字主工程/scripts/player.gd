extends CharacterBody2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## Feet are the simulation origin. Velocities in the calibration file are in tiles/second.
signal observed(event: String, data: Dictionary)
signal orange_taken(area: Area2D)
signal special_orange_taken(area: Area2D)
signal altar_touched(area: Area2D)
signal jump_pressed
signal shot_impact(target: Object, contact: Vector2)
signal slipped
signal membrane_learned
signal died
signal respawned_at_altar
const FX := preload("res://scripts/pixel_fx.gd")
const JellyFeedback := preload("res://scripts/electric_jelly_feedback.gd")
const ShrimpFX := preload("res://scripts/shrimp_recoil_fx.gd")
const BASE := preload("res://assets/sprites/hippo_base_sheet.tres")
const PUFFER := preload("res://assets/sprites/hippo_puffer_sheet.tres")
const OCTO := preload("res://assets/sprites/octopus_hat_cling_sheet.tres")
const CLAW := preload("res://assets/sprites/shrimp_claw_vfx_sheet.tres")
const CALIBRATION := "res://assets/data/physics_calibrated.json"
var pad_trigger_down := false
@onready var body_sprite: AnimatedSprite2D = $Visual/Body
const IMPACT_SHADER := preload("res://assets/shaders/07_hitstop_flash_and_pixel_outline.gdshader")
var flash_layer: Sprite2D
var flash_ticks := 0
var coyote := 0.0
var buffer := 0.0
var stable_frames := 0
var slip_contact := false
var moving_crate := false
var in_wind := false
var dry_horizontal_wind := false
var wind_anchored := false
var _wind_slipping := false
var foot_clock := 0.0
var pose_time := 0.0
var pose: StringName
var facing := 1

signal health_changed(half_hearts: int)
signal room_reset_requested
signal plug_pulled(target: PhysicsBody2D)
signal heavy_released(target: PhysicsBody2D, recoil_direction: Vector2)
signal tugged(target: PhysicsBody2D)
signal shot_fired(direction: Vector2, hit: Object, granted_recoil: bool)

const SURFACES := {
	"hard_rough": [true, true],   # 硬骨壁：虾借力、章鱼可吸
	"soft_rough": [false, true],  # 软肉壁：吸收射击、章鱼可吸
	"hard_smooth": [true, false], # 光滑硬壁：虾借力、章鱼滑脱
	"soft_smooth": [false, false] # 粘液软肉：双禁
}
const GRIP_DIRECTIONS: Array[Vector2] = [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]
const BASE_HEALTH_LIMIT := 4
const MAX_HEALTH_LIMIT := 12
const FULL_HEALTH := BASE_HEALTH_LIMIT
const EPS := 0.001
const PUFFER_LIP_PX := 0.25
const PUFFER_BANK_DEPTH := 4.0
# 仅控制无外力时的空中微调，单位为格/秒和格/秒²。
const PUFFER_STEER_SPEED := 1.8
const PUFFER_STEER_ACCEL := 14.0
const PUFFER_STEER_STOP := 8.0

@export var room_root: Node2D
# 祭坛和存档只写真实授能。临时全开不改变已取得的能力。
var earned_abilities := {"shrimp": true, "puffer": false, "octopus": false}
var debug_all_skills := false
var debug_invincible := false
@export var shrimp_unlocked := true:
	get: return debug_all_skills or earned_abilities.shrimp
	set(value): earned_abilities.shrimp = value
@export var puffer_unlocked := false:
	get: return debug_all_skills or earned_abilities.puffer
	set(value): earned_abilities.puffer = value
@export var octopus_unlocked := false:
	get: return debug_all_skills or earned_abilities.octopus
	set(value): earned_abilities.octopus = value
var mouse_aim := false
var twin_stick_arrows := true
var reverse_dash_aim := false
var puffer_can_walk := false
var camera_pan_locked := false
var mimic_move_x := 0
var mimic_jump_seq := 0
var mimic_shot_seq := 0
var mimic_shot_dir := Vector2.ZERO

var cfg: Dictionary
var tile: float
var gravity_sign := 1.0
var health_limit := FULL_HEALTH
var half_hearts := FULL_HEALTH
var inflated := false
var air_shot_ready := true
var last_safe: Vector2
var altar_spawn: Vector2
var room_spawn: Vector2

var _shape: RectangleShape2D
var _shape_node: CollisionShape2D
var _visual: Node2D
var _surface_dir := Vector2.ZERO
var _contour := preload("res://scripts/octo_contour.gd").new()
var _cling_run := 0.0
var grip_resume_y := INF
var _cling_tangent := Vector2.ZERO
var _grip_direction := Vector2.ZERO
var _grip: PhysicsBody2D
var _boxes: Dictionary = {} # CharacterBody2D -> 起始 Transform2D
var _box_slides: Dictionary = {} # CharacterBody2D -> 剩余位移（像素）
var _box_fall: Dictionary = {} # CharacterBody2D -> 下落速度（像素/秒）
var _carry_box: CharacterBody2D
var _carry_shape_owner: int
var _pulse_vx := 0.0
var _acid_slide_vx := 0.0
# 上一拍随风或脉冲临时增加的速度；下一拍只继承自身惯性。
var _transport_vx := 0.0
var _pulse_left := 0
var _cooldown := 0
var _hitstop := 0
var _shock_left := 0.0
var _release_left := 0.0
var _invulnerable := 0.0
var _float_depth := 0.0
var _float_volume: Area2D
var _inside_acid := false
var _inside_altar: Area2D
var _jump_requested := false
var _toggle_requested := false
var _shot_aim := Vector2.ZERO
var _hat := false
var _squash := Vector2.ONE
var _aura_sprite: Sprite2D
var _aura_pulse := 0.0
var _dust_tex: ImageTexture
var _recoil_protect_left := 0.0
var _recoil_protect_dir := 0
var _arrow_prev := Vector2i.ZERO
var _arrow_chord_timer := 0.0
var _arrow_armed := false
var _aim_lock := false
var _aim_indicator_dir := Vector2.ZERO
var _aim_indicator_left := 0.0
var _aim_reticle: AimReticle
var _recoil_total_px := 0.0
var _ground_recoil_y := INF
var _steady_pulse := false
var _pulse_total := 0
var _shrimp_rising := false
var _air_hang_left := 0.0
var _jump_held_phys := false
var _normal_jump_rising := false
var _shot_buffer := 0.0
var _buffered_aim := Vector2.ZERO
# 和瞄准方向一起穿过顿帧与输入缓冲。负值表示普通射击。
var _press_clock := -1.0
var shot_clock := -1.0
var _peak_fall_vy := 0.0
var _prev_walk_x := 0
var learned_membrane := false
var membrane_hint_cooldown := 0.0
var _drop_through_left := 0.0
var _drop_platforms: Array[PhysicsBody2D] = []
var _nearby_orange: Area2D
var _nearby_altar: Area2D
var _e_was_down := false

class AimReticle extends Node2D:
	var dir := Vector2.ZERO
	var alpha := 0.0
	var reverse_mode := false

	func _draw() -> void:
		if alpha <= 0.02 or dir.length() < 0.1:
			return
		var u := dir.normalized()
		var perp := Vector2(-u.y, u.x)
		var tip := u * 16.0
		var col := Color(0.98, 0.84, 0.36, alpha) if reverse_mode else Color(0.32, 0.96, 1.0, alpha)
		var core := Color(1.0, 1.0, 1.0, alpha * 0.92)
		# 无字极简像素准星：发光箭头 + 方向微点
		draw_colored_polygon(PackedVector2Array([tip + u * 3.0, tip - u * 2.0 + perp * 3.0, tip - u * 2.0 - perp * 3.0]), col)
		draw_rect(Rect2(tip - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), core)
		if reverse_mode:
			var blast := -u * 12.0
			draw_rect(Rect2(blast - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(0.32, 0.96, 1.0, alpha * 0.7))

func _ready() -> void:
	var path := CALIBRATION
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("缺少或无法解析标定参数：" + path)
		set_physics_process(false)
		return
	cfg = parsed
	cfg.octopus.cling_speed = 4.4
	cfg.movement.fall_gravity_mult = 1.38
	cfg.movement.apex_hang_mult = 0.82
	cfg.movement.jump_cut_mult = 2.4
	cfg.shrimp.hitstop_frames = 4
	cfg.shrimp.air_hitstop_frames = 2
	cfg.shrimp.recoil_gravity_mult = 1.58
	cfg.shrimp.recoil_decay = 0.72
	cfg.shrimp.air_hang_seconds = 0.11
	tile = float(cfg.tile_px)
	if Engine.physics_ticks_per_second != int(cfg.simulation_hz):
		push_warning("请将项目 Physics Ticks per Second 设为 %d" % int(cfg.simulation_hz))
	if room_root == null:
		room_root = get_parent() as Node2D
	for child in get_children():
		if child is CollisionShape2D:
			_shape_node = child as CollisionShape2D
			break
	if _shape_node == null:
		_shape_node = CollisionShape2D.new()
		add_child(_shape_node)
	_shape = RectangleShape2D.new()
	_shape_node.shape = _shape
	_carry_shape_owner = create_shape_owner(self)
	_visual = get_node_or_null("Visual") as Node2D
	body_sprite.offset = Vector2.ZERO

	flash_layer = Sprite2D.new()
	body_sprite.add_child(flash_layer)
	var impact := ShaderMaterial.new()
	impact.shader = IMPACT_SHADER
	impact.set_shader_parameter("outline", 0.0)
	flash_layer.material = impact
	flash_layer.hide()
	body_sprite.frame_changed.connect(_sync_flash)
	_setup_juice_visuals()
	_set_size(false)
	# 矩形保留微小求解间隙，使本体可通过整 1 格白盒通道。
	safe_margin = tile * 0.001
	floor_snap_length = 0.0
	room_spawn = global_position
	last_safe = room_spawn
	altar_spawn = room_spawn
	health_changed.emit(half_hearts)

func _rhythm_target():
	if is_instance_valid(room_root) and room_root.has_method("rhythm_target"):
		return room_root.rhythm_target()
	return null

func _request_shot(aim: Vector2) -> void:
	var target = _rhythm_target()
	# 同一帧补方向只修正瞄准，不覆盖第一下的时刻。
	if target != null and _press_clock < 0.0:
		var ready_now := shrimp_unlocked and not camera_pan_locked and _hitstop == 0 and _cooldown <= 1
		_press_clock = target.capture_press(ready_now)
	_shot_aim = aim

func _aim_arrow(dir: Vector2i) -> void:
	_arrow_prev = dir
	_arrow_armed = false
	_request_shot(Vector2(dir).normalized())
	_aim_indicator_dir = _shot_aim
	_aim_indicator_left = 0.24

func handle_action(event: InputEvent) -> void:
	# 听答区用按下沿接住两次物理帧之间的短点，长按与第二轴不重复开火。
	if twin_stick_arrows and shrimp_unlocked and event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN] and _arrow_prev == Vector2i.ZERO:
			var dir := _physical_arrow_vec()
			if dir == Vector2i.ZERO:
				dir = {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}[key]
			if _rhythm_target() != null:
				_aim_arrow(dir)
			else:
				_arm_arrow(dir)
			return
	if event.is_action_pressed("wr_jump"):
		_jump_requested = true
		if event is InputEventKey or event is InputEventJoypadButton:
			_jump_held_phys = true
	elif event.is_action_released("wr_jump"):
		if event is InputEventKey or event is InputEventJoypadButton:
			_jump_held_phys = false
	elif event.is_action_pressed("wr_inflate"):
		_toggle_requested = true
	elif event.is_action_pressed("wr_shoot") and not pad_trigger_down:
		var arrow_v := _physical_arrow_vec() if twin_stick_arrows else Vector2i.ZERO
		var aim := Vector2(arrow_v) if arrow_v != Vector2i.ZERO else _read_move_vec()
		var resolved := aim.snapped(Vector2.ONE).normalized() if aim.length() > 0.3 else Vector2(facing, 0)
		if reverse_dash_aim and arrow_v == Vector2i.ZERO:
			resolved = -resolved
		# 有方向时完全服从玩家。无方向时，允许正在应答的机关提示吸附面。
		if aim.is_zero_approx() and _hat and last_cling != Vector2.ZERO and room_root.has_method("resting_shot_aim"):
			resolved = room_root.resting_shot_aim(resolved)
		_request_shot(resolved)
		_aim_indicator_dir = -resolved if (reverse_dash_aim and arrow_v == Vector2i.ZERO) else resolved
		_aim_indicator_left = 0.24
		pad_trigger_down = true
	elif event.is_action_released("wr_shoot"):
		pad_trigger_down = false
	elif mouse_aim and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var main_node := get_tree().current_scene
		if main_node != null and main_node.has_method("mouse_aim_vector"):
			var aim_dir: Vector2 = main_node.mouse_aim_vector(_center())
			if aim_dir.length() > 0.05:
				_request_shot(aim_dir.normalized())

func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_e_was_down = GameKeys.held(KEY_E)
	if what == NOTIFICATION_PAUSED:
		_clear_input()
		pad_trigger_down = false

func _sync_flash() -> void:
	flash_layer.visible = flash_ticks > 0 or _shock_left > 0.0
	if flash_layer.visible:
		var frames := body_sprite.sprite_frames
		if not frames.has_animation(body_sprite.animation) or body_sprite.frame >= frames.get_frame_count(body_sprite.animation):
			flash_layer.hide()
			return
		flash_layer.self_modulate.a = 1.0
		flash_layer.texture = body_sprite.sprite_frames.get_frame_texture(body_sprite.animation, body_sprite.frame)
		flash_layer.centered = body_sprite.centered
		flash_layer.offset = body_sprite.offset
		flash_layer.flip_h = body_sprite.flip_h
		flash_layer.flip_v = body_sprite.flip_v

func _impact_flash(mode: int, frames: int) -> void:
	flash_ticks = frames
	# During electrocution the white silhouette takes its tint from the body.
	flash_layer.material.set_shader_parameter("flash_mode", 1 if _shock_left > 0.0 else mode)
	_sync_flash()

func _trigger_shock_fx(duration: float) -> void:
	_shock_left = duration
	_hitstop = maxi(_hitstop, roundi(0.045 * Engine.physics_ticks_per_second))
	_update_shock_sprite()

func _update_shock_sprite() -> void:
	if _shock_left <= 0.0:
		body_sprite.modulate = Color.WHITE
		body_sprite.offset = Vector2.ZERO
	else:
		match ceili(_shock_left * 24.0) % 3:
			1:
				body_sprite.modulate = Color(2.2, 2.5, 2.8, 1.0)
				body_sprite.offset = Vector2(-2, 1)
			0:
				body_sprite.modulate = Color(2.4, 2.2, 0.7, 1.0)
				body_sprite.offset = Vector2(2, -2)
			2:
				body_sprite.modulate = Color(0.18, 0.28, 0.45, 1.0)
				body_sprite.offset = Vector2(-1, -1)
	_sync_flash()

func _clear_shock_fx() -> void:
	if _shock_left > 0.0:
		_shock_left = 0.0
		flash_ticks = 0
		_update_shock_sprite()
	var sparks := get_node_or_null("HeroShockArcs")
	if sparks != null:
		sparks.free()

const DROWN_SECONDS := 600.0
var submerged_seconds := 0.0
var _sound_submerged := false

func _physics_process(dt: float) -> void:
	if _shock_left > 0.0:
		_shock_left = maxf(0.0, _shock_left - dt)
		_update_shock_sprite()
	if flash_ticks > 0:
		flash_ticks -= 1
		_sync_flash()
	if _hitstop > 0:
		if _carry_box != null and not Input.is_action_pressed("wr_cling"):
			_hat = false
			_carry_box = null
		_poll_arrow_fire(dt)
		if _shot_aim != Vector2.ZERO:
			_buffer_shot()
		if not Input.is_action_pressed("wr_cling"):
			_hat = false
			_carry_box = null
		_hitstop -= 1
		return
	_cooldown = maxi(0, _cooldown - 1)
	_release_left = maxf(0.0, _release_left - dt)
	_invulnerable = maxf(0.0, _invulnerable - dt)
	_air_hang_left = maxf(0.0, _air_hang_left - dt)
	membrane_hint_cooldown = maxf(0.0, membrane_hint_cooldown - dt)
	if _drop_through_left > 0.0:
		_drop_through_left = maxf(0.0, _drop_through_left - dt)
		if _drop_through_left <= 0.0:
			_clear_drop_exceptions()
	if _toggle_requested and puffer_unlocked:
		_try_toggle()
	var move_v := _read_move_vec()
	var x := int(signf(move_v.x))
	var y := int(signf(move_v.y))
	_aim_lock = GameKeys.held(KEY_ALT) and not (is_instance_valid(room_root) and room_root.get("settings") is Dictionary and room_root.settings.get("disable_shift", false))
	_poll_arrow_fire(dt)
	if _shot_aim != Vector2.ZERO:
		_buffer_shot()
	else:
		_shot_buffer = maxf(0.0, _shot_buffer - dt)
	_recoil_protect_left = maxf(0.0, _recoil_protect_left - dt)
	if x != _recoil_protect_dir:
		_recoil_protect_left = 0.0
	var wearing := octopus_unlocked and not inflated and Input.is_action_pressed("wr_cling")
	if wearing and not _hat:
		sound("octo_hat_pop")
		_pose(&"hat_pop", 0.36)
	_hat = wearing
	if x != 0:
		facing = x
	pose_time = maxf(0.0, pose_time - dt)
	foot_clock = maxf(0.0, foot_clock - dt)
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, dt * 16.0))
	_aura_pulse = maxf(0.0, _aura_pulse - dt * 3.5)
	_aim_indicator_left = maxf(0.0, _aim_indicator_left - dt)
	moving_crate = false
	var water := _water_at_feet()
	_sound_submerged = water != null and _center().y > _waterline(water)
	if _tick_submersion(water, dt):
		return
	_track_float(water)
	_update_grip(y, x)
	var fired := false
	if _shot_buffer > 0.0 and _buffered_aim != Vector2.ZERO and shrimp_unlocked and _cooldown == 0 and not camera_pan_locked:
		var shot_vec := _buffered_aim
		_shot_buffer = 0.0
		_buffered_aim = Vector2.ZERO
		var musician = _rhythm_target() if shot_clock >= 0.0 else null
		if musician != null and musician.play_tap():
			_cooldown = int(cfg.shrimp.cooldown_frames)
			_squash = Vector2(1.15, 0.84)
		else:
			fired = _fire(shot_vec, water != null, dt)
		shot_clock = -1.0
		if fired:
			mimic_shot_seq += 1
			mimic_shot_dir = shot_vec
	coyote = 0.11 if is_on_floor() and velocity.y * gravity_sign >= 0.0 else maxf(0.0, coyote - dt)
	if _jump_requested and not camera_pan_locked and not fired:
		jump_pressed.emit()
	buffer = 0.14 if (_jump_requested and not camera_pan_locked) else maxf(0.0, buffer - dt)
	var jump := buffer > 0.0 and not fired and not camera_pan_locked
	if jump and coyote > 0.0 and not (water != null and inflated):
		mimic_jump_seq += 1
	_clear_input()
	_update_aim_reticle(x, y)
	_update_visual()
	var grounded := is_on_floor()
	if not grounded:
		_peak_fall_vy = maxf(_peak_fall_vy, velocity.y * gravity_sign)
	else:
		_peak_fall_vy = 0.0
	var eff_x := 0 if camera_pan_locked or (_aim_lock and grounded) or (_recoil_protect_left > 0.0 and x == _recoil_protect_dir) else x
	if grounded and eff_x != 0 and eff_x != _prev_walk_x and _squash.distance_to(Vector2.ONE) < 0.06:
		_squash = Vector2(1.09, 0.93)
	_prev_walk_x = eff_x
	mimic_move_x = eff_x
	var previous_y := position.y
	_move_player(eff_x, 0 if camera_pan_locked else y, jump, water, dt)
	var mirror := _room_mirror()
	if mirror != null and mirror.hit_axis(previous_y):
		return
	if not grounded and is_on_floor():
		var heavy_land := _peak_fall_vy > 14.5 * tile
		sound("hippo_land", 1.0 if heavy_land else -1.5)
		_pose(&"landing", 0.11 if heavy_land else 0.08)
		_squash = Vector2(1.34, 0.70) if heavy_land else Vector2(1.20, 0.82)
		_spawn_dust(global_position, 8 if heavy_land else 4, water != null)
		_peak_fall_vy = 0.0
	if is_on_floor() and x != 0 and foot_clock <= 0.0:
		var floor_hit := _ray(-up_direction, 0.15)
		var steps := "hippo_step_bone" if _material(floor_hit)[0] else "hippo_step_flesh"
		sound("hippo_push_box" if moving_crate else steps)
		_spawn_dust(global_position + Vector2(-facing * 4.0, 0.0), 2, water != null)
		foot_clock = 0.30
	_move_boxes(dt)
	if _process_areas():
		stable_frames = 0
	else:
		_record_safe_floor()
	_poll_interaction()
	_update_visual()

func has_pending_beat() -> bool:
	return _press_clock >= 0.0 or (shot_clock >= 0.0 and _shot_buffer > 0.0)

func _buffer_shot() -> void:
	_buffered_aim = _shot_aim
	shot_clock = _press_clock
	_shot_buffer = 0.11
	_shot_aim = Vector2.ZERO
	_press_clock = -1.0

func _clear_input() -> void:
	_press_clock = -1.0
	_jump_requested = false
	_toggle_requested = false
	_shot_aim = Vector2.ZERO

func _center() -> Vector2:
	return _shape_node.global_position

func _size_tiles() -> float:
	return float(cfg.puffer.size_tiles if inflated else cfg.movement.size_tiles)

func set_gravity_sign(value: float) -> void:
	if gravity_sign == value:
		return
	_contour.reset()
	gravity_sign = value
	up_direction = Vector2.UP * value
	_shape_node.position.y = -absf(_shape_node.position.y) * value
	_update_visual()

func _set_size(puff: bool) -> void:
	inflated = puff
	var side := _size_tiles() * tile
	var width := (side - 0.004 * tile) if puff else (side * 0.80)
	var height := (side - 0.004 * tile) if puff else (side - 0.15 * tile)
	_shape.size = Vector2(width, height)
	_shape_node.position = up_direction * (height * 0.5)
	_update_visual()

func _try_toggle() -> void:
	if not puffer_unlocked:
		return
	if inflated:
		sound("puffer_deflate")
		_set_size(false)
		_float_volume = null
		return
	var side := float(cfg.puffer.size_tiles) * tile
	var test := RectangleShape2D.new()
	test.size = Vector2.ONE * (side - 0.004 * tile)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = test
	query.transform = Transform2D(0, global_position + up_direction * side * 0.5)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var space := get_world_2d().direct_space_state
	# 秤臂倾斜时，变宽的脚掌需要沿上方向让出斜坡高度。仍完整检测头顶、墙和箱子。
	var lift := Vector2.ZERO
	if is_on_floor():
		for i in get_slide_collision_count():
			var contact := get_slide_collision(i)
			var support := contact.get_collider()
			if support != null and support.has_method("inflation_clearance") and contact.get_normal().dot(up_direction) > 0.7:
				lift = up_direction * (support.inflation_clearance(query, _shape.size.x) + safe_margin)
				query.transform = query.transform.translated(lift)
				break
	var hits := space.intersect_shape(query, 1)
	if not hits.is_empty() and lift != Vector2.ZERO:
		return
	if not hits.is_empty():
		# 收身贴墙后，允许向空侧让出半宽增量。只认地形侧面，不从低顶下挤出。
		var wall := hits[0].collider as StaticBody2D
		if wall == null or not wall.has_meta("cell") or not wall.has_meta("bounds"):
			return
		var bounds: Rect2 = wall.get_meta("bounds")
		var away := signf(global_position.x - wall.global_position.x)
		var gap := absf(global_position.x - wall.global_position.x) - bounds.size.x * 0.5
		var shift := Vector2(away * (test.size.x * 0.5 + safe_margin - gap), 0)
		if gap < _shape.size.x * 0.5 - EPS:
			return
		query.transform = query.transform.translated(shift)
		if not space.intersect_shape(query, 1).is_empty() or test_move(global_transform, shift, null, EPS):
			return
		global_position += shift
	if lift != Vector2.ZERO:
		if test_move(global_transform, lift, null, EPS):
			return
		global_position += lift
	sound("puffer_inflate")
	_pose(&"inflate", 0.32)
	_set_size(true)
	_hat = false
	_grip = null
	_surface_dir = Vector2.ZERO
	_carry_box = null

func _ray_end(direction: Vector2, extra_tiles: float) -> Vector2:
	# 射程从矩形侧边/角的交点起算；射线从中心出发，避免贴面时穿透墙体。
	var radius := _size_tiles() * tile * 0.5 / maxf(absf(direction.x), absf(direction.y))
	return _center() + direction * (radius + extra_tiles * tile)

func _ray(direction: Vector2, extra_tiles: float) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(_center(), _ray_end(direction, extra_tiles), collision_mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query)

func _grip_terrain(body: Object) -> bool:
	return body is TileMapLayer or (body is StaticBody2D and body.has_meta("cell") and not body.is_in_group("one_way"))

func _material(hit: Dictionary) -> Array:
	var body: Object = hit.get("collider")
	if body is TileMapLayer:
		var cell: Vector2i = body.get_coords_for_body_rid(hit.rid)
		var data: TileData = body.get_cell_tile_data(cell)
		if data:
			return [data.get_custom_data("can_shrimp_recoil"), data.get_custom_data("can_octo_cling")]
	if body == null:
		return [false, false]
	var default_id := "soft_smooth"
	if body is PhysicsBody2D and (body.is_in_group("bone_box") or _is_heavy(body)):
		default_id = "hard_rough"
	return SURFACES.get(str(body.get_meta("surface", default_id)), SURFACES["soft_smooth"])

func _is_heavy(body: PhysicsBody2D) -> bool:
	return body.is_in_group("heavy_hatch") or body.is_in_group("heavy_plug")

func _update_grip(y: int = 0, x: int = 0) -> void:
	var previous := _grip
	_grip = null
	_surface_dir = Vector2.ZERO
	var old_dir := last_cling
	last_cling = Vector2.ZERO
	# 单向井由过房初速托过接收面。重新抓墙会截断上升，使半途松手的玩家坠出地图。
	if velocity.y < 0 and position.y > grip_resume_y:
		_contour.reset()
		return
	grip_resume_y = INF
	if not _hat:
		if _contour.normal != Vector2.ZERO:
			_contour.reset()
		_carry_box = null
		slip_contact = false
		return
	if _release_left > 0.0 or _carry_box != null:
		_contour.reset()
		return
	var slick := false
	var faces := {}
	var blocked := false
	# 刚沿墙上爬就改为横向离墙时，允许提前 2px 转顶。原距离内的抓物规则不变。
	var turning := old_dir.x * x < 0 and y == 0 and _cling_tangent == up_direction
	for direction in GRIP_DIRECTIONS:
		# 沿已吸住的面多容一像素，初次吸附距离保持原标定。
		var reach := float(cfg.octopus.contact_reach_tiles)
		if direction == old_dir:
			reach += 1.0 / tile
		var corner := turning and direction == up_direction
		var hit := _ray(direction, reach + 2.0 / tile if corner else reach)
		if direction == _contour.normal:
			blocked = not hit.is_empty()
		var body: Object = hit.get("collider")
		if body == null or body.get_meta("seated", false):
			continue
		var extended := corner and direction.dot(hit.position - _ray_end(direction, reach)) > 0.0
		if extended and not _grip_terrain(body):
			continue
		# 向上穿膜时，不能把薄膜下表面误认成转角天花板。
		if direction == up_direction and old_dir.x != 0 and y * gravity_sign <= 0 and body.is_in_group("one_way"):
			continue
		if not _material(hit)[1]:
			slick = slick or (not extended and direction != -up_direction)
			continue
		if body is PhysicsBody2D and (_is_heavy(body) or _boxes.has(body) or body.is_in_group("loose_plug")):
			_grip = body
			_grip_direction = direction
			_surface_dir = Vector2.ZERO
			if previous != body:
				sound("octo_suction_attach")
				tugged.emit(body)
			break
		if _grip_terrain(body) and (direction != -up_direction or velocity.dot(up_direction) <= 0.0):
			faces[direction] = hit
		# 顶角按下可以沿墙返回，松开方向后维持当前面。仍优先抓实体。
		var descend := y * gravity_sign > 0 and _surface_dir == up_direction and direction.x != 0
		if direction != -up_direction and (_surface_dir == Vector2.ZERO or descend):
			_surface_dir = direction
	if _grip != null or (_surface_dir != Vector2.ZERO and not faces.has(_surface_dir)):
		_contour.reset()
	else:
		_contour.follow(self, body_rect(), faces, Vector2(x, y), _surface_dir, blocked)
		_surface_dir = Vector2.ZERO if _contour.normal == -up_direction else _contour.normal
	last_cling = _surface_dir
	if old_dir != _surface_dir:
		if _surface_dir == Vector2.ZERO or old_dir == Vector2.ZERO:
			_cling_run = 0.0
		else:
			# 转角时轻收身体，不重复播放初次吸附音。
			_squash = Vector2(1.05, 0.95) if _surface_dir == up_direction else Vector2(0.95, 1.05)
		if _surface_dir != Vector2.ZERO and old_dir == Vector2.ZERO:
			sound("octo_suction_attach")
			_aura_pulse = 1.0
			_squash = Vector2(1.1, 0.9) if _surface_dir == up_direction else Vector2(0.9, 1.1)
			foot_clock = 0.16
	if slick and not slip_contact and _surface_dir == Vector2.ZERO and _grip == null:
		sound("octo_slip_mucus")
		slipped.emit()
	slip_contact = slick

var last_cling := Vector2.ZERO

# 机关借用现有反冲时段，匀速送出水平分量。普通虾炮仍按原曲线衰减。
func launch_impulse(direction: Vector2, tiles: float, seconds: float) -> void:
	var dt := get_physics_process_delta_time()
	var dir := direction.normalized()
	_contour.reset()
	_surface_dir = Vector2.ZERO
	last_cling = Vector2.ZERO
	_grip = null
	_release_left = seconds
	_jump_requested = false
	buffer = 0.0
	coyote = 0.0
	_hitstop = 0
	_normal_jump_rising = false
	_shrimp_rising = false
	_air_hang_left = 0.0
	_ground_recoil_y = INF
	_steady_pulse = true
	_pulse_total = maxi(1, roundi(seconds / dt))
	_pulse_left = _pulse_total if dir.x != 0.0 else 0
	_recoil_total_px = dir.x * tiles * tile
	_pulse_vx = _recoil_total_px / (_pulse_total * dt)
	_recoil_protect_dir = -int(signf(dir.x))
	_recoil_protect_left = 0.22
	velocity = Vector2(_pulse_vx, dir.y * _launch_speed(tiles, dt) * tile)
	air_shot_ready = true

func _launch_speed(height: float, dt: float) -> float:
	return _launch_speed_g(height, float(cfg.movement.gravity), dt)

func _launch_speed_g(height: float, g: float, dt: float) -> float:
	var correction := g * dt * 0.5
	return correction + sqrt(2.0 * g * height + correction * correction)

func _recoil_step_vx(total_px: float, step_idx: int, total_steps: int, decay: float, dt: float) -> float:
	if total_steps <= 1 or decay >= 0.995:
		return total_px / (float(maxi(1, total_steps)) * dt)
	var d := clampf(decay, 0.45, 0.995)
	var weight_sum := (1.0 - pow(d, float(total_steps))) / (1.0 - d)
	var weight := pow(d, float(step_idx)) / weight_sum
	return (total_px * weight) / dt

func _puffer_surface_y(water: Area2D, tolerance := PUFFER_LIP_PX) -> float:
	if not inflated or gravity_sign < 0.0:
		return INF
	# 脚点在干湿两帧之间交替。探到脚下的液面只用于找齐平岸沿，不改变浮力和破水时机。
	var pool := water if water != null else _water_at_feet(true)
	if pool == null or absf(global_position.y - _waterline(pool)) > tolerance:
		return INF
	return _waterline(pool)

func _touching_level_bank(aim: Vector2) -> bool:
	# 上一发恰好停在岸角时，只允许朝岸的水平反冲，不刷新池中或向上的空中炮。
	if not inflated or not is_zero_approx(aim.y) or not is_finite(_puffer_surface_y(null)):
		return false
	var edge := global_position.x - signf(aim.x) * (_shape.size.x * 0.5 + PUFFER_LIP_PX)
	var point := Vector2(edge, global_position.y)
	var ray := PhysicsRayQueryParameters2D.create(point + Vector2.UP, point + Vector2.DOWN, collision_mask, [get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.collider is StaticBody2D and hit.collider.has_meta("cell") \
		and absf(hit.position.y - global_position.y) <= PUFFER_LIP_PX and hit.normal.y < -0.99

func _fire(aim: Vector2, wet: bool, dt: float) -> bool:
	var reach := float(cfg.shrimp.reach_tiles)
	var hit := _ray(aim, reach)
	var target: Object = hit.get("collider")
	# 普通滞空只接受一发，先拦下命中、机关、音效和伤害。水中沿用原规则，不补空中炮。
	var traits := _material(hit)
	var hard := target != null and bool(traits[0])
	# 司祭战要求吸墙、吸顶连续回奏。仅允许对吸附软面的无反冲答拍，不刷新次数。
	var reply := shot_clock >= 0.0 and aim == _surface_dir and target != null and not hard
	var bank_kick := target == null and not air_shot_ready and _touching_level_bank(aim)
	if not air_shot_ready and not wet and not bank_kick and not reply:
		return false
	var jelly: Area2D = null
	if is_instance_valid(room_root):
		var jelly_ray_end := _ray_end(aim, reach)
		if target != null:
			jelly_ray_end = (hit.position as Vector2) - aim * 0.01
		if (jelly_ray_end - _center()).dot(aim) > 0.02:
			jelly = JellyFeedback.find_hit(get_world_2d().direct_space_state, _center(), jelly_ray_end)
	var surface := "air"
	if target != null:
		surface = ("hard_" if hard else "soft_") + ("rough" if traits[1] else "smooth")
	var impact: Vector2 = hit.get("position", _center() + aim * tile * 2.5)
	var cue := "shrimp_shoot_water" if wet else "shrimp_shoot_air"
	var trim_db := 0.0 if wet else 3.5
	if target != null:
		cue = "shrimp_shoot_hard" if hard else "shrimp_shoot_soft_muffled"
		trim_db = 1.5 if hard else 1.0
	# 回奏由乐师给出清晰的音头，保留较轻的材质声与原反冲。
	sound(cue, trim_db - (10.0 if shot_clock >= 0.0 else 0.0))
	var muzzle := _center() + aim * tile * 0.5
	_flash(&"claw_flash", muzzle, aim)
	_flash(&"ring_solid" if hard else &"ring_air", impact, aim)
	if target != null:
		FX.play(room_root, &"shrimp_hard_hitstop" if hard else &"shrimp_soft_muffle", impact).modulate.a = 1.0
		ShrimpFX.spawn(room_root, muzzle, impact, aim, ShrimpFX.Mode.HARD if hard else ShrimpFX.Mode.SOFT)
	elif air_shot_ready or bank_kick:
		ShrimpFX.spawn(room_root, muzzle, impact, aim, ShrimpFX.Mode.AIR)
	# 射线仍命中脚下柔肉，只有实际离地且未吸附时才按空气力度反冲。
	var airborne := not is_on_floor() and not wet
	var above_soft: bool = airborne and target != null and not hard and (target is TileMapLayer or target.has_meta("surface")) \
		and _surface_dir == Vector2.ZERO and _grip == null and _contour.normal == Vector2.ZERO \
		and hit.normal == up_direction and (global_position - impact).dot(up_direction) > EPS
	# 先扣次数，再让房间处理破岩和续炮机关。命中硬面、柔肉或脆岩均算一发。
	var air_recoil := target == null and air_shot_ready
	if airborne or air_recoil:
		air_shot_ready = false
	shot_impact.emit(target, impact)
	var shattered := is_instance_valid(target) and bool(target.get_meta("shattered", false))
	var grants_recoil := (hard and not shattered) or air_recoil or above_soft or bank_kick
	observed.emit("shrimp_shot", {"surface":surface, "wet":wet, "recoil":grants_recoil})
	_cooldown = int(cfg.shrimp.cooldown_frames)
	if not grants_recoil:
		if target != null:
			_squash = Vector2(0.90, 1.10) if absf(aim.y) >= absf(aim.x) else Vector2(1.10, 0.90)
			_shake(1.1, 0.05)
		shot_fired.emit(aim, target, false)
		_apply_jelly_shot_feedback(jelly, aim)
		return false
	var distance := float(cfg.shrimp.hard_tiles if hard else cfg.shrimp.air_tiles)
	if inflated:
		distance *= float(cfg.puffer.recoil_scale)
	if wet:
		distance *= float(cfg.water.recoil_scale)
	var recoil := -aim
	_normal_jump_rising = false
	if not is_zero_approx(recoil.y):
		if recoil.y * gravity_sign < 0.0 and not wet and not inflated:
			var g_boost := float(cfg.movement.gravity) * float(cfg.shrimp.get("recoil_gravity_mult", 1.58))
			velocity.y = recoil.y * _launch_speed_g(distance, g_boost, dt) * tile
			_shrimp_rising = true
		else:
			velocity.y = recoil.y * _launch_speed(distance, dt) * tile
			_shrimp_rising = false
	elif not inflated and not wet:
		# 水平虾炮：刹住下坠并给短暂滞空托举窗，打出干脆利落的水平空化横冲（贴地滑出悬崖边缘同样不塌腰）
		velocity.y = minf(velocity.y * gravity_sign * 0.18, 12.0) * gravity_sign
		_air_hang_left = float(cfg.shrimp.get("air_hang_seconds", 0.11))
		_shrimp_rising = false
	_steady_pulse = false
	_pulse_total = maxi(1, int(cfg.shrimp.pulse_frames))
	_pulse_left = _pulse_total
	_recoil_total_px = recoil.x * distance * tile
	_ground_recoil_y = body_rect().end.y if is_on_floor() and is_zero_approx(aim.y) else INF
	_pulse_vx = _recoil_total_px / (float(_pulse_total) * dt)
	_acid_slide_vx = _pulse_vx if inflated and is_zero_approx(aim.y) else 0.0
	if not is_zero_approx(_pulse_vx):
		_recoil_protect_dir = -int(signf(_pulse_vx))
		_recoil_protect_left = 0.16
	var carrying_crate := _grip != null and _hat and _boxes.has(_grip)
	_hitstop = 0 if carrying_crate else (int(cfg.shrimp.hitstop_frames) if hard else int(cfg.shrimp.get("air_hitstop_frames", 2)))
	_aura_pulse = 1.0
	_squash = Vector2(0.72, 1.34) if absf(aim.y) >= absf(aim.x) else Vector2(1.34, 0.72)
	if hard:
		_impact_flash(2, maxi(2, _hitstop))
		_kick_cam(aim, 4.6)
		_shake(2.8, 0.14)
	else:
		_impact_flash(1, 2)
		_kick_cam(aim, 3.0)
		_shake(1.6, 0.09)
	if _grip != null and _hat:
		if _is_heavy(_grip):
			# K17：只接受已获反冲的八向射击。单独长按仍保持重门/栓的碰撞。
			_grip.collision_layer = 0
			_grip.collision_mask = 0
			_grip.hide()
			heavy_released.emit(_grip, recoil)
		elif _boxes.has(_grip):
			_carry_box = _grip as CharacterBody2D
			_box_slides.erase(_carry_box)
	if target != null and _boxes.has(target) and target != _carry_box and not target.get_meta("seated", false):
		_box_slides[target] = aim * float(cfg.shrimp.box_slide_tiles) * tile
	_grip = null
	_surface_dir = Vector2.ZERO
	_release_left = float(cfg.octopus.release_seconds)
	shot_fired.emit(aim, target, true)
	_apply_jelly_shot_feedback(jelly, aim)
	return true

func _apply_jelly_shot_feedback(jelly: Area2D, aim: Vector2) -> void:
	if not is_instance_valid(jelly):
		return
	jelly.set_meta("knock", aim * 18.0)
	jelly.set_meta("zap_left", 0.36)
	JellyFeedback.flash_between(room_root, jelly.global_position, _center())
	JellyFeedback.shock_burst(room_root, jelly.global_position, _center(), false)
	JellyFeedback.attach_body_sparks(self, 0.28)
	if not debug_invincible and _invulnerable <= 0.0:
		_trigger_shock_fx(0.28)
		sound("electric_shock")
		_hurt(1, "electric_jelly_shot", false)

func bounce_from_aero(boost: float) -> void:
	var launch := -float(cfg.movement.jump_speed) * tile * boost
	velocity.y = minf(velocity.y, launch)
	air_shot_ready = true
	_cooldown = 0
	coyote = 0.0
	buffer = 0.0
	_grip = null
	_surface_dir = Vector2.ZERO
	_release_left = maxf(_release_left, float(cfg.octopus.release_seconds))
	_normal_jump_rising = false
	_shrimp_rising = false
	_air_hang_left = 0.0
	_peak_fall_vy = 0.0
	_squash = Vector2(0.78, 1.24)

func _puffer_glide_x(x: int, at_surface: bool, dt: float) -> float:
	# 风和虾炮的当帧输送量在外层结算，超出助跑速度的炮冲余速单独衰减。
	var run_limit := float(cfg.movement.walk_speed) * tile
	var cruise := clampf(velocity.x, -run_limit, run_limit)
	var excess := velocity.x - cruise
	var fall_ratio := clampf(velocity.y * gravity_sign / (float(cfg.puffer.fall_speed) * tile), 0.0, 1.0)
	var drag := lerpf(0.02, 0.29, fall_ratio)
	var speed := PUFFER_STEER_SPEED * tile
	if at_surface or (absf(cruise) > speed and cruise * x >= 0.0):
		# 保留助跑滑翔的原射程；液面干湿交替时不允许靠按键横渡。
		var drift := 0.0 if at_surface else x * 0.5 * tile
		cruise = lerpf(drift, cruise, exp(-drag * dt))
	else:
		# 低速直接响应方向，反按先刹车再折返，松键只收住微调余速。
		var accel := PUFFER_STEER_STOP if x == 0 else PUFFER_STEER_ACCEL
		cruise = move_toward(cruise, x * speed, accel * tile * dt)
	return cruise + excess * exp(-3.4 * dt)

func _floating_on_acid(water: Area2D) -> bool:
	if not inflated or puffer_can_walk or is_on_floor() or gravity_sign < 0.0 or absf(velocity.y) > 0.5 * tile:
		return false
	# 脚点会在干湿两帧间切换。致死酸池自行结算伤害，会从 acid 组移除，按原液体格判断。
	var pool := water if water != null else _water_at_feet(true)
	if pool == null or absf(global_position.y - _waterline(pool)) > PUFFER_LIP_PX:
		return false
	var grid := pool.get_parent()
	return grid.has_method("acid_at") and grid.acid_at(pool.position) and _wind_at_body().is_zero_approx()

func _move_player(x: int, y: int, jump: bool, water: Area2D, dt: float) -> void:
	var wet := water != null
	var before := global_position
	if _acid_slide_vx != 0.0 and (_steady_pulse or not _floating_on_acid(water)):
		_acid_slide_vx = 0.0
	var sliding := _acid_slide_vx != 0.0
	var brake := sliding and _pulse_left == _pulse_total and _acid_slide_vx * velocity.x < 0.0
	var surface_y := _puffer_surface_y(water, PUFFER_BANK_DEPTH) if sliding or _pulse_left > 0 or x != 0 else INF
	var lip_y := INF
	if gravity_sign > 0.0 and (_pulse_left > 0 or sliding) and _surface_dir == Vector2.ZERO:
		if not wet and not inflated:
			lip_y = _ground_recoil_y
		elif inflated and not is_zero_approx(_pulse_vx) and absf(velocity.y) < 2.0 * tile:
			lip_y = surface_y
	if _surface_dir != Vector2.ZERO:
		_transport_vx = 0.0
		var tangent := Vector2(x, 0) if _surface_dir == up_direction else Vector2(0, y)
		if _contour.normal != Vector2.ZERO and (x != 0 or y != 0):
			tangent = _contour.tangent
		# 连续绕角保留步速，只有停步或折返才重新起步。
		if tangent == Vector2.ZERO or tangent == -_cling_tangent:
			_cling_run = 0.0
		_cling_tangent = tangent
		_cling_run += dt
		var stride := smoothstep(0.32, 0.85, _cling_run)
		if tangent != Vector2.ZERO and foot_clock <= 0.0:
			sound("octo_suction_climb")
			foot_clock = lerpf(0.35, 0.25, stride)
		velocity = tangent * float(cfg.octopus.cling_speed) * tile * (1.0 + 0.32 * stride)
		# 沿法线吸紧，避免从可吸墙的探测边缘悬空爬行。
		var pull := _surface_dir * float(cfg.octopus.contact_reach_tiles) * tile
		if not _contour.on_edge or test_move(global_transform, pull):
			move_and_collide(pull)
	else:
		if _contour.normal == -up_direction and _release_left <= 0.0:
			if not is_on_floor():
				velocity.y = 0.0
			if x != 0 or y != 0:
				x = int(_contour.tangent.x)
				facing = x if x != 0 else facing
		var locked_puffer := inflated and not puffer_can_walk and not wet
		var gliding := locked_puffer and not is_on_floor()
		if locked_puffer:
			velocity.x -= _transport_vx
			if gliding:
				velocity.x = _puffer_glide_x(x, is_finite(surface_y), dt)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 100.0 * tile * dt)
		else:
			var speed := float(cfg.movement.walk_speed)
			if wet:
				speed = 0.0 if inflated else float(cfg.water.walk_speed)
			elif inflated:
				speed = float(cfg.puffer.walk_speed)
			velocity.x = x * speed * tile
		_transport_vx = 0.0
		if sliding:
			# 保留起步力度，末三拍起连续减速。反推先用开炮顿帧刹停，连发不叠速。
			if _pulse_left <= 3:
				_acid_slide_vx *= exp(-10.5 * dt)
				if absf(_acid_slide_vx) < 0.25 * tile:
					_acid_slide_vx = 0.0
			_pulse_left = maxi(0, _pulse_left - 1)
			_transport_vx = 0.0 if brake else _acid_slide_vx
			velocity.x = _transport_vx
		elif _pulse_left > 0:
			var step_idx := maxi(0, _pulse_total - _pulse_left)
			var cur_pulse_vx := _pulse_vx if (_steady_pulse or inflated or _carry_box != null) else _recoil_step_vx(_recoil_total_px, step_idx, _pulse_total, float(cfg.shrimp.get("recoil_decay", 0.72)), dt)
			velocity.x += cur_pulse_vx
			_pulse_left -= 1
			# 最后一拍将反冲交给空中惯性，下一拍从当前速度自然衰减。
			if not gliding or _pulse_left > 0:
				_transport_vx = cur_pulse_vx
		# The existing jump curve operates in the direction of gravity. Move in world space afterward.
		var fall_vy := velocity.y * gravity_sign
		if jump and coyote > 0.0 and y > 0 and not inflated and not wet and _try_start_drop_through():
			coyote = 0.0
			buffer = 0.0
			jump = false
			fall_vy = maxf(fall_vy, 2.8 * tile)
		if jump and coyote > 0.0 and not (wet and inflated):
			coyote = 0.0
			buffer = 0.0
			sound("hippo_jump", 1.0)
			fall_vy = -float(cfg.water.jump_speed if wet else cfg.movement.jump_speed) * tile
			_normal_jump_rising = _jump_held_phys and not wet
			_shrimp_rising = false
			_squash = Vector2(0.76, 1.28)
			_spawn_dust(global_position, 4, wet)
		if fall_vy >= 0.0 or wet or inflated:
			_normal_jump_rising = false
			_shrimp_rising = false
		var gravity := float(cfg.movement.gravity)
		var limit := float(cfg.movement.fall_speed)
		var damping := 1.0
		if wet:
			gravity = -float(cfg.water.buoyancy) if inflated else float(cfg.water.gravity)
			limit = float(cfg.water.fall_speed)
			damping = exp(-float(cfg.water.vertical_drag_per_s) * dt)
		elif inflated and fall_vy >= 0.0:
			gravity = float(cfg.puffer.fall_gravity)
			limit = float(cfg.puffer.fall_speed)
		elif not inflated:
			if _air_hang_left > 0.0:
				gravity *= 0.30
			elif _shrimp_rising and fall_vy < 0.0:
				gravity *= float(cfg.shrimp.get("recoil_gravity_mult", 1.58))
				if absf(fall_vy) < 2.2 * tile:
					gravity *= float(cfg.movement.get("apex_hang_mult", 0.82))
			elif fall_vy < 0.0:
				if _normal_jump_rising and not _jump_held_phys and fall_vy < -5.5 * tile:
					gravity *= float(cfg.movement.get("jump_cut_mult", 2.4))
				elif absf(fall_vy) < 2.2 * tile:
					gravity *= float(cfg.movement.get("apex_hang_mult", 0.82))
			elif fall_vy > 0.0:
				gravity *= float(cfg.movement.get("fall_gravity_mult", 1.38))
		velocity.y = minf(limit * tile, (fall_vy + gravity * tile * dt) * damping) * gravity_sign
		# 翻上平台时沿斜向实际行程压脚，只有本帧能碰到地板才施力。
		if _contour.normal == -up_direction and not is_on_floor() and _release_left <= 0.0 and velocity.dot(up_direction) <= 0.0:
			var step := Vector2(velocity.x * dt, gravity_sign * (tile * float(cfg.octopus.contact_reach_tiles) + 2.0))
			var landing := KinematicCollision2D.new()
			if test_move(global_transform, step, landing) and landing.get_normal() == up_direction:
				velocity.y = step.y / dt
		if x != 0 and not inflated and _pulse_left == 0 and is_on_floor() and _carry_box == null:
			_push_box(signf(velocity.x), absf(velocity.x) * dt)
	wind_anchored = false
	var slipping := false
	var wind := Vector2.ZERO
	if not wet and (inflated or (dry_horizontal_wind and _surface_dir == Vector2.ZERO)):
		# 风道可独立调档；恒定竖风时给定终端输送速度，不把风每帧累加到动量。
		wind = _wind_at_body()
		if not inflated:
			wind.y = 0.0
		if inflated and wind != Vector2.ZERO and not in_wind:
			sound("puffer_wind_float")
		if not inflated and _hat and is_on_floor() and not is_zero_approx(wind.x):
			slipping = _floor_is_mucus()
			wind_anchored = not slipping
			if slipping and not _wind_slipping and not slip_contact:
				sound("octo_slip_mucus")
				slipped.emit()
			if wind_anchored and x != 0:
				# 仅减去步行分量，完整保留本帧的虾炮反冲。
				velocity.x -= x * float(cfg.movement.walk_speed) * tile * (1.0 - 0.68)
				if foot_clock <= 0.0:
					sound("octo_suction_climb", -5.0)
					foot_clock = 0.26
		if not wind_anchored:
			_transport_vx += wind.x * tile
			velocity.x += wind.x * tile
		# 膨胀时反冲最多抵消横风，不让反向脉冲跨到风口上游。
		if inflated and velocity.x * wind.x < 0.0:
			_transport_vx -= velocity.x
			velocity.x = 0.0
		if not is_zero_approx(wind.y):
			velocity.y = wind.y * tile
	_wind_slipping = slipping
	in_wind = wind != Vector2.ZERO
	var requested_vx := velocity.x
	var pre_vy := velocity.y
	var was_rising := (velocity.y * gravity_sign) < -2.0 * tile and not inflated and _surface_dir == Vector2.ZERO
	if _carry_box != null:
		_move_with_box(_carry_box)
	else:
		if x != 0 and not inflated and _surface_dir == Vector2.ZERO and _drop_through_left <= 0.0:
			_try_squeeze_nudge(x, requested_vx * dt)
		var previous_snap := floor_snap_length
		if _walking_on_seesaw():
			floor_snap_length = 2.5
		move_and_slide()
		floor_snap_length = previous_snap
		if was_rising and is_on_ceiling():
			if not _try_head_corner_correction(x, pre_vy):
				_normal_jump_rising = false
				_shrimp_rising = false
				velocity.y = maxf(velocity.y * gravity_sign, 0.0) * gravity_sign
				_squash = Vector2(1.22, 0.78)
				_spawn_dust(_center() + up_direction * (_shape.size.y * 0.5), 3, wet)
				sound("hippo_land", 0.65)
		if is_finite(lip_y) and requested_vx * _recoil_total_px > 0.0:
			_cross_level_lip(before.x + requested_vx * dt, requested_vx, dt, lip_y)
		if _grip != null and _grip.is_in_group("loose_plug"):
			var pull_input := Vector2(x, -1 if jump else y)
			var movement := global_position - before
			if pull_input.dot(_grip_direction) < 0.0 and movement.dot(_grip_direction) < 0.0:
				plug_pulled.emit(_grip)
				_grip = null
		elif _grip != null and _boxes.has(_grip) and is_on_floor():
			var box := _grip as CharacterBody2D
			var dx := global_position.x - before.x
			if dx * (before.x - box.global_position.x) > 0.0 and not box.get_meta("seated", false):
				_slide_box(box, dx)
	# 滑动求解若已消掉法向速度，下一拍不能再扣除被墙挡住的输送速度。
	if not is_equal_approx(velocity.x, requested_vx):
		_transport_vx = 0.0
		_acid_slide_vx = 0.0
	if wet and inflated and _float_volume == water:
		var top := _waterline(water)
		if before.y >= top - EPS and global_position.y <= top and velocity.y < 0.0:
			global_position.y = top
			if _float_depth >= 0.45:
				var height := minf(float(cfg.water.surface_height_cap_tiles), _float_depth * float(cfg.water.exit_height_per_depth))
				sound("puffer_water_breach")
				FX.play(room_root, &"water_breach_spray", Vector2(position.x, top))
				velocity.y = -_launch_speed(height, dt) * tile if height > 0.0 else 0.0
			else:
				velocity.y = 0.0
			_float_volume = null
	elif wet and not inflated and velocity.y * gravity_sign < 0.0:
		var top := _waterline(water)
		if before.y >= top - 4.0 and global_position.y <= top + 4.0:
			# 出水跃起只给刚好跃上 1~1.5 格池沿的顺滑推力，绝不超过平地正常跳高度。
			var breach := -float(cfg.movement.jump_speed) * tile * 0.78 * gravity_sign
			velocity.y = minf(velocity.y, breach) if (gravity_sign > 0.0 and velocity.y > breach) else breach
			FX.play(room_root, &"water_breach_spray", Vector2(position.x, top))
			sound("puffer_water_breach", -4.0)
	if is_on_floor():
		air_shot_ready = true

func _cross_level_lip(end_x: float, vx: float, dt: float, lip_y: float) -> void:
	# 跨窄缝时重力可能让脚底擦到同高砖角。只补本帧被挡的水平距离。
	var remaining := Vector2(end_x - global_position.x, 0)
	if remaining.x * signf(vx) <= EPS:
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var wall := hit.get_collider() as StaticBody2D
		if wall == null or not wall.has_meta("cell") or not wall.has_meta("bounds"):
			continue
		var bounds: Rect2 = wall.get_meta("bounds")
		# 贴角时 Godot 也可能连续报告地面法线，直接核对角色前缘和台沿。
		var edge := wall.global_position.x - signf(vx) * bounds.size.x * 0.5
		if absf(global_position.x + signf(vx) * _shape.size.x * 0.5 - edge) > safe_margin * 3:
			continue
		var top := wall.to_global(Vector2(0, -bounds.size.y * 0.5)).y
		var dip := body_rect().end.y - top
		var tolerance := PUFFER_LIP_PX if inflated else safe_margin
		var max_dip := PUFFER_BANK_DEPTH if inflated else 1.0
		if absf(top - lip_y) > safe_margin * 3 or dip < -tolerance or dip > max_dip:
			continue
		var lift := Vector2.UP * maxf(0.0, dip + safe_margin * 2)
		if test_move(global_transform, lift, null, EPS) or test_move(global_transform.translated(lift), remaining, null, EPS):
			return
		global_position += lift + remaining
		velocity = Vector2.DOWN * ((safe_margin * 3 + maxf(0.0, -dip)) / dt)
		move_and_slide()
		velocity.x = vx
		return

# 正常承重时秤梁每拍梁端最多下降约 2.25 px。只在原本踩梁的这一拍贴坡，
# 防止误离地反复卸载力矩。贴坡时 slide 列表可能为空，用脚下射线核实支撑物。
func _walking_on_seesaw() -> bool:
	if not is_on_floor() or inflated or velocity.y < 0.0 or not is_instance_valid(room_root):
		return false
	if not "by_kind" in room_root or not room_root.by_kind.has("Act3Seesaw"):
		return false
	return _ray(Vector2.DOWN, 0.3).get("collider") in room_root.by_kind.Act3Seesaw

func _move_with_box(box: CharacterBody2D) -> void:
	# 把箱子的矩形临时并入玩家碰撞体，每段滑动都由先碰壁的一方限制行程。
	var owner_id := box.shape_find_owner(0)
	var box_transform := box.global_transform * box.shape_owner_get_transform(owner_id)
	shape_owner_set_transform(_carry_shape_owner, global_transform.affine_inverse() * box_transform)
	shape_owner_add_shape(_carry_shape_owner, box.shape_owner_get_shape(owner_id, 0))
	add_collision_exception_with(box)
	var start := global_position
	move_and_slide()
	box.global_position += global_position - start
	shape_owner_clear_shapes(_carry_shape_owner)
	remove_collision_exception_with(box)
	if is_on_wall() or is_on_ceiling():
		_pulse_left = 0
		_carry_box = null
	elif _pulse_left == 0 and (is_on_floor() or velocity.y * gravity_sign >= 0.0):
		_carry_box = null

func _push_box(direction: float, distance: float) -> void:
	if is_zero_approx(direction) or distance <= 0.0:
		return
	var axis := Vector2(direction, 0)
	var hit := _ray(axis, distance / tile)
	# 推箱射线不继承角色的碰撞例外。向内推时只跳过装箱台挡板，箱体照常判碰撞。
	var curb := hit.get("collider") as StaticBody2D
	if curb != null and curb.get_meta("push_through_dir", 0.0) == direction:
		var query := PhysicsRayQueryParameters2D.create(_center(), _ray_end(axis, distance / tile),
			collision_mask, [get_rid(), curb.get_rid()])
		hit = get_world_2d().direct_space_state.intersect_ray(query)
	var box := hit.get("collider") as CharacterBody2D
	if box == null or not _boxes.has(box) or _box_slides.has(box):
		return
	var gap := maxf(0.0, absf(Vector2(hit.position).x - _center().x) - _shape.size.x * 0.5)
	if distance > gap:
		moving_crate = true
		if box.get_meta("seated", false):
			return
		var motion := direction * (distance - gap)
		if _chain_crate(box):
			_push_crate_row(box, motion)
		else:
			_slide_box(box, motion)

func _chain_crate(box: CharacterBody2D) -> bool:
	return box != null and _boxes.has(box) and box != _carry_box and box.visible \
			and box.get_meta("kind", "") == "Crate" and box.get_meta("surface", "") == "hard_rough" \
			and not box.get_meta("seated", false) and not _box_slides.has(box)

# 只传递平推时剩下的位移。最前面的箱子让出多少空间，后面的箱子才能跟进多少。
func _push_crate_row(box: CharacterBody2D, dx: float) -> void:
	var motion := Vector2(dx, 0.0)
	var hit := box.move_and_collide(motion, true, EPS)
	if hit != null and hit.get_normal().x * dx < 0.0:
		var other := hit.get_collider() as CharacterBody2D
		var remaining := hit.get_remainder().x
		if _chain_crate(other) and other.up_direction == box.up_direction \
				and (other.global_position.x - box.global_position.x) * dx > 0.0 \
				and absf(other.global_position.y - box.global_position.y) < tile * 0.5 \
				and absf(remaining) > EPS and remaining * dx > 0.0:
			_push_crate_row(other, remaining)
	box.move_and_collide(motion, false, EPS)

func _slide_box(box: CharacterBody2D, dx: float) -> void:
	if box.get_meta("surface", "hard_rough") == "hard_rough":
		box.move_and_collide(Vector2(dx, 0))
		return
	preload("res://scripts/soft_crate_fx.gd").slide(box, dx, get_rid())

# Only the leading face can crush. A rider with room to move stays on the lift.
func check_moving_crush(bounds: Rect2, motion: Vector2) -> bool:
	if motion.is_zero_approx():
		return false
	var axis := motion.normalized()
	var body := body_rect()
	var closing := bounds.end + motion - body.position
	var reverse := body.end - (bounds.position + motion)
	var overlap := bounds.end.min(body.end) - bounds.position.max(body.position)
	var depth: float
	if absf(axis.y) >= absf(axis.x):
		if overlap.x <= 0.5 or (body.get_center().y - bounds.get_center().y) * axis.y <= 0:
			return false
		depth = closing.y if axis.y > 0 else reverse.y
	else:
		if overlap.y <= 0.5 or (body.get_center().x - bounds.get_center().x) * axis.x <= 0:
			return false
		depth = closing.x if axis.x > 0 else reverse.x
	if depth <= 0.0:
		return false
	var hit := KinematicCollision2D.new()
	if not test_move(global_transform, axis * (depth + safe_margin), hit) or hit.get_normal().dot(axis) > -0.5:
		return false
	_hurt(1, "crush")
	return true

## 骨箱只从左右被推下平台，绝不随玩家的下穿键或向下射击穿过单向平台。
func _keep_box_above_one_way(box: CharacterBody2D, size: Vector2) -> void:
	if box.up_direction != Vector2.UP:
		return
	var world := box.get_world_2d()
	if world == null:
		return
	var query := PhysicsRayQueryParameters2D.create(
		box.global_position, box.global_position + Vector2.DOWN * (size.y * 0.5 + 3.0), 1, [box.get_rid()])
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty() or not (hit.collider is PhysicsBody2D):
		return
	var body := hit.collider as PhysicsBody2D
	if not body.is_in_group("one_way") or float(hit.normal.y) > -0.7:
		return
	var target_y: float = float(hit.position.y) - size.y * 0.5
	if box.position.y > target_y:
		box.position.y = target_y
		_box_fall[box] = 0.0
	if _box_slides.has(box):
		var slide: Vector2 = _box_slides[box]
		if slide.y > 0.0:
			slide.y = 0.0
			_box_slides[box] = slide

func _move_boxes(dt: float) -> void:
	for key in _boxes:
		var box := key as CharacterBody2D
		if not is_instance_valid(box) or box == _carry_box or not box.visible or box.get_meta("seated", false):
			continue
		_keep_box_above_one_way(box, box.get_meta("size"))
		var remaining: Vector2 = _box_slides.get(box, Vector2.ZERO)
		if remaining != Vector2.ZERO:
			var step := remaining.limit_length(float(cfg.shrimp.box_slide_speed) * tile * dt)
			var start := Rect2(box.global_position - Vector2(box.get_meta("size")) * 0.5, box.get_meta("size"))
			var collision := box.move_and_collide(step)
			check_moving_crush(start, step if collision == null or collision.get_collider() == self else collision.get_travel())
			if collision != null or remaining.length() <= step.length() + EPS:
				_box_slides.erase(box)
			else:
				_box_slides[box] = remaining - step
			if not is_zero_approx(remaining.y):
				_box_fall[box] = 0.0
				continue
		var vy := minf(float(cfg.movement.fall_speed) * tile, float(_box_fall[box]) + float(cfg.movement.gravity) * tile * dt)
		# 下落时的碰撞余量须小于角色脚底间隙，否则角色会把落槽箱顶挤低，平走撞上槽沿。
		var fall := -box.up_direction * vy * dt
		var start := Rect2(box.global_position - Vector2(box.get_meta("size")) * 0.5, box.get_meta("size"))
		var floor_hit := box.move_and_collide(fall, false, EPS)
		check_moving_crush(start, fall if floor_hit == null or floor_hit.get_collider() == self else floor_hit.get_travel())
		if floor_hit != null and vy >= 0.0 and box.up_direction == Vector2.UP:
			# 推箱滑过 1 格压板凹槽时自动顺滑对中落坑（类似推箱子/塞尔达手感，避免被 1px 砖角卡住）
			var slot_x := floorf(box.position.x / tile) * tile + tile * 0.5
			if absf(box.position.x - slot_x) <= 4.5 and not box.test_move(Transform2D(0.0, Vector2(slot_x, box.position.y)), Vector2(0.0, 3.0)):
				box.position.x = move_toward(box.position.x, slot_x, 150.0 * dt)
				_box_slides.erase(box)
				# 脱离槽沿后沿用这一帧剩余的重力位移，避免先突降两像素再减速。
				floor_hit = box.move_and_collide(floor_hit.get_remainder(), false, EPS)
		_box_fall[box] = 0.0 if floor_hit != null else vy

func _floor_grippable() -> bool:
	var hit := _ray(-up_direction, float(cfg.octopus.contact_reach_tiles) + 2.0 / tile)
	return is_on_floor() if hit.is_empty() else bool(_material(hit)[1])

func _floor_is_mucus() -> bool:
	# 黏液与釉面同样不允许吸盘咬合，沿用攀墙材质判定。
	return is_on_floor() and not _floor_grippable()

func _wind_at_body() -> Vector2:
	var wind := Vector2.ZERO
	for hit in _areas():
		var area := hit.collider as Area2D
		if area != null and area.is_in_group("wind"):
			var flow: Variant = area.get_meta("wind_velocity", Vector2.ZERO)
			if flow is Vector2:
				wind += flow
	return wind

func _waterline(area: Area2D) -> float:
	return area.global_position.y + float(area.get_meta("surface_y", 0.0))

func _water_at_feet(probe_surface := false) -> Area2D:
	var query := PhysicsPointQueryParameters2D.new()
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	# 先查脚点以保留浅水破面时机；池底落定时脚点可能略低于碰撞体。
	for inset: float in ([-0.5] if probe_surface else [EPS, 2.0]):
		query.position = global_position + up_direction * inset
		for hit in get_world_2d().direct_space_state.intersect_point(query):
			var area := hit.collider as Area2D
			if area != null and area.is_in_group("water") and (probe_surface or global_position.y > _waterline(area) + EPS):
				return area
	return null

# 只计算连续没顶的游戏时间。水池可能拆成多个矩形，脚下水块的顶边未必是真水面。
func _head_in_fresh_water(water: Area2D) -> bool:
	if water == null or water.is_in_group("acid") or water.is_in_group("mirror_water"):
		return false
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position + up_direction * (_shape.size.y - 1.0)
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for hit in get_world_2d().direct_space_state.intersect_point(query):
		var area := hit.collider as Area2D
		if area.is_in_group("water") and not area.is_in_group("acid") and not area.is_in_group("mirror_water") and query.position.y > _waterline(area):
			return true
	return false

func _tick_submersion(water: Area2D, dt: float) -> bool:
	if debug_invincible or not _head_in_fresh_water(water):
		submerged_seconds = 0.0
		return false
	submerged_seconds += dt
	if submerged_seconds + 0.000001 < DROWN_SECONDS:
		return false
	submerged_seconds = 0.0
	_change_health(0, "drowning")
	_die()
	return true

func _track_float(water: Area2D) -> void:
	if not inflated or water == null:
		_float_volume = null
	elif _float_volume != water:
		_float_volume = water
		_float_depth = maxf(0.0, (global_position.y - _waterline(water)) / tile)

func _areas() -> Array[Dictionary]:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _shape
	query.transform = _shape_node.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return get_world_2d().direct_space_state.intersect_shape(query)

func _process_areas() -> bool:
	var contacts := _areas()
	var touching_acid := false
	# 先结算危险，再记录落脚与补给，避免把刺坑的位置写成安全点。
	for hit in contacts:
		var area := hit.collider as Area2D
		if not debug_invincible and area.is_in_group("fatal_crush"):
			_change_health(0, "crush")
			_die()
			return true
		if area.is_in_group("fall_return"):
			_respawn_at(last_safe)
			return true
		if debug_invincible:
			continue
		if area.is_in_group("acid"):
			touching_acid = true
			if not _inside_acid:
				FX.play(room_root, &"acid_splash_bubble", _center())
			_inside_acid = true
			if not inflated:
				_hurt(2, "acid")
				return true
		if area.is_in_group("spike_pit"):
			_spike_hit()
			return true
		if area.is_in_group("spike_side"):
			_spike_hit()
			return true
		if area.is_in_group("electric_jelly") and area.visible:
			if _invulnerable <= 0.0:
				var away := (_center() - area.global_position).normalized()
				if away.length() < 0.1:
					away = Vector2(-facing, -0.5).normalized()
				velocity = away * (tile * 9.5) + Vector2(0.0, -tile * 5.0)
				area.set_meta("zap_left", 0.38)
				JellyFeedback.shock_burst(room_root, area.global_position, _center(), true)
				JellyFeedback.attach_body_sparks(self, 0.38)
				_trigger_shock_fx(0.38)
				sound("electric_shock")
				# 发光电水母无视河豚膨胀减伤，统一扣 1 整心（2 半心）以制约水下河豚。
				_hurt(2, "electric_jelly", false)
			return true
	var altar: Area2D
	_nearby_orange = null
	_nearby_altar = null
	for hit in contacts:
		var area := hit.collider as Area2D
		if area.is_in_group("orange") and area.visible and area.collision_layer != 0:
			_nearby_orange = area
			if area.get_meta("fields", {}).get("song_reward", false):
				try_eat_orange()
		if area.is_in_group("special_orange") and area.visible and area.collision_layer != 0:
			area.collision_layer = 0
			_change_health(health_limit, "special_orange")
			sound("hippo_eat_orange")
			_pose(&"eat_orange", 0.55)
			special_orange_taken.emit(area)
		if area.is_in_group("altar"):
			altar = area
	if _nearby_orange == null:
		_nearby_orange = _closest_nearby_orange()
	_nearby_altar = altar if altar != null else _closest_nearby_altar()
	_inside_altar = altar
	# 复位后是本体。免酸河豚站过的酸池底也不能作为本体的安全点。
	_inside_acid = touching_acid
	return touching_acid

func _record_safe_floor() -> void:
	if is_instance_valid(room_root) and room_root.has_method("outside_gate_travel") and not room_root.outside_gate_travel(body_rect()):
		stable_frames = 0
		return
	if not is_on_floor() or _surface_dir != Vector2.ZERO:
		stable_frames = 0
		return
	# Keep the previous landing while a crate is directly above the player.
	var body := body_rect()
	for box in _boxes:
		if not is_instance_valid(box) or not box.visible or box == _carry_box:
			continue
		var size: Vector2 = box.get_meta("size")
		var bounds := Rect2(box.global_position - size * 0.5, size)
		if bounds.end.x > body.position.x and bounds.position.x < body.end.x and (box.global_position - body.get_center()).dot(box.up_direction) > 0:
			stable_frames = 0
			return
	# Require support at both outer feet plus the center. Movable and brittle
	# geometry never belongs to safe_floor. Hazard overlap is checked first.
	for offset in [-1.0, 0.0, 1.0]:
		var foot := global_position + Vector2.RIGHT * float(offset) * (_shape.size.x * 0.5 - 0.15)
		var query := PhysicsRayQueryParameters2D.create(foot + up_direction * 2, foot - up_direction, collision_mask, [get_rid()])
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		var floor_body := hit.get("collider") as Node
		if floor_body == null or not floor_body.is_in_group("safe_floor"):
			stable_frames = 0
			return
	stable_frames += 1
	if stable_frames >= 4:
		last_safe = global_position

func _spike_hit() -> void:
	var puff := inflated
	if puff and _invulnerable <= 0.0:
		sound("puffer_spike_poke")
	_hurt(1 if puff else 2, "spike")
	if puff:
		_pose(&"spike_poke", 0.16)

func take_urchin_poke(away: Vector2) -> void:
	if debug_invincible or _invulnerable > 0.0:
		return
	velocity = away.normalized() * (tile * 8.0) + Vector2(0.0, -tile * 4.5)
	_hurt(1, "urchin")

func body_rect() -> Rect2:
	return Rect2(_center() - _shape.size * 0.5, _shape.size)

func take_whale_hit() -> void:
	_hurt(2, "head", false)

func _hurt(amount: int, cause: String, return_to_ground: bool = true) -> void:
	if debug_invincible:
		return
	if _invulnerable <= 0.0:
		_impact_flash(3, 7)
		FX.play(room_root, &"hippo_hurt_flash", _center()).modulate.a = 1.0
		_change_health(half_hearts - amount, cause)
		_invulnerable = float(cfg.health.invulnerability_seconds)
		sound("hippo_hurt")
		_pose(&"hurt", 0.18)
		if half_hearts == 0:
			_die()
			return
	if return_to_ground:
		_respawn_at(last_safe)

func _change_health(value: int, cause: String) -> void:
	if debug_invincible and value < half_hearts:
		return
	var before := half_hearts
	_set_health(value)
	var data := {"cause":cause, "before":before, "after":half_hearts, "limit":health_limit}
	if cause in ["head","spike","acid","crush","mirror_axis","drowning"]:
		observed.emit("player_damage", data)
	observed.emit("health_change", data)

func set_health_limit(new_limit: int, refill := false) -> void:
	health_limit = clampi(new_limit, BASE_HEALTH_LIMIT, MAX_HEALTH_LIMIT)
	if refill:
		_change_health(health_limit, "special_orange")
	else:
		_set_health(half_hearts)

func _set_health(value: int) -> void:
	half_hearts = clampi(value, 0, health_limit)
	health_changed.emit(half_hearts)

func _die() -> void:
	if debug_invincible:
		return
	sound("hippo_death")
	if died.has_connections():
		died.emit()
		return
	_reset_objects()
	revive_at(altar_spawn)

func revive_at(feet: Vector2) -> void:
	_change_health(health_limit, "respawn")
	last_safe = feet
	_respawn_at(feet)
	respawned_at_altar.emit()

func reset_room() -> void:
	observed.emit("room_reset", {})
	if not room_reset_requested.has_connections():
		_reset_objects()
	last_safe = room_spawn
	_respawn_at(room_spawn)
	room_reset_requested.emit()

func _reset_objects() -> void:
	_box_slides.clear()
	var mirror := _room_mirror()
	for key in _boxes:
		var box := key as CharacterBody2D
		if is_instance_valid(box):
			box.global_transform = _boxes[box]
			if mirror != null and box.get_meta("kind") == "Crate":
				mirror.reset_crate_side(box)
			_box_fall[box] = 0.0

func _respawn_at(feet: Vector2) -> void:
	submerged_seconds = 0.0
	grip_resume_y = INF
	_contour.reset()
	_clear_shock_fx()
	_clear_input()
	coyote = 0.0
	buffer = 0.0
	stable_frames = 0
	slip_contact = false
	last_cling = Vector2.ZERO
	_grip = null
	_carry_box = null
	_surface_dir = Vector2.ZERO
	_float_volume = null
	_inside_altar = null
	_inside_acid = false
	_nearby_orange = null
	_clear_drop_exceptions()
	_pulse_left = 0
	_pulse_total = 0
	_recoil_total_px = 0.0
	_acid_slide_vx = 0.0
	_transport_vx = 0.0
	_shrimp_rising = false
	_normal_jump_rising = false
	_jump_held_phys = false
	_air_hang_left = 0.0
	_shot_buffer = 0.0
	shot_clock = -1.0
	_buffered_aim = Vector2.ZERO
	_peak_fall_vy = 0.0
	_hitstop = 0
	_cooldown = 0
	_release_left = 0.0
	_hat = false
	velocity = Vector2.ZERO
	air_shot_ready = true
	sync_spawn_gravity(feet)
	_set_size(false)
	global_position = feet
	if has_method("reset_physics_interpolation"):
		call("reset_physics_interpolation")

func _room_mirror() -> Node2D:
	return room_root.brain_mirror if is_instance_valid(room_root) and "brain_mirror" in room_root else null

func sync_spawn_gravity(feet: Vector2) -> void:
	var mirror := _room_mirror()
	if mirror != null:
		mirror.reset_side(feet)
	else:
		set_gravity_sign(1.0)

func sound(id: String, trim_db := 0.0) -> void:
	get_node("/root/AudioManager").effect(id, trim_db, _sound_submerged)

func _flash(anim: StringName, where: Vector2, aim: Vector2) -> void:
	var flash := AnimatedSprite2D.new()
	flash.modulate.a = 1.0
	flash.sprite_frames = CLAW
	flash.scale = Vector2.ONE * (0.72 if anim == &"claw_flash" else 0.62)
	flash.z_index = 8
	room_root.add_child(flash)
	flash.global_position = where
	flash.rotation = aim.angle()
	flash.animation_finished.connect(flash.queue_free)
	flash.play(anim)

func _pose(anim: StringName, duration: float) -> void:
	pose = anim
	pose_time = duration

func _update_visual() -> void:
	if _visual == null:
		return
	var inverted := gravity_sign < 0.0
	var ceiling := _surface_dir == up_direction
	if ceiling and _contour.tangent.x != 0:
		facing = int(_contour.tangent.x)
	_visual.position = up_direction * _shape.size.y if ceiling else Vector2.ZERO
	_visual.scale = Vector2(_squash.x, _squash.y * (-1.0 if ceiling else 1.0))
	if _aura_sprite != null:
		var breath := 0.95 + 0.05 * sin(float(Time.get_ticks_msec()) * 0.004)
		var act_id := 1
		if room_root != null and "settings" in room_root and room_root.settings is Dictionary:
			act_id = int(room_root.settings.get("act", 1))
		var base_col := Color(0.58, 0.84, 0.98, 0.15)
		match act_id:
			2:
				base_col = Color(0.56, 0.90, 0.72, 0.15)
			4:
				base_col = Color(0.95, 0.60, 0.68, 0.15)
			5:
				base_col = Color(0.76, 0.66, 1.0, 0.16)
			6:
				base_col = Color(1.0, 0.86, 0.60, 0.16)
		if inflated:
			base_col = Color(1.0, 0.84, 0.46, 0.20)
		elif _hat:
			base_col = Color(0.84, 0.56, 0.98, 0.19)
		base_col.a = minf(0.42, base_col.a + _aura_pulse * 0.18)
		_aura_sprite.modulate = base_col
		_aura_sprite.position = up_direction * (21.0 if inflated else 11.0)
		var sc := (2.05 if inflated else 1.55) * breath * (1.0 + _aura_pulse * 0.20)
		_aura_sprite.scale = Vector2(sc, sc)
	var sheet := BASE
	var anim: StringName = &"idle"
	var still_frame := -1
	if pose_time > 0 and pose in [&"spike_poke", &"hurt", &"eat_orange"]:
		sheet = PUFFER if pose == &"spike_poke" else BASE
		anim = pose
	elif inflated:
		sheet = PUFFER
		anim = &"inflate" if pose_time > 0 and pose == &"inflate" else &"float_glide"
	elif _hat and not ceiling:
		sheet = OCTO
		if _grip != null or _carry_box != null:
			var held_body: PhysicsBody2D = _grip if _grip != null else _carry_box
			if absf(held_body.global_position.x - global_position.x) > 1.0:
				facing = int(signf(held_body.global_position.x - global_position.x))
			anim = &"pull_box"
		elif _surface_dir != Vector2.ZERO:
			anim = &"wall_cling_climb"
			if not is_zero_approx(_surface_dir.x):
				facing = int(signf(_surface_dir.x))
		else:
			anim = &"hat_pop" if pose_time > 0 and pose == &"hat_pop" else &"hat_idle"
	elif moving_crate:
		anim = &"push"
	elif not ceiling and (not is_on_floor() or (pose_time > 0 and pose == &"landing")):
		anim = &"jump_fall_land"
		still_frame = 3 if is_on_floor() else (0 if velocity.y * gravity_sign < -30 else (2 if velocity.y * gravity_sign > 30 else 1))
	elif absf(velocity.x) > 1:
		anim = &"walk"
	$Visual/Hat.visible = ceiling
	if ceiling:
		$Visual/Hat.position.y = 13.0 if inverted else -13.0
		$Visual/Hat.flip_v = inverted
		$Visual/Hat.play(&"hat_overlay")
	body_sprite.sprite_frames = sheet
	# Anchor the sheet at the feet. The draw offset is reserved for shock jitter.
	var anchor := Vector2(-24, -47) if sheet == PUFFER else Vector2(-16, -31)
	if inverted:
		# flip_v flips the texture within its draw rectangle. Reflect the rectangle about the feet too.
		anchor.y = -anchor.y - (48.0 if sheet == PUFFER else 32.0)
	body_sprite.position = anchor * body_sprite.scale
	body_sprite.flip_v = inverted
	body_sprite.flip_h = facing < 0
	body_sprite.play(anim)
	if still_frame >= 0:
		body_sprite.pause()
		body_sprite.frame = still_frame
	_sync_flash()

func clear_room_contacts() -> void:
	_acid_slide_vx = 0.0
	grip_resume_y = INF
	_contour.reset()
	_clear_shock_fx()
	_grip = null
	_carry_box = null
	_float_volume = null
	_inside_altar = null
	_inside_acid = false
	_nearby_orange = null
	_clear_drop_exceptions()
	_surface_dir = Vector2.ZERO
	last_cling = Vector2.ZERO
	in_wind = false
	wind_anchored = false
	_wind_slipping = false
	slip_contact = false
	stable_frames = 0
	_boxes.clear()
	_box_fall.clear()
	_box_slides.clear()

func bind_crates(crates: Array) -> void:
	for crate in crates:
		_boxes[crate] = crate.global_transform
		_box_fall[crate] = 0.0

func _setup_juice_visuals() -> void:
	if _visual != null:
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		for py in range(24):
			for px in range(24):
				var d := Vector2(px - 11.5, py - 11.5).length() / 11.5
				var raw := pow(clampf(1.0 - d, 0.0, 1.0), 2.8)
				var a := floorf(raw * 5.0) / 5.0
				img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
		_aura_sprite = Sprite2D.new()
		_aura_sprite.name = "HeroGlowAura"
		_aura_sprite.texture = ImageTexture.create_from_image(img)
		_aura_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_aura_sprite.z_index = -1
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_aura_sprite.material = mat
		_visual.add_child(_aura_sprite)
	_aim_reticle = AimReticle.new()
	_aim_reticle.name = "AimReticle"
	_aim_reticle.z_index = 12
	add_child(_aim_reticle)
	var dimg := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	dimg.fill(Color.WHITE)
	_dust_tex = ImageTexture.create_from_image(dimg)

func _physical_arrow_vec() -> Vector2i:
	return Vector2i(
		int(Input.is_physical_key_pressed(KEY_RIGHT)) - int(Input.is_physical_key_pressed(KEY_LEFT)),
		int(Input.is_physical_key_pressed(KEY_DOWN)) - int(Input.is_physical_key_pressed(KEY_UP))
	)

func _read_move_vec() -> Vector2:
	var arrow := _physical_arrow_vec() if twin_stick_arrows else Vector2i.ZERO
	var x := 0
	var y := 0
	if arrow.x != 0:
		# 右手按方向键开炮时，水平移动仅听 WASD，彻底解耦不两头堵。
		x = int(GameKeys.held(KEY_D)) - int(GameKeys.held(KEY_A))
	else:
		x = int(Input.is_action_pressed("wr_right") or (not twin_stick_arrows and Input.is_action_pressed("ui_right"))) - int(Input.is_action_pressed("wr_left") or (not twin_stick_arrows and Input.is_action_pressed("ui_left")))
	if arrow.y != 0:
		y = int(GameKeys.held(KEY_S)) - int(GameKeys.held(KEY_W))
	else:
		y = int(Input.is_action_pressed("wr_down") or (not twin_stick_arrows and Input.is_action_pressed("ui_down"))) - int(Input.is_action_pressed("wr_up") or (not twin_stick_arrows and Input.is_action_pressed("ui_up")))
	return Vector2(x, y)

func _arm_arrow(dir: Vector2i) -> void:
	_arrow_prev = dir
	_arrow_armed = true
	_arrow_chord_timer = 0.045 # 斜向双键宽容窗

func _poll_arrow_fire(dt: float) -> void:
	if not twin_stick_arrows or not shrimp_unlocked:
		_arrow_prev = Vector2i.ZERO
		_arrow_armed = false
		return
	var cur := _physical_arrow_vec()
	if cur == Vector2i.ZERO:
		# 斜向宽容窗内松开单键也算一次短按。
		if _arrow_armed:
			_aim_arrow(_arrow_prev)
		_arrow_prev = Vector2i.ZERO
		_arrow_armed = false
		_arrow_chord_timer = 0.0
		return
	if _rhythm_target() != null:
		if _arrow_prev == Vector2i.ZERO:
			_aim_arrow(cur)
		elif _press_clock >= 0.0 and cur != _arrow_prev:
			_aim_arrow(cur)
		return
	if _arrow_prev == Vector2i.ZERO:
		_arm_arrow(cur)
	elif not _arrow_armed and cur != _arrow_prev and (cur.x != 0 and cur.y != 0):
		# 单键刚按完又迅速补了第二轴，允许切斜向重新触发
		_arrow_armed = true
		_arrow_chord_timer = 0.0
	_arrow_prev = cur
	if not _arrow_armed:
		return
	_arrow_chord_timer = maxf(0.0, _arrow_chord_timer - dt)
	if (cur.x != 0 and cur.y != 0) or _arrow_chord_timer <= 0.0:
		_aim_arrow(cur)

func _update_aim_reticle(x: int, y: int) -> void:
	if _aim_reticle == null:
		return
	_aim_reticle.position = _shape_node.position
	var arrow := _physical_arrow_vec() if twin_stick_arrows else Vector2i.ZERO
	if _aim_lock:
		var v := Vector2(x, y)
		_aim_reticle.dir = v.normalized() if v.length() > 0.1 else Vector2(facing, 0)
		_aim_reticle.alpha = 0.92
		_aim_reticle.reverse_mode = reverse_dash_aim
	elif arrow != Vector2i.ZERO:
		_aim_reticle.dir = Vector2(arrow).normalized()
		_aim_reticle.alpha = 0.85
		_aim_reticle.reverse_mode = false
	elif _aim_indicator_left > 0.0:
		_aim_reticle.dir = _aim_indicator_dir
		_aim_reticle.alpha = clampf(_aim_indicator_left / 0.24, 0.0, 1.0) * 0.85
		_aim_reticle.reverse_mode = reverse_dash_aim
	else:
		_aim_reticle.alpha = 0.0
	_aim_reticle.queue_redraw()

func _shake(strength: float, duration: float) -> void:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("shake_camera"):
			n.shake_camera(strength, duration)
			return
		n = n.get_parent()

func _kick_cam(dir: Vector2, px: float) -> void:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("kick_camera"):
			n.kick_camera(dir, px)
			return
		n = n.get_parent()

func _spawn_dust(world_pos: Vector2, count: int, wet: bool) -> void:
	if room_root == null or _dust_tex == null or not room_root.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.texture = _dust_tex
	p.position = room_root.to_local(world_pos)
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(1, count)
	p.lifetime = 0.26
	p.direction = Vector2(0.0, -1.0)
	p.spread = 78.0
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 42.0
	p.gravity = Vector2(0.0, 120.0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.4
	p.color = Color(0.58, 0.88, 1.0, 0.78) if wet else Color(0.86, 0.88, 0.92, 0.65)
	room_root.add_child(p)
	p.finished.connect(p.queue_free)

func _clear_drop_exceptions() -> void:
	for body in _drop_platforms:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_drop_platforms.clear()
	_drop_through_left = 0.0

func drop_supports() -> Array[PhysicsBody2D]:
	var platforms: Array[PhysicsBody2D] = []
	if not is_on_floor() or _surface_dir != Vector2.ZERO or inflated or _water_at_feet() != null:
		return platforms
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_normal().dot(up_direction) <= 0.7:
			continue
		var body := col.get_collider() as PhysicsBody2D
		# 贴着实墙或刚性台边时不能只忽略一半支撑。
		if body == null or not body.is_in_group("one_way") or not body.get_meta("allow_drop", true):
			return []
		if not platforms.has(body):
			platforms.append(body)
	return platforms

func _try_start_drop_through() -> bool:
	# 抱着骨箱时不下穿，否则箱子会跟着玩家从平台正面垂直穿落。
	if _carry_box != null:
		return false
	var platforms := drop_supports()
	if platforms.is_empty():
		return false
	for body in platforms:
		add_collision_exception_with(body)
		_drop_platforms.append(body)
		if body.has_node("PlatformFX"):
			body.get_node("PlatformFX").dropped()
	_drop_through_left = 0.16
	global_position += -up_direction * 1.5
	if not learned_membrane:
		learned_membrane = true
		membrane_learned.emit()
	return true

func _try_head_corner_correction(x_dir: int, pre_vy: float) -> bool:
	var dirs: Array = [x_dir, -x_dir] if x_dir != 0 else [1, -1]
	for dist in range(1, 6):
		for d in dirs:
			var shift := Vector2(d * dist, 0.0)
			if test_move(global_transform, shift):
				continue
			if not test_move(global_transform.translated(shift), up_direction * 4.0):
				global_position += shift
				velocity.y = pre_vy
				return true
	return false

func _try_squeeze_nudge(x_dir: int, dx: float) -> void:
	if absf(velocity.y) > 16.0 * tile:
		return
	var step := Vector2(clampf(dx, -2.5, 2.5), 0.0)
	if absf(step.x) < 0.25:
		step.x = float(x_dir) * 1.5
	if not test_move(global_transform, step):
		return
	var offsets := [1.0, -1.0, 2.0, -2.0] if is_on_floor() else [-1.0, 1.0, -2.0, 2.0, -3.0, 3.0, -4.0, 4.0, -5.0, 5.0, -6.0, 6.0]
	for off in offsets:
		var v := Vector2(0.0, off)
		if test_move(global_transform, v):
			continue
		var shifted := global_transform.translated(v)
		if test_move(shifted, step):
			continue
		var has_ceil := test_move(shifted.translated(step), up_direction * 5.0)
		var is_tunnel_slot := has_ceil and test_move(shifted.translated(step), -up_direction * 5.0)
		# 仅在水平前方是低顶窄口/1格隧道时才做 3~6px 对齐吸附，绝不在露天空地白送跳高。
		if absf(off) > 2.0:
			if not has_ceil:
				continue
		elif not is_on_floor() and not has_ceil:
			continue
		if absf(velocity.y) > 2.5 * tile and not is_tunnel_slot and not has_ceil:
			continue
		global_position += v
		if is_tunnel_slot or has_ceil:
			velocity.y = clampf(velocity.y, -2.0 * tile, 2.0 * tile)
		return

func _closest_nearby_orange() -> Area2D:
	if room_root == null or not ("by_kind" in room_root):
		return null
	var center := _center()
	var best: Area2D = null
	var best_d := 22.0
	for item in room_root.by_kind.get("Orange", []):
		var area := item as Area2D
		if area != null and area.visible and area.collision_layer != 0:
			var d := area.global_position.distance_to(center)
			if d <= best_d:
				best_d = d
				best = area
	return best

func nearby_orange() -> Area2D:
	return _nearby_orange if is_instance_valid(_nearby_orange) and _nearby_orange.visible else null

func try_eat_orange() -> bool:
	var target := nearby_orange()
	if target == null:
		return false
	target.hide()
	target.collision_layer = 0
	if half_hearts < health_limit:
		_change_health(half_hearts + 1, "orange")
	else:
		observed.emit("orange_eaten_full", {})
	sound("hippo_eat_orange")
	_pose(&"eat_orange", 0.55)
	orange_taken.emit(target)
	_nearby_orange = null
	return true

func _closest_nearby_altar() -> Area2D:
	if room_root == null or not ("by_kind" in room_root):
		return null
	var center := _center()
	var best: Area2D = null
	var best_d := 24.0
	for item in room_root.by_kind.get("Altar", []):
		var area := item as Area2D
		if area != null and area.visible:
			var d := area.global_position.distance_to(center)
			if d <= best_d:
				best_d = d
				best = area
	return best

func nearby_altar() -> Area2D:
	return _nearby_altar if is_instance_valid(_nearby_altar) and _nearby_altar.visible else null

func try_interact_altar() -> bool:
	var altar := nearby_altar()
	if altar == null:
		return false
	var marker := altar.get_node_or_null("Spawn") as Marker2D
	altar_spawn = marker.global_position if marker != null else last_safe
	_change_health(health_limit, "altar")
	altar_touched.emit(altar)
	return true

# 提示和按键共享目标。距离近似时优先拨杆，避免翻面顺带吃果或覆盖祭坛。
func interaction_target() -> Node2D:
	var target: Node2D = nearby_altar()
	var center := _center()
	var best := center.distance_to(target.global_position) if target != null else INF
	var orange := nearby_orange()
	if orange != null and center.distance_to(orange.global_position) < best:
		target = orange
		best = center.distance_to(orange.global_position)
	if room_root != null and "by_kind" in room_root:
		for lever in room_root.by_kind.get("ToggleSwitch", []):
			if not lever.has_method("can_interact") or not lever.can_interact(self):
				continue
			var distance := center.distance_to(lever.global_position) - 4.0
			if distance < best:
				best = distance
				target = lever
	return target

func _poll_interaction() -> void:
	var down := GameKeys.held(KEY_E)
	var pressed := down and not _e_was_down
	_e_was_down = down
	if not pressed:
		return
	var target := interaction_target()
	if target == null:
		return
	if target == nearby_altar():
		try_interact_altar()
	elif target == nearby_orange():
		try_eat_orange()
	else:
		target.interact_now(self)
