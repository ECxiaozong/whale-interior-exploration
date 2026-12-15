extends Node2D
## A3_04 的「黑雾」：一整块压在场景之上的体积雾，只有风口扫过的锥形风带能把它吹散。
## 雾面按 4px 一格烘焙成贴图；风带内的格子随时间的推移被清空，风口移开后慢慢回涌。
## 五根骨烛在雾里只露出一点游动的紫芒，玩家靠这点紫光定位，而不是靠火焰。

const CELL := 4
const INK := Color("#08060f")
const WISP := Color("#8fa4cc")
const MIST := preload("res://scripts/lung_mist.gdshader")
static var clouds: ImageTexture
var surface: Sprite2D
const ATMOS := preload("res://scripts/atmosphere_fx.gd")

var band := Rect2()
var fan_offset := Vector2.ZERO
var reach := 330.0
var half_width := 10.0
var spread := 0.34
var aim := Vector2(0.75, 0.66)
var clock := 0.0
var sweep := 0.0
var delays := PackedFloat32Array()
var open := 1.0

var _w := 0
var _h := 0
var _img: Image
var _tex: ImageTexture
var _density := PackedFloat32Array()
var _alpha := PackedFloat32Array()
var _return_rate := PackedFloat32Array()
var _clear := PackedFloat32Array()
var _mask := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _candles: Array[Vector2] = []
var _lit: Array[bool] = []
var _glow_layer: Node2D
var _glow_tex: Texture2D
var _acc := 0.0

# 清雾快、回雾慢：风口移开后仍留一小段能看见的通道，走远才重新被雾吞掉。
const CLEAR_RATE := 2.6
const RETURN_RATE := 0.55


class GlowField extends Node2D:
	# 紫芒必须由自己的 _draw 画，否则 CanvasItem 会拒绝在别的节点上落笔。
	var fog: Node2D

	func _draw() -> void:
		if fog != null:
			fog.paint_glows(self)



static func mist_surface(image: ImageTexture, rect: Rect2, origin: Vector2) -> Sprite2D:
	if clouds == null:
		var noise := FastNoiseLite.new()
		noise.seed = 3417
		noise.frequency = 0.046
		noise.fractal_octaves = 4
		clouds = ImageTexture.create_from_image(noise.get_seamless_image(128,128))
	var layer := Sprite2D.new()
	layer.centered = false
	layer.position = rect.position
	layer.texture = image
	layer.scale = rect.size / image.get_size()
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	layer.show_behind_parent = true
	var mist := ShaderMaterial.new()
	mist.shader = MIST
	mist.set_shader_parameter("cloud",clouds)
	mist.set_shader_parameter("span",rect.size)
	mist.set_shader_parameter("vent",origin-rect.position)
	layer.material = mist
	return layer

static func stir(layer: Sprite2D, dir: Vector2, time: float, front: float) -> void:
	var mist := layer.material as ShaderMaterial
	mist.set_shader_parameter("heading",dir)
	mist.set_shader_parameter("elapsed",time)
	mist.set_shader_parameter("front",front)

func _ready() -> void:
	z_as_relative = false
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glow_tex = ATMOS.light_texture()
	var field := GlowField.new()
	field.fog = self
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	field.material = mat
	field.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glow_layer = field
	add_child(field)


func build(rect: Rect2, fan_world: Vector2, aim_dir: Vector2, reach_px: float,
		half_px: float, cone_spread: float, candle_points: Array) -> void:
	band = rect
	reach = reach_px
	half_width = half_px
	spread = cone_spread
	aim = aim_dir.normalized() if aim_dir.length() > 0.001 else Vector2.RIGHT
	fan_offset = fan_world - rect.position
	_candles.clear()
	for point in candle_points:
		_candles.append(point)
	_lit.resize(_candles.size())
	_lit.fill(false)
	_bake()
	_rebuild_mask()
	_clear.resize(_w * _h)
	_clear.fill(0.0)
	_alpha = _density.duplicate()
	_img = Image.create(_w, _h, false, Image.FORMAT_RGBA8)
	var i := 0
	for y in _h:
		for x in _w:
			_img.set_pixel(x, y, Color(INK.r, INK.g, INK.b, _alpha[i]))
			i += 1
	_tex = ImageTexture.create_from_image(_img)
	surface = mist_surface(_tex, band, fan_world)
	add_child(surface)
	stir(surface,aim,clock,25.0)


# 冲击波扰动雾纹并短暂照亮周围。判定用的风场、烛火和持续清雾量保持独立。
const Shot := preload("res://scripts/shrimp_recoil_fx.gd")
const Claw := preload("res://assets/sprites/shrimp_claw_vfx_sheet.tres")
const MAX_WAVES := 4
var waves := {}
var _room: Node2D

func bind_shots(room: Node2D, hero: Node2D) -> void:
	_room = room
	set_process(false)
	hero.shot_impact.connect(_on_impact.bind(room))

func _on_impact(target: Object, contact: Vector2, room: Node2D) -> void:
	# 发射时本次空化泡在命中环之后入树。没有空化泡的一发只跟随自己的命中环。
	for index in range(room.get_child_count() - 1, -1, -1):
		var fx := room.get_child(index)
		if fx is Shot:
			_track_wave(fx, contact, fx._aim, fx._mode)
			return
		if fx is AnimatedSprite2D and fx.sprite_frames == Claw and fx.animation in [&"ring_air", &"ring_solid"]:
			_track_wave(fx, contact, Vector2.from_angle(fx.rotation), Shot.Mode.SOFT if target else Shot.Mode.AIR)
			return

func _track_wave(fx: Node2D, contact: Vector2, direction: Vector2, mode: int) -> void:
	if waves.size() >= MAX_WAVES or waves.has(fx):
		return
	var end := surface.to_local(contact) * surface.scale
	var start := surface.to_local(fx.global_position) * surface.scale
	var travel := maxf(0.0, (end - start).dot(direction))
	waves[fx] = Vector4(end.x, end.y, travel, float(mode))
	fx.tree_exiting.connect(_end_wave.bind(fx), CONNECT_ONE_SHOT)
	set_process(true)
	_sync_waves()

func _end_wave(fx: Node2D) -> void:
	waves.erase(fx)
	set_process(not waves.is_empty())
	if is_instance_valid(surface):
		_sync_waves()

func _process(_delta: float) -> void:
	_sync_waves()

func _sync_waves() -> void:
	var impacts := PackedVector4Array()
	var motion := PackedVector3Array()
	var brightest := 0.0
	var center := Vector2.ZERO
	for fx in waves:
		var direction: Vector2
		var phase: float
		if fx is Shot:
			direction = fx._aim
			phase = fx._age / fx._duration
		else:
			direction = Vector2.from_angle(fx.rotation)
			phase = (fx.frame + fx.frame_progress) / fx.sprite_frames.get_frame_count(fx.animation)
		# 与着色器使用同一波前位置。连发取最亮的一发，避免叠光过曝。
		var impact: Vector4 = waves[fx]
		var energy := lerpf(2.1, 0.12, smoothstep(0.08, 1.0, phase))
		if energy > brightest:
			brightest = energy
			center = Vector2(impact.x, impact.y) - direction * impact.z * (1.0 - smoothstep(0.0, 0.38, phase))
		impacts.append(impact)
		motion.append(Vector3(direction.x, direction.y, phase))
	if is_instance_valid(_room) and is_instance_valid(_room.atmosphere):
		_room.atmosphere.sync_wave_light(to_global(band.position + center), brightest)
	impacts.resize(MAX_WAVES)
	motion.resize(MAX_WAVES)
	surface.material.set_shader_parameter("impacts", impacts)
	surface.material.set_shader_parameter("motion", motion)
	surface.material.set_shader_parameter("wave_count", waves.size())


func _bake() -> void:
	_w = maxi(1, int(band.size.x) / CELL)
	_h = maxi(1, int(band.size.y) / CELL)
	_density.resize(_w * _h)
	_mask.resize(_w * _h)
	delays.resize(_w*_h)
	_return_rate.resize(_w*_h)
	_seed.resize(32)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40417
	for i in _seed.size():
		_seed[i] = rng.randf()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.085
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	var i := 0
	for y in _h:
		# 贴着地面的那一两格淡下去，玩家仍能看见脚下与拉杆；越往上雾越死。
		var v := float(y) / maxf(1.0, float(_h - 1))
		var low := clampf((1.0 - v) / 0.14, 0.0, 1.0)
		var vfade := 0.28 + 0.72 * low
		for x in _w:
			var n: float = noise.get_noise_2d(float(x * CELL), float(y * CELL)) * 0.5 + 0.5
			# 雾要挡死视线：不透光度只在 0.966..0.996 之间起伏做云纹，
			# 背后的砖墙、平台与骨烛一律看不见，只剩烛芯那点冷光透出来。
			var cloud := 0.966 + 0.030 * n
			_return_rate[i] = RETURN_RATE * (1.0 + .32*sin(x*.22 + cos(y*.3)) + .21*cos(y*.27-x*.17))
			_density[i] = clampf(cloud * vfade, 0.0, 0.996)
			i += 1


func _rebuild_mask() -> void:
	var dir := aim
	var across := Vector2(-dir.y, dir.x)
	var i := 0
	for y in _h:
		var p := Vector2(0.0, y * CELL + CELL * 0.5) - fan_offset
		for x in _w:
			var delta := Vector2(x * CELL + CELL * 0.5, 0.0) + p
			var d := delta.dot(dir)
			var value := 0.0
			if d > 2.0:
				var half := half_width + d * spread
				var s := absf(delta.dot(across))
				value = clampf((half - s) / 15.0, 0.0, 1.0)
				value *= clampf((reach - d) / 70.0, 0.0, 1.0)
			_mask[i] = value
			delays[i] = maxf(0.0,(d-25.0)/360.0+.05*sin(x*.51+y*.37))
			i += 1


func set_aim(dir: Vector2) -> void:
	var next := dir.normalized()
	if next.distance_squared_to(aim) < 0.0001:
		return
	aim = next
	sweep = 0.0
	_rebuild_mask()


func set_lit(index: int, value: bool) -> void:
	if index < 0 or index >= _lit.size() or _lit[index] == value:
		return
	_lit[index] = value
	if _glow_layer != null:
		_glow_layer.queue_redraw()


func in_wind(point: Vector2) -> bool:
	var delta := point - (band.position + fan_offset)
	var d := delta.dot(aim)
	if d <= 3.0 or d > minf(reach,25.0 + sweep*360.0):
		return false
	var s := absf(delta.dot(Vector2(-aim.y, aim.x)))
	return s <= half_width + d * spread + 4.0 # Include the width of the flame at the visible edge.


func _physics_process(delta: float) -> void:
	clock += delta
	sweep += delta
	stir(surface,aim,clock,25.0+sweep*360.0)
	_acc += delta
	if _acc >= 1.0 / 30.0:
		_step(_acc)
		_acc = 0.0
	queue_redraw()


func _step(dt: float) -> void:
	if _img == null or _w <= 0:
		return
	var changed := false
	var i := 0
	for y in _h:
		for x in _w:
			var target := _mask[i]*open if sweep>=delays[i] else 0.0
			var current: float = _clear[i]
			if current != target:
				var rate := CLEAR_RATE if target > current else _return_rate[i]
				var next := move_toward(current, target, rate * dt)
				_clear[i] = next
				var alpha: float = _density[i] * (1.0 - 0.98 * next)
				if absf(alpha - _alpha[i]) > 0.008:
					_alpha[i] = alpha
					_img.set_pixel(x, y, Color(INK.r, INK.g, INK.b, alpha))
					changed = true
			i += 1
	if changed:
		_tex.update(_img)


func _draw() -> void:
	_draw_wisps()


func _draw_wisps() -> void:
	# 风带里顺风拖出的短丝：位置直接从「距风口的距离」推出来，转向时整条风带一起偏。
	var strength := clampf(open, 0.0, 1.0)
	if strength <= 0.01:
		return
	var dir := aim
	var across := Vector2(-dir.y, dir.x)
	var origin := band.position + fan_offset
	for i in 34:
		var t := fposmod(_seed[i % _seed.size()] * reach + clock * (66.0 + float(i % 6) * 12.0), reach)
		var lane := (float((i * 37) % 101) / 100.0 - 0.5) * 1.7
		var half := half_width + t * spread
		var p := origin + dir * t + across * (lane * half * 0.74)
		if t > sweep*360.0+25.0 or not band.has_point(p):
			continue
		var fade := 0.32 * strength * (1.0 - t / reach)
		for j in 8:
			draw_rect(Rect2((p-dir*j).round(),Vector2.ONE),Color(WISP,fade*(1.0-j*.12)))


func paint_glows(canvas: CanvasItem) -> void:
	# 雾里的紫芒：不是火，是骨烛本身在黑雾中透出的一点冷光。
	for i in _candles.size():
		var p: Vector2 = _candles[i] + Vector2(0, -6)
		var bob := sin(clock * 1.35 + float(i) * 2.1) * 1.2
		p.y += bob
		var lit := _lit[i] if i < _lit.size() else false
		var pulse := 0.5 + 0.5 * sin(clock * 2.15 + float(i) * 1.73)
		if lit:
			canvas.draw_texture_rect(_glow_tex, Rect2(p - Vector2(14, 15), Vector2(28, 30)), false,
				Color(1.0, 0.74, 0.44, 0.46 + 0.10 * pulse))
			canvas.draw_rect(Rect2((p + Vector2(-1, -9)).round(), Vector2(2, 3)), Color("#ffd9a0"))
		else:
			canvas.draw_texture_rect(_glow_tex, Rect2(p - Vector2(12, 14), Vector2(24, 26)), false,
				Color(0.56, 0.34, 0.98, 0.30 + 0.14 * pulse))
			canvas.draw_rect(Rect2((p + Vector2(-1, -11)).round(), Vector2(2, 2)),
				Color(0.82, 0.66, 1.0, 0.42 + 0.34 * pulse))
			canvas.draw_rect(Rect2((p + Vector2(0, -14)).round(), Vector2(1, 1)),
				Color(0.86, 0.72, 1.0, 0.18 + 0.30 * pulse))
