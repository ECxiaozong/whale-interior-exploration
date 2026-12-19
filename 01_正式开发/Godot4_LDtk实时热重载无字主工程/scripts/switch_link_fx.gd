extends Node2D
## 由房间在开门判定前推进，光点和闸门共享同一物理帧。
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const MINT := Color("#62efd2")
const AMBER := Color("#ffc46b")
const MAX_TRAVEL := 0.28
const ARRIVAL := 0.38
var target: StaticBody2D
var start: Vector2
var destination: Vector2
var held_by: Area2D
var tint: Color
var pockets: Array
var age := 0.0
var flash_source := true
var travel: float
var path := PackedVector2Array()
var _halo: Texture2D

func setup(origin: Vector2, to: StaticBody2D, color: Color, dark_zones: Array) -> void:
	assert(to.get_meta("kind") == "Gate")
	start = origin.round()
	target = to
	tint = color
	pockets = dark_zones
	_route()
	_halo = Atmosphere.light_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 4
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	ink.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = ink

func _route() -> void:
	# 先向下入岩，再横走到门轴。下层门接门楣，同层门接门槛。
	var half_height: float = target.get_meta("size").y * 0.5
	var rail_y := start.y + 12.0
	var below := target.position.y - half_height >= rail_y
	destination = (target.position + Vector2.DOWN * (-half_height if below else half_height)).round()
	if not below:
		rail_y = maxf(rail_y, destination.y + 6.0)
	if start.x == destination.x:
		rail_y = destination.y
	var point := start
	path.append(point)
	for bend: Vector2 in [Vector2(start.x, rail_y), Vector2(destination.x, rail_y), destination]:
		while point != bend:
			point += (bend - point).sign()
			path.append(point)
	travel = clampf((path.size() - 1) / 500.0, 0.16, MAX_TRAVEL)

func sustain(plate: Area2D, feedback: bool) -> void:
	held_by = plate
	if not feedback:
		age = travel + ARRIVAL

static func charge(plate: Area2D) -> float:
	if not plate.get_meta("down", false):
		return 0.0
	var seconds := 0.0 if plate.has_meta("gate_controls_hold") else float(plate.get_meta("fields").get("hold_seconds", 0.0))
	if seconds <= 0:
		return 1.0
	return lerpf(0.16, 1.0, clampf(float(plate.get_meta("hold_left", 0.0)) / seconds, 0, 1))

func advance(dt: float) -> void:
	age += dt
	if is_equal_approx(age, travel):
		age = travel
	# 延时板提前离板时，信号立即送达，不消耗原有通行窗口。
	if held_by != null and charge(held_by) < 1.0:
		age = maxf(age, travel)
	var finished := age >= travel + ARRIVAL if held_by == null else not bool(held_by.get_meta("down", false))
	if not is_instance_valid(target) or finished:
		hide()
		queue_free()
	else:
		queue_redraw()

func exposure(at: Vector2) -> float:
	return pocket_exposure(at, pockets)

static func pocket_exposure(at: Vector2, zones: Array) -> float:
	return Trace.pocket_exposure(at, zones)

func response() -> Color:
	return AMBER if target.visible else MINT

func _bloom(at: Vector2, radius: float, color: Color, strength: float) -> void:
	var extent := Vector2.ONE * radius
	draw_texture_rect(_halo, Rect2(at.round() - extent, extent * 2), false, Color(color, strength))

func _draw() -> void:
	if not is_instance_valid(target):
		return
	var source := exposure(start)
	if held_by != null:
		source *= charge(held_by)
	if source < 0.01:
		return
	var head := minf(1.0, age / travel)
	var fade := clampf(1.0 - (age - travel) / ARRIVAL, 0.0, 1.0)
	if flash_source:
		_bloom(start, 19, tint, source * maxf(0, 0.72 - age * 1.7))
	# 稀疏微光留下短暂的路径，亮点始终沿机关到目标的方向移动。
	var steps := path.size() - 1
	var last := floori(steps * head)
	if held_by != null and age >= travel:
		var stream := response()
		var phase := floori((age - travel) * 58)
		for i in range(0, steps + 1, 2):
			var at := path[i]
			var spark := maxf(0.0, 1.0 - posmod(phase - i, 36) / 12.0)
			draw_rect(Rect2(at, Vector2.ONE), Color(stream, (0.30 + spark * 0.65) * source * exposure(at)))
		_bloom(destination, 12, stream, 0.35 * source * exposure(destination))
		if fade <= 0.0:
			return
	for i in range(0, last, 2):
		var at := path[i]
		draw_rect(Rect2(at, Vector2.ONE), Color(tint, 0.31 * fade * source * exposure(at)))
	if age < travel:
		for i in range(maxi(0, last - 15), last + 1):
			var at := path[i]
			var power := 1.0 - (last - i) / 16.0
			draw_rect(Rect2(at, Vector2.ONE), Color(tint, power * source * exposure(at)))
		var tip := path[last]
		var strength := source * exposure(tip)
		_bloom(tip, 9, tint, 0.59 * strength)
		draw_rect(Rect2(tip - Vector2.ONE, Vector2(2, 2)), Color(tint.lightened(0.65), strength))
	else:
		var at := destination.round()
		var color := response()
		var strength := source * exposure(at) * fade
		_bloom(at, 20, color, strength * 0.78)
		draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), Color(color.lightened(0.65), strength))
		for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var offset: Vector2 = axis * roundf(3 + 6 * (1 - fade))
			draw_rect(Rect2(at + offset, Vector2.ONE), Color(color.lightened(0.3), strength))

# 物理信号仍按 travel 抵达。独立的余波沿同一条线槽行进，锁存后保留流光。
const INK := Color("#09192c")
const IDLE := Color("#78b7c3")
const PEAK := Color("#f4fffa")
const ECHO := 0.52

class Trace:
	static func pocket_exposure(at: Vector2, zones: Array) -> float:
		var amount := 1.0
		for pocket in zones:
			var rect: Rect2 = pocket.room_rect()
			var distance := at.distance_to(at.clamp(rect.position, rect.end))
			amount = minf(amount, lerpf(pocket.illumination, 1.0, smoothstep(0, 14, distance)))
		return amount

	var points := PackedVector2Array()
	var length := 0.0
	var age := -1.0
	var powered := false
	var tone := MINT
	var zones: Array = []

	func route(corners: PackedVector2Array) -> void:
		points = corners
		length = 0
		for i in range(1, points.size()):
			length += points[i-1].distance_to(points[i])

	func duration() -> float:
		return clampf(length / 380.0, 0.68, 1.55)

	func tick(active: bool, dt: float, feedback := true) -> void:
		if not feedback or not active or age > duration() + ECHO:
			age = -1.0
		elif active and not powered:
			age = 0.0
		elif age >= 0:
			age += dt
		powered = active

	func flash() -> float:
		if age < 0:
			return 0.0
		return maxf(0, 1.0 - absf(age - duration()) / ECHO)

	func core(distance: float, clock: float) -> Color:
		var base := IDLE.lerp(tone, 0.22)
		if powered:
			var glint := maxf(0, 1.0 - fposmod(floorf(clock * 54) - distance, 72) / 13.0)
			base = tone.lerp(PEAK, 0.12 + 0.8 * glint)
		return base

	func paint(canvas: Node2D, clock: float) -> void:
		if points.size() < 2:
			return
		var reveal := pocket_exposure(points[0], zones)
		if reveal < 0.01:
			return
		# 先包整条暗边再铺芯，转角也不会断线。暗区按所在位置衰减。
		for i in range(1, points.size()):
			var a := points[i-1]
			var b := points[i]
			var area := Rect2(a.min(b), (b-a).abs() + Vector2.ONE)
			var coat := Color(INK, reveal * 0.92)
			if zones.is_empty():
				canvas.draw_rect(area.grow(1), coat)
				if powered:
					canvas.draw_rect(area.grow(2), Color(tone, 0.13))
			else:
				for j in int(a.distance_to(b)):
					var p := a + (b-a).sign() * j
					canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3,3)), Color(INK, reveal * pocket_exposure(p, zones)))
		var head := length * age / duration()
		var distance := 0
		for i in range(1, points.size()):
			var a := points[i-1]
			var step := (points[i]-a).sign()
			var span := roundi(a.distance_to(points[i]))
			# 直段按色带批量绘制，只有暗袋渐变和光头尾迹需要逐点采样。
			var j := 0
			while j < span:
				var p := a + step * j
				var alpha := reveal if zones.is_empty() else reveal * pocket_exposure(p, zones)
				var col := core(distance, clock)
				var behind := head - distance
				var run := span - j if zones.is_empty() else 1
				if powered:
					var phase := posmod(floori(clock * 54) - distance, 72)
					run = mini(run, 1 if phase < 13 else phase - 12)
				if age >= 0 and behind >= 0:
					if behind < 44:
						run = 1
						var heat := 1.0 - behind / 44.0
						canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), Color(tone, 0.72 * heat * alpha))
						col = tone.lerp(PEAK, heat)
					else:
						run = mini(run, floori(behind) - 43)
				var end := p + step * (run - 1)
				canvas.draw_rect(Rect2(p.min(end), (end-p).abs() + Vector2.ONE), Color(col, alpha))
				j += run
				distance += run
		if age >= 0 and head <= length:
			var left := roundi(head)
			for i in range(1, points.size()):
				var v := points[i] - points[i-1]
				if left <= v.length():
					var tip := points[i-1] + v.sign() * left
					var alpha := reveal * pocket_exposure(tip, zones)
					canvas.draw_rect(Rect2(tip - Vector2(3,3), Vector2(7,7)), Color(tone, 0.36 * alpha))
					canvas.draw_rect(Rect2(tip - Vector2.ONE, Vector2(3,3)), Color(PEAK, alpha))
					break
				left -= roundi(v.length())
		for p in [points[0], points[-1]]:
			var alpha := reveal * pocket_exposure(p, zones)
			canvas.draw_rect(Rect2(p - Vector2(2,2), Vector2(5,5)), Color(INK, alpha))
			canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3,3)), Color(tone, alpha))
			canvas.draw_rect(Rect2(p, Vector2.ONE), Color(PEAK if powered else INK, alpha))

	func frame(canvas: Node2D, center: Vector2, size: Vector2, onset: float) -> void:
		var glow := maxf(onset, flash())
		if points.is_empty() or (glow <= 0 and not powered):
			return
		var alpha := pocket_exposure(center, zones) * pocket_exposure(points[0], zones)
		var rect := Rect2((center - size * 0.5).round(), size.round())
		var c := Color(tone.lerp(PEAK, glow * 0.85), alpha * (0.65 + glow * 0.35))
		for x in [rect.position.x, rect.end.x - 1]:
			for y in [rect.position.y, rect.end.y - 1]:
				var p := Vector2(x,y)
				canvas.draw_rect(Rect2(p - Vector2(3 if x > center.x else 0,0), Vector2(4,1)), c)
				canvas.draw_rect(Rect2(p - Vector2(0,3 if y > center.y else 0), Vector2(1,4)), c)
		if glow > 0:
			canvas.draw_rect(rect, Color(tone, 0.16 * glow * alpha))
			canvas.draw_rect(rect, Color(c, glow * alpha), false, 1)

# 独立于门体和裁剪区，收闸后仍可回看来源。移动门只更新末端。
class ControlTrace extends Node2D:
	var source: Node2D
	var gate: Node2D
	var trace := Trace.new()
	var clock := 0.0
	var moving := false
	var dock := false
	var jelly := false
	var started := false
	var previous_progress := 0.0
	var onset := 0.0
	var rail_y: float
	var socket_offset := 0.0

	func signal_start() -> void:
		trace.age = 0.0
		started = true

	func _on_toggle(_channel: String, _where: Vector2) -> void:
		signal_start()
		# 只隐藏本次拨杆产生的旧光点，仍由房间推进它的开门时钟。
		for pulse in get_parent().gate_links:
			if pulse.target == gate and pulse.start == source.position.round():
				pulse.hide()

	func _physics_process(dt: float) -> void:
		clock += dt
		onset = maxf(0, onset - dt * 2.4)
		var room := get_parent()
		var channel: String = source.channel
		var active := bool(room.channels.get(channel, false))
		var redraw := trace.powered or trace.age >= 0 or not trace.zones.is_empty()
		if moving:
			if dock:
				active = gate.destination_phase > 0
			else:
				active = active or bool(room.toggle_phases.get(channel, 0)) or gate.latched or gate.hold_left > 0
			redraw = redraw or gate.progress != previous_progress
			if started and gate.progress != previous_progress and (not jelly or gate.progress > previous_progress):
				onset = 1.0
				if jelly:
					gate.hero.sound("switch_latch", -7.0)
				started = false
			previous_progress = gate.progress
		else:
			if started and not gate.visible:
				onset = 1.0
				started = false
			# 双用途门被压板解锁时，不能把未拨过的回程杆画成信号源。
			if gate.has_meta("plate_wiring"):
				active = active and (started or trace.powered or trace.age >= 0)
			elif not jelly:
				active = active or not gate.visible
		if trace.age > trace.duration() + ECHO:
			started = false
			trace.age = -1.0
		# 存档恢复只恢复底光，触发脉冲由实际接触或拨杆事件发出。
		trace.powered = active
		if trace.age >= 0:
			trace.age += dt
		if redraw or active:
			_route_control()
			queue_redraw()

	func _route_control() -> void:
		var start := source.position.round() + Vector2.DOWN * (3 if jelly else 7)
		var size: Vector2 = gate.get_meta("size")
		var axis := Vector2.RIGHT if size.x > size.y else Vector2.DOWN
		var end := (gate.position - axis * (maxf(size.x, size.y) * 0.5 - 4 - socket_offset)).round()
		if trace.points.is_empty() or trace.points[-1] != end:
			trace.route(PackedVector2Array([start, Vector2(start.x, rail_y), Vector2(end.x, rail_y), end]))

	func _draw() -> void:
		trace.paint(self, clock)
		trace.frame(self, gate.position, gate.get_meta("size"), onset)

static func bind_controls(room: Node2D, gate: Node2D, moving: bool) -> void:
	var f: Dictionary = gate.get_meta("fields")
	var channels := str(f.get("required_channels", "")).split(",", false)
	for i in channels.size():
		channels[i] = channels[i].strip_edges()
	if not moving or channels.is_empty():
		channels.append(str(f.get("channel", "")))
	for control in room.by_kind.get("ToggleSwitch", []):
		var fields: Dictionary = control.get_meta("fields")
		if control.channel not in channels or fields.get("lever_mode") == "mirror_flip":
			continue
		var wire := ControlTrace.new()
		wire.source = control
		wire.gate = gate
		wire.moving = moving
		wire.dock = moving and f.has("move_axis")
		wire.jelly = fields.get("jelly_sensor", false)
		wire.trace.tone = Color(fields.get("signal_color", f.get("signal_color", MINT)))
		wire.trace.zones = room.by_kind.get("DarkPocket", [])
		wire.rail_y = roundf(lerpf(control.position.y, gate.position.y, 0.42))
		# 上下紧邻的双井盖分开进线，避免一条导线遮住另一条的锁槽。
		for other in room.get_children():
			if other is not ControlTrace:
				continue
			if absf(other.rail_y - wire.rail_y) < 6:
				wire.rail_y = other.rail_y + 6
			if gate.get_meta("size").x > gate.get_meta("size").y and absf(gate.position.x - other.gate.position.x) < 2:
				wire.socket_offset = minf(other.socket_offset + 8, gate.get_meta("size").x - 8)
		wire.z_index = 4
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		wire.material = ink
		wire._route_control()
		room.add_child(wire)
		if not wire.jelly:
			control.toggled.connect(wire._on_toggle)
		else:
			var links: Array = control.get_meta("control_traces", [])
			links.append(wire)
			control.set_meta("control_traces", links)
		if wire.dock:
			gate.set_meta("dock_trace", wire)
