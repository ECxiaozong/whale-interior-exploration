extends SceneTree
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const MAIN := preload("res://scenes/main.tscn")
var game
var failures: Array[String] = []
var temp := ""
var external_dir := ""
var external_paths: Array[String] = []
var hero
var freeze_edits := false
var commit_msec := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		printerr("CHECK FAILED — ",message)

func run() -> void:
	var source := Loader.path_for_session()
	var bytes := FileAccess.get_file_as_bytes(source)
	var levels := Loader.parse_world(bytes, source)
	check(not levels.is_empty(),"parse selected LDtk: "+source)
	if levels.is_empty():
		await finish()
		return
	temp = ProjectSettings.globalize_path("res://.godot/ldtk_probe_%d.ldtk" % OS.get_process_id())
	# Make an independent inline copy even when the selected source is external.
	var doc: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	doc.externalLevels = false
	doc.levels = levels.values()
	for level in doc.levels:
		level.externalRelPath = null
	bytes = JSON.stringify(doc).to_utf8_buffer()
	write_bytes(bytes)
	game = MAIN.instantiate()
	game.source_path = temp
	root.add_child(game)
	current_scene = game
	hero = game.player
	check(game.rooms.size() == levels.size(),"all selected rooms available")
	for id in levels:
		game.enter(id)
		var room = game.room
		var entity_count := 0
		for layer in levels[id].layerInstances:
			if layer.__identifier == "Entities":
				entity_count = layer.entityInstances.size()
			elif layer.__identifier == "Terrain":
				var occupied: int = layer.intGridCsv.size() - PackedInt32Array(layer.intGridCsv).count(0)
				check(room.grid.terrain.get_used_cells().size() == occupied, "terrain cells "+str(id))
		check(room.entities.size() == entity_count, "entities "+str(id))
		check(no_text(game), "visible text in "+str(id))
	if failures.is_empty():
		print("WORDLESS_HUD_PASS")
	game.watcher.world_ready.connect(on_rebuild)
	await hot_reload(bytes, false)
	await hot_reload(bytes, true)
	await mechanics()
	await finish()

func write_bytes(data: PackedByteArray, path := "") -> void:
	var file := FileAccess.open(temp if path.is_empty() else path,FileAccess.WRITE)
	if file == null:
		check(false,"create writable test copy")
		return
	file.store_buffer(data)
	file.close()

func no_text(node: Node) -> bool:
	if node is Label or node is RichTextLabel:
		if node.is_visible_in_tree() and not node.text.is_empty():
			return false
	for child in node.get_children():
		if not no_text(child):
			return false
	return true

func layer_named(level: Dictionary, name_: String) -> Dictionary:
	for layer in level.layerInstances:
		if layer.__identifier == name_:
			return layer
	return {}

func freeze_room() -> void:
	hero.set_physics_process(false)
	game.room.set_physics_process(false)

func on_rebuild(_rooms: Dictionary) -> void:
	if freeze_edits:
		commit_msec = Time.get_ticks_msec()
		freeze_room()

func wait_for_revision(previous: int) -> bool:
	var end := Time.get_ticks_msec()+2500
	while game.revision == previous and Time.get_ticks_msec() < end:
		await process_frame
	return game.revision > previous

func hot_reload(original: PackedByteArray, external: bool) -> void:
	var before := failures.size()
	var doc: Dictionary = JSON.parse_string(original.get_string_from_utf8())
	var fruit := {}
	var level := {}
	var candidates: Array = doc.levels.duplicate()
	for candidate in doc.levels:
		if candidate.identifier == "R02":
			candidates.push_front(candidate)
			break
	for candidate in candidates:
		for entity in layer_named(candidate,"Entities").entityInstances:
			if entity.__identifier == "Orange":
				fruit = entity
				level = candidate
				break
		if not fruit.is_empty():
			break
	check(not fruit.is_empty(),"selected world has an Orange for the live edit")
	if fruit.is_empty():
		return
	var target := temp
	var edited_doc := doc
	var root_bytes := PackedByteArray()
	var root_stamp := 0
	if external:
		external_dir = temp.get_basename()
		if DirAccess.make_dir_recursive_absolute(external_dir) != OK:
			check(false, "create external room directory")
			return
		doc.externalLevels = true
		var stubs := []
		for full in doc.levels:
			var filename := str(full.identifier).validate_filename() + ".ldtkl"
			var path := external_dir.path_join(filename)
			write_bytes(JSON.stringify(full).to_utf8_buffer(), path)
			external_paths.append(path)
			var stub: Dictionary = full.duplicate(false)
			stub.externalRelPath = external_dir.get_file().path_join(filename)
			stub.layerInstances = null
			# Stale index metadata must give way to the room's saved values.
			stub.pxWid = 1
			stub.pxHei = 1
			stub.fieldInstances = []
			stubs.append(stub)
			if full.identifier == level.identifier:
				target = path
		doc.levels = stubs
		root_bytes = JSON.stringify(doc).to_utf8_buffer()
		write_bytes(root_bytes)
		root_stamp = FileAccess.get_modified_time(temp)
		game.watcher.refresh(true)
		edited_doc = level
	game.enter(level.identifier)
	freeze_edits = true
	freeze_room()
	var initial_player: int = hero.get_instance_id()
	hero.half_hearts = 3
	hero.octopus_unlocked = true
	var spawn: Vector2 = hero.position
	for displacement in [Vector2(16, 0), Vector2(-16, 0), Vector2(0, -16), Vector2(32, 0)]:
		var checkpoint: Vector2 = spawn + displacement
		if game.room.clear_at(checkpoint, hero.body_rect().size) and not game.room.grid.acid_at(checkpoint):
			hero.position = checkpoint
			hero.last_safe = checkpoint
			break
	check(hero.position != spawn, "exercise a safe position away from the spawn")
	var feet: Vector2 = hero.position
	var last_safe: Vector2 = hero.last_safe
	var fruit_pos: Vector2 = game.room.entities[fruit.iid].position
	var old: int = game.revision
	var old_room: int = game.room.get_instance_id()
	write_bytes('{"layerInstances":['.to_utf8_buffer(), target)
	await create_timer(0.55).timeout
	check(game.revision == old and game.room.get_instance_id() == old_room,"partial write keeps live room")
	var ground := layer_named(level,"Terrain")
	var index: int = PackedInt32Array(ground.intGridCsv).find(0)
	var width := int(ground.__cWid)
	var cell := Vector2i(index%width, floori(float(index)/width))
	var underfoot: Vector2i = game.room.grid.terrain.local_to_map(game.room.grid.terrain.to_local(hero.body_rect().get_center()))
	if cell == underfoot:
		index = PackedInt32Array(ground.intGridCsv).find(0,index+1)
		cell = Vector2i(index%width,floori(float(index)/width))
	ground.intGridCsv[index] = 2
	fruit.px[0] += 5
	var edited := JSON.stringify(edited_doc).to_utf8_buffer()
	# Leave enough of the filesystem second for both commits, then verify the timestamps.
	while fmod(Time.get_unix_time_from_system(), 1.0) > 0.35:
		await process_frame
	write_bytes(edited, target)
	var first_stamp := FileAccess.get_modified_time(target)
	var saved := Time.get_ticks_msec()
	check(await wait_for_revision(old),"automatic file watcher receives a valid save")
	var latency := commit_msec-saved
	print("%s live save to committed room: %d ms" % [target.get_file(), latency])
	check(latency >= 0 and latency <= 300,"live edit reaches scene within 300 ms")
	check(game.room.get_instance_id() == old_room,"room root remains in place")
	check(game.room.grid.terrain.get_cell_source_id(cell) == 0,"new terrain cell appears")
	var brittle := false
	for body in game.room.grid.get_children():
		if body.is_in_group("brittle_rock") and body.get_meta("cell") == cell:
			brittle = true
	check(brittle,"new brittle collider appears")
	check(game.room.entities[fruit.iid].position == fruit_pos+Vector2(5,0),"orange moved in world")
	check(hero.position.is_equal_approx(feet),"safe position survives live edit")
	check(hero.last_safe == last_safe, "safe checkpoint survives live edit")
	check(hero.get_instance_id() == initial_player and hero.half_hearts == 3 and hero.octopus_unlocked,"live player health and unlocks survive")
	old = game.revision
	# Same-length edits can share the filesystem's whole-second timestamp.
	var previous_fruit: Vector2 = game.room.entities[fruit.iid].position
	var offset := -1 if int(fruit.px[0]) % 10 == 9 else 1
	fruit.px[0] += offset
	var same_length := JSON.stringify(edited_doc).to_utf8_buffer()
	check(same_length.size() == edited.size(),"equal-length LDtk edit")
	write_bytes(same_length, target)
	saved = Time.get_ticks_msec()
	check(FileAccess.get_modified_time(target) == first_stamp, "same-second save")
	check(await wait_for_revision(old),"watcher detects equal-length edit")
	latency = commit_msec - saved
	print("%s equal-length save to committed room: %d ms" % [target.get_file(), latency])
	check(latency >= 0 and latency <= 300, "equal-length edit reaches scene within 300 ms")
	check(game.room.entities[fruit.iid].position == previous_fruit+Vector2(offset,0),"second orange edit committed")
	old = game.revision
	var under_index := underfoot.x+underfoot.y*width
	check(under_index >= 0 and under_index < ground.intGridCsv.size(),"player hull in level")
	if under_index >= 0 and under_index < ground.intGridCsv.size():
		ground.intGridCsv[under_index] = 1
		write_bytes(JSON.stringify(edited_doc).to_utf8_buffer(), target)
		# Drive the actual F2 input route, separately from the automatic save above.
		var event := InputEventAction.new()
		event.action = &"reload_room"
		event.pressed = true
		game._input(event)
		check(game.revision > old,"manual reload")
		check(hero.position == game.room.safe_spawn(game.entry) and hero.position != feet,"new wall snaps player to clear spawn")
		check(game.room.clear_at(hero.position,hero.body_rect().size),"post-edit hull clear")
	if external:
		check(FileAccess.get_modified_time(temp) == root_stamp, "root timestamp unchanged")
		check(FileAccess.get_file_as_bytes(temp) == root_bytes, "root index unchanged across room saves")
	check(no_text(game), "live edits keep the HUD wordless")
	if failures.size() == before:
		print("LDTK_EXTERNAL_HOT_RELOAD_PASS" if external else "LDTK_HOT_RELOAD_PASS")
	freeze_edits = false

# Use a deterministic LDtk copy for physics: designers may freely reshape all real rooms.
func lab_level() -> Dictionary:
	var sample: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Loader.SAMPLE))
	var level: Dictionary = sample.levels[0]
	var ground := layer_named(level,"Terrain")
	var fluid := layer_named(level,"Fluids")
	var ents := layer_named(level,"Entities")
	var templates := {}
	for l in sample.levels:
		for ent in layer_named(l,"Entities").entityInstances:
			templates[ent.__identifier] = ent
	ground.intGridCsv.fill(0)
	fluid.intGridCsv.fill(0)
	var w := int(ground.__cWid)
	for x in w:
		ground.intGridCsv[10*w+x] = 1
	for j in 4:
		for y in range(5,9):
			ground.intGridCsv[y*w+6+4*j] = [1,3,2,4][j]
	for y in range(6,10):
		for x in range(2,5):
			fluid.intGridCsv[y*w+x] = 2
	ents.entityInstances = []
	for item in [["Spawn",24,160],["HeavyAnchor",312,160],["Spirit",344,160],["WhaleGhostTrigger",376,160]]:
		var ent: Dictionary = templates[item[0]].duplicate(true)
		ent.px = [item[1],item[2]]
		ent.__pivot = [0.5,1.0]
		for f in ent.fieldInstances:
			if f.__identifier == "is_mirror_reveal":
				f.__value = true
			if f.__identifier == "is_final":
				f.__value = false
		ents.entityInstances.append(ent)
	sample.levels = [level]
	return sample

func physics_ticks(count: int) -> void:
	for i in count:
		await physics_frame

func mechanics() -> void:
	write_bytes(JSON.stringify(lab_level()).to_utf8_buffer())
	game.watcher.refresh(true)
	var room = game.room
	room.set_physics_process(false)
	hero.set_physics_process(true)
	hero._respawn_at(Vector2(240,160))
	await physics_ticks(5)
	check(Engine.physics_ticks_per_second == 60 and hero.is_on_floor(),"60 Hz and floor collision")
	Input.action_press("wr_right")
	await physics_ticks(5)
	Input.action_release("wr_right")
	check(is_equal_approx(hero.velocity.x,float(hero.cfg.movement.walk_speed)*16),"calibrated grounded speed")
	check(hero.position.x > 240,"controller moves the body")
	hero._jump_requested = true
	await physics_ticks(2)
	check(hero.velocity.y < 0,"jump leaves floor")
	hero.set_physics_process(false)
	hero.shrimp_unlocked = true
	hero.octopus_unlocked = true
	for i in 4:
		var x := 6+4*i
		hero._respawn_at(Vector2(x*16-8,128))
		hero._hat = true
		hero._update_grip()
		check((hero.last_cling != Vector2.ZERO) == (i in [0,1]),"octopus material "+str(i))
		var fired: bool = hero._fire(Vector2.RIGHT,false,1.0/60.0)
		check(fired == (i in [0,2]),"shrimp material "+str(i))
		if fired:
			check(hero._pulse_vx < 0,"opposing recoil impulse")
		if i == 2:
			check(room.grid.terrain.get_cell_source_id(Vector2i(x,7)) == -1,"brittle collision shatters tile")
	hero._respawn_at(Vector2(56,150))
	hero.puffer_unlocked = true
	hero._try_toggle()
	var water: Area2D = hero._water_at_feet()
	check(hero.inflated and water != null,"puffer in painted acid volume")
	hero.half_hearts = 6
	if water:
		hero._move_player(0,0,false,water,1.0/60.0)
		hero._process_areas()
		check(hero.velocity.y < 0 and hero.half_hearts == 6,"buoyancy and acid immunity")
		hero._set_size(false)
		hero._invulnerable = 0.0
		hero._process_areas()
		check(hero.half_hearts == 4,"unprotected acid damage")
	hero._respawn_at(Vector2(296,160))
	hero._hat = true
	hero._update_grip()
	var anchor = room.by_kind.HeavyAnchor[0]
	check(hero._grip == anchor and anchor.visible,"octopus grips heavy anchor")
	hero._fire(Vector2.RIGHT,false,1.0/60.0)
	check(not anchor.visible and anchor.collision_layer == 0,"combined recoil releases heavy anchor")
	var spirit = room.by_kind.Spirit[0]
	hero._respawn_at(spirit.position+Vector2.DOWN*8)
	await physics_ticks(3)
	room._physics_process(0.0)
	var art: AnimatedSprite2D = spirit.get_node("Spirit")
	check(room.revealed and art.animation == &"skeleton_reveal","spirit mirror reveal")
	await create_timer(0.75).timeout
	check(art.animation == &"skeleton_idle","revealed skeleton settles")
	room.start_chase(room.by_kind.WhaleGhostTrigger[0])
	var ghost = room.ghost
	ghost.set_physics_process(false)
	ghost.position = Vector2(240,100)
	ghost.drifting_y = 100.0
	hero.half_hearts = 6
	hero._invulnerable = 0.0
	hero.position = ghost.segments[2].global_position+Vector2(0,8)
	ghost._physics_process(0.0)
	var rib: Sprite2D = ghost.segments[2]
	check(rib.get_rect().has_point(rib.to_local(hero.body_rect().get_center())), "player overlaps rib segment")
	check(hero.half_hearts == 6 and not ghost.touching_head,"ghost body contact is harmless")
	hero.position = ghost.head_rect().get_center()+Vector2(0,8)
	ghost._physics_process(0.0)
	check(hero.half_hearts == 4 and ghost.touching_head,"only ghost head damages")

func finish() -> void:
	if is_instance_valid(game):
		game.watcher.set_process(false)
		game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.15,true,false,true).timeout
	for path in external_paths:
		DirAccess.remove_absolute(path)
	if not external_dir.is_empty():
		DirAccess.remove_absolute(external_dir)
	if not temp.is_empty() and FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	if failures.is_empty():
		print("GODOT_LDTK_WORDLESS_PASS")
	quit(0 if failures.is_empty() else 1)
