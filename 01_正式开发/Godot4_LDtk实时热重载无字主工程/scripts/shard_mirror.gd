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

const HEART := [
	Vector2(0, -7), Vector2(3, -4), Vector2(7, -2), Vector2(10, 1),
	Vector2(10, 4), Vector2(8, 6), Vector2(4, 6), Vector2(0, 3),
	Vector2(-4, 6), Vector2(-8, 6), Vector2(-10, 4), Vector2(-10, 1),
	Vector2(-7, -2), Vector2(-3, -4), Vector2(0, -7),
]

func set_shard_count(value: int, delta: float) -> void:
	count = clampi(value, 0, SHARD_COUNT)
	reveal = move_toward(reveal, 1.0 if count == SHARD_COUNT else 0.0, delta * 1.15)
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
	_draw_heart_reflection(frame, reveal)
	if count == SHARD_COUNT and reveal < 1.0:
		_draw_frame_sweep(frame)

func _draw_heart_reflection(frame: Rect2, amount: float) -> void:
	var center := Vector2(0, frame.end.y + 11).round()
	var points := PackedVector2Array()
	for point: Vector2 in HEART:
		points.append(center + point)
	var intensity := smoothstep(0.64, 1.0, amount)
	draw_colored_polygon(points, Color("#191a2e").lerp(Color("#41324d"), intensity))
	draw_polyline(points, Color("#3b344c").lerp(Color("#d0afe3"), intensity), 1.0)

func _draw_frame_sweep(frame: Rect2) -> void:
	var corners := [frame.position, Vector2(frame.end.x, frame.position.y),
		frame.end, Vector2(frame.position.x, frame.end.y), frame.position]
	for side in range(4):
		var start: Vector2 = corners[side]
		var finish: Vector2 = corners[side + 1]
		var head := clampf(reveal * 4.0 - side, 0.0, 1.0)
		var tail := clampf(reveal * 4.0 - side - 0.42, 0.0, 1.0)
		if head > tail:
			draw_line(start.lerp(finish, tail).round(), start.lerp(finish, head).round(), Color("#e0f5ff"), 2.0)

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
	var x := roundf(clampf(relative.x, glass.position.x + 17, glass.end.x - 17))
	var foot_y := roundf(clampf(relative.y, glass.position.y + 22, glass.end.y - 4))
	var feet := Vector2(x, foot_y)
	var facing := float(player.facing)
	var bone := Color("#dfd3c1")
	var shade := Color("#aa91a2")
	var socket := Color("#2b1328")
	# A low rib cage, four short legs, and a wide, tusked muzzle read in profile.
	draw_set_transform(feet, 0.0, Vector2(facing, 1))
	draw_rect(Rect2(-15, -14, 19, 3), bone)
	draw_rect(Rect2(-15, -12, 4, 6), shade)
	draw_rect(Rect2(-10, -7, 12, 2), shade)
	for rib in range(4):
		draw_rect(Rect2(-10 + rib * 3, -12, 2, 6), bone)
	for leg in [-13, -9, -3, 1]:
		var color := shade if leg in [-9, 1] else bone
		var bottom := -1 if leg in [-9, 1] else 0
		draw_rect(Rect2(leg, -7, 2, 7 + bottom), color)
		draw_rect(Rect2(leg, bottom - 2, 4, 2), color)
	draw_rect(Rect2(-16, -13, 2, 3), shade)
	draw_rect(Rect2(0, -19, 8, 10), bone)
	draw_rect(Rect2(1, -21, 3, 3), shade)
	draw_rect(Rect2(5, -20, 2, 2), bone)
	draw_rect(Rect2(6, -15, 9, 6), bone)
	draw_rect(Rect2(3, -9, 11, 2), shade)
	draw_rect(Rect2(5, -16, 3, 3), socket)
	draw_rect(Rect2(6, -15, 1, 1), Color("#ff503f"))
	draw_rect(Rect2(12, -13, 2, 1), socket)
	draw_rect(Rect2(9, -10, 2, 4), bone)
	draw_rect(Rect2(13, -10, 2, 3), bone)
	draw_set_transform(Vector2.ZERO)
