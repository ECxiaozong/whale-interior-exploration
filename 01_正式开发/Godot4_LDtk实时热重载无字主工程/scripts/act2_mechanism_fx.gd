extends RefCounted

const Grid := preload("res://scripts/room_grid.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const EXTRA_PROPS := preload("res://assets/environment/props/extra_props_decor_sheet.png")
const PHASE_COLORS := {"orange": Color("#c99567"), "cyan": Color("#77bcb5"), "violet": Color("#ae91ca"), "red": Color("#c68189")}

static func wall_texture() -> ImageTexture:
	var atlas := Grid.TILESET.get_source(0) as TileSetAtlasSource
	return ImageTexture.create_from_image(atlas.texture.get_image().get_region(Rect2i(0, 0, 16, 16)))

static func attach(node: Node2D, kind: String, f: Dictionary, size: Vector2, pos: Vector2, iid: String, wall: Texture2D) -> void:
	if kind in ["Act2Solid", "Act2AcidPool", "Act2PhaseBlock", "Act2Platform", "Act2Control"]:
		var art := Polygon2D.new()
		art.name = "MechanismArt"
		var half := size / 2
		art.polygon = PackedVector2Array([Vector2(-half.x,-half.y),Vector2(half.x,-half.y),half,Vector2(-half.x,half.y)])
		art.color = Color("#4b3442") if kind == "Act2Solid" else Color("#91b95c") if kind == "Act2AcidPool" else PHASE_COLORS.get(f.channel, Color("#c39b70"))
		if kind == "Act2Solid":
			if wall != null:
				art.texture = wall
				art.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				art.uv = PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])
				art.color = Color("#a9bdad")
			art.visible = f.get("show_art", true)
			var edge := Line2D.new()
			edge.points = PackedVector2Array([Vector2(-half.x,-half.y), Vector2(half.x,-half.y)])
			edge.width = 1.0
			edge.default_color = Color("#a87e83")
			edge.visible = f.get("show_art", true)
			node.add_child(edge)
		node.add_child(art)
	elif kind == "Act2AcidDrop":
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var nozzle := Sprite2D.new()
		nozzle.name = "Nozzle"
		nozzle.texture = EXTRA_PROPS
		nozzle.region_enabled = true
		nozzle.region_rect = Rect2(0, 16, 16, 16)
		nozzle.position = Vector2(0, -1)
		nozzle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		nozzle.material = unshaded
		nozzle.modulate = Color("#c8f66c")
		node.add_child(nozzle)
		var nozzle_halo := Sprite2D.new()
		nozzle_halo.name = "NozzleHalo"
		nozzle_halo.texture = Atmosphere.light_texture()
		nozzle_halo.scale = Vector2(0.24, 0.24)
		nozzle_halo.position = Vector2(0, 2)
		nozzle_halo.material = add_mat
		nozzle_halo.modulate = Color(0.62, 1.0, 0.22, 0.26)
		node.add_child(nozzle_halo)
		if f.has("mount_y"):
			var pipe := Line2D.new()
			pipe.points = PackedVector2Array([Vector2(0, float(f.mount_y)-pos.y),Vector2(0,-5)])
			pipe.width = 2
			pipe.default_color = Color("#9f9262")
			node.add_child(pipe)
		var drop := Polygon2D.new()
		drop.name = "Drop"
		drop.polygon = PackedVector2Array()
		drop.color = Color.TRANSPARENT
		var drop_halo := Sprite2D.new()
		drop_halo.texture = Atmosphere.light_texture()
		drop_halo.scale = Vector2(0.26, 0.26)
		drop_halo.material = add_mat
		drop_halo.modulate = Color(0.74, 1.0, 0.24, 0.42)
		drop.add_child(drop_halo)
		var drop_art := Sprite2D.new()
		drop_art.texture = EXTRA_PROPS
		drop_art.region_enabled = true
		drop_art.region_rect = Rect2(16, 16, 16, 16)
		drop_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		drop_art.material = unshaded
		drop_art.modulate = Color("#e8ff64")
		drop.add_child(drop_art)
		node.add_child(drop)
		node.set_meta("offset", float(int(iid) % 5) * 0.47)
		node.set_meta("cycle", -1)
		node.set_meta("landed", false)
	elif kind == "Act2PhaseLever":
		var arm := Line2D.new()
		arm.name = "Arm"
		arm.points = PackedVector2Array([Vector2(0,5),Vector2(-5,-6)])
		arm.width = 2
		arm.default_color = PHASE_COLORS.get(f.channel, Color.WHITE)
		node.add_child(arm)
