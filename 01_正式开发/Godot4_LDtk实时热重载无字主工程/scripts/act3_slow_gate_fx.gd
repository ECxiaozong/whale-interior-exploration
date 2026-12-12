extends AnimatableBody2D
## Tiled rectangle is the resting body. Travel is relative to its authored center.
## The room factory supplies the collision shape, origin, size and fields.
var room: Node2D
var hero: Node2D
var fields: Dictionary
var travel := Vector2.ZERO
var progress := 0.0
var hold_left := 0.0
var latched := false
var required := PackedStringArray()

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
	if fields.get("crate_plates", false):
		# A player standing on the second plate cannot stand in for its crate.
		for channel in required:
			var weighted := false
			for plate in room.by_kind.get("Plate", []):
				if plate.get_meta("fields").channel != channel:
					continue
				var plate_size: Vector2 = plate.get_meta("size")
				var pad := Rect2(plate.position - plate_size * 0.5, plate_size)
				for crate in room.by_kind.get("Crate", []):
					if pad.intersects(room._box_bounds(crate)):
						weighted = true
			if not weighted:
				return false
		return not required.is_empty()
	for channel in required:
		if not _active(channel.strip_edges()):
			return false
	return not required.is_empty()

func _physics_process(dt: float) -> void:
	var requested := _requested()
	# 暗廊尾扣完成后连同两扇缓归门一起放行。
	var channel: String = fields.get("channel", "")
	if channel in ["hs_b", "hs_c", "hs_d"]:
		if channel == "hs_d" and requested and not latched:
			room.unlock_key_channel("perm_hidden_fans")
		if room.channels.get("perm_hidden_fans", false):
			latched = true
	if requested and fields.get("latch", false):
		latched = true
		# Toggle phases already participate in the room's leave/return snapshot.
		room.toggle_phases["gate:" + str(get_meta("iid"))] = 1
	latched = latched or bool(room.toggle_phases.get("gate:" + str(get_meta("iid")), 0))
	if latched and progress == 0.0 and not requested:
		progress = 1.0
		position = get_meta("origin") + travel
		queue_redraw()
	hold_left = float(fields.get("hold_seconds", 0.0)) if requested else maxf(0.0, hold_left - dt)
	var opening := requested or latched or hold_left > 0.0
	var speed := float(fields.get("open_speed", 160.0))
	if not opening:
		speed = float(fields.get("return_speed", 18.0 if fields.get("slow_return", true) else speed))
	var next := move_toward(progress, float(int(opening)), dt * speed / maxf(travel.length(), 1.0))
	if is_equal_approx(next, progress):
		return
	var destination: Vector2 = get_meta("origin") + travel * next
	var size: Vector2 = get_meta("size")
	var bounds := Rect2(destination - size * 0.5, size).grow(-0.5)
	if not opening and bounds.intersects(hero.body_rect()):
		return
	for crate in room.by_kind.get("Crate", []):
		if bounds.intersects(room._box_bounds(crate)):
			return
	progress = next
	position = destination
	queue_redraw()

func _draw() -> void:
	var size: Vector2 = get_meta("size")
	var corner := (-size * 0.5).round()
	draw_rect(Rect2(corner, size), Color("#24434f"))
	draw_rect(Rect2(corner + Vector2.ONE, size - Vector2(2, 2)), Color("#52666c"))
	for x in range(3, int(size.x) - 2, 7):
		draw_rect(Rect2(corner + Vector2(x, 1), Vector2(2, size.y - 2)), Color("#a6b7a3"))
	for y in range(3, int(size.y) - 2, 8):
		draw_rect(Rect2(corner + Vector2(1, y), Vector2(size.x - 2, 1)), Color("#354854"))
	var lamp := Color("#85eacf") if progress > 0.05 else Color("#eaa466")
	draw_rect(Rect2(Vector2(-2, -2), Vector2(4, 4)), lamp)
