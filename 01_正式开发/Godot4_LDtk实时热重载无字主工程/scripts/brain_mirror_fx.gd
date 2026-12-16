extends Node2D
## Room-local gravity, paired bridge bodies and pixel overlay for the whale brain.

signal mirror_flipped

const WorldlineEcho := preload("res://scripts/worldline_echo_fx.gd")
const Format := preload("res://scripts/world_room_format.gd")
const Grid := preload("res://scripts/room_grid.gd")
const LeverFX := preload("res://scripts/lever_fx.gd")
const CRATE_ONLY_LAYER := 1 << 6 # Outside the player mask; boxes still rest on either face.
const OVERLAP_MARGIN := 0.25
const SURFACE := preload("res://scripts/act5_mirror_surface.gdshader")
const AXIS_COLOR := Color("#ed566a")
const SHADE_COLOR := Color("#2c3048")
const SHADE_ALPHA := 0.17
const SOLID_KINDS := ["Gate", "KeyDoor", "ToggleBlock", "ShyGate", "HeavyAnchor", "LoosePlug", "AcidRaft", "Act2Platform", "Act2PhaseBlock"]
const PICKUP_OR_HAZARD_KINDS := ["Orange", "SpecialOrange", "ElectricJelly", "RollingUrchin", "AeroBubble"]
const INVERTED_PROP_KINDS := ["Altar", "Orange", "SpecialOrange", "Plate", "PurpleCandle", "ToggleSwitch", "KeyChest", "Spirit"]

class FlipLever extends LeverFX.Lever:
	var mirror: Node2D
	static var _stamps: Array[ImageTexture] = []

	func is_inverted() -> bool:
		return mirror != null and global_position.y > mirror.axis_y

	func can_interact(hero: Node2D) -> bool:
		if not is_instance_valid(mirror) or not super.can_interact(hero) or not hero.is_on_floor():
			return false
		return (hero.gravity_sign < 0.0) == is_inverted()

	func interact_now(hero: Node2D) -> bool:
		return can_interact(hero) and mirror.flip()

	func _sync_light() -> void:
		if _light != null:
			_light.color = Color("#ff7589") if phase == 0 else Color("#b595ff")
			_light.energy = 0.28 + _pulse * 0.30 + (0.16 if _in_range else 0.0)

	static func stamp(phase_index: int) -> ImageTexture:
		if _stamps.is_empty():
			for p in range(2):
				var grip := Color("#ff7589") if p == 0 else Color("#b595ff")
				var image := LeverFX.Lever._make_texture(p, grip).get_image()
				for x in range(4, 12):
					image.set_pixel(x, 13, Color("#ed566a"))
				_stamps.append(ImageTexture.create_from_image(image))
		return _stamps[phase_index]

	func _draw() -> void:
		var inv := is_inverted()
		if inv:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, -1.0))
		draw_texture_rect(stamp(phase), Rect2(-8, -8, 16, 16), false)
		if inv:
			draw_set_transform(Vector2.ZERO)
		_draw_interaction_hint(inv)

class BridgePair:
	var upper: StaticBody2D
	var lower: StaticBody2D
	var origin: Vector2
	var initial_side := -1.0
	var travel: Vector2
	var speed: float
	var distance := 0.0
	var size: Vector2

	func body(sign_y: float) -> StaticBody2D:
		return upper if sign_y > 0.0 else lower

	func face(sign_y: float) -> Vector2:
		return body(sign_y).position - Vector2(0.0, sign_y * size.y * 0.5)

var axis_y: float
var room: Node2D
var player: CharacterBody2D
var bridges: Array[BridgePair] = []
var levers: Array[FlipLever] = []
var shade_side := 1.0
var initial_player_side := 1.0
var _flip_frame := -1
var _blocked_flash := 0.0
var _surface: ShaderMaterial
var _elapsed := 0.0
var _wave := Vector2(0.0, 2.0)

static func enabled(settings: Dictionary, switches: Array) -> bool:
	return int(settings.get("mirror_y", -1)) >= 0 and (settings.get("brain_mirror", false)
		or switches.any(func(sw): return sw is FlipLever))

func setup(owner_room: Node2D, hero: CharacterBody2D) -> void:
	room = owner_room
	player = hero
	axis_y = room.mirror_y_px()
	z_index = 110
	var material_unlit := CanvasItemMaterial.new()
	material_unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = material_unlit
	for node in room.by_kind.get("ToggleSwitch", []):
		if node is FlipLever:
			node.mirror = self
			node.queue_redraw()
			levers.append(node)
	for prop in room.by_kind.get("DecorProp", []):
		if prop is WorldlineEcho:
			mirror_flipped.connect(prop.on_flip)
			player.shot_impact.connect(prop.on_shot.bind(player))
	for bridge in room.by_kind.get("MirrorBridge", []):
		var pair := BridgePair.new()
		pair.upper = bridge
		pair.origin = bridge.position
		pair.initial_side = side_at(pair.origin.y)
		pair.size = bridge.get_meta("size")
		var fields := Format.MIRROR_BRIDGE_MOVEMENT.merged(bridge.get_meta("fields"), true)
		pair.travel = Vector2(fields.move_dx, fields.move_dy)
		pair.speed = float(fields.move_speed)
		pair.lower = StaticBody2D.new()
		pair.lower.name = "InvertedFace"
		Grid.collision(pair.lower, pair.size, Vector2.ZERO, true)
		pair.lower.get_child(0).rotation = PI
		pair.lower.collision_layer = CRATE_ONLY_LAYER
		pair.lower.collision_mask = 0
		add_child(pair.lower)
		pair.upper.position = upper_center(pair.origin)
		pair.lower.position = reflect(pair.upper.position)
		bridges.append(pair)
	for box in room.by_kind.get("Crate", []):
		set_crate_side(box, side_at(box.position.y))
	_align_and_invert_lower_props()
	# Transport riders before their own movement and floor checks.
	process_physics_priority = -1
	if int(room.settings.act) == 5:
		# 地形蒙版在房间构建末尾生成。与砖墙共享，脆岩破碎时同步更新。
		_mount_surface.call_deferred()

func _mount_surface() -> void:
	if not is_inside_tree() or not is_instance_valid(room.grid):
		return
	var terrain: Node2D = room.grid.terrain
	if not terrain.material is ShaderMaterial or axis_y <= 0.0:
		return
	var cells: Texture2D = terrain.material.get_shader_parameter("terrain_cells")
	if cells == null:
		return
	var width: float = room.level.pxWid
	var copy := BackBufferCopy.new()
	# 与清水共屏时须重新采样当前画面，局部复制在兼容渲染器下会读到旧帧。
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.z_index = -2
	add_child(copy)
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	_surface.set_shader_parameter("terrain_cells", cells)
	_surface.set_shader_parameter("axis_in_grid", Vector2(0, axis_y) - terrain.position)
	var band := ColorRect.new()
	band.name = "MirrorSurface"
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = Vector2(0, axis_y - 8)
	band.size = Vector2(width, 28)
	band.z_index = -1 # 让镜桥和踩踏反馈始终在水光之上。
	band.material = _surface
	add_child(band)
	_update_surface(0.0)

func _update_surface(dt: float) -> void:
	_elapsed += dt
	_wave.y = minf(2.0, _wave.y + dt)
	_surface.set_shader_parameter("elapsed", _elapsed)
	_surface.set_shader_parameter("hero", to_local(player.body_rect().get_center()) - Vector2(0, axis_y))
	_surface.set_shader_parameter("wave", _wave)
	_surface.set_shader_parameter("blocked", _blocked_flash / 0.26)

func _align_and_invert_lower_props() -> void:
	for kind in INVERTED_PROP_KINDS:
		for node in room.by_kind.get(kind, []):
			if not is_instance_valid(node) or node.position.y <= axis_y:
				continue
			_snap_to_ceiling(node)
			_invert_prop(node, kind)

func _snap_to_ceiling(node: Node2D) -> void:
	var size: Vector2 = node.get_meta("size", Vector2(16.0, 16.0))
	var max_y: float = node.position.y + size.y * 0.5 + 2.0
	var ceiling_y := -INF
	for wall: Rect2 in room.grid.solids:
		if node.position.x > wall.position.x and node.position.x < wall.end.x:
			if wall.end.y >= axis_y + 1.0 and wall.end.y <= max_y and wall.end.y > ceiling_y:
				ceiling_y = wall.end.y
	if ceiling_y > axis_y:
		node.position.y = ceiling_y + size.y * 0.5
		node.set_meta("origin", node.position)

func _invert_prop(node: Node2D, kind: String) -> void:
	node.set_meta("mirror_inverted", true)
	match kind:
		"Altar":
			var art := node.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.flip_v = true
				art.position.y = -art.position.y
			var marker := node.get_node_or_null("Spawn") as Marker2D
			if marker != null:
				var size: Vector2 = node.get_meta("size", Vector2(16.0, 16.0))
				marker.position.y = -size.y * 0.5
		"Orange", "SpecialOrange":
			var art := node.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.flip_v = true
		"Plate":
			var art := node.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.flip_v = true
				art.position.y = -art.position.y
			var glow := node.get_node_or_null("Glow") as Node2D
			if glow != null:
				glow.position.y = -glow.position.y
			var mark := node.get_node_or_null("SignalMark") as Node2D
			if mark != null:
				mark.position.y = -mark.position.y
				mark.scale.y = -1.0
		"PurpleCandle":
			var art := node.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.flip_v = true
			var glow := node.get_node_or_null("Glow") as Node2D
			if glow != null:
				glow.position.y = -glow.position.y
		"ToggleSwitch":
			if node is FlipLever:
				node.queue_redraw()
			elif node is LeverFX.Lever:
				node.inverted = true
				node.queue_redraw()
		"KeyChest":
			var art: Sprite2D = node.get("_art") as Sprite2D
			if art != null:
				art.flip_v = true
		"Spirit":
			var sprite := node.get_node_or_null("Spirit") as AnimatedSprite2D
			if sprite != null:
				sprite.flip_v = true

func reflect(point: Vector2) -> Vector2:
	return Vector2(point.x, 2.0 * axis_y - point.y)

func upper_center(point: Vector2) -> Vector2:
	return Vector2(point.x, axis_y - absf(point.y - axis_y))

func side_at(y: float) -> float:
	return -1.0 if y > axis_y else 1.0

# 旧地图的祭坛可能已经迁移。仅修复朝镜轴无任何地形支撑的旧落点，
# 同侧有唯一稳固祭坛时沿用它，否则交给房间入口。正常读档不改位置。
func recover_checkpoint(feet: Vector2, size: Vector2, fallback: Vector2) -> Vector2:
	var side := side_at(feet.y)
	for wall: Rect2 in room.grid.solids:
		if feet.x <= wall.position.x or feet.x >= wall.end.x:
			continue
		var face := wall.position.y if side > 0 else wall.end.y
		if (face - feet.y) * side >= -0.04 and (axis_y - face) * side >= 0:
			return feet
	var candidates: Array[Vector2] = []
	for altar in room.by_kind.get("Altar", []):
		var marker := altar.get_node_or_null("Spawn") as Marker2D
		if marker == null or side_at(marker.global_position.y) != side:
			continue
		var point := marker.global_position
		if point.is_equal_approx(feet):
			return feet
		if not room.clear_at(point, size):
			continue
		for wall: Rect2 in room.grid.solids:
			if wall.has_point(point + Vector2(0, side)):
				candidates.append(point)
				break
	return candidates[0] if candidates.size() == 1 else fallback

func reset_side(feet: Vector2) -> void:
	initial_player_side = side_at(feet.y)
	apply_side(initial_player_side, true)
	for lever in levers:
		lever._in_range = false
		lever.queue_redraw()

func apply_side(sign_y: float, immediate := false) -> void:
	player.set_gravity_sign(sign_y)
	if immediate:
		shade_side = sign_y
	for pair in bridges:
		pair.body(sign_y).collision_layer = 1
		pair.body(-sign_y).collision_layer = CRATE_ONLY_LAYER
	for lever in levers:
		lever.set_phase(0 if sign_y > 0.0 else 1)
	queue_redraw()

func set_crate_side(box: CharacterBody2D, sign_y: float) -> void:
	box.set_meta("gravity_sign", sign_y)
	box.up_direction = Vector2.UP * sign_y
	box.collision_mask |= CRATE_ONLY_LAYER

func reset_crate_side(box: CharacterBody2D) -> void:
	set_crate_side(box, side_at(box.position.y))

func _sync_crate_side(box: CharacterBody2D) -> void:
	var previous: float = box.get_meta("gravity_sign")
	var side := side_at(box.position.y)
	if box.position.y != axis_y and side != previous:
		set_crate_side(box, side)
		# Gravity changes with the side. Preserve the box's actual vertical momentum.
		player._box_fall[box] = -float(player._box_fall.get(box, 0.0))

func attached_crate() -> CharacterBody2D:
	if not player._hat:
		return null
	if is_instance_valid(player._carry_box) and player._carry_box.get_meta("kind", "") == "Crate":
		return player._carry_box
	if is_instance_valid(player._grip) and player._grip is CharacterBody2D and player._grip.get_meta("kind", "") == "Crate":
		return player._grip as CharacterBody2D
	return null

func _target_hero_rect(target_sign: float) -> Rect2:
	var new_feet := reflect(player.position)
	var hs: Vector2 = player.body_rect().size
	var top_y := new_feet.y - hs.y if target_sign > 0.0 else new_feet.y
	return Rect2(new_feet.x - hs.x * 0.5, top_y, hs.x, hs.y)

func _target_crate_rect(box: CharacterBody2D) -> Rect2:
	var bs: Vector2 = room._box_bounds(box).size
	return Rect2(reflect(box.position) - bs * 0.5, bs)

func is_blocked(target_rect: Rect2, target_sign: float, ignore_crate: CharacterBody2D = null) -> bool:
	var test := target_rect.grow(-OVERLAP_MARGIN)
	if not Rect2(0.0, 0.0, room.level.pxWid, room.level.pxHei).encloses(test):
		return true
	for wall: Rect2 in room.grid.solids:
		if wall.intersects(test):
			return true
	for pair in bridges:
		var c := pair.body(target_sign).position
		if Rect2(c - pair.size * 0.5, pair.size).intersects(test):
			return true
	for kind in ["Crate", "Salt"]:
		for node in room.by_kind.get(kind, []):
			if node != ignore_crate and node.visible and room._box_bounds(node).intersects(test):
				return true
	for kind in SOLID_KINDS:
		for node in room.by_kind.get(kind, []):
			if node.visible and node.collision_layer != 0:
				var sz: Vector2 = node.get_meta("size")
				if Rect2(node.position - sz * 0.5, sz).intersects(test):
					return true
	for node in room.by_kind.get("KeyChest", []):
		if node.visible:
			var sz: Vector2 = node.get_meta("size")
			if Rect2(node.position - sz * 0.5, sz).intersects(test):
				return true
	for node in room.by_kind.get("Spike", []):
		if node.visible:
			var sz: Vector2 = node.get_meta("size")
			var dir := str(node.get_meta("fields").get("direction", "up"))
			var hb: Dictionary = room.spike_hitbox(sz, dir)
			if Rect2(node.position + Vector2(hb.offset) - Vector2(hb.size) * 0.5, Vector2(hb.size)).intersects(test):
				return true
	for kind in PICKUP_OR_HAZARD_KINDS:
		for node in room.by_kind.get(kind, []):
			if node.visible and (not (node is CollisionObject2D) or node.collision_layer != 0):
				var sz: Vector2 = node.get_meta("size")
				if Rect2(node.position - sz * 0.5, sz).intersects(test):
					return true
	return false

func flip() -> bool:
	var frame := Engine.get_physics_frames()
	if room.exiting or not player.is_on_floor() or _flip_frame == frame:
		return false
	var sign_y: float = -player.gravity_sign
	var held_crate := attached_crate()
	if is_blocked(_target_hero_rect(sign_y), sign_y, held_crate):
		_blocked_flash = 0.26
		player.sound("shrimp_shoot_soft_muffled", -1.0)
		queue_redraw()
		return false
	if held_crate != null and is_blocked(_target_crate_rect(held_crate), sign_y, held_crate):
		_blocked_flash = 0.26
		player.sound("shrimp_shoot_soft_muffled", -1.0)
		queue_redraw()
		return false
	_flip_frame = frame
	_wave = Vector2(player.position.x, 0.0)
	player.position = reflect(player.position)
	player.reset_physics_interpolation()
	player.velocity.y = -player.velocity.y
	player.coyote = 0.0
	player.buffer = 0.0
	player._surface_dir = Vector2.ZERO
	if held_crate != null:
		_sync_crate_side(held_crate)
		held_crate.position = reflect(held_crate.position)
		held_crate.reset_physics_interpolation()
		held_crate.velocity.y = -held_crate.velocity.y
		set_crate_side(held_crate, -float(held_crate.get_meta("gravity_sign")))
		held_crate.set_meta("last_safe", held_crate.position)
		player._box_fall[held_crate] = 0.0
		player._box_slides.erase(held_crate)
		player._grip_direction.y = -player._grip_direction.y
	else:
		player._grip = null
		player._carry_box = null
	apply_side(sign_y)
	player.sound("mirror_turn")
	mirror_flipped.emit()
	return true

func hit_axis(previous_y: float) -> bool:
	if player.is_on_floor():
		return false
	var hull: Rect2 = player.body_rect()
	var dy: float = previous_y - player.position.y
	var touching := hull.position.y <= axis_y and hull.end.y >= axis_y
	var crossed := ((hull.end.y + dy < axis_y and hull.position.y > axis_y)
		or (hull.position.y + dy > axis_y and hull.end.y < axis_y))
	if not touching and not crossed:
		return false
	player._hurt(2, "mirror_axis")
	return true

func bridge_overlaps(hull: Rect2, feet_y: float) -> bool:
	for pair in bridges:
		var center := pair.body(side_at(feet_y)).position
		if Rect2(center - pair.size * 0.5, pair.size).intersects(hull):
			return true
	return false

func _physics_process(dt: float) -> void:
	if room.exiting:
		return
	for box in room.by_kind.get("Crate", []):
		_sync_crate_side(box)
	var sign_y: float = player.gravity_sign
	for pair in bridges:
		var face := pair.face(sign_y)
		var on_bridge := player.is_on_floor() and _rests_on(player.position, player.body_rect().size.x * 0.5, face, pair.size.x)
		var pulse := float(pair.upper.get_meta("step_pulse"))
		if on_bridge:
			pulse = maxf(pulse - dt * 1.4, 0.42) if pair.upper.get_meta("was_stepped") else 1.0
		else:
			pulse = maxf(0.0, pulse - dt * 2.8)
		pair.upper.set_meta("was_stepped", on_bridge)
		pair.upper.set_meta("step_pulse", pulse)
		if pair.travel != Vector2.ZERO:
			_move_bridge(pair, dt, on_bridge)
		if on_bridge:
			pair.upper.set_meta("step_foot_x", player.position.x)

func _move_bridge(pair: BridgePair, dt: float, on_bridge: bool) -> void:
	var length := pair.travel.length()
	pair.distance = fposmod(pair.distance + pair.speed * dt, length * 2.0)
	var point := pair.origin + pair.travel * (pingpong(pair.distance, length) / length)
	var next_upper := upper_center(point)
	var delta := next_upper - pair.upper.position
	var sign_y: float = player.gravity_sign
	var upper_riders: Array[CharacterBody2D] = []
	var lower_riders: Array[CharacterBody2D] = []
	if on_bridge:
		(upper_riders if sign_y > 0.0 else lower_riders).append(player)
	for box: CharacterBody2D in room.by_kind.get("Crate", []):
		var box_side: float = box.get_meta("gravity_sign")
		var bounds: Rect2 = room._box_bounds(box)
		var foot := box.position + Vector2(0.0, bounds.size.y * 0.5 * box_side)
		if box.visible and _rests_on(foot, bounds.size.x * 0.5, pair.face(box_side), pair.size.x):
			(upper_riders if box_side > 0.0 else lower_riders).append(box)
	_move_riders(upper_riders, pair.upper, delta)
	_move_riders(lower_riders, pair.lower, Vector2(delta.x, -delta.y))
	pair.upper.position = next_upper
	pair.lower.position = reflect(next_upper)

func _rests_on(feet: Vector2, half_width: float, face: Vector2, width: float) -> bool:
	return absf(feet.y - face.y) <= 0.75 and absf(feet.x - face.x) < width * 0.5 + half_width

func _move_riders(riders: Array[CharacterBody2D], support: StaticBody2D, motion: Vector2) -> void:
	# Move the foremost rider first so adjacent riders don't block each other's travel.
	riders.sort_custom(func(a, b): return a.position.dot(motion) > b.position.dot(motion))
	for actor in riders:
		actor.add_collision_exception_with(support)
		actor.move_and_collide(motion, false, 0.0)
		actor.remove_collision_exception_with(support)

func _process(dt: float) -> void:
	shade_side = move_toward(shade_side, player.gravity_sign, dt * (2.0 / 0.30))
	_blocked_flash = maxf(0.0, _blocked_flash - dt)
	if _surface != null:
		_update_surface(dt)
	queue_redraw()

func light_alpha(sign_y: float) -> float:
	return SHADE_ALPHA * (1.0 + sign_y * shade_side) * 0.5

func bridge_display_side(pair: BridgePair) -> float:
	var flipped := -1.0 if player.gravity_sign != initial_player_side else 1.0
	return pair.initial_side * flipped

func bridge_reflection(pair: BridgePair) -> Vector2:
	return pair.face(bridge_display_side(pair))

func _draw() -> void:
	if room == null:
		return
	var width: float = room.level.pxWid
	for sign_y: float in [1.0, -1.0]:
		var height: float = axis_y if sign_y > 0.0 else room.level.pxHei - axis_y
		var feather := minf(16.0, height)
		if height <= 0.0:
			continue
		var alpha := light_alpha(sign_y)
		if alpha == 0.0:
			continue
		var outer_y := 0.0 if sign_y > 0.0 else axis_y + feather
		draw_rect(Rect2(0.0, outer_y, width, height - feather), Color(SHADE_COLOR, alpha))
		for row in range(ceili(feather)):
			var y := axis_y - row - 1.0 if sign_y > 0.0 else axis_y + row
			draw_rect(Rect2(0.0, y, width, 1.0), Color(SHADE_COLOR, alpha * smoothstep(0.0, feather, row + 1.0)))
	if _surface == null:
		var axis_tint := AXIS_COLOR.lerp(Color("#ffb0bc"), clampf(_blocked_flash / 0.26, 0.0, 1.0) * 0.75)
		draw_rect(Rect2(0.0, axis_y, width, 1.0), Color(axis_tint, 0.72))
		var t_sec := float(Time.get_ticks_msec()) * 0.001
		for gx in range(16, int(width) - 16, 28):
			var sw := 6.0 + roundf(sin(t_sec * 1.8 + float(gx) * 0.07) * 3.0)
			var ox := roundf(cos(t_sec * 1.3 + float(gx) * 0.05) * 4.0)
			draw_rect(Rect2(float(gx) + ox, axis_y, sw, 1.0), Color("#ffd6e4", 0.52))
			draw_rect(Rect2(float(gx) - ox + 4.0, axis_y + 1.0, maxf(3.0, sw - 3.0), 1.0), Color("#9cb8ff", 0.26))
	for pair in bridges:
		var reflection := bridge_reflection(pair)
		var draw_dir := -bridge_display_side(pair)
		var reflected_y := axis_y + draw_dir * roundf(absf(reflection.y - axis_y))
		var left := roundf(reflection.x) - pair.size.x * 0.5
		var face_y := reflected_y if draw_dir < 0.0 else reflected_y - 1.0
		for tile in range(int(pair.size.x / 16.0)):
			var x := left + tile * 16.0
			draw_rect(Rect2(x + 1, face_y, 14, 1), Color("#dcd0ff"))
			draw_rect(Rect2(x + 2, face_y - draw_dir, 12, 1), Color("#9979df"))
			draw_rect(Rect2(x + 5, face_y - 2 * draw_dir, 6, 1), Color("#68519c"))
		var pulse: float = pair.upper.get_meta("step_pulse")
		if pulse > 0.02:
			var foot := roundf(float(pair.upper.get_meta("step_foot_x")))
			var foot_y := roundf(pair.face(player.gravity_sign).y)
			draw_rect(Rect2(foot - 3, foot_y, 7, 1), Color(0.88, 0.78, 1.0, pulse * 0.52))
