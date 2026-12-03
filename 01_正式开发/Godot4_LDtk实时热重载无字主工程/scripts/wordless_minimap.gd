extends CanvasLayer

const Format := preload("res://scripts/world_room_format.gd")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const SCREEN := Vector2i(512, 288)
const INK := [Color("#51c1ae"), Color("#acd56b"), Color("#72c6ee"),
	Color("#db6a83"), Color("#ab87df"), Color("#e4b865")]

var _main: Node
var _snapshot := {}
var _world_key := ""
var _rooms := {}
var _visited := {} # room id -> set of local screen coordinates
var _altars := {}
var _canvas: MapCanvas
var _hero: Node2D
var _here := ""
var _cell := Vector2i.ZERO
var _pulse_in := 0.0

func _init() -> void:
	name = "WordlessMinimap"
	layer = 25
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_canvas = MapCanvas.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func setup(main_node: Node) -> void:
	if _main != main_node:
		_bind_hero(null)
		reset_exploration()
		_snapshot = {}
		_rooms.clear()
	_main = main_node
	_sync()

func mark_visited(room_id: String, screen_cell := Vector2i.ZERO) -> void:
	if not _rooms.has(room_id) or not Rect2i(Vector2i.ZERO, _rooms[room_id].grid).has_point(screen_cell):
		return
	if not _visited.has(room_id):
		_visited[room_id] = {}
	if not _visited[room_id].has(screen_cell):
		_visited[room_id][screen_cell] = true
		_redraw()

func mark_altar(room_id: String) -> void:
	if _rooms.has(room_id):
		_altars[room_id] = true
		_redraw()

func toggle() -> void:
	set_open(not visible)

func set_open(open: bool) -> void:
	visible = open
	if open:
		_sync()
		_redraw()

func is_open() -> bool:
	return visible

func reset_exploration() -> void:
	_visited.clear()
	_altars.clear()
	_here = ""
	_redraw()

## Number of distinct explored screens, including each half of a shaft or corridor.
func get_visited_count() -> int:
	var count := 0
	for cells: Dictionary in _visited.values():
		count += cells.size()
	return count

func _redraw() -> void:
	if visible and is_instance_valid(_canvas):
		_canvas.queue_redraw()

func _process(delta: float) -> void:
	_sync()
	if visible:
		_pulse_in -= delta
		if _pulse_in <= 0.0:
			_pulse_in = 1.0 / 15.0
			_redraw()

func _bind_hero(hero: Node2D) -> void:
	if is_instance_valid(_hero) and _hero.is_connected("altar_touched", _altar_touched):
		_hero.disconnect("altar_touched", _altar_touched)
	_hero = hero
	if is_instance_valid(_hero) and _hero.has_signal("altar_touched"):
		_hero.connect("altar_touched", _altar_touched)

func _altar_touched(area: Area2D) -> void:
	# Main handles this signal first and marks the altar after the save succeeds.
	if is_instance_valid(_main) and area.has_meta("attuned_act") and _main.checkpoint_room == _main.current:
		mark_altar(_main.current)

func _sync() -> void:
	if not is_instance_valid(_main):
		return
	var snapshot: Dictionary = _main.rooms
	if not is_same(snapshot, _snapshot):
		var key := str(_main.get("save_path"))
		if key != _world_key:
			reset_exploration()
		_world_key = key
		_snapshot = snapshot
		_index_rooms(snapshot)
	if _hero != _main.player:
		_bind_hero(_main.player)
	_here = _main.current
	if is_instance_valid(_hero) and _rooms.has(_here):
		# The player origin is at its feet. Match the snap camera at the shaft lip.
		_cell = _screen_at(_hero.position - Vector2.DOWN, _rooms[_here].grid)
		mark_visited(_here, _cell)

static func _screen_at(pos: Vector2, grid: Vector2i) -> Vector2i:
	return Vector2i((pos / Vector2(SCREEN)).floor()).clamp(Vector2i.ZERO, grid - Vector2i.ONE)

func _index_rooms(snapshot: Dictionary) -> void:
	_rooms.clear()
	for id: String in snapshot:
		var room: Dictionary = snapshot[id]
		var bounds := Rect2i(room.worldX, room.worldY, room.pxWid, room.pxHei)
		var grid := Vector2i((Vector2(bounds.size) / Vector2(SCREEN)).ceil())
		var act := int(Format.fields(room.get("fieldInstances")).get("act", room.get("act", 1)))
		var doors := []
		for group: Dictionary in room.get("layerInstances", []):
			for entity: Dictionary in group.get("entityInstances", []):
				if entity.__identifier != "ExitDoor":
					continue
				var fields := Format.fields(entity.fieldInstances)
				var pos := Vector2(entity.px[0], entity.px[1])
				doors.append({"target": fields.target_room, "side": fields.direction,
					"pos": Vector2(bounds.position) + pos, "cell": _screen_at(pos, grid),
					"size": Vector2(entity.width, entity.height)})
		_rooms[id] = {"bounds": bounds, "grid": grid, "act": clampi(act, 1, 6) - 1, "doors": doors}
	# A live edit may shrink a room or remove it entirely.
	for id: String in _visited.keys():
		var valid := Rect2i(Vector2i.ZERO, _rooms[id].grid) if _rooms.has(id) else Rect2i()
		for cell: Vector2i in _visited[id].keys():
			if not valid.has_point(cell):
				_visited[id].erase(cell)
		if _visited[id].is_empty():
			_visited.erase(id)
	for id: String in _altars.keys():
		if not _rooms.has(id):
			_altars.erase(id)

func _silhouettes() -> Dictionary:
	var ghosts := {}
	for id: String in _visited:
		for door: Dictionary in _rooms[id].doors:
			if _visited[id].has(door.cell) and _rooms.has(door.target) and not _visited.has(door.target):
				ghosts[door.target] = true
	return ghosts

class MapCanvas extends Control:
	var zoom := 1.0
	var origin := Vector2.ZERO

	func project(rect: Rect2i) -> Rect2:
		var start := (origin + Vector2(rect.position) * zoom).round()
		var end := (origin + Vector2(rect.end) * zoom).round()
		return Rect2(start, (end - start).max(Vector2.ONE))

	func _draw() -> void:
		var map = get_parent()
		var extent := (size * Vector2(0.82, 0.57)).floor()
		if extent.x < 72 or extent.y < 56:
			return
		var frame := Rect2(Vector2(floorf((size.x - extent.x) * 0.5), floorf(size.y * 0.12)), extent)
		draw_rect(frame, Color("#06121def"))
		outline(frame, Color("#549caa"))
		outline(frame.grow(-3), Color("#305e73"))
		var chart := frame.grow(-12)
		chart.size.y -= 8
		for y in range(int(chart.position.y), int(chart.end.y), 8):
			for x in range(int(chart.position.x), int(chart.end.x), 8):
				draw_rect(Rect2(x, y, 1, 1), Color("#193543"))
		var ghosts: Dictionary = map._silhouettes()
		var cells_by_room: Dictionary = map._visited
		var bounds := Rect2i()
		for id: String in cells_by_room.keys() + ghosts.keys():
			var room_rect: Rect2i = map._rooms[id].bounds
			bounds = bounds.merge(room_rect) if bounds.has_area() else room_rect
		if bounds.has_area():
			zoom = minf(chart.size.x / bounds.size.x, chart.size.y / bounds.size.y)
			origin = chart.get_center() - (Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * zoom
			for id: String in ghosts:
				outline(project(map._rooms[id].bounds), Color("#294451"))
			for id: String in cells_by_room:
				draw_room(map._rooms[id], cells_by_room[id])
			var pulse := (1.0 + sin(Time.get_ticks_msec() * 0.005)) * 0.5
			for id: String in cells_by_room:
				var cells: Dictionary = cells_by_room[id]
				var cell: Vector2i = cells.keys()[0]
				var marker := cell_rect(map._rooms[id].bounds, cell)
				if map._altars.has(id):
					diamond((marker.position + marker.size * Vector2(0.26, 0.5)).round(), 2, Color("#f4efdb"))
				if is_instance_valid(map._main) and id == map._main.checkpoint_room:
					var pt := (marker.position + marker.size * Vector2(0.74, 0.5)).round()
					diamond(pt, 3 + roundi(pulse), Color("#76eddd", 0.25 + 0.35 * pulse), true)
					diamond(pt, 1, Color("#d4fff2"))
			if cells_by_room.has(map._here) and cells_by_room[map._here].has(map._cell):
				var pt := cell_rect(map._rooms[map._here].bounds, map._cell).get_center().floor()
				draw_rect(Rect2(pt - Vector2(2, 2), Vector2(5, 5)), Color("#8ce3ce", 0.4 + 0.5 * pulse))
				draw_rect(Rect2(pt - Vector2.ONE, Vector2(3, 3)), Color("#fff7df"))
		draw_progress(frame, map._rooms, cells_by_room)
		draw_special_shelf(frame, map._main)

	func cell_rect(bounds: Rect2i, cell: Vector2i) -> Rect2:
		return project(bounds.intersection(Rect2i(bounds.position + cell * SCREEN, SCREEN)))

	func outline(rect: Rect2, color: Color) -> void:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1)), color)
		draw_rect(Rect2(rect.end - Vector2(rect.size.x, 1), Vector2(rect.size.x, 1)), color)
		draw_rect(Rect2(rect.position, Vector2(1, rect.size.y)), color)
		draw_rect(Rect2(rect.end - Vector2(1, rect.size.y), Vector2(1, rect.size.y)), color)

	func draw_room(room: Dictionary, cells: Dictionary) -> void:
		var ink: Color = INK[room.act]
		var fill := ink.darkened(0.71)
		for cell: Vector2i in cells:
			var rect := cell_rect(room.bounds, cell)
			draw_rect(rect, fill)
			outline(rect, ink)
			# Retain only a faint grid line where both sides of a screen seam are lit.
			for offset: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				if cells.has(cell + offset):
					var along_x := offset.y != 0
					var start := rect.position
					if offset.x > 0:
						start.x = rect.end.x - 1
					if offset.y > 0:
						start.y = rect.end.y - 1
					var span := Vector2(rect.size.x - 2, 1) if along_x else Vector2(1, rect.size.y - 2)
					if span.x > 0 and span.y > 0:
						draw_rect(Rect2(start + (Vector2.RIGHT if along_x else Vector2.DOWN), span), fill.lightened(0.08))
		for door: Dictionary in room.doors:
			if not cells.has(door.cell):
				continue
			var rect := cell_rect(room.bounds, door.cell)
			var pt := (origin + Vector2(door.pos) * zoom).round()
			var vertical: bool = door.side in ["left", "right"]
			var width := maxf(3, roundf((door.size.y if vertical else door.size.x) * zoom))
			var gap: Rect2
			if vertical:
				var x := rect.position.x if door.side == "left" else rect.end.x - 1
				gap = Rect2(x, pt.y - floorf(width / 2), 1, width)
			else:
				var y := rect.position.y if door.side == "up" else rect.end.y - 1
				gap = Rect2(pt.x - floorf(width / 2), y, width, 1)
			gap = gap.intersection(rect)
			if gap.has_area():
				draw_rect(gap, fill)

	func diamond(center: Vector2, radius: int, color: Color, hollow := false) -> void:
		for y in range(-radius, radius + 1):
			var dx := radius - absi(y)
			var left := center + Vector2(-dx, y)
			draw_rect(Rect2(left, Vector2(1 if hollow else dx * 2 + 1, 1)), color)
			if hollow and dx > 0:
				draw_rect(Rect2(center + Vector2(dx, y), Vector2.ONE), color)

	func draw_progress(frame: Rect2, rooms: Dictionary, visited: Dictionary) -> void:
		var totals := [0, 0, 0, 0, 0, 0]
		var seen := [0, 0, 0, 0, 0, 0]
		for id: String in rooms:
			var room: Dictionary = rooms[id]
			totals[room.act] += room.grid.x * room.grid.y
			seen[room.act] += visited.get(id, {}).size()
		var width := minf(24, floorf((frame.size.x - 32) / 6))
		var start := floorf(frame.get_center().x - (6 * width + 15) / 2)
		for act in 6:
			var bar := Rect2(start + act * (width + 3), frame.end.y - 10, width, 2)
			draw_rect(bar, INK[act].darkened(0.7))
			if seen[act] > 0:
				bar.size.x = maxf(1, roundf(width * seen[act] / totals[act]))
				draw_rect(bar, INK[act])

	func draw_special_shelf(frame: Rect2, main_node: Node) -> void:
		var collected_specials: Dictionary = main_node.saved_special_oranges if is_instance_valid(main_node) else {}
		var count := collected_specials.size()
		var shelf_h := clampf(floorf(size.y * 0.16), 28.0, 52.0)
		var shelf_y := frame.end.y + 6.0
		if shelf_y + shelf_h > size.y - 4.0:
			return
		var shelf := Rect2(frame.position.x, shelf_y, frame.size.x, shelf_h)
		draw_rect(shelf, Color("#05101bf2"))
		outline(shelf, Color("#549caa"))
		outline(shelf.grow(-3), Color("#2a5366"))
		var heart_scale := 2.0 if shelf_h >= 38.0 else 1.0
		var heart_w := 7.0 * heart_scale
		var gap := 3.0
		var before_heart := 5.0
		var after_heart := 11.0
		var slot := clampf(floorf(minf((shelf.size.x - 36.0 - 9.0 * gap - 3.0 * (before_heart + heart_w) - 2.0 * after_heart) / 12.0, shelf.size.y - 10.0)), 16.0, 32.0)
		var total_w := 12.0 * slot + 9.0 * gap + 3.0 * (before_heart + heart_w) + 2.0 * after_heart
		var cursor_x := floorf(shelf.get_center().x - total_w * 0.5)
		var slot_y := floorf(shelf.get_center().y - slot * 0.5)
		var icon_size := 24.0 if slot >= 28.0 else (16.0 if slot >= 18.0 else maxf(12.0, slot - 2.0))
		for idx in range(1, SpecialArt.COUNT + 1):
			var box := Rect2(cursor_x, slot_y, slot, slot)
			var got := collected_specials.has(str(idx))
			draw_rect(box, Color("#102c40") if got else Color("#081724"))
			outline(box, Color("#7fdccb") if got else Color("#285166"))
			if got:
				var icon_pos := (box.get_center() - Vector2(icon_size, icon_size) * 0.5).floor()
				draw_texture_rect(SpecialArt.texture_for(idx), Rect2(icon_pos, Vector2(icon_size, icon_size)), false)
			else:
				var dot := box.get_center().floor()
				draw_rect(Rect2(dot - Vector2(2, 2), Vector2(4, 4)), Color("#1d3e52"))
			cursor_x += slot
			if idx % 4 == 0:
				var heart_center := Vector2(cursor_x + before_heart + heart_w * 0.5, shelf.get_center().y).floor()
				draw_mini_heart(heart_center, count >= idx, heart_scale)
				cursor_x += before_heart + heart_w + (after_heart if idx < SpecialArt.COUNT else 0.0)
			else:
				cursor_x += gap

	func draw_mini_heart(center: Vector2, lit: bool, px_scale := 1.0) -> void:
		var rim := Color("#6b162a") if lit else Color("#3e6e85")
		var fill := Color("#ff617b") if lit else Color("#163142")
		# 7x6 清晰描边像素心，暗态与亮态都一目了然。
		var pattern := [
			".rr.rr.",
			"rffrffr",
			"rfffffr",
			".rfffr.",
			"..rfr..",
			"...r..."
		]
		var top_left := (center - Vector2(3.5, 3.0) * px_scale).floor()
		for y in pattern.size():
			var row: String = pattern[y]
			for x in row.length():
				var ch := row[x]
				if ch == ".":
					continue
				var col := rim if ch == "r" else fill
				draw_rect(Rect2(top_left + Vector2(x, y) * px_scale, Vector2(px_scale, px_scale)), col)
		if lit:
			draw_rect(Rect2(top_left + Vector2(2, 1) * px_scale, Vector2(px_scale, px_scale)), Color("#ffe0e6"))
