extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const WIDTH := 32
const FLOOR_Y := 8
const BONE := Vector2i(8, FLOOR_Y - 1)
const SMOOTH := Vector2i(18, FLOOR_Y - 1)
const BRITTLE := Vector2i(28, FLOOR_Y - 1)

var game
var hero
var failed := false
var hit_id := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("HARD_SMOOTH_WALL_FAIL ", message)
	return ok

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = Main.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	if check(game.rooms.has("A1_01"), "正式世界缺少起点房"):
		game.enter("A1_01")
		await check_anchor()
		if enter_test_room():
			await check_walls()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点数未恢复")
	if not failed:
		print("HARD_SMOOTH_WALL_PASS")
	quit(1 if failed else 0)

func check_anchor() -> void:
	var anchors: Array = game.room.by_kind.get("HeavyAnchor", [])
	if not check(anchors.size() == 1, "起点房应只有一枚重锚"):
		return
	var anchor: StaticBody2D = anchors[0]
	var fields: Dictionary = anchor.get_meta("fields")
	check(fields.channel == "a1_01_early_anchor" and fields.is_final == false, "重锚频道或终局标志错误")
	check(anchor.is_in_group("heavy_hatch") and anchor.collision_layer != 0, "重锚缺少可拔出的实体碰撞")

	# 从沉船残板一侧走到锚顶，再原路返回。普通玩家无需跳跃或拔锚。
	var top: Vector2 = anchor.position - Vector2.DOWN * anchor.get_meta("size").y / 2
	var bank := top + Vector2.RIGHT * 24
	hero.position = bank
	hero.velocity = Vector2.ZERO
	for tick in 3:
		await physics_frame
	for action in ["wr_left", "wr_right"]:
		Input.action_press(action)
		for tick in 14:
			await physics_frame
		Input.action_release(action)
		var goal := top if action == "wr_left" else bank
		check(absf(hero.position.x - goal.x) < 4 and absf(hero.position.y - top.y) < 1
			and hero.is_on_floor() and game.room.clear_at(hero.position, hero.body_rect().size),
			"锚顶与岸边应可步行往返，当前脚底 %s" % hero.position)
	var linked_gates: Array = (game.room.by_kind.get("Gate", []) as Array).filter(func(g):
		return str(g.get_meta("fields").channel) == "a1_01_early_anchor")
	check(linked_gates.size() == 1 and linked_gates[0].visible, "A1_01 水底重锚应联动沉底暗闸")

func enter_test_room() -> bool:
	var tile := {"id": 42, "properties": [{"name": "terrain_kind", "value": 7}]}
	var kinds := Tiled.material_ids({"tiles": [tile]})
	if not check(kinds.get("Terrain", {}).get(42) == 7, "Tiled 未保留 terrain_kind=7"):
		return false
	tile.properties[0].name = "fluid_kind"
	check(Tiled.material_ids({"tiles": [tile]}).is_empty(), "流体仍应只接受 1–6")

	var cells := PackedInt32Array()
	cells.resize(WIDTH * (FLOOR_Y + 1))
	for x in WIDTH:
		cells[FLOOR_Y * WIDTH + x] = 1
	var columns := {BONE: 1, SMOOTH: kinds.Terrain[42], BRITTLE: 2}
	for cell: Vector2i in columns:
		for row in range(cell.y - 2, cell.y + 1):
			cells[row * WIDTH + cell.x] = columns[cell]
	game.rooms["WallTest"] = {
		"identifier": "WallTest", "pxWid": WIDTH * 16, "pxHei": (FLOOR_Y + 1) * 16,
		"fieldInstances": game.rooms.A1_01.fieldInstances,
		"layerInstances": [{"__identifier": "Terrain", "__cWid": WIDTH, "intGridCsv": cells}],
	}
	game.enter("WallTest")
	hero.shrimp_unlocked = true
	hero.octopus_unlocked = true
	hero.shot_fired.connect(record_hit)
	return true

func record_hit(aim: Vector2, target: Object, granted: bool) -> void:
	check(aim == Vector2.RIGHT and target != null, "虾炮应向右命中墙体")
	if target != null:
		check(granted == (not target.is_in_group("brittle_rock")), "反冲事件应区分碎岩与硬墙")
		hit_id = target.get_instance_id()

func check_walls() -> void:
	var terrain: TileMapLayer = game.room.grid.terrain
	var atlas := terrain.get_cell_atlas_coords(SMOOTH)
	check(terrain.get_cell_source_id(SMOOTH) == 0 and atlas.y >= 5,
		"光滑硬壁应使用冰青釉面板面")
	check(terrain.get_cell_source_id(BRITTLE) == 0 and terrain.get_cell_atlas_coords(BRITTLE) == terrain.get_cell_atlas_coords(BONE),
		"可碎暗墙应与硬骨壁共用板面并通过细微裂纹区分")
	for cell: Vector2i in [BONE, SMOOTH, BRITTLE]:
		hero.position = Vector2(cell.x * 16 - 8.25, FLOOR_Y * 16)
		hero.velocity = Vector2.ZERO
		for tick in 3:
			await physics_frame
		var target: Object = hero._ray(Vector2.RIGHT, hero.cfg.octopus.contact_reach_tiles).get("collider")
		if not check(target != null, "测试起点应在吸盘触距内"):
			return
		var target_id := target.get_instance_id()
		if cell == SMOOTH:
			check(target.get_node_or_null("SmoothGlaze") != null and target.get_node_or_null("BrittleCrack") == null,
				"7号光滑硬壁应挂载冷釉光泽层且无裂纹")
			check(target.is_in_group("hard_smooth_wall") and target.is_in_group("safe_floor")
				and not target.is_in_group("brittle_rock"), "光滑硬壁分组错误")
		if cell != BRITTLE:
			Input.action_press("wr_cling")
			Input.action_press("wr_up")
			var start_y: float = hero.position.y
			for tick in 5:
				await physics_frame
			Input.action_release("wr_up")
			Input.action_release("wr_cling")
			if cell == BONE:
				check(hero._surface_dir == Vector2.RIGHT and hero.position.y < start_y - 1, "硬骨对照应可吸附上爬")
			else:
				check(hero._hat and hero.slip_contact and hero._surface_dir == Vector2.ZERO
					and absf(hero.position.y - start_y) < 1, "戴帽贴紧光滑硬壁应滑脱且无法上爬")

		var start_x: float = hero.position.x
		hit_id = 0
		var shot := InputEventAction.new()
		shot.action = "wr_shoot"
		Input.action_press("wr_right")
		shot.pressed = true
		hero.handle_action(shot)
		shot.pressed = false
		hero.handle_action(shot)
		Input.action_release("wr_right")
		var frames := int(hero.cfg.shrimp.hitstop_frames) + int(hero.cfg.shrimp.pulse_frames) + 3
		for tick in frames:
			await physics_frame
		check(hit_id == target_id, "射击未命中贴近的墙体")
		var recoil: float = start_x - hero.position.x
		var expected: float = 0.0 if cell == BRITTLE else hero.cfg.shrimp.hard_tiles * hero.tile
		check(absf(recoil - expected) < 0.1, "反冲预期 %s px，实际 %s px" % [expected, recoil])
		if cell == SMOOTH:
			var center := terrain.to_global(terrain.map_to_local(cell))
			var query := PhysicsRayQueryParameters2D.create(center + Vector2.LEFT * 16, center, hero.collision_mask)
			var hit := terrain.get_world_2d().direct_space_state.intersect_ray(query)
			check(hit.get("collider_id") == target_id and terrain.get_cell_atlas_coords(cell) == atlas,
				"虾炮命中后光滑硬壁的碰撞实体和瓦片应保留")
		elif cell == BRITTLE:
			check(not is_instance_id_valid(target_id) and terrain.get_cell_source_id(cell) == -1
				and terrain.get_cell_source_id(cell + Vector2i.UP) != -1, "虾炮应只击碎命中的脆岩格")
