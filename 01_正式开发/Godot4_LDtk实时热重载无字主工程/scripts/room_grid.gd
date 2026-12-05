extends Node2D
const TILESET := preload("res://assets/environment/tilesets/wall_2x2_tileset.tres")
const PATTERN := preload("res://assets/shaders/colorblind_pattern_overlay.gdshader")
const FX := preload("res://scripts/pixel_fx.gd")
const GROUPS := ["","hard_bone","brittle_rock","soft_flesh","mucus","one_way","exit_teeth","hard_smooth_wall","one_way"]
const MATERIALS := ["","hard_rough","hard_smooth","soft_rough","soft_smooth","hard_rough","hard_rough","hard_smooth","hard_rough"]
const OFFSETS := [Vector2i.UP,Vector2i(1,-1),Vector2i.RIGHT,Vector2i(1,1),
	Vector2i.DOWN,Vector2i(-1,1),Vector2i.LEFT,Vector2i(-1,-1)]
const BITS := [TileSet.CELL_NEIGHBOR_TOP_SIDE,TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_RIGHT_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
	TileSet.CELL_NEIGHBOR_LEFT_SIDE,TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER]
const PANEL := [0,0,0,1,3,0,0,2,0]
static var atlas_masks := {}
static var _core_textures := {}
static var _brittle_tex: Array[ImageTexture] = []
static var _smooth_tex: ImageTexture = null
static var _oneway_tex: ImageTexture = null
static var _oneway_low_tex: ImageTexture = null
static var _open_ribs: ImageTexture = null

## 上方骨架能站立，下面的交替块才负责遮光。骨片间留出贯穿整张贴图的空隙。
static func open_rib_texture() -> ImageTexture:
	if _open_ribs == null:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color.TRANSPARENT)
		for x in [1, 9]:
			img.fill_rect(Rect2i(x, 0, 5, 1), Color("#8dc1d6"))
			img.fill_rect(Rect2i(x + 1, 0, 3, 1), Color("#c4e9e7"))
			img.fill_rect(Rect2i(x, 1, 5, 1), Color("#5486aa"))
			img.fill_rect(Rect2i(x + 1, 2, 3, 1), Color("#36537c"))
			img.set_pixel(x + 2, 3, Color("#283d60"))
		_open_ribs = ImageTexture.create_from_image(img)
	return _open_ribs

## 只替换与遮板上沿完整贴合的单向台。位置由 Tiled 决定，碰撞体保持连续。
func reveal_sight_grates(blocks: Array) -> void:
	for body in get_children():
		if not body.is_in_group("one_way"):
			continue
		var plank := body.get_node("OneWayPlank") as Sprite2D
		if plank.texture != one_way_plank_texture():
			continue
		var bounds: Rect2 = body.get_meta("bounds")
		for block in blocks:
			var size: Vector2 = block.get_meta("size")
			var top := Vector2(block.position) - size * 0.5
			if size.x > size.y and size.x == bounds.size.x and top == Vector2(bounds.position.x, bounds.end.y):
				plank.texture = open_rib_texture()
				break

static func one_way_plank_texture(bottom := false) -> ImageTexture:
	if bottom and _oneway_low_tex != null:
		return _oneway_low_tex
	if not bottom and _oneway_tex != null:
		return _oneway_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var oy := 9 if bottom else 0
	var rim := Color("#070c1a")
	var hi := Color("#b8f0f4")
	var mid := Color("#548cb8")
	var dark := Color("#233d68")
	var notch := Color("#132240")
	var tooth := Color("#2c4c7a")
	for x in 16:
		# 5px 精雕古鲸肋骨桥：顶部亮釉骨脊 + 节段雕纹 + 下沿小骨榫（支持上半砖/下半砖）
		img.set_pixel(x, oy + 0, hi if (x % 4 != 0) else mid)
		img.set_pixel(x, oy + 1, mid if (x % 4 != 0) else dark)
		img.set_pixel(x, oy + 2, dark if (x % 8 != 0) else notch)
		img.set_pixel(x, oy + 3, notch if (x % 2 == 0) else dark)
		img.set_pixel(x, oy + 4, rim)
	for sx in [2, 3, 12, 13]:
		img.set_pixel(sx, oy + 5, tooth if sx in [2, 12] else dark)
		img.set_pixel(sx, oy + 6, rim)
	var tex := ImageTexture.create_from_image(img)
	if bottom:
		_oneway_low_tex = tex
	else:
		_oneway_tex = tex
	return tex

static func brittle_overlay_texture(variant := 0) -> ImageTexture:
	if _brittle_tex.is_empty():
		# 「在明显之中又有那么不明显」的隐蔽裂纹骨墙：
		# 同色系深海蓝灰骨裂，无刺眼黄闪电；扫视融于骨壁，细看或近光立刻露出断裂细缝与碎屑缺口。
		var crack := Color("#02040b")
		var deep := Color(0.05, 0.10, 0.20, 0.90)
		var rim := Color(0.62, 0.86, 1.0, 0.72)
		var fleck := Color(0.82, 0.96, 1.0, 0.64)
		var variants := [
			[
				"................",
				"......cd........",
				".....cr.........",
				".....c..........",
				"....cf..........",
				"....cd..........",
				".....c..........",
				"......cr........",
				".......c...d....",
				".......cd.c.....",
				"........ccr.....",
				".........c......",
				"........cr......",
				"........d.......",
				"................",
				"................"
			],
			[
				"................",
				"..........d.....",
				".........cr.....",
				"........cd......",
				"........c.......",
				".......cf.......",
				"......cd.c......",
				".....cr..d......",
				".....c..........",
				"......d.........",
				".......c........",
				".......cr.......",
				"........cd......",
				".........c......",
				"................",
				"................"
			],
			[
				"................",
				"....d...........",
				"....cr..........",
				".....c..........",
				".....cd.........",
				"......cf........",
				"......c..d......",
				".......ccr......",
				"........c.......",
				".......cr.......",
				"......cd........",
				"......c.........",
				".....cr.........",
				".....d..........",
				"................",
				"................"
			],
			[
				"................",
				"........d.......",
				".......cr.......",
				".......c........",
				"......cf........",
				".....cd.........",
				".....c...d......",
				"......ccc.......",
				".........cr.....",
				".........c......",
				"........cd......",
				".......cr.......",
				".......c........",
				"......d.........",
				"................",
				"................"
			]
		]
		for rows in variants:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			# 轻微凹陷暗调（仅 16% 暗沉，不突兀但比周围完整骨砖略显风化）
			img.fill(Color(0.02, 0.05, 0.12, 0.16))
			for y in 16:
				var row: String = rows[y]
				for x in 16:
					var ch := row[x]
					if ch == "c":
						img.set_pixel(x, y, crack)
					elif ch == "d":
						img.set_pixel(x, y, deep)
					elif ch == "r":
						img.set_pixel(x, y, rim)
					elif ch == "f":
						img.set_pixel(x, y, fleck)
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
		# 每套 47-tile 面板右下角 (7..9, 4) 为透明空槽，严禁覆盖 (1,1) 实心内砖！
		if (coord.x % 10) >= 7 and (coord.y % 5) == 4:
			continue
		var data := atlas.get_tile_data(coord,0)
		var mask := 0
		for k in 8:
			if data.get_terrain_peering_bit(BITS[k]) >= 0:
				mask |= 1 << k
		var panel := int(coord.x >= 10) + 2*int(coord.y >= 5)
		var key := panel * 256 + mask
		if not atlas_masks.has(key):
			atlas_masks[key] = coord

static func wall_tile(grid: PackedInt32Array, width: int, cell: Vector2i, kind: int) -> Vector2i:
	var mask := 0
	var height := int(ceil(float(grid.size()) / float(maxi(1, width))))
	for k in 8:
		var near: Vector2i = cell + OFFSETS[k]
		if near.x < 0 or near.x >= width or near.y < 0 or near.y >= height:
			# 房间外缘视作实心岩体延续，避免屏幕最外圈出现一圈亮边“外墙壳”
			mask |= 1 << k
			continue
		var i := near.x+width*near.y
		if i >= 0 and i < grid.size():
			var nk := grid[i]
			if nk == kind or (kind in [1, 2] and nk in [1, 2]):
				mask |= 1 << k
	for k in [1,3,5,7]:
		if (mask & (1 << (k-1))) == 0 or (mask & (1 << ((k+1)%8))) == 0:
			mask &= ~(1 << k)
	return atlas_masks[int(PANEL[kind])*256+mask]

var terrain := TileMapLayer.new()
var fluids := TileMapLayer.new()
var fake_walls: TileMapLayer = null
var fake_cells: Dictionary = {}
var _fake_raw: PackedInt32Array = PackedInt32Array()
var _fake_w := 0
var patterns: Dictionary = {}
var solids: Array[Rect2] = []
var acid_bounds: Array[Rect2] = []
var water_pools: Array[Dictionary] = []
var _terrain_raw: PackedInt32Array = PackedInt32Array()
var broken_cells: Dictionary = {}
var _terrain_w := 0
var _terrain_h := 0
var _cavern_core: Sprite2D = null
var _act_theme := 1
const ACT_SURFACE_TINTS := {
	1: Color(0.92, 0.95, 1.0, 1.0),
	2: Color(0.84, 0.96, 0.86, 1.0),
	3: Color(0.88, 0.95, 1.0, 1.0),
	4: Color(0.98, 0.82, 0.90, 1.0),
	5: Color(0.88, 0.86, 1.0, 1.0),
	6: Color(0.96, 0.90, 0.86, 1.0),
}
const ACT_CORE_DARKS := {
	1: Color(0.0, 0.0, 0.0, 1.0),
	2: Color(0.0, 0.0, 0.0, 1.0),
	3: Color(0.0, 0.0, 0.0, 1.0),
	4: Color(0.0, 0.0, 0.0, 1.0),
	5: Color(0.0, 0.0, 0.0, 1.0),
	6: Color(0.0, 0.0, 0.0, 1.0),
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
			fake_walls.z_index = 1
			add_child(fake_walls)
		fake_walls.position = Vector2(layer.get("__pxTotalOffsetX",0), layer.get("__pxTotalOffsetY",0))
		var fw := int(layer.__cWid)
		var fgrid := PackedInt32Array(layer.intGridCsv)
		_fake_raw = fgrid.duplicate()
		_fake_w = fw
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
		# 仅在运行时副本里挖掉仍是脆岩的格子，贴图、碰撞与光照一起重建。
		for cell: Vector2i in broken_cells.keys():
			var index := cell.y * width + cell.x
			if cell.x >= 0 and cell.x < width and cell.y >= 0 and index < grid.size() and grid[index] == 2:
				grid[index] = 0
			else:
				broken_cells.erase(cell)
		_terrain_raw = grid.duplicate()
		_terrain_w = width
		_terrain_h = int(ceil(float(grid.size()) / float(maxi(1, width))))
	for i in grid.size():
		var kind := grid[i]
		if kind == 0:
			continue
		var at := Vector2i(i % width, floori(float(i)/width))
		if ground:
			if kind not in [5, 8]:
				tiles.set_cell(at,0,wall_tile(grid,width,at,kind))
		elif kind in [1,2,6]:
			tiles.set_cell(at,1,Vector2i(0,int(kind == 2)))
		else:
			var streak := FX.play(tiles,&"wind_streak",tiles.map_to_local(at))
			streak.rotation = {3:-PI/2, 4:PI, 5:0.0}[kind]
			streak.scale = Vector2(0.5,0.5)
			streak.modulate.a = 0.55
	if layer.get("visual_only", false):
		return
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
			while not (ground and kind in [5, 8]) and i+(h*width)+w <= grid.size():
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
			elif kind in [5, 8]:
				var plank := Sprite2D.new()
				plank.name = "OneWayPlank"
				plank.texture = one_way_plank_texture(kind == 8)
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
			if kind in [5, 8]:
				var py := -rect.size.y * 0.5 + (11.0 if kind == 8 else 2.0)
				collision(body, Vector2(rect.size.x, 4.0), Vector2(0.0, py), true)
				solids.append(Rect2(rect.position + Vector2(0.0, 9.0 if kind == 8 else 0.0), Vector2(rect.size.x, 4.0)))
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
	broken_cells[cell] = true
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
	body.set_meta("shattered", true)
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

func apply_act_cavern_palette(act: int, local_lighting := false) -> void:
	_act_theme = clampi(act, 1, 6)
	var surf: Color = ACT_SURFACE_TINTS.get(_act_theme, Color(0.7, 0.78, 0.86, 1.0))
	terrain.modulate = surf
	if fake_walls != null:
		fake_walls.modulate = surf
		if not _fake_raw.is_empty() and _fake_w > 0:
			var merged := _fake_raw.duplicate()
			if _terrain_raw.size() == merged.size():
				for mi in merged.size():
					if merged[mi] == 0 and _terrain_raw[mi] in [1, 3, 4, 7]:
						merged[mi] = _terrain_raw[mi]
			for i in _fake_raw.size():
				var k := _fake_raw[i]
				if k != 0:
					var pos := Vector2i(i % _fake_w, floori(float(i) / _fake_w))
					fake_walls.set_cell(pos, 0, wall_tile(merged, _fake_w, pos, k))
	_rebuild_cavern_core()
	if local_lighting and _cavern_core != null:
		_cavern_core.material = null # 深岩与邻近无光的空气共用同一环境底色。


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

func _is_solid_core_neighbor(x: int, y: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return true
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return true
	return _terrain_raw[idx] in [1, 3, 4, 7]

func _rebuild_cavern_core() -> void:
	if _terrain_w <= 0 or _terrain_h <= 0 or _terrain_raw.is_empty():
		return
	if _cavern_core == null:
		_cavern_core = Sprite2D.new()
		_cavern_core.name = "CavernCoreShade"
		_cavern_core.centered = false
		_cavern_core.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var core_mat := CanvasItemMaterial.new()
		core_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_cavern_core.material = core_mat
		_cavern_core.z_index = 2
		add_child(_cavern_core)
	_cavern_core.scale = Vector2(4.0, 4.0)
	_cavern_core.position = terrain.position
	# 静态遮光只取决于地形。保存独立快照，破岩和热重载自然生成新纹理。
	var key := [_terrain_w, _terrain_h, PackedInt32Array(_terrain_raw)]
	if not _core_textures.has(key):
		if _core_textures.size() >= 16:
			_core_textures.erase(_core_textures.keys()[0])
		_core_textures[key] = _make_core_texture()
	_cavern_core.texture = _core_textures[key]

func _make_core_texture() -> ImageTexture:
	# 岩芯仅来自真实地形；可通行的暗室和假墙都能接受局部照明。
	var sub := 4
	var sw := _terrain_w * sub
	var sh := _terrain_h * sub
	var img := Image.create(sw, sh, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var air_cells: Array[Vector2i] = []
	for y in range(_terrain_h):
		for x in range(_terrain_w):
			var idx := y * _terrain_w + x
			if _terrain_raw[idx] not in [1, 3, 4, 7]:
				air_cells.append(Vector2i(x, y))

	# 粗筛（只对距可见空气 <= 3 格的近壁做精确欧氏距离，更深处直接归入深海暗影）
	var cell_d2 := PackedInt32Array()
	cell_d2.resize(_terrain_w * _terrain_h)
	cell_d2.fill(999)
	for a in air_cells:
		var y0 := maxi(0, a.y - 3)
		var y1 := mini(_terrain_h - 1, a.y + 3)
		var x0 := maxi(0, a.x - 3)
		var x1 := mini(_terrain_w - 1, a.x + 3)
		for y in range(y0, y1 + 1):
			var dy := y - a.y
			for x in range(x0, x1 + 1):
				var dx := x - a.x
				var d2 := dx * dx + dy * dy
				var idx := y * _terrain_w + x
				if d2 < cell_d2[idx]:
					cell_d2[idx] = d2

	# 房间真实深海暗部色（绝不用纯黑 #000000；深岩压暗至 94% 防止实心厚岩体出现“透光/漏光”感，仅保留近洞壁 1–2 格的厚实雕砖质感）
	var abyss := Color(0.016, 0.028, 0.072, 1.0)
	const MAX_CORE_SHADE := 0.94
	for y in range(_terrain_h):
		for x in range(_terrain_w):
			var idx := y * _terrain_w + x
			if _terrain_raw[idx] not in [1, 3, 4]:
				continue
			var cd2 := cell_d2[idx]
			if cd2 > 9:
				img.fill_rect(Rect2i(x * sub, y * sub, sub, sub), Color(abyss.r, abyss.g, abyss.b, MAX_CORE_SHADE))
				continue
			var near_air: Array[Vector2] = []
			for ay in range(maxi(0, y - 3), mini(_terrain_h, y + 4)):
				for ax in range(maxi(0, x - 3), mini(_terrain_w, x + 4)):
					var aidx := ay * _terrain_w + ax
					if _terrain_raw[aidx] not in [1, 3, 4, 7]:
						near_air.append(Vector2(float(ax) * 16.0, float(ay) * 16.0))
			for sy in range(sub):
				var wy := float(y) * 16.0 + float(sy) * 4.0 + 2.0
				for sx in range(sub):
					var wx := float(x) * 16.0 + float(sx) * 4.0 + 2.0
					var min_d2 := 99999.0
					for ap in near_air:
						var cx := clampf(wx, ap.x, ap.x + 16.0)
						var cy := clampf(wy, ap.y, ap.y + 16.0)
						var dx := wx - cx
						var dy := wy - cy
						var d2 := dx * dx + dy * dy
						if d2 < min_d2:
							min_d2 = d2
					var dist_px := sqrt(min_d2)
					var h := ((x * sub + sx) * 73 ^ (y * sub + sy) * 151) & 31
					var jitter := (float(h) / 31.0 - 0.5) * 3.5
					var t := clampf((dist_px + jitter - 10.0) / 24.0, 0.0, 1.0)
					if t <= 0.02:
						continue
					var alpha := (t * t * (3.0 - 2.0 * t)) * MAX_CORE_SHADE
					var bayer := float((((x * sub + sx) & 1) * 2 + ((y * sub + sy) & 1)) % 4) * 0.035 - 0.052
					alpha = clampf(alpha + bayer, 0.0, MAX_CORE_SHADE)
					if alpha > 0.02:
						img.set_pixel(x * sub + sx, y * sub + sy, Color(abyss.r, abyss.g, abyss.b, alpha))

	return ImageTexture.create_from_image(img)
