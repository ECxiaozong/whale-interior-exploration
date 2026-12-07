extends Node2D
## Room-local gravity, paired bridge bodies and pixel overlay for the whale brain.

const Format := preload("res://scripts/world_room_format.gd")
const Grid := preload("res://scripts/room_grid.gd")
const LeverFX := preload("res://scripts/lever_fx.gd")
const CRATE_ONLY_LAYER := 1 << 6 # Outside the player mask; boxes still rest on either face.
const AXIS_COLOR := Color("#ed566a")
const SHADE_COLOR := Color("#16142e")
const SHADE_ALPHA := 0.27

class FlipLever extends LeverFX.Lever:
	var mirror: Node2D
	static var _stamps: Array[ImageTexture] = []

	func tick_switch(dt: float, hero: Node2D, _boxes: Array) -> void:
		_pulse = maxf(0.0, _pulse - dt * 4.2)
		_sync_light()
		var feet := hero.global_position - global_position
		var before := _previous
		_previous = feet
		if mirror == null or not hero.is_on_floor() or not before.is_finite() or before.distance_to(feet) > 32.0:
			return
		# Borrow the walk-through gesture from the other levers. Either end can be approached.
		var direction := signf(feet.x - before.x)
		if direction == 0.0 or before.x * direction >= 1.0 or feet.x * direction < 1.0:
			return
		var t := (direction - before.x) / (feet.x - before.x)
		if absf(lerpf(before.y, feet.y, t) * hero.gravity_sign - 8.0) <= 5.0:
			mirror.flip()

	func _sync_light() -> void:
		if _light != null:
			_light.color = Color("#ff7589") if phase == 0 else Color("#b595ff")
			_light.energy = 0.28 + _pulse * 0.30

	static func stamp(phase_index: int) -> ImageTexture:
		if _stamps.is_empty():
			for p in range(2):
				var image := LeverFX.Lever._make_texture(p).get_image()
				var grip := Color("#ff7589") if p == 0 else Color("#b595ff")
				var original := Color("#48defa") if p == 0 else Color("#ff943c")
				for y in range(16):
					for x in range(16):
						var pixel := image.get_pixel(x, y)
						if pixel.is_equal_approx(original):
							image.set_pixel(x, y, grip)
				for x in range(4, 12):
					image.set_pixel(x, 13, Color("#ed566a"))
				_stamps.append(ImageTexture.create_from_image(image))
		return _stamps[phase_index]

	func _draw() -> void:
		draw_texture(stamp(phase), Vector2(-8, -8))

class BridgePair:
	var upper: StaticBody2D
	var lower: StaticBody2D
	var origin: Vector2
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
var _flip_frame := -1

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
			levers.append(node)
	for bridge in room.by_kind.get("MirrorBridge", []):
		var pair := BridgePair.new()
		pair.upper = bridge
		pair.origin = bridge.position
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
	# Transport riders before their own movement and floor checks.
	process_physics_priority = -1

func reflect(point: Vector2) -> Vector2:
	return Vector2(point.x, 2.0 * axis_y - point.y)

func upper_center(point: Vector2) -> Vector2:
	return Vector2(point.x, axis_y - absf(point.y - axis_y))

func side_at(y: float) -> float:
	return -1.0 if y > axis_y else 1.0

func reset_side(feet: Vector2) -> void:
	apply_side(side_at(feet.y), true)
	for lever in levers:
		lever._previous = Vector2.INF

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

func flip() -> void:
	var frame := Engine.get_physics_frames()
	if room.exiting or not player.is_on_floor() or _flip_frame == frame:
		return
	_flip_frame = frame
	var sign_y: float = -player.gravity_sign
	player.position = reflect(player.position)
	player.reset_physics_interpolation()
	player.velocity.y = -player.velocity.y
	player.coyote = 0.0
	player.buffer = 0.0
	player._surface_dir = Vector2.ZERO
	player._grip = null
	player._carry_box = null
	for box in room.by_kind.get("Crate", []):
		_sync_crate_side(box)
		box.position = reflect(box.position)
		box.reset_physics_interpolation()
		box.velocity.y = -box.velocity.y
		set_crate_side(box, -float(box.get_meta("gravity_sign")))
		box.set_meta("last_safe", box.position)
		player._box_fall[box] = 0.0
		player._box_slides.erase(box)
	apply_side(sign_y)
	player.sound("plate_press")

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
	player._change_health(0, "mirror_axis")
	player._die()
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
	shade_side = move_toward(shade_side, player.gravity_sign, dt * 6.0)
	queue_redraw()

func light_alpha(sign_y: float) -> float:
	return SHADE_ALPHA * (1.0 + sign_y * shade_side) * 0.5

func bridge_reflection(pair: BridgePair) -> Vector2:
	return pair.face(-player.gravity_sign)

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
		var outer_y := 0.0 if sign_y > 0.0 else axis_y + feather
		draw_rect(Rect2(0.0, outer_y, width, height - feather), Color(SHADE_COLOR, alpha))
		for row in range(ceili(feather)):
			var y := axis_y - row - 1.0 if sign_y > 0.0 else axis_y + row
			draw_rect(Rect2(0.0, y, width, 1.0), Color(SHADE_COLOR, alpha * smoothstep(0.0, feather, row + 1.0)))
	draw_rect(Rect2(0.0, axis_y, width, 1.0), AXIS_COLOR)
	for pair in bridges:
		var reflection := bridge_reflection(pair)
		var sign_y: float = player.gravity_sign
		var reflected_y := axis_y + sign_y * roundf(absf(reflection.y - axis_y))
		var left := roundf(reflection.x) - pair.size.x * 0.5
		var face_y := reflected_y if sign_y < 0.0 else reflected_y - 1.0
		for tile in range(int(pair.size.x / 16.0)):
			var x := left + tile * 16.0
			draw_rect(Rect2(x + 1, face_y, 14, 1), Color("#dcd0ff"))
			draw_rect(Rect2(x + 2, face_y - sign_y, 12, 1), Color("#9979df"))
			draw_rect(Rect2(x + 5, face_y - 2 * sign_y, 6, 1), Color("#68519c"))
		var pulse: float = pair.upper.get_meta("step_pulse")
		if pulse > 0.02:
			var foot := roundf(float(pair.upper.get_meta("step_foot_x")))
			var foot_y := 2.0 * axis_y - reflected_y
			draw_rect(Rect2(foot - 3, foot_y, 7, 1), Color(0.88, 0.78, 1.0, pulse * 0.52))
