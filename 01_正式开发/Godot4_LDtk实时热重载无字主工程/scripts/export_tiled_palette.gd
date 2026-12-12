extends SceneTree
## 复用实机的墙面切片、裂纹、釉面和流体节点生成 Tiled 色板。

const WindTrails := preload("res://scripts/wind_trails.gd")
const Grid := preload("res://scripts/room_grid.gd")
const Water := preload("res://scripts/interactive_water.gd")
const CELL := Vector2i(16, 16)

class PaletteWater extends Water:
	func _draw() -> void:
		draw_water_at(0.0)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		printerr("用法：需要渲染窗口，传入墙面 TSJ 路径与输出目录")
		quit(1)
		return
	var sheet: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not sheet is Dictionary or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		printerr("无法读取墙面图集或创建色板目录")
		quit(1)
		return
	var walls := wall_preview(sheet)
	var fluids := await fluid_preview()
	var ok := walls.save_png(args[1].path_join("godot_wall_preview.png")) == OK
	ok = fluids.save_png(args[1].path_join("godot_fluid_preview.png")) == OK and ok
	if ok:
		print("TILED_GODOT_PALETTE_PASS")
	quit(0 if ok else 1)


func wall_preview(sheet: Dictionary) -> Image:
	Grid.index_tiles()
	var atlas := Grid.TILESET.get_source(0) as TileSetAtlasSource
	var source := atlas.texture.get_image()
	source.convert(Image.FORMAT_RGBA8)
	var output := normalized(source)
	var crack := Grid.brittle_overlay_texture().get_image()
	var glaze := Grid.smooth_enamel_texture().get_image()
	var stamp := Rect2i(Vector2i.ZERO, CELL)
	for terrain in sheet.wangsets:
		for tile in terrain.wangtiles:
			var slot := int(tile.tileid)
			var local := Vector2i(slot % int(sheet.columns), slot / int(sheet.columns))
			var mask := 0
			for bit in 8:
				mask |= int(tile.wangid[bit]) << bit
			match terrain.name:
				"脆岩", "封口门牙":
					var basis: Vector2i = Grid.atlas_masks[mask]
					var image := source.get_region(Rect2i(basis * CELL, CELL))
					if terrain.name == "脆岩":
						image.blend_rect(crack, stamp, Vector2i.ZERO)
					output.blit_rect(normalized(image), stamp, local * CELL)
				"不碎光滑硬壁":
					var basis: Vector2i = Grid.atlas_masks[2 * 256 + 255]
					var image := source.get_region(Rect2i(basis * CELL, CELL))
					image.blend_rect(glaze, stamp, Vector2i.ZERO)
					output.blit_rect(normalized(image), stamp, local * CELL)
	return output


func fluid_preview() -> Image:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(12, 3) * CELL
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(viewport)
	var paper := ColorRect.new()
	paper.color = Color("#101c2e")
	paper.size = viewport.size
	paper.z_index = -6
	viewport.add_child(paper)
	var grid := Grid.new()
	viewport.add_child(grid)
	grid.configure({"__identifier": "Terrain", "__cWid": 12, "intGridCsv": [0]})
	grid.configure({"__identifier": "Fluids", "__cWid": 12, "intGridCsv": [
		0,0,0,0,0,0,0,0,0,0,0,0,
		1,1,0,2,2,0,6,6,0,3,4,5,
		1,1,0,2,2,0,6,6,0,0,0,0]})
	for node in grid.fluids.get_children():
		if node is WindTrails:
			node.set_process(false)
			node.reparent(viewport)
	# A fixed surface frame on a neutral background. The room preview keeps its real refraction.
	grid.fluids.hide()
	var water := PaletteWater.new()
	water.setup(grid.water_pools, null)
	viewport.add_child(water)
	water.set_physics_process(false)
	for child in water.get_children():
		if child is ColorRect:
			child.hide()
	for pool in water._pools:
		pool.refract_mat = null
	for frame in 4:
		await RenderingServer.frame_post_draw
	var frame_image := viewport.get_texture().get_image()
	frame_image.convert(Image.FORMAT_RGBA8)
	var image := Image.create_empty(80, 32, false, Image.FORMAT_RGBA8)
	var samples := [Vector2i(0, 1), Vector2i(9, 1), Vector2i(10, 1), Vector2i(11, 1),
		Vector2i(0, 2), Vector2i(3, 1), Vector2i(9, 1), Vector2i(11, 1),
		Vector2i(6, 1), Vector2i(3, 2)]
	for slot in samples.size():
		image.blit_rect(frame_image, Rect2i(samples[slot] * CELL, CELL), Vector2i(slot % 5, slot / 5) * CELL)
	viewport.free()
	return image


func normalized(source: Image) -> Image:
	var result := source.duplicate() as Image
	for y in result.get_height():
		for x in result.get_width():
			if result.get_pixel(x, y).a == 0:
				result.set_pixel(x, y, Color(0, 0, 0, 0))
	return result
