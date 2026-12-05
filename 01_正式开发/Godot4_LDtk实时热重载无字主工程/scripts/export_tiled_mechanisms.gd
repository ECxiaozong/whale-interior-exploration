extends SceneTree
## Export the default pose from the same nodes the room uses.
const Room := preload("res://scripts/ldtk_room.gd")
const GateArt := preload("res://scripts/door_gate_fx.gd")
const EchoStrip := preload("res://scripts/echo_plate_strip.gd")
const WeightLink := preload("res://scripts/weight_link_fx.gd")
const PADDING := 16


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		printerr("需要渲染窗口、机关清单和输出目录")
		quit(1)
		return
	var samples: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not samples is Array or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var room := Room.new()
	viewport.add_child(room)
	room.prop_defs = JSON.parse_string(FileAccess.get_file_as_string(
		"res://assets/environment/props/props_sheet.json")).sprites
	var ok := true
	for index in samples.size():
		var sample: Dictionary = samples[index]
		var body := Vector2i(int(sample.width), int(sample.height))
		viewport.size = body + Vector2i.ONE * (2 * PADDING)
		var fields := []
		for key: String in sample.fields:
			fields.append({"__identifier": key, "__value": sample.fields[key]})
		room.make_entity({"__identifier": sample.kind, "iid": str(index), "width": body.x,
			"height": body.y, "__pivot": [0.5, 0.5], "px": [viewport.size.x * 0.5, viewport.size.y * 0.5],
			"fieldInstances": fields}, Vector2.ZERO)
		var node: Node2D = room.entities[str(index)]
		setup_art(node, sample)
		for child in node.get_children():
			if child is Light2D or child.name == "Glow":
				child.hide()
		room.entities.clear()
		room.by_kind.clear()
		for frame in 2:
			await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		if image == null or not image.get_used_rect().has_area() or image.save_png(args[1].path_join("%d.png" % index)) != OK:
			printerr("无法导出机关贴图 ", sample.kind, " ", sample.variant)
			ok = false
		node.free()
	viewport.free()
	if ok:
		print("TILED_MECHANISM_ART_PASS")
	quit(0 if ok else 1)


func setup_art(node: Node2D, sample: Dictionary) -> void:
	match sample.kind:
		"Gate":
			var gate := GateArt.BoneGateFX.new()
			gate.configure(node.get_meta("size"), sample.variant == "energy")
			node.add_child(gate)
			gate.set_process(false)
		"Plate":
			if sample.fields.show_link:
				var target := StaticBody2D.new()
				target.position = node.position
				target.set_meta("size", Vector2.ZERO)
				var link := WeightLink.new()
				link.name = "WeightLink"
				node.add_child(link)
				link.setup(node, target)
				link._light.hide()
				target.free()
			if sample.fields.accepts_echo:
				var strip := EchoStrip.new()
				strip.setup(node)
				node.add_child(strip)
