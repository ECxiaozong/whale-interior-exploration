extends Node2D
const ROTOR := preload("res://scenes/lung_abc_rotor.tscn")
const DIR := [Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]
const TINT := [Color("#E58A80"),Color("#E2BF70"),Color("#78C59D"),Color("#7FAEE2"),Color("#B99ADE")]
const ORDER := [5,1,3]
var room: Node2D
var hero: Node2D
var zone: String
var rotors := {}
var levers := {}
var fans := {}
var murals: Array[Rect2] = []
var fog := []
var active := ""
var lit := []
var solved := false
var held := 0.0
var clock := 0.0
var coverage := {}
var fan_speed := {}
var beams := {}

func setup(owner_room: Node2D, player: Node2D, room_zone: String) -> void:
	room = owner_room
	hero = player
	zone = room_zone
	z_index = 8
	for marker in room.by_kind.get("DesignNote", []):
		var f: Dictionary = marker.get_meta("fields")
		var size: Vector2 = marker.get_meta("size")
		match f.get("abc_role",""):
			"rotor":
				var rotor = ROTOR.instantiate()
				rotor.position = marker.position
				rotor.direction = int(f.direction_index)
				rotor.tint = TINT["ABCDE".find(str(f.abc_id))]
				add_child(rotor)
				rotor.get_node("FixedPivot/RotatingPlatform").rotation = rotor.direction * PI / 4.0
				rotors[f.abc_id] = rotor
			"lever": levers[f.abc_id] = marker.position
			"fan": fans[int(f.index)] = marker.position
			"mural": murals.append(Rect2(marker.position-size*.5,size))
			"fog":
				var image := Image.create(int(size.x/4),int(size.y/4),false,Image.FORMAT_RGBA8)
				image.fill(Color("#191622"))
				var pixel_clock := PackedFloat32Array()
				pixel_clock.resize(image.get_width()*image.get_height())
				fog.append({"rect":Rect2(marker.position-size*.5,size), "image":image,"texture":ImageTexture.create_from_image(image),"age":pixel_clock})
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _exit_tree() -> void:
	if not active.is_empty() and is_instance_valid(hero):
		hero.set_physics_process(true)

func handle_control(event: InputEvent) -> bool:
	if levers.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return not active.is_empty()
	if event.physical_keycode == KEY_E:
		if not active.is_empty():
			active = ""
			hero.set_physics_process(true)
		else:
			for id in levers:
				if hero.position.distance_to(levers[id]) <= 25.0 and hero.is_on_floor():
					active = id
					hero.velocity = Vector2.ZERO
					hero.set_physics_process(false)
					break
		return true
	elif not active.is_empty():
		if event.physical_keycode in [KEY_A, KEY_D]:
			rotors[active].turn(-1 if event.physical_keycode == KEY_A else 1)
			hero.sound("plate_press")
		return true
	return false

func hit(candle: Area2D) -> void:
	var id := int(candle.get_meta("fields").abc_index)
	if solved or id in lit:
		return
	if id != ORDER[lit.size()]:
		for item in room.by_kind.PurpleCandle:
			if not item.get_meta("lit",false):
				continue
			item.set_meta("lit",false)
			var glow: Sprite2D = item.get_node("Glow")
			glow.scale *= room.UNLIT_CANDLE_SCALE
			glow.self_modulate = room.GLOW_COLORS.PurpleCandle
			item.get_node("Art").region_rect = room.prop_rect("candle","idle")
			if item.has_node("CandleLight"): item.get_node("CandleLight").queue_free()
		lit.clear()
		return
	room._set_candle_lit(candle)
	hero.sound("shrimp_ignite_candle")
	lit.append(id)
	if lit == ORDER:
		open_gate()

func open_gate() -> void:
	solved = true
	for gate in room.by_kind.get("Gate",[]):
		room.disable(gate)
	hero.sound("gate_open")

func _physics_process(dt: float) -> void:
	clock += dt
	if zone == "C":
		update_grid(dt)
	elif zone == "A":
		update_fog(dt)
	queue_redraw()

func update_grid(dt: float) -> void:
	coverage.clear()
	beams.clear()
	for id in rotors:
		var rotor = rotors[id]
		var start: Vector2 = rotor.position
		var tip := start
		for step in range(1,7):
			var p := start + Vector2(DIR[rotor.direction]) * (32 * step)
			if p.x < 160 or p.x > 352 or p.y < 24 or p.y > 216:
				break
			if rotors.values().any(func(other): return other.position == p):
				break
			tip = p
			for number in fans:
				if fans[number] == p: coverage[number] = true
		beams[id] = tip
	for number in fans:
		fan_speed[number] = move_toward(fan_speed.get(number,0.0),1.0 if coverage.has(number) else 0.0,dt*5)
	held = held + dt if coverage.size() == 9 else 0.0
	if held >= .5 and not solved:
		open_gate()

func update_fog(dt: float) -> void:
	var rotor = rotors["A"]
	var direction: Vector2 = Vector2(DIR[rotor.direction]).normalized()
	for field in fog:
		var img: Image = field.image
		var age: PackedFloat32Array = field.age
		for y in img.get_height():
			for x in img.get_width():
				var i := y*img.get_width()+x
				var p: Vector2 = field.rect.position + Vector2(x*4+2,y*4+2)
				var relative: Vector2 = p-rotor.position
				var distance := relative.dot(direction)
				var in_wind := distance > 0 and absf(relative.cross(direction)) < 69.0
				if in_wind:
					for wall in room.grid.solids:
						if Geometry2D.segment_intersects_segment(rotor.position,p,wall.position,Vector2(wall.end.x,wall.position.y)) != null or Geometry2D.segment_intersects_segment(rotor.position,p,wall.position,Vector2(wall.position.x,wall.end.y)) != null or Geometry2D.segment_intersects_segment(rotor.position,p,wall.end,Vector2(wall.end.x,wall.position.y)) != null or Geometry2D.segment_intersects_segment(rotor.position,p,wall.end,Vector2(wall.position.x,wall.end.y)) != null:
							in_wind = false
							break
				age[i] = maxf(0,age[i])+dt if in_wind else minf(0,age[i])-dt
				var color := img.get_pixel(x,y)
				if in_wind and age[i] >= distance / 192.0:
					color.a = move_toward(color.a,0,dt/.65)
				elif not in_wind and age[i] <= -.35:
					color.a = move_toward(color.a,1,dt/1.2)
				var noise := .025 * sin(x*.7+y*.46+clock*.8)
				color.r = .098+noise
				color.g = .086+noise
				color.b = .133+noise
				img.set_pixel(x,y,color)
		field.age = age
		field.texture.update(img)

func symbol(p: Vector2, index: int, color: Color) -> void:
	match index:
		0: draw_arc(p,4,0,TAU,12,color)
		1: draw_polyline(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,4),p+Vector2(-5,4),p+Vector2(0,-5)]),color)
		2: draw_polyline(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,0),p+Vector2(0,5),p+Vector2(-5,0),p+Vector2(0,-5)]),color)
		3:
			draw_line(p-Vector2(5,0),p+Vector2(5,0),color)
			draw_line(p-Vector2(0,5),p+Vector2(0,5),color)
		4: draw_arc(p,5,.65,TAU-.65,10,color)

func _draw() -> void:
	for id in levers:
		var p: Vector2 = levers[id]
		var i := "ABCDE".find(id)
		var tint: Color = TINT[i].lightened(.35) if active == id else TINT[i]
		draw_rect(Rect2(p+Vector2(-7,4),Vector2(14,3)),tint.darkened(.45))
		draw_line(p+Vector2(0,5),p+Vector2(4,-4),tint,3)
		symbol(p-Vector2(0,13),i,tint)
		symbol(rotors[id].position+Vector2(0,15),i,tint)
	for id in beams:
		var start: Vector2 = rotors[id].position
		var delta: Vector2 = beams[id]-start
		for i in range(int(delta.length()/13)):
			var p := start + delta.normalized() * (i*13+fmod(clock*35,13))
			draw_line(p,p+delta.normalized()*4,Color(.59,.83,.82,.55))
	if zone == "A" and rotors.has("A"):
		var rotor = rotors["A"]
		var ray := Vector2(DIR[rotor.direction]).normalized()
		for i in range(22):
			var p: Vector2 = rotor.position + ray * (i*12+fmod(clock*35,12))
			if p.x > 16 and p.x < 496 and p.y > 16 and p.y < 272:
				draw_line(p,p+ray*5,Color(.59,.83,.82,.55))
	for number in fans:
		var p: Vector2 = fans[number]
		var speed: float = fan_speed.get(number,0)
		var tint := Color("#a5eadb") if coverage.has(number) else Color("#5f7580")
		draw_arc(p,8,0,TAU,16,tint)
		for i in range(4):
			var v := Vector2.RIGHT.rotated(i*PI/2+clock*6*speed)
			draw_line(p+v*2,p+v*7,tint,2)
	for i in murals.size():
		var r := murals[i]
		draw_rect(r,Color("#594758"))
		draw_rect(r.grow(-3),Color("#a08b82"),false,2)
		if i == 0:
			for j in range(5):
				var p := r.position+Vector2(11+j*18, [55,36,44,55,25][j])
				draw_rect(Rect2(p+Vector2(-6,8),Vector2(12,3)),Color("#c2aba0"))
				if j%2 == 0:
					draw_rect(Rect2(p+Vector2(-2,-5),Vector2(5,5)),Color("#272332"))
					draw_rect(Rect2(p,Vector2(4,8)),Color("#272332"))
				else:
					draw_rect(Rect2(p+Vector2(-6,4),Vector2(13,4)),Color("#272332"))
				symbol(p+Vector2(0,-12),[2,1,0,2,1][j],Color("#e4b9a1"))
		else:
			for j in range(3):
				symbol(r.position+Vector2(20+j*28,40),[1,2,0][j],Color("#e4b9a1"))
				if j < 2:
					var p := r.position+Vector2(31+j*28,40)
					draw_line(p,p+Vector2(7,0),Color.WHEAT)
					draw_line(p+Vector2(4,-3),p+Vector2(7,0),Color.WHEAT)
	for field in fog:
		draw_texture_rect(field.texture,field.rect,false)
	if zone == "B":
		for candle in room.by_kind.get("PurpleCandle",[]):
			var id := int(candle.get_meta("fields").abc_index)
			symbol(candle.position+Vector2(0,14),[2,1,0,2,1][id-1],Color.WHEAT)


