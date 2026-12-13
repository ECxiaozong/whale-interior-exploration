extends Node2D
const KEYS := preload("res://scripts/pixel_keycap_fx.gd")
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

# B 区（A3_04）：屋脊换向风口 + 整块黑雾。风口与换向拉杆都是 Tiled 里的实体，
# 这里只负责把雾画出来，并顺着风把它推向出风的一侧。
const B_FOG := preload("res://scripts/act3_b_fog.gd")
var b_fog := Rect2()
var b_fog_layer: Node2D
var b_wind := 0.0
var b_fan_pos := Vector2.ZERO
var b_fan_spin := 0.0

# C 区（A3_05）：左上竖井里的上升气流。只托「正在上升」的身体 ——
# 从上层的孔掉下来仍按正常重力下坠，所以不会被气流顶回去。
const LIFT_SPEED := 210.0
const LIFT_ACCEL := 1600.0
var lift_rect := Rect2()
var lift_drift := 0.0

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
				fog.append({"rect":Rect2(marker.position-size*.5,size), "image":image,"texture":ImageTexture.create_from_image(image),"age":pixel_clock,"paths":{}})
			"fog_cover":
				b_fog = Rect2(marker.position-size*.5,size)
			"lift_shaft":
				lift_rect = Rect2(marker.position-size*.5,size)
	if zone == "B":
		if b_fog.has_area():
			b_fog_layer = B_FOG.new()
			b_fog_layer.build(b_fog)
			add_child(b_fog_layer)
		for fan in room.by_kind.get("Act3LungFan", []):
			if not fan is Node2D:
				continue
			# 换向风口只承担气流：外壳与叶轮由 B 区自绘，避免两套扇叶在同一处叠影。
			fan.modulate.a = 0.0
			if b_fan_pos == Vector2.ZERO:
				b_fan_pos = fan.position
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
			hero.sound("plate_press")
			hero.set_physics_process(true)
		else:
			# 拉杆收紧后彼此靠得很近，取最近的一根，避免站中间时抓到相邻开关。
			var pick := ""
			var best := 25.0
			if hero.is_on_floor():
				for id in levers:
					var reach: float = hero.position.distance_to(levers[id])
					if reach <= best:
						best = reach
						pick = str(id)
			if not pick.is_empty():
				active = pick
				hero.sound("plate_press")
				hero.velocity = Vector2.ZERO
				hero.set_physics_process(false)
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
		update_shaft_lift(dt)
	elif zone == "A":
		update_fog(dt)
	elif zone == "B":
		update_breath_wind(dt)
	queue_redraw()

func _fan_wind() -> float:
	# 换向风口是一对镜像的风区，同频道互斥；把当前生效的横风合成一个标量。
	var total := 0.0
	for fan in room.by_kind.get("Act3LungFan", []):
		if not is_instance_valid(fan):
			continue
		var flow: Variant = fan.get_meta("wind_velocity", Vector2.ZERO)
		if flow is Vector2:
			total += flow.x
	return total

func update_breath_wind(dt: float) -> void:
	# 雾顺着风漂，停风时只剩极慢的呼吸：玩家看雾的走向就知道风口朝哪边吹。
	var target := _fan_wind()
	b_wind = move_toward(b_wind, target, dt * 90.0)
	var spin_dir := signf(target)
	if spin_dir == 0.0:
		spin_dir = 1.0
	b_fan_spin += dt * (5.4 if absf(target) > 1.0 else 0.55) * spin_dir
	if is_instance_valid(b_fog_layer):
		b_fog_layer.wind = b_wind

func update_shaft_lift(dt: float) -> void:
	lift_drift = fposmod(lift_drift + dt * 30.0, 24.0)
	if not lift_rect.has_area() or not is_instance_valid(hero):
		return
	if not lift_rect.intersects(hero.body_rect()):
		return
	# 只在上升段托举：一从竖井口起跳就被气流接住，匀速托到顶层洞口；
	# 落下时 vy>0 不介入，仍是正常自由落体。
	if hero.velocity.y >= 0.0:
		return
	hero.velocity.y = clampf(hero.velocity.y - LIFT_ACCEL * dt, -LIFT_SPEED, 0.0)
	# 竖井 4 格宽、顶层洞口只有正中 2 格，偏一点升上去就撞石沿掉回井底。
	# 只在洞口高度（y<56）扶正：这一段井道里没有石台，横移不会把人顶进实体。
	if hero.position.y < 56.0:
		var step: float = clampf(48.0 - hero.position.x, -1.0, 1.0) * 220.0 * dt
		hero.position.x += step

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

func fog_reach(field: Dictionary, heading: int) -> PackedFloat32Array:
	if field.paths.has(heading):
		return field.paths[heading]
	var image: Image = field.image
	var paths := PackedFloat32Array()
	paths.resize(image.get_width()*image.get_height())
	paths.fill(-1.0)
	var origin: Vector2 = rotors["A"].position
	var ray := Vector2(DIR[heading]).normalized()
	for y in image.get_height():
		for x in image.get_width():
			var point: Vector2 = field.rect.position + Vector2(x*4+2,y*4+2)
			var delta := point-origin
			var distance := delta.dot(ray)
			if distance <= 0 or absf(delta.cross(ray)) > minf(132.0, 20.0+distance*.9):
				continue
			var clear := true
			for wall: Rect2 in room.grid.solids:
				if wall.has_point(point) or Geometry2D.segment_intersects_segment(origin,point,wall.position,Vector2(wall.end.x,wall.position.y)) != null or Geometry2D.segment_intersects_segment(origin,point,wall.position,Vector2(wall.position.x,wall.end.y)) != null or Geometry2D.segment_intersects_segment(origin,point,wall.end,Vector2(wall.end.x,wall.position.y)) != null or Geometry2D.segment_intersects_segment(origin,point,wall.end,Vector2(wall.position.x,wall.end.y)) != null:
					clear = false
					break
			if clear:
				paths[y*image.get_width()+x] = distance
	field.paths[heading] = paths
	return paths

func update_fog(dt: float) -> void:
	for field in fog:
		var img: Image = field.image
		var age: PackedFloat32Array = field.age
		var reach := fog_reach(field, int(rotors["A"].direction))
		for y in img.get_height():
			for x in img.get_width():
				var i := y*img.get_width()+x
				var in_wind := reach[i] >= 0
				age[i] = maxf(0,age[i])+dt if in_wind else minf(0,age[i])-dt
				var color := img.get_pixel(x,y)
				if in_wind and age[i] >= reach[i] / 192.0:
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
		if active == id:
			draw_rect(Rect2(p-Vector2(12,10),Vector2(24,20)),Color(tint,.3))
			draw_arc(rotors[id].position,18,0,TAU,24,tint,2)
			draw_line(p-Vector2(0,20),rotors[id].position,Color(tint,.25),1)
			KEYS.draw_keycap(self,p+Vector2(-21,-31),"A",1.0,tint)
			KEYS.draw_keycap(self,p+Vector2(-6,-31),"E",1.0,tint,true)
			KEYS.draw_keycap(self,p+Vector2(9,-31),"D",1.0,tint)
		elif active.is_empty() and hero.position.distance_to(p) <= 25.0:
			KEYS.draw_keycap(self,p+Vector2(-6,-31),"E",1.35,tint)
		draw_rect(Rect2(p+Vector2(-7,4),Vector2(14,3)),tint.darkened(.45))
		draw_line(p+Vector2(0,5),p+Vector2(4,-4),tint,3)
		symbol(p-Vector2(0,13),i,tint)
		symbol(rotors[id].position+Vector2(0,15),i,tint)
	for id in beams:
		var start: Vector2 = rotors[id].position
		var delta: Vector2 = beams[id]-start
		for i in range(int(delta.length()/13)):
			var p := start + delta.normalized() * (i*13+fmod(clock*35,13))
			draw_line(p,p+delta.normalized()*4,Color(TINT["ABCDE".find(id)],.8),2)
	if zone == "A" and rotors.has("A"):
		var rotor = rotors["A"]
		var ray := Vector2(DIR[rotor.direction]).normalized()
		for lane in range(-3,4):
			for i in range(24):
				var distance := i*8.0+fmod(clock*35,8)
				var across := Vector2(-ray.y,ray.x)
				var spread := lane*(2+distance*.11)+sin(clock*3+i*.4+lane)*1.5
				var p: Vector2 = rotor.position + ray*distance + across*spread
				draw_line(p.round(),(p+ray*4).round(),Color(TINT[0],(1.0-distance/200)*.48),1)
	for number in fans:
		var p: Vector2 = fans[number]
		var speed: float = fan_speed.get(number,0)
		var tint := Color("#a5eadb") if coverage.has(number) else Color("#5f7580")
		draw_arc(p,8,0,TAU,16,tint)
		for i in range(4):
			var v := Vector2.RIGHT.rotated(i*PI/2+clock*6*speed)
			draw_line(p+v*2,p+v*7,tint,2)
	for i in murals.size():
		draw_mural(murals[i],i)
	for field in fog:
		draw_texture_rect(field.texture,field.rect,false)
	if zone == "B":
		if b_fan_pos != Vector2.ZERO:
			draw_b_fan()
		for candle in room.by_kind.get("PurpleCandle",[]):
			var id := int(candle.get_meta("fields").abc_index)
			symbol(candle.position+Vector2(0,14),[2,1,0,2,1][id-1],Color.WHEAT)
	elif zone == "C" and lift_rect.has_area():
		draw_shaft_lift()

func draw_shaft_lift() -> void:
	# 竖井里的上升气流：一条中间亮、两侧融进石壁的淡风柱，柱内一串往上飘的短划。
	const TINT := Color("#bfe6de")
	var x0 := lift_rect.position.x
	var w := lift_rect.size.x
	var h := lift_rect.size.y
	for i in 5:
		var inset: float = w * 0.5 * (float(i) / 4.0)
		draw_rect(Rect2(x0 + inset, lift_rect.position.y, w - inset * 2.0, h), Color(TINT, 0.018 + 0.012 * float(i)))
	# 短划按间距取相位，飘出顶部时正好被下一根接上，不会整列跳一格。
	var rows := 14
	var gap := h / float(rows)
	var phase := fposmod(lift_drift, gap)
	for i in rows:
		var y: float = lift_rect.position.y + fposmod(phase + float(i) * gap, h)
		var sway := sin(clock * 1.6 + float(i) * 1.3) * 3.5
		var cx: float = x0 + w * (0.22 + 0.56 * float((i * 5) % 7) / 6.0) + sway
		var edge: float = 1.0 - absf(cx - (x0 + w * 0.5)) / (w * 0.5)
		var alpha: float = 0.12 + 0.30 * clampf(edge, 0.0, 1.0)
		draw_line(Vector2(roundf(cx), roundf(y)), Vector2(roundf(cx), roundf(y - 11.0)), Color(TINT, alpha), 1.0)

func draw_b_fan() -> void:
	# 屋脊换向风机：吊架 + 机匣 + 护栅 + 四片骨叶，转向跟着风口换。
	const INK := Color("#15152b")
	const WELL := Color("#29253e")
	const SHADE := Color("#51445d")
	const BONE := Color("#a69691")
	const EDGE := Color("#e5cda5")
	const BRONZE := Color("#b07048")
	const MINT := Color("#a5eadb")
	var p := b_fan_pos.round()
	var on := absf(b_wind) > 1.0
	var dir := signf(b_wind)
	if dir == 0.0:
		dir = -1.0
	# 吊架：两根骨梁从天花板压到横托，横托再托住机匣。
	for side in [-1, 1]:
		var bx: float = p.x + side * 22.0 - 2.0
		draw_rect(Rect2(bx, 16, 4, 22), INK)
		draw_rect(Rect2(bx, 16, 1, 22), BONE)
		draw_rect(Rect2(bx + 3.0, 16, 1, 22), SHADE)
	draw_rect(Rect2(p.x - 30, 33, 60, 6), INK)
	draw_rect(Rect2(p.x - 30, 33, 60, 1), BONE)
	draw_rect(Rect2(p.x - 30, 37, 60, 1), SHADE)
	# 机匣
	draw_rect(Rect2(p.x - 15, 38, 30, 11), INK)
	draw_rect(Rect2(p.x - 14, 39, 28, 9), BRONZE)
	draw_rect(Rect2(p.x - 14, 39, 28, 1), EDGE)
	draw_rect(Rect2(p.x - 14, 46, 28, 2), BRONZE.darkened(0.35))
	for side in [-1, 1]:
		draw_rect(Rect2(p.x + side * 9.0 - 1.0, 42, 2, 2), EDGE)
	# 叶轮：四片实心骨叶，先画叶再罩护网，叶片才会读成"网后转动的轮"。
	for blade in 4:
		var heading := b_fan_spin + blade * TAU / 4.0
		# 叶根窄、叶尖宽，后缘向内兜住风，四片拼出离心轮的旋向。
		var leaf := PackedVector2Array([
			p + Vector2.from_angle(heading) * 4.0,
			p + Vector2.from_angle(heading + 0.13) * 15.0,
			p + Vector2.from_angle(heading + 0.46) * 16.5,
			p + Vector2.from_angle(heading + 0.40) * 6.5,
		])
		draw_colored_polygon(leaf, BONE.lightened(0.22))
		draw_line((p + Vector2.from_angle(heading + 0.40) * 6.5).round(), (p + Vector2.from_angle(heading) * 4.0).round(), BRONZE.darkened(0.2), 1.0)
		draw_line((p + Vector2.from_angle(heading + 0.13) * 15.0).round(), (p + Vector2.from_angle(heading + 0.46) * 16.5).round(), EDGE, 1.0)
	# 护网：一圈内环 + 六根辐条，压在叶片之上，才像笼住叶轮的铁网。
	draw_arc(p, 12.5, 0, TAU, 32, Color(SHADE, 0.95), 1.0)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.39
		draw_line((p + Vector2.from_angle(a) * 6.5).round(), (p + Vector2.from_angle(a) * 18.5).round(), Color(SHADE, 0.95), 1.0)
	# 外箍
	draw_arc(p, 19, 0, TAU, 48, INK, 5.0)
	draw_arc(p, 19, 0, TAU, 48, BONE, 2.0)
	draw_arc(p, 19, PI * 1.04, PI * 1.96, 26, EDGE, 1.0)
	for i in 8:
		var stud: Vector2 = (p + Vector2.from_angle(TAU * i / 8.0 + 0.39) * 19.0).round()
		draw_rect(Rect2(stud - Vector2.ONE, Vector2(2, 2)), BONE)
	# 轮毂
	draw_circle(p, 4, WELL)
	draw_circle(p, 2, BRONZE)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), EDGE)
	if not on:
		return
	# 环内气流辉光 + 顺风甩出的风线，方向就是当前风口的出风侧。
	draw_arc(p, 15, 0, TAU, 28, Color(MINT, 0.16), 1.0)
	for i in 7:
		var t := fposmod(clock * 78.0 + i * 41.0, 150.0)
		var y: float = p.y - 12.0 + float(i % 5) * 6.0
		var head: float = p.x + dir * (20.0 + t)
		var fade: float = 0.34 * (1.0 - t / 150.0)
		draw_line(Vector2(head, y).round(), Vector2(head + dir * 10.0, y).round(), Color(MINT, fade), 1)
		draw_line(Vector2(head + dir * 11.0, y).round(), Vector2(head + dir * 15.0, y).round(), Color(MINT, fade * 0.55), 1)

func draw_mural(r: Rect2, index: int) -> void:
	var stone := Color("#594b40")
	var gilt := Color("#cbb08b")
	draw_rect(r,stone.darkened(.3))
	draw_rect(r.grow(-2),stone)
	draw_rect(r.grow(-4),gilt.darkened(.34),false)
	for i in range(43):
		var p := r.position + Vector2(5 + (i*29)%118, 5 + (i*17)%85)
		draw_rect(Rect2(p,Vector2(1+i%4,1)),Color(stone.lightened(.23),.3))
	if index == 0:
		for i in range(5):
			var p := r.position + Vector2(16+i*24,[68,37,53,68,28][i])
			draw_line(p+Vector2(-9,7),p+Vector2(9,7),gilt.darkened(.28),1)
			if i%2 == 0:
				draw_circle(p+Vector2(-3,-10),3,gilt)
				draw_polyline(PackedVector2Array([p+Vector2(-3,-6),p+Vector2(-4,0),p+Vector2(2,3),p+Vector2(-5,5)]),gilt,2)
				draw_polyline(PackedVector2Array([p+Vector2(-2,-4),p+Vector2(3,0),p+Vector2(7,-5)]),gilt,2)
			else:
				draw_circle(p+Vector2(6,0),3,gilt)
				draw_polyline(PackedVector2Array([p+Vector2(2,2),p+Vector2(-4,0),p+Vector2(-8,-5)]),gilt,2)
				draw_line(p+Vector2(-4,0),p+Vector2(-9,4),gilt,2)
				draw_line(p+Vector2(-3,0),p+Vector2(0,-6),gilt,2)
			engrave(p+Vector2(0,15),[2,1,0,2,1][i],.72,gilt)
	else:
		for i in range(3):
			var p := r.position+Vector2(22+i*42,47)
			engrave(p,[1,2,0][i],1.8,gilt)
			if i < 2:
				draw_polyline(PackedVector2Array([p+Vector2(13,0),p+Vector2(28,0),p+Vector2(24,-3),p+Vector2(28,0),p+Vector2(24,3)]),gilt,1.5)

func engrave(p: Vector2, shape: int, scale: float, ink: Color) -> void:
	draw_set_transform(p,0,Vector2.ONE*scale)
	symbol(Vector2.ZERO,shape,ink)
	if shape == 0:
		draw_circle(Vector2.ZERO,1.7,ink)
	draw_set_transform(Vector2.ZERO)
