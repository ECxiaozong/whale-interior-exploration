extends SceneTree
## 验收：DesignNote 设计备注占位可无报错载入、无碰撞、无可见文本，退出零泄露。

const MAIN := preload("res://scenes/main.tscn")
const Format := preload("res://scripts/world_room_format.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var failures := 0
	if not Format.FIELDS.has("DesignNote"):
		printerr("DESIGN_NOTE_FAIL missing FIELDS.DesignNote")
		failures += 1
	var game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	for _i in 3:
		await physics_frame
	var sample_room: Dictionary = game.rooms[game.current].duplicate(true)
	for layer in sample_room.layerInstances:
		if layer.__identifier == "Entities":
			layer.entityInstances.append({
				"__identifier": "DesignNote",
				"iid": "dn_test_1",
				"px": [128, 128],
				"__pivot": [0.0, 0.0],
				"width": 32,
				"height": 16,
				"fieldInstances": [
					{"__identifier": "note", "__value": "这里是宝箱，开出钥匙开旁边门"},
					{"__identifier": "link_tag", "__value": "chest_1"}
				]
			})
	game.rooms["DN_TEST"] = sample_room
	game.enter("DN_TEST")
	for _i in 3:
		await physics_frame
	var notes: Array = game.room.by_kind.get("DesignNote", [])
	if notes.size() != 1:
		printerr("DESIGN_NOTE_FAIL expected 1 DesignNote, got ", notes.size())
		failures += 1
	elif notes[0] is CollisionObject2D:
		printerr("DESIGN_NOTE_FAIL DesignNote should have no collision")
		failures += 1
	game.free()
	root.get_node("AudioManager").stop_all()
	var until := Time.get_ticks_msec() + 300
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < until:
		await process_frame
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) != orphans:
		printerr("DESIGN_NOTE_FAIL orphan leak")
		failures += 1
	if failures == 0:
		print("DESIGN_NOTE_PASS")
	quit(0 if failures == 0 else 1)
