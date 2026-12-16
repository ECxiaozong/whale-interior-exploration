extends Node2D
## All mechanism rectangles, contacts and spawn points are authored in Tiled.
const PlateArt := preload("res://scripts/pressure_plate_art.gd")
const Grid := preload("res://scripts/room_grid.gd")
const Player := preload("res://scripts/player.gd")
const HERO := preload("res://scenes/player.tscn")
const GROUPS := ["A", "B", "C", "D"]
const INPUTS := {"A": ["A1","A2"], "B": ["B1","B2"], "C": ["C1","C2","C3","C4"],
	"D": ["D1","D2"], "G": ["C4"]}
const COLORS := {"A": Color("#ffc454"), "B": Color("#63f1aa"), "C": Color("#c49aff"),
	"D": Color("#ff7d98"), "G": Color("#63deff")}

# Sample pending commands before the hero consumes them. Each body then runs
# the same calibrated jump, push and recoil against its own lane's colliders.
class Twin extends Player:
	var source: Player
	var engaged := false
	var upper_box: CharacterBody2D
	var pushing_down_step := false

	const IDLE_SECONDS := 5.0
	const TUCK_SECONDS := 0.4
	var crab := Sprite2D.new()
	var still_time := 0.0
	var last_feet: Vector2
	var last_shot: int
	var gait_time := 0.0

	func _ready() -> void:
		super._ready()
		body_sprite.hide()
		crab.texture = preload("res://assets/sprites/mimic_crab.png")
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		crab.material = ink
		crab.self_modulate = Color(1.16, 1.18, 1.12, 1.0)
		crab.hframes = 6
		crab.vframes = 5
		crab.scale = body_sprite.scale
		crab.position = Vector2(0, -7.5)
		crab.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_visual.add_child(crab)
		last_feet = source.position
		last_shot = source.mimic_shot_seq

	# Only the artwork retreats. Keep the upper body on its plate.
	func _animate_crab(delta: float) -> void:
		var active := source.position.distance_squared_to(last_feet) > 0.0001 or source.mimic_move_x != 0
		active = active or source._jump_requested or source.mimic_shot_seq != last_shot
		last_feet = source.position
		last_shot = source.mimic_shot_seq
		gait_time += delta
		var airborne := engaged and not is_on_floor()
		still_time = 0.0 if active or airborne else minf(still_time + delta, IDLE_SECONDS + TUCK_SECONDS)
		crab.flip_h = facing < 0
		if still_time >= IDLE_SECONDS:
			var tuck := clampi(1 + int((still_time - IDLE_SECONDS) * 5.0 / TUCK_SECONDS), 1, 5)
			crab.frame_coords = Vector2i(tuck, 4)
		elif airborne:
			crab.frame_coords = Vector2i(0 if velocity.y < -30 else (2 if velocity.y > 30 else 1), 2)
		elif moving_crate or absf(velocity.x) > 1.0:
			crab.frame_coords = Vector2i(int(gait_time * 10) % 6, 3 if moving_crate else 1)
		else:
			crab.frame_coords = Vector2i(int(gait_time * 3) % 6, 0)


	func _physics_process(delta: float) -> void:
		if upper_box:
			remove_collision_exception_with(upper_box)
		if not engaged:
			engaged = source.position.x >= position.x - 2 and source.position.y > position.y + 32
			if not engaged:
				_animate_crab(delta)
				return
		shrimp_unlocked = source.shrimp_unlocked
		camera_pan_locked = source.camera_pan_locked
		twin_stick_arrows = source.twin_stick_arrows
		_jump_requested = source._jump_requested
		_jump_held_phys = source._jump_held_phys
		_shot_aim = source._shot_aim
		_push_off_step(delta)
		super._physics_process(delta)
		_animate_crab(delta)

	# The high stair ends one tile above the top of a box parked against its
	# riser. Keep pushing its near corner while stepping down beside it.
	func _push_off_step(delta: float) -> void:
		var dx := _read_move_vec().x * float(cfg.movement.walk_speed) * tile * delta
		var hull := body_rect()
		var above := upper_box.global_position.y - 8.0 - hull.end.y
		var gap := (upper_box.global_position.x-global_position.x)*signf(dx) - hull.size.x*0.5 - 7.8
		if camera_pan_locked or _jump_requested or dx == 0 or velocity.y < 0 or gap < -2.0 or gap > absf(dx)+2.0:
			pushing_down_step = false
			return
		if is_on_floor() and absf(above-tile) < 0.5:
			pushing_down_step = true
		if is_on_floor() and above < -12.0:
			pushing_down_step = false
		if pushing_down_step:
			var push_dx := signf(dx)*maxf(0, absf(dx)-maxf(0,gap))
			var hit := upper_box.move_and_collide(Vector2(push_dx, 0))
			upper_box.force_update_transform()
			PhysicsServer2D.body_set_state(upper_box.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, upper_box.global_transform)
			if hit == null:
				add_collision_exception_with(upper_box)


	func sound(_id: String, _trim_db := 0.0) -> void:
		pass

	func _push_box(direction: float, distance: float) -> void:
		if pushing_down_step or is_zero_approx(direction) or distance <= 0.0:
			return
		var hull := body_rect()
		var gap := (upper_box.global_position.x - global_position.x) * direction - hull.size.x * 0.5 - 7.8
		if absf(upper_box.global_position.y - (hull.end.y - 8.0)) < 6.0 and gap >= -1.0 and gap <= distance + 0.5:
			var push_dx := direction * maxf(0.0, distance - maxf(0.0, gap))
			if not is_zero_approx(push_dx):
				var hit := upper_box.move_and_collide(Vector2(push_dx, 0))
				upper_box.force_update_transform()
				PhysicsServer2D.body_set_state(upper_box.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, upper_box.global_transform)
				if hit == null:
					add_collision_exception_with(upper_box)

class Part extends Node2D:
	var role: String
	var lock: String
	var lane: int
	var plate_id: String
	var extent: Vector2
	var solid: StaticBody2D
	var crate: CharacterBody2D
	var lit := false
	var lamp_mask := 0

	func set_lit(value: bool) -> void:
		if lit != value:
			lit = value
			if solid:
				solid.collision_layer = 0 if lit else 1
			queue_redraw()

	func _draw() -> void:
		var edge := -extent * 0.5
		var tint: Color = COLORS.get(lock, Color.WHITE)
		if role == "plate":
			PlateArt.draw_at(self, Rect2(edge, extent), lit, tint)
			# 踏板下方嵌入同色釉条，C4 的右半边同时标记蓝色联动闸。
			var bar := Rect2(roundf(edge.x), roundf(extent.y * 0.5) + 1, roundf(extent.x), 2)
			draw_rect(bar.grow(1), INK)
			draw_rect(bar, tint)
			if plate_id == "C4":
				bar.position.x += floorf(bar.size.x * 0.5)
				bar.size.x = ceilf(bar.size.x * 0.5)
				draw_rect(bar, COLORS.G)
			for side: int in [-1, 1]:
				draw_rect(Rect2(side * (roundf(extent.x * 0.5) - 2), bar.position.y, 1, 1), BONE)
		elif role == "gate":
			_draw_gate(tint)

	const INK := Color("#0c1421")
	const BRASS := Color("#b28350")
	const BONE := Color("#ffdfa4")

	func _draw_gate(tint: Color) -> void:
		var top := -roundi(extent.y * 0.5)
		# 闭合时中央的双股亮釉对应原本两像素的实体，束带每隔一格。
		if not lit:
			draw_rect(Rect2(-2, top, 4, extent.y), INK)
			draw_rect(Rect2(-1, top, 2, extent.y), tint.darkened(0.47))
			draw_rect(Rect2(-1, top, 1, extent.y), tint)
			for y in range(top + 8, -top, 16):
				draw_rect(Rect2(-2, y-5, 4, 10), tint.darkened(0.55))
				draw_rect(Rect2(-1, y-5, 2, 10), tint)
				draw_rect(Rect2(-3, y-2, 6, 4), INK)
				draw_rect(Rect2(-3, y-1, 6, 2), tint.darkened(0.4))
				draw_rect(Rect2(-2, y-1, 4, 1), tint.lightened(0.25))
				draw_rect(Rect2(-1, y-2, 2, 4), tint)
			for dir in [-1, 1]:
				for i in 4:
					var half := 6 - i
					var fy := top + i if dir < 0 else -top - i - 1
					draw_rect(Rect2(-half, fy, 2*half, 1), INK)
					draw_rect(Rect2(1-half, fy, 2*half-2, 1), BRASS if i == 2 else tint.darkened(0.45))
		draw_rect(Rect2(-6, -top, 12, 2), INK)
		draw_rect(Rect2(-4, -top, 8, 1), tint)
		# 铜框、鱼鳍包角和独立的珠孔。熄灭时保留组色，踩下后点亮珠心。
		var count: int = INPUTS[lock].size()
		var half_width := count * 5
		draw_rect(Rect2(-half_width-2, top-13, half_width*2+4, 14), INK)
		draw_rect(Rect2(-half_width, top-12, half_width*2, 1), BRASS)
		draw_rect(Rect2(-half_width, top-1, half_width*2, 1), tint.darkened(0.38))
		for side: int in [-1, 1]:
			for i in 4:
				var x := side * (half_width + 1 + i)
				draw_rect(Rect2(x, top-11, 1, 11-2*i), INK)
				draw_rect(Rect2(x, top-10, 1, 8-2*i), BRASS)
				draw_rect(Rect2(x, top-10, 1, 1), BONE)
		for i in count:
			var x := -half_width + 5 + i*10
			var on := lit or (lamp_mask & (1 << i)) != 0
			# 八边外圈和暗槽使相邻灯保持两像素的间隔。
			draw_rect(Rect2(x-3, top-10, 6, 8), tint)
			draw_rect(Rect2(x-4, top-9, 8, 6), tint)
			draw_rect(Rect2(x-2, top-9, 4, 6), INK)
			draw_rect(Rect2(x-3, top-8, 6, 4), INK)
			draw_rect(Rect2(x-2, top-8, 4, 4), tint.darkened(0.72))
			if on:
				draw_rect(Rect2(x-2, top-9, 4, 6), tint.lightened(0.47))
				draw_rect(Rect2(x-3, top-8, 6, 4), tint.lightened(0.47))
				draw_rect(Rect2(x-2, top-8, 4, 4), Color.WHITE)

var hero: Player
var twin: Twin
var crates: Array[CharacterBody2D] = []
var plates: Array[Part] = []
var gates: Array[Part] = []
var contacts := {}
var stage := 0
var clearing: Array[PhysicsBody2D] = []
var c4: Part
var g: Part
var room: Node2D

static func configure(_pos: Vector2, size: Vector2, f: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	if f.get("role", "controller") == "controller":
		var controller := new()
		controller.hero = player
		controller.room = owner_room
		controller.set_meta("room_space", true)
		controller.process_physics_priority = 2
		controller.z_index = 2
		var conduit := CanvasItemMaterial.new()
		conduit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		controller.material = conduit
		return controller
	var part := Part.new()
	part.role = f.role
	part.extent = size
	part.lane = int(f.get("lane", 0))
	part.lock = f.get("lock", "")
	part.plate_id = f.get("plate_id", "")
	part.z_index = 2
	if part.role in ["plate", "gate"]:
		var unlit := CanvasItemMaterial.new()
		unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		part.material = unlit
	if part.role == "gate":
		part.solid = StaticBody2D.new()
		part.solid.set_meta("surface", "soft_rough")
		Grid.collision(part.solid, size)
		part.add_child(part.solid)
	elif part.role == "crate":
		part.crate = CharacterBody2D.new()
		part.crate.set_meta("size", size)
		part.crate.set_meta("surface", "hard_rough")
		part.crate.collision_mask = 17
		Grid.collision(part.crate, size - Vector2(0.4,0))
		part.add_child(part.crate)
		owner_room.prop(part.crate, "bone_crate", "", size)
	return part

func _ready() -> void:
	_bind_parts.call_deferred()

func _bind_parts() -> void:
	if twin:
		return
	var game := get_tree().current_scene
	if game and "saved_unlocked_channels" in game:
		for group: String in GROUPS:
			var key := str(room.level.identifier) + ":perm_v14_" + group
			if not game.saved_unlocked_channels.has(key):
				break
			stage += 1
	for node in room.by_kind.Act3MirrorV14:
		var part := node as Part
		if part == null:
			continue
		match part.role:
			"plate":
				plates.append(part)
				if part.plate_id == "C4":
					c4 = part
			"gate":
				gates.append(part)
				if part.lock == "G":
					g = part
			"crate":
				part.crate.reparent(self)
				crates.append(part.crate)
	crates.append(room.by_kind.Crate[0])
	var avatar := HERO.instantiate() as CharacterBody2D
	avatar.set_script(Twin)
	twin = avatar as Twin
	twin.remove_from_group("player")
	twin.position = room.spawns.mirror_origin
	twin.room_root = room
	twin.source = hero
	twin.upper_box = crates[0]
	twin.process_physics_priority = -1
	add_child(twin)
	twin.bind_crates([crates[0]])

func _pressed(part: Part) -> bool:
	var actor: Player = twin if part.lane == 0 else hero
	var box: CharacterBody2D = crates[part.lane]
	var feet: Vector2 = to_local(actor.global_position)
	var box_feet: Vector2 = to_local(box.global_position) + Vector2.DOWN * 8
	var surface := part.position.y + part.extent.y * 0.5
	return ((actor.is_on_floor() and absf(feet.y-surface) <= 1.0 and absf(feet.x-part.position.x) <= part.extent.x*0.5)
		or (absf(box_feet.y-surface) <= 1.0 and absf(box_feet.x-part.position.x) <= part.extent.x*0.5))

static func next_stage(current: int, occupied: Dictionary) -> int:
	if current >= GROUPS.size():
		return current
	var group: String = GROUPS[current]
	for id in INPUTS[group]:
		if not occupied.get(id, false):
			return current
	return current + 1

func _physics_process(_dt: float) -> void:
	if not twin:
		_bind_parts()
	contacts.clear()
	for plate in plates:
		plate.set_lit(_pressed(plate))
		contacts[plate.plate_id] = plate.lit
	var next := next_stage(stage, contacts)
	if next != stage:
		var group: String = GROUPS[stage]
		room.unlock_key_channel("perm_v14_" + group)
		stage = next
	for gate in gates:
		var inputs: Array = INPUTS[gate.lock]
		var mask := 0
		for i in inputs.size():
			if contacts.get(inputs[i], false):
				mask |= 1 << i
		if gate.lamp_mask != mask:
			gate.lamp_mask = mask
			gate.queue_redraw()
		if gate != g:
			gate.set_lit(GROUPS.find(gate.lock) < stage)
	# On the closing frame, exempt only bodies already straddling the leaf.
	# A second body approaching behind one of them still meets a solid door.
	var doorway := Rect2(g.position - g.extent*0.5, g.extent)
	var box: CharacterBody2D = crates[0]
	var box_rect := Rect2(box.position - Vector2(7.8,8),Vector2(15.6,16))
	var twin_rect := twin.body_rect()
	twin_rect.position = to_local(twin_rect.position)
	_clear_doorway(twin, doorway.intersects(twin_rect))
	_clear_doorway(box, doorway.intersects(box_rect))
	g.set_lit(c4.lit)
	queue_redraw()

func _clear_doorway(body: PhysicsBody2D, inside: bool) -> void:
	if inside and g.lit and not c4.lit and not clearing.has(body):
		body.add_collision_exception_with(g.solid)
		clearing.append(body)
	elif clearing.has(body) and (not inside or c4.lit):
		body.remove_collision_exception_with(g.solid)
		clearing.erase(body)

func _draw() -> void:
	if not c4 or not g:
		return
	# C4 同时牵动上层蓝闸。轴向导管压在楼板内，转角与长段有可见的接箍。
	var tint := Color("#b3fffa") if c4.lit else Color("#5795b3")
	var via := Vector2(c4.position.x, g.position.y + g.extent.y * 0.5 + 6).round()
	var start := c4.position.round() + Vector2.UP * 5
	var end := Vector2(g.position.x, via.y).round()
	# 穿过下层的部分仅用虚线，和实心门闩区分。
	for y in range(int(via.y), int(start.y), 6):
		draw_rect(Rect2(via.x, y, 1, 3), tint)
	for i: int in [3, 1]:
		var color := Part.INK if i == 3 else tint
		var offset := floorf(i * 0.5)
		draw_rect(Rect2(minf(via.x, end.x), via.y - offset, absf(via.x - end.x), i), color)
		draw_rect(Rect2(end.x - offset, end.y - 5, i, 5), color)
	for point in [via, end, (end + via) * 0.5]:
		draw_rect(Rect2(point - Vector2(2, 2), Vector2(5, 5)), Part.INK)
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), tint.darkened(0.32))
		draw_rect(Rect2(point, Vector2.ONE), tint.lightened(0.58))
