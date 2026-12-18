extends Node2D

const SHARD_COUNT := 5
const SHARDS := [
	[Vector2(0, 0), Vector2(.55, 0), Vector2(.43, .42), Vector2(0, .52)],
	[Vector2(.55, 0), Vector2(1, 0), Vector2(1, .47), Vector2(.64, .55), Vector2(.43, .42)],
	[Vector2(0, .52), Vector2(.43, .42), Vector2(.64, .55), Vector2(.53, 1), Vector2(0, 1)],
	[Vector2(.64, .55), Vector2(1, .47), Vector2(1, .77), Vector2(.59, .77)],
	[Vector2(.59, .77), Vector2(1, .77), Vector2(1, 1), Vector2(.53, 1)],
]

var player: Node2D
var extent := Vector2(96, 96)
var count := 0
var reveal := 0.0
var _glass_pixels := Vector2i.ZERO
var _shard_textures: Array[ImageTexture] = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_shard_count(value: int, delta: float) -> void:
	count = clampi(value, 0, SHARD_COUNT)
	reveal = move_toward(reveal, 1.0 if count == SHARD_COUNT else 0.0, delta * 1.15)
	queue_redraw()

func _draw() -> void:
	var frame := Rect2(-extent * .5, extent)
	draw_rect(frame, Color("#292035"))
	draw_rect(frame.grow(-2), Color("#93729c"))
	draw_rect(frame.grow(-3), Color("#49394f"))
	draw_rect(frame.grow(-5), Color("#b3a3b5"))
	for corner in [frame.position, Vector2(frame.end.x - 5, frame.position.y),
			Vector2(frame.position.x, frame.end.y - 5), frame.end - Vector2(5, 5)]:
		draw_rect(Rect2(corner + Vector2.ONE, Vector2(3, 3)), Color("#bc9da9"))
		draw_rect(Rect2(corner + Vector2.ONE, Vector2.ONE), Color("#efe4dc"))
	var glass := frame.grow(-6)
	draw_rect(glass, Color("#171221"))
	if count < SHARD_COUNT:
		_draw_shards(glass)
	else:
		_draw_other_side(glass)
		if is_instance_valid(player):
			_draw_reflection(glass)
		draw_rect(glass, Color(0.66, 0.88, 1.0, (1.0 - reveal) * .68))
	_draw_tally(frame)
	_draw_heart_reflection(frame, reveal)
	if count == SHARD_COUNT and reveal < 1.0:
		_draw_frame_sweep(frame)

func _draw_heart_reflection(frame: Rect2, amount: float) -> void:
	var center := Vector2(0, frame.end.y + 11).round()
	var intensity := smoothstep(0.64, 1.0, amount)
	var fill := Color("#191a2e").lerp(Color("#41324d"), intensity)
	var rim := Color("#3b344c").lerp(Color("#d0afe3"), intensity)
	# Crisp 1:1 pixel heart silhouette matching teammate proportions (no anti-aliased polygon).
	var spans := [[-6, 1, 2], [-5, 2, 4], [-4, 1, 6], [-3, 1, 7], [-2, 1, 8], [-1, 1, 9],
		[0, 1, 10], [1, 1, 10], [2, 1, 10], [3, 1, 9], [4, 2, 8], [5, 2, 7], [6, 4, 6]]
	for s in spans:
		draw_rect(Rect2(center + Vector2(-float(s[2]), float(s[0])), Vector2(float(s[2]) * 2.0, 1.0)), fill)
	draw_rect(Rect2(center + Vector2(-7, -2), Vector2(1, 3)), rim)
	draw_rect(Rect2(center + Vector2(6, -2), Vector2(1, 3)), rim)

func _draw_frame_sweep(frame: Rect2) -> void:
	var corners := [frame.position, Vector2(frame.end.x, frame.position.y),
		frame.end, Vector2(frame.position.x, frame.end.y), frame.position]
	for side in range(4):
		var start: Vector2 = corners[side]
		var finish: Vector2 = corners[side + 1]
		var head := clampf(reveal * 4.0 - side, 0.0, 1.0)
		var tail := clampf(reveal * 4.0 - side - 0.42, 0.0, 1.0)
		if head > tail:
			var a := start.lerp(finish, tail).round()
			var b := start.lerp(finish, head).round()
			var pos := Vector2(minf(a.x, b.x), minf(a.y, b.y))
			var sz := (b - a).abs().max(Vector2(2.0, 2.0))
			draw_rect(Rect2(pos, sz), Color("#e0f5ff"))

func _draw_shards(glass: Rect2) -> void:
	if count == 0:
		return
	var pixels := Vector2i(glass.size.round())
	if pixels.x < 1 or pixels.y < 1:
		return
	if pixels != _glass_pixels:
		_glass_pixels = pixels
		_shard_textures.clear()
	while _shard_textures.size() < count:
		var i := _shard_textures.size()
		var last_pixel := Vector2(pixels - Vector2i.ONE)
		var points := PackedVector2Array()
		var bounds := Rect2()
		for vertex: Vector2 in SHARDS[i]:
			var point := (vertex * last_pixel).round()
			bounds = Rect2(point, Vector2.ZERO) if points.is_empty() else bounds.expand(point)
			points.append(point)
		var image := Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
		var fill := Color("#5d8ca3").lightened(i * .055)
		for y in range(int(bounds.position.y), int(bounds.end.y) + 1):
			for x in range(int(bounds.position.x), int(bounds.end.x) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(x, y), points):
					var stripe := posmod(x + y * 2 + i * 13, 52)
					var silver := fill
					if stripe < 4:
						silver = Color("#dbf2f5")
					elif stripe < 12:
						silver = Color("#a3c6ce")
					elif stripe > 34:
						silver = Color("#45596b")
					image.set_pixel(x, y, silver)
		for j in points.size():
			_ink_line(image, points[j], points[(j + 1) % points.size()], Color("#b9eaff"))
		var glint := points[0].lerp(points[2], .25).round()
		_ink_line(image, glint, glint + Vector2(5, -4), Color("#e2faff"))
		_shard_textures.append(ImageTexture.create_from_image(image))
	for i in count:
		draw_texture(_shard_textures[i], glass.position.round())

static func _ink_line(image: Image, start: Vector2, end: Vector2, ink: Color) -> void:
	var span := (end - start).abs()
	var steps := maxi(1, int(maxf(span.x, span.y)))
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	for step in steps + 1:
		var point := Vector2i(start.lerp(end, float(step) / steps).round())
		if bounds.has_point(point):
			image.set_pixelv(point, ink)

func _draw_tally(frame: Rect2) -> void:
	for i in range(SHARD_COUNT):
		var point := Vector2((i - 2) * 9.0, frame.end.y - 3.0)
		var color := Color("#d1fbff") if i < count else Color("#40324f")
		draw_rect(Rect2(point - Vector2(2, 1), Vector2(5, 3)), color)
		draw_rect(Rect2(point - Vector2(1, 2), Vector2(3, 5)), color)

func _draw_other_side(glass: Rect2) -> void:
	draw_rect(glass, Color("#52162b"))
	draw_rect(Rect2(glass.position, Vector2(glass.size.x, glass.size.y * .38)), Color("#31152f"))
	var horizon := roundf(glass.position.y + glass.size.y * .7)
	var floor_y := glass.end.y
	var moon := (glass.position + glass.size * Vector2(.68, .31)).round()
	draw_rect(Rect2(moon - Vector2(7, 6), Vector2(14, 12)), Color("#ef5c53"))
	draw_rect(Rect2(moon - Vector2(8, 4), Vector2(16, 8)), Color("#ef5c53"))
	for i in range(9):
		var x := floorf(glass.position.x + glass.size.x * (i + .35) / 9)
		var height := 7 + (i * 11) % 23
		draw_rect(Rect2(x, horizon - height, 4, height), Color("#291224"))
		draw_rect(Rect2(x + 1, horizon - height - 3, 2, 3), Color("#291224"))
	draw_rect(Rect2(glass.position.x, horizon, glass.size.x, floor_y - horizon), Color("#251723"))
	for i in range(6):
		var x := floorf(glass.position.x + glass.size.x * i / 6)
		var y := horizon + 3 + i % 3 * 3
		draw_rect(Rect2(x, y, floorf(glass.size.x / 7), 2), Color("#c44243"))
		draw_rect(Rect2(x + 2, y + 2, 4, 1), Color("#e66845"))

func _draw_reflection(glass: Rect2) -> void:
	var relative := player.global_position - global_position
	if absf(relative.x) > extent.x * .72 or absf(relative.y) > extent.y:
		return
	var x := roundf(clampf(relative.x, glass.position.x + 12, glass.end.x - 12))
	var foot_y := roundf(clampf(relative.y, glass.position.y + 15, glass.end.y - 4))
	var origin := Vector2(x - 12, foot_y - 13)
	# Side view with a broad muzzle, curved tusk, barrel ribs and four short legs.
	var rows := [
		".....bbb................",
		"....bbebbb..bbbbbbbbb...",
		".bbbbbbbbsbbbsbsbsbsbbb.",
		"bbbbssbbbb..bsbsbsbsb.sb",
		"bbb...bbbs..bsbsbsbsb..s",
		".bt..bbb.b..bsbsbsbsb...",
		"..tbbbb..bb..bbbbbbb....",
		".........sb...s..s.bb...",
		".........sb...s..s..b...",
		"........s.b..s...s..b...",
		"........s.b..s..s...b...",
		".......ss.b.ss..ss..b...",
		".........bb........bb...",
	]
	var inks := {"b": Color("#dfd3c1"), "s": Color("#aa91a2"), "t": Color("#fff1cf"), "e": Color("#ff503f")}
	for y in rows.size():
		var row: String = rows[y]
		for col in row.length():
			var pixel := row.substr(col, 1)
			if inks.has(pixel):
				draw_rect(Rect2(origin + Vector2(col, y), Vector2.ONE), inks[pixel])
