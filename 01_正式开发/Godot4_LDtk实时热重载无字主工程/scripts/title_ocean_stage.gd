extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 深海序幕与关卡共用 World、玩家、相机和点光源。时间和坐标均使用秒和世界像素。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const SWIM := preload("res://assets/ui/title_swim.png")
const SEA := preload("res://scripts/title_sea.gdshader")
const Whale3DPixelRig := preload("res://scripts/whale_3d_pixel_rig.gd")
const NIGHT := Color("#040712")
# The open gullet projects near (107,86) on the 256×144 pass at this camera angle.
const GULLET := Vector2(107, 86)
const GULLET_OFFSET := (GULLET - Vector2(128, 72)) * 2.0
const RINGS := [
	["+"], ["+#", "#."], [".+.", "#.#", ".-."],
	[".++.", "#..#", "-..#", ".--."],
	[".##+.", "#..+#", "-...#", "-...-", ".---."],
	["..##..", ".#..+.", "#...+#", "-....#", ".-..-.", "..--.."],
]

var player: CharacterBody2D
var camera: Camera2D
var hero_light: PointLight2D
var scarf: Ribbon
var clock := 0.0
var dive := 0.0
var throat := Vector2.ZERO
var pull := 0.0
var gape := 0.0
var _whale := Whale3DPixelRig.new()
var _distant := Whale3DPixelRig.new()
var _flow := Node2D.new()
var _shafts: Array[Sprite2D] = []
var _sea := ShaderMaterial.new()
var _fade := ColorRect.new()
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
	var ambient := CanvasModulate.new()
	ambient.color = Color(0.74, 0.82, 0.92)
	add_child(ambient)
	var sea := ColorRect.new()
	sea.position.x = -8
	sea.size = Vector2(528, 540)
	sea.z_index = -8
	_sea.shader = SEA
	sea.material = _sea
	add_child(sea)
	var surface := PointLight2D.new()
	surface.position = Vector2(401, 12)
	surface.color = Atmosphere.ACT_SHAFT[1]
	surface.energy = 0.52
	surface.texture = Atmosphere.light_texture()
	surface.texture_scale = 3.3
	add_child(surface)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var shaft_texture := _soft_shaft()
	for x in [316, 351, 370, 412, 425, 468, 489]:
		var shaft := Sprite2D.new()
		shaft.texture = shaft_texture
		shaft.material = add
		shaft.centered = false
		shaft.z_index = -4
		shaft.position = Vector2(x - 24, -22)
		shaft.scale.y = 1.42 + (x % 5) * 0.13
		shaft.self_modulate = Atmosphere.ACT_SHAFT[1]
		add_child(shaft)
		_shafts.append(shaft)
	_distant.name = "CruisingWhale"
	_distant.canvas_size = Vector2i(152,96)
	_distant.pixel_scale = 1
	_distant.z_index = -3
	_distant.fog = 0.78
	_distant.yaw = -12
	_distant.pitch = 5
	_whale.name = "Leviathan"
	_whale.canvas_size = Vector2i(256,144)
	_whale.pixel_scale = 2
	_whale.z_index = 1
	_whale.orthographic = false
	_whale.fov = 45.0
	_whale.yaw = -135.0
	_whale.pitch = -5.0
	_whale.roll = -16.0
	_whale.view_height = 73.0
	_whale.focus = Vector3(-26,-8,0)
	_whale.turn = 1.0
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

func begin_dive() -> void:
	player.position = Vector2(360, -18)
	player.velocity = Vector2(0, 152)
	player.visible = true
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	_body_scale = body.scale
	_body_mask = body.light_mask
	var aura := player.get_node("Visual/HeroGlowAura") as Sprite2D
	_aura_visible = aura.visible
	aura.hide()
	var frames := SpriteFrames.new()
	for i in 4:
		var pose := AtlasTexture.new()
		pose.atlas = SWIM
		pose.region = Rect2(i * 32, 0, 32, 32)
		frames.add_frame(&"default", pose)
	body.sprite_frames = frames
	body.animation = &"default"
	body.pause()
	body.frame = 0
	body.rotation = 0.0
	body.light_mask = 0
	body.scale = Vector2.ONE
	body.position = Vector2(-16, -22)
	body.modulate = Color.WHITE
	body.flip_v = false
	body.flip_h = true
	body.offset = Vector2.ZERO
	player.get_node("Visual/Hat").hide()
	player.get_node("Visual").transform = Transform2D.IDENTITY
	scarf = Ribbon.new()
	scarf.name = "DiveRibbon"
	scarf.show_behind_parent = true
	player.add_child(scarf)
	_jump_down = Input.is_action_pressed("wr_jump")

func end_dive() -> void:
	if not is_instance_valid(scarf):
		return
	scarf.free()
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	body.scale = _body_scale
	body.light_mask = _body_mask
	body.sprite_frames = player.BASE
	body.position = Vector2(-16, -31) * body.scale
	body.play(&"idle")
	player.get_node("Visual/HeroGlowAura").visible = _aura_visible

func simulate(until: float) -> bool:
	var axis := Input.get_axis("wr_left", "wr_right")
	if GameKeys.held(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		axis = 1.0
	elif GameKeys.held(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		axis = -1.0
	var held := Input.is_action_pressed("wr_jump") or GameKeys.held(KEY_SPACE) or Input.is_key_pressed(KEY_Z)
	var kick := held and not _jump_down and _kick_left <= 0.0 and dive >= 0.6 and dive < 8.8
	_jump_down = held
	if kick:
		player.velocity.y = -26.0
		_kick_left = 0.45
		_puff(5)
	# Bounded integration keeps water drag and suction stable even on a slow frame.
	while dive < until:
		var dt := minf(until - dive, 1.0 / 120.0)
		dive += dt
		_swim(dt, axis)
	var body := player.get_node("Visual/Body") as AnimatedSprite2D
	var paddling := absf(axis) > 0.05 and dive >= 0.6 and dive < 8.8
	if paddling:
		body.flip_h = axis < 0
	if _kick_left > 0.0:
		body.frame = 2 if _kick_left > 0.24 else 3
	elif paddling:
		body.frame = 2 + int(dive * 8) % 2
	else:
		body.frame = int(dive * 2.5) % 2
	return kick

func _swim(dt: float, axis: float) -> void:
	_kick_left = maxf(0, _kick_left - dt)
	_puff_left -= dt
	if dive < 0.6 or dive >= 8.8:
		axis = 0.0
	if _puff_left <= 0.0 and dive > 0.35 and dive < 9.9:
		_puff(3 if absf(axis) > 0.05 else 1)
		_puff_left = 0.28 if absf(axis) > 0.05 else 0.52
	pull = smoothstep(8.2, 10.15, dive)
	_surge = smoothstep(8.55, 9.35, dive)
	var throat_x := lerpf(-173, 163, smoothstep(4.4, 8.55, dive))
	throat = Vector2(throat_x, 380) + Vector2(38, -13) * _surge
	var water := Vector2(42 * axis if axis != 0 else 2.5 * sin(dive * 1.2), 36)
	var v := player.velocity
	v.x = lerpf(v.x, water.x, 1.0 - exp(-5.0 * dt))
	v.y = lerpf(v.y, water.y, 1.0 - exp(-(1.2 if dive < 2.2 and _kick_left <= 0 else 6.0) * dt))
	# Increasing attraction wins over paddling. Damp relative to the moving throat.
	var delta := throat - player.position
	# After repeated upward kicks, steer past the snout first. Only turn
	# inward once the swimmer is level with the opening beneath the baleen.
	var high := smoothstep(4.0, 34.0, delta.y)
	var inlet := Vector2(153.0 * high, 0)
	var stream := (delta + inlet) * (1.2 + 6.2 * pull) + Vector2(0, 36 * sin(pull * TAU))
	stream.y += high * minf(310, delta.y * 3.8)
	v = v.lerp(stream, 1.0 - exp(-18 * pull * dt))
	player.velocity = v
	player.position += v * dt
	var left_edge := lerpf(326, 80, pull)
	if dive > 8.2:
		left_edge = maxf(left_edge, throat.x + 146.0 * high)
	player.position.x = clampf(player.position.x, left_edge, 486)
	var follow := clampf(player.position.y + 8, 150, 360)
	camera.position.y = lerpf(camera.position.y, follow, 1.0 - exp(-4 * dt))

func _puff(count: int) -> void:
	for i in count:
		_breath.append(Vector3(player.position.x + sin(dive * 13 + i * 4) * 5, player.position.y - 9 - i * 2, dive))

func advance(t: float) -> void:
	clock = t
	_sea.set_shader_parameter("seconds", clock)
	var approach := smoothstep(4.4, 8.55, dive)
	gape = smoothstep(5.65, 8.55, dive) * (1.0 - smoothstep(10.0, 10.7, dive))
	var glide := sin(clock * 0.13)
	var far_pos := Vector2(354 + glide * 54, 152 + sin(clock * 0.48) * 5)
	var deep_pos := Vector2(89 + glide * 8, 186 + sin(clock * 0.48) * 4)
	_distant.position = far_pos.lerp(deep_pos, smoothstep(0.0, 2.2, dive)).round()
	_distant.visible = dive < 4.3
	_distant.modulate.a = 0.57 * (1.0 - smoothstep(1.5, 4.3, dive))
	if _distant.visible:
		_distant.swim_phase = clock * 1.5
		_distant.apply_pose()
	for i in _shafts.size():
		_shafts[i].skew = 0.40 + 0.018 * sin(clock * 0.52 + i) + i * 0.012
		_shafts[i].self_modulate.a = 0.22 + 0.07 * sin(clock * 1.1 + i * 7.4)
	_whale.visible = approach > 0
	if _whale.visible:
		_whale.position = (throat - GULLET_OFFSET).round()
		_whale.swim_phase = clock * 1.5
		_whale.gape = gape
		_whale.fog = lerpf(1.0,0.25,approach)
		_whale.modulate.a = smoothstep(0.0,0.83,approach)
		_whale.apply_pose()
	_flow.visible = dive > 8.0 and dive < 10.35
	if _flow.visible:
		_flow.queue_redraw()
	if scarf == null:
		camera.position = Vector2(256, 152 + 1.5 * sin(clock * 0.6))
	else:
		var vis := player.get_node("Visual") as Node2D
		vis.modulate = Color(0.98, 0.96, 0.94, 1.0 - smoothstep(9.78, 10.21, dive))
		scarf.position = Vector2(1 if player.body_sprite.flip_h else -1, -6)
		scarf.modulate.a = vis.modulate.a
		scarf.flutter = clock
		scarf.heading = pull * 1.46 - 0.009 * clampf(player.velocity.x, -42, 42)
		scarf.queue_redraw()
	hero_light.position = player.position + Vector2(0, -7)
	hero_light.energy = (0.15 + 0.02 * sin(clock * 2.1)) * (1.0 - smoothstep(0.0, 0.2, pull))
	hero_light.enabled = player.visible and hero_light.energy > 0.001
	camera.zoom = Vector2.ONE * lerpf(2.0, 2.24, _surge)
	_fade.color.a = smoothstep(9.99, 10.6, dive)
	camera.force_update_scroll()
	queue_redraw()

func _draw() -> void:
	_reefs()
	_snow()
	_school()
	if _flow.visible:
		_eddy_bubbles()
	if dive <= 0:
		return
	if dive < 1.65:
		for i in 37:
			var age := dive - 0.24 - 0.012 * i
			if age <= 0.0:
				continue
			var p := Vector2(360 + sin(i * 7.3) * (4 + 53 * age), 14 + age * (65 + i % 7 * 11) - 94 * age * age)
			_bubble(p, 1 + i % 5, 0.93 * (1.0 - smoothstep(0.2, 1.0, age)))
	for puff in _breath:
		var age := dive - puff.z
		if age < 1.45:
			var p := Vector2(puff.x + sin(age * 5 + puff.x) * age * 5, puff.y - age * 42)
			_bubble(p.lerp(throat, pull), 1 + int(puff.z * 8) % 3, 0.86 * (1.0 - age / 1.45))

func _reefs() -> void:
	# Two submerged shelves slide past the camera at different rates.
	for layer in 2:
		var base := roundf((camera.position.y - 144) * (0.44 if layer == 0 else 0.12))
		for j in 232:
			var y := base + j * 2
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
		var y := fposmod(i * i * 14.67 + i * 33.4 - clock * layer * (5.4 if i < 44 else 1.4), 552.0) - 6.0
		var p := Vector2(x, y)
		p = throat + (p - throat).rotated(pull * layer * 0.5) * (1.0 - pull)
		var a := (0.17 + 0.06 * sin(i + clock * 1.6)) * layer * (1.0 - pull)
		if i < 44:
			_bubble(p, 1 + (i * 7 % 6), a + 0.11 * (1.0 - pull))
		else:
			draw_rect(Rect2(p.round(), Vector2.ONE), Color(0.38, 0.57, 0.66, a) if p.y < 33 else Color(0.47, 0.77, 0.91, a))

func _school() -> void:
	for i in 11:
		var dart := smoothstep(4.37 + i * 0.054, 5.72 + i * 0.07, dive)
		var x := 249 + (i * 53 % 121) + sin(clock * 0.4 + i) * 5 + dart * 284
		var y := 188 + (i * 17 % 52) + sin(clock * 1.3 + i) * 2 + dart * (i % 4) * 6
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

class Ribbon extends Node2D:
	var flutter := 0.0
	var heading := 0.0

	func _draw() -> void:
		for i in 60:
			var f := float(i) / 60
			var wave := sin(TAU * f + flutter * 2.8)
			var curl := (6 * wave + 5) * smoothstep(0, 0.4, f)
			for j in range(-1, 2):
				var pos := Vector2(curl + j, -28 * f).rotated(heading)
				var c := Color("#ff91a8") if j == -1 else Color("#d44676")
				if j == 0 and wave > -0.2:
					c = Color("#ff618e")
				draw_rect(Rect2(pos.round(), Vector2.ONE), c)
