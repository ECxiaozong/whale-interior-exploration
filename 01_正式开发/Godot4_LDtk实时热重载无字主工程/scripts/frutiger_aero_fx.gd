extends Node2D
## Daylight scenery and crystal-bubble feedback shared by the Whale Back rooms.
const THEME := "frutiger_aero"
const SKY_PATHS := [
	"res://assets/environment/parallax/frutiger_aero/fa_tier1_whale_tree.png",
	"res://assets/environment/parallax/frutiger_aero/fa_tier2_poolrooms_canopy.png",
	"res://assets/environment/parallax/frutiger_aero/fa_tier3_sky_crown.png",
]
const WATER := {
	"top": Color(0.57, 0.94, 0.98, 0.23), "deep": Color(0.22, 0.76, 0.87, 0.39),
	"crest": Color(0.83, 1.0, 1.0, 0.92), "foam": Color(0.98, 1.0, 1.0, 0.98),
	"caustic": Color(0.72, 1.0, 0.96, 0.46), "tear_glow": Color(0.50, 0.99, 0.97, 0.76),
	"bubble": Color(0.86, 1.0, 1.0, 0.95),
}
static var _sky_textures := {}
static var _key_door_texture: ImageTexture
var _sky: Sprite2D
var _size: Vector2
var _tier: int
var _time := 0.0
var _phase := 0.0
var _scenery: Node2D
var _cover: Node2D

func setup(room_size: Vector2, tier: int, room_id: String) -> void:
	name = "FrutigerAero"
	_size = room_size
	_tier = tier
	_phase = float(posmod(room_id.hash(), 512)) * TAU / 512.0
	_sky = Sprite2D.new()
	_sky.name = "DaylightPanorama"
	if not _sky_textures.has(tier):
		_sky_textures[tier] = load(SKY_PATHS[tier - 1])
	_sky.texture = _sky_textures[tier]
	_sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sky.z_index = -40
	_sky.position = _size * 0.5
	var wanted := _size + Vector2(38, 26)
	var art_size := _sky.texture.get_size()
	_sky.scale = Vector2.ONE * maxf(wanted.x / art_size.x, wanted.y / art_size.y)
	add_child(_sky)
	_scenery = Node2D.new()
	_scenery.z_index = -6
	_scenery.draw.connect(_draw_scenery)
	add_child(_scenery)
	_cover = Node2D.new()
	_cover.z_index = 2
	add_child(_cover)

func add_echo_window(center: Vector2, size: Vector2) -> void:
	var window := Node2D.new()
	window.position = center
	window.draw.connect(_draw_window.bind(window, -size * 0.5, size, 0.87))
	_cover.add_child(window)

func _process(dt: float) -> void:
	_time += dt
	_sky.position = (_size * 0.5 + Vector2(5.0 * sin(_time * 0.32), 3.0 * cos(_time * 0.61))).round()
	_scenery.queue_redraw()

func _draw_scenery() -> void:
	for i in _tier:
		var p := Vector2(_size.x * (0.19 + i * 0.31) + 22.0 * sin(_phase + i),
			_size.y * (0.31 + 0.10 * (i % 2)) + 4.0 * sin(_time * 0.56 + i + _phase))
		_draw_window(_scenery, p.round(), Vector2(54 + 12 * i, 31 + 4 * i), 0.52)
	for i in 13:
		var ratio := fposmod(float(i) * 0.171 + _time * (0.021 + float(i % 3) * 0.009), 1.0)
		var p := Vector2(fposmod(float(i) * 0.381966 + _phase, 1.0) * _size.x + 9.0 * sin(_time * 0.64 + i),
			(1.0 - ratio) * _size.y).round()
		var diameter := float(5 + 2 * (i % 5))
		_scenery.draw_texture_rect(PixelArt.bubble_texture(), Rect2(p, Vector2.ONE * diameter), false,
			Color(1, 1, 1, 0.46 * sin(ratio * PI)))
	if _tier >= 2:
		var orb := Vector2(_size.x * (0.62 + 0.11 * sin(_phase)), _size.y * 0.47).round()
		_draw_orb(_scenery, orb, 19.0, _time + _phase, false)
	if _tier == 3:
		_draw_orb(_scenery, (_size * Vector2(0.79, 0.29)).round(), 14.0, _time, true)

func _draw_window(canvas: Node2D, pos: Vector2, size: Vector2, opacity: float) -> void:
	var box := Rect2(pos.round(), size)
	canvas.draw_rect(Rect2(box.position + Vector2(1, 2), size), Color(0.22, 0.55, 0.72, 0.28 * opacity))
	canvas.draw_rect(box, Color(0.67, 0.89, 0.98, 0.70 * opacity))
	canvas.draw_rect(box.grow(-2), Color(0.80, 0.97, 1.0, 0.40 * opacity))
	canvas.draw_rect(box, Color(0.97, 1.0, 1.0, opacity), false, 1.0)
	canvas.draw_rect(Rect2(box.position + Vector2(1, 1), Vector2(size.x - 2, 7)),
		Color(0.94, 0.99, 1.0, 0.93 * opacity))
	canvas.draw_rect(Rect2(box.position + Vector2(2, 8), Vector2(size.x - 4, 1)), Color(0.43, 0.71, 0.88, opacity))
	var colors := [Color("#ff8991"), Color("#ffd47a"), Color("#77dbac")]
	for i in colors.size():
		var p := box.position + Vector2(size.x - 5 - i * 5, 4)
		canvas.draw_rect(Rect2(p - Vector2(1, 0), Vector2(3, 1)), Color(colors[i], opacity))
		canvas.draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), Color(colors[i], opacity))
	canvas.draw_rect(Rect2(box.position + Vector2(4, 12), Vector2(1, size.y - 16)), Color(1, 1, 1, 0.53 * opacity))

func _draw_orb(canvas: Node2D, center: Vector2, radius: float, time: float, eye: bool) -> void:
	canvas.draw_texture_rect(PixelArt.bubble_texture(), Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0),
		false, Color(1, 1, 1, 0.73))
	if eye:
		PixelArt.draw_iris(canvas, center, Vector2.ZERO, 0.18 + 0.12 * sin(time * 0.8))
	else:
		var p := (center + Vector2(sin(time * 0.79) * 10.0, sin(time * 0.92) * 4.0)).round()
		var facing := signf(cos(time * 0.79))
		canvas.draw_rect(Rect2(p + Vector2(-4, -2), Vector2(8, 4)), Color("#ec794f"))
		canvas.draw_rect(Rect2(p + Vector2(-2, -3), Vector2(5, 1)), Color("#ffbb73"))
		canvas.draw_rect(Rect2(p + Vector2(-facing * 5 - 1, -2), Vector2(2, 4)), Color("#f3a060"))
		canvas.draw_rect(Rect2(p + Vector2(facing * 2, -1), Vector2.ONE), Color("#744554"))

static func apply_altar(altar: Node2D) -> void:
	var art := altar.get_node("Art") as Sprite2D
	art.hide()
	var crystal := Node2D.new()
	crystal.draw.connect(_draw_altar.bind(crystal))
	altar.add_child(crystal)

static func _draw_altar(canvas: Node2D) -> void:
	for y in range(-14, 5):
		var half_width := 6 - absi(y + 5) / 2
		canvas.draw_rect(Rect2(-half_width, y, 2 * half_width, 1), Color("#7ccbd9"))
		canvas.draw_rect(Rect2(-half_width + 1, y, half_width, 1), Color("#f2ffff"))
		canvas.draw_rect(Rect2(1, y, half_width - 1, 1), Color("#bcf4ff"))
	canvas.draw_rect(Rect2(-8, 5, 16, 3), Color("#f6feff"))
	canvas.draw_rect(Rect2(-9, 8, 18, 3), Color("#7dbece"))

static func draw_phase_block(canvas: Node2D, size: Vector2, phase: int, solid: bool, pending: bool, flash: float) -> void:
	var glass := Color("#9eeaff") if phase == 0 else Color("#ffc2ca")
	var shade := Color("#368fbf") if phase == 0 else Color("#bf4e6b")
	var counts := Vector2i((size / 16.0).round()).max(Vector2i.ONE)
	for y in counts.y:
		for x in counts.x:
			var p := (-size * 0.5 + Vector2(x, y) * 16).round()
			if solid:
				canvas.draw_rect(Rect2(p, Vector2(16, 16)), shade)
				canvas.draw_rect(Rect2(p + Vector2.ONE, Vector2(14, 13)), glass.lightened(flash * 0.35))
				canvas.draw_rect(Rect2(p + Vector2.ONE, Vector2(14, 2)), Color("#fdffff"))
				canvas.draw_rect(Rect2(p + Vector2(2, 12), Vector2(12, 1)), Color(glass.darkened(0.14), 0.7))
				canvas.draw_rect(Rect2(p + Vector2(3, 4), Vector2(1, 6)), Color(1, 1, 1, 0.82))
			else:
				var ink := Color(shade, 0.45 + (0.38 * absf(sin(Time.get_ticks_msec() * 0.012)) if pending else 0.0))
				for step in range(2, 15, 4):
					canvas.draw_rect(Rect2(p + Vector2(step, 1), Vector2(2, 1)), ink)
					canvas.draw_rect(Rect2(p + Vector2(step, 14), Vector2(2, 1)), ink)
					canvas.draw_rect(Rect2(p + Vector2(1, step), Vector2(1, 2)), ink)
					canvas.draw_rect(Rect2(p + Vector2(14, step), Vector2(1, 2)), ink)

static func key_door_texture() -> ImageTexture:
	if _key_door_texture == null:
		var image := Image.create(16, 32, false, Image.FORMAT_RGBA8)
		image.fill(Color("#a8deec"))
		image.fill_rect(Rect2i(1, 1, 14, 30), Color("#e3f8fe"))
		image.fill_rect(Rect2i(3, 3, 10, 26), Color("#c6f4ff"))
		image.fill_rect(Rect2i(3, 5, 1, 21), Color("#f4ffff"))
		image.fill_rect(Rect2i(5, 13, 6, 7), Color("#6ab8cd"))
		image.fill_rect(Rect2i(6, 11, 4, 2), Color("#6ab8cd"))
		image.fill_rect(Rect2i(7, 15, 2, 3), Color("#f6ffff"))
		_key_door_texture = ImageTexture.create_from_image(image)
	return _key_door_texture

class GlassGate extends Node2D:
	var extent: Vector2

	func _draw() -> void:
		var box := Rect2(-extent * 0.5, extent)
		draw_rect(box, Color(0.41, 0.85, 0.94, 0.73))
		draw_rect(box.grow(-2), Color(0.83, 0.97, 1.0, 0.64))
		draw_rect(box.grow(-1), Color("#f1ffff"), false, 2)
		for y in range(5, int(extent.y) - 4, 12):
			draw_rect(Rect2(box.position + Vector2(3, y), Vector2(extent.x - 6, 1)), Color("#68bace"))

class GlassEye extends Node2D:
	var eye: Node2D

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		draw_texture_rect(PixelArt.bubble_texture(), Rect2(-15, -15, 30, 30), false, Color(1, 1, 1, 0.92))
		PixelArt.draw_iris(self, Vector2.ZERO, eye.get("_pupil").position, eye.get("charge"))

class AeroBubbleNode extends Node2D:
	const POP_TIME := 0.32
	const INFLATE_TIME := 0.26
	var respawn_seconds := 2.2
	var bounce_boost := 1.22
	var respawn_left := 0.0
	var burst_left := 0.0
	var inflate_left := 0.0
	var age := 0.0
	var extent := Vector2(16, 16)
	var pop_count := 0
	var armed := true

	func configure(size: Vector2, delay: float, boost: float) -> void:
		extent = size
		respawn_seconds = delay
		bounce_boost = boost
		z_index = 2
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func tick(dt: float, player, hull: Rect2) -> bool:
		age += dt
		burst_left = maxf(0.0, burst_left - dt)
		if respawn_left > 0.0:
			respawn_left = maxf(0.0, respawn_left - dt)
			if respawn_left == 0.0:
				inflate_left = INFLATE_TIME
		else:
			inflate_left = maxf(0.0, inflate_left - dt)
		queue_redraw()
		if respawn_left > 0.0 or inflate_left > 0.0:
			return false
		if not hull.intersects(Rect2(global_position - extent * 0.5, extent)):
			armed = true
			return false
		if not armed:
			return false
		armed = false
		pop_count += 1
		respawn_left = respawn_seconds
		burst_left = POP_TIME
		player.bounce_from_aero(bounce_boost)
		player.sound("puffer_water_breach", -8.0)
		return true

	func _draw() -> void:
		if respawn_left <= 0.0:
			var factor := maxf(0.05, 1.0 - inflate_left / INFLATE_TIME)
			var bounds := extent * factor
			var bob := Vector2(0, roundf(1.4 * sin(age * 3.1)))
			draw_texture_rect(PixelArt.bubble_texture(), Rect2((bob - bounds * 0.5).round(), bounds), false)
		if burst_left > 0.0:
			var phase := 1.0 - burst_left / POP_TIME
			var radius := 6.0 + 24.0 * phase
			for i in 24:
				var u := Vector2.from_angle(float(i) * TAU / 24.0)
				var point := (u * Vector2(radius, radius * 0.74)).round()
				draw_rect(Rect2(point, Vector2(2, 1)), Color(0.71, 0.97, 1.0, 1.0 - phase))
				if i % 3 == 0:
					var drop := (u * (radius + 20.0 * phase) + Vector2.DOWN * phase * phase * 13.0).round()
					draw_rect(Rect2(drop, Vector2(2, 2)), Color(0.95, 1.0, 1.0, 1.0 - phase))

class PixelArt:
	const BUBBLE_PIXELS := [
		"................", ".....oooooo.....", "...ooaaaaaaoo...", "..owwaaaaaaaao..",
		"..owaaaaaaaaao..", ".oaawaaaaabbbco.", ".oaaaaaaaabbbco.", ".oaaaaaaaabbbco.",
		".opaaaaaaabbbco.", ".oppaaaaaabbcco.", ".opppaaaabbccwo.", "..opppbbbcccwo..",
		"..oopccccccwoo..", "...ooowwwwooo...", ".....oooooo.....", "................",
	]
	const BUBBLE_COLORS := {
		"o": Color("#60bfdc"), "a": Color("#caffff85"), "b": Color("#75e4ffba"),
		"c": Color("#a2fff0e6"), "w": Color("#f5ffff"), "p": Color("#eac4f4b8"),
	}
	static var _bubble_texture: ImageTexture

	static func draw_iris(canvas: Node2D, center: Vector2, offset: Vector2, charge: float) -> void:
		var p := (center + offset).round()
		canvas.draw_rect(Rect2(p - Vector2(9, 3), Vector2(18, 6)), Color(0.90, 0.99, 1.0, 0.85))
		canvas.draw_rect(Rect2(p - Vector2(6, 5), Vector2(12, 10)), Color("#abece9"))
		var ink := Color("#377fa6").lerp(Color("#63cfb0"), charge)
		canvas.draw_rect(Rect2(p - Vector2(3, 4), Vector2(6, 8)), ink)
		canvas.draw_rect(Rect2(p - Vector2(1, 3), Vector2(3, 6)), Color("#354d75"))
		canvas.draw_rect(Rect2(p - Vector2(2, 3), Vector2(2, 2)), Color.WHITE)
		if charge > 0.0:
			canvas.draw_rect(Rect2(center + Vector2(-9, 8), Vector2(roundf(18.0 * charge), 1)), Color("#dcfff5"))

	static func bubble_texture() -> ImageTexture:
		if _bubble_texture == null:
			var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for y in BUBBLE_PIXELS.size():
				for x in BUBBLE_PIXELS[y].length():
					if BUBBLE_COLORS.has(BUBBLE_PIXELS[y][x]):
						image.set_pixel(x, y, BUBBLE_COLORS[BUBBLE_PIXELS[y][x]])
			_bubble_texture = ImageTexture.create_from_image(image)
		return _bubble_texture
