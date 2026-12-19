extends Node2D
## 管风琴与拱肋只在相机跨过逻辑像素时重绘。钟摆与浮尘单独跟拍。
const BAY := 176
const BRASS := Color("#564834")
const GILT := Color("#806848")
const FLUTE := Color("#142642")
const RIDGE := Color("#192f50")
const BRONZE := Color("#403732")
const PATINA := Color("#564834")
const TINTS := [Color("#46439a"), Color("#158888"), Color("#b3804b"), Color("#35699c"), Color("#755991")]
var chamber_id := ""
var contour := 0
var cascade_direction := 1
var flute_tint := FLUTE
var ridge_tint := RIDGE
var extent: Vector2i
var drift := Vector2i.ZERO
var air: Chimes

func setup(room_size: Vector2, room_id: String = "") -> void:
	chamber_id = room_id
	name = "Act4MusicBackdropFX"
	z_index = -28
	extent = Vector2i(room_size)
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	air = Chimes.new()
	air.use_parent_material = true
	add_child(air)

func _ready() -> void:
	# 环境工厂先 setup 再挂到房间，挂载时才能读到关卡标识。
	if chamber_id.is_empty():
		chamber_id = get_parent().level.identifier
	var key := chamber_id.hash()
	contour = key % 3
	cascade_direction = 1 if key % 2 == 0 else -1
	var tint: Color = TINTS[key % TINTS.size()]
	flute_tint = FLUTE.lerp(tint, 0.035)
	ridge_tint = RIDGE.lerp(tint, 0.035)
	air.chime_count = 1 + (key ^ (key >> 5)) % 4
	air.drop = key % 7

func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var travel := camera.get_screen_center_position() - Vector2(extent) * 0.5
	var offset := Vector2i((travel * Vector2(0.16, 0.12)).round())
	if drift != offset:
		drift = offset
		queue_redraw()

func _draw() -> void:
	var mid := Color("#0d2444")
	for y in range(0, extent.y, 4):
		var h := 2.0 * y / (extent.y - 4)
		var shade := Color("#091832").lerp(mid, h) if h < 1.0 else mid.lerp(Color("#071326"), h - 1.0)
		draw_rect(Rect2(0, y, extent.x, 4), shade)
	air.suspensions.clear()
	# 同一排音管从穹顶贯通至房底，管口、管脚与承重廊共用同一视差。
	var base := extent.y + 64 + drift.y
	for x in range(-96, extent.x + BAY, BAY):
		var apex := Vector2i(x, 37) + drift
		_vault(apex)
		air.suspensions.append(apex)
		for side: int in [-1, 1]:
			for i in 5:
				var y := 169 - i * 17
				if contour == 0:
					y = 83 + i * 18
				elif contour == 2:
					y = 126 + cascade_direction * side * (10 + i * 10)
				_pipe(Vector2i(x + side * (22 + i * 14), y) + drift, base)
		if extent.y > 320:
			_gallery(Vector2i(x, 288) + drift)
	# 侧窗折射的两束光，边缘用窄阶梯软化。
	for x in range(52, extent.x + extent.y, BAY):
		for y in range(0, extent.y, 3):
			var left := x + drift.x - floori(y * 0.47)
			var strength := 1.0 - 0.75 * y / extent.y
			draw_rect(Rect2(left - 6, y, 39, 3), Color("#69ffe8", 0.023 * strength))
			draw_rect(Rect2(left, y, 13, 3), Color("#ffda85", 0.042 * strength))
			draw_rect(Rect2(left + 18, y, 3, 3), Color("#bbfff0", 0.058 * strength))
	draw_rect(Rect2(Vector2.ZERO, Vector2(extent)), Color("#090e26", 0.14))

func _vault(apex: Vector2i) -> void:
	for side: int in [-1, 1]:
		var last_y := apex.y
		for i in range(0, 87, 2):
			var x := apex.x + side * i
			var y := apex.y + roundi(84.0 * (1.0 - sqrt(1.0 - pow(i / 88.0, 2))))
			draw_rect(Rect2(x, last_y, 2, y - last_y + 9), Color("#121e34"))
			draw_rect(Rect2(x, last_y + 2, 2, y - last_y + 2), Color("#253754"))
			draw_rect(Rect2(x, last_y + 14, 2, y - last_y + 2), Color("#1b2e48"))
			if i % 16 == 0:
				draw_rect(Rect2(x, y + 6, 2, 4), Color("#354358"))
			last_y = y
	draw_rect(Rect2(apex.x - 4, apex.y - 2, 9, 13), Color("#253754"))
	draw_rect(Rect2(apex.x - 1, apex.y + 2, 3, 6), BRASS)

func _gallery(center: Vector2i) -> void:
	# 石楣横跨整湾，拱肩向两侧渐厚，拱心嵌铜制音孔。
	var x := center.x - BAY / 2
	var y := center.y
	draw_rect(Rect2(x, y - 5, BAY, 13), Color("#10213a"))
	draw_rect(Rect2(x, y - 4, BAY, 2), Color("#253754"))
	draw_rect(Rect2(x, y - 2, BAY, 1), Color("#403732"))
	for i in 11:
		draw_rect(Rect2(x + 16*i, y, 15, 5), Color("#162744"))
		draw_rect(Rect2(x + 16*i + 5, y + 1, 5, 3), Color("#102640"))
	for side: int in [-1, 1]:
		for i in 22:
			var px := center.x + side * (4*i + 2) - 2
			var depth := roundi(37.0 * pow(i / 21.0, 3))
			draw_rect(Rect2(px, y + 6, 4, depth + 5), Color("#192e4a"))
			draw_rect(Rect2(px, y + depth + 8, 4, 2), Color("#253754"))
			draw_rect(Rect2(px, y + depth + 11, 4, 1), BRONZE)
	draw_rect(Rect2(center.x - 6, y - 6, 12, 15), Color("#253754"))
	draw_rect(Rect2(center.x - 4, y - 4, 8, 15), Color("#17263e"))
	draw_rect(Rect2(center.x - 2, y - 1, 4, 9), BRASS)
	draw_rect(Rect2(center.x - 1, y + 1, 2, 5), Color("#322938"))

func _pipe(crown: Vector2i, base: int) -> void:
	var x := crown.x - 6
	var y := crown.y
	var h := base - y
	draw_rect(Rect2(x, y, 13, h), Color("#0e1b30"))
	draw_rect(Rect2(x + 1, y, 9, h), flute_tint)
	draw_rect(Rect2(x + 2, y, 3, h), ridge_tint)
	draw_rect(Rect2(x + 3, y, 1, h), Color("#1d3557"))
	draw_rect(Rect2(x + 8, y, 1, h), ridge_tint)
	# 开口、唇片、束箍和铆钉。
	draw_rect(Rect2(x + 2, y - 3, 9, 5), Color("#1d3557"))
	draw_rect(Rect2(x + 3, y - 2, 7, 2), Color("#0b1d38"))
	draw_rect(Rect2(x + 2, y + 14, 8, 6), Color("#091832"))
	draw_rect(Rect2(x + 3, y + 19, 6, 2), Color("#1d3557"))
	for band: int in [y + 3, y + 26, base - 94 + posmod(x - drift.x, 19)]:
		draw_rect(Rect2(x - 1, band, 15, 4), Color("#362f43"))
		draw_rect(Rect2(x, band, 12, 2), BRONZE)
		draw_rect(Rect2(x + 2, band, 4, 1), PATINA)
		draw_rect(Rect2(x + 9, band + 1, 1, 1), PATINA)

class Chimes extends Node2D:
	var suspensions: Array[Vector2i] = []
	var chime_count := 3
	var drop := 0
	@onready var music = get_node("/root/AudioManager")
	@onready var hall = get_parent()

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var now: float = hall.get_parent().elapsed
		var clock: float = music.beat_clock()
		var phase := (clock if clock >= 0.0 else now) * TAU * 96.0 / 60.0
		for apex in suspensions:
			for i in chime_count:
				var offset := (2*i - chime_count + 1) * 4
				var x := apex.x + offset
				var y := apex.y + 12
				var segment := 10 + drop - absi(offset) / 3
				var head := y + 4*segment
				if not _clear_head(x, head):
					continue
				var swing := roundi(2.0 * sin(phase + i * 0.55 + apex.x * 0.01))
				for j in 4:
					draw_rect(Rect2(x + roundi(swing * j / 3.0), y, 1, segment), Color("#324054"))
					y += segment
				x += swing
				draw_rect(Rect2(x - 2, y, 5, 17), Color("#483834"))
				draw_rect(Rect2(x - 1, y, 1, 15), GILT)
				draw_rect(Rect2(x - 3, y + 15, 7, 2), Color("#675038"))
				draw_rect(Rect2(x, y + 18, 1, 2), Color("#977954"))
		var size: Vector2i = hall.extent
		for i in range(0, size.x * size.y, 1967):
			var x := i % size.x + roundi(4.0 * sin(i + now * 0.6))
			var y := floori(fposmod(i * 0.73 - now * (3 + i % 6), size.y))
			var glow := 0.38 + 0.26 * sin(now * 1.8 + i)
			var tint := Color("#ffce78") if i % 3 == 0 else Color("#80efdf")
			draw_rect(Rect2(x - 1, y - 1, 3, 3), Color(tint, glow * 0.18))
			draw_rect(Rect2(x, y, 1, 1), Color(tint, glow))

	# 连同摆幅和钟唇，钟身距两侧岩柱至少 32px。允许吊索从天花板垂下。
	func _clear_head(x: int, y: int) -> bool:
		if x < 37 or x > hall.extent.x - 37:
			return false
		var bay := Rect2(x-37, y, 74, 20)
		for wall: Rect2 in hall.get_parent().grid.solids:
			if bay.intersects(wall):
				return false
		return true

class PipeWhisper extends Node2D:
	const Keys := preload("res://scripts/pixel_keycap_fx.gd")
	const MINT := Color("#85ffe1")
	# 以章鱼祭坛中心为原点，沿管中线绕过弯角。
	const START := Vector2(72, 8)
	const BEND := Vector2(72, -136)
	const END := Vector2(216, -136)
	@onready var room = get_parent()
	var waiting := 0.0
	var opacity := 0.0

	func _ready() -> void:
		name = "PipeWhisper"
		hide()
		z_index = 5
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = ink

	func _physics_process(dt: float) -> void:
		var hero = room.player
		visible = is_instance_valid(hero) and hero.octopus_unlocked
		if not visible:
			waiting = 0.0
			opacity = 0.0
			return
		var feet: Vector2 = hero.position
		var near_mouth := feet.x >= 13.5 * 16 and feet.x < 17.5 * 16 and feet.y > 9.5 * 16
		waiting = waiting + dt if near_mouth and hero.last_cling == Vector2.ZERO else 0.0
		opacity = move_toward(opacity, 1.0 if waiting > 0.35 else 0.0, dt * (6.0 if waiting > 0.35 else 14.0))
		queue_redraw()

	func _draw() -> void:
		var t: float = room.elapsed
		for i in 23:
			var d := fposmod(i * 12.5 + 33.0 * t, 288.0)
			var p := START + Vector2.UP * d
			if d >= 150.0:
				p = END - Vector2.RIGHT * (288.0 - d)
			elif d > 138.0:
				var u := (d - 138.0) / 12.0
				p = BEND + Vector2(u * u, (1.0 - u) * (1.0 - u)) * 6.0
			p = (p + Vector2.from_angle(t * 2.0 + i * 2.4) * 2.0).round()
			var tint := MINT if i % 3 else Color("#ffcf72")
			var fade := smoothstep(0.0, 14.0, minf(d, 288.0 - d))
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(7, 7)), Color(tint, fade * 0.08))
			draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), Color(tint, fade * 0.25))
			draw_rect(Rect2(p, Vector2.ONE), Color(tint, fade))
		if opacity > 0.0:
			var alpha := opacity * (0.83 + 0.17 * sin(t * 5.0))
			var at := Vector2(64, -29)
			# 授能卡跟随角色，短暂共存时让出一行。
			if room.has_node("AbilityCeremonyFX") and absf(room.player.position.y - 38.0 - (position.y + at.y)) < 23.0:
				at.y -= 18
			var w := Keys.keycap_size("SHIFT_FULL").x
			Keys.draw_keycap(self, at - Vector2(w + 8, 0), "SHIFT_FULL", 1, MINT, false, alpha)
			Keys.draw_glyph(self, at + Vector2(-6, 3), "+", 1, Color(MINT, alpha))
			Keys.draw_keycap(self, at, "UP", 1, MINT, false, alpha)
