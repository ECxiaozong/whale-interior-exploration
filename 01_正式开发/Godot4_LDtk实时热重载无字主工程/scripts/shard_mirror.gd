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

func set_shard_count(value: int, delta: float) -> void:
	count = clampi(value, 0, SHARD_COUNT)
	reveal = move_toward(reveal, 1.0 if count == SHARD_COUNT else 0.0, delta * 1.7)
	queue_redraw()

func _draw() -> void:
	var frame := Rect2(-extent * .5, extent)
	draw_rect(frame, Color("#292035"))
	draw_rect(frame.grow(-2), Color("#93729c"))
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

func _draw_shards(glass: Rect2) -> void:
	for i in range(mini(count, SHARDS.size())):
		var points := PackedVector2Array()
		for vertex: Vector2 in SHARDS[i]:
			points.append((glass.position + vertex * glass.size).round())
		draw_colored_polygon(points, Color("#5d8ca3").lightened(i * .055))
		points.append(points[0])
		draw_polyline(points, Color("#b9eaff"), 1.0)
		var from := points[0].lerp(points[2], .25)
		draw_line(from, from + Vector2(5, -4), Color("#e2faff"), 1.0)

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
	var x := roundf(clampf(relative.x, glass.position.x + 10, glass.end.x - 10))
	var foot_y := roundf(clampf(relative.y, glass.position.y + 27, glass.end.y - 4))
	var pivot := Vector2(x, foot_y - 21)
	var bone := Color("#dfd3c1")
	var shade := Color("#aa91a2")
	draw_rect(Rect2(pivot + Vector2(-6, 0), Vector2(12, 7)), bone)
	draw_rect(Rect2(pivot + Vector2(-7, 2), Vector2(14, 4)), bone)
	draw_rect(Rect2(pivot + Vector2(-4, 7), Vector2(8, 3)), bone)
	for sign_x in [-1, 1]:
		var side := float(sign_x)
		draw_rect(Rect2(pivot + Vector2(side * 3 - 1, 3), Vector2(3, 2)), Color("#2b1328"))
		draw_rect(Rect2(pivot + Vector2(side * 3, 3), Vector2(1, 1)), Color("#ff503f"))
		draw_line(pivot + Vector2(side * 4, 11), pivot + Vector2(side * 7, 16), shade, 1.0)
		draw_line(pivot + Vector2(side * 2, 17), pivot + Vector2(side * 4, 21), bone, 1.0)
	draw_rect(Rect2(pivot + Vector2(-1, 8), Vector2(2, 1)), Color("#513b50"))
	draw_rect(Rect2(pivot + Vector2(-1, 10), Vector2(2, 8)), shade)
	for rib in range(3):
		draw_rect(Rect2(pivot + Vector2(-4 + rib, 11 + rib * 2), Vector2(8 - 2 * rib, 1)), bone)
