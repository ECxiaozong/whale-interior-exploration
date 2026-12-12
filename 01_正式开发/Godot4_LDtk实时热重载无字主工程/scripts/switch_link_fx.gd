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
	var amount := 1.0
	for pocket in zones:
		var rect: Rect2 = pocket.room_rect()
		var distance := at.distance_to(at.clamp(rect.position, rect.end))
		amount = minf(amount, lerpf(pocket.illumination, 1.0, smoothstep(0, 14, distance)))
	return amount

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
