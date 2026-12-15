extends Node2D

const Ritual := preload("res://scripts/act3_jelly_ritual.gd")
const Fangs := preload("res://scripts/act3_jelly_fangs.gd")
const PlateArt := preload("res://scripts/pressure_plate_art.gd")
const Grid := preload("res://scripts/room_grid.gd")
const Player := preload("res://scripts/player.gd")
const S := 16.0 / 30.0
const SPEED := 95.0 * S
const WIND_SPEED := 310.0 * S
const RADIUS := 112.0 * S
const TRIGGER := 135.0 * S
const DURATIONS := [0.0, 2.5, 1.0, 7.0, 2.0]
const DIRECTIONS := [Vector2.RIGHT, Vector2.LEFT, Vector2.UP]
enum State { CHASE, WARNING, DISCHARGE, WEAK, HIT, DEFEATED }

class Part extends Node2D:
	var role: String
	var index: int
	var extent: Vector2
	var body: StaticBody2D
	var teeth_area: Area2D

	func bounds() -> Rect2:
		return Rect2(position - extent*0.5, extent)

var state := State.CHASE
var elapsed := 0.0
var clock := 0.0
var active := -1
var used: Array[bool] = [false, false, false]
var discharged := false
var origin: Vector2
var center: Vector2
var hero: Player
var room: Node2D
var platforms: Array[Part] = []
var switches: Array[Part] = []
var jets: Array[Part] = []
var spikes: Array[Part] = []
var seal: Part
var rite: Ritual


# 伞盖只影响外观。瞄准点、受击距离和放电半径由物理控制器决定。
const BELL := preload("res://scripts/act3_jelly_bell.gdshader")
const VAULT := preload("res://scripts/act3_jelly_vault.gdshader")
const PALETTES := [
	[Color("#261455"), Color("#9750ed"), Color("#f29bff"), Color("#83ffff")],
	[Color("#551742"), Color("#ef5b46"), Color("#ffc662"), Color("#fff6b6")],
	[Color("#312585"), Color("#55dfff"), Color("#e0ffff"), Color.WHITE],
	[Color("#182854"), Color("#448294"), Color("#75dfc7"), Color("#c8ffdb")],
	[Color("#602347"), Color("#ed507f"), Color("#ffccda"), Color.WHITE],
]
var bell: ColorRect
var vault: ColorRect
var motion := 0.0
var drift := 0.0
var last_palette := -1

func _art_layer(shader: Shader, extent: Vector2, depth: int) -> ColorRect:
	var layer := ColorRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.size = extent
	layer.z_index = depth
	layer.material = ShaderMaterial.new()
	layer.material.shader = shader
	add_child(layer)
	return layer

func _setup_art(extent: Vector2) -> void:
	var lit := CanvasItemMaterial.new()
	lit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = lit
	vault = _art_layer(VAULT, extent, -4)
	vault.position = origin
	vault.material.set_shader_parameter("extent", extent)
	bell = _art_layer(BELL, Vector2(96, 96), 1)
	bell.visible = false

func _animate(delta: float, previous: Vector2) -> void:
	var weak := state == State.WEAK
	var glow := 0.55
	if state == State.DISCHARGE:
		glow = 1.55
	elif state == State.DEFEATED:
		glow = 0.0
	vault.material.set_shader_parameter("phase", clock)
	vault.material.set_shader_parameter("focus", center-origin)
	vault.material.set_shader_parameter("flare", glow)
	bell.visible = state != State.DEFEATED
	if not bell.visible:
		return
	if last_palette != state:
		last_palette = state
		var names := [&"shade", &"body", &"light", &"edge"]
		for i in names.size():
			bell.material.set_shader_parameter(names[i], PALETTES[state][i])
		bell.material.set_shader_parameter("dormant", weak or state == State.HIT)
	var speed := 1.6 if weak else 4.0
	if state == State.WARNING:
		speed = 5.0 + 4.0 * elapsed
	motion += delta * speed
	drift = lerpf(drift, clampf((previous.x-center.x) / maxf(delta, 0.0001) * 0.16, -12, 12), 1.0-exp(-6.0*delta))
	var squeeze := 0.5 + sin(motion)*0.5
	if weak:
		squeeze *= 0.22
	elif state == State.HIT:
		squeeze = 1.0 - elapsed*0.4
	bell.position = center.round() - bell.size*0.5
	bell.material.set_shader_parameter("phase", motion)
	bell.material.set_shader_parameter("squeeze", squeeze)
	bell.material.set_shader_parameter("drift", drift)
	var fading := state == State.HIT and used.count(true) == 3
	bell.material.set_shader_parameter("opacity", 1.0 - elapsed / DURATIONS[State.HIT] if fading else 1.0)

static func configure(pos: Vector2, size: Vector2, f: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	if f.get("role", "controller") == "controller":
		var boss := new()
		boss.origin = pos - size*0.5
		boss.center = boss.origin + Vector2(480,125)*S
		boss.hero = player
		boss.room = owner_room
		boss.set_meta("room_space", true)
		boss.process_physics_priority = 2
		boss.z_index = 3
		boss._setup_art(size)
		return boss
	var part := Part.new()
	part.role = f.role
	part.index = int(f.get("index", 0))
	part.extent = size
	if part.role == "spike":
		part.teeth_area = Area2D.new()
		part.teeth_area.collision_layer = 4
		part.teeth_area.collision_mask = 0
		part.teeth_area.monitoring = false
		part.teeth_area.add_to_group("spike_side")
		Grid.collision(part.teeth_area, size)
		part.add_child(part.teeth_area)
	if part.role in ["platform", "seal"]:
		part.body = StaticBody2D.new()
		part.body.set_meta("surface", "hard_rough")
		var platform := part.role == "platform"
		if platform:
			part.body.add_to_group("one_way")
			part.body.add_to_group("safe_floor")
		Grid.collision(part.body, size, Vector2.ZERO, platform)
		part.add_child(part.body)
	return part

func _ready() -> void:
	_bind_parts.call_deferred()

func _bind_parts() -> void:
	if seal:
		return
	platforms.resize(7)
	switches.resize(3)
	jets.resize(3)
	spikes.resize(3)
	for node in room.by_kind.Act3JellyBoss:
		var part := node as Part
		if not part:
			continue
		match part.role:
			"platform": platforms[part.index] = part
			"switch": switches[part.index] = part
			"jet": jets[part.index] = part
			"spike": spikes[part.index] = part
			"seal": seal = part
	var game := get_tree().current_scene
	var key := str(room.level.identifier) + ":perm_jelly_v3"
	var flags: Dictionary = game.saved_unlocked_channels if game and "saved_unlocked_channels" in game else {}
	if flags.has(key):
		for tooth in spikes:
			_retract_spike(tooth)
		_enter(State.DEFEATED)
	rite = Ritual.mount(self, flags)
	if rite == null and state != State.DEFEATED:
		get_node("/root/AudioManager").start_encounter(self, "09_jelly")
	queue_redraw()

func blocks_return() -> bool:
	if state == State.DEFEATED:
		return false
	if rite == null:
		return true
	return rite.unlocked and rite.candles.all(func(candle): return candle.get_meta("lit", false))

func _switch_at_feet() -> int:
	if hero.is_on_floor():
		var feet := to_local(hero.global_position)
		for plate in switches:
			var r := plate.bounds()
			if absf(feet.y-r.end.y) <= 2*S and absf(feet.x-r.get_center().x) <= r.size.x*0.5:
				return plate.index
	return -1

func _enter(next: State) -> void:
	match next:
		State.WARNING: hero.sound("jelly_charge")
		State.DISCHARGE: hero.sound("jelly_arc")
		State.WEAK: hero.sound("jelly_weak")
		State.HIT: hero.sound("jelly_fracture")
		State.DEFEATED:
			if state == State.HIT:
				hero.sound("boss_release")
			get_node("/root/AudioManager").end_encounter(self)
	state = next
	elapsed = 0.0
	if state == State.DISCHARGE:
		discharged = false
	elif state == State.DEFEATED:
		seal.body.collision_layer = 0

static func can_break_spike(mode: State, held: int, tooth: int, broken: bool, contact: bool) -> bool:
	return mode == State.WEAK and held == tooth and not broken and contact

func _retract_spike(tooth: Part) -> void:
	used[tooth.index] = true
	tooth.teeth_area.collision_layer = 0
	tooth.teeth_area.remove_from_group("spike_side")

func _wind_hit(delta: float) -> void:
	if active < 0:
		return
	var jet: Part = jets[active]
	if not jet.bounds().grow(20*S).has_point(center):
		return
	var direction: Vector2 = DIRECTIONS[active]
	var spike: Part = spikes[active]
	var target := spike.bounds()
	center += direction*WIND_SPEED*delta
	# Threshold is ten reference pixels before the toothed face. Orthogonal
	# overlap must also hold: touching a different set of teeth earns nothing.
	var margin := (direction.abs()*10 + direction.orthogonal().abs()*20)*S
	var contact := Rect2(target.position-margin, target.size+2*margin).has_point(center)
	if can_break_spike(state, active, spike.index, used[active], contact):
		_retract_spike(spike)
		_enter(State.HIT)
		hero._shake(3.2, 0.18)

# 烛火齐亮后，独眼浮雕过渡为伞盖。完全显形之前不计追击和放电时间。
func _awaken(delta: float) -> void:
	var prev_rise := rite.rise
	rite.step(delta, to_local(hero.body_rect().get_center()))
	if prev_rise == 0.0 and rite.rise > 0.0:
		hero.sound("jelly_rise")
	vault.material.set_shader_parameter("phase", rite.t)
	vault.material.set_shader_parameter("focus", rite.eye - origin)
	vault.material.set_shader_parameter("flare", 0.35 + rite.rise * 1.6)
	if rite.fires >= 2:
		vault.modulate = Color.WHITE.lerp(Color(0.23, 0.21, 0.43), 1.0 - smoothstep(0.22, 0.66, rite.rise))
	if rite.rise > 0.27:
		var emerge := smoothstep(0.27, 0.73, rite.rise)
		center = rite.eye + Vector2(0, 6 - 24 * emerge)
		_animate(delta, center)
		bell.pivot_offset = bell.size * 0.5
		bell.scale = Vector2.ONE * (1.0 + 1.25 * (1.0 - emerge) + 0.24 * sin(emerge * PI))
		bell.modulate.a = smoothstep(0.27, 0.48, rite.rise)
	if rite.rise >= 1.0:
		get_node("/root/AudioManager").start_encounter(self, "09_jelly")
		rite.queue_free()
		rite = null
		bell.scale = Vector2.ONE

func _physics_process(delta: float) -> void:
	if not seal:
		_bind_parts()
	if rite != null:
		_awaken(delta)
		return
	var previous := center
	clock += delta
	active = _switch_at_feet()
	elapsed += delta
	var target := to_local(hero.body_rect().get_center())
	match state:
		State.CHASE, State.WARNING, State.DISCHARGE:
			var multiplier := 1.0
			if state == State.WARNING:
				multiplier = 0.7
			elif state == State.DISCHARGE:
				multiplier = 0.5
			center = center.move_toward(target, SPEED*multiplier*delta)
			var distance := center.distance_to(target)
			if state == State.CHASE and distance <= TRIGGER:
				_enter(State.WARNING)
			elif state == State.WARNING and elapsed >= DURATIONS[state]:
				_enter(State.DISCHARGE)
			elif state == State.DISCHARGE:
				if distance <= RADIUS and not discharged:
					discharged = true
					hero._hurt(2, "jelly_discharge", false)
				if elapsed >= DURATIONS[state]:
					_enter(State.WEAK)
		State.WEAK:
			_wind_hit(delta)
			if state == State.WEAK and elapsed >= DURATIONS[state]:
				_enter(State.CHASE)
		State.HIT:
			if elapsed >= DURATIONS[state]:
				if used.count(true) == 3:
					_enter(State.DEFEATED)
					room.unlock_key_channel("perm_jelly_v3")
				else:
					_enter(State.CHASE)
	center = center.clamp(origin + Vector2(40,40)*S, origin + Vector2(920,465)*S)
	_animate(delta, previous)
	queue_redraw()

func _stroke(a: Vector2, b: Vector2, ink: Color) -> void:
	draw_line(a.round(), b.round(), ink, 1.0, false)

func _draw_jet(part: Part) -> void:
	var r := part.bounds()
	if active != part.index:
		return
	var ink := Color("#74f2da", 0.67)
	for x in range(roundi(r.position.x), roundi(r.end.x), 9):
		for y: float in [r.position.y, r.end.y]:
			_stroke(Vector2(x,y), Vector2(x+3,y), ink)
	for y in range(roundi(r.position.y), roundi(r.end.y), 9):
		for x: float in [r.position.x, r.end.x]:
			_stroke(Vector2(x,y), Vector2(x,y+3), ink)
	var dir: Vector2 = DIRECTIONS[part.index]
	var side := dir.orthogonal()
	var length := r.size.y if dir.y else r.size.x
	var start := r.get_center() - dir*length*0.5
	var travel := maxf(1.0, length - 12.0)
	var count := maxi(1, roundi(travel / 44.0))
	for lane: int in [-1, 0, 1]:
		for i in count:
			var wave := fposmod(i * travel / count + clock*74.0 + lane*15.0, travel)
			var at := start + dir*(wave+10.0) + side*(lane*14.0 + sin(wave*0.075+lane)*2)
			_stroke(at-dir*9, at-dir*3, Color("#59bfbf", 0.54))
			if lane == 0:
				_stroke(at-dir*3+side*3, at, Color("#bcffee"))
				_stroke(at-dir*3-side*3, at, Color("#bcffee"))
			else:
				_stroke(at-dir*3, at, Color("#9af9ef", 0.84))

func _draw_platform(r: Rect2) -> void:
	var p := r.position.round()
	var w := roundi(r.size.x)
	draw_rect(Rect2(p, Vector2(w, 8)), Color("#0b162d"))
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(w-2, 4)), Color("#486187"))
	_stroke(p, p+Vector2(w-1, 0), Color("#aee5ed"))
	_stroke(p+Vector2(2, 2), p+Vector2(w-3, 2), Color("#283855"))
	for x in range(4, w-4, 8):
		var joint := p+Vector2(x, 3)
		draw_rect(Rect2(joint, Vector2(5, 3)), Color("#233451"))
		_stroke(joint, joint+Vector2(2, 2), Color("#7692a6"))
	for side in [1, -1]:
		var tip := p+Vector2(1 if side==1 else w-2, 1)
		for row in 8:
			var a := tip+Vector2(side*row, row)
			_stroke(a, a+Vector2(side*3, 0), Color("#1c344f"))
			_stroke(a, a+Vector2(side, 0), Color("#5f92a1"))
		draw_rect(Rect2(tip+Vector2(0 if side==1 else -1, 1), Vector2(2, 2)), Color("#c0ffff"))

func _draw_spike(part: Part) -> void:
	var dir: Vector2 = DIRECTIONS[part.index]
	var r := part.bounds()
	var teeth := Fangs.texture(Vector2i(r.size.round()), dir, used[part.index])
	var bed := r.get_center() + dir * Fangs.ROOT * 0.5
	draw_texture(teeth, (bed - teeth.get_size() * 0.5).round())
	if used[part.index] or active != part.index or state != State.WEAK:
		return
	var depth := r.size.y if dir.y else r.size.x
	var tip := r.get_center() - dir*(depth*0.5 + 5 + roundf(sin(clock*8.0)))
	for offset: int in [-1, 0, 1]:
		var arrow := tip + dir.orthogonal()*offset*14
		for sign_y in [-1, 1]:
			_stroke(arrow, arrow-dir*3+dir.orthogonal()*sign_y*3, Color("#8affea"))

func _direction_mark(plate: Part) -> void:
	var dir: Vector2 = DIRECTIONS[plate.index]
	var side := dir.orthogonal()
	var on := active == plate.index
	var p := plate.bounds().get_center() + Vector2(0,12)
	var ink := PlateArt.ACTIVE if on else PlateArt.IDLE
	if used[plate.index]:
		_stroke(p-Vector2(3, 0), p+Vector2(-1, 2), Color("#78d6c6"))
		_stroke(p+Vector2(-1, 2), p+Vector2(3, -2), Color("#78d6c6"))
		return
	for step in 2:
		var tip := p+dir*(step*4-1)
		for s in [-1,1]:
			_stroke(tip, tip-dir*2+side*s*2, ink)

func _draw_charge(p: Vector2) -> void:
	var flash := state == State.DISCHARGE
	var progress := 1.0 if flash else elapsed/DURATIONS[State.WARNING]
	var tick := floorf(clock*12.0)
	var hot := Color("#dbffff") if flash else Color("#ffbe61")
	# 外沿始终对应实际伤害半径，预警缺口按蓄力进度闭合。
	for i in 96:
		var a := TAU*i/96
		var b := TAU*(i+1)/96
		if i%3==0 or i < progress*96:
			var c := hot if i < progress*96 else Color("#ca7653")
			_stroke(p+Vector2.from_angle(a)*RADIUS,p+Vector2.from_angle(b)*RADIUS,c)
	var reach := (RADIUS-24.0)*(1.0 if flash else 0.18+progress*0.62)
	for i in 9:
		var dir := Vector2.from_angle(TAU*i/9+tick*0.072)
		var prev := p+dir*24
		for j in range(1,6):
			var bend := 0.0 if j==5 else sin(tick*5+i+j*9)*4.0
			var next := p+dir*(24.0+reach*j/5)+dir.orthogonal()*bend
			_stroke(prev,next,hot)
			if flash:
				_stroke(prev+Vector2.ONE,next+Vector2.ONE,Color("#5b91f2"))
			prev = next

func _draw() -> void:
	if not seal:
		return
	for jet in jets:
		_draw_jet(jet)
	for platform in platforms:
		_draw_platform(platform.bounds())
	for plate in switches:
		PlateArt.draw_at(self, plate.bounds(), active == plate.index)
		_direction_mark(plate)
	for spike in spikes:
		_draw_spike(spike)
	if state == State.DEFEATED:
		return
	var gate := seal.bounds()
	draw_rect(gate, Color("#13314c"))
	for x in [0, 3]:
		var start := gate.position + Vector2(x, 0)
		_stroke(start, start+Vector2(0,gate.size.y), Color("#64ddd8"))
	# 右下角留出血量图标的高度，门徽向上延伸到门框。
	for n in 3:
		var emblem := (gate.get_center()+Vector2(-9,-14+(n-1)*16)).round()
		draw_rect(Rect2(emblem-Vector2(8, 8),Vector2(16, 16)), Color("#65c5bf") if used[n] else Color("#385275"))
		_emblem(emblem,used[n])
	var p := center.round()
	if state in [State.WARNING, State.DISCHARGE]:
		_draw_charge(p)
	elif state == State.WEAK:
		# 七个光点逐秒熄灭，提示可吹动的剩余时间。
		for i in 7:
			var pos := p+Vector2((i-3)*5,-25+absi(i-3))
			draw_rect(Rect2(pos, Vector2(3,2)), Color("#96ffcc") if i+elapsed<7 else Color("#315269"))
	elif state == State.HIT:
		for i in 24:
			var a := Vector2.from_angle(i*2.4)
			var t := elapsed*(1.0+i%4*0.24)
			if t<1.0:
				var at := p + a*(22+37*t)+Vector2(0,24*t*t)
				_stroke(at,at+a*(4-3*t),Color(1.0,0.83,0.76,1.0-t))

func _emblem(at:Vector2, lit:bool) -> void:
	var color := Color("#7affeb") if lit else Color("#9c93ac")
	draw_rect(Rect2(at-Vector2(7,7),Vector2(14,14)),Color("#102236"))
	for j in 5:
		var span := mini(5,2+j)
		draw_rect(Rect2(at+Vector2(-span,j-5),Vector2(span*2,1)),color)
	draw_rect(Rect2(at-Vector2(3,3),Vector2(6,2)),Color("#184154"))
	draw_rect(Rect2(at-Vector2(1,3),Vector2(2,2)),Color("#e2fffe") if lit else color)
	for x in [-4,-1,2]:
		draw_rect(Rect2(at+Vector2(x,1),Vector2(2,5 if x==-1 else 3)),color)
