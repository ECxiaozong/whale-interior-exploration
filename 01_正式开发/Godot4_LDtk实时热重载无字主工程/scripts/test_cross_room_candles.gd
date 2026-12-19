extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const W := 32
const H := 18

var game
var fixture_dir: String
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("CROSS_ROOM_CANDLES_FAIL ", message)
		failed = true
	return ok

func ticks(count: int) -> void:
	for _i in count:
		await physics_frame

func properties(values: Dictionary) -> Array:
	var result := []
	for key in values:
		result.append({"name": key, "value": values[key]})
	return result

func entity(id: int, kind: String, center: Vector2, size: Vector2, fields: Dictionary) -> Dictionary:
	return {"id": id, "type": kind, "x": center.x - size.x * 0.5, "y": center.y - size.y * 0.5,
		"width": size.x, "height": size.y, "properties": properties(fields)}

func write_json(name: String, value: Dictionary) -> void:
	var file := FileAccess.open(fixture_dir.path_join(name), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))

func make_fixture() -> String:
	var base := OS.get_environment("TMPDIR")
	if base.is_empty():
		base = OS.get_user_data_dir()
	fixture_dir = base.path_join("cross_candle_probe_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(fixture_dir) != OK:
		return ""
	write_json("fixture.tsj", {"tiles": [{"id": 0, "properties": properties({"terrain_kind": 1})}]})
	var cells := []
	cells.resize(W * H)
	cells.fill(0)
	for x in range(W):
		cells[(H - 1) * W + x] = 1
	var empty := []
	empty.resize(W * H)
	empty.fill(0)
	var specs := {"R1": "a5_c1", "R2": "a5_c2", "R3": "a5_c3", "Hub": ""}
	var maps := []
	var index := 0
	for room_id in ["R1", "R2", "R3", "Hub"]:
		var objects := [entity(1, "Spawn", Vector2(64, 240), Vector2.ONE * 16, {"spawn_id": "start"})]
		if room_id == "Hub":
			for i in range(3):
				objects.append(entity(10 + i, "PurpleCandle", Vector2(140 + i * 48, 256), Vector2.ONE * 16,
					{"channel": "a5_final", "indicator_only": true, "sync_key": "a5_c%d" % (i + 1)}))
			objects.append(entity(20, "Gate", Vector2(360, 240), Vector2(16, 48),
				{"channel": "a5_final", "requires_plates": 0}))
		else:
			objects.append(entity(2, "PurpleCandle", Vector2(160, 256), Vector2.ONE * 16,
				{"channel": "remote_" + room_id, "sync_key": specs[room_id]}))
		write_json(room_id + ".tmj", {"width": W, "height": H, "tilewidth": 16, "tileheight": 16,
			"tilesets": [{"firstgid": 1, "source": "fixture.tsj"}],
			"properties": properties({"id": room_id, "act": 5, "bgm_track": "act5_brain", "mirror_y": -1, "shader_id": 5}),
			"layers": [
				{"name": "地形墙体", "type": "tilelayer", "data": cells},
				{"name": "流体与风道", "type": "tilelayer", "data": empty},
				{"name": "机关与实体", "type": "objectgroup", "objects": objects},
			]})
		maps.append({"fileName": room_id + ".tmj", "x": index * W * 16, "y": 0, "width": W * 16, "height": H * 16})
		index += 1
	write_json("fixture.world", {"maps": maps})
	return fixture_dir.path_join("fixture.world")

func _lit(id: String) -> bool:
	return bool(game.room.entities[id].get_meta("lit", false))

func check_candle_art(id: String, state: String) -> void:
	var candle: Area2D = game.room.entities[id]
	var art: Sprite2D = candle.get_node("Art")
	var expected_tex: Texture2D = game.room.ACT5_CANDLE if int(game.room.settings.get("act", 0)) == 5 else game.room.PROPS
	check(art.is_visible_in_tree() and art.texture == expected_tex and
		art.region_rect == game.room.prop_rect("candle", state), "镜殿双面烛 " + id + " " + state)

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var world := make_fixture()
	if not check(not world.is_empty(), "could not allocate fixture dir"):
		quit(1)
		return
	game = MAIN.instantiate()
	game.save_enabled = false
	game.source_path = world
	root.add_child(game)
	game.watcher.set_process(false)
	if check(game.rooms.has_all(["R1", "R2", "R3", "Hub"]), "fixture world did not load"):
		await test_cross_room()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0.0, "orphan_delta=%s" % orphan_delta)
	for entry in DirAccess.get_files_at(fixture_dir):
		DirAccess.remove_absolute(fixture_dir.path_join(entry))
	DirAccess.remove_absolute(fixture_dir)
	if not failed:
		print("CROSS_ROOM_CANDLES_PASS orphan_delta=0")
	quit(1 if failed else 0)

func test_cross_room() -> void:
	game.enter("Hub")
	await ticks(2)
	check(not _lit("10") and not _lit("11") and not _lit("12") and game.room.entities["20"].visible,
		"initial Hub proxies unlit and gate closed")
	check_candle_art("10", "unlit")
	game.room.on_shot(game.room.entities["10"], game.room.entities["10"].global_position)
	game.room.light_candle(game.room.entities["10"])
	await ticks(2)
	check(not _lit("10") and game.room.entities["20"].visible,
		"indicator_only proxy cannot be lit directly")

	game.enter("R1")
	game.player.position = Vector2(160, 264)
	game.room.on_shot(null, Vector2(160, 256))
	check(_lit("2"), "R1 candle lights on shot")
	check_candle_art("2", "flame_1")
	game.enter("Hub")
	await ticks(2)
	check(_lit("10") and not _lit("11") and not _lit("12") and game.room.entities["20"].visible,
		"Hub syncs first proxy without opening gate prematurely")
	check_candle_art("10", "flame_1")
	check_candle_art("11", "unlit")
	game.enter("R1")
	check(_lit("2"), "returning to R1 keeps candle lit")

	game.enter("R2")
	game.player.position = Vector2(160, 264)
	game.room.on_shot(null, Vector2(160, 256))
	game.enter("Hub")
	check(_lit("10") and _lit("11") and not _lit("12") and game.room.entities["20"].visible,
		"Hub syncs first two proxies while third stays unlit")

	game.enter("R3")
	game.player.position = Vector2(160, 264)
	game.room.on_shot(null, Vector2(160, 256))
	game.enter("Hub")
	await ticks(3)
	var gate: StaticBody2D = game.room.entities["20"]
	check(_lit("10") and _lit("11") and _lit("12") and not gate.visible and gate.collision_layer == 0,
		"lighting all 3 remote candles lights all proxies and opens Hub gate")
	game.enter("R1")
	game.enter("Hub")
	check(_lit("10") and _lit("11") and _lit("12") and not game.room.entities["20"].visible,
		"re-entering Hub keeps gate open")
	game.reset_save_and_restart()
	game.enter("Hub")
	check(not _lit("10") and not _lit("11") and not _lit("12") and game.room.entities["20"].visible,
		"full reset clears synced candles and closes gate")
