extends Node2D
## 暗室小跳豆（原创像素致敬彩蛋）：
## 在幽暗溶洞角落轻轻弹跳的小圆豆生灵，玩家靠近或开虾炮闪光时会兴奋蹦跳并转头张望。

static var _tex_idle: ImageTexture = null
static var _tex_hop: ImageTexture = null

var _origin := Vector2.ZERO
var _sprite: Sprite2D = null
var _halo: Sprite2D = null
var _phase := 0.0
var _hop_t := 0.0
var _hop_active := false
var _pause_left := 0.65
var _excited := 0.0
var _drift_x := 0.0
var _drift_dir := 1.0

static func _make_tex(hopping: bool) -> ImageTexture:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color("#3d2b3d")
	var body := Color("#f5d9b8")
	var hi := Color("#fff4de")
	var blush := Color("#f29aa8")
	var eye := Color("#1a1423")
	var sprout := Color("#7ee8a8")
	# 100% 原创微圆小跳豆轮廓：软糯圆豆 + 头顶小嫩芽 + 豆豆小脚
	var rows: Array[String] = [
		".....GG.....",
		"....G..G....",
		"...OOOOOO...",
		"..OHHHHBOO..",
		".OHHBBBBBB..",
		".OBBEBBBEBO.",
		".OBPBBBBPBO.",
		".OBBBBBBBBO.",
		"..OBBBBBBO..",
		"...OOOOOO...",
		"...O....O..." if hopping else "..OO....OO..",
		"............",
	]
	var pal := {
		"O": outline,
		"B": body,
		"H": hi,
		"P": blush,
		"E": eye,
		"G": sprout,
	}
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var ch := line.substr(x, 1)
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)

static func _get_tex(hopping: bool) -> ImageTexture:
	if _tex_idle == null:
		_tex_idle = _make_tex(false)
		_tex_hop = _make_tex(true)
	return _tex_hop if hopping else _tex_idle

func configure(origin: Vector2, glow_tex: ImageTexture, add_mat: CanvasItemMaterial) -> void:
	_origin = origin
	position = origin
	z_index = 2
	_phase = fmod(origin.x * 0.07 + origin.y * 0.03, TAU)

	_halo = Sprite2D.new()
	_halo.name = "BeanHalo"
	_halo.texture = glow_tex
	_halo.material = add_mat
	_halo.scale = Vector2(0.24, 0.24)
	_halo.modulate = Color(1.0, 0.90, 0.72, 0.24)
	add_child(_halo)

	_sprite = Sprite2D.new()
	_sprite.name = "BeanArt"
	_sprite.texture = _get_tex(false)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sprite.material = unshaded
	_sprite.modulate = Color(0.92, 0.90, 0.88, 1.0)
	add_child(_sprite)

func excite() -> void:
	_excited = 1.6
	_pause_left = minf(_pause_left, 0.06)

func step_bean(dt: float, hero: Node2D, room_flashing: bool) -> void:
	_phase = fmod(_phase + dt * 2.4, TAU)
	if room_flashing:
		_excited = maxf(_excited, 1.2)
	var hero_near := false
	if is_instance_valid(hero):
		var delta: Vector2 = hero.global_position - _origin
		hero_near = delta.length() < 84.0
		if absf(delta.x) > 4.0:
			_sprite.flip_h = delta.x < 0.0
		if hero_near and not hero.is_on_floor():
			_excited = maxf(_excited, 0.9)
	_excited = maxf(0.0, _excited - dt)

	var hop_dur := 0.30 if _excited > 0.0 else 0.40
	var hop_h := 8.5 if _excited > 0.0 else 5.0
	if _hop_active:
		_hop_t += dt / hop_dur
		if _hop_t >= 1.0:
			_hop_active = false
			_hop_t = 0.0
			_pause_left = 0.14 if _excited > 0.0 else (0.55 if hero_near else 1.05)
			_sprite.texture = _get_tex(false)
			_sprite.scale = Vector2(1.16, 0.84)
		else:
			var arc := 4.0 * _hop_t * (1.0 - _hop_t)
			_drift_x = clampf(_drift_x + _drift_dir * dt * 10.0, -7.0, 7.0)
			if absf(_drift_x) >= 6.8:
				_drift_dir = -_drift_dir
			position = Vector2(roundf(_origin.x + _drift_x), roundf(_origin.y - arc * hop_h))
			_sprite.texture = _get_tex(arc > 0.25)
			var stretch := 1.0 + 0.14 * (1.0 - absf(_hop_t * 2.0 - 1.0))
			_sprite.scale = Vector2(1.0 / stretch, stretch)
	else:
		position = Vector2(roundf(_origin.x + _drift_x), roundf(_origin.y))
		_sprite.scale = _sprite.scale.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
		_pause_left -= dt
		if _pause_left <= 0.0:
			_hop_active = true
			_hop_t = 0.0
	if _halo != null:
		var pulse := 0.22 + 0.08 * sin(_phase) + (0.14 if _excited > 0.0 else 0.0)
		_halo.modulate.a = pulse
