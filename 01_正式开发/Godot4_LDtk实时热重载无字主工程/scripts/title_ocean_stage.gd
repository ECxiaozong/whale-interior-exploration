extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 深海序幕与关卡共用 World、玩家、相机和点光源。时间和坐标均使用秒和世界像素。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const SWIM := preload("res://assets/ui/title_swim.png")
const PROPS := preload("res://assets/environment/props/props_sheet.png")
const SEA := preload("res://scripts/title_sea.gdshader")
const Whale3DPixelRig := preload("res://scripts/whale_3d_pixel_rig.gd")
const NIGHT := Color("#040712")
const CLIFF := Vector2(330,94)
const START_X := 426.0
const FRUIT_X := 376.0
const SURFACE_Y := 184.0
const SEA_HEIGHT := 684
const ROLL_T := 0.64
const BOUNCE_T := 1.35
const JUMP_T := 1.74
const FRUIT_SPLASH_T := 2.69
const SUBMERGE_T := 3.02
const LANDING := Vector2(267,SURFACE_Y)
const FRUIT_LANDING := Vector2(239,SURFACE_Y)
const HARD_CUT_T := 10.22
# Deepest band of the open throat in the 512×288 whale pass.
const GULLET := Vector2(287, 155)
const GULLET_OFFSET := GULLET - Vector2(256, 144)
const RINGS := [
	["+"], ["+#", "#."], [".+.", "#.#", ".-."],
	[".++.", "#..#", "-..#", ".--."],
	[".##+.", "#..+#", "-...#", "-...-", ".---."],
	["..##..", ".#..+.", "#...+#", "-....#", ".-..-.", "..--.."],
]

var player: CharacterBody2D
var camera: Camera2D
var hero_light: PointLight2D
var _swim_frames := SpriteFrames.new()
var clock := 0.0
var dive := 0.0
var throat := Vector2.ZERO
var pull := 0.0
var gape := 0.0
var _whale := Whale3DPixelRig.new()
var _distant := Whale3DPixelRig.new()
var _orange := Sprite2D.new()
var _ambient := CanvasModulate.new()
var _flow := Node2D.new()
var _shafts: Array[Sprite2D] = []
var _sea := ShaderMaterial.new()
var _fade := ColorRect.new()
var orange_pos := Vector2(FRUIT_X, cliff_y(FRUIT_X)-7)
var _kick_left := 0.0
var _puff_left := 0.0
var _jump_down := false
var _breath: Array[Vector3] = [] # x/y at emission, z = dive time
var _surge := 0.0
var _body_scale: Vector2
var _body_mask: int
var _aura_visible: bool

# 只在序幕对光柱横向取样。交替条纹振幅降到 60%，保留原光柱宽度和亮度。
static func _soft_shaft() -> ImageTexture:
	var original := Atmosphere.shaft_texture().get_image()
	var result := original.duplicate() as Image
	for y in original.get_height():
		for x in range(1, original.get_width() - 1):
			var sides := original.get_pixel(x - 1, y).a + original.get_pixel(x + 1, y).a
			var a := original.get_pixel(x, y).a * 0.8 + sides * 0.1
			result.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(result)

func _ready() -> void:
	name = "PrologueSeaStage"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ambient.color = Color(0.86, 0.92, 0.98)
	add_child(_ambient)
	var sea := ColorRect.new()
	sea.position.x = -8
	sea.size = Vector2(528, SEA_HEIGHT)
	sea.z_index = -8
	_sea.shader = SEA
	_sea.set_shader_parameter("sea_height",float(SEA_HEIGHT))
	_sea.set_shader_parameter("waterline",SURFACE_Y)
	sea.material = _sea
	add_child(sea)
	var surface := PointLight2D.new()
	surface.position = Vector2(295, SURFACE_Y-28)
	surface.color = Atmosphere.ACT_SHAFT[1]
	surface.energy = 0.52
	surface.texture = Atmosphere.light_texture()
	surface.texture_scale = 3.3
	add_child(surface)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var shaft_texture := _soft_shaft()
	for x in [174, 227, 240, 293, 318, 336, 379]:
		var shaft := Sprite2D.new()
		shaft.texture = shaft_texture
		shaft.material = add
		shaft.centered = false
		shaft.z_index = -4
		shaft.position = Vector2(x - 24, SURFACE_Y - 4.0)
		shaft.scale.y = 1.42 + (x % 5) * 0.13
		shaft.self_modulate = Atmosphere.ACT_SHAFT[1]
		add_child(shaft)
		_shafts.append(shaft)
	_orange.name = "FloatingOrange"
	_orange.texture = PROPS
	_orange.region_enabled = true
	_orange.region_rect = Rect2(208, 0, 16, 16)
	_orange.z_index = 2
	_orange.light_mask = 0
	_orange.hide()
	add_child(_orange)
	_distant.name = "CruisingWhale"
	_distant.canvas_size = Vector2i(152,96)
	_distant.pixel_scale = 1
	_distant.z_index = -3
	_distant.fog = 0.78
	_distant.yaw = -16
	_distant.view_height = 91.0
	_distant.focus = Vector3(15,0,0)
	_whale.name = "Leviathan"
	_whale.canvas_size = Vector2i(512, 288)
	_whale.pixel_scale = 1
	_whale.z_index = 1
	_whale.orthographic = false
	_whale.fov = 31.0
	_whale.focus = Vector3(-7,-4,0)
	_whale.hide()
	for rig in [_distant, _whale]:
		rig.mode = Whale3DPixelRig.LIVING
		rig.light_mask = 0
		add_child(rig)
		# advance() drives both cameras and poses from the same cutscene clock.
		rig.set_process(false)
	_flow.name = "Inhale"
	_flow.z_index = 2
	_flow.draw.connect(_eddies)
	add_child(_flow)
	_fade.position.x = -8
	_fade.size = sea.size
	_fade.z_index = 10
	_fade.color = Color(NIGHT, 0.0)
	add_child(_fade)

func bind_light(room: Node2D) -> void:
	if is_instance_valid(hero_light):
		return
	# The gameplay light normally lives under the suspended room's AtmosphereFX.
	if is_instance_valid(room.atmosphere):
		hero_light = room.atmosphere._hero_light
	if is_instance_valid(hero_light):
		hero_light.reparent(self)
	else:
		hero_light = PointLight2D.new()
		add_child(hero_light)
	hero_light.texture = Atmosphere.light_texture()
	hero_light.texture_scale = Atmosphere.HERO_RADIUS_SCALE
	hero_light.color = Atmosphere.ACT_HERO_LIGHT[1]
	hero_light.shadow_enabled = false
	hero_light.enabled = true

static func cliff_y(x: float) -> float:
	return CLIFF.y - floorf(41*smoothstep(CLIFF.x+12, START_X-4, x))

func place_on_cliff() -> void:
	player.position = Vector2(START_X,cliff_y(START_X))
	player.velocity = Vector2.ZERO
	player.show()
	_orange.show()
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	_body_scale = body.scale
	_body_mask = body.light_mask
	var aura := player.get_node("Visual/HeroGlowAura") as Sprite2D
	_aura_visible = aura.visible
	aura.hide()
	for i in 4:
		var pose := AtlasTexture.new()
		pose.atlas = SWIM
		pose.region = Rect2(i * 56, 0, 56, 56)
		pose.filter_clip = true
		_swim_frames.add_frame(&"default", pose)
	body.sprite_frames = player.BASE
	body.play(&"idle")
	body.rotation = 0.0
	body.light_mask = 0
	body.scale = Vector2.ONE
	body.position = Vector2(-16, -30)
	body.modulate = Color.WHITE
	body.flip_v = false
	body.flip_h = true
	body.offset = Vector2.ZERO
	player.get_node("Visual/Hat").hide()
	player.get_node("Visual").transform = Transform2D.IDENTITY

func begin_dive() -> void:
	player.get_node("Visual/Body").pause()
	_jump_down = Input.is_action_pressed("wr_jump")

func end_dive() -> void:
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	body.scale = _body_scale
	body.light_mask = _body_mask
	body.sprite_frames = player.BASE
	body.position = Vector2(-16, -31) * body.scale
	body.flip_h = player.facing < 0
	body.play(&"idle")
	player.get_node("Visual/HeroGlowAura").visible = _aura_visible

func simulate(until: float) -> bool:
	var axis := Input.get_axis("wr_left", "wr_right")
	if GameKeys.held(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		axis = 1.0
	elif GameKeys.held(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		axis = -1.0
	var held := Input.is_action_pressed("wr_jump") or GameKeys.held(KEY_SPACE) or Input.is_key_pressed(KEY_Z)
	var kick := held and not _jump_down and _kick_left <= 0.0 and dive >= SUBMERGE_T + 0.25 and dive < 9.0
	_jump_down = held
	if kick:
		player.velocity.y = -28.0
		_kick_left = 0.45
		_puff(5)
	# Bounded integration keeps water drag and suction stable even on a slow frame.
	while dive < until:
		var dt := minf(until - dive, 1.0 / 120.0)
		dive += dt
		_swim(dt, axis)
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	if dive < SUBMERGE_T:
		if dive < ROLL_T:
			body.animation = &"idle"
		elif dive < JUMP_T:
			body.animation = &"walk"
			body.frame = int(dive*12.0)%6
		else:
			body.animation = &"jump_fall_land"
			body.frame = 0 if player.velocity.y < 0 else 2
	else:
		if body.sprite_frames != _swim_frames:
			body.sprite_frames = _swim_frames
			body.animation = &"default"
			body.position = Vector2(-28,-39)
		if absf(axis) > 0.05 or absf(orange_pos.x-player.position.x) > 6:
			body.flip_h = (axis > 0.05 if absf(axis) > 0.05 else orange_pos.x > player.position.x) and dive < 9.0
		body.frame = int(dive * (11.0 if _kick_left > 0 else 6.0)) % 4
	return kick

# Each arc starts at the rim and ends exactly at the waterline. The fruit
# leaves first, so the player is already looking up and left at takeoff.
func _arc(start: Vector2, finish: Vector2, t: float) -> Vector2:
	return start.lerp(finish,t) + Vector2.UP * (365.0*t*(1.0-t))

func _chase() -> void:
	var run := clampf((dive-ROLL_T)/(JUMP_T-ROLL_T),0,1)
	var jump := clampf((dive-JUMP_T)/(SUBMERGE_T-JUMP_T),0,1)
	var roll := clampf((dive-ROLL_T)/(BOUNCE_T-ROLL_T),0,1)
	var bounce := clampf((dive-BOUNCE_T)/(FRUIT_SPLASH_T-BOUNCE_T),0,1)
	var rim := CLIFF+Vector2(8,0)
	var runner_x := lerpf(START_X,rim.x,run)
	player.position = _arc(Vector2(runner_x,cliff_y(runner_x)),LANDING,jump)
	if dive >= JUMP_T:
		player.velocity = (LANDING-rim + Vector2.UP*365*(1.0-2.0*jump))/(SUBMERGE_T-JUMP_T)
	else:
		player.velocity.x = (rim.x-START_X)/(JUMP_T-ROLL_T) if dive >= ROLL_T else 0.0
	var fruit_x := lerpf(FRUIT_X,CLIFF.x+2,roll)
	orange_pos = _arc(Vector2(fruit_x,cliff_y(fruit_x)-7),FRUIT_LANDING,bounce)
	orange_pos.y += 132.0*maxf(0,dive-FRUIT_SPLASH_T)
	_orange.rotation = -TAU*(roll+bounce)
	camera.position.y = 144.0

func _swim(dt: float, axis: float) -> void:
	_kick_left = maxf(0, _kick_left - dt)
	_puff_left -= dt
	if dive < SUBMERGE_T:
		_chase()
		return
	if dive-dt < SUBMERGE_T:
		_chase()
		player.velocity = Vector2(-28,142)
	if dive >= 9.0:
		axis = 0.0
	if _puff_left <= 0.0 and dive < 9.9:
		_puff(3 if absf(axis) > 0.05 else 1)
		_puff_left = 0.28 if absf(axis) > 0.05 else 0.52
	pull = smoothstep(8.2, 10.12, dive)
	_surge = smoothstep(8.55, 9.35, dive)
	var approach := smoothstep(5.35, 8.55, dive)
	throat = Vector2(lerpf(-155.0, 171.0, approach), lerpf(594.0, 517.0, approach)) + Vector2(40.0, -14.0) * _surge
	var plunge := 1.0 - smoothstep(SUBMERGE_T, SUBMERGE_T + 1.25, dive)
	var sink_vy := lerpf(48.0, 142.0, plunge) if dive < 7.9 else 38.0
	sink_vy *= 1.0 - smoothstep(471,502,player.position.y)
	var drift := clampf((orange_pos.x-player.position.x)*1.6,-33,33)
	var water := Vector2(48.0 * axis if axis != 0 else drift, sink_vy)
	var v := player.velocity
	v.x = lerpf(v.x, water.x, 1.0 - exp(-5.2 * dt))
	v.y = lerpf(v.y, water.y, 1.0 - exp(-(2.6 if _kick_left > 0 else 6.0) * dt))
	var delta := throat - player.position
	var high := smoothstep(4.0, 34.0, delta.y)
	var inlet := Vector2(153.0 * high, 0)
	var stream := (delta + inlet) * (1.2 + 6.4 * pull) + Vector2(0, 34 * sin(pull * TAU))
	stream.y += high * minf(310, delta.y * 3.8)
	v = v.lerp(stream, 1.0 - exp(-18 * pull * dt))
	player.velocity = v
	player.position += v * dt
	var left_edge := lerpf(172, 316, smoothstep(4.5,8.0,dive)) - 236*pull
	if dive > 8.2:
		left_edge = maxf(left_edge, throat.x + 146.0 * high)
	player.position.x = clampf(player.position.x, left_edge, 486)
	var o_pull := smoothstep(7.95, 9.42, dive)
	var fruit_drift := FRUIT_LANDING.x + 103.0*smoothstep(3.2,7.2,dive) + 10.0*sin(dive*2.1)
	orange_pos.x = lerpf(orange_pos.x, fruit_drift, (1.0-o_pull)*(1.0 - exp(-3.5*dt)))
	orange_pos.y = minf(512.0, orange_pos.y + (52.0 + 82.0 * plunge) * dt)
	orange_pos = orange_pos.lerp(throat, 1.0 - exp(-16.0 * o_pull * dt))
	var follow := clampf(player.position.y + 18.0, 144.0, 490.0)
	camera.position.y = lerpf(camera.position.y, follow, 1.0 - exp(-4.2 * dt))

func _puff(count: int) -> void:
	for i in count:
		_breath.append(Vector3(player.position.x + sin(dive * 13 + i * 4) * 5, player.position.y - 9 - i * 2, dive))

func advance(t: float) -> void:
	clock = t
	var dread := smoothstep(SUBMERGE_T, 7.85, dive)
	_sea.set_shader_parameter("seconds", clock)
	_sea.set_shader_parameter("dread", dread)
	_ambient.color = Color(0.86, 0.92, 0.98).lerp(Color(0.68, 0.77, 0.89), dread)
	var approach := smoothstep(5.35, 8.55, dive)
	gape = smoothstep(6.48, 8.38, dive) * (1.0 - 0.92 * smoothstep(10.0, HARD_CUT_T, dive))
	_distant.visible = dive < JUMP_T
	_distant.position = Vector2(157 + sin(clock * 0.19)*63,244 + sin(clock*0.48)*6).round()
	_distant.modulate.a = 0.5*(1.0-smoothstep(ROLL_T,JUMP_T,dive))
	if _distant.visible:
		_distant.swim_phase = clock * (2.2 if dive > 0.0 else 1.5)
		_distant.apply_pose()
	for i in _shafts.size():
		_shafts[i].skew = 0.40 + 0.018 * sin(clock * 0.52 + i) + i * 0.012
		_shafts[i].self_modulate.a = (0.24 + 0.07 * sin(clock * 1.1 + i * 7.4)) * (1.0 - 0.62 * dread)
	if _orange.visible:
		_orange.position = orange_pos.round()
		_orange.modulate.a = 1.0 - smoothstep(9.09, 9.36, dive)
	_whale.visible = approach > 0
	if _whale.visible:
		_whale.position = (throat - GULLET_OFFSET).round()
		# Bank into the lunge, then keep the mouth on the suction line as the camera closes in.
		var bank := smoothstep(5.95, 8.52, dive)
		_whale.yaw = lerpf(-164.0,-140.0,bank)
		_whale.pitch = lerpf(5.0,-1.0,bank)
		_whale.roll = lerpf(-12.0,-33.0,bank)
		_whale.turn = bank
		_whale.view_height = 134.0 - 35.0*approach - 7.0*_surge
		_whale.swim_phase = clock * 1.8
		_whale.gape = gape
		_whale.fog = lerpf(1.0, 0.10, approach)
		_whale.modulate.a = smoothstep(0.0, 0.76, approach)
		_whale.apply_pose()
	_flow.visible = dive > 8.0 and dive < HARD_CUT_T
	if _flow.visible:
		_flow.queue_redraw()
	if dive <= 0:
		camera.position = Vector2(256,144)
	else:
		var vis := player.get_node("Visual") as Node2D
		vis.modulate = Color(0.98, 0.96, 0.94, 1.0 - smoothstep(9.76, 10.15, dive))
	hero_light.position = player.position + Vector2(0, -7)
	hero_light.energy = (0.15 + 0.02 * sin(clock * 2.1)) * (1.0 - smoothstep(0.0, 0.2, pull))
	hero_light.enabled = player.visible and hero_light.energy > 0.001
	camera.zoom = Vector2.ONE * lerpf(2.0, 2.24, _surge)
	# Horror-movie frame-accurate hard cut to abyssal darkness on the bite!
	_fade.color.a = 1.0 if dive >= HARD_CUT_T else 0.0
	camera.force_update_scroll()
	queue_redraw()

func _draw() -> void:
	_reefs()
	_snow()
	_school()
	if _flow.visible:
		_eddy_bubbles()
	if camera.position.y < SURFACE_Y + 155:
		_cliff()
		_splash(FRUIT_LANDING,dive-FRUIT_SPLASH_T,0.43)
		_splash(LANDING,dive-SUBMERGE_T,1.0)
	if dive >= SUBMERGE_T and dive < SUBMERGE_T + 1.4:
		for i in 34:
			var age := (dive - SUBMERGE_T) - 0.012 * i
			if age <= 0.0:
				continue
			var p := Vector2(LANDING.x + sin(i * 7.3) * (4 + 46 * age), SURFACE_Y + 6 + age * (68 + i % 7 * 11) - 88 * age * age)
			if p.y > SURFACE_Y + 1.0:
				_bubble(p, 1 + i % 5, 0.92 * (1.0 - smoothstep(0.2, 1.05, age)))
	for puff in _breath:
		var age := dive - puff.z
		if age < 1.45:
			var p := Vector2(puff.x + sin(age * 5 + puff.x) * age * 5, puff.y - age * 42)
			if p.y > SURFACE_Y + 2.0:
				_bubble(p.lerp(throat, pull), 1 + int(puff.z * 8) % 3, 0.86 * (1.0 - age / 1.45))

func _reefs() -> void:
	# Two submerged shelves slide past the camera at different rates.
	for layer in 2:
		var base := roundf((camera.position.y - 144) * (0.44 if layer == 0 else 0.12))
		for j in 232:
			var y := base + j * 2 + 126
			var ledge := 14 + 8 * sin(j * 0.16) + 4 * sin(j * 0.9) + 2 * sin(j * 3.5)
			var w := roundf(maxf(0, ledge + minf(90, j * 0.68) - 30 - 34 * layer))
			if w <= 0 or y > camera.position.y + 64 or y < camera.position.y - 288:
				continue
			var ink := Color("#08172f", 0.62) if layer == 0 else Color("#050d20", 0.9)
			draw_rect(Rect2(-8, y + 82, w, 2), ink)
			draw_rect(Rect2(520 - roundf(w * 0.5), y + 140, w, 2), ink)

func _bubble(pos: Vector2, size: int, opacity: float) -> void:
	var rows: Array = RINGS[size - 1]
	var p := pos.round()
	for y in size:
		for x in size:
			var glyph: String = rows[y][x]
			if glyph == ".":
				continue
			var ink := Color("#9dd2df") if glyph == "+" else (Color("#639ecc") if glyph == "#" else Color("#4185b5"))
			if p.y < 33:
				ink = Color("#679baa") if glyph != "-" else Color("#3a6699")
			draw_rect(Rect2(p + Vector2(x, y), Vector2.ONE), Color(ink, opacity))

func _snow() -> void:
	var current := 26.0 * smoothstep(3.4, 8.9, dive)
	for i in 264:
		var layer := float(i % 3 + 1)
		var drift := 4.0 * sin(clock * 0.55 + i * 2.4)
		var x := fposmod(i * 137.53 + drift - (clock * 1.6 + current) * layer, 524.0) - 6.0
		var y := fposmod(i * i * 14.67 + i * 33.4 - clock * layer * (5.4 if i < 44 else 1.4), float(SEA_HEIGHT)) - 6.0
		var p := Vector2(x, y)
		p = throat + (p - throat).rotated(pull * layer * 0.5) * (1.0 - pull)
		if p.y < SURFACE_Y + 3.0:
			continue
		var a := (0.17 + 0.06 * sin(i + clock * 1.6)) * layer * (1.0 - pull)
		if i < 44:
			_bubble(p, 1 + (i * 7 % 6), a + 0.11 * (1.0 - pull))
		else:
			draw_rect(Rect2(p.round(), Vector2.ONE), Color(0.38, 0.57, 0.66, a) if p.y < 33 else Color(0.47, 0.77, 0.91, a))

func _school() -> void:
	for i in 12:
		var dart := smoothstep(2.75 + i * 0.045, 3.65 + i * 0.06, dive)
		var x := 232 + (i * 47 % 132) + sin(clock * 0.45 + i) * 5 + dart * 310
		var y := 224 + (i * 17 % 48) + sin(clock * 1.3 + i) * 2 + dart * (i % 4) * 5
		var p := Vector2(x, y).round()
		var c := Color("#060f24", 0.78)
		draw_rect(Rect2(p, Vector2(6, 2)), c)
		draw_rect(Rect2(p + Vector2(2, -1), Vector2(3, 1)), Color("#3779a5", 0.5))
		draw_rect(Rect2(p + Vector2(6, 0), Vector2.ONE), c)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(2, 1)), c)
		draw_rect(Rect2(p - Vector2(1, 0), Vector2(1, 2)), c)
		if sin(clock * 8 + i) > 0:
			draw_rect(Rect2(p - Vector2(2, 1), Vector2(1, 2)), c)
			draw_rect(Rect2(p + Vector2(-2, 1), Vector2(1, 2)), c)

func _current_strength() -> float:
	return smoothstep(8.0, 9.18, dive) * (1.0 - smoothstep(9.8, 10.35, dive))

# A broken, tapered ribbon follows each streamline. Advect its head toward
# the mouth, letting the last pixels disappear in front of the dark palate.
func _eddies() -> void:
	var force := _current_strength()
	for i in 12:
		var head := fposmod(i*0.618 + (dive-8.0)*(0.68+0.05*(i%3)),1.0)
		var side := 1.0 if i%2 else -1.0
		var ink := Color("#62b5da") if i%3 else Color("#98dded")
		for j in 48:
			var t := j/47.0
			var r := 1.0 - head + t*0.22
			if r >= 1.0:
				break
			var a := force * sin(PI*t) * smoothstep(0.04,0.32,r) * (1.0-smoothstep(0.78,1.0,r))
			var curl := sin(r*5.1 + i*1.7 + dive*2.6)
			var p := throat + Vector2(r*285,side*(r*(24+i*17%78)+curl*(7+17*r)))
			_flow.draw_rect(Rect2(p.round(),Vector2(2,1)),Color(ink,a*0.49))

func _eddy_bubbles() -> void:
	var force := _current_strength()
	for i in 23:
		var r := 1.0 - fposmod(0.618 * i + (dive - 8.2) * 0.66, 1.0)
		var theta := (1.0 - r) * 2.56 + sin(i * 4.6) * 0.69
		var arc := Vector2(cos(theta) * 216, sin(theta) * (36 + i * 13 % 85))
		if i % 2:
			arc.y *= -1
		_bubble(throat + arc * r, 1 + int(r * 4), force * smoothstep(0.31, 0.83, r) * (1.0 - smoothstep(0.83, 1.0, r)) * 0.56)

func _cliff() -> void:
	# Overhanging ledges, undercut at the tide line. Small strata follow
	# the edge of each shelf instead of crossing the player's sloping turf.
	for i in 122:
		var y := CLIFF.y + i
		var edge := 0.0
		if i > 3:
			edge = floorf(i*0.46+6*sin(i*0.14)+3*sin(i*0.47)+1.4*sin(i*1.27))
		var x := CLIFF.x + edge
		var wet := smoothstep(SURFACE_Y-3,SURFACE_Y+29,y)
		var rock := Color("#182741").lerp(Color("#12325a"),wet)
		x += floorf(140*wet*wet)
		if x >= 520:
			continue
		draw_rect(Rect2(x,y,520-x,1),rock)
		var width := floorf(9+5*sin(i*0.32)+2*sin(i*1.4))
		draw_rect(Rect2(x,y,width,1),Color("#49728a").lerp(rock,wet))
		draw_rect(Rect2(x+width,y,11,1),Color("#2a435f").lerp(rock,wet))
		for j in 4:
			var ridge := 361 + j*43 + floorf(i*0.31+6*sin(i*0.15+j)+2*sin(i*0.51+j*2.3))
			if ridge > x+width and (i+j*13)%39 < 32:
				draw_rect(Rect2(ridge,y,4+floorf(7+6*cos(i*0.14+j*3.2)),1),Color("#273e59").lerp(rock,wet))
	for i in 64:
		var x := CLIFF.x + i*3
		var top := cliff_y(x)
		draw_rect(Rect2(x,top,3,CLIFF.y-top),Color("#182741"))
		var depth := floorf(6+2*sin(i*0.7)+2*cos(i*1.8))
		draw_rect(Rect2(x,top,3,depth+3),Color("#305568"))
		draw_rect(Rect2(x,top,3,depth),Color("#388081"))
		draw_rect(Rect2(x,top,3,2+i%2),Color("#81c790"))
		draw_rect(Rect2(x,top,3,1),Color("#fee6a6"))
		if (i*7)%11 < 6:
			continue
		for j in 3+i%5:
			draw_rect(Rect2(x-floorf(j*(0.6+0.3*sin(clock*2+i))),top-j-1,2,1),Color("#60ab88"))
		if i%9 == 0:
			draw_rect(Rect2(x-3,top-6,2,2),Color("#ffcf96"))
	for i in 12:
		draw_rect(Rect2(356+(i*37)%156, SURFACE_Y+roundf(sin(clock*3+i)*2)+i%5, 4+i%9,1),Color("#acebf2",0.73))

func _splash(at: Vector2, age: float, strength: float) -> void:
	if age < 0 or age > 0.76:
		return
	var opacity := 1.0-smoothstep(0.30,0.76,age)
	for side in [-1,1]:
		for i in 25:
			var t := age-(i%7)*0.012
			if t < 0:
				continue
			var speed := 38.0 + (i*41)%151
			var rise := 204.0 - 0.46*speed + 48*sin(i*3.9+float(side))
			var p := at+Vector2(side*(4+t*speed),t*(380*t-rise))*strength
			if p.y > SURFACE_Y:
				continue
			var spray := Color("#dbffff" if i%4 else "#79dafa",opacity)
			draw_rect(Rect2(p.round(),Vector2(2,2+i%3)),spray)
			var h := roundf((SURFACE_Y-p.y)*0.5)
			draw_rect(Rect2(p.round().x, SURFACE_Y-h, 3, h+1),Color("#80daef",0.42*opacity))
			if i%3 == 0:
				draw_rect(Rect2((p+Vector2(3*side,-6)).round(),Vector2.ONE),Color("#deffff",opacity))
		for i in 8:
			var x: float = at.x+side*(4+i*3+age*72)*strength
			draw_rect(Rect2(roundf(x),SURFACE_Y-2+i%4,5,1),Color("#e8ffff",opacity))
