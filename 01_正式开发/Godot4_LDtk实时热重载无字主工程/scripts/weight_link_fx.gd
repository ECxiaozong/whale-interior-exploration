extends Node2D
## 可选承盘反馈。原点在盘底，光沿岩缝抵达门口时才传递压力。
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const Link := preload("res://scripts/switch_link_fx.gd")
const TRAVEL := 0.32
const MINT := Color("#65f1d4")
var gate: StaticBody2D
var down := false
var elapsed := 0.0
var continuous := false
var after := 0.0
var _normal := 1
var _half: int
var _path: Array[Vector2i] = []
var _light := PointLight2D.new()

func setup(plate: Area2D, target: StaticBody2D, sustained := false) -> void:
	continuous = sustained
	gate = target
	var size: Vector2 = plate.get_meta("size")
	_half = roundi(size.x * 0.5)
	_normal = -1 if plate.has_meta("mirror_inverted") else 1
	position.y = size.y * 0.5 * _normal
	z_index = 4
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	var base := plate.position + position
	var height: float = gate.get_meta("size").y
	var edge := height * (0.5 if base.y >= gate.position.y else -0.5)
	var end := Vector2i((gate.position + Vector2.DOWN * edge - base).round())
	var point := Vector2i(0, 3 * _normal)
	for corner in [Vector2i(0, 9 * _normal), Vector2i(end.x, 9 * _normal), end]:
		while point != corner:
			_path.append(point)
			point += (Vector2i(corner) - point).sign()
	_path.append(end)
	_light.texture = Atmosphere.light_texture()
	_light.texture_scale = 1.22
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(_light)

func tick(pressed: bool, dt: float, feedback: bool, boxes: Array) -> bool:
	if not down:
		after = 0.0 if gate.visible else Link.ARRIVAL
	if not feedback:
		after = Link.ARRIVAL
	elif down and elapsed >= TRAVEL:
		after += dt
	down = pressed
	if not down:
		elapsed = 0.0
	elif not feedback or not gate.visible:
		elapsed = TRAVEL
	else:
		elapsed = minf(TRAVEL, elapsed + dt)
	_light.position = Vector2(0, -8 * _normal)
	var falling := false
	for box in boxes:
		var offset: Vector2 = box.global_position - global_position
		if box.visible and absf(offset.x) < _half and offset.y * _normal < 0 and offset.y * _normal >= -96:
			_light.position = offset
			falling = float(box.position.y) > float(box.get_meta("origin").y) + 1 and not down
			break
	_light.color = Color("#aefff0") if down else Color("#ffdbb6")
	_light.energy = (0.72 + 0.65 * (1.0 - elapsed / TRAVEL)) if down else (1.2 if falling else 0.78)
	queue_redraw()
	return down and elapsed >= TRAVEL

func wire_strength() -> float:
	if not down:
		return 0.0
	if continuous:
		return Link.charge(get_parent() as Area2D)
	return maxf(0.0, 1.0 - after / Link.ARRIVAL)

func _draw() -> void:
	var strength := wire_strength()
	var head := floori(elapsed / TRAVEL * (_path.size() - 1))
	for i in _path.size() if strength > 0.0 and not gate.has_meta("plate_wiring") else 0:
		var color := Color("#55465b")
		if down and i <= head:
			color = Color("#58a99c") if i % 8 == 0 else Color("#285764")
			if (elapsed < TRAVEL or after < 0.06) and head - i < 14:
				color = MINT.lerp(Color.WHITE, 1.0 - float(head - i) / 14.0)
			if continuous and elapsed >= TRAVEL:
				var spark := maxf(0.0, 1.0 - posmod(floori(after * 58) - i, 36) / 12.0)
				color = color.lerp(MINT, spark)
		draw_rect(Rect2(Vector2(_path[i]), Vector2.ONE), Color(color, strength))
