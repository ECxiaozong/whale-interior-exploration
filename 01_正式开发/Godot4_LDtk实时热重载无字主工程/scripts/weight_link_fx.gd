extends Node2D
## 可选承盘反馈。原点在盘底，光沿岩缝抵达门口时才传递压力。
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const Link := preload("res://scripts/switch_link_fx.gd")
const TRAVEL := 0.32
var trace := Link.Trace.new()
var gate: StaticBody2D
var down := false
var elapsed := 0.0
var continuous := false
var after := 0.0
var _normal := 1
var _half: int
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
	trace.route(PackedVector2Array([Vector2.ZERO, Vector2(0, 9 * _normal), Vector2(end.x, 9 * _normal), end]))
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
	if not gate.has_meta("plate_wiring"):
		trace.tick(down or not gate.visible, dt, feedback)
		queue_redraw()
	return down and elapsed >= TRAVEL

func wire_strength() -> float:
	if not down:
		return 0.0
	if continuous:
		return Link.charge(get_parent() as Area2D)
	return maxf(0.0, 1.0 - after / Link.ARRIVAL)

func _draw() -> void:
	# 普通关卡由门端常驻线路统一画，瞬时信号强度仍独立衰减。
	if not gate.has_meta("plate_wiring"):
		trace.paint(self, elapsed + after)
