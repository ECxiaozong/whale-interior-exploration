extends Node2D
## 可选承盘反馈。原点在盘底，光沿岩缝抵达门口时才传递压力。
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const Link := preload("res://scripts/switch_link_fx.gd")
const TRAVEL := 0.32
const GOLD := Color("#ffbb5f")
const MINT := Color("#65f1d4")
var gate: StaticBody2D
var down := false
var elapsed := 0.0
var continuous := false
var after := 0.0
var _half: int
var _path: Array[Vector2i] = []
var _light := PointLight2D.new()

func setup(plate: Area2D, target: StaticBody2D, sustained := false) -> void:
	continuous = sustained
	gate = target
	var size: Vector2 = plate.get_meta("size")
	_half = roundi(size.x * 0.5)
	position.y = size.y * 0.5
	z_index = 4
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	# 底座嵌入岩面，压沉后的盘面与箱底贴合，两端留出状态灯。
	var art := plate.get_node("Art") as Sprite2D
	art.position.y += 5
	art.z_index = 3
	var base := plate.position + position
	var height: float = gate.get_meta("size").y
	var edge := height * (0.5 if base.y >= gate.position.y else -0.5)
	var end := Vector2i((gate.position + Vector2.DOWN * edge - base).round())
	var point := Vector2i(0, 5)
	for corner in [Vector2i(0, 9), Vector2i(end.x, 9), end]:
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
	_light.position = Vector2(0, -8)
	var falling := false
	for box in boxes:
		var offset: Vector2 = box.global_position - global_position
		if box.visible and absf(offset.x) < _half and offset.y < 0 and offset.y >= -96:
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
	var tint := MINT if down else GOLD
	var y := 0 if down else -2
	var rim := roundi(_half * 0.72)
	draw_rect(Rect2(-rim, y, 2 * rim, 1), Color("#57c5bc") if down else Color("#9fabbf"))
	# 两端灯座不抬高，银片单独凸出三像素，受压时收平。
	if not down:
		var pad := maxi(2, roundi(_half * 0.42))
		draw_rect(Rect2(-pad-1, y-2, 2*pad+2, 3), Color("#19283e"))
		draw_rect(Rect2(-pad, y-2, 2*pad, 1), Color("#91aaca"))
		draw_rect(Rect2(-pad+1, y-3, 2*pad-2, 1), Color("#d4e2ee"))
		draw_rect(Rect2(-pad+1, y-1, 2*pad-2, 1), Color("#526985"))
	for side in [-1, 1]:
		var x: int = side * roundi(_half * 0.62)
		draw_rect(Rect2(x-3,y-1,6,4), Color("#132238"))
		draw_rect(Rect2(x-2,y,4,2), tint)
		draw_rect(Rect2(x-1,y,2,1), tint.lightened(0.65))
