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
	var levels := Loader.parse_world_from_path(source)
	check(not levels.is_empty(),"parse selected world: "+source)
	if levels.is_empty():
		await finish()
		return
	temp = ProjectSettings.globalize_path("res://.godot/ldtk_probe_%d.ldtk" % OS.get_process_id())
	game = MAIN.instantiate()
	game.source_path = source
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
				var csv := PackedInt32Array(layer.intGridCsv)
				var occupied: int = csv.size() - csv.count(0) - csv.count(5) - csv.count(8)
				check(room.grid.terrain.get_used_cells().size() == occupied, "terrain cells "+str(id))
		check(room.entities.size() == entity_count, "entities "+str(id))
		check(no_text(game), "visible text in "+str(id))
	if failures.is_empty():
		print("WORDLESS_HUD_PASS")
	game.watcher.world_ready.connect(on_rebuild)
	# Exercise the LDtk save formats even when the selected world is Tiled.
	var ldtk_source := source
	if source.get_extension().to_lower() == "world":
		ldtk_source = ProjectSettings.globalize_path("res://").path_join(Loader.SIBLING).simplify_path()
		if not FileAccess.file_exists(ldtk_source):
			ldtk_source = Loader.SAMPLE
	var doc := Loader.parse_object(FileAccess.get_file_as_bytes(ldtk_source))
	doc.levels = Loader.parse_world_from_path(ldtk_source).values()
	doc.externalLevels = false
	for level in doc.levels:
		level.externalRelPath = null
	var bytes := JSON.stringify(doc).to_utf8_buffer()
	write_bytes(bytes)
	game.watcher.watch(temp)
	await hot_reload(bytes, false)
	await hot_reload(bytes, true)
	await mechanics()
	await tiled_hot_reload()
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
		check(fired == (i == 0),"shrimp material "+str(i))
		if fired:
			check(hero._pulse_vx < 0,"opposing recoil impulse")
		if i == 2:
			check(not hero.air_shot_ready and hero._pulse_left == 0, "airborne shattering consumes the shot without recoil")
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

func tiled_property(key: String, property_type: String, value: Variant) -> Dictionary:
	return {"name": key, "type": property_type, "value": value}

func write_json(path: String, doc: Dictionary) -> void:
	write_bytes(JSON.stringify(doc).to_utf8_buffer(), path)

func tiled_door(rect: Rect2i, direction: String, target: String, spawn_id: String, id: int = 6) -> Dictionary:
	return {"id": id, "type": "ExitDoor", "x": rect.position.x, "y": rect.position.y, "width": rect.size.x, "height": rect.size.y,
		"properties": [tiled_property("direction", "string", direction), tiled_property("target_room", "string", target),
		tiled_property("target_spawn", "string", spawn_id)]}

func tiled_hot_reload() -> void:
	var before := failures.size()
	var dir := temp.get_basename() + "_tiled"
	var maps := dir.path_join("rooms")
	var sets := dir.path_join("tilesets")
	if DirAccess.make_dir_recursive_absolute(maps) != OK or DirAccess.make_dir_recursive_absolute(sets) != OK:
		check(false, "create Tiled fixture directories")
		return
	var world_path := dir.path_join("鲸魂曲.world")
	var r01 := maps.path_join("R01.tmj")
	var r02 := maps.path_join("R02.tmj")
	var walls := sets.path_join("地形.tsj")
	var water := sets.path_join("水流.tsj")
	var icons := sets.path_join("icons.tsj")
	var atlas := sets.path_join("atlas.tsj")
	external_paths.append_array([world_path, r01, r02, walls, water, icons, atlas, maps, sets, dir])
	var wall_kind := tiled_property("terrain_kind", "int", 2)
	var wall_set := {"tiles": [{"id": 4, "properties": [wall_kind]}]}
	write_json(walls, wall_set)
	write_json(water, {"tiles": [{"id": 2, "properties": [tiled_property("fluid_kind", "int", 6)]}]})
	write_json(icons, {"columns": 0, "tiles": [{"id": 3, "image": "orange.png", "imagewidth": 16, "imageheight": 16}]})
	write_json(atlas, {"columns": 4, "tilecount": 4, "tilewidth": 16, "tileheight": 16, "image": "decor.png"})
	var cells := []
	cells.resize(20*12)
	cells.fill(0)
	var terrain := {"type": "tilelayer", "name": "地形墙体", "data": cells}
	var fluid := {"type": "tilelayer", "class": "Fluids", "name": "流体与风道", "data": cells.duplicate()}
	for x in 20:
		terrain.data[10*20+x] = 15
	for y in range(1, 8):
		terrain.data[y*20] = 15
		terrain.data[y*20+19] = 15
	fluid.data[25] = 33
	var orange := {"id": 2, "type": "Orange", "name": "橙子", "x": 96, "y": 80, "width": 16, "height": 16,
		"properties": [tiled_property("orange_id", "string", "探针")]}
	var objects := [{"id": 1, "type": "Spawn", "x": 48, "y": 112, "width": 16, "height": 16,
		"properties": [tiled_property("spawn_id", "string", "start")]}, orange,
		{"id": 3, "type": "Plate", "x": 128, "y": 128, "width": 16, "height": 8,
		"properties": [tiled_property("channel", "int", 1), tiled_property("linked_gate_id", "object", 4)]},
		{"id": 4, "type": "Gate", "x": 160, "y": 112, "width": 16, "height": 32,
		"properties": [tiled_property("channel", "int", 1), tiled_property("requires_plates", "int", 1)]}]
	var rid := tiled_property("id", "string", "R01")
	var map := {"width": 20, "height": 12, "tilewidth": 16, "tileheight": 16,
		"properties": [rid, tiled_property("act", "int", 1), tiled_property("bgm_track", "string", "01_act1_mouth"),
		tiled_property("shader_id", "int", 1), tiled_property("mirror_y", "int", -1)],
		"tilesets": [{"firstgid": 11, "source": "../tilesets/地形.tsj"}, {"firstgid": 31, "source": "../tilesets/水流.tsj"},
			{"firstgid": 51, "source": "../tilesets/icons.tsj"}, {"firstgid": 101, "source": "../tilesets/atlas.tsj"}],
		"layers": [terrain, fluid, {"type": "objectgroup", "name": "机关与实体", "objects": objects}]}
	var first := map.duplicate(true)
	var first_objects: Array = first.layers[2].objects
	first_objects[0].x = 248
	first_objects[0].y = 152
	first_objects.append(tiled_door(Rect2i(312, 128, 16, 32), "right", "R02", "west"))
	first_objects.append(tiled_door(Rect2i(176, 176, 48, 16), "down", "R02", "start", 8))
	var upper_tiles: Array = first.layers[0].data
	for x in 20:
		var floor_tile: int = 0 if x in range(11, 14) else 15
		upper_tiles[10*20+x] = floor_tile
		upper_tiles[11*20+x] = floor_tile
	write_json(r01, first)
	rid.value = "R02"
	objects.append(tiled_door(Rect2i(0, 128, 16, 32), "left", "R01", "start"))
	objects.append(tiled_door(Rect2i(224, 0, 48, 16), "up", "R01", "start", 8))
	for x in range(12, 19):
		terrain.data[x] = 0 if x in range(14, 17) else 15
		terrain.data[4*20+x] = 15 # Landing and take-off platform below the ceiling shaft.
	objects.append({"id": 7, "type": "Spawn", "x": 4, "y": 144, "width": 16, "height": 16,
		"properties": [tiled_property("spawn_id", "string", "west")]})
	write_json(r02, map)
	var world := {"maps": [{"fileName": "rooms/R01.tmj", "x": 0, "y": 0, "width": 320, "height": 192},
		{"fileName": "rooms/R02.tmj", "x": 320, "y": -32, "width": 320, "height": 192}]}
	write_json(world_path, world)
	var old: int = game.revision
	game.watcher.watch(world_path)
	check(game.revision > old and game.rooms.size() == 2, "load Tiled fixture through watcher")
	if game.revision == old:
		return
	game.enter("R02")
	freeze_edits = true
	freeze_room()
	var instance_id: int = game.room.get_instance_id()
	check(game.room.spawns.start == Vector2(56, 120), "spawn uses original room-local pivot")
	check(game.room.entities["2"].position == Vector2(104, 88), "top-left Orange rectangle stays room-local")
	check(game.room.entities["3"].get_meta("fields").linked_gate == {"entityIid": "4"}, "Plate targets local Gate iid")
	check(game.room.level.worldX == 320 and game.room.level.worldY == -32, "world placement")
	check(layer_named(game.room.level, "Fluids").intGridCsv[25] == 6, "TSJ fluid kind")
	old = game.revision
	write_bytes('{"layers":['.to_utf8_buffer(), r02)
	await create_timer(0.32).timeout
	check(game.revision == old and game.room.get_instance_id() == instance_id, "truncated TMJ keeps last good scene")
	terrain.data[0] = 0xe000000f # three flip flags, firstgid 11 + local tile 4
	orange.erase("type")
	orange["class"] = "橘子"
	orange["gid"] = 54 # firstgid 51 + sparse image-collection tile 3
	orange.x = 92
	var edited := JSON.stringify(map).to_utf8_buffer()
	while fmod(Time.get_unix_time_from_system(), 1.0) > 0.35:
		await process_frame
	write_bytes(edited, r02)
	var stamp := FileAccess.get_modified_time(r02)
	var saved := Time.get_ticks_msec()
	check(await wait_for_revision(old), "R02-only edit reached scene")
	var latency := commit_msec - saved
	print("Tiled R02 save to committed room: %d ms" % latency)
	check(latency >= 0 and latency <= 300, "Tiled room commits within 300 ms")
	check(game.room.get_instance_id() == instance_id and game.current == "R02", "same Tiled room in place")
	check(layer_named(game.room.level, "Terrain").intGridCsv[0] == 2 and
		game.room.grid.terrain.get_cell_source_id(Vector2i.ZERO) == 0, "flipped GID mapped and painted")
	var tile_center_ok: bool = game.room.entities["2"].position == Vector2(100, 72)
	check(tile_center_ok, "tile Orange at bottom-left (92, 80) has center (100, 72)")
	if tile_center_ok:
		print("TILED_TILE_OBJECT_COORDS_PASS")
	old = game.revision
	orange.x = 93
	var equal_length := JSON.stringify(map).to_utf8_buffer()
	check(equal_length.size() == edited.size(), "equal-length Tiled edit")
	write_bytes(equal_length, r02)
	saved = Time.get_ticks_msec()
	check(FileAccess.get_modified_time(r02) == stamp, "equal mtime on second TMJ save")
	check(await wait_for_revision(old), "equal-length TMJ committed")
	latency = commit_msec - saved
	print("Tiled R02 equal-length save to committed room: %d ms" % latency)
	check(latency >= 0 and latency <= 300 and game.room.entities["2"].position == Vector2(101, 72), "second Orange move")
	old = game.revision
	wall_kind.value = 3
	write_json(walls, wall_set)
	check(await wait_for_revision(old) and layer_named(game.room.level, "Terrain").intGridCsv[0] == 3, "TSJ-only save")
	old = game.revision
	world.maps[1].y = 0
	write_json(world_path, world)
	check(await wait_for_revision(old) and game.room.level.worldY == 0, "world-only save")
	freeze_edits = false
	await seamless_doorway_walk()
	await airborne_doorway()
	await vertical_shaft()
	await measure_full_tiled_world()
	if failures.size() == before:
		print("TILED_HOT_RELOAD_PASS")

func seamless_doorway_walk() -> void:
	var before := failures.size()
	game.enter("R01", "start")
	await physics_ticks(3)
	check(hero.is_on_floor() and game.current == "R01", "walk starts on R01's floor")
	Input.action_press("wr_right")
	for tick in 90:
		await physics_frame
		if game.current != "R01":
			break
	check(game.current == "R02", "held right walks through the carved east wall")
	if game.current == "R02":
		# Inspect the first destination frame, before held input can restore a lost velocity.
		check(hero.velocity.x > 0, "rightward velocity survives the doorway")
		check(absf(hero.position.x - 12.0) < 0.1 and absf(hero.position.y - 160.0) < 0.1,
			"arrive at west spawn X with the original 16px doorway offset")
		check(hero.body_rect().intersects(Rect2(0,128,16,32)), "arrive inside the return door")
		for tick in 18:
			await physics_frame
			check(game.current == "R02", "walking away from the return door stays in R02")
		check(hero.position.x > 32 and hero.velocity.x > 0, "held right continues into R02")
	Input.action_release("wr_right")
	if failures.size() == before:
		print("SEAMLESS_DOORWAY_WALK_PASS")

func airborne_doorway() -> void:
	game.enter("R01", "start")
	# Recoil moves the airborne puffer right while it still faces left.
	hero.position = Vector2(296, 156)
	hero._set_size(true)
	hero.facing = -1
	hero.velocity.y = -60.0
	hero._pulse_vx = 120.0
	hero._pulse_left = 6
	for tick in 8:
		await physics_frame
		if game.current == "R02":
			break
	check(game.current == "R02" and hero.inflated and hero.facing == -1, "airborne crossing keeps form and facing")
	check(hero.velocity.x == 120.0 and hero.velocity.y < 0.0 and hero._pulse_vx == 120.0 and hero._pulse_left > 0,
		"airborne crossing keeps vertical velocity and the unspent recoil pulse")

func vertical_shaft() -> void:
	var before: int = failures.size()
	game.enter("R01", "start")
	# Drop six pixels right of center. The lower mouth is shifted 48px to the right.
	hero.position = Vector2(206, 150)
	hero.velocity.y = 330.0
	for tick in 20:
		await physics_frame
		if game.current != "R01":
			break
	check(game.current == "R02", "fall through the carved floor into R02")
	if game.current != "R02":
		return
	var hull: Rect2 = hero.body_rect()
	check(is_equal_approx(hero.velocity.y, 260.0), "fast drop enters moving down at the speed cap")
	check(is_equal_approx(hero.position.x, 254.0) and hull.position.y > 0.0 and
		hull.intersects(Rect2(224, 0, 48, 16)) and game.room.clear_at(hero.position, hull.size),
		"drop arrives clear inside the ceiling mouth with the original offset")
	var lower_room: int = game.room.get_instance_id()
	await physics_ticks(30)
	check(game.room.get_instance_id() == lower_room and hero.is_on_floor() and absf(hero.position.y - 64.0) < 0.1,
		"drop stays in R02 and lands on the platform below the shaft")
	if game.room.get_instance_id() != lower_room:
		return

	hero._jump_requested = true
	for tick in 30:
		await physics_frame
		if game.current != "R02":
			break
	check(game.current == "R01", "jump from the platform through the carved ceiling into R01")
	if game.current != "R01":
		return
	hull = hero.body_rect()
	check(hero.velocity.y <= -240.0, "rising player receives the upward emergence boost")
	check(is_equal_approx(hero.position.x, 206.0) and hull.end.y < 192.0 and
		hull.intersects(Rect2(176, 176, 48, 16)) and game.room.clear_at(hero.position, hull.size),
		"rise arrives clear inside the floor mouth with the original offset")
	var upper_room: int = game.room.get_instance_id()
	Input.action_press("wr_right")
	await physics_ticks(44)
	Input.action_release("wr_right")
	check(game.room.get_instance_id() == upper_room and hero.is_on_floor() and
		hero.body_rect().position.x >= 224.0 and absf(hero.position.y - 160.0) < 0.1,
		"rise clears the lip and lands on the adjacent upper floor without bouncing back")
	if failures.size() == before:
		print("VERTICAL_SHAFT_PASS")

# Measure the complete dependency set on disk without touching a designer's map.
func measure_full_tiled_world() -> void:
	var source := ProjectSettings.globalize_path("res://").path_join(Loader.TILED_SIBLING).simplify_path()
	if not FileAccess.file_exists(source):
		return
	var dir := temp.get_basename() + "_world"
	var tiled_root := source.get_base_dir().path_join("../..").simplify_path()
	var dirs := []
	for folder in ["示例/01_14房精选示范大世界", "tilesets", "常用预设模板"]:
		var stack := [[tiled_root.path_join(folder), dir.path_join(folder)]]
		while not stack.is_empty():
			var pair: Array = stack.pop_back()
			var src_dir: String = pair[0]
			var dst_dir: String = pair[1]
			if DirAccess.make_dir_recursive_absolute(dst_dir) != OK:
				check(false, "create full-world timing fixture")
				return
			dirs.append(dst_dir)
			for sub in DirAccess.get_directories_at(src_dir):
				stack.append([src_dir.path_join(sub), dst_dir.path_join(sub)])
			for name_ in DirAccess.get_files_at(src_dir):
				if name_.get_extension() not in ["tmj", "tsj", "tj", "world"]:
					continue
				var path := dst_dir.path_join(name_)
				write_bytes(FileAccess.get_file_as_bytes(src_dir.path_join(name_)), path)
				external_paths.append(path)
	dirs.reverse()
	external_paths.append_array(dirs)
	var world := dir.path_join("示例/01_14房精选示范大世界").path_join(source.get_file())
	external_paths.append(dir)
	var old: int = game.revision
	var started := Time.get_ticks_msec()
	game.watcher.watch(world)
	var elapsed := Time.get_ticks_msec() - started
	check(game.revision > old and game.rooms.size() == 14, "load complete 14-room showcase Tiled world")
	print("Tiled 14-room world load and scene commit: %d ms" % elapsed)
	check(elapsed <= 200, "complete Tiled world loads within 200 ms")
	if game.revision == old:
		return
	game.enter("A1_02")
	freeze_edits = true
	freeze_room()
	var target := dir.path_join("示例/01_14房精选示范大世界/01_第一幕_口腔/A1_02.tmj")
	var map := Loader.parse_object(FileAccess.get_file_as_bytes(target))
	var mirror_y := int(game.room.settings.mirror_y) + 1
	for prop in map.properties:
		if prop.name == "mirror_y":
			prop.value = mirror_y
	# Save immediately after a clean poll to include the whole polling interval.
	game.watcher.refresh(false)
	old = game.revision
	write_json(target, map)
	started = Time.get_ticks_msec()
	check(await wait_for_revision(old), "full-world A1_02-only save")
	elapsed = commit_msec - started
	print("Tiled 14-room world A1_02 save to committed scene: %d ms" % elapsed)
	check(elapsed >= 0 and elapsed <= 200 and game.room.settings.mirror_y == mirror_y,
		"full-world A1_02 edit commits within 200 ms")
	freeze_edits = false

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
