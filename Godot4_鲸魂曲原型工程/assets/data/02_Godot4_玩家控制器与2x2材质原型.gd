extends CharacterBody2D
## 《鲸魂曲》Godot 4 样房控制器。原点为脚底中点，1 格 = JSON.tile_px；场景节点保持 scale=(1,1)。
## 同目录放 physics_calibrated.json，项目设为 JSON.simulation_hz（默认 60 Hz）。
## 单房 Node2D 下放 Player；角色大小由脚本管理。可放 Node2D 子节点 Visual 替换调试图。
## 地面/墙/天花：StaticBody2D，metadata 的 String 键 surface 取下列四个值之一。
## 安全地面另加 safe_floor 组。不同材质拆 Body。所有物理层须包含在 Player.collision_mask 内。
## 骨箱：无移动脚本的 CharacterBody2D，组 bone_box；重门/栓：StaticBody2D，组 heavy_hatch / heavy_plug。
## 上述物件碰撞体均须为实体；箱/重门默认硬糙。玩家和箱应相互碰撞。
## 清水：Area2D 组 water，轴对齐 RectangleShape2D；设置 surface_y 元数据为相对 Area 原点的水面像素 y。
## 风道：Area2D 组 wind，metadata wind_velocity 为 Vector2（格/秒），仅推河豚。
## 其余 Area2D 组：acid、spike_pit、spike_side、fall_return、altar、orange、fatal_crush。
## 祭坛可加 Marker2D 子节点 Spawn 指明安全脚底（无标记时记录当前安全点）。入区激活一次。
## R 返回本房入口，保留生命、已打开重门/重栓与能力。临时机关可接 room_reset_requested。
## 只检索 room_root 下的箱/机关；留空时使用父节点。换房时场景管理器负责跨房持久化。

signal health_changed(half_hearts: int)
signal room_reset_requested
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
const FULL_HEALTH := 6
const EPS := 0.001

@export var room_root: Node2D
@export var shrimp_unlocked := true
@export var puffer_unlocked := true
@export var octopus_unlocked := true

var cfg: Dictionary
var tile: float
var half_hearts := FULL_HEALTH
var inflated := false
var air_shot_ready := true
var last_safe: Vector2
var altar_spawn: Vector2
var room_spawn: Vector2

var _shape: RectangleShape2D
var _shape_node: CollisionShape2D
var _visual: Node2D
var _base_visual_scale := Vector2.ONE
var _base_visual_rotation := 0.0
var _surface_dir := Vector2.ZERO
var _grip: PhysicsBody2D
var _boxes: Dictionary = {} # CharacterBody2D -> 起始 Transform2D
var _box_slides: Dictionary = {} # CharacterBody2D -> 剩余位移（像素）
var _box_fall: Dictionary = {} # CharacterBody2D -> 下落速度（像素/秒）
var _carry_box: CharacterBody2D
var _pulse_vx := 0.0
var _pulse_left := 0
var _cooldown := 0
var _hitstop := 0
var _release_left := 0.0
var _invulnerable := 0.0
var _float_depth := 0.0
var _float_volume: Area2D
var _inside_altar: Area2D
var _jump_requested := false
var _toggle_requested := false
var _reset_requested := false
var _shot_aim := Vector2.ZERO
var _hat := false
var _ready_ok := false

func _ready() -> void:
	var source := get_script() as Script
	var path := source.resource_path.get_base_dir().path_join("physics_calibrated.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("缺少或无法解析标定参数：" + path)
		set_physics_process(false)
		return
	cfg = parsed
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
	_visual = get_node_or_null("Visual") as Node2D
	if _visual != null:
		_base_visual_scale = _visual.scale
		_base_visual_rotation = _visual.rotation
	_set_size(false)
	# 矩形保留微小求解间隙，使本体可通过整 1 格白盒通道。
	safe_margin = tile * 0.001
	floor_snap_length = 0.0
	room_spawn = global_position
	last_safe = room_spawn
	altar_spawn = room_spawn
	if room_root != null:
		for candidate in get_tree().get_nodes_in_group("bone_box"):
			if candidate is CharacterBody2D and room_root.is_ancestor_of(candidate):
				_boxes[candidate] = candidate.global_transform
				_box_fall[candidate] = 0.0
	_ready_ok = true
	health_changed.emit(half_hearts)

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_ok:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var delta_mouse := get_global_mouse_position() - _center()
		if not delta_mouse.is_zero_approx():
			_shot_aim = Vector2.RIGHT.rotated(roundf(delta_mouse.angle() / (PI / 4.0)) * PI / 4.0).snapped(Vector2.ONE * 0.000001).normalized()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: _jump_requested = true
			KEY_E: _toggle_requested = true
			KEY_R: _reset_requested = true

func _physics_process(dt: float) -> void:
	if _reset_requested:
		reset_room()
		return
	if _hitstop > 0:
		_hitstop -= 1
		return
	_cooldown = maxi(0, _cooldown - 1)
	_release_left = maxf(0.0, _release_left - dt)
	_invulnerable = maxf(0.0, _invulnerable - dt)
	if _toggle_requested and puffer_unlocked:
		_try_toggle()
	var x := int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	var y := int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	_hat = octopus_unlocked and not inflated and Input.is_physical_key_pressed(KEY_SHIFT)
	var water := _water_at_feet()
	_track_float(water)
	_update_grip()
	var fired := false
	if _shot_aim != Vector2.ZERO and shrimp_unlocked and _cooldown == 0:
		fired = _fire(_shot_aim, water != null, dt)
	var jump := _jump_requested and not fired
	_clear_input()
	_update_visual()
	if _hitstop > 0:
		_hitstop -= 1 # 开火这帧算第一帧顿帧。
		return
	_move_player(x, y, jump, water, dt)
	_move_boxes(dt)
	if not _process_areas():
		_record_safe_floor()
	_update_visual()

func _clear_input() -> void:
	_reset_requested = false
	_jump_requested = false
	_toggle_requested = false
	_shot_aim = Vector2.ZERO

func _center() -> Vector2:
	return _shape_node.global_position

func _size_tiles() -> float:
	return float(cfg.puffer.size_tiles if inflated else cfg.movement.size_tiles)

func _set_size(puff: bool) -> void:
	inflated = puff
	var side := _size_tiles() * tile
	_shape.size = Vector2.ONE * (side - 0.004 * tile)
	_shape_node.position = Vector2.UP * (side * 0.5)
	_update_visual()

func _try_toggle() -> void:
	if inflated:
		_set_size(false)
		_float_volume = null
		return
	var side := float(cfg.puffer.size_tiles) * tile
	var test := RectangleShape2D.new()
	test.size = Vector2.ONE * (side - 0.004 * tile)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = test
	query.transform = Transform2D(0, global_position + Vector2.UP * side * 0.5)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		_set_size(true)
		_grip = null
		_surface_dir = Vector2.ZERO
		_carry_box = null

func _ray(direction: Vector2, extra_tiles: float) -> Dictionary:
	# 射程从矩形侧边/角的交点起算；射线从中心出发，避免贴面时穿透墙体。
	var radius := _size_tiles() * tile * 0.5 / maxf(absf(direction.x), absf(direction.y))
	var end := _center() + direction * (radius + extra_tiles * tile)
	var query := PhysicsRayQueryParameters2D.create(_center(), end, collision_mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query)

func _surface(body: Object) -> Array:
	var default_id := "soft_smooth"
	if body is PhysicsBody2D and (body.is_in_group("bone_box") or _is_heavy(body)):
		default_id = "hard_rough"
	return SURFACES.get(str(body.get_meta("surface", default_id)), SURFACES["soft_smooth"])

func _is_heavy(body: PhysicsBody2D) -> bool:
	return body.is_in_group("heavy_hatch") or body.is_in_group("heavy_plug")

func _update_grip() -> void:
	var previous := _grip
	_grip = null
	_surface_dir = Vector2.ZERO
	if not _hat:
		_carry_box = null
		return
	if _release_left > 0.0:
		return
	# 只检查四个贴身方向的首个实体，优先吸物，地板仅可抓脚下重物。
	for direction in GRIP_DIRECTIONS:
		var hit := _ray(direction, float(cfg.octopus.contact_reach_tiles))
		var body := hit.get("collider") as PhysicsBody2D
		if body == null or not _surface(body)[1]:
			continue
		if _is_heavy(body) or _boxes.has(body):
			_grip = body
			_surface_dir = Vector2.ZERO
			if previous != body and _is_heavy(body):
				tugged.emit(body)
			return
		if direction != Vector2.DOWN and _surface_dir == Vector2.ZERO:
			_surface_dir = direction

func _launch_speed(height: float, dt: float) -> float:
	var g := float(cfg.movement.gravity)
	var correction := g * dt * 0.5
	return correction + sqrt(2.0 * g * height + correction * correction)

func _fire(aim: Vector2, wet: bool, dt: float) -> bool:
	var hit := _ray(aim, float(cfg.shrimp.reach_tiles))
	var target: Object = hit.get("collider")
	var hard := target != null and bool(_surface(target)[0])
	_cooldown = int(cfg.shrimp.cooldown_frames)
	if (target != null and not hard) or (target == null and not air_shot_ready):
		shot_fired.emit(aim, target, false)
		return false
	if not hard:
		air_shot_ready = false
	var distance := float(cfg.shrimp.hard_tiles if hard else cfg.shrimp.air_tiles)
	if inflated:
		distance *= float(cfg.puffer.recoil_scale)
	if wet:
		distance *= float(cfg.water.recoil_scale)
	var recoil := -aim
	if not is_zero_approx(recoil.y):
		velocity.y = recoil.y * _launch_speed(distance, dt) * tile
	_pulse_left = int(cfg.shrimp.pulse_frames)
	_pulse_vx = recoil.x * distance * tile / (_pulse_left * dt)
	_hitstop = int(cfg.shrimp.hitstop_frames) if hard else 0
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
	if target != null and _boxes.has(target) and target != _carry_box:
		_box_slides[target] = aim * float(cfg.shrimp.box_slide_tiles) * tile
	_grip = null
	_surface_dir = Vector2.ZERO
	_release_left = float(cfg.octopus.release_seconds)
	shot_fired.emit(aim, target, true)
	return true

func _move_player(x: int, y: int, jump: bool, water: Area2D, dt: float) -> void:
	var wet := water != null
	var before := global_position
	if _surface_dir != Vector2.ZERO:
		var tangent := Vector2(x, 0) if _surface_dir == Vector2.UP else Vector2(0, y)
		velocity = tangent * float(cfg.octopus.cling_speed) * tile
		# 沿法线吸紧，避免从可吸墙的探测边缘悬空爬行。
		move_and_collide(_surface_dir * float(cfg.octopus.contact_reach_tiles) * tile)
	else:
		var speed := float(cfg.movement.walk_speed)
		if wet:
			speed = 0.0 if inflated else float(cfg.water.walk_speed)
		elif inflated:
			speed = float(cfg.puffer.walk_speed)
		velocity.x = x * speed * tile
		if _pulse_left > 0:
			velocity.x += _pulse_vx
			_pulse_left -= 1
		if jump and is_on_floor() and velocity.y >= 0.0 and not (wet and inflated):
			velocity.y = -float(cfg.water.jump_speed if wet else cfg.movement.jump_speed) * tile
		var gravity := float(cfg.movement.gravity)
		var limit := float(cfg.movement.fall_speed)
		var damping := 1.0
		if wet:
			gravity = -float(cfg.water.buoyancy) if inflated else float(cfg.water.gravity)
			limit = float(cfg.water.fall_speed)
			damping = exp(-float(cfg.water.vertical_drag_per_s) * dt)
		elif inflated and velocity.y >= 0.0:
			gravity = float(cfg.puffer.fall_gravity)
			limit = float(cfg.puffer.fall_speed)
		velocity.y = minf(limit * tile, (velocity.y + gravity * tile * dt) * damping)
		if x != 0 and not inflated and _pulse_left == 0 and is_on_floor() and _carry_box == null:
			_push_box(signf(velocity.x), absf(velocity.x) * dt)
	if inflated and not wet:
		# 风道可独立调档；恒定竖风时给定终端输送速度，不把风每帧累加到动量。
		var wind := _wind_at_body()
		velocity.x += wind.x * tile
		if not is_zero_approx(wind.y):
			velocity.y = wind.y * tile
	var carried := _carry_box
	if carried != null:
		add_collision_exception_with(carried)
		carried.add_collision_exception_with(self)
		# 并行身体共享同一段可走距离，先用箱形扫过前方，防止箱被带穿墙。
		var box_hit := KinematicCollision2D.new()
		if carried.test_move(carried.global_transform, velocity * dt, box_hit):
			var normal := box_hit.get_normal()
			if velocity.dot(normal) < 0.0:
				var planned := velocity * dt
				var allowed := box_hit.get_travel() + (planned - box_hit.get_travel()).slide(normal)
				velocity = allowed / dt
	move_and_slide()
	if carried != null:
		var blocked := carried.move_and_collide(global_position - before)
		carried.remove_collision_exception_with(self)
		remove_collision_exception_with(carried)
		if blocked != null or (_pulse_left == 0 and (is_on_floor() or velocity.y >= 0.0)):
			_carry_box = null
	elif _grip != null and _boxes.has(_grip) and is_on_floor():
		var box := _grip as CharacterBody2D
		var dx := global_position.x - before.x
		if dx * (before.x - box.global_position.x) > 0.0:
			box.move_and_collide(Vector2(dx, 0))
	if wet and inflated and _float_volume == water:
		var top := _waterline(water)
		if before.y >= top - EPS and global_position.y <= top and velocity.y < 0.0:
			var height := minf(float(cfg.water.surface_height_cap_tiles), _float_depth * float(cfg.water.exit_height_per_depth))
			global_position.y = top
			velocity.y = -_launch_speed(height, dt) * tile if height > 0.0 else 0.0
			_float_volume = null
	if is_on_floor():
		air_shot_ready = true

func _push_box(direction: float, distance: float) -> void:
	if is_zero_approx(direction) or distance <= 0.0:
		return
	var hit := _ray(Vector2(direction, 0), distance / tile)
	var box := hit.get("collider") as CharacterBody2D
	if box == null or not _boxes.has(box) or _box_slides.has(box):
		return
	var gap := maxf(0.0, absf(Vector2(hit.position).x - _center().x) - _shape.size.x * 0.5)
	if distance > gap:
		box.move_and_collide(Vector2(direction * (distance - gap), 0))

func _move_boxes(dt: float) -> void:
	for key in _boxes:
		var box := key as CharacterBody2D
		if not is_instance_valid(box) or box == _carry_box:
			continue
		var remaining: Vector2 = _box_slides.get(box, Vector2.ZERO)
		if remaining != Vector2.ZERO:
			var step := remaining.limit_length(float(cfg.shrimp.box_slide_speed) * tile * dt)
			var collision := box.move_and_collide(step)
			if collision != null or remaining.length() <= step.length() + EPS:
				_box_slides.erase(box)
			else:
				_box_slides[box] = remaining - step
			if not is_zero_approx(remaining.y):
				_box_fall[box] = 0.0
				continue
		var vy := minf(float(cfg.movement.fall_speed) * tile, float(_box_fall[box]) + float(cfg.movement.gravity) * tile * dt)
		var floor_hit := box.move_and_collide(Vector2.DOWN * vy * dt)
		_box_fall[box] = 0.0 if floor_hit != null else vy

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

func _water_at_feet() -> Area2D:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position + Vector2.UP * EPS
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for hit in get_world_2d().direct_space_state.intersect_point(query):
		var area := hit.collider as Area2D
		if area != null and area.is_in_group("water") and global_position.y > _waterline(area) + EPS:
			return area
	return null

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
		if area.is_in_group("fatal_crush"):
			_die()
			return true
		if area.is_in_group("fall_return"):
			_respawn_at(last_safe)
			return true
		if area.is_in_group("acid"):
			touching_acid = true
			if not inflated:
				_hurt(2, true, 0.0)
				return true
		if area.is_in_group("spike_pit"):
			_hurt(1 if inflated else 2, true, 0.0)
			return true
		if area.is_in_group("spike_side"):
			_hurt(1 if inflated else 2, false, signf(_center().x - area.global_position.x))
			return true
	var altar: Area2D
	for hit in contacts:
		var area := hit.collider as Area2D
		if area.is_in_group("orange") and area.visible:
			area.hide()
			area.collision_layer = 0
			_set_health(half_hearts + 2)
		if area.is_in_group("altar"):
			altar = area
			if altar != _inside_altar:
				var marker := altar.get_node_or_null("Spawn") as Marker2D
				altar_spawn = marker.global_position if marker != null else last_safe
				_set_health(FULL_HEALTH)
	_inside_altar = altar
	# 复位后是本体。免酸河豚站过的酸池底也不能作为本体的安全点。
	return touching_acid

func _record_safe_floor() -> void:
	if not is_on_floor():
		return
	var hit := _ray(Vector2.DOWN, 0.025)
	var floor_body := hit.get("collider") as PhysicsBody2D
	if floor_body != null and floor_body.is_in_group("safe_floor"):
		last_safe = global_position

func _hurt(amount: int, return_to_safe: bool, away: float) -> void:
	if _invulnerable <= 0.0:
		_set_health(half_hearts - amount)
		_invulnerable = float(cfg.health.invulnerability_seconds)
		if half_hearts == 0:
			_die()
			return
		if not return_to_safe:
			var direction := away if away != 0.0 else -1.0
			velocity.y = -0.35 * float(cfg.movement.jump_speed) * tile
			_pulse_left = int(cfg.shrimp.pulse_frames)
			_pulse_vx = direction * float(cfg.movement.walk_speed) * tile
	if return_to_safe:
		_respawn_at(last_safe)

func _set_health(value: int) -> void:
	half_hearts = clampi(value, 0, FULL_HEALTH)
	health_changed.emit(half_hearts)

func _die() -> void:
	_reset_objects()
	_set_health(FULL_HEALTH)
	last_safe = altar_spawn
	_respawn_at(altar_spawn)

func reset_room() -> void:
	_reset_objects()
	last_safe = room_spawn
	_respawn_at(room_spawn)

func _reset_objects() -> void:
	_box_slides.clear()
	for key in _boxes:
		var box := key as CharacterBody2D
		if is_instance_valid(box):
			box.global_transform = _boxes[box]
			_box_fall[box] = 0.0
	room_reset_requested.emit()

func _respawn_at(feet: Vector2) -> void:
	_clear_input()
	_grip = null
	_carry_box = null
	_surface_dir = Vector2.ZERO
	_float_volume = null
	_inside_altar = null
	_pulse_left = 0
	_hitstop = 0
	_cooldown = 0
	_release_left = 0.0
	_hat = false
	velocity = Vector2.ZERO
	air_shot_ready = true
	_set_size(false)
	global_position = feet
	if has_method("reset_physics_interpolation"):
		call("reset_physics_interpolation")

func _update_visual() -> void:
	if _visual != null:
		_visual.position = _shape_node.position
		_visual.rotation = _base_visual_rotation + (PI if _surface_dir == Vector2.UP else 0.0)
		_visual.scale = _base_visual_scale * _size_tiles()
	queue_redraw()

func _draw() -> void:
	if not _ready_ok or _visual != null:
		return
	var side := tile * _size_tiles()
	draw_set_transform(Vector2.UP * side * 0.5, PI if _surface_dir == Vector2.UP else 0.0, Vector2.ONE)
	draw_rect(Rect2(Vector2.ONE * -side * 0.5, Vector2.ONE * side), Color("#78c8ff"))
	draw_rect(Rect2(-side * 0.45, side * 0.14, side * 0.9, side * 0.15), Color("#e84e57"))
	draw_circle(Vector2(side * 0.23, -side * 0.16), side * 0.07, Color("#18324d"))
	if _hat:
		draw_circle(Vector2(0, -side * 0.5), side * 0.24, Color("#d09be0"))
