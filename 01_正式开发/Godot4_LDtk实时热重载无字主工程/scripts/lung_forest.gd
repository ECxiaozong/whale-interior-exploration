extends Node2D
## 肺林只替换硬骨的可见表面。网格、单向台、风与机关仍由房间模拟。
const Bark := preload("res://scripts/lung_bark.gd")
const CELL := 16
# 每种林冠最多保留一份，热重载改格时按地形重新绘制。
static var _surfaces := {}
var skin: Texture2D
var keep_clear: Array[Rect2] = []

var theme: String
var cells: PackedInt32Array
var cols: int
var rows: int

static func mount(grid, backdrop: TileMapLayer, style: String) -> void:
	if grid.has_node("LungForest") or grid._terrain_w != 32 or grid._terrain_h != 18:
		return
	if style not in ["fork", "silver", "maple", "tide"]:
		return
	# 混入可破坏或特殊物理材质的房间保留原图层，避免材质提示被覆盖。
	for kind in grid._terrain_raw:
		if kind not in [0, 1, 5, 8]:
			return
	var forest = new()
	forest.name = "LungForest"
	forest.theme = style
	forest.cols = grid._terrain_w
	forest.rows = grid._terrain_h
	forest.cells = grid._terrain_raw
	forest.position = grid.terrain.position
	forest._bake_skin()
	forest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	forest.material = unlit
	var breathing := ShaderMaterial.new()
	breathing.shader = preload("res://scripts/lung_glow.gdshader")
	backdrop.material = breathing
	backdrop.self_modulate = Color(0.84, 0.83, 0.88)
	if is_instance_valid(grid._cavern_core):
		grid._cavern_core.self_modulate.a = 0.30
	# 色调随房间切换，机关、平台提示和角色仍受同一盏灯照明。
	forest._tune_ambient.call_deferred()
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
	for item in room.by_kind.get("Act3SlowGate", []):
		item.material = unlit
		item.self_modulate = Color(0.86,0.80,0.84)

	# 树皮随现有秤梁旋转，不修改它的刚体和支点。
	for arm in grid.get_parent().by_kind.get("Act3Seesaw", []):
		var strip := Sprite2D.new()
		strip.texture = Bark.beam()
		strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		strip.region_enabled = true
		strip.region_rect = Rect2(Vector2.ZERO, arm.beam_size)
		strip.material = unlit
		strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		strip.show_behind_parent = true
		arm.add_child(strip)
		arm.has_bark = true

func _tune_ambient() -> void:
	if not is_inside_tree():
		return
	var room = get_parent().get_parent()
	if is_instance_valid(room.atmosphere) and is_instance_valid(room.atmosphere._ambient):
		room.atmosphere._ambient.color = Color(0.68, 0.61, 0.68)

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
	drift.material = material
	drift.theme = theme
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

class Drift extends Node2D:
	var theme: String
	var bounds: Vector2
	var streams := []
	var hero: Node2D
	var clock := 0.0
	var points := PackedVector2Array()
	var rng := RandomNumberGenerator.new()

	func _ready() -> void:
		rng.seed = theme.hash()
		for i in 20:
			points.append(Vector2(rng.randf(),rng.randf()) * bounds)

	func _process(delta: float) -> void:
		clock += delta
		for i in points.size():
			var p := points[i]
			var flow := Vector2.ZERO
			for pair in streams:
				if pair[1].has_point(p):
					if pair[0].collision_layer != 0:
						flow += Vector2(pair[0].get_meta("wind_velocity", Vector2.ZERO))
			var vel := Vector2(sin(clock * 1.4 + i) * 7, 7 + i % 8) + flow.limit_length(10.0) * 6
			if is_instance_valid(hero):
				var away := p - to_local(hero.global_position)
				vel += away * 2.0 * (1.0 - smoothstep(4, 34, away.length()))
			points[i] = (p + vel * delta).posmodv(bounds)
		queue_redraw()

	func _draw() -> void:
		for i in points.size():
			var p := points[i].round()
			var t := sin(clock * 2 + i * 2.71)
			if theme == "silver" or (theme == "fork" and p.x > bounds.x * 0.38):
				for j in 3:
					draw_rect(Rect2(p + Vector2(roundf(t * j * 0.67), -j-1),Vector2.ONE), Color("d6b898ac"))
				draw_rect(Rect2(p + Vector2(roundf(t*2)-1,-4),Vector2(3,1)),Color("fff5deda"))
				draw_rect(Rect2(p, Vector2.ONE),Color("ffd282"))
			else:
				var a := Color("ff8240cc") if i % 2 else Color("e44935cf")
				draw_rect(Rect2(p, Vector2(1,3)),a)
				draw_rect(Rect2(p + Vector2(-1,1),Vector2(3,1)),a)
				draw_rect(Rect2(p + Vector2(signf(t),0),Vector2.ONE),Color("ffbd60cf"))
