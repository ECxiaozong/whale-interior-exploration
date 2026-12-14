extends Node2D
const KEYS := preload("res://scripts/pixel_keycap_fx.gd")
const ROTOR := preload("res://scenes/lung_abc_rotor.tscn")
const MECH_ART := preload("res://scripts/mechanism_art.gd")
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
var mural_index: Array[int] = []
var fog := []
var active := ""
var lit := []
var solved := false
var held := 0.0
var clock := 0.0
var coverage := {}
var fan_speed := {}
var beams := {}

# B 区（A3_04）：屋脊上的壁画风扇 + 整块黑雾。风口与换向拉杆都是 Tiled 里的实体，
# 这里负责风扇的朝向、风带与雾的散聚，并判定烛火是否正被风扫到。
const B_FOG := preload("res://scripts/act3_b_fog.gd")
# 五个可停的朝向：右、右下、下、左下、左。风带只沿当前朝向铺开。
const B_AIMS := [Vector2(1.0, 0.05), Vector2(1.0, 0.9), Vector2(0.0, 1.0), Vector2(-1.0, 0.9), Vector2(-1.0, 0.15)]
const B_REACH := 335.0
const B_HALF := 11.0
const B_SPREAD := 0.33
var b_fog := Rect2()
var b_fog_layer: Node2D
var b_fan_pos := Vector2.ZERO
var b_fan_spin := 0.0
var b_aim := 1
var b_dir := Vector2(1.0, 0.9).normalized()
var b_open := 1.0
var b_lever: Node2D
var b_lever_pos := Vector2.ZERO
var b_candles: Array = []
var b_busy := false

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
			"mural":
				murals.append(Rect2(marker.position-size*.5,size))
				mural_index.append(int(f.get("index",murals.size()-1)))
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
		_b_setup()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _exit_tree() -> void:
	if not active.is_empty() and is_instance_valid(hero):
		hero.set_physics_process(true)

func handle_control(event: InputEvent) -> bool:
	if zone == "B" and b_lever_pos != Vector2.ZERO:
		return _control_b(event)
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
	if zone == "B":
		_hit_b(candle)
		return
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

func _b_setup() -> void:
	# 风口只借位置与矩形：扇体、风带与雾都由 B 区自绘，避免和实体自带的扇叶叠影。
	# 同时撤掉它对玩家的推力——这一房的风只吹雾、吹烛，不把人推下台。
	for fan in room.by_kind.get("Act3LungFan", []):
		if not fan is Node2D:
			continue
		fan.modulate.a = 0.0
		fan.set_physics_process(false)
		if fan.is_in_group("wind"):
			fan.remove_from_group("wind")
		fan.set_meta("wind_velocity", Vector2.ZERO)
		if b_fan_pos == Vector2.ZERO:
			b_fan_pos = fan.position
	b_aim = clampi(b_aim, 0, B_AIMS.size() - 1)
	b_dir = B_AIMS[b_aim].normalized()
	for sw in room.by_kind.get("ToggleSwitch", []):
		var fields: Dictionary = sw.get_meta("fields", {})
		if str(fields.get("channel", "")) == "a3_04_fan":
			b_lever = sw
			b_lever_pos = sw.position
			break
	b_candles.clear()
	var points: Array = []
	for candle in room.by_kind.get("PurpleCandle", []):
		b_candles.append(candle)
		points.append(candle.position)
	if b_fog.has_area() and b_fan_pos != Vector2.ZERO:
		b_fog_layer = B_FOG.new()
		add_child(b_fog_layer)
		b_fog_layer.build(b_fog, b_fan_pos, b_dir, B_REACH, B_HALF, B_SPREAD, points)
		_update_fog_lit()

func _control_b(event: InputEvent) -> bool:
	# 与壁画房同一套手感：站到拉杆旁按 E 扶住，A/D 把扇头转到下一个朝向，再按 E 松手。
	if not event is InputEventKey or not event.pressed or event.echo:
		return active == "B"
	if event.physical_keycode == KEY_E:
		if active == "B":
			active = ""
			# 松手时把 E 记成仍按着，免得同一帧又被拉杆判成一次拨动。
			hero.set("_e_was_down", true)
			hero.set_physics_process(true)
			return true
		if hero.is_on_floor() and absf(hero.position.x - b_lever_pos.x) <= 22.0 \
				and absf(hero.position.y - b_lever_pos.y - 8.0) <= 14.0:
			active = "B"
			hero.velocity = Vector2.ZERO
			hero.set_physics_process(false)
			return true
		return false
	if active == "B" and event.physical_keycode in [KEY_A, KEY_D]:
		var step := 1 if event.physical_keycode == KEY_D else -1
		b_aim = wrapi(b_aim + step, 0, B_AIMS.size())
		b_dir = B_AIMS[b_aim].normalized()
		if is_instance_valid(b_fog_layer):
			b_fog_layer.set_aim(b_dir)
		hero.sound("plate_press")
		return true
	return active == "B"

func _hit_b(candle: Area2D) -> void:
	if solved or b_busy:
		return
	if candle.get_meta("lit", false):
		return
	var id := int(candle.get_meta("fields").abc_index)
	if id in lit:
		return
	if is_instance_valid(b_fog_layer) and b_fog_layer.in_wind(candle.position + Vector2(0, -9)):
		# 风里的烛：点得着，但只闪一下就被吹灭，也不计入顺序。
		room._set_candle_lit(candle)
		hero.sound("shrimp_ignite_candle")
		_gust_out(candle)
		return
	room._set_candle_lit(candle)
	hero.sound("shrimp_ignite_candle")
	lit.append(id)
	_update_fog_lit()
	if lit.size() >= ORDER.size():
		if lit == ORDER:
			open_gate()
		else:
			_wrong_out()

func _gust_out(candle: Area2D) -> void:
	if candle.has_meta("gusting"):
		return
	candle.set_meta("gusting", true)
	var art: Sprite2D = candle.get_node("Art")
	await _wait(0.16)
	if not is_inside_tree():
		return
	art.region_rect = room.prop_rect("candle", "flame_3")
	await _wait(0.07)
	if not is_inside_tree():
		return
	art.region_rect = room.prop_rect("candle", "flame_2")
	await _wait(0.07)
	if not is_inside_tree():
		return
	hero.sound("puffer_deflate", -9.0)
	room.pixel_burst(self, candle.position + Vector2(0, -12), Color("#c9a6ff"), -9.0)
	_finish_snuff(candle)
	candle.set_meta("gusting", false)

func _wrong_out() -> void:
	# 点满三根才结算：顺序对了开门，错了三根一起闪灭，重来。
	b_busy = true
	await _wait(0.5)
	if not is_inside_tree():
		return
	hero.sound("puffer_deflate", -4.0)
	for candle in b_candles:
		if candle.get_meta("lit", false):
			_snuff_flicker(candle)
	await _wait(0.55)
	if not is_inside_tree():
		return
	lit.clear()
	_update_fog_lit()
	b_busy = false

func _snuff_flicker(candle: Area2D) -> void:
	var art: Sprite2D = candle.get_node("Art")
	art.region_rect = room.prop_rect("candle", "flame_3")
	await _wait(0.08)
	if not is_inside_tree():
		return
	art.region_rect = room.prop_rect("candle", "flame_2")
	await _wait(0.08)
	if not is_inside_tree():
		return
	room.pixel_burst(self, candle.position + Vector2(0, -12), Color("#b98cff"), -8.0)
	_finish_snuff(candle)

func _finish_snuff(candle: Area2D) -> void:
	candle.set_meta("lit", false)
	var glow: Sprite2D = candle.get_node("Glow")
	glow.scale *= room.UNLIT_CANDLE_SCALE
	glow.self_modulate = room.GLOW_COLORS.PurpleCandle
	candle.get_node("Art").region_rect = room.prop_rect("candle", "unlit")
	if candle.has_node("CandleLight"):
		candle.get_node("CandleLight").queue_free()
	_update_fog_lit()

func _update_fog_lit() -> void:
	if not is_instance_valid(b_fog_layer):
		return
	for i in b_candles.size():
		b_fog_layer.set_lit(i, bool(b_candles[i].get_meta("lit", false)))

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func update_breath_wind(dt: float) -> void:
	if b_open < 1.0:
		b_open = move_toward(b_open, 1.0, dt * 2.0)
	b_fan_spin += dt * (2.0 + 6.5 * b_open)
	if not is_instance_valid(b_fog_layer):
		return
	b_fog_layer.open = b_open
	# 朝向只在换档时重建风带遮罩；这里调用是幂等的。
	b_fog_layer.set_aim(b_dir)
	for i in b_candles.size():
		b_fog_layer.set_lit(i, bool(b_candles[i].get_meta("lit", false)))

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
		draw_mural(murals[i],mural_index[i] if i < mural_index.size() else i)
	for field in fog:
		draw_texture_rect(field.texture,field.rect,false)
	if zone == "B":
		if b_fan_pos != Vector2.ZERO:
			draw_b_wind()
			draw_b_fan()
		# 只有被风扫开的格子里，烛台的刻纹才露出来；雾里的烛只留紫芒。
		for candle in b_candles:
			if not is_instance_valid(b_fog_layer):
				break
			if b_fog_layer.in_wind(candle.position + Vector2(0, -9)):
				var id := int(candle.get_meta("fields").abc_index)
				symbol(candle.position + Vector2(0, 14), [2, 1, 0, 2, 1][id - 1], Color.WHEAT)
		draw_b_hints()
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
	# 壁画风扇：嵌在屋脊石雕里的圆扇盘。石框、描金与刻痕沿用壁画房的语言，
	# 扇头随拉杆转到五个停位之一，风只从扇口那一侧喷出去。
	const INK := Color("#100f1e")
	const STONE := Color("#594b40")
	const STONE_D := Color("#3d342d")
	const GILT := Color("#cbb08b")
	const GILT_D := Color("#8a7358")
	const BONE := Color("#a69691")
	const EDGE := Color("#e5cda5")
	const BRONZE := Color("#b07048")
	const MINT := Color("#a5eadb")
	var p := b_fan_pos.round()
	# 吊架：两根骨梁从天花板压到石碑顶沿。
	for side in [-1, 1]:
		var bx: float = p.x + side * 25.0 - 2.0
		draw_rect(Rect2(bx, 12, 4, 26), INK)
		draw_rect(Rect2(bx, 12, 1, 26), BONE)
		draw_rect(Rect2(bx + 3.0, 12, 1, 26), STONE_D)
	var x0 := p.x - 34.0
	var y0 := p.y - 33.0
	var x1 := p.x + 34.0
	var y1 := p.y + 33.0
	# 石碑（切角）与内框
	var plaque := PackedVector2Array([
		Vector2(x0 + 6, y0), Vector2(x1 - 6, y0), Vector2(x1, y0 + 6), Vector2(x1, y1 - 6),
		Vector2(x1 - 6, y1), Vector2(x0 + 6, y1), Vector2(x0, y1 - 6), Vector2(x0, y0 + 6)])
	draw_colored_polygon(plaque, STONE_D)
	var face := PackedVector2Array()
	for v in plaque:
		face.append(Vector2(v.x + (p.x - v.x) * 0.055, v.y + (p.y - v.y) * 0.055))
	draw_colored_polygon(face, STONE)
	var frame := PackedVector2Array()
	for v in face:
		frame.append(Vector2(v.x + (p.x - v.x) * 0.09, v.y + (p.y - v.y) * 0.09))
	frame.append(frame[0])
	draw_polyline(frame, Color(GILT, 0.85), 1.0)
	# 石面凿痕与四角纹样
	for i in 18:
		var q := Vector2(x0 + 8 + float((i * 37) % 52), y0 + 7 + float((i * 23) % 50))
		if q.distance_to(p) < 26.0:
			continue
		draw_rect(Rect2(q.round(), Vector2(1 + i % 3, 1)), Color(STONE.lightened(0.22), 0.35))
	for corner in [Vector2(x0 + 9, y0 + 9), Vector2(x1 - 9, y0 + 9), Vector2(x0 + 9, y1 - 9), Vector2(x1 - 9, y1 - 9)]:
		engrave(corner.round(), 0, 0.55, Color(GILT, 0.55))
	# 扇井
	draw_circle(p, 23, Color("#161322"))
	draw_arc(p, 23, 0, TAU, 40, Color(GILT_D, 0.9), 1.0)
	# 井外的放射刻线：留出五个停位，其余刻成短芒，读起来是碑面上的日轮。
	for i in 12:
		if i % 3 == 0:
			continue
		var a := TAU * float(i) / 12.0 + 0.26
		draw_line((p + Vector2.from_angle(a) * 24.0).round(),
			(p + Vector2.from_angle(a) * 29.0).round(), Color(GILT_D, 0.55), 1.0)
	draw_arc(p, 24, 0, TAU, 40, Color(BRONZE, 0.55), 1.0)
	for i in 8:
		var stud := (p + Vector2.from_angle(TAU * i / 8.0 + PI / 8.0) * 23.0).round()
		draw_rect(Rect2(stud - Vector2.ONE, Vector2(2, 2)), Color(BONE, 0.9))
	# 四片骨叶
	for blade in 4:
		var heading := b_fan_spin + blade * TAU / 4.0
		var leaf := PackedVector2Array([
			p + Vector2.from_angle(heading) * 4.5,
			p + Vector2.from_angle(heading + 0.14) * 17.0,
			p + Vector2.from_angle(heading + 0.48) * 18.5,
			p + Vector2.from_angle(heading + 0.42) * 7.0])
		draw_colored_polygon(leaf, BONE.lightened(0.20))
		draw_line((p + Vector2.from_angle(heading + 0.42) * 7.0).round(),
			(p + Vector2.from_angle(heading) * 4.5).round(), BRONZE.darkened(0.15), 1.0)
		draw_line((p + Vector2.from_angle(heading + 0.14) * 17.0).round(),
			(p + Vector2.from_angle(heading + 0.48) * 18.5).round(), EDGE, 1.0)
	draw_circle(p, 4, Color("#29253e"))
	draw_circle(p, 2, BRONZE)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), EDGE)
	# 五个停位的刻度：当前朝向描金加长，其余只留暗记。
	for i in B_AIMS.size():
		var d: Vector2 = B_AIMS[i].normalized()
		var near := i == b_aim
		var a := p + d * (30.0 if near else 28.0)
		var b := p + d * (35.0 if near else 31.0)
		draw_line(a.round(), b.round(), Color(GILT if near else GILT_D, 0.95 if near else 0.55), 1.0)
		if near:
			draw_rect(Rect2((b - Vector2.ONE).round(), Vector2(2, 2)), EDGE)
	# 扇口：骨制喇叭顺着朝向探出碑面。
	var dir := b_dir
	var across := Vector2(-dir.y, dir.x)
	var mouth := p + dir * 20.0
	var tip := p + dir * 33.0
	draw_colored_polygon(PackedVector2Array([
		mouth + across * 7.0, mouth - across * 7.0, tip - across * 9.5, tip + across * 9.5]), INK)
	draw_colored_polygon(PackedVector2Array([
		mouth + across * 5.5, mouth - across * 5.5, tip - across * 8.0, tip + across * 8.0]), BRONZE)
	draw_line((mouth + across * 5.5).round(), (tip - across * 8.0).round(), EDGE, 1.0)
	draw_line((mouth - across * 5.5).round(), (tip + across * 8.0).round(), BRONZE.darkened(0.35), 1.0)
	draw_circle(tip, 2.5, INK)
	draw_arc(tip, 3.0, 0, TAU, 12, Color(MINT, 0.35 + 0.2 * sin(clock * 5.0)), 1.0)

func draw_b_wind() -> void:
	# 风带：从扇口顺着朝向甩出去的一束短划，越远越淡，被照亮的雾才跟着走。
	var strength := clampf(b_open, 0.0, 1.0)
	if strength <= 0.02:
		return
	var dir := b_dir
	var across := Vector2(-dir.y, dir.x)
	var origin := b_fan_pos + dir * 30.0
	var span := B_REACH - 46.0
	for lane in range(-2, 3):
		for i in 7:
			var t := fposmod(clock * 84.0 + float(i) * 47.0 + float(lane) * 19.0, span)
			var width := 8.0 + (t + 34.0) * B_SPREAD
			var pos := origin + dir * t + across * (float(lane) * width * 0.34)
			if pos.x < 14.0 or pos.x > 498.0 or pos.y < 12.0 or pos.y > 258.0:
				continue
			var fade := 0.30 * strength * (1.0 - t / span)
			draw_line(pos.round(), (pos + dir * 6.0).round(), Color("#a5eadb", fade), 1.0)

func draw_b_hints() -> void:
	# 拉杆上的按键提示画在雾之上，免得被黑雾吞掉。
	if b_lever_pos == Vector2.ZERO:
		return
	var p := b_lever_pos + Vector2(0, -6)
	var tint := TINT[0].lightened(0.25)
	if active == "B":
		KEYS.draw_keycap(self, p + Vector2(-21, -33), "A", 1.0, tint)
		KEYS.draw_keycap(self, p + Vector2(-6, -33), "E", 1.0, tint, true)
		KEYS.draw_keycap(self, p + Vector2(9, -33), "D", 1.0, tint)
	elif active.is_empty() and hero.position.distance_to(b_lever_pos) <= 34.0:
		KEYS.draw_keycap(self, p + Vector2(-6, -33), "E", 1.35, tint)

func draw_mural(r: Rect2, index: int) -> void:
	var stone := Color("#594b40")
	var gilt := Color("#cbb08b")
	draw_rect(r,stone.darkened(.3))
	draw_rect(r.grow(-2),stone)
	draw_rect(r.grow(-4),gilt.darkened(.34),false)
	for i in range(43):
		# 凿痕按碑面尺寸取模，小碑也不会把碎点甩到墙面上。
		var p := r.position + Vector2(5 + (i*29) % maxi(1,int(r.size.x) - 10), 5 + (i*17) % maxi(1,int(r.size.y) - 10))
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
	elif index == 1:
		for i in range(3):
			var p := r.position+Vector2(22+i*42,47)
			engrave(p,[1,2,0][i],1.8,gilt)
			if i < 2:
				draw_polyline(PackedVector2Array([p+Vector2(13,0),p+Vector2(28,0),p+Vector2(24,-3),p+Vector2(28,0),p+Vector2(24,3)]),gilt,1.5)
	else:
		# 风与烛：造型沿用 A3_04 的「颅顶插烛」骨烛，一眼认得出是烛、不是符号。
		# 左边那支点着、火苗被横风压弯；右边那支已被吹灭、只剩一缕残烟。
		# 无字提示——风口扫过的烛会被吹灭。
		var s := minf(r.size.x / 60.0, r.size.y / 54.0)
		var o := r.position + (r.size - Vector2(60.0, 54.0) * s) * 0.5
		var tex: Texture2D = MECH_ART.skull_candle()
		var cell := Rect2(0, 16, 16, 16)
		for i in 2:
			var at: Vector2 = o + Vector2(16.0 + float(i) * 28.0, 45.0) * s
			var dst := Rect2((at - Vector2(10, 20) * s).round(), (Vector2(20, 20) * s).round())
			# 先在外缘压一道影，再叠本体：看着像凿进碑面的浅浮雕，而不是贴上去的图。
			draw_texture_rect_region(tex, Rect2(dst.position + Vector2(0, 1), dst.size), cell, Color(0.15, 0.12, 0.11, 0.60))
			draw_texture_rect_region(tex, dst, cell, Color(0.93, 0.85, 0.72, 0.95))
		# 横风：三道短划 + 一个箭头，从左边压到两烛之间。
		for i in 3:
			var y: float = o.y + (24.0 + float(i) * 3.0) * s
			draw_polyline(PackedVector2Array([
				Vector2(o.x + 26.0 * s, y).round(),
				Vector2(o.x + 30.0 * s, y + sin(float(i) * 1.5) * 0.7 * s).round()]), Color(gilt, 0.55), 1.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(o.x + 30.0 * s, o.y + 25.0 * s).round(),
			Vector2(o.x + 33.0 * s, o.y + 27.0 * s).round(),
			Vector2(o.x + 30.0 * s, o.y + 29.0 * s).round()]), Color(gilt, 0.80))
		# 点着的那支：焰心凿亮，越往上越往右偏，末端散成两点残烟。
		var flame := Color("#ff8a3c")
		var core := Color("#ffd98a")
		var rows := [[-2, 5, flame], [-2, 5, core], [-1, 5, core], [0, 5, core],
			[1, 4, flame], [2, 4, flame], [3, 3, flame], [4, 2, flame], [5, 1, flame]]
		for i in rows.size():
			var w: float = float(rows[i][1])
			draw_rect(Rect2((o + Vector2(16.0 + float(rows[i][0]), 31.0 - float(i)) * s).round(),
				Vector2(maxf(1.0, w * s), maxf(1.0, s))), rows[i][2])
		draw_rect(Rect2((o + Vector2(22, 24) * s).round(), Vector2(maxf(1.0, s), maxf(1.0, s))), Color(flame, 0.50))
		draw_rect(Rect2((o + Vector2(24, 22) * s).round(), Vector2(maxf(1.0, s), maxf(1.0, s))), Color(gilt, 0.32))
		# 熄灭的那支：一缕卷上去的残烟。
		draw_polyline(PackedVector2Array([
			(o + Vector2(44, 31) * s).round(), (o + Vector2(42, 28) * s).round(),
			(o + Vector2(45, 25) * s).round(), (o + Vector2(43, 22) * s).round(),
			(o + Vector2(45, 19) * s).round()]), Color(gilt, 0.55), 1.0)
		draw_rect(Rect2((o + Vector2(46, 17) * s).round(), Vector2(maxf(1.0, s), maxf(1.0, s))), Color(gilt, 0.30))

func engrave(p: Vector2, shape: int, scale: float, ink: Color) -> void:
	draw_set_transform(p,0,Vector2.ONE*scale)
	symbol(Vector2.ZERO,shape,ink)
	if shape == 0:
		draw_circle(Vector2.ZERO,1.7,ink)
	draw_set_transform(Vector2.ZERO)
