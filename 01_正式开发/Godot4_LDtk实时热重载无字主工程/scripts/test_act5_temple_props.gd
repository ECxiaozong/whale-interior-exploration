extends SceneTree

const Props := preload("res://scripts/room_prop_fx.gd")
const TEMPLATE_DIR := "res://../Tiled_鲸魂曲大世界关卡工程/搭图工具箱/07_摆纯装饰/第五幕神庙套装"
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("ACT5_TEMPLE_PROPS_FAIL ", message)

func check_altar_candles() -> void:
	var frames := Props.Act5TemplePropsFX._art_frames("temple_blood_altar")
	var sheet := Props.Act5TemplePropsFX.ACT5_CANDLE.get_image()
	check(frames.get_frame_count(&"default") == 3, "祭坛双烛三帧")
	for i in 3:
		var altar := frames.get_frame_texture(&"default", i).get_image()
		for side in 2:
			var frame := 1 + (i + side) % 3
			for y in 16:
				for x in 16:
					var pixel := sheet.get_pixel(frame * 16 + x, 16 + y)
					if pixel.a > 0.0 and pixel != altar.get_pixel(2 + side * 28 + x, y):
						check(false, "祭坛烛台未使用完整双面烛")
						return

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	check_altar_candles()
	var game := Node2D.new()
	root.add_child(game)
	var shared := CanvasItemMaterial.new()
	var seen := {}
	var lamps: Array[AnimatedSprite2D] = []
	for filename in DirAccess.get_files_at(ProjectSettings.globalize_path(TEMPLATE_DIR)):
		if filename.get_extension() != "tj":
			continue
		var path := ProjectSettings.globalize_path(TEMPLATE_DIR.path_join(filename))
		var obj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).object
		var key := str(obj.properties[0].value)
		var size := Vector2(obj.width, obj.height)
		check(not seen.has(key), "duplicate " + key)
		seen[key] = true
		var prop := Props.make_decor({"sprite": key}, Vector2.ZERO, size, 5, func(): return shared)
		game.add_child(prop)
		var art := prop.get_node_or_null("Art") as AnimatedSprite2D
		check(art != null, key + " factory dispatch")
		if art == null:
			continue
		var static_prop := key.begins_with("temple_statue_") or key in ["temple_sakura_tree", "temple_spider_lily_tree"]
		var count := art.sprite_frames.get_frame_count(&"default")
		check(count == (1 if static_prop else 3), key + " frame count")
		for i in count:
			var tex := art.sprite_frames.get_frame_texture(&"default", i)
			check(tex is ImageTexture and tex.get_rid().is_valid() and tex.get_size() == size, key + " native pixels")
		if not static_prop:
			lamps.append(art)
			var glow := art.get_node_or_null("Glow") as Sprite2D
			check(glow != null and glow.texture is ImageTexture, key + " halo")
			if glow != null:
				var mat := glow.material as CanvasItemMaterial
				check(mat != null and mat.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED and
					mat.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, key + " glow blending")
	check(seen.size() == 11 and lamps.size() == 3, "template coverage")
	var advanced := {}
	for lamp in lamps:
		lamp.frame_changed.connect(func(): advanced[lamp.get_instance_id()] = true)
	await create_timer(0.6).timeout
	check(advanced.size() == 3, "all three animated props advanced")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0, "orphan_delta=%s" % orphan_delta)
	if not failed:
		print("ACT5_TEMPLE_PROPS_PASS sprites=11 animated=3 orphan_delta=0")
	quit(1 if failed else 0)
