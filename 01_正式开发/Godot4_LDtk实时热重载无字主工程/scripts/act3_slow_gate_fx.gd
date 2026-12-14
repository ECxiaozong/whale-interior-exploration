extends AnimatableBody2D
## Tiled rectangle is the resting body. Travel is relative to its authored center.
## The room factory supplies the collision shape, origin, size and fields.
var room: Node2D
var hero: Node2D
var fields: Dictionary
var travel := Vector2.ZERO
var progress := 0.0
var hold_left := 0.0
var cycle_rising := true
var latched := false
var required := PackedStringArray()
var valve: Texture2D
var pearl: Node2D

static func configure(_pos: Vector2, _size: Vector2, f: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	var gate := new()
	gate.room = owner_room
	gate.hero = player
	gate.fields = f
	gate.travel = Vector2(f.get("move_dx", 0), f.get("move_dy", -48))
	gate.required = str(f.get("required_channels", f.get("channel", ""))).split(",", false)
	gate.sync_to_physics = false
	return gate

func _ready() -> void:
	z_index = 2
	# 只有门心发光，整个骨瓣和轨道都接受周围灯光。
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	pearl = Node2D.new()
	pearl.material = unlit
	pearl.draw.connect(_draw_pearl)
	add_child(pearl)
	if fields.get("wind_baffle", false):
		add_to_group("wind_baffle")

func _active(channel: String) -> bool:
	if fields.get("jelly_signal", false):
		for jelly in room.by_kind.get("Act3WindJelly", []):
			if jelly.contacts.has(channel):
				return true
		return false
	return bool(room.channels.get(channel, false)) or bool(room.toggle_phases.get(channel, 0))

func _requested() -> bool:
	if fields.has("fan_off_required") and bool(room.toggle_phases.get(fields.fan_off_required, 0)):
		return false
	if fields.has("required_gate"):
		var ready := false
		for gate in room.by_kind.get("Act3SlowGate", []):
			if gate.fields.get("channel") == fields.required_gate and gate.latched:
				ready = true
		if not ready:
			return false
	if fields.has("orange_id"):
		for fruit in room.by_kind.get("Orange", []):
			if fruit.get_meta("fields").orange_id == fields.orange_id:
				return fruit.collision_layer == 0
		return false
	for channel in required:
		if not _active(channel.strip_edges()):
			return false
	return not required.is_empty()

func _weighted_pan_count() -> int:
	var count := 0
	for plate in room.by_kind.get("Plate", []):
		if str(plate.get_meta("fields").channel) not in required:
			continue
		var size: Vector2 = plate.get_meta("size")
		var pad := Rect2(plate.position - size * 0.5, size)
		for crate in room.by_kind.get("Crate", []):
			if pad.intersects(room._box_bounds(crate)):
				count += 1
				break
	return count

func _physics_process(dt: float) -> void:
	var crate_gate := bool(fields.get("crate_plates", false))
	var pans := _weighted_pan_count() if crate_gate else 0
	var complete := pans > 0 and pans == required.size() if crate_gate else _requested()
	var requested: bool = complete or (pans > 0 and fields.get("open_on_one_plate", false))
	var channel: String = fields.get("channel", "")
	if channel in ["hs_b", "hs_c", "hs_d"]:
		latched = room.channels.get("hidden_orange_collected", false)
		# A contact starts a full trip. Only contact at the bottom starts another.
		if not latched:
			if progress == 0.0:
				if not requested:
					return
				cycle_rising = true
			elif progress == 1.0:
				cycle_rising = false
			requested = cycle_rising
	else:
		if complete and fields.get("latch", false):
			if not latched and channel.begins_with("perm_") and not room.channels.get(channel, false):
				room.unlock_key_channel(channel)
			latched = true
			room.toggle_phases["gate:" + str(get_meta("iid"))] = 1
		latched = latched or bool(room.toggle_phases.get("gate:" + str(get_meta("iid")), 0))
		if crate_gate and channel.begins_with("perm_"):
			if latched and not room.channels.get(channel, false):
				room.unlock_key_channel(channel)
			latched = latched or bool(room.channels.get(channel, false))
	if latched and progress == 0.0 and not requested:
		progress = 1.0
		pearl.queue_redraw()
		position = get_meta("origin") + travel
	hold_left = float(fields.get("hold_seconds", 0.0)) if requested else maxf(0.0, hold_left - dt)
	var opening := requested or latched or hold_left > 0.0
	var speed := float(fields.get("open_speed", 160.0))
	if not opening:
		speed = float(fields.get("return_speed", 18.0 if fields.get("slow_return", true) else speed))
	var next := move_toward(progress, float(int(opening)), dt * speed / maxf(travel.length(), 1.0))
	if next == progress:
		return
	var destination: Vector2 = get_meta("origin") + travel * next
	var size: Vector2 = get_meta("size")
	var bounds := Rect2(destination - size * 0.5, size).grow(-0.5)
	for crate in room.by_kind.get("Crate", []):
		if bounds.intersects(room._box_bounds(crate)):
			return
	var crushed: bool = hero.check_moving_crush(Rect2(position - size * 0.5, size), destination - position)
	if not crushed and not opening and bounds.intersects(hero.body_rect()):
		return
	if (progress > 0.05) != (next > 0.05):
		pearl.queue_redraw()
	progress = next
	position = destination

func _draw() -> void:
	const Art := preload("res://scripts/mechanism_art.gd")
	var size: Vector2 = get_meta("size")
	var horizontal := size.x > size.y
	var extent := Vector2i((Vector2(size.y, size.x) if horizontal else size).round()).maxi(1)
	if horizontal:
		draw_set_transform(Vector2.ZERO, PI * 0.5)
	draw_texture(valve if valve else Art.gate(extent), (-Vector2(extent) * 0.5).round())
	draw_set_transform(Vector2.ZERO)

func _draw_pearl() -> void:
	var size: Vector2 = get_meta("size")
	var radius := clampi(roundi(minf(size.x, size.y) / 2) - 2, 1, 2)
	preload("res://scripts/mechanism_art.gd").lock_pearl(pearl, progress > 0.05, radius)
