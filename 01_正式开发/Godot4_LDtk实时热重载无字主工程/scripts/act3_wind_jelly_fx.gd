extends CharacterBody2D
## Primary swimming stroke reverses on contact. Only the transverse component
## of a jet drifts the animal between tracks, even when its bell hits a shelf.
const CONTACT_COOLDOWN_MS := 240
const Art := preload("res://scripts/biolum_art.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
# A long wall contact has a visible row of feelers along its whole active span.
class ContactRib extends Node2D:
	var extent: Vector2

	func _draw() -> void:
		var along := Vector2.RIGHT if extent.x >= extent.y else Vector2.DOWN
		var across := Vector2(-along.y, along.x)
		var half := maxi(0, floori(maxf(extent.x, extent.y) * 0.5) - 2)
		var fields: Dictionary = get_parent().get_meta("fields")
		var tone := Color("#a9f2c7") if get_parent().phase == 1 else Color("#497584")
		if fields.has("signal_color"):
			tone = Color(fields.signal_color).lightened(.35 if get_parent().phase else 0.0)
		for offset in range(-half, half + 1, 4):
			draw_rect(Rect2((along * offset).round(), Vector2(2, 2)), tone)
			draw_rect(Rect2((along * (offset + 1) + across * 2).round(), Vector2.ONE), tone)

# 灯座留在井口两岸，闸板收回后仍能读出两个触点的状态。
class TwinLamps extends Node2D:
	var signals: PackedStringArray
	var colors: Array[Color] = []
	var channels: Dictionary
	var span: float
	var mask := -1

	func _process(_dt: float) -> void:
		var next := int(channels.get(signals[0], false)) | (int(channels.get(signals[1], false)) << 1)
		if next != mask:
			mask = next
			queue_redraw()

	func _draw() -> void:
		for i in 2:
			var c := colors[i]
			var lit := (mask & (1 << i)) != 0
			var p := Vector2((-1 if i == 0 else 1) * span, 0).round()
			for y in range(-5, 6):
				var w := 5 - maxi(0, absi(y)-2)
				draw_rect(Rect2(p + Vector2(-w, y), Vector2(2*w+1, 1)), Color("#091625"))
				if absi(y) <= 4:
					draw_rect(Rect2(p + Vector2(1-w, y), Vector2(2*w-1, 1)), c if lit else c.darkened(.35))
				if absi(y) <= 3:
					draw_rect(Rect2(p + Vector2(2-w, y), Vector2(2*w-3, 1)), c.lightened(.42) if lit else Color("#132031"))
			if lit:
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 3)), Color("#fffde1"))
				draw_rect(Rect2(p - Vector2(1, 8), Vector2(3, 2)), c)
				draw_rect(Rect2(p - Vector2(7, 7), Vector2(15, 15)), Color(c, .16))

class ContactArc extends Node2D:
	var swimmer: Node2D
	var tone: Color
	var age := 0.0

	func _process(dt: float) -> void:
		age += dt
		if age >= 0.32:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(swimmer):
			return
		var start := to_local(swimmer.global_position).round()
		var bend := start.direction_to(Vector2.ZERO).orthogonal()
		var jitter := 1 if int(age * 25) % 2 else -1
		var arc := PackedVector2Array([start, (start * 0.7 + bend * 4 * jitter).round(),
			(start * 0.35 - bend * 3 * jitter).round(), Vector2.ZERO])
		var fade := 1.0 - smoothstep(0.18, 0.32, age)
		for width in [3, 1]:
			for i in range(1, arc.size()):
				_stroke(arc[i-1], arc[i], width, Color(tone if width == 3 else Color.WHITE, fade))
		for i in 6:
			var ray := Vector2.RIGHT.rotated(i * TAU / 6)
			_stroke((ray * 4).round(), (ray * (10 + age * 16)).round(), 2, Color(tone, fade))

	func _stroke(a: Vector2, b: Vector2, width: int, color: Color) -> void:
		var delta := (b-a).abs()
		var count := maxi(1, roundi(maxf(delta.x, delta.y)))
		for i in count + 1:
			var p := a.lerp(b, float(i) / count).round()
			draw_rect(Rect2(p - Vector2.ONE * floorf(width * 0.5), Vector2.ONE * width), color)

class Shoal extends Node2D:
	var age := 0.0

	func _process(delta: float) -> void:
		age += delta
		queue_redraw()

	func _draw() -> void:
		for i in 9:
			var phase := age * (0.3 + i%3*0.07) + i*1.7
			var p := Vector2(374+sin(phase)*42, 193+i%4*12+sin(phase*2)*2).round()
			var tail := -1 if cos(phase)>0 else 3
			draw_rect(Rect2(p, Vector2(3,1)), Color("#649894"))
			draw_rect(Rect2(p+Vector2(tail,-1), Vector2(1,2)), Color("#496e80"))

var room: Node2D
var hero: Node2D
var horizontal := false
var vx_dir := 1
var vy_dir := -1
var swim_speed := 48.0
var contacts: Dictionary = {}
var rebound_channels := {}
var stroke_time := 0.0
var frame := 0

static func configure(_pos: Vector2, _size: Vector2, f: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	var jelly := new()
	jelly.room = owner_room
	jelly.hero = player
	jelly.horizontal = f.get("axis", "y") == "x"
	jelly.swim_speed = maxf(1.0, float(f.get("speed", 48.0)))
	jelly.vx_dir = -1 if int(f.get("dir_x", 1)) < 0 else 1
	jelly.vy_dir = 1 if int(f.get("dir_y", -1)) > 0 else -1
	return jelly

func _ready() -> void:
	collision_layer = 16
	collision_mask = 1
	add_collision_exception_with(hero as PhysicsBody2D)
	hero.add_collision_exception_with(self)
	add_to_group("bone_box") # Existing pressure plates accept this moving weight.
	z_index = 2
	var light := PointLight2D.new()
	light.texture = Atmosphere.light_texture()
	light.texture_scale = 0.7
	light.color = Color("#82ecda")
	light.energy = 0.42
	add_child(light)
	if get_meta("fields").get("aquarium",false):
		var fish := Shoal.new()
		room.add_child.call_deferred(fish)
		fish.z_index = 1
	_bind_wind_controls.call_deferred()

# 祭坛只记录解锁的门。仅当门完全依赖指定输入时，才能从门反推巡航触点。
func _saved_contact(channel: String) -> bool:
	for gate in room.by_kind.get("Gate", []):
		var fields: Dictionary = gate.get_meta("fields")
		if int(fields.get("requires_plates", 0)) != 0 or not room.channels.get(fields.channel, false):
			continue
		for id in str(fields.get("required_channels", "")).split(",", false):
			if id.strip_edges() == channel:
				return true
	return false

func _bind_wind_controls() -> void:
	for switch in room.by_kind.get("ToggleSwitch", []):
		var f: Dictionary = switch.get_meta("fields")
		if f.get("jelly_sensor", false) and not switch.has_node("ContactRib"):
			var rib := ContactRib.new()
			rib.extent = _rib_extent(switch, f)
			rib.name = "ContactRib"
			rib.z_index = -1
			switch.add_child(rib)
			if f.has("patrol_id") and (room.toggle_phases.get(f.channel, 0) or _saved_contact(f.channel)):
				room.toggle_phases[f.channel] = 1
				room.channels[f.channel] = true
				switch.set_phase(1)
			if f.has("signal_color"):
				var paint := CanvasItemMaterial.new()
				paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				switch.material = paint
				rib.material = paint
		if f.has("wind_channel") and not switch.has_meta("wind_command_bound"):
			# Directional controls set a shared fan phase. Route this signal once,
			# instead of also toggling a second unrelated phase on each press.
			var toggle_handler := Callable(room, "_on_toggle_switch")
			if switch.toggled.is_connected(toggle_handler):
				switch.toggled.disconnect(toggle_handler)
			switch.toggled.connect(_command_wind.bind(str(f.wind_channel), int(f.wind_phase)))
			switch.set_meta("wind_command_bound", true)
			switch.set_phase(int(int(room.toggle_phases.get(f.wind_channel, 0)) == int(f.wind_phase)))

	_bind_gate_lamps()

func _bind_gate_lamps() -> void:
	var palette := {}
	for switch in room.by_kind.get("ToggleSwitch", []):
		var f: Dictionary = switch.get_meta("fields")
		if f.get("jelly_sensor", false) and f.has("patrol_id"):
			palette[f.channel] = Color(f.get("signal_color", "#a9f2c7"))
	if palette.size() < 2:
		return
	for gate in room.by_kind.get("Gate", []):
		var fields: Dictionary = gate.get_meta("fields")
		var inputs := str(fields.get("required_channels", "")).split(",", false)
		if gate.has_meta("twin_lamps") or inputs.size() != 2 or int(fields.get("requires_plates", 0)) != 0:
			continue
		for i in 2:
			inputs[i] = inputs[i].strip_edges()
		if not palette.has_all(inputs) or inputs[0] == inputs[1]:
			continue
		var lamps := TwinLamps.new()
		lamps.signals = inputs
		lamps.channels = room.channels
		lamps.colors.assign([palette[inputs[0]], palette[inputs[1]]])
		var size: Vector2 = gate.get_meta("size")
		lamps.span = size.x * .5 + 6
		lamps.position = gate.position + Vector2(0, 6 - size.y * .5)
		lamps.z_index = 5
		var paint := CanvasItemMaterial.new()
		paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		lamps.material = paint
		gate.set_meta("twin_lamps", lamps)
		room.add_child(lamps)

func _command_wind(_switch_channel: String, at: Vector2, channel: String, phase: int) -> void:
	if int(room.toggle_phases.get(channel, 0)) != phase:
		room._on_toggle_switch(channel, at)
	for switch in room.by_kind.get("ToggleSwitch", []):
		var f: Dictionary = switch.get_meta("fields")
		if f.get("wind_channel", "") == channel:
			switch.set_phase(int(phase == int(f.wind_phase)))

func _wind() -> Vector2:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var flow := Vector2.ZERO
	for hit in get_world_2d().direct_space_state.intersect_point(query):
		var area := hit.collider as Area2D
		if area == null or not area.is_in_group("wind"):
			continue
		var wind: Vector2 = area.get_meta("wind_velocity", Vector2.ZERO)
		if area.has_method("reaches") and area.clipped:
			if area.reaches(global_position):
				flow += wind * 16.0
			continue
		if wind == Vector2.ZERO:
			continue
		# A shutter occludes the part of this jet downstream of its blade.
		var shape := area.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if shape == null:
			for child in area.get_children():
				if child is CollisionShape2D:
					shape = child
					break
		var inlet := area.global_position
		if shape != null and shape.shape is RectangleShape2D:
			var rect := shape.shape as RectangleShape2D
			inlet = shape.global_position - wind.normalized() * rect.size * 0.5
		var upstream := global_position + wind.normalized() * (inlet - global_position).dot(wind.normalized())
		var blocked := false
		for gate in room.by_kind.get("Act3SlowGate", []):
			if gate.is_in_group("wind_baffle"):
				var size: Vector2 = gate.get_meta("size")
				var blade := Rect2(gate.global_position - size * 0.5, size)
				var path := Rect2(upstream, global_position - upstream).abs().grow(0.01)
				if blade.intersects(path):
					blocked = true
					break
		if not blocked:
			flow += wind * 16.0
	return flow

func _contact_extent(sensor: Node2D, f: Dictionary) -> Vector2:
	var size: Vector2 = sensor.get_meta("size")
	return Vector2(f.get("sense_width", size.x), f.get("sense_height", size.y))

# 触须条长度只影响外观；判定仍严格使用 _contact_extent。
func _rib_extent(sensor: Node2D, f: Dictionary) -> Vector2:
	var extent := _contact_extent(sensor, f)
	extent.x = float(f.get("rib_width", extent.x))
	extent.y = float(f.get("rib_height", extent.y))
	return extent

func _contact_feedback(sensor: Node2D, f: Dictionary) -> void:
	var arc := ContactArc.new()
	arc.swimmer = self
	arc.tone = Color(f.get("signal_color", "#86f9ef"))
	arc.position = sensor.position
	arc.z_index = 6
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	arc.material = ink
	room.add_child(arc)
	# 普通开关自身发出 toggled。水母专属触点直接写频道，需要单独通知导线。
	if f.get("jelly_sensor", false):
		for wire in sensor.get_meta("control_traces", []):
			wire.signal_start()
	var now := Time.get_ticks_msec()
	if now >= int(sensor.get_meta("zap_ready_ms", 0)):
		hero.sound("jelly_contact_zap")
		sensor.set_meta("zap_ready_ms", now + CONTACT_COOLDOWN_MS)

func _sense() -> void:
	var size: Vector2 = get_meta("size")
	var hull := Rect2(global_position - size * 0.5, size)
	var next: Dictionary = {}
	for kind in ["Plate", "ToggleSwitch"]:
		for sensor in room.by_kind.get(kind, []):
			var f: Dictionary = sensor.get_meta("fields")
			if f.has("patrol_id") and f.patrol_id != get_meta("fields").get("patrol_id",""):
				continue
			var extent := _contact_extent(sensor, f)
			if not hull.intersects(Rect2(sensor.global_position - extent * 0.5, extent)):
				continue
			var channel := str(f.channel)
			if f.has("after_rebound"):
				var shutter := str(f.after_rebound)
				if not rebound_channels.has(shutter) or not room.toggle_phases.get(shutter, 0):
					continue
			if f.has("stroke_dir") and int(f.stroke_dir) != (vx_dir if horizontal else vy_dir):
				continue
			next[channel] = true
			if contacts.has(channel) or kind != "ToggleSwitch":
				continue
			if not f.get("jelly_sensor", false) and sensor.trigger_switch(false):
				_contact_feedback(sensor, f)
	var previous := contacts
	contacts = next
	for sensor in room.by_kind.get("ToggleSwitch", []):
		var f: Dictionary = sensor.get_meta("fields")
		if not f.get("jelly_sensor", false) or previous.has(f.channel) == next.has(f.channel):
			continue
		if f.has("patrol_id") and room.channels.get(f.channel,false):
			continue
		var pressed := false
		for swimmer in room.by_kind.get("Act3WindJelly", []):
			if swimmer.contacts.has(f.channel):
				pressed = true
				break
		if pressed:
			if next.has(f.channel) and not room.channels.get(f.channel, false):
				_contact_feedback(sensor, f)
			room.channels[f.channel] = true
			if f.has("patrol_id"):
				room.toggle_phases[f.channel] = 1
		else:
			room.channels.erase(f.channel)
		sensor.set_phase(int(pressed))
		if sensor.has_node("ContactRib"):
			sensor.get_node("ContactRib").queue_redraw()

func _physics_process(dt: float) -> void:
	var wind := _wind()
	var stroke := Vector2.RIGHT * vx_dir if horizontal else Vector2.DOWN * vy_dir
	var transverse := Vector2.DOWN * wind.y if horizontal else Vector2.RIGHT * wind.x
	var patrol: bool = get_meta("fields").has("patrol_id")
	# Resume the original stroke immediately on reaching a wall, even in a live jet.
	var drifting := patrol and not transverse.is_zero_approx() and move_and_collide(transverse * dt) == null
	var hit := move_and_collide(stroke * swim_speed * dt) if not drifting else null
	if horizontal and get_meta("fields").get("aquarium",false) and position.x < 277 and vx_dir < 0:
		vx_dir = 1
	elif hit != null:
		if horizontal:
			vx_dir *= -1
		else:
			if vy_dir > 0 and hit.get_normal().y < -0.9 and not (hit.get_collider() is AnimatableBody2D):
				rebound_channels.clear()
				for gate in room.by_kind.get("Act3SlowGate", []):
					if gate.is_in_group("wind_baffle") and gate.progress >= 0.99:
						rebound_channels[str(gate.fields.channel)] = true
			vy_dir *= -1
	if not patrol and not transverse.is_zero_approx():
		move_and_collide(transverse * dt)
	_sense()
	stroke_time += dt
	var next_frame := int(stroke_time * 3.0) % 2
	if next_frame != frame:
		frame = next_frame
		queue_redraw()

func _draw() -> void:
	draw_texture(Art.jelly_texture(frame), Vector2(-8, -8))
