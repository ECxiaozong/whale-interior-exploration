extends RefCounted
## Non-colliding Tiled scenery. Scripts never come from the external map.
const Rhythm = preload("res://scripts/gastric_rhythm.gd")

static func mount(grid, data: Dictionary, hero) -> void:
	var map: Dictionary = data.scenery
	var animator = null
	if is_instance_valid(grid.midground) and map.layers.any(func(l):return l.name == "中景背景墙" and not l.get("visible",true)):
		grid.midground.hide()
	if map.layers.any(func(l):return l.name == "生理节律" and l.get("objects",[]).any(
			func(o):return o.get("type",o.get("class","")) == "Squeeze")):
		animator = Rhythm.new()
		animator.prepare(map,hero,data.layerInstances,map.sounds)
		grid.add_child(animator)
	preload("res://scripts/gastric_story_fx.gd").mount(grid, map, hero, animator)
	for layer in map.layers:
		if layer.get("class", "") != "Scenery" or not layer.get("visible",true): continue
		var binding: Dictionary = map.assets[layer.name]
		if binding.has("parts"):
			preload("res://scripts/lung_forest.gd").mount_parts(grid, layer, binding)
			continue
		var tiles = TileSet.new()
		var target = TileMapLayer.new()
		target.name = layer.name
		for p in layer.get("properties",[]):
			if p.name == "z_index": target.z_index = int(p.value)
			if p.name == "exposure": target.self_modulate = Color(p.value,p.value,p.value,1)
		target.collision_enabled = false
		target.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		target.tile_set = tiles
		var atlas: Dictionary = binding.atlas
		var source = TileSetAtlasSource.new()
		var img = Image.load_from_file(binding.image)
		source.use_texture_padding = false
		if img == null:
			target.free()
			continue
		source.texture = ImageTexture.create_from_image(img)
		source.texture_region_size = Vector2i(16,16)
		if animator: animator.register_track(target,atlas,layer)
		var index = tiles.add_source(source)
		# Independent scenery uses the synchronized Tiled frames. Only tagged
		# muscle/rig layers are sequenced by the interactive gastric clock.
		if not animator:
			for track in atlas.get("tiles", []):
				var frames: Array = track.get("animation", [])
				if frames.is_empty(): continue
				var first := int(track.id)
				var columns := int(atlas.columns)
				var start := Vector2i(first % columns, first / columns)
				if start.x + frames.size() > columns or first + frames.size() > int(atlas.tilecount):
					continue
				source.create_tile(start)
				source.set_tile_animation_columns(start, frames.size())
				source.set_tile_animation_frames_count(start, frames.size())
				source.set_tile_animation_speed(start, 1000.0 / maxf(1.0, frames[0].duration))
		for i in layer.data.size():
			var gid := int(layer.data[i])
			var id := (gid & 0x0fffffff) - int(binding.first)
			if id < 0 or id >= int(atlas.tilecount): continue
			var uv := Vector2i(id % int(atlas.columns), id / int(atlas.columns))
			if not source.has_tile(uv): source.create_tile(uv)
			var flips := 0
			if gid & 0x80000000: flips |= TileSetAtlasSource.TRANSFORM_FLIP_H
			if gid & 0x40000000: flips |= TileSetAtlasSource.TRANSFORM_FLIP_V
			if gid & 0x20000000: flips |= TileSetAtlasSource.TRANSFORM_TRANSPOSE
			target.set_cell(Vector2i(i % int(layer.width),i / int(layer.width)),index,uv,flips)
		grid.add_child(target)
		for prop in layer.get("properties", []):
			if prop.name == "lung_forest":
				preload("res://scripts/lung_forest.gd").mount(grid, target, str(prop.value), atlas)
