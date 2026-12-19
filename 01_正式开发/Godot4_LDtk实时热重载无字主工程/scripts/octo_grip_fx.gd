extends Node2D
## 跟随实际碰撞体，抓取和随炮飞行共用同一对触腕。
const MINT := Color("#74ffe8")
const GOLD := Color("#ffe49a")
const INK := Color("#0a1020")
const TEAL := Color("#26777f")
const IVORY := Color("#fff6d6")
const CORAL := Color("#ff927e")
@onready var room = get_parent()
@onready var hero = room.player
var floor_marks: Node2D
var wind_bays: Array[Rect2] = []
var clock := 0.0
var flow := 0.0

func _ready() -> void:
	name = "OctoGripFX"
	z_index = 4
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	if room.settings.get("dry_horizontal_wind", false):
		for zone in room.grid.get_children():
			if not zone.is_in_group("wind") or is_zero_approx(zone.get_meta("wind_velocity").x):
				continue
			for shape in zone.get_children():
				if shape is CollisionShape2D and shape.shape is RectangleShape2D:
					var size: Vector2 = shape.shape.size
					wind_bays.append(Rect2(zone.position-size*0.5, size))
		if not wind_bays.is_empty():
			floor_marks = Node2D.new()
			floor_marks.z_as_relative = false
			floor_marks.z_index = 2
			floor_marks.use_parent_material = true
			floor_marks.draw.connect(_carve_floor)
			add_child(floor_marks)
	hide()

func _carve_floor() -> void:
	for bay in wind_bays:
		var y := roundi(bay.end.y)
		for x in range(roundi(bay.position.x)+8, roundi(bay.end.x), 16):
			var cell: Vector2i = room.grid.terrain.local_to_map(Vector2(x,y)-room.grid.terrain.position)
			if not room.grid._is_same_kind_at(cell.x, cell.y, 1):
				continue
			floor_marks.draw_rect(Rect2(x-4, y+1, 9, 2), INK)
			floor_marks.draw_rect(Rect2(x-2, y+2, 5, 3), INK)
			floor_marks.draw_rect(Rect2(x-2, y+3, 5, 1), TEAL)
			for side: int in [-1, 1]:
				floor_marks.draw_rect(Rect2(x+side*3, y+1, 1, 1), Color(MINT, 0.69))
				floor_marks.draw_rect(Rect2(x+side*2, y+2, 1, 1), TEAL)
			floor_marks.draw_rect(Rect2(x, y+3, 1, 1), GOLD)

func _near_wind() -> bool:
	if not hero.is_on_floor() or not hero._floor_grippable():
		return false
	var feet: Vector2 = to_local(hero.body_rect().get_center())
	for bay in wind_bays:
		if bay.grow_individual(64, 0, 64, 4).has_point(feet):
			return true
	return false

func _crate() -> PhysicsBody2D:
	var body: PhysicsBody2D = hero._carry_box if is_instance_valid(hero._carry_box) else hero._grip
	return body if is_instance_valid(body) and body.get_meta("kind", "") == "Crate" else null

func _physics_process(dt: float) -> void:
	if not is_instance_valid(hero):
		hide()
		return
	if floor_marks:
		floor_marks.visible = _near_wind()
	visible = hero.visible and (hero.wind_anchored or room.by_kind.has("Crate") or (floor_marks and floor_marks.visible))
	if visible:
		if hero.wind_anchored:
			flow = signf(float(hero._wind_at_body().x))
		clock += dt
		queue_redraw()

func _pixel(p: Vector2, w: int, h: int, tint: Color) -> void:
	draw_rect(Rect2(p.round(), Vector2(w, h)), tint)

func _corner(p: Vector2, sx: int, sy: int, held: bool) -> void:
	# 坐标以箱体外角为起点，两条扣边朝内收，留出中央的鲸椎纹。
	var length := 6 if held else 5
	var width := 4 if held else 3
	var dx := 1 if sx < 0 else -1
	var dy := 1 if sy < 0 else -1
	var a := p+Vector2(1-length if sx > 0 else 0, 1-width if sy > 0 else 0)
	var b := p+Vector2(1-width if sx > 0 else 0, 1-length if sy > 0 else 0)
	var tint := MINT if held else Color("#ba996a")
	_pixel(a, length, width, INK)
	_pixel(b, width, length, INK)
	_pixel(a+Vector2.ONE, length-2, width-2, tint)
	_pixel(b+Vector2.ONE, width-2, length-2, tint)
	_pixel(p+Vector2(dx,dy), 1, 1, IVORY)
	if held:
		_pixel(p+Vector2(dx*2,dy*2), 1, 1, GOLD)
		_pixel(p+Vector2(dx*3,dy*2), 1, 1, TEAL)
		_pixel(p+Vector2(dx*2,dy*3), 1, 1, TEAL)

func _arm_point(start: Vector2, end: Vector2, outward: Vector2, t: float) -> Vector2:
	var bulge := sin(t * PI) * (3.0 + 1.3 * sin(clock * 9.0 + t * PI))
	return start.lerp(end, t) + outward * bulge

func _sucker(p: Vector2) -> void:
	_pixel(p-Vector2(2,1), 5, 3, INK)
	_pixel(p-Vector2(1,2), 3, 5, INK)
	_pixel(p-Vector2.ONE, 3, 3, TEAL)
	_pixel(p-Vector2.ONE, 3, 1, MINT)
	_pixel(p-Vector2(1,0), 1, 2, MINT)
	_pixel(p, 1, 1, INK)
	_pixel(p-Vector2.ONE, 1, 1, IVORY)

func _draw() -> void:
	if not is_instance_valid(hero):
		return
	var box := _crate()
	for crate in room.by_kind.get("Crate", []):
		if not is_instance_valid(crate) or not crate.visible or crate == box:
			continue
		var size: Vector2 = crate.get_meta("size")
		var origin := (to_local(crate.global_position) - size*0.5).round()
		for sx: int in [-1, 1]:
			for sy: int in [-1, 1]:
				var corner := origin + Vector2(size.x-1 if sx > 0 else 0, size.y-1 if sy > 0 else 0)
				_corner(corner, sx, sy, false)
	var hull: Rect2 = hero.body_rect()
	var center := to_local(hull.get_center()).round()
	if hero.wind_anchored:
		var foot: Vector2 = center - hero.up_direction * roundf(hull.size.y * 0.5)
		for i in range(-1, 2):
			var pad := foot + Vector2(i * 5, -2)
			_pixel(pad-Vector2(3,1), 7, 5, Color(MINT, 0.18))
			_pixel(pad-Vector2(1,2), 3, 4, INK)
			_pixel(pad-Vector2(2,0), 5, 3, INK)
			_pixel(pad-Vector2(1,1), 3, 2, TEAL)
			_pixel(pad-Vector2(1,0), 3, 1, MINT)
			_pixel(pad-Vector2(2,-1), 5, 1, TEAL)
			_pixel(pad-Vector2(1,1), 1, 1, IVORY)
			_pixel(pad+Vector2(0,1), 1, 1, INK)
		for i in 7:
			var t := fposmod(clock * 3.0 + i * 0.43, 1.0)
			var p := center + Vector2(flow * (7 + t * 15), i * 3 - 11 - t * 3)
			_pixel(p, 1 + roundi(3 * t), 1, Color(GOLD if i % 3 == 0 else MINT, 1.0 - t))
	if box == null:
		return
	var c := to_local(box.global_position).round()
	var half: Vector2 = (Vector2(box.get_meta("size")) * 0.5).round()
	for sx: int in [-1,1]:
		for sy: int in [-1,1]:
			var corner := c-half+Vector2(half.x*2-1 if sx > 0 else 0, half.y*2-1 if sy > 0 else 0)
			_corner(corner, sx, sy, true)
	var d := center - c
	var normal := Vector2(signf(d.x), 0) if absf(d.x) > absf(d.y) else Vector2(0, signf(d.y))
	var tangent := normal.orthogonal()
	for side: int in [-1, 1]:
		var start := center + tangent * side * 3.0 - normal * 4.0
		var end := c + normal * half + tangent * side * 4.0
		var steps := maxi(6, ceili(start.distance_to(end) * 1.6))
		for layer in 2:
			for i in range(steps + 1):
				var p := _arm_point(start, end, tangent*side, float(i)/steps)
				if layer == 0:
					_pixel(p - Vector2(2, 2), 5, 5, INK)
				else:
					_pixel(p - Vector2.ONE, 3, 3, TEAL)
					_pixel(p - Vector2.ONE, 2, 2, MINT)
					_pixel(p - Vector2.ONE, 1, 1, IVORY)
		# 触腕画完再嵌吸盘，避免后画的弧段擦掉珠沿。
		for i in range(3, steps-3, 9):
			var bead := _arm_point(start, end, tangent*side, float(i)/steps)
			_sucker(bead - tangent*side*1.5)
		_sucker(end)
	if hero._carry_box != null:
		var tail: Vector2 = -hero.velocity.normalized()
		for i in 10:
			var t := fposmod(clock * 3.5 + i * 0.31, 1.0)
			var p := c + Vector2.from_angle(TAU * i / 10.0) * (half + Vector2.ONE * 2) + tail * t * 15
			_pixel(p, 2, 1, Color(CORAL if i % 2 else MINT, 1.0 - t))
	elif hero.is_on_floor():
		var pull := signf(d.x) if absf(d.x) > 1 else -float(hero.facing)
		for i in range(-3, 4):
			var p := center + Vector2(pull * (15 - absi(i) + sin(clock * 7)), i)
			_pixel(p - Vector2.ONE, 4, 3, INK)
		for i in range(-3, 4):
			_pixel(center + Vector2(pull * (15 - absi(i) + sin(clock * 7)), i), 2, 1, GOLD)
