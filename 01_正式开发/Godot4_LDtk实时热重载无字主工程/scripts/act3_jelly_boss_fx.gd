extends Node2D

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
		return boss
	var part := Part.new()
	part.role = f.role
	part.index = int(f.get("index", 0))
	part.extent = size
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
	if game and "saved_unlocked_channels" in game and game.saved_unlocked_channels.has(key):
		used.fill(true)
		_enter(State.DEFEATED)

func _switch_at_feet() -> int:
	if hero.is_on_floor():
		var feet := to_local(hero.global_position)
		for plate in switches:
			var r := plate.bounds()
			if absf(feet.y-r.end.y) <= 2*S and absf(feet.x-r.get_center().x) <= r.size.x*0.5:
				return plate.index
	return -1

func _enter(next: State) -> void:
	state = next
	elapsed = 0.0
	if state == State.DISCHARGE:
		discharged = false
	elif state == State.DEFEATED:
		seal.body.collision_layer = 0

static func can_break_spike(mode: State, held: int, tooth: int, broken: bool, contact: bool) -> bool:
	return mode == State.WEAK and held == tooth and not broken and contact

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
		used[active] = true
		_enter(State.HIT)
		hero._shake(3.2, 0.18)

func _physics_process(delta: float) -> void:
	if not seal:
		_bind_parts()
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
	queue_redraw()

func _stroke(a: Vector2, b: Vector2, ink: Color) -> void:
	draw_line(a.round(), b.round(), ink, 1.0, false)

func _draw_jet(part: Part) -> void:
	var r := part.bounds()
	var on := active == part.index
	var ink := Color("#588e9e") if on else Color("#345365")
	for x in range(roundi(r.position.x), roundi(r.end.x), 9):
		for y: float in [r.position.y, r.end.y]:
			_stroke(Vector2(x,y), Vector2(x+3,y), ink)
	for y in range(roundi(r.position.y), roundi(r.end.y), 9):
		for x: float in [r.position.x, r.end.x]:
			_stroke(Vector2(x,y), Vector2(x,y+3), ink)
	if on:
		var dir: Vector2 = DIRECTIONS[part.index]
		var side := dir.orthogonal()
		var length := r.size.y if dir.y else r.size.x
		var start := r.get_center() - dir*length*0.5
		for lane: int in [-1, 0, 1]:
			for i in range(0, int(length), 36):
				var wave: float = fposmod(float(i) + clock * 55.0 + float(lane) * 12.0, length - 14.0)
				var p: Vector2 = start + dir * (wave + 12.0) + side * (float(lane) * 10.0 + roundf(sin(wave * 0.04 + clock) * 2.0))
				_stroke(p-dir*10, p, Color("#87d9d5"))
				_stroke(p-dir*3+side*3,p,Color("#b2f0df"))
				_stroke(p-dir*3-side*3,p,Color("#b2f0df"))

func _draw_spike(part: Part) -> void:
	var dir: Vector2 = DIRECTIONS[part.index]
	var side := dir.orthogonal()
	var r := part.bounds()
	var length := r.size.x if dir.y else r.size.y
	var depth := r.size.y if dir.y else r.size.x
	var base := r.get_center() + dir*depth*0.5
	for i in 5:
		var mid := base + side*(float(i-2)*length/5)
		var broken: bool = used[part.index]
		for d in (3 if broken else roundi(depth)):
			var half := maxf(0, 5-floorf(d*0.4))
			_stroke(mid-dir*d-side*half, mid-dir*d+side*half, Color("#576778") if broken else Color("#db919f"))
		if broken:
			_stroke(mid-dir*3,mid-dir*4+side*2,Color("#93e0c9"))

func _draw() -> void:
	if not seal:
		return
	for jet in jets:
		_draw_jet(jet)
	for platform in platforms:
		var r := platform.bounds()
		draw_rect(r,Color("#405471"))
		_stroke(r.position,r.position+Vector2(r.size.x-1,0),Color("#a6c9cf"))
		for x in range(roundi(r.position.x)+2, roundi(r.end.x)-2, 8):
			_stroke(Vector2(x,r.position.y+2),Vector2(x+2,r.position.y+4),Color("#697f94"))
	for plate in switches:
		PlateArt.draw_at(self, plate.bounds(), active == plate.index)
	for spike in spikes:
		_draw_spike(spike)
	if state == State.DEFEATED:
		return
	var gate := seal.bounds()
	draw_rect(gate,Color("#13314c"))
	# 三枚浮雕各自对应一个用过的刺床。图案从门内侧展开。
	for n in 3:
		_emblem((gate.get_center()+Vector2(-8,-12+(n-1)*15)).round(),used[n])
	var clue := origin+Vector2(70,123)
	_emblem(clue,true)
	for i in 4:
		draw_rect(Rect2(clue+Vector2(8+i*3,-1),Vector2(2,2)),Color("#79b9bf"))
		for side in [-1,1]:
			draw_rect(Rect2(clue+Vector2(14+i,side*(4-i)),Vector2.ONE),Color("#90dfe1"))
	for i in 3:
		for j in 5:
			draw_rect(Rect2(clue+Vector2(21+j,i*6-6-j/2),Vector2(1,j+1)),Color("#e69894"))
	var tint: Color = [Color("#ba97d7"),Color("#efcd80"),Color("#bff3ff"),Color("#81889e"),Color("#e7c2ce")][state]
	if state == State.HIT and used.count(true) == 3:
		tint.a = maxf(0,1-elapsed/2.0)
	var p := center.round()
	if state in [State.WARNING, State.DISCHARGE]:
		var flash := state == State.DISCHARGE
		var ink := Color("#d5faff") if flash else Color("#f4ce79")
		for i in 64:
			if flash or i%2 == 0:
				var angle := TAU*i/64
				_stroke(p+Vector2.from_angle(angle)*RADIUS,p+Vector2.from_angle(angle+TAU/64)*RADIUS,ink)
		for i in 8:
			var angle := TAU*i/8 + floorf(clock*9)*0.06
			var radius := RADIUS if flash else 24.0
			var bend := p+Vector2.from_angle(angle+0.16)*radius*0.65
			_stroke(p+Vector2.from_angle(angle)*14,bend,ink)
			_stroke(bend,p+Vector2.from_angle(angle)*radius,ink)
	for i in range(-3,4):
		for y in range(18-2*(absi(i)%3)):
			var dx := roundf(sin(clock*4.0+y*0.27+i)*y*0.24)
			var at := p+Vector2(i*4+dx,3+y)
			draw_rect(Rect2(at,Vector2(2,1)),tint.darkened(y*0.022))
			if y==15:
				draw_rect(Rect2(at,Vector2(2,2)),tint.lightened(0.5))
	for y in range(-16,5):
		var half := roundi(19*sqrt(maxf(0,1-pow((y+1)/16.0,2))))
		var band := p+Vector2(-half,y)
		draw_rect(Rect2(band-Vector2.RIGHT,Vector2(half*2+3,1)),tint.darkened(0.62))
		draw_rect(Rect2(band,Vector2(half*2+1,1)),tint.darkened(0.12+(y+16)*0.018))
		if half>=5 and y<0:
			draw_rect(Rect2(band+Vector2(2,0),Vector2(3,1)),tint.lightened(0.48))
	for i in range(-3,4):
		draw_rect(Rect2(p+Vector2(i*5-2,1+absi(i)%2),Vector2(4,3)),tint.lightened(0.45))
	for x in [-6,4]:
		draw_rect(Rect2(p+Vector2(x,-7),Vector2(3,5)),tint.darkened(0.78))
		draw_rect(Rect2(p+Vector2(x,-7),Vector2(2,2)),tint.lightened(0.85))

func _emblem(at:Vector2, lit:bool) -> void:
	var color := Color("#7affeb") if lit else Color("#9c93ac")
	draw_rect(Rect2(at-Vector2(7,7),Vector2(14,14)),Color("#102236"))
	for j in 5:
		var span := mini(5,2+j)
		draw_rect(Rect2(at+Vector2(-span,j-5),Vector2(span*2,1)),color)
	draw_rect(Rect2(at-Vector2(3,3),Vector2(6,2)),Color("#184154") if not lit else Color("#e2fffe"))
	for x in [-4,-1,2]:
		draw_rect(Rect2(at+Vector2(x,1),Vector2(2,5 if x==-1 else 3)),color)
