extends AnimatableBody2D
## Tiled rectangle is the resting body. Travel is relative to its authored center.
## The room factory supplies the collision shape, origin, size and fields.
var room: Node2D
var hero: Node2D
var fields: Dictionary
var travel := Vector2.ZERO
var progress := 0.0
var destination_phase := 0.0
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
	if f.has("move_axis"):
		gate.travel = Vector2(_size.x,0) if f.move_axis == "horizontal" else Vector2(0,_size.y)
		gate.progress = 1.0 if f.get("initial_state","A") == "B" else 0.0
		gate.destination_phase = gate.progress
	gate.required = str(f.get("required_channels", f.get("channel", ""))).split(",", false)
	gate.sync_to_physics = false
	return gate

func _ready() -> void:
	z_index = 2
	_bind_controls.call_deferred()
	if fields.has("move_axis"):
		position = get_meta("origin") + travel * progress
		process_physics_priority = -3
	# 只有门心发光，整个骨瓣和轨道都接受周围灯光。
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	if fields.has("move_axis"):
		material = unlit
	pearl = Node2D.new()
	pearl.material = unlit
	pearl.draw.connect(_draw_pearl)
	add_child(pearl)
	if fields.get("wind_baffle", false):
		add_to_group("wind_baffle")

func _bind_controls() -> void:
	if is_inside_tree() and not fields.get("crate_plates", false):
		preload("res://scripts/switch_link_fx.gd").bind_controls(room, self, true)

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
			if room._box_on_plate(crate, pad, true):
				count += 1
				break
	return count

func accent() -> Color:
	return Color(fields.get("signal_color","#35e6f5"))

func can_depart() -> bool:
	return progress == destination_phase and (not fields.has("fan_off_required") or not room.toggle_phases.get(fields.fan_off_required,0))

func depart() -> void:
	destination_phase = 1.0 - progress
	if has_meta("dock_trace"):
		get_meta("dock_trace").signal_start()
	queue_redraw()

func _step_dock(dt: float) -> void:
	if progress == destination_phase:
		return
	var next := move_toward(progress,destination_phase,dt/float(fields.get("move_duration",0.5)))
	if is_equal_approx(next,destination_phase):
		next = destination_phase
	var dest: Vector2 = get_meta("origin") + travel * next
	var delta := dest - position
	var size: Vector2 = get_meta("size")
	var body := Rect2(position-size*0.5,size)
	var swept := body.merge(Rect2(dest-size*0.5,size)).grow(-0.01)
	# A blocked route rolls back. Never push a swimmer or crush a rider.
	var blocked := false
	for wall: Rect2 in room.grid.solids:
		if swept.intersects(wall):
			blocked = true
			break
	for other in room.by_kind.get("Crate",[]) + room.by_kind.get("Act3WindJelly",[]) + room.by_kind.get("GlassWall",[]):
		var extent: Vector2 = other.get_meta("size")
		if swept.intersects(Rect2(other.position-extent*0.5,extent)):
			blocked = true
	var hull: Rect2 = hero.body_rect()
	var riding := absf(hull.end.y-body.position.y) < 1.0 and hull.end.x > body.position.x and hull.position.x < body.end.x
	if riding and delta.y <= 0:
		var hit := KinematicCollision2D.new()
		if hero.test_move(hero.global_transform,delta,hit) and hit.get_normal().dot(delta) < -0.01:
			blocked = true
	elif not riding and swept.intersects(hull):
		blocked = true
	if blocked:
		destination_phase = 1.0-destination_phase
		queue_redraw()
		return
	progress = next
	position = dest
	queue_redraw()
	if progress == destination_phase:
		room.toggle_phases["dock:" + str(fields.channel)] = int(progress)

func _physics_process(dt: float) -> void:
	if fields.has("move_axis"):
		_step_dock(dt)
		return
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
	if (progress > 0.05) != (next > 0.05) or _shows_vertical_track():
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

	if fields.has("move_axis"):
		var edge := (-size*0.5).round()
		draw_rect(Rect2(edge,size),Color(accent(),0.27))
		for y in range(2,int(size.y),5):
			for x in range(0,int(size.x),10):
				draw_rect(Rect2(edge+Vector2(x,y),Vector2(minf(9,size.x-x),1)),Color(accent(),0.32))
		draw_rect(Rect2(edge,Vector2(size.x,2)),accent())
		draw_rect(Rect2(edge,Vector2(size.x,1)),accent().lightened(.55))
		if progress == destination_phase and fields.get("show_ghost",true):
			var start := edge + travel * (1.0-2.0*progress)
			_draw_ghost(self, start, size)

func _shows_vertical_track() -> bool:
	if fields.get("no_track", false):
		return false
	return fields.get("channel", "") in ["hs_b", "hs_c", "hs_d", "hs_baffle"]

func _draw_ghost(canvas: CanvasItem, start: Vector2, size: Vector2) -> void:
	for axis in [Vector2.RIGHT,Vector2.DOWN]:
		var span: float = axis.dot(size)
		var cross := Vector2(axis.y,axis.x)
		for offset in [0.0,cross.dot(size)-1]:
			for i in range(0,int(span),6):
				canvas.draw_rect(Rect2(start+axis*i+cross*offset,axis*minf(4,span-i)+cross),accent().lightened(.4))

func _draw_pearl() -> void:
	if fields.has("move_axis"):
		return
	if fields.has("signal_color"):
		var s: Vector2 = get_meta("size")
		var color := accent()
		if _shows_vertical_track():
			# 端点跟随地图原点，运动中虚线不能跟着闸门漂移。
			var rest: Vector2 = get_meta("origin") - position - s * 0.5
			var target := rest + travel
			_draw_ghost(pearl, (target if progress < 0.5 else rest).round(), s)
			var gap := absf(travel.y) - s.y
			var top := minf(rest.y, target.y) + s.y
			for y in range(3, int(gap)-1, 6):
				for x in [rest.x, rest.x+s.x-1]:
					pearl.draw_rect(Rect2(Vector2(x,top+y).round(), Vector2(1,2)), Color(color,0.55))
		pearl.draw_rect(Rect2(-s/2,s),Color(color,.6),false,1)
		for i in 3:
			pearl.draw_rect(Rect2(-3+i,-1-i,7-i*2,3+i*2),color)
		pearl.draw_rect(Rect2(-1,-1,2,2),color.lightened(.7))
		return
	var size: Vector2 = get_meta("size")
	var radius := clampi(roundi(minf(size.x, size.y) / 2) - 2, 1, 2)
	preload("res://scripts/mechanism_art.gd").lock_pearl(pearl, progress > 0.05, radius)
