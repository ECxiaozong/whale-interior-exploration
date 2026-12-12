extends Node2D
## One room-local circuit per gate. The existing links remain the timing authority.
const GateMode := preload("res://scripts/gate_mode_fx.gd")
const Pulse := preload("res://scripts/switch_link_fx.gd")
const Weight := preload("res://scripts/weight_link_fx.gd")
const IDLE := Color("#274c5c")
const MULTI_IDLE := Color("#518395")
const FLOW := Color("#63f2d6")
const FULL := Color("#efffff")
const SOCKET_RADIUS := 4

# For independent slots, later routes may cross a pixel but cannot reuse an edge.
class SlotGrid extends AStarGrid2D:
	var used_edges := {}

	func edge_key(a: Vector2i, b: Vector2i) -> Vector3i:
		return Vector3i(mini(a.x, b.x), mini(a.y, b.y), int(a.x == b.x))

	func _compute_cost(from: Vector2i, to: Vector2i) -> float:
		return INF if used_edges.has(edge_key(from, to)) else 1.0

	func reserve(path: Array[Vector2i]) -> void:
		for i in range(1, path.size()):
			used_edges[edge_key(path[i-1], path[i])] = true

var gate: StaticBody2D
var plates: Array
var cores: Array[Vector2i] = []
var branches: Array[Array] = []
var trunk: Array[Vector2i] = []
var junction: Vector2i
var progress := PackedFloat32Array()
var pulses := {}
var slots := PackedInt32Array()
var lit := PackedByteArray()
var pockets: Array
var rocks: Array[Rect2]
var buried := {}
var mirror_row: int
var clock := 0.0
var flash_left := 0.0
var was_open := false
var latched := false
var remaining := 1.0

func setup(target: StaticBody2D, inputs: Array, required: int, solids: Array[Rect2], zones: Array, axis: float) -> void:
	gate = target
	plates = inputs.duplicate()
	plates.sort_custom(func(a, b): return a.position.x < b.position.x)
	pockets = zones
	rocks = solids
	mirror_row = roundi(axis)
	z_index = 4
	# 锁座固定在闸门收回的一端。偶数宽灯槽以像素交界为中心，双槽对称排布。
	var size: Vector2 = gate.get_meta("size")
	var inward := Vector2i.RIGHT if size.x > size.y else Vector2i.DOWN
	var across := Vector2i(inward.y, inward.x)
	var inset := maxf(0.0, maxf(size.x, size.y) * 0.5 - SOCKET_RADIUS)
	var anchor := Vector2i((gate.position - Vector2(inward) * inset).round())
	for i in required:
		cores.append(anchor + across * ((2 * i - required + 1) * SOCKET_RADIUS))
	for i in plates.size():
		slots.append(i % required)
	junction = anchor + inward * 8
	if required == 1 and plates.size() > 1:
		for i in 9:
			trunk.append(junction - inward * i)
	progress.resize(plates.size())
	lit.resize(required)
	_route()
	was_open = not gate.visible

func _source(plate: Area2D) -> Vector2i:
	var normal := Vector2.UP if plate.has_meta("mirror_inverted") else Vector2.DOWN
	return Vector2i((plate.position + normal * plate.get_meta("size").y * 0.5).round())

func _route() -> void:
	branches.clear()
	buried.clear()
	var bounds := Rect2i(cores[0], Vector2i.ONE).expand(cores[-1]).expand(junction)
	for plate in plates:
		bounds = bounds.expand(_source(plate))
	var nav := SlotGrid.new() if cores.size() > 1 else AStarGrid2D.new()
	nav.region = bounds.grow(10)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.update()
	nav.fill_weight_scale_region(nav.region, 3.0)
	for rock in rocks:
		var inner := Rect2i(rock).intersection(nav.region)
		if inner.has_area():
			nav.fill_weight_scale_region(inner, 1.0)
	for point in trunk + cores:
		buried[point] = nav.get_point_weight_scale(point) == 1.0
	for point in trunk:
		if point != junction:
			nav.set_point_solid(point)
	for core in cores:
		nav.set_point_solid(core)
	for i in plates.size():
		var end := cores[slots[i]] if trunk.is_empty() else junction
		var start := _source(plates[i])
		nav.set_point_solid(start, false)
		nav.set_point_solid(end, false)
		var path := nav.get_id_path(start, end)
		branches.append(path)
		if nav is SlotGrid:
			(nav as SlotGrid).reserve(path)
		# Expensive occupied pixels allow an isolated crossing where necessary.
		for point in path:
			if not buried.has(point):
				buried[point] = nav.get_point_weight_scale(point) == 1.0
			nav.set_point_weight_scale(point, 100.0)
		nav.set_point_solid(end)

func bind_pulse(plate: Area2D, pulse: Pulse) -> void:
	pulses[plate] = pulse

func tick(dt: float, feedback: bool) -> void:
	clock += dt
	flash_left = maxf(0, flash_left - dt)
	if not gate.visible and not was_open and feedback:
		flash_left = 0.26
	was_open = not gate.visible
	var f: Dictionary = gate.get_meta("fields")
	latched = was_open and gate.get_meta("locks_open", false)
	if f.get("gate_mode") == GateMode.TIMED:
		remaining = float(gate.get_meta("gate_time_left", 0.0)) / float(f.get("gate_seconds", GateMode.DEFAULTS.gate_seconds))
	lit.fill(0)
	var occupied := {}
	for i in plates.size():
		var plate: Area2D = plates[i]
		var value := 1.0 if plate.get_meta("down", false) else 0.0
		var weight := plate.get_node_or_null("WeightLink") as Weight
		if weight != null:
			value = weight.elapsed / Weight.TRAVEL
		elif is_instance_valid(pulses.get(plate)):
			var pulse: Pulse = pulses[plate]
			if not pulse.is_queued_for_deletion():
				value = minf(1, pulse.age / pulse.travel)
		progress[i] = value
		if value > 0:
			occupied[slots[i]] = true
	# N-of-M maps can have spare inputs. Give newly active spares a vacant socket.
	var reroute := false
	for i in plates.size():
		if progress[i] <= 0:
			continue
		var slot := slots[i]
		if cores.size() > 1 and lit[slot] and occupied.size() < cores.size():
			for j in cores.size():
				if not occupied.has(j):
					slots[i] = j
					slot = j
					occupied[j] = true
					reroute = true
					break
		if progress[i] >= 1.0:
			lit[slot] = 1
	if reroute:
		_route()
	queue_redraw()

func _draw() -> void:
	if cores.is_empty():
		return
	var trunk_head := -1.0
	var trunk_strength := 0.0
	var trunk_offset := 0
	var trunk_exposure := 0.0
	for i in branches.size():
		var path := branches[i]
		if path.is_empty():
			continue
		var head := progress[i] * (path.size() + maxi(0, trunk.size() - 1) - 1) if progress[i] > 0 else -1.0
		var strength := Pulse.pocket_exposure(Vector2(path[0]), pockets)
		trunk_exposure = maxf(trunk_exposure, strength)
		_draw_path(path, head, strength, 0)
		var arrival := head - (path.size() - 1)
		if arrival >= 0:
			if arrival > trunk_head:
				trunk_offset = path.size() - 1
				trunk_head = arrival
			trunk_strength = maxf(trunk_strength, strength)
	if not trunk.is_empty():
		_draw_path(trunk, trunk_head, trunk_strength if trunk_head >= 0 else trunk_exposure, trunk_offset)
		_pixel(junction, Vector2i(2, 2), Color(FLOW, trunk_strength) if trunk_head >= 0 else Color(IDLE, trunk_exposure))
	for i in cores.size():
		_draw_socket(cores[i], lit[i] != 0 or was_open)

func _draw_socket(p: Vector2i, powered: bool) -> void:
	# 琥珀空环呼应压板，信号到达后填成发光的海珠。明暗和轮廓都能区分进度。
	var frame := Color("#10192c")
	var counting := was_open and remaining < 1.0
	var rim := Pulse.AMBER if counting else (FLOW if powered else Color("#e8b867"))
	var well := Color("#142139")
	_pixel(p - Vector2i(3, 4), Vector2i(6, 8), frame)
	_pixel(p - Vector2i(4, 3), Vector2i(8, 6), frame)
	_pixel(p - Vector2i(2, 3), Vector2i(4, 6), rim.darkened(0.32))
	_pixel(p - Vector2i(3, 2), Vector2i(6, 4), rim)
	_pixel(p - Vector2i(2, 3), Vector2i(4, 1), rim.lightened(0.35))
	_pixel(p - Vector2i(2, 2), Vector2i(4, 4), FLOW if powered and not counting else well)
	if counting:
		var rows := clampi(ceili(remaining * 4), 1, 4)
		_pixel(p + Vector2i(-2, 2 - rows), Vector2i(4, rows), Pulse.AMBER)
	elif powered:
		_pixel(p - Vector2i.ONE, Vector2i(2, 2), FULL)
		if flash_left > 0:
			_pixel(p - Vector2i(2, 2), Vector2i(4, 4), Color(FULL, flash_left / 0.26))

func _draw_path(path: Array, head: float, strength: float, offset: int) -> void:
	for i in path.size():
		var p: Vector2i = path[i]
		var crossing: bool = mirror_row > 0 and p.y == mirror_row and (
			(i > 0 and path[i-1].y != p.y) or (i+1 < path.size() and path[i+1].y != p.y))
		if not crossing and (i % 2 != 0 if cores.size() == 1 else i % 5 >= 3):
			continue
		var color := Color(MULTI_IDLE if cores.size() > 1 else IDLE, 0.85)
		if latched:
			color.a *= 0.35 + 0.65 * flash_left / 0.26
		elif i <= head:
			var spark := maxf(0, 1.0 - posmod(floori(clock * 60) - i - offset, 24) / 9.0)
			color = color.lerp(FLOW.lerp(Pulse.AMBER, spark), strength * (0.6 + 0.4 * spark))
		if flash_left > 0 and (cores.size() > 1 or head >= 0):
			color = FULL
		if crossing:
			color = color.lerp(FLOW, 0.48)
		color.a *= strength
		_pixel(p, Vector2i(2, 2) if crossing else Vector2i.ONE, color)

func _pixel(p: Vector2i, size: Vector2i, color: Color) -> void:
	color.a *= Pulse.pocket_exposure(Vector2(p), pockets)
	if buried.get(p, false):
		color.a *= 0.72 / 0.85
	draw_rect(Rect2(p, size), color)
