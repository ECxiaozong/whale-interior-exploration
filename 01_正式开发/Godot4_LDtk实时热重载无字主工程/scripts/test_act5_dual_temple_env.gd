extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("ACT5_DUAL_TEMPLE_FAIL ", detail)

func inspect_temple(room, axis: int) -> void:
	var temple := room.get_node_or_null("Act5TempleBackdropFX") as Node2D
	check(temple != null and not room.backdrop.visible, "temple replaces cavern")
	if temple == null:
		return
	check(temple.position == Vector2.ZERO and temple.z_index == -12 and temple._axis == axis, "room-local axis")
	check(temple.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED and temple.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "unlit pixel sampling")
	var bg_up: Image = temple.BG_UPPER.get_image()
	var bg_lo: Image = temple.BG_LOWER.get_image()
	check(bg_up != null and bg_up.get_size() == Vector2i(512, 144), "upper sanctuary backdrop 512x144")
	check(bg_lo != null and bg_lo.get_size() == Vector2i(512, 144), "lower cthulhu backdrop 512x144")
	var grid = room.grid
	var surface := room.brain_mirror.get_node_or_null("MirrorSurface") as ColorRect
	check(surface != null and surface.material is ShaderMaterial, "镜轴水光已挂载")
	if surface != null and surface.material is ShaderMaterial:
		check(surface.position == Vector2(0, axis - 8) and surface.size == Vector2(room.level.pxWid, 28), "水光对齐本房镜轴")
		check(surface.z_index < 0 and surface.mouse_filter == Control.MOUSE_FILTER_IGNORE, "镜桥绘制在水光上方，水面不接管输入")
		check(surface.material.get_shader_parameter("terrain_cells") == grid._aero_cells, "水光与墙面共用动态地形蒙版")
	var front := grid.terrain.material as ShaderMaterial
	check(front != null and front.get_shader_parameter("terrain_cells") == grid._aero_cells, "cell mask bound")
	if front != null:
		check(front.get_shader_parameter("cell_origin") == grid.terrain.global_position, "cell origin bound")
		check(is_equal_approx(front.get_shader_parameter("mirror_px"), float(axis) - grid.terrain.position.y), "foreground axis")
		check(front.get_shader_parameter("upper_sheet") == grid.UPPER_SHEET and front.get_shader_parameter("lower_sheet") == grid.LOWER_SHEET, "material sheets bound")
		for layer in [grid.terrain_arch, grid.fake_walls]:
			if layer != null:
				check(layer.material == front, "foreground tile material")
		for hidden_layer in [grid.trim_layer, grid.midground]:
			check(hidden_layer == null or not hidden_layer.visible, "legacy dressing hidden in temple")
		for body in grid.get_children():
			for part in ["OneWayPlank", "BrittleCrack"]:
				if body.has_node(part):
					check(body.get_node(part).material == null, part + " clean tint in temple")
	check(grid._cavern_core == null or not grid._cavern_core.visible, "cavern core blobs disabled in temple")
	var decor = room.cavern_decor
	check(decor._arch_layer == null and decor._neon_layer == null and decor.ecology_layer() == null and decor.canopy_layer() == null and decor.waterfall_count() == 0, "cavern overlays filtered")
	check(decor.flora_layer() != null, "flora retained")
	check(room.atmosphere._ambient.color.is_equal_approx(Color(0.90, 0.87, 0.84)) and is_equal_approx(room.atmosphere._hero_light.energy, 0.22), "sanctuary ambient after processing")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	var game = MAIN.instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://" + FORMAL)
	root.add_child(game)
	game.watcher.set_process(false)
	var inspected := 0
	for id in game.rooms:
		if not str(id).begins_with("A5_") or id == "A5_01":
			continue
		game.enter(id)
		var axis: int = int(game.room.mirror_y_px())
		if id in ["A5_24", "A5_25"]:
			var side := "upper" if id == "A5_24" else "lower"
			var backdrop = game.room.get_node_or_null("Act5TempleBackdropFX")
			check(axis < 0 and backdrop != null and backdrop._realm == side and not game.room.backdrop.visible,
				"单界画廊使用对应神殿背景 " + id)
			check(not game.room.grid.midground.visible and not game.room.grid.trim_layer.visible,
				"单界画廊隐藏普通洞腔中景与修饰 " + id)
			continue
		if axis <= 0:
			continue
		inspected += 1
		await process_frame
		await process_frame
		inspect_temple(game.room, axis)
		if id in ["A5_17", "A5_22"]:
			check(axis == (176 if id == "A5_17" else 144), "formal axis " + id)
	check(inspected >= 12, "正式镜像神殿覆盖 " + str(inspected))
	if game.rooms.has("A5_01"):
		game.enter("A5_01")
		check(game.room.mirror_y_px() <= 0 and game.room.backdrop.visible and not game.room.has_node("Act5TempleBackdropFX"), "non-mirror Act 5 backdrop")
		check(game.room.cavern_decor._neon_layer != null and game.room.grid.terrain.material.get_shader_parameter("seam") == Color("#0c091c"), "non-mirror Act 5 palette and rim")
	game.free()
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0, "orphan_delta=%s" % orphan_delta)
	if failures == 0:
		print("ACT5_DUAL_TEMPLE_PASS orphan_delta=0")
	quit(1 if failures else 0)
