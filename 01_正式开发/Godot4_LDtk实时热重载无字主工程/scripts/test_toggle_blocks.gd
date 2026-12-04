extends SceneTree
## 回归测试：红蓝交替方块（ToggleSwitch + ToggleBlock）与多箱叠罗汉物理。

const MAIN := preload("res://scenes/main.tscn")
var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("TOGGLE_FAIL: ", msg)

func _step(frames: int) -> void:
	for _i in frames:
		await physics_frame

func _make_test_room() -> Dictionary:
	var w := 32
	var h := 18
	var walls := []
	walls.resize(w * h)
	walls.fill(0)
	for x in w:
		walls[x] = 1
		walls[(h - 1) * w + x] = 1
		walls[(h - 2) * w + x] = 1
	for y in h:
		walls[y * w] = 1
		walls[y * w + (w - 1)] = 1
	var fluid := []
	fluid.resize(w * h)
	fluid.fill(0)
	var ents := [
		{"__identifier": "Spawn", "iid": "sp", "px": [48, 256], "width": 16, "height": 16, "__pivot": [0.5, 1.0],
			"fieldInstances": [{"__identifier": "spawn_id", "__value": "start"}]},
		{"__identifier": "ToggleSwitch", "iid": "sw1", "px": [112, 240], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "channel", "__value": "ab1"}]},
		{"__identifier": "ToggleBlock", "iid": "tbA", "px": [176, 176], "width": 48, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "channel", "__value": "ab1"}, {"__identifier": "phase", "__value": 0}]},
		{"__identifier": "ToggleBlock", "iid": "tbB", "px": [256, 208], "width": 48, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "channel", "__value": "ab1"}, {"__identifier": "phase", "__value": 1}]},
		{"__identifier": "Crate", "iid": "c_drop", "px": [176, 152], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": []},
		{"__identifier": "Plate", "iid": "p1", "px": [176, 248], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "channel", "__value": "door1"}, {"__identifier": "linked_gate", "__value": null}]},
		{"__identifier": "Gate", "iid": "g1", "px": [352, 232], "width": 16, "height": 48, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "channel", "__value": "door1"}, {"__identifier": "requires_plates", "__value": 1}]},
		{"__identifier": "Crate", "iid": "c_bot", "px": [400, 248], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": []},
		{"__identifier": "Crate", "iid": "c_top", "px": [400, 232], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": []},
	]
	return {
		"identifier": "TEST_AB", "worldX": 0, "worldY": 0, "pxWid": w * 16, "pxHei": h * 16,
		"fieldInstances": [
			{"__identifier": "act", "__value": 1}, {"__identifier": "bgm_track", "__value": "act1_mouth"},
			{"__identifier": "shader_id", "__value": 1}, {"__identifier": "mirror_y", "__value": -1},
			{"__identifier": "camera_mode", "__value": "lock"},
		],
		"layerInstances": [
			{"__identifier": "Terrain", "__type": "IntGrid", "__cWid": w, "__cHei": h, "__gridSize": 16, "intGridCsv": walls},
			{"__identifier": "Fluids", "__type": "IntGrid", "__cWid": w, "__cHei": h, "__gridSize": 16, "intGridCsv": fluid},
			{"__identifier": "Entities", "__type": "Entities", "__cWid": w, "__cHei": h, "__gridSize": 16, "entityInstances": ents},
		],
	}

func _run() -> void:
	var game := MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if game.watcher.world_ready.is_connected(game._load_world):
		game.watcher.world_ready.disconnect(game._load_world)
	await _step(4)
	game.rooms["TEST_AB"] = _make_test_room()
	game.enter("TEST_AB", "start")
	await _step(12)

	var room: Node2D = game.room
	var player: CharacterBody2D = game.player
	player.set_process_unhandled_input(false)
	var tbA = room.entities["tbA"]
	var tbB = room.entities["tbB"]
	var c_drop: CharacterBody2D = room.entities["c_drop"]
	var gate: StaticBody2D = room.entities["g1"]

	check(tbA.is_solid and tbA.collision_layer == 1, "Initial phase 0: A block solid")
	check(not tbB.is_solid and tbB.collision_layer == 0, "Initial phase 0: B block ghost")
	check(c_drop.global_position.y < 170.0, "Crate rests atop solid A block, y=%s" % c_drop.global_position.y)
	check(gate.visible, "Gate starts closed")

	# 1) 玩家触碰开关 -> phase 1 -> A 消失 -> 箱子垂直落到下方压力板开门
	player.position = Vector2(112, 248)
	await _step(4)
	check(int(room.toggle_phases.get("ab1", 0)) == 1, "Touching switch toggles phase to 1")
	check(not tbA.is_solid and tbA.collision_layer == 0, "A block turns ghost")
	check(tbB.is_solid and tbB.collision_layer == 1, "B block turns solid")
	await _step(45)
	check(is_instance_valid(c_drop), "c_drop still valid (current=%s)" % game.current)
	if is_instance_valid(c_drop):
		check(c_drop.global_position.y > 235.0, "Crate drops onto floor, y=%s" % c_drop.global_position.y)
	check(is_instance_valid(gate) and not gate.visible, "Dropping crate onto plate opens gate")

	# 2) 防卡死安全护栏：主角站进虚化的 A 块内，远程一发虾炮切回 phase 0 -> 延迟实体化，离开后闭合
	player.shrimp_unlocked = true
	await _step(25)
	player.position = Vector2(176, 184)
	player.velocity = Vector2.ZERO
	room.on_shot(null, Vector2(112, 240))
	await _step(1)
	check(int(room.toggle_phases.get("ab1", 1)) == 0, "Remote shrimp shot toggles switch back to 0")
	check(not tbA.is_solid and tbA.pending_solid, "A block defers solidifying while player overlaps")
	player.position = Vector2(48, 256)
	await _step(4)
	check(tbA.is_solid and not tbA.pending_solid and tbA.collision_layer == 1, "A block solidifies after exit")

	# 3) 多箱叠罗汉推箱：顶箱稳落底箱上，向右推顶箱滑落成阶梯
	var c_bot: CharacterBody2D = room.entities["c_bot"]
	var c_top: CharacterBody2D = room.entities["c_top"]
	check(c_top.global_position.y < c_bot.global_position.y - 12.0, "Top crate stacks atop bottom crate")
	c_top.move_and_collide(Vector2(20, 0))
	await _step(30)
	check(absf(c_top.global_position.y - c_bot.global_position.y) < 2.0, "Pushed top crate lands beside bottom crate")

	if failures == 0:
		print("TOGGLE_BLOCKS_AND_STACK_PASS")
	game.free()
	var am := root.get_node_or_null("AudioManager")
	if am != null and am.has_method("stop_all"):
		am.stop_all()
	await create_timer(0.2).timeout
	quit(0 if failures == 0 else 1)
