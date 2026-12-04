extends Node2D
const TILESET := preload("res://assets/environment/tilesets/wall_2x2_tileset.tres")
const PATTERN := preload("res://assets/shaders/colorblind_pattern_overlay.gdshader")
const FX := preload("res://scripts/pixel_fx.gd")
const GROUPS := ["","hard_bone","brittle_rock","soft_flesh","mucus","one_way","exit_teeth","hard_smooth_wall"]
const MATERIALS := ["","hard_rough","hard_smooth","soft_rough","soft_smooth","hard_rough","hard_rough","hard_smooth"]
const OFFSETS := [Vector2i.UP,Vector2i(1,-1),Vector2i.RIGHT,Vector2i(1,1),
	Vector2i.DOWN,Vector2i(-1,1),Vector2i.LEFT,Vector2i(-1,-1)]
const BITS := [TileSet.CELL_NEIGHBOR_TOP_SIDE,TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_RIGHT_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
	TileSet.CELL_NEIGHBOR_LEFT_SIDE,TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER]
const PANEL := [0,0,2,1,3,0,0,2]
static var atlas_masks := {}
static var _brittle_tex: Array[ImageTexture] = []
static var _smooth_tex: ImageTexture = null
static var _oneway_tex: ImageTexture = null

static func one_way_plank_texture() -> ImageTexture:
	if _oneway_tex == null:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var rim := Color(0.08, 0.13, 0.20, 0.96)
		var hi := Color(0.84, 0.95, 0.96, 0.98)
		var mid := Color(0.56, 0.72, 0.78, 0.96)
		var dark := Color(0.28, 0.40, 0.48, 0.92)
		var strut := Color(0.18, 0.27, 0.35, 0.72)
		for x in 16:
			# 顶部 4px 轻薄横骨片，下方 12px 完全镂空透出背景，一眼看出可从下往上跳穿
			img.set_pixel(x, 0, hi if (x % 4 != 3) else mid)
			img.set_pixel(x, 1, mid if (x % 5 != 2) else hi)
			img.set_pixel(x, 2, dark if (x % 3 != 0) else mid)
			img.set_pixel(x, 3, rim)
		# 左右微型肋骨卡榫（仅2px小齿，强化“薄骨桥”质感）
		for sx in [2, 3, 12, 13]:
			img.set_pixel(sx, 4, dark)
			img.set_pixel(sx, 5, strut)
		_oneway_tex = ImageTexture.create_from_image(img)
	return _oneway_tex

static func brittle_overlay_texture(variant := 0) -> ImageTexture:
	if _brittle_tex.is_empty():
		var crack := Color(0.12, 0.06, 0.04, 0.94)
		var chip := Color(1.0, 0.90, 0.72, 0.78)
		var pebble := Color(0.76, 0.50, 0.28, 0.46)
		var variants := [
			[
				"......c.........",
				".....ch.........",
				"....ch....pp....",
				"....c....pp.....",
				"...chc..........",
				"..ch..c.........",
				"..c....ch.......",
				"........ch..c...",
				".........cch....",
				"........ch......",
				"..pp...ch.......",
				"..pp...c........",
				"......chc.......",
				".....ch..c......",
				".....c....ch....",
				"................"
			],
			[
				"..........c.....",
				".........ch.....",
				"..pp....ch......",
				"........c.......",
				".......ch.......",
				"......chc.......",
				"....cch..c......",
				"...ch.....ch....",
				"..ch.......c....",
				"..c.......ch....",
				".........ch..pp.",
				"........ch......",
				".......ch.......",
				"......chc.......",
				"......c..c......",
				"................"
			],
			[
				"...c............",
				"...ch...........",
				"....ch....pp....",
				".....c..........",
				".....ch.........",
				"....chc.........",
				"...ch..ch.......",
				"..ch....ch......",
				".........c..c...",
				"........chch....",
				".pp....ch.......",
				"......ch........",
				"......c.........",
				".....ch.........",
				"....ch..........",
				"................"
			],
			[
				"........c.......",
				".......ch.......",
				".......c...pp...",
				"......ch........",
				"....cch.........",
				"...ch..c........",
				"..ch....ch......",
				".........ch.....",
				"..pp......c.....",
				".........ch.....",
				"........chc.....",
				".......ch..c....",
				"......ch....c...",
				"......c.........",
				".....ch.........",
				"................"
			]
		]
		for rows in variants:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			# 明显暖砂岩陶土色层，彻底压过冷青底色，与冷调光滑硬壁一眼分离。
			img.fill(Color(0.68, 0.44, 0.24, 0.48))
			for y in 16:
				var row: String = rows[y]
				for x in 16:
					var ch := row[x]
					if ch == "c":
						img.set_pixel(x, y, crack)
					elif ch == "h":
						img.set_pixel(x, y, chip)
					elif ch == "p":
						img.set_pixel(x, y, pebble)
			_brittle_tex.append(ImageTexture.create_from_image(img))
	return _brittle_tex[posmod(variant, _brittle_tex.size())]

static func smooth_enamel_texture() -> ImageTexture:
	if _smooth_tex != null:
		return _smooth_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	# 冰青瓷釉冷调，零裂纹 + 斜向高光釉条，一眼识别为不碎光滑硬壁。
	img.fill(Color(0.30, 0.82, 0.95, 0.16))
	var rim := Color(0.07, 0.17, 0.24, 0.42)
	var sheen := Color(0.88, 0.99, 1.0, 0.46)
	var soft := Color(0.68, 0.94, 1.0, 0.26)
	for i in 16:
		img.set_pixel(i, 0, rim)
		img.set_pixel(i, 15, rim)
		img.set_pixel(0, i, rim)
		img.set_pixel(15, i, rim)
	var rows := [
		"................",
		"................",
		"...ss...........",
		"..ssg...........",
		".ssg............",
		".sg.............",
		"................",
		".......sg.......",
		"......ssg.......",
		".....ssg........",
		"....ssg.........",
		"............sg..",
		"...........ssg..",
		"..........ssg...",
		"................",
		"................"
	]
	for y in 16:
		var row: String = rows[y]
		for x in 16:
			if row[x] == "s":
				img.set_pixel(x, y, sheen)
			elif row[x] == "g":
				img.set_pixel(x, y, soft)
	_smooth_tex = ImageTexture.create_from_image(img)
	return _smooth_tex

static func index_tiles() -> void:
	if not atlas_masks.is_empty():
		return
	var atlas := TILESET.get_source(0) as TileSetAtlasSource
	for i in atlas.get_tiles_count():
		var coord := atlas.get_tile_id(i)
		var data := atlas.get_tile_data(coord,0)
		var mask := 0
		for k in 8:
			if data.get_terrain_peering_bit(BITS[k]) >= 0:
				mask |= 1 << k
		var panel := int(coord.x >= 10) + 2*int(coord.y >= 5)
		atlas_masks[panel*256+mask] = coord

static func wall_tile(grid: PackedInt32Array, width: int, cell: Vector2i, kind: int) -> Vector2i:
	var mask := 0
	for k in 8:
		var near: Vector2i = cell + OFFSETS[k]
		var i := near.x+width*near.y
		if near.x >= 0 and near.x < width and i >= 0 and i < grid.size() and grid[i] == kind:
			mask |= 1 << k
	for k in [1,3,5,7]:
		if (mask & (1 << (k-1))) == 0 or (mask & (1 << ((k+1)%8))) == 0:
			mask &= ~(1 << k)
	return atlas_masks[int(PANEL[kind])*256+mask]

var terrain := TileMapLayer.new()
var fluids := TileMapLayer.new()
var fake_walls: TileMapLayer = null
var fake_cells: Dictionary = {}
var patterns: Dictionary = {}
var solids: Array[Rect2] = []
var acid_bounds: Array[Rect2] = []
var water_pools: Array[Dictionary] = []
var _terrain_raw: PackedInt32Array = PackedInt32Array()
var _terrain_w := 0
var _terrain_h := 0
var _cavern_core: Sprite2D = null
var _act_theme := 1

const ACT_SURFACE_TINTS := {
	1: Color(0.68, 0.78, 0.88, 1.0),
	2: Color(0.66, 0.74, 0.68, 1.0),
	3: Color(0.70, 0.78, 0.86, 1.0),
	4: Color(0.74, 0.58, 0.62, 1.0),
	5: Color(0.66, 0.64, 0.82, 1.0),
	6: Color(0.46, 0.36, 0.34, 1.0),
}
const ACT_CORE_DARKS := {
	1: Color(0.008, 0.012, 0.022, 1.0),
	2: Color(0.010, 0.018, 0.014, 1.0),
	3: Color(0.008, 0.014, 0.022, 1.0),
	4: Color(0.024, 0.008, 0.014, 1.0),
	5: Color(0.012, 0.008, 0.024, 1.0),
	6: Color(0.020, 0.012, 0.010, 1.0),
}

static func collision(body: CollisionObject2D, size: Vector2, offset := Vector2.ZERO, one_way := false) -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var part := CollisionShape2D.new()
	part.shape = shape
	part.position = offset
	part.one_way_collision = one_way
	body.add_child(part)

func configure(layer: Dictionary) -> void:
	index_tiles()
	if layer.__identifier == "FakeWall":
		if fake_walls == null:
			fake_walls = TileMapLayer.new()
			fake_walls.name = "FakeWall"
			fake_walls.tile_set = TILESET
			fake_walls.collision_enabled = false
			fake_walls.z_index = 2
			add_child(fake_walls)
		fake_walls.position = Vector2(layer.get("__pxTotalOffsetX",0), layer.get("__pxTotalOffsetY",0))
		var fw := int(layer.__cWid)
		var fgrid := PackedInt32Array(layer.intGridCsv)
		for i in fgrid.size():
			var k := fgrid[i]
			if k == 0:
				continue
			var pos := Vector2i(i % fw, floori(float(i) / fw))
			fake_walls.set_cell(pos, 0, wall_tile(fgrid, fw, pos, k))
			fake_cells[pos] = true
		return
	var ground: bool = layer.__identifier == "Terrain"
	var tiles := terrain if ground else fluids
	tiles.name = "Terrain" if ground else "Fluids"
	tiles.tile_set = TILESET
	tiles.collision_enabled = false
	tiles.z_index = 0 if ground else -1
	tiles.position = Vector2(layer.get("__pxTotalOffsetX",0), layer.get("__pxTotalOffsetY",0))
	add_child(tiles)
	var width := int(layer.__cWid)
	var grid := PackedInt32Array(layer.intGridCsv)
	if ground:
		_terrain_raw = grid.duplicate()
		_terrain_w = width
		_terrain_h = int(ceil(float(grid.size()) / float(maxi(1, width))))
	for i in grid.size():
		var kind := grid[i]
		if kind == 0:
			continue
		var at := Vector2i(i % width, floori(float(i)/width))
		if ground:
			if kind != 5:
				tiles.set_cell(at,0,wall_tile(grid,width,at,kind))
		elif kind in [1,2,6]:
			tiles.set_cell(at,1,Vector2i(0,int(kind == 2)))
		else:
			var streak := FX.play(tiles,&"wind_streak",tiles.map_to_local(at))
			streak.rotation = {3:-PI/2, 4:PI, 5:0.0}[kind]
			streak.scale = Vector2(0.5,0.5)
			streak.modulate.a = 0.55
	# Merge exact rectangles without filling holes. Brittle cells stay independent.
	for i in grid.size():
		var kind := grid[i]
		if kind == 0:
			continue
		var x := i % width
		var w := 1
		var h := 1
		if not (ground and kind == 2):
			while x+w < width and grid[i+w] == kind:
				w += 1
			while not (ground and kind == 5) and i+(h*width)+w <= grid.size():
				var matches := true
				for dx in w:
					if grid[i+h*width+dx] != kind:
						matches = false
						break
				if not matches:
					break
				h += 1
		for dy in h:
			for dx in w:
				grid[i+dy*width+dx] = 0
		var cell := Vector2i(x, floori(float(i)/width))
		var rect := Rect2(tiles.position + Vector2(cell)*16, Vector2(w,h)*16)
		if ground:
			var body := StaticBody2D.new()
			body.position = rect.get_center()
			body.add_to_group(GROUPS[kind])
			body.set_meta("surface",MATERIALS[kind])
			body.set_meta("cell",cell)
			body.set_meta("bounds",rect)
			if kind != 2:
				body.add_to_group("safe_floor")
			if kind == 2:
				var crack := Sprite2D.new()
				crack.name = "BrittleCrack"
				crack.texture = brittle_overlay_texture(cell.x * 3 + cell.y * 5)
				crack.flip_h = ((cell.x + cell.y) & 1) == 1
				crack.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				crack.z_index = 1
				body.add_child(crack)
			elif kind == 5:
				var plank := Sprite2D.new()
				plank.name = "OneWayPlank"
				plank.texture = one_way_plank_texture()
				plank.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				plank.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				plank.region_enabled = true
				plank.region_rect = Rect2(Vector2.ZERO, rect.size)
				plank.z_index = 1
				body.add_child(plank)
			elif kind == 7:
				var glaze := Sprite2D.new()
				glaze.name = "SmoothGlaze"
				glaze.texture = smooth_enamel_texture()
				glaze.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				glaze.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				glaze.region_enabled = true
				glaze.region_rect = Rect2(Vector2.ZERO, rect.size)
				glaze.z_index = 1
				body.add_child(glaze)
			if kind == 5:
				collision(body, Vector2(rect.size.x, 4.0), Vector2(0.0, -rect.size.y * 0.5 + 2.0), true)
				solids.append(Rect2(rect.position, Vector2(rect.size.x, 4.0)))
			else:
				collision(body, rect.size, Vector2.ZERO, false)
				solids.append(rect)
			add_child(body)
		else:
			var zone := Area2D.new()
			zone.position = rect.get_center()
			zone.collision_layer = 32
			zone.collision_mask = 0
			zone.monitoring = false
			if kind in [1,2,6]:
				zone.add_to_group("water")
				zone.set_meta("surface_y",-rect.size.y/2)
				water_pools.append({"rect": rect, "kind": kind})
				if kind != 1:
					zone.add_to_group("acid" if kind == 2 else "mirror_water")
				if kind == 2:
					acid_bounds.append(rect)
			else:
				zone.add_to_group("wind")
				zone.set_meta("wind_velocity",{3:Vector2(0,-8),4:Vector2(-8,0),5:Vector2(8,0)}[kind])
			collision(zone,rect.size)
			add_child(zone)

func shatter(body: StaticBody2D) -> void:
	var cell: Vector2i = body.get_meta("cell")
	terrain.erase_cell(cell)
	if _terrain_w > 0:
		var idx := cell.y * _terrain_w + cell.x
		if idx >= 0 and idx < _terrain_raw.size():
			_terrain_raw[idx] = 0
			_rebuild_cavern_core()
	if patterns.has(2):
		patterns[2].erase_cell(cell)
	solids.erase(body.get_meta("bounds"))
	FX.play(self,&"rock_shatter",body.position)
	body.collision_layer = 0
	body.queue_free()

func show_patterns(enabled: bool) -> void:
	if enabled and patterns.is_empty():
		for cell in terrain.get_used_cells():
			var atlas := terrain.get_cell_atlas_coords(cell)
			var kind := (2 if atlas.y >= 5 else 0) + (1 if atlas.x >= 10 else 0)
			if not patterns.has(kind):
				var layer := TileMapLayer.new()
				layer.tile_set = TILESET
				layer.collision_enabled = false
				layer.position = terrain.position
				var mat := ShaderMaterial.new()
				mat.shader = PATTERN
				mat.set_shader_parameter("material_kind",kind)
				layer.material = mat
				add_child(layer)
				patterns[kind] = layer
			patterns[kind].set_cell(cell,0,atlas)
	for overlay in patterns.values():
		overlay.visible = enabled

func acid_at(point: Vector2) -> bool:
	for rect in acid_bounds:
		if rect.has_point(point):
			return true
	return false

func remove_teeth(body: StaticBody2D) -> void:
	var rect: Rect2 = body.get_meta("bounds")
	var first: Vector2i = body.get_meta("cell")
	for y in int(rect.size.y/16):
		for x in int(rect.size.x/16):
			var cell := first+Vector2i(x,y)
			terrain.erase_cell(cell)
			if _terrain_w > 0:
				var idx := cell.y * _terrain_w + cell.x
				if idx >= 0 and idx < _terrain_raw.size():
					_terrain_raw[idx] = 0
			if patterns.has(0):
				patterns[0].erase_cell(cell)
	_rebuild_cavern_core()
	solids.erase(rect)
	body.collision_layer = 0
	body.queue_free()

func apply_act_cavern_palette(act: int) -> void:
	_act_theme = clampi(act, 1, 6)
	var surf: Color = ACT_SURFACE_TINTS.get(_act_theme, Color(0.7, 0.78, 0.86, 1.0))
	terrain.modulate = surf
	if fake_walls != null:
		fake_walls.modulate = surf
	_rebuild_cavern_core()

func _is_bone_core_at(x: int, y: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return true
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return true
	return _terrain_raw[idx] == 1

func _is_same_kind_at(x: int, y: int, kind: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return false
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return false
	return _terrain_raw[idx] == kind

func _rebuild_cavern_core() -> void:
	if _terrain_w <= 0 or _terrain_h <= 0 or _terrain_raw.is_empty():
		return
	var dark: Color = ACT_CORE_DARKS.get(_act_theme, Color(0.04, 0.07, 0.12, 1.0))
	var img := Image.create(_terrain_w * 2, _terrain_h * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(_terrain_h):
		for x in range(_terrain_w):
			var k := _terrain_raw[y * _terrain_w + x]
			if k == 1:
				# Solid bone only (never darken breakable brittle_rock kind=2).
				var card_solid := (
					_is_bone_core_at(x, y - 1) and _is_bone_core_at(x, y + 1)
					and _is_bone_core_at(x - 1, y) and _is_bone_core_at(x + 1, y)
				)
				if not card_solid:
					continue
				for sy in range(2):
					for sx in range(2):
						var dx := -1 if sx == 0 else 1
						var dy := -1 if sy == 0 else 1
						if _is_bone_core_at(x + dx, y + dy):
							img.set_pixel(x * 2 + sx, y * 2 + sy, Color(dark.r, dark.g, dark.b, 0.96))
			elif k in [3, 4]:
				# Soft flesh & mucus: decoupled from bone, gently darkened only inside same-material bulk.
				var same_card := (
					_is_same_kind_at(x, y - 1, k) and _is_same_kind_at(x, y + 1, k)
					and _is_same_kind_at(x - 1, y, k) and _is_same_kind_at(x + 1, y, k)
				)
				if not same_card:
					continue
				var tint := Color(0.24, 0.05, 0.09, 0.38) if k == 3 else Color(0.14, 0.08, 0.28, 0.38)
				for sy in range(2):
					for sx in range(2):
						var dx := -1 if sx == 0 else 1
						var dy := -1 if sy == 0 else 1
						if _is_same_kind_at(x + dx, y + dy, k):
							img.set_pixel(x * 2 + sx, y * 2 + sy, tint)
	if _cavern_core == null:
		_cavern_core = Sprite2D.new()
		_cavern_core.name = "CavernCoreShade"
		_cavern_core.centered = false
		_cavern_core.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_cavern_core.scale = Vector2(8.0, 8.0)
		_cavern_core.z_index = 1
		add_child(_cavern_core)
	_cavern_core.position = terrain.position
	_cavern_core.texture = ImageTexture.create_from_image(img)
