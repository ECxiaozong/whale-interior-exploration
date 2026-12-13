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

# B 区（A3_04）：古神凝视 / 黑雾掩护 / 海葵气流 / 安全走廊拉杆
var b_eye := Vector2.ZERO
var b_anemones: Array[Dictionary] = []
var b_safe := Rect2()
var b_lever := Vector2.ZERO
var b_alert := 0.0
var b_strike_cd := 0.0
var b_gust_clock := 0.0
var b_gust_on := true
var b_gust_active := false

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
			"god_eye": b_eye = marker.position
			"fog_cover": b_anemones.append({"kind":"fog","rect":Rect2(marker.position-size*.5,size),"alpha":1.0})
			"anemone": b_anemones.append({"kind":"anemone","pos":marker.position,"rect":Rect2(marker.position-size*.5,size)})
			"safe_corridor": b_safe = Rect2(marker.position-size*.5,size)
			"safety_lever": b_lever = marker.position
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _exit_tree() -> void:
	if not active.is_empty() and is_instance_valid(hero):
		hero.set_physics_process(true)

func handle_control(event: InputEvent) -> bool:
	if zone == "B" and b_lever != Vector2.ZERO:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
			if is_instance_valid(hero) and hero.position.distance_to(b_lever) <= 28.0:
				b_gust_on = not b_gust_on
				b_gust_clock = 0.0
				hero.sound("plate_press")
				return true
		return false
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
	elif zone == "A":
		update_fog(dt)
	elif zone == "B":
		update_god(dt)
	queue_redraw()

func fog_alpha_at(p: Vector2) -> float:
	var cover := 0.0
	for item in b_anemones:
		if item.kind == "fog" and item.rect.has_point(p):
			cover = maxf(cover, float(item.alpha))
	return cover

func line_blocked(a: Vector2, b: Vector2) -> bool:
	for wall: Rect2 in room.grid.solids:
		var p0 := wall.position
		var p1 := Vector2(wall.end.x, wall.position.y)
		var p2 := wall.end
		var p3 := Vector2(wall.position.x, wall.end.y)
		if Geometry2D.segment_intersects_segment(a,b,p0,p1) != null or Geometry2D.segment_intersects_segment(a,b,p1,p2) != null or Geometry2D.segment_intersects_segment(a,b,p2,p3) != null or Geometry2D.segment_intersects_segment(a,b,p3,p0) != null:
			return true
	return false

func god_can_see(p: Vector2) -> bool:
	if b_eye == Vector2.ZERO:
		return false
	if b_safe.has_point(p):
		return false
	if fog_alpha_at(p) >= 0.55:
		return false
	return not line_blocked(b_eye, p)

func update_god(dt: float) -> void:
	# 海葵气流：每 11.4 秒吹散 6.4 秒，驱散范围内的黑雾掩护。
	b_gust_clock += dt
	b_gust_active = b_gust_on and fposmod(b_gust_clock, 11.4) < 6.4
	for item in b_anemones:
		if item.kind != "fog":
			continue
		var blown := false
		if b_gust_active:
			for src in b_anemones:
				if src.kind == "anemone" and src.rect.intersects(item.rect):
					blown = true
					break
		var target := 0.12 if blown else 1.0
		item.alpha = move_toward(float(item.alpha), target, dt * (1.05 if blown else 0.55))
	# 古神凝视：玩家在视野内且无掩护时蓄积警戒，满值触发一次预警+击退。
	b_strike_cd = maxf(0.0, b_strike_cd - dt)
	if not is_instance_valid(hero) or b_eye == Vector2.ZERO:
		return
	var center: Vector2 = hero.body_rect().get_center()
	if god_can_see(center):
		b_alert = minf(1.0, b_alert + dt / 1.5)
	else:
		b_alert = maxf(0.0, b_alert - dt / 1.2)
	if b_alert >= 1.0 and b_strike_cd <= 0.0:
		b_strike_cd = 3.0
		b_alert = 0.0
		var away: Vector2 = (center - b_eye).normalized()
		if away == Vector2.ZERO:
			away = Vector2.DOWN
		hero.velocity = Vector2(away.x * 210.0, -150.0)
		hero.sound("shrimp_break_rock", -3.0)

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
		draw_b_zone()
		for candle in room.by_kind.get("PurpleCandle",[]):
			var id := int(candle.get_meta("fields").abc_index)
			symbol(candle.position+Vector2(0,14),[2,1,0,2,1][id-1],Color.WHEAT)

func draw_b_zone() -> void:
	# 黑雾掩护：被海葵气流吹散时淡出。
	for item in b_anemones:
		if item.kind != "fog":
			continue
		var rect: Rect2 = item.rect
		var alpha: float = item.alpha
		draw_rect(rect,Color(0.098,0.086,0.133,0.93*alpha))
		var cols := maxi(1,int(rect.size.x/4))
		var rows := maxi(1,int(rect.size.y/4))
		for gy in rows:
			for gx in cols:
				if (gx*7+gy*13)%11 == 0:
					var q := rect.position+Vector2(gx*4,gy*4)
					draw_rect(Rect2(q,Vector2(2,1)),Color(0.35,0.31,0.42,0.5*alpha))
	# 海葵气流：吹散期向外喷出扇形气泡。
	for src in b_anemones:
		if src.kind != "anemone":
			continue
		var p: Vector2 = src.pos
		draw_circle(p,7,Color("#b9e8dd"))
		for i in range(4):
			var spread := 10.0+i*7.0
			draw_arc(p,spread,-1.1,1.1,12,Color("#9fe0d0",0.42),1)
		if b_gust_active:
			for i in range(14):
				var t := fposmod(clock*46.0+i*23.0,74.0)
				draw_rect(Rect2(p+Vector2(t*0.7-6.0,-4.0-t*0.28),Vector2(2,1)),Color("#d8fff2",0.55),true)
	# 安全走廊：淡绿提示条，顶部实体墙完全挡住古神视线。
	if b_safe != Rect2():
		draw_rect(b_safe,Color("#4fae8e",0.10))
		draw_rect(b_safe,Color("#7fd6b0",0.55),false,1)
	# 中央拉杆：E 切换海葵总气流。
	if b_lever != Vector2.ZERO:
		var tint := Color("#9fe0d0") if b_gust_on else Color("#e0a0a0")
		draw_rect(Rect2(b_lever-Vector2(2,-6),Vector2(4,12)),Color("#6b5a4a"))
		draw_circle(b_lever+Vector2(0,-7 if b_gust_on else 7),3,tint)
		if is_instance_valid(hero) and hero.position.distance_to(b_lever) <= 28.0:
			KEYS.draw_keycap(self,b_lever+Vector2(-6,-30),"E",1.2,tint)
	# 古神：顶部大眼，瞳孔追视玩家；警戒时睁眼泛红并出现视野扇形。
	if b_eye != Vector2.ZERO:
		var iris := Color("#c88f9c")
		var glow := b_alert
		var look := Vector2.ZERO
		if is_instance_valid(hero):
			look = (hero.body_rect().get_center()-b_eye).normalized().limit_length(4.0)
		draw_line(b_eye+Vector2(-24,-16),b_eye+Vector2(-32,-26),iris,2)
		draw_line(b_eye,b_eye+Vector2(0,-30),iris,2)
		draw_line(b_eye+Vector2(24,-16),b_eye+Vector2(32,-26),iris,2)
		draw_arc(b_eye,17,-PI,0,20,iris,2)
		draw_arc(b_eye,17,0,PI,20,iris,2)
		draw_circle(b_eye+look,6,Color("#3a1626"))
		draw_circle(b_eye+look,2,Color("#ffd0d0").lerp(Color("#ff5a5a"),glow*0.8))
		if glow > 0.05:
			var beam := Color("#ff6a6a",0.16+0.34*glow)
			if is_instance_valid(hero):
				draw_line(b_eye,hero.body_rect().get_center(),beam,1)
			draw_arc(b_eye,26,-PI*0.9,PI*0.9,20,Color("#ff8a8a",0.35*glow),1)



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

