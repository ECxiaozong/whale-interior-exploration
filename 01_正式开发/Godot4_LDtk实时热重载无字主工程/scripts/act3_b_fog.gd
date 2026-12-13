extends Node2D
## A3_04 的「黑雾」：一整块体积雾，固定画在中景后壁之前、机关与地形之后，
## 所以它只压暗远景，不会挡住烛台、玩家或机关。
## 雾面烘焙成两张贴图（暗芯 + 受光下沿），运行时只做漂移与气丝推进；
## 风向来自 B 区那台换向风口，玩家可以靠雾的流向读出当前风朝哪边吹。

const INK := Color("#0a0812")
const RIM := Color("#7890b4")
const WISP := Color("#8ba3c6")
const CELL := 4

var band := Rect2()
var wind := 0.0
var clock := 0.0
var density := 1.0

var _core: ImageTexture
var _rim: ImageTexture
var _wisp := PackedVector2Array()
var _drift := PackedFloat32Array()

func _ready() -> void:
	z_as_relative = false
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func build(rect: Rect2) -> void:
	band = rect
	_bake()

func _bake() -> void:
	if band.size.x < CELL or band.size.y < CELL:
		return
	var w := int(band.size.x) / CELL
	var h := int(band.size.y) / CELL
	var core := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rim := Image.create(w, h, false, Image.FORMAT_RGBA8)
	# 三层分形噪声叠出云团，避免规则噪点把雾画成一张网纹布。
	var noise := FastNoiseLite.new()
	noise.frequency = 0.075
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	for y in h:
		# 上下两端收口、中间最浓：一块悬在屋脊下的雾团，而不是一块黑板。
		var u := float(y) / maxf(1.0, h - 1.0)
		var fade := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.55)
		# 下沿受房间冷光，雾底留一道薄薄的反光，浓黑背景里也能看出体积。
		var lit: float = exp(-pow((u - 0.80) / 0.16, 2.0))
		for x in w:
			var n: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var alpha: float = density * fade * (0.58 + 0.42 * n)
			core.set_pixel(x, y, Color(INK.r, INK.g, INK.b, clampf(alpha, 0.0, 0.94)))
			var shine: float = lit * (0.10 + 0.42 * n) * (0.35 + 0.65 * fade)
			rim.set_pixel(x, y, Color(RIM.r, RIM.g, RIM.b, clampf(shine, 0.0, 0.46)))
	_core = ImageTexture.create_from_image(core)
	_rim = ImageTexture.create_from_image(rim)
	_wisp.clear()
	_drift.clear()
	for i in 44:
		_wisp.append(Vector2(randf() * band.size.x, band.position.y + band.size.y * (0.16 + randf() * 0.70)))
		_drift.append(randf() * band.size.x)

func _process(delta: float) -> void:
	clock += delta
	if band.size.x <= 0.0:
		return
	var side: float = signf(wind)
	var speed: float = absf(wind)
	for i in _wisp.size():
		# 顺风漂移；停风时只剩极慢的呼吸，避免整块雾看起来是静止贴图。
		var step: float = side * (5.0 + speed * (0.26 + 0.015 * i)) * delta
		step += sin(clock * 0.7 + i * 1.7) * 3.0 * delta
		_drift[i] = fposmod(_drift[i] + step, band.size.x)
	queue_redraw()

func _draw() -> void:
	if band.size.x < CELL or band.size.y < CELL:
		return
	if _core != null:
		draw_texture_rect(_core, band, false)
	if _rim != null:
		draw_texture_rect(_rim, band, false)
	# 顺风拖出的气丝：短横线两端渐隐，方向直接表示当前风口朝哪边吹。
	var speed := clampf(absf(wind) / 72.0, 0.0, 1.0)
	var side: float = signf(wind)
	for i in _wisp.size():
		var base: Vector2 = _wisp[i]
		var x := band.position.x + _drift[i]
		var y := base.y
		var length := 3.0 + 9.0 * speed
		var head := Vector2(x, y)
		var tail := head - Vector2(side * length, 0.0)
		draw_line(tail.round(), head.round(), Color(WISP, 0.14 + 0.34 * speed), 1)
		draw_line(head.round(), (head + Vector2(side * 2.0, 0.0)).round(), Color(WISP, 0.07 + 0.16 * speed), 1)
