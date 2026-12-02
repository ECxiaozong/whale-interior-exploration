extends Node2D

const PLAYER := preload("res://scenes/player.tscn")
const PILOT := preload("res://scripts/player.gd")
const WHALE := preload("res://scripts/whale_ghost.gd")
const TRACE := preload("res://scripts/trace.gd")
const TILES := preload("res://assets/environment/tilesets/wall_2x2_tileset.tres")
const MAT := [Vector2i(0, 0), Vector2i(10, 0), Vector2i(0, 5), Vector2i(10, 5)]
const MATERIAL := ["Hard bone", "Soft flesh", "Slick hard", "Mucus soft"]
const DECK := 9
const MINT := Color("#87d9c6")
const GOLD := Color("#ffc880")
var index: int
var width_tiles: int
var ledges: Array[Vector2i] = []
var gaps: Array[Vector2i] = []
var wall := TileMapLayer.new()
var fluid := TileMapLayer.new()
var cam := Camera2D.new()
var trace := TRACE.new()
var player: PILOT
var boss: WHALE
var flags: Array[Dictionary] = []
var labels: Array[Dictionary] = []
var winds: Array[Area2D] = []
var volumes: Array[Dictionary] = []
var depth := 0.0
var contact := "Free"
var wire := true
var overlays := Node2D.new()
var phase := 0.0
var cfg: Dictionary
var last_hit := -1
var hit_ticks := 0
var station := 0
var aim := Vector2.ZERO
var aimed_hit: Dictionary = {}

func build(id: int, settings: Dictionary) -> void:
	index = id
	cfg = settings
	wall.tile_set = TILES
	wall.add_to_group("safe_floor")
	add_child(wall)
	fluid.tile_set = TILES
	fluid.collision_enabled = false
	fluid.modulate.a = 0.65
	add_child(fluid)
	match index:
		1: _range()
		2: _materials()
		3: _tank()
		4: _chase()
	_solid(-1, -7, 1, 27)
	_solid(width_tiles, -7, 1, 27)
	player = PLAYER.instantiate()
	player.puffer_unlocked = true
	player.octopus_unlocked = true
	player.position = flags[0].feet
	add_child(player)
	player.cfg = cfg
	trace.z_index = 12
	add_child(trace)
	player.motion_started.connect(trace.begin)
	player.shot_fired.connect(_shot)
	player.repositioned.connect(trace.interrupt)
	if index == 4:
		boss = WHALE.new()
		boss.process_physics_priority = 1
		add_child(boss)
		player.room_reset_requested.connect(func(): boss.reset_chase(player.room_spawn))
		player.respawned_at_altar.connect(func(): boss.reset_chase(player.position))
	add_child(cam)
	overlays.z_index = 22
	overlays.draw.connect(_draw_overlay)
	add_child(overlays)
	process_physics_priority = 10
	update_settings(cfg)
	_camera()

func _solid(x: int, y: int, w: int, h: int, mat: int = 0) -> void:
	for i: int in range(w):
		for j: int in range(h):
			var atlas: Vector2i = MAT[mat] + Vector2i(1 if w == 1 else (0 if i == 0 else (2 if i == w-1 else 1)), mini(j, 1))
			wall.set_cell(Vector2i(x+i, y+j), 0, atlas)

func _flag(title: String, x: float, y: float = DECK) -> void:
	flags.append({"title": title, "feet": Vector2(x, y) * 16})

func _label(x: float, y: float, title: String, ink: Color = MINT) -> void:
	labels.append({"point": Vector2(x, y)*16, "text": title, "ink": ink})

func _range() -> void:
	_solid(0, DECK-4, 2, 4)
	_label(0.4, DECK-4.3, "HARD")
	var start := 0
	var edge := 16
	for gap: int in [3, 6, 8, 12]:
		ledges.append(Vector2i(start, edge-start))
		gaps.append(Vector2i(edge, gap))
		_solid(start, DECK, edge-start, 4)
		_flag("%d t" % gap, 4.0 if start == 0 else edge - 2.0)
		_label(edge + gap * 0.5 - 0.5, DECK + 0.9, "%d t" % gap, GOLD)
		start = edge + gap
		edge = start + 7
	width_tiles = edge + 3
	ledges.append(Vector2i(start, width_tiles-start))
	_solid(start, DECK, width_tiles-start, 4)
	_solid(width_tiles-1, DECK-5, 1, 5)

func _materials() -> void:
	width_tiles = 40
	_solid(0, DECK, width_tiles, 3)
	for i: int in 4:
		var x := i*10+2
		_solid(x, DECK-3, 1, 3, i)
		_solid(x, DECK-4, 6, 1, i)
		_flag(MATERIAL[i], x+3)
		_label(x, DECK-4.4, MATERIAL[i].to_upper())
		var data := TILES.get_source(0) as TileSetAtlasSource
		var tile := data.get_tile_data(MAT[i], 0)
		_label(x, DECK-5.2, "SHRIMP %s   OCTO %s" % ["+" if tile.get_custom_data("can_shrimp_recoil") else "x", "+" if tile.get_custom_data("can_octo_cling") else "x"], GOLD)

func _volume(x: int, y: int, w: int, h: int, group: String) -> Area2D:
	var area := Area2D.new()
	var rect := Rect2(Vector2(x, y)*16, Vector2(w, h)*16)
	area.position = rect.position
	area.collision_layer = 32
	area.collision_mask = 0
	area.add_to_group(group)
	var hull := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	hull.shape = shape
	hull.position = rect.size*0.5
	area.add_child(hull)
	add_child(area)
	volumes.append({"rect": rect, "kind": group})
	return area

func _tank() -> void:
	width_tiles = 52
	_flag("2 t", 2)
	_flag("4 t", 12, DECK+4)
	_flag("6 t", 18, DECK+6)
	_flag("Acid", 23)
	_flag("Updraft", 34)
	_flag("Crosswind", 44)
	_solid(0, DECK, 4, 9)
	# The foot origin can sit a fraction of a pixel inside the floor's solver margin.
	_volume(4, DECK, 18, 7, "water")
	for i: int in 3:
		var deep := 2+i*2
		var x := 4+6*i
		_solid(x, DECK+deep, 6, 9-deep)
		_fluid(x, 6, deep, false)
		_label(x+1, DECK-0.4, "%d t" % deep)
	_solid(22, DECK, 4, 9)
	var acid := _volume(26, DECK, 6, 4, "acid")
	acid.add_to_group("water")
	_fluid(26, 6, 3, true)
	_label(27, DECK-0.4, "ACID", GOLD)
	_solid(26, DECK+3, 6, 6)
	_solid(32, DECK, width_tiles-32, 9)
	winds.append(_volume(33, DECK-8, 4, 8, "wind"))
	winds.append(_volume(40, DECK-4, 10, 4, "wind"))
	_label(33, DECK-8.2, "UPDRAFT")
	_label(40, DECK-4.2, "CROSSWIND")

func _fluid(x: int, w: int, h: int, acid: bool) -> void:
	for i: int in w:
		for j: int in h:
			fluid.set_cell(Vector2i(x+i, DECK+j), 1, Vector2i(0 if j == 0 else 4, 1 if acid else 0))

func _chase() -> void:
	width_tiles = 132
	_solid(0, DECK, width_tiles, 4)
	_flag("Start", 32)
	_flag("Body pass", 45)
	_flag("Midway", 65)
	_flag("Final run", 106)
	for x: int in range(8, width_tiles, 8):
		_label(x, DECK+0.8, "%03d" % x)

func go_to(which: int) -> void:
	station = which
	player.room_spawn = flags[which].feet
	player.altar_spawn = player.room_spawn
	player.reset_room()
	player._set_health(player.FULL_HEALTH)
	player._invulnerable = 0.0
	if index == 4 and flags[which].title == "Body pass":
		boss.position.x = player.position.x+158
	trace.kind = ""
	trace.points.clear()
	trace.peak = 0
	trace.span = 0
	trace.breach_height = 0
	last_hit = -1
	hit_ticks = 0
	_camera()

func update_settings(settings: Dictionary) -> void:
	cfg = settings
	player.cfg = settings
	for i: int in winds.size():
		winds[i].set_meta("wind_velocity", (Vector2.UP if i == 0 else Vector2.RIGHT)*float(cfg.wind.speed))

func _shot(_aim: Vector2, target: Object, granted: bool) -> void:
	trace.begin("shot" if granted else "blocked", player.position)
	if target != null:
		last_hit = player._hitstop
		hit_ticks = 45

func _camera() -> void:
	var lead := -62 if index == 4 else 40
	if index == 4 and flags[station].title == "Body pass":
		lead = 35
	var center := player.position + Vector2(lead, -37)
	cam.position = Vector2(clampf(center.x, 160, width_tiles*16-160), minf(center.y, (DECK+5)*16)).round()
	cam.force_update_scroll()

func _physics_process(dt: float) -> void:
	phase += dt
	if player.position.y > (DECK+10)*16:
		player._respawn_at(player.last_safe)
	var water := player._water_at_feet()
	depth = maxf(0, (player.position.y-player._waterline(water))/16) if water != null else 0.0
	contact = "Free"
	if index == 2:
		aimed_hit = player._ray(aim, float(cfg.shrimp.reach_tiles)) if aim != Vector2.ZERO else {}
		for dir: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
			var hit := player._ray(dir, float(cfg.octopus.contact_reach_tiles))
			if hit.get("collider") == wall:
				var data := wall.get_cell_tile_data(wall.get_coords_for_body_rid(hit.rid))
				if data:
					contact = "%s   SHRIMP %s   OCTO %s" % [data.get_custom_data("material_name"), "✓" if data.get_custom_data("can_shrimp_recoil") else "✕", "✓" if data.get_custom_data("can_octo_cling") else "✕"]
					break
	trace.sample(player)
	hit_ticks = maxi(0, hit_ticks-1)
	_camera()
	overlays.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var tl := cam.position - Vector2(160, 90)
	draw_rect(Rect2(tl, Vector2(320, 180)), Color("#101e29"))
	var font := ThemeDB.fallback_font
	for col: int in range(floori(tl.x/16), ceili((tl.x+320)/16)+1):
		var major := posmod(col, 5) == 0
		draw_line(Vector2(col*16, tl.y), Vector2(col*16, tl.y+180), Color("#35525c") if major else Color("#213541"))
		if major:
			draw_string(font, Vector2(col*16+2, tl.y+8), str(col), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, MINT)
	for row: int in range(floori(tl.y/16), ceili((tl.y+180)/16)+1):
		var height := DECK-row
		var major := posmod(height, 5) == 0
		draw_line(Vector2(tl.x, row*16), Vector2(tl.x+320, row*16), Color("#35525c") if major else Color("#213541"))
		if major:
			draw_string(font, Vector2(tl.x+2, row*16-1), str(height), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, MINT)
	for v in volumes:
		if v.kind == "wind":
			var r: Rect2 = v.rect
			draw_rect(r, Color("#23414a"))
			for i: int in 14:
				var t := fposmod(i*0.173 + phase*float(cfg.wind.speed)*0.08, 1.0)
				var up: bool = r.size.y > r.size.x
				var along := fposmod(i*0.357, 1.0)
				var p := r.position + (Vector2(along, 1.0-t) if up else Vector2(t, along))*r.size
				draw_line(p, p+(Vector2.UP if up else Vector2.RIGHT)*3, MINT)
	for tag in labels:
		draw_string(font, tag.point, tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, tag.ink)

func _draw_overlay() -> void:
	if index == 2 and not aimed_hit.is_empty():
		var at: Vector2 = aimed_hit.position
		var flags_hit := player._material(aimed_hit)
		var caption := "SHRIMP %s  OCTO %s" % ["✓" if flags_hit[0] else "✕", "✓" if flags_hit[1] else "✕"]
		var left := cam.position.x - 158
		var label_at := Vector2(clampf(at.x-20, left, left+245), at.y-10)
		overlays.draw_dashed_line(player._center(), at, MINT, 1, 3)
		overlays.draw_rect(Rect2(label_at+Vector2(-1,-8), Vector2(73,10)), Color("#101e29"))
		overlays.draw_string(ThemeDB.fallback_font, label_at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GOLD)
	if index == 2 and player._hat:
		var grip := "SLIP" if player.slip_contact else ("CLING" if player.last_cling != Vector2.ZERO else "HAT")
		overlays.draw_string(ThemeDB.fallback_font, player.position+Vector2(-10,-22), grip, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GOLD)
	if index != 4 or not wire:
		return
	for seg in boss.segments:
		var rect := seg.get_rect()
		var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		for i: int in 4:
			overlays.draw_dashed_line(seg.to_global(corners[i]), seg.to_global(corners[(i+1)%4]), Color("#78ed9b"), 1, 3)
	var red := Color("#ff737b")
	var head_box := boss.head_rect()
	overlays.draw_rect(head_box, red, false, 1)
	overlays.draw_string(ThemeDB.fallback_font, head_box.position+Vector2(0,-3), "HEAD  -1", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, red)
	overlays.draw_string(ThemeDB.fallback_font, boss.segments[0].global_position-Vector2(21,16), "BODY  0", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#78ed9b"))
	overlays.draw_rect(player.body_rect(), Color.WHITE, false, 1)
