extends SceneTree
## Export the default pose from the same nodes the room uses.
const Room := preload("res://scripts/ldtk_room.gd")
const GateArt := preload("res://scripts/door_gate_fx.gd")
const EchoStrip := preload("res://scripts/echo_plate_strip.gd")
const WeightLink := preload("res://scripts/weight_link_fx.gd")
const Flora := preload("res://scripts/cavern_flora_layer.gd")
const Decor := preload("res://scripts/cavern_decor.gd")
const PADDING := 96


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
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var room := Room.new()
	viewport.add_child(room)
	room.set_process(false)
	room.prop_defs = JSON.parse_string(FileAccess.get_file_as_string(
		"res://assets/environment/props/props_sheet.json")).sprites
	var ok := true
	for index in samples.size():
		var sample: Dictionary = samples[index]
		var body := Vector2(sample.width, sample.height)
		viewport.size = Vector2i(ceilf(body.x), ceilf(body.y)) + Vector2i.ONE * (2 * PADDING)
		var center := Vector2(PADDING, PADDING) + body * 0.5
		var fields := []
		room.settings = {"act": int(sample.get("act", 1)), "visual_theme": ""}
		if sample.kind == "Act2AcidDrop" and str(sample.variant).begins_with("pipe_"):
			sample.fields.mount_y = center.y + str(sample.variant).trim_prefix("pipe_").to_float()
		for key: String in sample.fields:
			fields.append({"__identifier": key, "__value": sample.fields[key]})
		room.make_entity({"__identifier": sample.kind, "iid": str(index), "width": body.x,
			"height": body.y, "__pivot": [0.5, 0.5], "px": [center.x, center.y],
			"fieldInstances": fields}, Vector2.ZERO)
		var node: Node2D = room.entities[str(index)]
		setup_art(node, sample)
		freeze_art(node)
		room.entities.clear()
		room.by_kind.clear()
		for frame in 2:
			await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		if image == null or not image.get_used_rect().has_area() or save_art(image, args[1].path_join("%d.png" % index)) != OK:
			printerr("无法导出机关贴图 ", sample.kind, " ", sample.variant)
			ok = false
		node.free()
	viewport.free()
	if ok:
		print("TILED_MECHANISM_ART_PASS")
	quit(0 if ok else 1)


func save_art(image: Image, path: String) -> Error:
	# The transparent viewport stores premultiplied RGB. Tiled PNGs use straight alpha.
	image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	for i in range(0, data.size(), 4):
		var alpha := data[i + 3]
		if alpha > 0 and alpha < 255:
			for channel in 3:
				data[i + channel] = mini(255, roundi(data[i + channel] * 255.0 / alpha))
	var straight_alpha := Image.create_from_data(image.get_width(), image.get_height(),
		false, Image.FORMAT_RGBA8, data)
	return straight_alpha.save_png(path)

func freeze_art(node: Node2D) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children():
		if child is Light2D or child.name == "Glow":
			child.hide()
		elif child is AnimatedSprite2D:
			child.pause()
		elif child is Node2D:
			freeze_art(child)


func setup_art(node: Node2D, sample: Dictionary) -> void:
	match sample.kind:
		"ToggleSwitch":
			if sample.variant == "touch":
				# Use the native crystal. The targeting corners and bob move with the wall clock.
				node.self_modulate.a = 0.0
				var crystal := Sprite2D.new()
				crystal.texture = node._switch_tex(0)
				node.add_child(crystal)
		"DecorProp":
			if sample.fields.sprite == "tendril_veil":
				var flora := Flora.new()
				flora.preview_time = 0.0
				var size := Vector2(sample.width, sample.height)
				var bounds: Array[Rect2] = [Rect2(-size * 0.5, size)]
				flora.configure(0, 0, PackedInt32Array(), Vector2.ZERO,
					Decor.ACT_PALETTES[int(sample.act)], null, [], [], [], bounds)
				node.add_child(flora)
		"EchoMimic":
			# Stamp the visible pose even when the room starts with the shy mimic hidden.
			node.preview_time = 0.0
			node._shy_alpha = 1.0
			node._sprite.modulate.a = 0.9
		"KeyChest":
			node._halo.hide()
		"Gate":
			var gate := GateArt.BoneGateFX.new()
			var mode: String = {"timed": GateArt.GateMode.TIMED, "shortcut": GateArt.GateMode.SHORTCUT}.get(sample.variant, GateArt.GateMode.AUTO)
			gate.configure(node.get_meta("size"), sample.variant in ["energy", "timed"], "", mode)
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
