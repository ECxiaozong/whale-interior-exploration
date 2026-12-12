extends Node2D
## 肺林只替换硬骨的可见表面。网格、单向台、风与机关仍由房间模拟。
const Bark := preload("res://scripts/lung_bark.gd")
const CELL := 16
# 每种林冠最多保留一份，热重载改格时按地形重新绘制。
static var _surfaces := {}
var skin: Texture2D
var living := false
var veins := {}

func restore_veins(unlocked: Dictionary) -> void:
	for vein in veins:
		vein.visible = unlocked.has(veins[vein])

var modular := false
var keep_clear: Array[Rect2] = []

var sacs: Array[Vector2] = []
var theme: String
var cells: PackedInt32Array
var cols: int
var rows: int

static func _create(grid, style: String):
	if grid.has_node("LungForest") or (style != "airway" and (grid._terrain_w != 32 or grid._terrain_h != 18)):
		return null
	if style not in ["fork", "silver", "maple", "tide", "airway"]:
		return null
	# 混入可破坏或特殊物理材质的房间保留原图层，避免材质提示被覆盖。
	for kind in grid._terrain_raw:
		if style != "airway" and kind not in [0, 1, 5, 8]:
			return null
	var forest = new()
	forest.name = "LungForest"
	forest.theme = style
	forest.cols = grid._terrain_w
	forest.rows = grid._terrain_h
	forest.cells = grid._terrain_raw
	forest.position = grid.terrain.position
	return forest

static func mount(grid, backdrop: TileMapLayer, style: String, atlas: Dictionary) -> void:
	var forest = _create(grid, style)
	if forest == null: return
	# 发光肺泡跟着 Tiled 实际铺设的背景格走。挪走或擦除该格，光也随之移动或消失。
	for tile in atlas.get("tiles", []):
		if tile.get("type", "") != "LungSac":
			continue
		var columns := int(atlas.columns)
		var uv := Vector2i(int(tile.id) % columns, int(tile.id) / columns)
		for cell in backdrop.get_used_cells_by_id(backdrop.tile_set.get_source_id(0), uv):
			forest.sacs.append(backdrop.position + backdrop.map_to_local(cell))
	forest._bake_skin()
	forest.self_modulate = Color(1.24, 1.07, 1.03)
	var breathing := ShaderMaterial.new()
	breathing.shader = preload("res://scripts/lung_glow.gdshader")
	backdrop.material = breathing
	backdrop.self_modulate *= Color(0.90, 0.81, 0.89)
	_finish(grid,forest)

# Tiled 图片集合。每个部件拥有独立原点和透明轮廓，依照对象列表从后向前绘制。
# 所有纹理就绪后才隐藏原地形，缺图时保留可玩层。
static func mount_parts(grid, layer: Dictionary, binding: Dictionary) -> void:
	var loader := preload("res://scripts/tiled_world_loader.gd")
	var props := loader.properties(layer.get("properties"))
	var forest = _create(grid, str(props.get("lung_forest", "")))
	if forest == null: return
	forest.modular = true
	forest.living = props.get("biological_balance",false)
	var textures := {}
	var base: Vector2 = Vector2(layer.get("offsetx",0),layer.get("offsety",0)) - forest.position
	for item in layer.objects:
		if not item.get("visible",true): continue
		var tile: Dictionary = binding.parts[int(item.gid)]
		var settings: Dictionary = loader.properties(tile.get("properties"))
		var sprite := AnimatedSprite2D.new()
		forest.add_child(sprite)
		sprite.centered = false
		sprite.name = item.get("name","Part")
		sprite.position = base + Vector2(item.x, item.y-item.height)
		sprite.z_index = int(settings.get("depth",-3))
		var ink := float(settings.get("exposure",1.10))
		sprite.self_modulate = Color(ink,ink,ink)
		if forest.theme == "silver":
			sprite.self_modulate *= Color(1.32,1.11,0.90)
		elif forest.theme == "fork" and sprite.position.x > grid._terrain_w*CELL*0.40:
			sprite.self_modulate *= Color(1.12,1.11,1.02)
		var frames := SpriteFrames.new()
		frames.set_animation_speed(&"default",1.0)
		for frame in tile.get("animation",[{"tileid":tile.id,"duration":1000}]):
			var part: Dictionary = binding.parts[int(binding.first + frame.tileid)]
			if not textures.has(part.image):
				var image := Image.load_from_file(binding.folder.path_join(part.image))
				if not image or image.get_size() != Vector2i(part.imagewidth,part.imageheight):
					push_warning("肺林素材缺失或尺寸变化 " + str(part.image))
					forest.free()
					return
				textures[part.image] = ImageTexture.create_from_image(image)
			frames.add_frame(&"default",textures[part.image],frame.duration*0.001)
		sprite.sprite_frames = frames
		for tag in ["foliage","twig","litter"]:
			if settings.get(tag,false): sprite.set_meta(tag,true)
		if settings.has("core"):
			forest.veins[sprite] = str(settings.core)
			sprite.visible = false
			var luminous := CanvasItemMaterial.new()
			luminous.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			sprite.material = luminous
		if tile.get("type",tile.get("class","")) == "LungSac":
			var anchor := Vector2(settings.get("light_x",item.width/2),settings.get("light_y",item.height/2))
			sprite.self_modulate = Color(0.92,0.88,0.92) if forest.theme != "airway" else Color(0.82,0.76,0.77)
			sprite.name = "AirSac%d" % forest.sacs.size()
			sprite.set_meta("anchor",anchor)
			forest.sacs.append(sprite.position + forest.position + anchor)
		if frames.get_frame_count(&"default") > 1:
			sprite.play()
			sprite.frame = int(settings.get("start_frame",0))
	if forest.get_child_count() == 0:
		forest.free()
		return
	# 过渡房以独立枝条补景，保留机关与全部原材质。
	if forest.theme == "airway":
		forest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		grid.add_child(forest)
		if props.get("airborne",false):
			forest._add_drift(grid)
		return
	# 前景由树冠围合，避免旧视差近层的重复暗边落在活动区。
	var background = grid.get_parent().backdrop
	if is_instance_valid(background):
		if background.has_node("Near"): background.get_node("Near").hide()
		if background.has_node("Mid"): background.get_node("Mid").self_modulate.a = 0.47
		for plane in background.get_children():
			if plane is Parallax2D:
				plane.modulate = {"silver":Color(1.13,0.81,0.90),"fork":Color(1.2,0.7,0.96),"tide":Color(1.16,0.65,0.84)}.get(forest.theme,Color(1.52,0.48,0.64))
	if forest.living:
		preload("res://scripts/maple_balance.gd").fit(grid.get_parent(),binding.folder)
	_finish(grid,forest)

static func _finish(grid,forest) -> void:
	forest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if is_instance_valid(grid._cavern_core):
		grid._cavern_core.self_modulate.a = 0.0 if forest.modular else 0.30
	for layer in [grid.terrain, grid.terrain_arch, grid.midground, grid.trim_layer]:
		if is_instance_valid(layer):
			layer.hide()
	grid.add_child(forest)
	forest._add_drift(grid)
	for kind in ["Spike", "ToggleSwitch", "Plate", "Act3LungFan", "Altar", "Orange", "Gate"]:
		for item in grid.get_parent().by_kind.get(kind, []):
			var size: Vector2 = item.get_meta("size",Vector2.ONE*16)
			forest.keep_clear.append(Rect2(item.position-size*0.5,size).grow(9))
	# 保留膜台、压板、闸门原有轮廓和状态色，给冷色骨材加环境反光。
	for body in grid.get_children():
		if body.has_node("OneWayPlank"):
			body.modulate = Color(1.25, 0.94, 0.94)
	var room = grid.get_parent()
	for gate in room.by_kind.get("Gate", []):
		if gate.has_meta("slide_visual"):
			gate.get_meta("slide_visual").modulate = Color(1.12,0.84,0.73)
	for kind in ["Plate","Spike","ToggleSwitch"]:
		for item in room.by_kind.get(kind, []):
			item.modulate = Color(1.0,0.94,0.88)

	# 树皮随现有秤梁旋转，不修改它的刚体和支点。
	for arm in grid.get_parent().by_kind.get("Act3Seesaw", []):
		if not arm.branch_art.is_empty(): continue
		var strip := Sprite2D.new()
		strip.texture = Bark.beam()
		strip.self_modulate = Color(1.46, 1.29, 1.05)
		strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		strip.region_enabled = true
		strip.region_rect = Rect2(Vector2.ZERO, arm.beam_size)
		strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		strip.show_behind_parent = true
		arm.add_child(strip)
		arm.has_bark = true

func _solid(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < cols and y < rows and cells[y * cols + x] == 1

func _warm(x: int, y: int) -> bool:
	return theme in ["maple", "tide"] or (theme == "fork" and x + y * 0.5 < cols * 0.46)

func _bake_skin() -> void:
	if _surfaces.has(theme) and _surfaces[theme].cells == cells:
		skin = _surfaces[theme].texture
		return
	var img := Image.create(cols*CELL,rows*CELL,false,Image.FORMAT_RGBA8)
	for y in rows:
		for x in cols:
			if not _solid(x,y):
				continue
			var at := Vector2i(x,y)*CELL
			var warm := _warm(x,y)
			var shade := Color("2b1228") if warm else Color("22182e")
			shade.a = 0.15 if y < 4 else 0.82
			img.fill_rect(Rect2i(at,Vector2i.ONE*CELL),shade)
			Bark.paint(img,at,warm,y > 0 and not _solid(x,y-1),
				y+1 < rows and not _solid(x,y+1),
				x > 0 and not _solid(x-1,y),x+1 < cols and not _solid(x+1,y))
	skin = ImageTexture.create_from_image(img)
	_surfaces[theme] = {"cells":cells.duplicate(), "texture":skin}

func _draw() -> void:
	if modular: return
	draw_texture(skin,Vector2.ZERO)
	for y in range(1,rows):
		for x in cols:
			if _solid(x,y) and not _solid(x,y-1):
				# 叶丛附着在枝头，别在长平台上贴一整排相同的草。
				var n := (x*163 + y*89 + x*y*31) % 251
				var pos := Vector2(x*CELL + 5 + n%6, y*CELL)
				if n%10 == 1 or (n%3 != 0 and not _solid(x-1,y) and _solid(x+1,y)):
					_sprig(pos,_warm(x,y),n)
			elif not _solid(x,y) and _solid(x,y-1):
				for side in [-1,1]:
					if _solid(x+side,y):
						_root(Vector2(x*CELL + (CELL if side == 1 else 0),y*CELL),-side,_warm(x,y))

# 新芽朝一边舒展，避开尖刺、风口和所有需要操作的机关。
func _sprig(at: Vector2, warm: bool, n: int) -> void:
	for r in keep_clear:
		if r.intersects(Rect2(at - Vector2(13,9),Vector2(26,9))):
			return
	var leaf := Color("bb3d33") if warm else Color("957c62")
	var tip := Color("ffad43") if warm else Color("f3dea0")
	var side := 1 if n%2 == 0 else -1
	for i in range(4+n%4):
		var length := 5 + posmod(i*7+n,11)
		var dx := float(length) * (1.0 if i > 1 else -0.5)
		var dy := float(2 + (n + i*11) % 8)
		for j in length:
			var t := float(j)/length
			var p := at + Vector2(roundf(dx*side*t),-1-roundf(sin((1.4+0.24*i)*t)*dy))
			var thick := 2 if t > 0.28 and t < 0.68 else 1
			draw_rect(Rect2(p,Vector2(1,thick)),leaf)
			if t > 0.62 or (j+i)%5 == 0:
				draw_rect(Rect2(p,Vector2.ONE),tip)

func _root(at: Vector2, side: int, warm: bool) -> void:
	var light := Color("ed9b63") if warm else Color("f2ccb1")
	var dark := Color("853c40") if warm else Color("825575")
	# 双股支根在墙角分叉。细枝比平台暗，不能看成另一处落脚点。
	var span := 17 + posmod(int(at.x/16 + at.y/8), 8)
	for i in span:
		var u := float(i) / span
		var height := roundi(19.0 * pow(1.0 - sqrt(u),2))
		var curl := roundf((1.0-u)*(1.0-u)*19.0)
		var tip := at + Vector2(i if side > 0 else -i-1, curl)
		draw_rect(Rect2(tip,Vector2(1,2)),Color(dark,0.80))
		if i % 6 < 4:
			draw_rect(Rect2(tip + Vector2.DOWN,Vector2.ONE),Color(light,0.48))
		if i == 6 or i == 10:
			for j in 5:
				var leaf := tip + Vector2(side*j,2+floorf(j*0.67))
				draw_rect(Rect2(leaf,Vector2(1,2 if j in [2,3] else 1)), Color(light, 0.42 if j < 3 else 0.67))
		if height < 1:
			continue
		var p := at + Vector2(i if side > 0 else -i-1,0)
		draw_rect(Rect2(p,Vector2(1,height)),Color(dark,0.68))
		draw_rect(Rect2(p+Vector2(0,height-1),Vector2(1,1)),light)
		if height >= 3:
			draw_rect(Rect2(p+Vector2(0,floorf(height*0.48)),Vector2(1,1)),Color(light,0.58))

func _add_drift(grid) -> void:
	var drift := Drift.new()
	drift.z_index = -2
	drift.theme = theme
	drift.room = grid.get_parent()
	drift.bounds = Vector2(cols,rows) * CELL
	drift.hero = grid.get_parent().player
	for zone in grid.get_children():
		if not zone.is_in_group("wind"):
			continue
		var shape := zone.get_child(0) as CollisionShape2D
		if shape and shape.shape is RectangleShape2D:
			drift.streams.append([zone, Rect2(zone.position - shape.shape.size * 0.5, shape.shape.size)])
	for fan in grid.get_parent().by_kind.get("Act3LungFan", []):
		drift.streams.append([fan, Rect2(fan.position - fan.extent * 0.5, fan.extent)])
	grid.add_child(drift)
	if living:
		var breath := preload("res://scripts/maple_breath.gd").new()
		breath.name = "Breath"
		add_child(breath)
		breath.bind(self,grid.get_parent(),drift.streams)

class Drift extends Node2D:
	var theme: String
	var bounds: Vector2
	var streams := []
	var hero: Node2D
	var room: Node2D
	var floats := []
	var surfaces := []
	var next_leaf := 0.0
	var clock := 0.0
	var points := PackedVector2Array()
	var rng := RandomNumberGenerator.new()

	func _ready() -> void:
		rng.seed = theme.hash()
		for i in (9 if theme=="airway" else 20):
			points.append(Vector2(rng.randf(),rng.randf()) * bounds)

	func _process(delta: float) -> void:
		clock += delta
		if theme == "tide" and is_instance_valid(room.water_fx):
			_tick_pool(delta)
		for i in points.size():
			var p := points[i]
			var flow := Vector2.ZERO
			for pair in streams:
				if pair[1].has_point(p):
					if pair[0].collision_layer != 0:
						flow += Vector2(pair[0].get_meta("wind_velocity", Vector2.ZERO))
			var vel := Vector2(sin(clock * 1.4 + i) * 7, 7 + i % 8) + flow.limit_length(10.0) * 6
			if theme == "tide" and _submerged(p):
				vel.y = -5.0
				vel.x *= 0.40
			if is_instance_valid(hero):
				var away := p - to_local(hero.global_position)
				vel += away * 2.0 * (1.0 - smoothstep(4, 34, away.length()))
			points[i] = (p + vel * delta).posmodv(bounds)
		queue_redraw()

	func _submerged(p: Vector2) -> bool:
		for pool in room.grid.water_pools:
			if pool.kind == 1 and pool.rect.has_point(p): return true
		return false

	# 从清水的露天表面取样，水下分段的接缝不产生浮叶。
	func _tick_pool(dt: float) -> void:
		if surfaces.is_empty():
			for pool in room.water_fx._pools:
				if pool.kind == 1 and not pool.submerged and pool.rect.size.x > 20:
					surfaces.append(pool)
			if surfaces.is_empty(): return
		next_leaf -= dt
		if next_leaf <= 0:
			var pool: Dictionary = surfaces[rng.randi_range(0,surfaces.size()-1)]
			var x := rng.randf_range(pool.rect.position.x+9.0,pool.rect.end.x-9.0)
			floats.append({"pool":pool,"x":x,"age":0.0,"spin":rng.randf_range(0,TAU)})
			next_leaf = rng.randf_range(1.6,2.6)
		for i in range(floats.size()-1,-1,-1):
			var leaf: Dictionary = floats[i]
			leaf.age += dt
			if leaf.age > 5.0:
				floats.remove_at(i)
				continue
			var rect: Rect2 = leaf.pool.rect
			leaf.x = clampf(leaf.x+dt*(4+6*sin(leaf.age*2+leaf.spin)),rect.position.x+3,rect.end.x-4)

	func _draw_float(leaf: Dictionary) -> void:
		var pool: Dictionary = leaf.pool
		var u := int((leaf.x-pool.rect.position.x)/pool.rect.size.x*pool.count)
		var y := float(pool.rect.position.y) + float(pool.h[clampi(u,0,pool.count-1)])
		var depth := maxf(0,leaf.age-3.2)*10.0
		y += depth-minf(y,maxf(0,0.8-leaf.age)*18.0)
		var pos := Vector2(roundf(leaf.x),roundf(y)-1)
		var col := Color("fa8849")
		col.a = 1.0-smoothstep(0.0,17.0,depth)
		draw_rect(Rect2(pos,Vector2(4,1)),col)
		draw_rect(Rect2(pos+Vector2(2,-1),Vector2.ONE),col.lightened(0.4))
		draw_rect(Rect2(pos+Vector2(1,1),Vector2(2,1)),col.darkened(0.26))

	func _draw() -> void:
		for leaf in floats: _draw_float(leaf)
		for i in points.size():
			var p := points[i].round()
			var t := sin(clock * 2 + i * 2.71)
			if theme == "tide" and _submerged(p):
				draw_rect(Rect2(p,Vector2.ONE),Color("a1eef097"))
			elif theme == "silver" or theme == "airway" or (theme == "fork" and p.x > bounds.x * 0.38):
				for j in 3:
					draw_rect(Rect2(p + Vector2(roundf(t * j * 0.67), -j-1),Vector2.ONE), Color("d6b898ac"))
				draw_rect(Rect2(p + Vector2(roundf(t*2)-1,-4),Vector2(3,1)),Color("fff5deda"))
				draw_rect(Rect2(p, Vector2.ONE),Color("ffd282"))
			else:
				var a := Color("ff8240cc") if i % 2 else Color("e44935cf")
				draw_rect(Rect2(p, Vector2(1,3)),a)
				draw_rect(Rect2(p + Vector2(-1,1),Vector2(3,1)),a)
				draw_rect(Rect2(p + Vector2(signf(t),0),Vector2.ONE),Color("ffbd60cf"))
