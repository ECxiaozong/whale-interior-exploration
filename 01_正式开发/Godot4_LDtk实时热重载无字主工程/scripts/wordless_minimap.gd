extends CanvasLayer

const Format := preload("res://scripts/world_room_format.gd")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const SCREEN := Vector2i(512, 288)
const HERE := Color("#ffda72")
const SEEN := Color("#68edd7")
const UNKNOWN := Color("#637e9b")
const INK := [Color("#51c1ae"), Color("#acd56b"), Color("#72c6ee"),
	Color("#db6a83"), Color("#ab87df"), Color("#e4b865")]

var _main: Node
var _snapshot := {}
var _world_key := ""
var _rooms := {}
var _orange_ids := {}
var _orange_page := 0
var _thumbs := {} # room id -> instance-owned ImageTexture (never static to avoid exit RID leaks)
var _visited := {} # room id -> set of local screen coordinates
var _altars := {}
var _canvas: MapCanvas
var _hero: Node2D
var _here := ""
var _cell := Vector2i.ZERO
var _pulse_in := 0.0
var reveal_all_rooms := false
var hovered_room := ""
var user_zoom := 1.0
var user_pan := Vector2.ZERO
var _dragging := false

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
	hovered_room = ""
	_dragging = false
	if open:
		_sync()
		if is_instance_valid(_canvas):
			_canvas.compute_layout(self)
			_orange_page = 0
			focus_room(_here)
		_redraw()
	if is_instance_valid(_main) and _main.get("picker") != null:
		_main.picker.update_room_tag()

# 以单屏宽度定初始比例。发现更多房间时，当前屏不会跟着全图缩小。
func focus_room(rid: String) -> void:
	if not is_instance_valid(_canvas) or not _rooms.has(rid):
		return
	_canvas.compute_layout(self)
	var b := _canvas.last_bounds
	var chart := _canvas.last_chart
	if not b.has_area() or not chart.has_area():
		return
	var base := _canvas.base_scale()
	var scale := minf(chart.size.x / 4.8 / SCREEN.x, chart.size.y / 3.0 / SCREEN.y)
	user_zoom = clampf(scale / base, 0.15, 24.0)
	var bounds: Rect2i = _rooms[rid].bounds
	if rid == _here:
		bounds = bounds.intersection(Rect2i(bounds.position + _cell * SCREEN, SCREEN))
	user_pan = Vector2(b.get_center() - bounds.get_center()) * base * user_zoom
	hovered_room = ""
	_canvas.compute_layout(self)
	_redraw()

func set_map_zoom(next_zoom: float, pivot: Vector2 = Vector2(-1, -1)) -> void:
	var clamped := clampf(next_zoom, 0.15, 24.0)
	if is_zero_approx(clamped - user_zoom):
		return
	if is_instance_valid(_canvas):
		_canvas.compute_layout(self)
		var center := _canvas.last_chart.get_center()
		var p := center if pivot.x < 0.0 else pivot
		var rel := p - center
		user_pan = rel - (rel - user_pan) * (clamped / user_zoom)
	user_zoom = clamped
	hovered_room = ""
	_redraw()


func _exit_tree() -> void:
	_thumbs.clear()
	if is_instance_valid(_canvas):
		_canvas._pelican_badge_tex = null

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
	_orange_ids.clear()
	_thumbs.clear()
	for id: String in snapshot:
		var room: Dictionary = snapshot[id]
		var bounds := Rect2i(room.worldX, room.worldY, room.pxWid, room.pxHei)
		var grid := Vector2i((Vector2(bounds.size) / Vector2(SCREEN)).ceil())
		var act := int(Format.fields(room.get("fieldInstances")).get("act", room.get("act", 1)))
		var act_idx := clampi(act, 1, 6) - 1
		var doors := []
		var marks := []
		for group: Dictionary in room.get("layerInstances", []):
			for entity: Dictionary in group.get("entityInstances", []):
				if entity.__identifier in ["Altar", "SpecialOrange"]:
					var local := Vector2(entity.px[0], entity.px[1])
					var variant := 0
					if entity.__identifier == "SpecialOrange":
						variant = SpecialArt.variant_id(int(Format.fields(entity.fieldInstances).get("variant", 1)))
						_orange_ids[variant] = true
					marks.append({"pos": Vector2(bounds.position) + local, "cell": _screen_at(local, grid), "fruit": variant})
				if entity.__identifier != "ExitDoor":
					continue
				var fields := Format.fields(entity.fieldInstances)
				var pos := Vector2(entity.px[0], entity.px[1])
				doors.append({"target": fields.target_room, "side": fields.direction,
					"pos": Vector2(bounds.position) + pos, "cell": _screen_at(pos, grid),
					"size": Vector2(entity.width, entity.height)})
		var tw := maxi(1, int(room.pxWid) / 16)
		var th := maxi(1, int(room.pxHei) / 16)
		_rooms[id] = {"bounds": bounds, "grid": grid, "act": act_idx, "doors": doors, "marks": marks, "tiles": Vector2i(tw, th)}
		_thumbs[id] = _build_room_thumb(room, act_idx, tw, th)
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


func _build_room_thumb(room: Dictionary, act_idx: int, tw: int, th: int) -> ImageTexture:
	var terrain := []
	var fluids := []
	var entities := []
	for layer_data in room.get("layerInstances", []):
		if not layer_data is Dictionary:
			continue
		match str(layer_data.get("__identifier", "")):
			"Terrain":
				terrain = layer_data.get("intGridCsv", [])
			"Fluids":
				fluids = layer_data.get("intGridCsv", [])
			"Entities":
				entities = layer_data.get("entityInstances", [])
	var ink: Color = INK[act_idx]
	var cavity := Color("#081627")
	var deep_wall := ink.darkened(0.56)
	var edge_wall := ink.lightened(0.21)
	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	var solid := PackedByteArray()
	solid.resize(tw * th)
	for i in range(mini(terrain.size(), tw * th)):
		var tv := int(terrain[i])
		solid[i] = 1 if tv in [1, 2, 3, 4, 6, 7] else 0
	for y in th:
		for x in tw:
			var idx := y * tw + x
			var tv := int(terrain[idx]) if idx < terrain.size() else 0
			var fv := int(fluids[idx]) if idx < fluids.size() else 0
			var col := cavity
			if solid[idx] == 1:
				if tv == 2:
					col = Color("#e39d42")
				elif tv == 4:
					col = Color("#46cc7a")
				else:
					var exposed := (x > 0 and solid[idx - 1] == 0) or (x + 1 < tw and solid[idx + 1] == 0) \
						or (y > 0 and solid[idx - tw] == 0) or (y + 1 < th and solid[idx + tw] == 0)
					col = edge_wall if exposed else deep_wall
			elif tv == 5:
				col = Color("#c8e2d8")
			elif fv == 1:
				col = Color("#2368b8")
			elif fv == 2:
				col = Color("#86d132")
			elif fv in [3, 4, 5]:
				col = cavity.lerp(Color("#69dcff"), 0.35)
			elif fv == 6:
				col = Color("#9c72e8")
			img.set_pixel(x, y, col)
	for e in entities:
		if not e is Dictionary:
			continue
		var kind := str(e.get("__identifier", ""))
		var px: Array = e.get("px", [0, 0])
		var tx := clampi(int(float(px[0]) / 16.0), 0, tw - 1)
		var ty := clampi(int(float(px[1]) / 16.0), 0, th - 1)
		if kind in ["Spike", "SpikePit", "ElectricJelly", "RollingUrchin"]:
			img.set_pixel(tx, ty, Color("#e64d5c"))
		elif kind in ["Gate", "KeyDoor", "HoldoutGate", "ShyGate"]:
			img.set_pixel(tx, ty, Color("#ff9955"))
		elif kind == "PelicanBoss":
			for dy in range(2):
				for dx in range(-1, 2):
					var bx := clampi(tx + dx, 0, tw - 1)
					var by := clampi(ty + dy, 0, th - 1)
					img.set_pixel(bx, by, Color("#ff6b35"))
	return ImageTexture.create_from_image(img)


func room_at_point(pt: Vector2) -> String:
	if not is_instance_valid(_canvas):
		return ""
	_canvas.compute_layout(self)
	if _canvas.last_chart.has_area() and not _canvas.last_chart.has_point(pt):
		return ""
	var candidates := _rooms.keys() if reveal_all_rooms else _visited.keys()
	for id: String in candidates:
		if not _rooms.has(id):
			continue
		if _canvas.project(_rooms[id].bounds).has_point(pt):
			return id
	return ""


func warp_to_room(rid: String) -> bool:
	if not reveal_all_rooms or not preload("res://scripts/ldtk_world_loader.gd").tools_enabled():
		return false
	if rid.is_empty() or not _rooms.has(rid) or not is_instance_valid(_main):
		return false
	set_open(false)
	_main.enter(rid)
	return true


func orange_catalog(collected: Dictionary) -> Array:
	var ids := _orange_ids.duplicate()
	for raw in collected:
		var key := str(raw)
		if key.is_valid_int() and int(key) > 0:
			ids[int(key)] = true
	var result := ids.keys()
	result.sort()
	return result


func change_orange_page(step: int) -> void:
	if is_instance_valid(_canvas):
		_orange_page = clampi(_orange_page + step, 0, _canvas.orange_pages - 1)
		_redraw()


func handle_mouse_input(event: InputEvent) -> bool:
	if not visible or not is_instance_valid(_canvas):
		return false
	if event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		set_map_zoom(user_zoom * mg.factor, mg.position)
		return true
	if event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		user_pan -= pg.delta * 14.0
		hovered_room = ""
		_redraw()
		return true
	if event is InputEventKey and event.pressed:
		var kc := (event as InputEventKey).keycode
		if kc in [KEY_PAGEUP, KEY_PAGEDOWN] and _canvas.orange_pages > 1:
			change_orange_page(1 if kc == KEY_PAGEDOWN else -1)
			return true
		if kc in [KEY_EQUAL, KEY_KP_ADD, KEY_BRACKETRIGHT]:
			set_map_zoom(user_zoom * 1.25)
			return true
		if kc in [KEY_MINUS, KEY_KP_SUBTRACT, KEY_BRACKETLEFT]:
			set_map_zoom(user_zoom / 1.25)
			return true
		if kc == KEY_0 or kc == KEY_HOME:
			focus_room(_here)
			_redraw()
			return true
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _dragging:
			user_pan += m.relative
			hovered_room = ""
			_redraw()
			return true
		var next_hover := room_at_point(m.position)
		if next_hover != hovered_room:
			hovered_room = next_hover
			_redraw()
			if is_instance_valid(_main) and _main.get("picker") != null:
				_main.picker.update_room_tag()
		return true
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and b.pressed:
			var factor := 1.22 if b.button_index == MOUSE_BUTTON_WHEEL_UP else (1.0 / 1.22)
			set_map_zoom(user_zoom * factor, b.position)
			return true
		if b.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = b.pressed
			return true
		if b.button_index == MOUSE_BUTTON_LEFT and b.pressed:
			for step in _canvas.orange_btns:
				if _canvas.orange_btns[step].has_point(b.position):
					change_orange_page(step)
					return true
			for tag in ["plus", "minus", "home"]:
				var br: Rect2 = _canvas.zoom_btns.get(tag, Rect2())
				if br.has_area() and br.grow(2.0).has_point(b.position):
					if tag == "plus":
						set_map_zoom(user_zoom * 1.35)
					elif tag == "minus":
						set_map_zoom(user_zoom / 1.35)
					else:
						focus_room(_here)
						_redraw()
					return true
			var target := room_at_point(b.position)
			if not target.is_empty():
				return warp_to_room(target)
	return true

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
	var last_frame := Rect2()
	var last_chart := Rect2()
	var last_bounds := Rect2i()
	var zoom_btns := {}
	var orange_btns := {}
	var orange_pages := 1
	var _pelican_badge_tex: ImageTexture

	func project(rect: Rect2i) -> Rect2:
		var start := (origin + Vector2(rect.position) * zoom).round()
		var end := (origin + Vector2(rect.end) * zoom).round()
		return Rect2(start, (end - start).max(Vector2.ONE))

	func compute_layout(map) -> Rect2:
		var extent := (size * Vector2(0.94, 0.70)).floor()
		if extent.x < 72 or extent.y < 56:
			last_frame = Rect2()
			last_chart = Rect2()
			return Rect2()
		last_frame = Rect2(Vector2(floorf((size.x - extent.x) * 0.5), floorf(size.y * 0.085)), extent)
		last_chart = last_frame.grow(-7)
		last_chart.size.y -= 29
		last_bounds = Rect2i()
		var bounds := Rect2i()
		var ids: Array = map._rooms.keys() if map.reveal_all_rooms else (map._visited.keys() + map._silhouettes().keys())
		for id in ids:
			if not map._rooms.has(id):
				continue
			var room_rect: Rect2i = map._rooms[id].bounds
			bounds = bounds.merge(room_rect) if bounds.has_area() else room_rect
		if bounds.has_area():
			last_bounds = bounds
			zoom = base_scale() * map.user_zoom
			origin = last_chart.get_center() - (Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * zoom + map.user_pan
		return last_frame

	func base_scale() -> float:
		return minf(last_chart.size.x / last_bounds.size.x, last_chart.size.y / last_bounds.size.y)

	func _draw() -> void:
		var map = get_parent()
		var frame := compute_layout(map)
		if not frame.has_area():
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("#040712aa"))
		draw_rect(frame, Color("#071723fb"))
		var chart := last_chart
		draw_rect(chart, Color("#06111f"))
		for y in range(int(chart.position.y), int(chart.end.y), 12):
			for x in range(int(chart.position.x), int(chart.end.x), 12):
				draw_rect(Rect2(x, y, 1, 1), Color("#1b3446"))
		var visited: Dictionary = map._visited
		var known: Array = map._rooms.keys() if map.reveal_all_rooms else visited.keys() + map._silhouettes().keys()
		var visible_rooms := []
		for id: String in known:
			var room: Dictionary = map._rooms[id]
			var rect := project(room.bounds)
			if not rect.intersects(chart):
				continue
			visible_rooms.append(id)
			var cells: Dictionary = visited.get(id, {})
			if cells.size() < room.grid.x * room.grid.y:
				draw_unseen(room, cells, map._thumbs[id] if map.reveal_all_rooms else null)
			if not cells.is_empty():
				draw_room(room, cells, map._thumbs[id])
		for id: String in visible_rooms:
			var room: Dictionary = map._rooms[id]
			var rect := project(room.bounds)
			var cells: Dictionary = visited.get(id, {})
			var here: bool = id == map._here
			var color := HERE if here else (UNKNOWN if cells.is_empty() else SEEN)
			var border := rect.grow(-2) if rect.size.x >= 48 else rect.grow(-1)
			if not border.has_area():
				continue
			if cells.is_empty():
				dashed_border(border)
			else:
				clipped_outline(border, color)
			if here:
				clipped_outline(border.grow(1), HERE)
			elif id == map.hovered_room:
				clipped_outline(border.grow(1), Color.WHITE)
			draw_doors(room, cells, map, color)
			draw_marks(room, cells, map, id)
			if map._main.picker != null and (map.reveal_all_rooms or not cells.is_empty()) and rect.size.x >= 66:
				room_code(id, border.position + Vector2(2, 2), color, 1, true)
		if visited.has(map._here) and is_instance_valid(map._hero):
			var hpos: Vector2 = Vector2(map._rooms[map._here].bounds.position) + map._hero.body_rect().get_center()
			var pt := (origin + hpos * zoom).round()
			if chart.grow(-7).has_point(pt):
				var pulse := roundi(1.0 + sin(Time.get_ticks_msec() * 0.006))
				diamond(pt, 6 + pulse, Color("#ffe18db0"), true)
				diamond(pt, 5, Color("#29182b"))
				diamond(pt, 4, HERE)
				diamond(pt, 2, Color("#fffce9"))
				if pt.y > chart.position.y + 16:
					for i in 6:
						draw_rect(Rect2(pt.x - 5 + i, pt.y - 14 - pulse + i, 11 - 2 * i, 1), HERE)
		outline(frame, Color("#549caa"))
		outline(frame.grow(-3), Color("#305e73"))
		var pin := Vector2(chart.position.x + 11, chart.end.y + 15)
		diamond(pin, 6, HERE)
		diamond(pin, 2, Color("#06111f"))
		room_code(map._here, pin + Vector2(10, -7), HERE, 2, false)
		draw_progress(frame, map._rooms, visited)
		draw_zoom_controls(chart)
		draw_special_shelf(frame, map)

	# 房号使用固定像素字形，避免 A / D 等字符被玩家改键替换。
	func room_code(id: String, pos: Vector2, tint: Color, px: int, clip: bool) -> void:
		var glyphs := Keycaps._merge_chars(id.to_upper().split(""), 1)
		var box := Rect2(pos, Vector2(glyphs[0].length() * px + 5, 5 * px + 4))
		if clip and not last_chart.encloses(box):
			return
		var active := clip and tint == HERE
		draw_rect(box, HERE if active else Color("#071723ee"))
		if active:
			tint = Color("#132136")
		for y in 5:
			for x in glyphs[y].length():
				if glyphs[y][x] == "1":
					draw_rect(Rect2(pos + Vector2(2 + px * x, 2 + px * y), Vector2.ONE * px), tint)

	func draw_zoom_controls(chart: Rect2) -> void:
		zoom_btns.clear()
		if not chart.has_area():
			return
		var px := 2.0 if chart.size.x >= 480.0 else 1.0
		var gap := 4.0 * px * 0.5
		var keys := [["minus", "-"], ["home", "HOME"], ["plus", "+"]]
		var cursor_x := chart.end.x - 6.0
		for i in range(keys.size() - 1, -1, -1):
			var k: Array = keys[i]
			var sz := Keycaps.keycap_size(k[1], px)
			cursor_x -= sz.x
			var p := Vector2(cursor_x, chart.end.y + 4.0)
			Keycaps.draw_keycap(self, p, k[1], px, Color("#7bf4ff"), false, 0.92)
			zoom_btns[k[0]] = Rect2(p, sz)
			cursor_x -= gap

	func cell_rect(bounds: Rect2i, cell: Vector2i) -> Rect2:
		return project(bounds.intersection(Rect2i(bounds.position + cell * SCREEN, SCREEN)))

	func outline(rect: Rect2, color: Color) -> void:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1)), color)
		draw_rect(Rect2(rect.end - Vector2(rect.size.x, 1), Vector2(rect.size.x, 1)), color)
		draw_rect(Rect2(rect.position, Vector2(1, rect.size.y)), color)
		draw_rect(Rect2(rect.end - Vector2(1, rect.size.y), Vector2(1, rect.size.y)), color)

	func clipped_outline(rect: Rect2, color: Color) -> void:
		var clipped := rect.intersection(last_chart)
		if not clipped.has_area():
			return
		if absf(clipped.position.y - rect.position.y) < 0.5:
			draw_rect(Rect2(clipped.position, Vector2(clipped.size.x, 1)), color)
		if absf(clipped.end.y - rect.end.y) < 0.5:
			draw_rect(Rect2(Vector2(clipped.position.x, clipped.end.y - 1), Vector2(clipped.size.x, 1)), color)
		if absf(clipped.position.x - rect.position.x) < 0.5:
			draw_rect(Rect2(clipped.position, Vector2(1, clipped.size.y)), color)
		if absf(clipped.end.x - rect.end.x) < 0.5:
			draw_rect(Rect2(Vector2(clipped.end.x - 1, clipped.position.y), Vector2(1, clipped.size.y)), color)

	func draw_thumb_clipped(thumb: Texture2D, dst: Rect2, src: Rect2, tint: Color) -> void:
		if thumb == null or not dst.has_area():
			return
		var clipped := dst.intersection(last_chart)
		if not clipped.has_area():
			return
		var rx := (clipped.position.x - dst.position.x) / dst.size.x
		var ry := (clipped.position.y - dst.position.y) / dst.size.y
		var rw := clipped.size.x / dst.size.x
		var rh := clipped.size.y / dst.size.y
		var sub_src := Rect2(src.position.x + rx * src.size.x, src.position.y + ry * src.size.y, rw * src.size.x, rh * src.size.y)
		draw_texture_rect_region(thumb, clipped, sub_src, tint)

	func dashed_border(rect: Rect2) -> void:
		var r := rect.intersection(last_chart)
		for x in range(int(r.position.x), int(r.end.x), 6):
			for y in [rect.position.y, rect.end.y - 1]:
				if last_chart.has_point(Vector2(x, y)):
					draw_rect(Rect2(x, y, minf(3, r.end.x - x), 1), UNKNOWN)
		for y in range(int(r.position.y), int(r.end.y), 6):
			for x in [rect.position.x, rect.end.x - 1]:
				if last_chart.has_point(Vector2(x, y)):
					draw_rect(Rect2(x, y, 1, minf(3, r.end.y - y)), UNKNOWN)

	func screen_tiles(room: Dictionary, cell: Vector2i) -> Rect2:
		var start := Vector2(cell * Vector2i(32, 18))
		return Rect2(start, Vector2(32, 18).min(Vector2(room.tiles) - start))

	func draw_unseen(room: Dictionary, cells: Dictionary, thumb: Texture2D) -> void:
		for y in room.grid.y:
			for x in room.grid.x:
				var cell := Vector2i(x, y)
				var rect := cell_rect(room.bounds, cell)
				if cells.has(cell) or not rect.intersects(last_chart):
					continue
				draw_rect(rect.intersection(last_chart), Color("#122337"))
				if thumb:
					draw_thumb_clipped(thumb, rect, screen_tiles(room, cell), Color(0.52, 0.63, 0.82, 0.45))
				if not cells.is_empty():
					dashed_border(rect.grow(-2))

	func draw_room(room: Dictionary, cells: Dictionary, thumb: Texture2D) -> void:
		for cell: Vector2i in cells:
			var rect := cell_rect(room.bounds, cell)
			if rect.intersects(last_chart):
				draw_thumb_clipped(thumb, rect, screen_tiles(room, cell), Color.WHITE)

	func draw_doors(room: Dictionary, cells: Dictionary, map, color: Color) -> void:
		for door: Dictionary in room.doors:
			if not cells.has(door.cell) and not map.reveal_all_rooms:
				continue
			var rect := cell_rect(room.bounds, door.cell)
			if rect.size.x < 26:
				continue
			var pt := (origin + Vector2(door.pos) * zoom).round()
			var vertical: bool = door.side in ["left", "right"]
			var width := clampf(roundf((door.size.y if vertical else door.size.x) * zoom), 3, 10)
			if vertical:
				pt.x = rect.position.x if door.side == "left" else rect.end.x
			else:
				pt.y = rect.position.y if door.side == "up" else rect.end.y
			var dims := Vector2(6, width) if vertical else Vector2(width, 6)
			var gap := Rect2((pt - dims * 0.5).floor(), dims).intersection(last_chart)
			if gap.has_area():
				draw_rect(gap, Color("#06111f"))
				if cells.has(door.cell):
					var strip := gap.grow(-1)
					if strip.has_area():
						draw_rect(strip, color)

	func draw_marks(room: Dictionary, cells: Dictionary, map, id: String) -> void:
		if zoom * SCREEN.x < 48:
			return
		for mark: Dictionary in room.marks:
			if not cells.has(mark.cell):
				continue
			var pt: Vector2 = (origin + mark.pos * zoom).round()
			if not last_chart.grow(-6).has_point(pt):
				continue
			if mark.fruit:
				if map._main.saved_special_oranges.has(str(mark.fruit)):
					continue
				diamond(pt, 4, Color("#331934"))
				diamond(pt, 3, Color("#ff9735"))
				draw_rect(Rect2(pt.x, pt.y - 4, 3, 2), Color("#adf975"))
			else:
				var lit: bool = map._altars.has(id)
				var hue := Color("#fcfcff") if lit else Color("#ab9fea")
				if id == map._main.checkpoint_room:
					diamond(pt, 6, Color("#78fffa"))
				diamond(pt, 5, Color("#100f2e"))
				Keycaps.draw_glyph(self, pt - Vector2(2, 2), "ALTAR", 1, hue)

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
		var count := 6 - totals.count(0)
		var width := minf(32, floorf((frame.size.x - 32) / 6))
		var start := floorf(frame.get_center().x - (count * (width + 3) - 3) / 2)
		for act in 6:
			if not totals[act]:
				continue
			var bar := Rect2(start, frame.end.y - 13, width, 2)
			start += width + 3
			draw_rect(bar, INK[act].darkened(0.7))
			if seen[act] > 0:
				bar.size.x = maxf(1, roundf(width * seen[act] / totals[act]))
				draw_rect(bar, INK[act])

	func draw_special_shelf(frame: Rect2, map: Node) -> void:
		orange_btns.clear()
		orange_pages = 1
		var main_node: Node = map._main
		var collected: Dictionary = main_node.saved_special_oranges if is_instance_valid(main_node) else {}
		var has_pelican := is_instance_valid(main_node) and bool(main_node.saved_unlocked_channels.has("badge:pelican"))
		var ids: Array = map.orange_catalog(collected)
		var shelf_h := clampf(floorf(size.y * 0.16), 28.0, 52.0)
		var shelf := Rect2(frame.position.x, frame.end.y + 6.0, frame.size.x, shelf_h)
		if shelf.end.y > size.y - 4.0:
			return
		draw_rect(shelf, Color("#05101bf2"))
		outline(shelf, Color("#549caa"))
		outline(shelf.grow(-3), Color("#2a5366"))
		var gap := 3.0
		var slot := clampf(floorf(shelf_h - 14.0), 12.0, 26.0)
		# Fixed-size cells plus pages: sparse IDs and arbitrarily many rooms do not overflow the viewport.
		var page_size := maxi(1, floori((shelf.size.x - 52.0) / (slot + gap)) - 1)
		orange_pages = maxi(1, ceili(float(ids.size()) / page_size))
		map._orange_page = clampi(map._orange_page, 0, orange_pages - 1)
		var begin: int = map._orange_page * page_size
		var end := mini(begin + page_size, ids.size())
		var total_cells := end - begin + 1 # reserve the separate pelican badge
		var cursor_x := floorf(shelf.get_center().x - (total_cells * (slot + gap) - gap) * 0.5)
		var slot_y := floorf(shelf.get_center().y - slot * 0.5)
		var icon_size := maxf(8.0, slot - 4.0)
		for item in range(begin, end):
			var idx: int = ids[item]
			var box := Rect2(cursor_x, slot_y, slot, slot)
			var got := collected.has(str(idx))
			draw_rect(box, Color("#102c40") if got else Color("#081724"))
			outline(box, Color("#7fdccb") if got else Color("#285166"))
			if got:
				var icon_pos := (box.get_center() - Vector2.ONE * icon_size * 0.5).floor()
				draw_texture_rect(SpecialArt.texture_for(idx), Rect2(icon_pos, Vector2.ONE * icon_size), false)
			else:
				draw_rect(Rect2(box.get_center().floor() - Vector2(2, 2), Vector2(4, 4)), Color("#1d3e52"))
			cursor_x += slot + gap
		var badge_box := Rect2(cursor_x, slot_y, slot, slot)
		draw_rect(badge_box, Color("#241b0a") if has_pelican else Color("#081724"))
		outline(badge_box, Color("#e8b84b") if has_pelican else Color("#285166"))
		if has_pelican:
			if _pelican_badge_tex == null:
				_pelican_badge_tex = preload("res://scripts/pelican_boss_art.gd").badge_tex()
			var bpos := (badge_box.get_center() - Vector2.ONE * icon_size * 0.5).floor()
			draw_texture_rect(_pelican_badge_tex, Rect2(bpos, Vector2.ONE * icon_size), false)
		else:
			draw_rect(Rect2(badge_box.get_center().floor() - Vector2(2, 2), Vector2(4, 4)), Color("#2b3847"))
		if orange_pages > 1:
			for step in [-1, 1]:
				var x := shelf.position.x + 5.0 if step < 0 else shelf.end.x - 22.0
				var box := Rect2(x, shelf.get_center().y - 8.0, 17.0, 16.0)
				var active: bool = map._orange_page + step >= 0 and map._orange_page + step < orange_pages
				if active:
					orange_btns[step] = box
				outline(box, Color("#549caa") if active else Color("#285166"))
				var c := box.get_center().floor()
				draw_colored_polygon(PackedVector2Array([c + Vector2(4 * step, 0),
					c + Vector2(-3 * step, -4), c + Vector2(-3 * step, 4)]),
					Color("#a4dedb") if active else Color("#285166"))
