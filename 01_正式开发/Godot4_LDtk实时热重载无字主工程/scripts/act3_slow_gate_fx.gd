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
	# 横闸和竖闸共用一面编织的骨瓣。两侧骨轨落在实际碰撞边缘。
	var horizontal := size.x > size.y
	if horizontal:
		size = Vector2(size.y,size.x)
	var w := roundi(size.x)
	var h := roundi(size.y)
	draw_set_transform(Vector2(h,-w) * 0.5 if horizontal else -size * 0.5,PI * 0.5 if horizontal else 0.0)
	draw_rect(Rect2(0,0,w,h), Color("1a1527"))
	draw_rect(Rect2(2,1,w-4,h-2), Color("553547"))
	for i in range(1,h-1):
		var x := roundi((w-6) * (0.5+0.45*sin(i*minf(0.32, 4.0/w))))
		draw_rect(Rect2(2+x,i,2,1), Color("985150"))
		draw_rect(Rect2(w-4-x,i,2,1), Color("b47754"))
	for side in [0,w-4]:
		draw_rect(Rect2(side+1,1,2,h-2),Color("be8872"))
		draw_rect(Rect2(side+2,1,1,h-2),Color("745368"))
		for j in range(2,h-2,9):
			draw_rect(Rect2(side+1,j,2,2), Color("ffdc95"))
	for y in [1,h-4]:
		draw_rect(Rect2(1,y,w-2,3),Color("aa6845"))
		draw_rect(Rect2(2,y,w-4,1),Color("ffdc9f"))
	draw_set_transform(Vector2.ZERO)
	var lamp := Color("8effda") if progress > 0.05 else Color("ffac47")
	# 铜色榫头旁的琥珀芽随闸门移动而转绿。
	for side in [-1,1]:
		draw_rect(Rect2(5*side-1,-1,2,3),Color("cf995d"))
	for y in range(-5,6):
		var radius := 5 - absi(y)
		draw_rect(Rect2(-radius,y,radius*2+1,1), Color("271b32"))
		if radius > 0:
			draw_rect(Rect2(1-radius,y,radius*2-1,1), Color("f1c18b") if radius == 1 else Color("81505c"))
		if radius >= 3:
			draw_rect(Rect2(3-radius,y,radius*2-5,1), lamp)
	draw_rect(Rect2(0,-1,1,2),Color("fff9c2"))
