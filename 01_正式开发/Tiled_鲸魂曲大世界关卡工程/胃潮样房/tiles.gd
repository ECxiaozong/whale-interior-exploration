extends RefCounted
## 独立样房的可编辑场景图层。物理地形与流体仍完全由游戏加载器处理。
static func bind(tree: SceneTree, world: String) -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(world))
	var paths := {}
	for entry in doc.maps:
		var path := world.get_base_dir().path_join(entry.fileName)
		var map = JSON.parse_string(FileAccess.get_file_as_string(path))
		for prop in map.properties:
			if prop.name == "id": paths[prop.value] = path
	tree.node_added.connect(func(node: Node):
		if node.get_script() == preload("res://scripts/room_grid.gd"):
			var room := node.get_parent()
			if "level" in room and paths.has(room.level.identifier):
				mount.call_deferred(weakref(node), paths[room.level.identifier])
	)

static func mount(ref_grid: WeakRef, path: String) -> void:
	var grid = ref_grid.get_ref()
	if not is_instance_valid(grid): return
	var map = JSON.parse_string(FileAccess.get_file_as_string(path))
	var animator = null
	if is_instance_valid(grid.midground) and map.layers.any(func(l):return l.name == "中景背景墙" and not l.get("visible",true)):
		grid.midground.hide()
	if map.layers.any(func(l):return l.name == "生理节律"):
		animator = load(path.get_base_dir().path_join("motion.gd")).new()
		animator.prepare(map,grid.get_parent().player)
		grid.add_child(animator)
	for layer in map.layers:
		if layer.get("class", "") != "Scenery" or not layer.get("visible",true): continue
		var tiles = TileSet.new()
		var target = TileMapLayer.new()
		target.name = layer.name
		for p in layer.properties:
			if p.name == "z_index": target.z_index = int(p.value)
			if p.name == "exposure": target.self_modulate = Color(p.value,p.value,p.value,1)
		target.collision_enabled = false
		target.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		target.tile_set = tiles
		for ref in map.tilesets:
			if ref.source.get_file() != str(layer.name)+".scenery.tsj": continue
			if not ref.source.ends_with(".scenery.tsj"): continue
			var srcpath = path.get_base_dir().path_join(ref.source).simplify_path()
			var atlas = JSON.parse_string(FileAccess.get_file_as_string(srcpath))
			var source = TileSetAtlasSource.new()
			var img = Image.load_from_file(srcpath.get_base_dir().path_join(atlas.image))
			source.use_texture_padding = false
			source.texture = ImageTexture.create_from_image(img)
			source.texture_region_size = Vector2i(16,16)
			if animator: animator.register_track(target,atlas)
			var index = tiles.add_source(source)
			for i in layer.data.size():
				var gid := int(layer.data[i])
				var id := (gid & 0x0fffffff) - int(ref.firstgid)
				if id < 0 or id >= int(atlas.tilecount): continue
				var uv := Vector2i(id % int(atlas.columns), id / int(atlas.columns))
				if not source.has_tile(uv): source.create_tile(uv)
				var flips := 0
				if gid & 0x80000000: flips |= TileSetAtlasSource.TRANSFORM_FLIP_H
				if gid & 0x40000000: flips |= TileSetAtlasSource.TRANSFORM_FLIP_V
				if gid & 0x20000000: flips |= TileSetAtlasSource.TRANSFORM_TRANSPOSE
				target.set_cell(Vector2i(i % int(layer.width),i / int(layer.width)),index,uv,flips)
		grid.add_child(target)
