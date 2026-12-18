extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
const Controls := preload("res://scripts/lung_control_art.gd")
const Wheel := preload("res://scripts/lung_wheel_art.gd")
const KEYS := preload("res://scripts/pixel_keycap_fx.gd")
const ROTOR := preload("res://scenes/lung_abc_rotor.tscn")
const Relief := preload("res://scripts/lung_relief_fx.gd")
const DIR := [Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]
const TINT := [Color("#E58A80"),Color("#E2BF70"),Color("#78C59D"),Color("#7FAEE2"),Color("#B99ADE")]
const ORDER := [5,1,3]
var room: Node2D
var hero: Node2D
var zone: String
var intro_grid := false
var gate_wheels: Array[Sprite2D] = []
var rotors := {}
var levers := {}
var fans := {}
var snuffs: Array[Dictionary] = []
var wind_age := 0.0
var last_heading := -1
var fog := []
var active := ""
var lit := []
var solved := false
var held := 0.0
var clock := 0.0
var coverage := {}
var fan_speed := {}
var fan_angle := {}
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
	intro_grid = room_zone == "C_intro"
	zone = "C" if intro_grid else room_zone
	z_index = 8
	for marker in room.by_kind.get("DesignNote", []):
		var f: Dictionary = marker.get_meta("fields")
		var size: Vector2 = marker.get_meta("size")
		match f.get("abc_role",""):
			"rotor":
				var rotor = ROTOR.instantiate()
				rotor.position = marker.position
				rotor.direction = int(f.direction_index)
				if zone == "A":
					rotor.z_index = 1
				rotor.brass_vents = zone == "C"
				rotor.tint = TINT["ABCDE".find(str(f.abc_id))]
				add_child(rotor)
				rotor.get_node("FixedPivot/RotatingPlatform").rotation = rotor.direction * PI / 4.0
				rotors[f.abc_id] = rotor
			"lever": levers[f.abc_id] = marker.position
			"fan": fans[int(f.index)] = marker.position
			"mural":
				var tablet := Relief.new()
				tablet.mount(Rect2(marker.position-size*.5,size),int(f.index))
				add_child(tablet)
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
	if intro_grid:
		# 双轮门后的收藏物不要被同色的前景水草盖住。
		for fruit in room.by_kind.get("SpecialOrange", []):
			fruit.z_index = 3
		for gate in room.by_kind.get("Gate", []):
			if gate.get_meta("fields").channel != "abc_intro_exit":
				continue
			# 固定在门楣上，闸板收起后仍能读到当前两路风况。
			var lintel: Vector2 = gate.position - Vector2(0, gate.get_meta("size").y * 0.5)
			for side in [-1, 1]:
				var dial := Sprite2D.new()
				dial.position = (lintel + Vector2(side * 10, -8)).round()
				dial.use_parent_material = true
				add_child(dial)
				gate_wheels.append(dial)
			break
	if zone in ["A","B","C"]:
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = ink
		for rotor in rotors.values():
			rotor.use_parent_material = true
	if zone == "A":
		for field in fog:
			var veil := B_FOG.mist_surface(field.texture,field.rect,rotors.A.position)
			veil.z_index = -1
			add_child(veil)
			field.surface = veil
			# Cold mist rolls back from the outside of the chamber first.
			var backfill := PackedFloat32Array()
			for y in field.image.get_height():
				for x in field.image.get_width():
					var p: Vector2 = field.rect.position + Vector2(x*4+2,y*4+2)
					var range_px := p.distance_to(rotors.A.position)
					backfill.append(.89 - range_px*.0026 + .12*sin(x*.25+sin(y*.21)*2))
			field.backfill = backfill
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
	if GameKeys.matches(event, KEY_E):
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
		if event.physical_keycode in [GameKeys.code(KEY_A), GameKeys.code(KEY_D)]:
			rotors[active].turn(-1 if GameKeys.matches(event, KEY_A) else 1)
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
		var fields: Dictionary = gate.get_meta("fields")
		if fields.get("gate_mode") == room.GateMode.SHORTCUT:
			room.unlock_key_channel(str(fields.channel))
	hero.sound("gate_open")

func _physics_process(dt: float) -> void:
	clock += dt
	wind_age += dt
	for i in range(snuffs.size()-1,-1,-1):
		snuffs[i].age += dt
		if snuffs[i].age > .8:
			snuffs.remove_at(i)
	if zone == "C":
		update_grid(dt)
		update_shaft_lift(dt)
	elif zone == "A":
		if last_heading != rotors.A.direction:
			last_heading = rotors.A.direction
			wind_age = 0.0
		update_fog(dt)
	elif zone == "B":
		update_breath_wind(dt)
		_blow_out_exposed()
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
			sw.external_control = true
			sw.hide()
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
		b_fog_layer.bind_shots(room, hero)
		_update_fog_lit()

func _at_b_handle() -> bool:
	return hero.is_on_floor() and absf(hero.position.x-b_lever_pos.x)<=22.0 and absf(hero.position.y-b_lever_pos.y-8.0)<=14.0

func _control_b(event: InputEvent) -> bool:
	# 与壁画房同一套手感：站到拉杆旁按 E 扶住，A/D 把扇头转到下一个朝向，再按 E 松手。
	if not event is InputEventKey or not event.pressed or event.echo:
		return active == "B"
	if GameKeys.matches(event, KEY_E):
		if active == "B":
			active = ""
			# 松手时把 E 记成仍按着，免得同一帧又被拉杆判成一次拨动。
			hero.set("_e_was_down", true)
			hero.set_physics_process(true)
			return true
		if _at_b_handle():
			active = "B"
			hero.velocity = Vector2.ZERO
			hero.set_physics_process(false)
			return true
		return false
	if active == "B" and event.physical_keycode in [GameKeys.code(KEY_A), GameKeys.code(KEY_D)]:
		var step := 1 if GameKeys.matches(event, KEY_A) else -1
		var next_aim := clampi(b_aim + step, 0, B_AIMS.size() - 1)
		if next_aim == b_aim:
			return true
		b_aim = next_aim
		wind_age = 0.0
		b_dir = B_AIMS[b_aim].normalized()
		if is_instance_valid(b_fog_layer):
			b_fog_layer.set_aim(b_dir)
		hero.sound("plate_press")
		return true
	return active == "B"

func _in_wind(candle: Area2D) -> bool:
	return is_instance_valid(b_fog_layer) and b_fog_layer.in_wind(candle.position + Vector2(0, -9))

func _blow_out_exposed() -> void:
	for candle in b_candles:
		if candle.get_meta("lit", false) and _in_wind(candle):
			lit.erase(int(candle.get_meta("fields").abc_index))
			_flash(candle,false)
			_finish_snuff(candle)
			room.pixel_burst(self, candle.position + Vector2(0, -12), Color("#c9a6ff"), -9.0)

func _hit_b(candle: Area2D) -> void:
	if solved or b_busy or candle.get_meta("lit", false):
		return
	_blow_out_exposed()
	if _in_wind(candle):
		_flash(candle,false)
		room.pixel_burst(self, candle.position + Vector2(0, -12), Color("#c9a6ff"), -9.0)
		hero.sound("puffer_deflate", -9.0)
		return
	room._set_candle_lit(candle)
	hero.sound("shrimp_ignite_candle")
	lit.append(int(candle.get_meta("fields").abc_index))
	_update_fog_lit()
	if lit.size() == ORDER.size():
		if lit == ORDER:
			open_gate()
		else:
			b_busy = true
			hero.sound("puffer_deflate", -4.0)
			for wick in b_candles:
				if wick.get_meta("lit", false):
					room.pixel_burst(self, wick.position + Vector2(0, -12), Color("#b98cff"), -8.0)
					_flash(wick,true)
					_finish_snuff(wick)
			lit.clear()
			# Ignore remaining targets in this same shot.
			set_deferred("b_busy", false)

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

# 教学阵沿用 32px 步长。两座独立风室按实际整砖截风，包含步长中间的格。
func _intro_air(p: Vector2) -> bool:
	var grid = room.grid
	var cell := Vector2i(((p - Vector2(grid.terrain.position)) / 16.0).floor())
	if not Rect2i(0, 0, grid._terrain_w, grid._terrain_h).has_point(cell):
		return false
	if grid._terrain_raw[cell.y * grid._terrain_w + cell.x] != 0:
		return false
	for pane in room.by_kind.get("GlassWall", []):
		if Rect2(pane.position - pane.box_size * 0.5, pane.box_size).has_point(p):
			return false
	return true

func update_grid(dt: float) -> void:
	coverage.clear()
	beams.clear()
	for id in rotors:
		var rotor = rotors[id]
		var start: Vector2 = rotor.position
		var tip := start
		for step in range(1,7):
			var p := start + Vector2(DIR[rotor.direction]) * (32 * step)
			if intro_grid:
				if not _intro_air(tip.lerp(p, 0.5)) or not _intro_air(p):
					break
			elif p.x < 160 or p.x > 352 or p.y < 24 or p.y > 216:
				break
			if rotors.values().any(func(other): return other.position == p):
				break
			tip = p
			for number in fans:
				if fans[number] == p: coverage[number] = true
		beams[id] = tip
	for number in fans:
		fan_speed[number] = move_toward(fan_speed.get(number,0.0),1.0 if coverage.has(number) else 0.0,dt*5)
		fan_angle[number] = fmod(fan_angle.get(number, 0.0) + dt * 5.0 * fan_speed[number], TAU)
	for i in gate_wheels.size():
		var number := i + 1
		var turning := coverage.has(number)
		var dial := gate_wheels[i]
		dial.texture = Wheel.wheel(9, fan_angle[number] if turning else 0.0, turning)
		dial.self_modulate = Color.WHITE if turning else Color("#96a2af")
	var required := 2 if intro_grid else 9
	held = held + dt if coverage.size() == required else 0.0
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
			var ripple := sin(x*.43+sin(y*.33)*1.8)*5.0+cos(y*.53-x*.24)*3.0
			if distance <= 0 or absf(delta.cross(ray)) > minf(132.0, 20.0+distance*.9)+ripple:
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
		var backfill: PackedFloat32Array = field.backfill
		var reach := fog_reach(field, int(rotors["A"].direction))
		for y in img.get_height():
			for x in img.get_width():
				var i := y*img.get_width()+x
				var in_wind := reach[i] >= 0
				age[i] = maxf(0,age[i])+dt if in_wind else minf(0,age[i])-dt
				var color := img.get_pixel(x,y)
				if in_wind and age[i] >= reach[i]/192.0 + .085*sin(x*.71+sin(y*.54)*2.0):
					color.a = move_toward(color.a,0,dt/.65)
				elif not in_wind and age[i] <= -backfill[i]:
					color.a = move_toward(color.a,1,dt/.95)
				img.set_pixel(x,y,color)
		field.age = age
		field.texture.update(img)
		B_FOG.stir(field.surface,Vector2(DIR[last_heading]).normalized(),clock,12.0+wind_age*192.0)

# 每个风口与其拉杆共用同一枚像素刻纹。形状和频道顺序不变。
const SIGILS := [
	["...###...", ".##...##.", ".#.....#.", "#.......#", "#.......#", "#.......#", ".#.....#.", ".##...##.", "...###..."],
	["....#....", "...###...", "...#.#...", "..##.##..", "..#...#..", ".##...##.", ".#.....#.", "#########", "........."],
	["....#....", "...#.#...", "..#...#..", ".#.....#.", "#.......#", ".#.....#.", "..#...#..", "...#.#...", "....#...."],
	["....#....", "....#....", "....#....", "....#....", "#########", "....#....", "....#....", "....#....", "....#...."],
	["...####..", ".##....#.", ".#.......", "#........", "#........", "#........", ".#.......", ".##....#.", "...####.."],
]

func symbol(p: Vector2, index: int, color: Color) -> void:
	if zone == "C":
		var origin := p.round()-Vector2(4,4)
		for y in 9:
			for x in 9:
				if SIGILS[index][y][x] != "#":
					continue
				var q := origin+Vector2(x,y)
				draw_rect(Rect2(q,Vector2(1,2)), color.darkened(.62))
				draw_rect(Rect2(q,Vector2.ONE), color.lightened(.24 if y < 3 else .0))
		return
	match index:
		0: draw_arc(p,4,0,TAU,12,color)
		1: draw_polyline(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,4),p+Vector2(-5,4),p+Vector2(0,-5)]),color)
		2: draw_polyline(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,0),p+Vector2(0,5),p+Vector2(-5,0),p+Vector2(0,-5)]),color)
		3:
			draw_line(p-Vector2(5,0),p+Vector2(5,0),color)
			draw_line(p-Vector2(0,5),p+Vector2(0,5),color)
		4: draw_arc(p,5,.65,TAU-.65,10,color)

# 东侧壁龛残烛用蜡沿的微光指路，点亮后让位给原本的火焰。
func _draw_wick_glints() -> void:
	for candle in room.by_kind.get("PurpleCandle", []):
		var fields: Dictionary = candle.get_meta("fields")
		if candle.get_meta("lit", false) or not fields.get("decorative_only", false) or not fields.get("skull_candle", false):
			continue
		var lip: Vector2 = (candle.position - Vector2(1, 3)).round()
		var sparkle := pow(maxf(0.0, cos(clock * 2.8)), 5.0)
		draw_rect(Rect2(lip, Vector2(2, 1)), Color("#fff2cf"))
		draw_rect(Rect2(lip + Vector2(-3, 4), Vector2(2, 1)), Color("#b5d7df"))
		draw_rect(Rect2(lip + Vector2(-2, -1), Vector2(3, 1)), Color(0.74, 0.92, 1.0, sparkle))
		draw_rect(Rect2(lip + Vector2(-1, -2), Vector2(1, 3)), Color(1.0, 0.98, 0.86, sparkle))


func _draw() -> void:
	if zone == "A":
		_draw_wick_glints()
	for id in levers:
		var p: Vector2 = levers[id]
		if zone == "A":
			_draw_handle(p,active==id,hero.is_on_floor() and hero.position.distance_to(p)<=25.0)
			continue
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
		Controls.draw_handle(self, p, Vector2(-4 if active == id else 4,-4), tint)
		draw_rect(Rect2(p.round()+Vector2(-4,3),Vector2(8,3)), Wheel.INK)
		draw_rect(Rect2(p.round()+Vector2(-3,4),Vector2(6,1)), tint)
		symbol(p-Vector2(0,13),i,tint)
		symbol(rotors[id].position+Vector2(0,16),i,tint)
	for id in beams:
		var start: Vector2 = rotors[id].position
		var delta: Vector2 = beams[id]-start
		for i in range(int(delta.length()/13)):
			var p := start + delta.normalized() * (i*13+fmod(clock*35,13))
			draw_line(p,p+delta.normalized()*4,Color(TINT["ABCDE".find(id)],.8),2)
	for i in gate_wheels.size():
		var dial := gate_wheels[i]
		var hue: Color = TINT[3] if i == 0 else TINT[1]
		var lit_now := coverage.has(i+1)
		draw_rect(Rect2(dial.position-Vector2(10,9),Vector2(20,19)),Wheel.INK)
		draw_rect(Rect2(dial.position+Vector2(-6,9),Vector2(12,2)),hue if lit_now else hue.darkened(0.65))
		if lit_now:
			draw_rect(Rect2(dial.position+Vector2(-3,9),Vector2(6,1)),Wheel.PEARL)
	for number in fans:
		var p: Vector2 = fans[number]
		var lit := coverage.has(number)
		draw_texture(Wheel.wheel(11, fan_angle.get(number, 0.0), lit), p - Vector2(11, 11))
	if zone == "A" and last_heading >= 0 and not fog.is_empty():
		var origin: Vector2 = rotors.A.position
		var dir := Vector2(DIR[rotors.A.direction]).normalized()
		_draw_plume(origin,dir,12,227,fog[0].rect)
	if zone == "B":
		if b_fan_pos != Vector2.ZERO:
			_draw_plume(b_fan_pos,b_dir,34,B_REACH,b_fog)
			draw_b_fan()
		# 只有被风扫开的格子里，烛台的刻纹才露出来；雾里的烛只留紫芒。
		for candle in b_candles:
			if not is_instance_valid(b_fog_layer):
				break
			if b_fog_layer.in_wind(candle.position + Vector2(0, -9)):
				var id := int(candle.get_meta("fields").abc_index)
				symbol(candle.position + Vector2(0, 14), [2, 1, 0, 2, 1][id - 1], Color.WHEAT)
		if b_lever:
			_draw_handle(b_lever_pos+Vector2(0,2),active=="B",_at_b_handle())
		for effect in snuffs:
			_draw_snuff(effect)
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
	var p := b_fan_pos.round()
	# 铜箍悬梁与两侧散热鳃，骨叶嵌入圆形轴承。
	for side in [-1, 1]:
		var x: float = p.x + side * 20
		draw_rect(Rect2(x - 3, 12, 6, p.y - 30), Wheel.INK)
		draw_rect(Rect2(x - 2, 12, 4, p.y - 30), Wheel.RIM.darkened(0.4))
		draw_rect(Rect2(x - 2, 12, 1, p.y - 30), Wheel.RIM)
		for y in [16, 20, 35, 39]:
			draw_rect(Rect2(x - 4, y, 8, 3), Wheel.SHADE)
			draw_rect(Rect2(x - 3, y, 6, 1), Wheel.GOLD)
		for i in 4:
			var width := 8 - i
			var fin := p + Vector2(side * (31 - i), i * 6 - 12)
			draw_rect(Rect2(fin - Vector2(width, 2), Vector2(width * 2, 5)), Wheel.INK)
			draw_rect(Rect2(fin - Vector2(width - 1, 1), Vector2(width * 2 - 2, 3)), Wheel.BRASS)
			draw_rect(Rect2(fin - Vector2(width - 1, 1), Vector2(width * 2 - 3, 1)), Wheel.GOLD)
	draw_texture(Wheel.wheel(31, b_fan_spin, true), p - Vector2(31, 31))
	for i in B_AIMS.size():
		var mark: Vector2 = (p + B_AIMS[i].normalized() * 31.0).round()
		draw_rect(Rect2(mark - Vector2(2, 2), Vector2(4, 4)), Wheel.INK)
		draw_rect(Rect2(mark - Vector2.ONE, Vector2(2, 2)), Wheel.GOLD if i == b_aim else Wheel.RIM)
	# 逐排绘制喇叭口，末端亮边只对准实际风向。
	draw_set_transform(p, b_dir.angle())
	for i in 15:
		var h := 5 + floori(i * 0.25)
		draw_rect(Rect2(21 + i, -h - 1, 1, h * 2 + 2), Wheel.INK)
		draw_rect(Rect2(21 + i, -h, 1, h * 2), Wheel.SHADE)
		draw_rect(Rect2(21 + i, -h + 1, 1, h), Wheel.BRASS)
		draw_rect(Rect2(21 + i, -h + 1, 1, 1), Wheel.GOLD)
	for i in [23, 28, 33]:
		var h: int = 6 if i == 23 else 8
		draw_rect(Rect2(i, -h, 2, 2 * h), Wheel.GOLD)
		draw_rect(Rect2(i, 1, 2, h - 1), Wheel.BRASS)
	draw_rect(Rect2(35, -6, 2, 12), Wheel.INK)
	draw_rect(Rect2(36, -5, 1, 10), Wheel.JADE)
	draw_set_transform(Vector2.ZERO)

func _draw_handle(p: Vector2, gripping: bool, near: bool) -> void:
	var tint: Color = TINT[0].lightened(.3 if gripping else .0)
	p = p.round()
	draw_rect(Rect2(p+Vector2(-8,3),Vector2(16,5)),Color("#251e31"))
	draw_rect(Rect2(p+Vector2(-6,4),Vector2(12,2)),tint.darkened(.32))
	for i in 10:
		var q := p+Vector2(roundi(i*.5)*(-1 if gripping else 1),4-i)
		draw_rect(Rect2(q-Vector2.ONE,Vector2(3,2)),tint)
		if i==9:
			draw_rect(Rect2(q-Vector2(2,2),Vector2(5,4)),tint)
			draw_rect(Rect2(q-Vector2(1,2),Vector2(3,1)),Color("#ffefc6"))
	if gripping:
		for i in 3:
			KEYS.draw_keycap(self,p+Vector2(-21+15*i,-32),["A","E","D"][i],1.0,tint,i==1)
	elif near and active.is_empty():
		KEYS.draw_keycap(self,p+Vector2(-8,-32),"E",1.35,tint)

func _draw_plume(origin: Vector2,dir: Vector2,start: float,reach: float,bounds: Rect2) -> void:
	var across := Vector2(-dir.y,dir.x)
	var speed := 192.0 if zone=="A" else 360.0
	for lane in range(-3,4):
		for j in 6:
			var head := start+fposmod(clock*(112.0+lane*6.0)+lane*21+j*(reach-start)/6.0,reach-start)
			if head>start+wind_age*speed:
				continue
			for i in 15:
				var d := head-i
				if d<start:
					break
				var drift := sin(d*.053-clock*4.8+lane)*minf(3,d*.025)
				var pos := (origin+dir*d+across*(lane*(1.8+(d-start)*.077)+drift)).round()
				if not bounds.has_point(pos):
					continue
				if zone=="A":
					var uv: Vector2 = (pos-bounds.position)/bounds.size
					var img: Image = fog[0].image
					var index := floori(uv.x*img.get_width())+floori(uv.y*img.get_height())*img.get_width()
					if fog[0].paths[last_heading][index]<0:
						continue
				var alpha := (.9-i*.055)*(1.0-d/reach*.84)
				draw_rect(Rect2(pos,Vector2.ONE),Color(.62,.94,1.0,alpha))

func _flash(candle: Area2D, wrong: bool) -> void:
	snuffs.append({"at":candle.position-Vector2(0,13),"dir":b_dir,"age":0.0,"wrong":wrong})

func _draw_snuff(fx: Dictionary) -> void:
	var p: Vector2 = fx.at
	var t: float = fx.age/.8
	var d: Vector2 = fx.dir
	if fx.wrong:
		for i in 12:
			var ray := Vector2.from_angle(i*TAU/12.0)
			for j in 4:
				var point := p+ray*(5+sqrt(t)*18-j)
				draw_rect(Rect2(point.round(),Vector2(2,2)),Color(1,.33,.23,1-t))
	for i in 12:
		var u := maxf(t-i*.035,0)
		var point := p+Vector2(sin(u*10+i*.17)*2,-16*u)
		if not fx.wrong:
			point += d*(u*38)
		var col := Color(1,.77,.36,1-t) if t<.2 else Color(.78,.83,.94,1-t)
		draw_rect(Rect2(point.round(),Vector2(2,2)),col)
