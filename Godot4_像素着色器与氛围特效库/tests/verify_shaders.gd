extends SceneTree

const SCENE := preload("res://scenes/shader_gallery.tscn")
const CATALOG := "res://scenes/catalog.json"
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)

func verify_material(path: String) -> void:
	var shader := ResourceLoader.load(path) as Shader
	check(shader != null, "Cannot load " + path)
	if shader == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	# Accessing the RID and reflected fields requests compilation on the active backend.
	check(mat.get_rid().is_valid(), "Invalid material RID: " + path)
	var reflected := {}
	for field in shader.get_shader_uniform_list():
		var name := String(field.name)
		var value: Variant
		match field.type:
			TYPE_FLOAT: value = 0.375
			TYPE_INT: value = 2
			TYPE_VECTOR2: value = Vector2(-0.5, 0.75)
			_:
				check(false, "Unexpected reflected field: " + name)
				continue
		mat.set_shader_parameter(name, value)
		check(mat.get_shader_parameter(name) == value, "Round-trip failed: " + path + " / " + name)
		reflected[name] = true
	var declarations := RegEx.new()
	declarations.compile("(?m)^uniform\\s+\\w+\\s+(\\w+)")
	var expected := declarations.search_all(shader.code)
	check(not expected.is_empty() and expected.size() == reflected.size(), "Uniform count: " + path)
	for decl in expected:
		check(reflected.has(decl.get_string(1)), "Missing uniform: " + decl.get_string(1))

func press(gallery: Node, key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key as Key
	event.pressed = true
	gallery.call("_input", event)

func exercise() -> void:
	var gallery = SCENE.instantiate()
	root.add_child(gallery)
	gallery.set_physics_process(false)
	var plates: Array = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	check(plates.size() == 8, "Expected eight plates")
	for i in plates.size():
		verify_material(plates[i].shader)
		press(gallery, KEY_1 + i)
		check(gallery.index == i, "Number key failed")
		await process_frame
		var slider: HSlider = gallery.get_node("Amount")
		slider.value = 0.5
		check(not gallery.active_materials.is_empty(), "Scene has no material")
		for mat: ShaderMaterial in gallery.active_materials:
			check(mat.shader.resource_path == plates[i].shader, "Wrong live shader")
			check(mat.get_shader_parameter(plates[i].control) == 0.5, "Slider failed")
		if i == 2:
			press(gallery, KEY_W)
			check(gallery.active_materials[0].get_shader_parameter("wind") == Vector2.UP, "Wind rotation")
		if i == 4:
			press(gallery, KEY_R)
			check(gallery.active_materials[0].get_shader_parameter("reveal") == 1.0, "Reveal trigger")
			gallery._physics_process(0.25)
			check(gallery.active_materials[0].get_shader_parameter("reveal") == 0.0, "Reveal decay")
		if i == 5:
			var heads := 0
			for mat: ShaderMaterial in gallery.active_materials:
				heads += int(mat.get_shader_parameter("head_mask"))
			check(heads == 1 and gallery.active_materials.size() > 1, "Boss material roles")
		if i == 6:
			for key: int in [KEY_F, KEY_C, KEY_H]:
				var mode: int = {KEY_F: 1, KEY_C: 2, KEY_H: 3}[key]
				press(gallery, key)
				var frozen: float = gallery.clock_seconds
				check(gallery.pending_flash == mode, "Flash trigger")
				gallery._physics_process(1.0 / 60.0)
				check(gallery.hero.get_shader_parameter("flash_mode") == mode, "First hit tick")
				gallery._physics_process(1.0 / 60.0)
				check(gallery.hero.get_shader_parameter("flash_mode") == mode, "Second hit tick")
				check(is_equal_approx(frozen, gallery.clock_seconds), "Hitstop clock")
				gallery._physics_process(1.0 / 60.0)
				check(gallery.hero.get_shader_parameter("flash_mode") == 0, "Flash release")
	press(gallery, KEY_RIGHT)
	check(gallery.index == 0, "Wrap right")
	press(gallery, KEY_LEFT)
	check(gallery.index == 7, "Wrap left")
	press(gallery, KEY_SPACE)
	check(not gallery.split and not gallery.get_node("Original").visible, "Full frame")
	press(gallery, KEY_SPACE)
	check(gallery.split and gallery.get_node("Original").visible, "Split view")
	gallery.queue_free()
	await process_frame
	await process_frame

func _run() -> void:
	var version := Engine.get_version_info()
	check(version.major == 4 and version.minor == 4 and version.patch == 1, "Expected Godot 4.4.1")
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await exercise()
	check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes, "Scene nodes leaked")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphans, "Orphan nodes leaked")
	if failures == 0:
		print("GODOT_SHADERS_PASS")
	quit(0 if failures == 0 else 1)
