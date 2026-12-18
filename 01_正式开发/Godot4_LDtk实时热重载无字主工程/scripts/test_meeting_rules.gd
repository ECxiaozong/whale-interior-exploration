extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const FLOOR_Y := 128
const BRITTLE := Vector2i(26, 7)
var game
var hero
var failures := 0
var revival_feet := Vector2.INF
var world_path := "user://meeting_rules_%d_%d.world" % [OS.get_process_id(), Time.get_ticks_usec()]
var slot := world_path.get_basename() + ".json"

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("MEETING_RULES_FAIL ", message)

func entity(kind: String, id: String, x: float, y: float, fields: Dictionary) -> Dictionary:
	return {"__identifier": kind, "iid": id, "px": [x, y], "__pivot": [0.5, 0.5],
		"fieldInstances": Tiled.field_instances(fields)}

func level(id: String, props: Array) -> Dictionary:
	var cells := PackedInt32Array()
	cells.resize(32 * 9)
	for x in 32:
		cells[8 * 32 + x] = 1
	cells[BRITTLE.y * 32 + BRITTLE.x] = 2
	props.append(entity("Spawn", "start", 24, FLOOR_Y, {"spawn_id": "start"}))
	return {"identifier": id, "pxWid": 512, "pxHei": 144, "fieldInstances": Tiled.field_instances(
		{"act": 1, "bgm_track": "act1_mouth", "shader_id": 1, "mirror_y": -1}),
		"layerInstances": [{"__identifier": "Terrain", "__cWid": 32, "intGridCsv": cells},
			{"__identifier": "Entities", "entityInstances": props}]}

func start_game() -> void:
	game = MAIN.instantiate()
	game.source_path = world_path
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game._load_world({
		"A": level("A", [entity("Altar", "altar", 104, 120, {"ability": "shrimp", "act": 1}),
			entity("Orange", "a_fruit", 64, 120, {"orange_id": "saved"})]),
		"B": level("B", [entity("Orange", "b_fruit", 64, 120, {"orange_id": "trail"}),
			entity("LoosePlug", "plug", 128, 120, {"channel": "bone"}),
			entity("Gate", "bone_gate", 176, 120, {"channel": "bone", "requires_plates": 0}),
			entity("PurpleCandle", "wick", 240, 120, {"channel": "light"}),
			entity("PurpleCandle", "wick2", 304, 120, {"channel": "light"}),
			entity("Gate", "light_gate", 384, 120, {"channel": "light", "requires_plates": 0})])
	})
	hero = game.player
	hero.respawned_at_altar.connect(func(): revival_feet = hero.position)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	start_game()
	await checkpoint_rules()
	await plug_rules()
	await candle_rules()
	game.free()
	start_game()
	check(game.current == "A" and hero.position == Vector2(104, FLOOR_Y)
		and hero.shrimp_unlocked and not game.room.entities.a_fruit.visible, "重新启动从落盘祭坛继续")
	game.free()
	check(DirAccess.remove_absolute(slot) == OK, "清理本次测试专用存档")
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点数恢复基线")
	if failures == 0:
		print("MEETING_RULES_ALL_PASS")
	quit(0 if failures == 0 else 1)

func checkpoint_rules() -> void:
	var first_spawn: Vector2 = hero.position
	game.enter("B", "start", false, Vector2.RIGHT)
	hero._hurt(hero.health_limit, "spike")
	await ticks(2)
	check(game.current == "A" and revival_feet == first_spawn, "首次触坛前回开局房 %s %s / %s" % [game.current, hero.position, first_spawn])
	hero._set_health(1)
	hero.position = Vector2(64, FLOOR_Y)
	await ticks(2)
	check(hero.try_eat_orange(), "主动吃橘子")
	check(game.temp_collected.has("saved") and hero.half_hearts == 2, "吃红橘子暂存且回半心")
	hero.position = Vector2(104, FLOOR_Y)
	await ticks(2)
	check(hero.try_interact_altar(), "主动交互祭坛")
	var altar: Vector2 = game.room.entities.altar.get_node("Spawn").global_position
	check(game.checkpoint_room == "A" and game.checkpoint_spawn == altar and hero.half_hearts == hero.health_limit
		and game.saved_collected.has("saved") and game.temp_collected.is_empty(), "触坛提交橘子并回满血")
	game.enter("B", "start", false, Vector2.RIGHT)
	hero._set_health(2)
	hero.position = Vector2(64, FLOOR_Y)
	await ticks(2)
	check(hero.try_eat_orange(), "主动吃橘子")
	check(not game.room.entities.b_fruit.visible and game.temp_collected.has("trail"), "异房橘子进入临时集合")
	var feet: Vector2 = hero.position
	game.enter("B", "", true)
	check(hero.position == feet and not game.room.entities.b_fruit.visible, "热重载保留脚底和临时橘子")
	hero.reset_room()
	await ticks(2)
	check(game.current == "B" and not game.room.entities.b_fruit.visible and game.checkpoint_spawn == altar,
		"手动重置保留当前房和祭坛记录")
	hero._invulnerable = 0
	hero._hurt(hero.health_limit, "spike")
	await ticks(2)
	check(game.current == "A" and revival_feet == altar and hero.half_hearts == hero.health_limit,
		"致死后跨房回到祭坛脚底 %s %s / %s, hp=%s" % [game.current, hero.position, altar, hero.half_hearts])
	check(not game.room.entities.a_fruit.visible and not game.collected.has("trail"), "永久橘子保留，临时橘子回滚")
	var room_id: int = game.room.get_instance_id()
	hero._respawn_at(Vector2(BRITTLE.x * 16 - 12, FLOOR_Y))
	hero._fire(Vector2.RIGHT, false, 1.0 / 60)
	check(game.room.grid.terrain.get_cell_source_id(BRITTLE) == -1, "虾炮实际打碎脆墙")
	hero._invulnerable = 0
	hero._hurt(hero.health_limit, "spike")
	await ticks(2)
	check(room_id != game.room.get_instance_id() and game.room.grid.terrain.get_cell_source_id(BRITTLE) >= 0,
		"同房死亡也重建脆墙")
	game.enter("B")
	check(game.room.entities.b_fruit.visible and game.room.entities.b_fruit.collision_layer != 0,
		"重访 B 房可再取未存档橘子")

func plug_rules() -> void:
	var plug: PhysicsBody2D = game.room.entities.plug
	hero.shrimp_unlocked = false
	hero.octopus_unlocked = true
	hero._respawn_at(Vector2(112, FLOOR_Y))
	Input.action_press("wr_cling")
	await ticks(3)
	check(plug.is_in_group("loose_plug") and hero._grip == plug and game.room.entities.bone_gate.visible,
		"戴章鱼帽抓住骨栓，静止时闸门仍关闭")
	Input.action_press("wr_left")
	await ticks(3)
	Input.action_release("wr_left")
	Input.action_release("wr_cling")
	await ticks(18)
	check(plug.collision_layer == 0 and not game.room.entities.bone_gate.visible
		and game.room.entities.light_gate.visible, "单章鱼反向拉拔只开骨栓通道")

func candle_rules() -> void:
	var candle: Node2D = game.room.entities.wick
	var gate: PhysicsBody2D = game.room.entities.light_gate
	hero.shrimp_unlocked = true
	hero.set_physics_process(false)
	hero._respawn_at(Vector2(200, FLOOR_Y))
	check(candle is Area2D and game.room.clear_at(Vector2(240, FLOOR_Y), hero.body_rect().size)
		and not hero.test_move(hero.global_transform, Vector2.RIGHT * 64), "紫烛处可站立并可横穿")
	hero._fire(Vector2.RIGHT, false, 1.0 / 60)
	check(not candle.get_meta("lit", false) and gate.visible, "2.5 格外朝烛射击不能点亮")
	var aligned_y: float = candle.global_position.y + hero.body_rect().size.y * 0.5
	hero._respawn_at(Vector2(214.3, aligned_y))
	hero._fire(Vector2.RIGHT, false, 1.0 / 60)
	check(not candle.get_meta("lit", false), "25.7 px 超出闪光半径")
	hero._respawn_at(Vector2(214.4, aligned_y))
	hero._fire(Vector2.LEFT, false, 1.0 / 60)
	await ticks(2)
	check(candle.get_meta("lit", false) and gate.visible, "25.6 px 边界背向开火点亮第一盏")
	hero._respawn_at(Vector2(304, FLOOR_Y))
	hero._fire(Vector2.UP, false, 1.0 / 60)
	await ticks(18)
	check(game.room.entities.wick2.get_meta("lit", false) and not gate.visible and gate.collision_layer == 0,
		"同通道全亮后闸门解除碰撞")
