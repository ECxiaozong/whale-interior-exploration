extends SceneTree

const Format := preload("res://scripts/world_room_format.gd")
const SaveStore := preload("res://scripts/save_store.gd")
const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const ROUTE := ["A1_01", "A1_02", "A1_03", "A1_04", "A1_05", "A2_01"]
const SCREEN := Vector2(512, 288) # 32 × 18 格
const ROOM_PROPS := {
	"A1_01": ["Altar", "Orange", "SpecialOrange"], "A1_02": ["Crate", "Plate", "Gate"], "A1_03": ["Altar", "Orange"],
	"A1_04": ["Orange"], "A1_05": ["SpecialOrange"], "A2_01": ["Altar", "Salt", "AcidRaft", "Orange"],
}
var game
var hero
var failed := false
var revival_feet := Vector2.INF

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("ACT1_VERTICAL_SLICE_FAIL ", message)
	return ok

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var save := "user://qa_act1_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.override_path = save
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	hero.respawned_at_altar.connect(func(): revival_feet = hero.position)
	for id in ROUTE:
		if not check(game.rooms.has(id), "正式世界缺少 " + id):
			break
		await inspect_room(id)
		if failed:
			break
	if not failed:
		await play_route()
	game.free()
	root.get_node("AudioManager").stop_all()
	if FileAccess.file_exists(save):
		check(DirAccess.remove_absolute(save) == OK, "清除临时存档")
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点数须恢复到基线")
	if not failed:
		print("ACT1_VERTICAL_SLICE_PASS")
	quit(1 if failed else 0)

func inspect_room(id: String) -> void:
	game.enter(id)
	var room = game.room
	if not check(game.current == id and not room.spawns.is_empty(), id + " 进入房间并生成出生点"):
		return
	var markers: Array = room.by_kind.get("Spawn", [])
	check(markers.size() == room.spawns.size(), id + " 出生点标识唯一")
	var doors: Array = room.by_kind.get("ExitDoor", [])
	check(not doors.is_empty(), id + " 缺少出口")
	for kind in ROOM_PROPS[id]:
		check(room.by_kind.has(kind), "%s 缺少 %s 实体" % [id, kind])
	for door: Area2D in doors:
		check_link(id, door.get_meta("fields"))
	var default_feet: Vector2 = room.spawns.get("start", room.spawns.values()[0])
	check(hero.position == default_feet, id + " 默认出生点被安全回退替换")
	await safe_landing(id + " 默认出生点")
	if failed:
		return
	# 既验原始标记，也验无缝到达后的实际落点；不能让 safe_spawn 掩盖被墙埋住的标记。
	for marker in markers:
		var key: String = marker.get_meta("fields").spawn_id
		var feet: Vector2 = marker.position
		if not check(not key.is_empty(), id + " 空出生点标识"):
			return
		hero.position = feet
		hero.velocity = Vector2.ZERO
		await safe_landing(id + "/" + key)
		if failed:
			return
	var size := Vector2(room.level.pxWid, room.level.pxHei)
	if id.begins_with("A1"):
		var shaft := id == "A1_05"
		var mode := "snap" if shaft else "lock"
		check(size == (Vector2(SCREEN.x, 2 * SCREEN.y) if shaft else SCREEN), id + " 屏数或房型错误")
		check(game.effective_camera_mode() == mode and not game.camera.position_smoothing_enabled, id + " 镜头应为 " + mode)
		if not shaft:
			check(game.camera.position == SCREEN / 2, id + " 锁镜中心错误")

# 从目标的已加载实体表核对命名出生点和反向门，额外出口也不能指向空房。
func check_link(id: String, fields: Dictionary) -> void:
	var dest: String = fields.target_room
	if not check(game.rooms.has(dest), "%s 出口目标 %s 未注册" % [id, dest]):
		return
	var direction: Vector2 = game.room.DOOR_DIRECTIONS.get(fields.direction, Vector2.ZERO)
	var spawn_count := 0
	var paired := false
	for layer in game.rooms[dest].layerInstances:
		for entity in layer.get("entityInstances", []):
			var f := Format.fields(entity.fieldInstances)
			if entity.__identifier == "Spawn" and f.spawn_id == fields.target_spawn:
				spawn_count += 1
			if entity.__identifier == "ExitDoor" and f.target_room == id and game.room.spawns.has(f.target_spawn):
				paired = paired or game.room.DOOR_DIRECTIONS.get(f.direction) == -direction
	check(spawn_count == 1 and paired and direction != Vector2.ZERO,
		"%s → %s/%s 应有唯一到达标记和有效回程门" % [id, dest, fields.target_spawn])

func safe_landing(label: String) -> void:
	var room = game.room
	var feet: Vector2 = hero.position
	var hp: int = hero.half_hearts
	for tick in 61:
		if not check(is_instance_valid(room) and game.room == room, label + " 落地时意外换房"):
			return
		var hull: Rect2 = hero.body_rect()
		if not check(room.clear_at(hero.position, hull.size), "%s 身体碰墙 %s" % [label, hero.position]):
			return
		for acid: Rect2 in room.grid.acid_bounds:
			if not check(not acid.intersects(hull), label + " 身体接触胃酸"):
				return
		if not check(hero.half_hearts == hp and absf(hero.position.x - feet.x) < 1.0, label + " 受伤或被挤离落点"):
			return
		if tick >= 3 and hero.is_on_floor():
			return
		await physics_frame
	check(false, label + " 一秒内未接地")

func play_route() -> void:
	game.enter(ROUTE[0])
	await secret()
	for index in range(1, ROUTE.size()):
		if failed or not await cross_to(ROUTE[index], true):
			return
		match game.current:
			"A1_03":
				await secret()
				await attune()
			"A1_04":
				await lethal_hit()
				if failed or not await cross_to("A1_04", true):
					return
			"A1_05":
				await shaft_drop()
				await secret()
	for index in range(ROUTE.size() - 2, -1, -1):
		if failed or not await cross_to(ROUTE[index], false):
			return

func door_to(id: String) -> Area2D:
	var result: Area2D
	for door: Area2D in game.room.by_kind.get("ExitDoor", []):
		if door.get_meta("fields").target_room == id:
			if not check(result == null, game.current + " 重复出口通往 " + id):
				return null
			result = door
	check(result != null, game.current + " 缺少通往 " + id + " 的出口")
	return result

func cross_to(id: String, east: bool) -> bool:
	var previous: String = game.current
	var label := previous + " → " + id
	var door := door_to(id)
	if door == null:
		return false
	var fields: Dictionary = door.get_meta("fields")
	var target: String = fields.target_spawn
	var side := 1 if east else -1
	if not check(fields.direction == ("right" if east else "left"), label + " 门洞方向错误"):
		return false
	var size: Vector2 = door.get_meta("size")
	# 从门内侧起步，由真实水平输入、碰撞体与 travel 信号完成切房。
	var source_origin := Vector2(game.room.level.worldX, game.room.level.worldY)
	var edge := door.position + Vector2.RIGHT * side * size.x / 2
	hero.position = door.position + Vector2(-side * (size.x / 2 + hero.body_rect().size.x / 2 + 1), size.y / 2 - 1)
	hero.velocity = Vector2.ZERO
	var departure := {}
	var record_departure := func(_id, _marker, _direction, _offset):
		departure["feet"] = hero.position
		departure["velocity"] = hero.velocity
	game.room.travel.connect(record_departure, CONNECT_ONE_SHOT)
	var action := "wr_right" if east else "wr_left"
	Input.action_press(action)
	for tick in 30:
		await physics_frame
		if game.current != previous:
			break
	Input.action_release(action)
	if not check(game.current == id and game.entry == target and game.player == hero, label + " 实际切房失败"):
		return false
	var back := door_to(previous)
	if back == null:
		return false
	var back_size: Vector2 = back.get_meta("size")
	var opposite_edge := back.position - Vector2.RIGHT * side * back_size.x / 2
	var dest_origin := Vector2(game.room.level.worldX, game.room.level.worldY)
	check(source_origin + edge == dest_origin + opposite_edge, label + " 两侧门洞世界坐标错位")
	if not check(game.room.spawns.has(target), label + " 目标出生点缺失 " + target):
		return false
	if not check(departure.has("feet"), label + " 未收到出门信号"):
		return false
	check(absf((source_origin + departure.feet).y - (dest_origin + hero.position).y) < 1
		and hero.velocity.is_equal_approx(departure.velocity), label + " 穿门应保留世界高度和速度")
	var marker: Vector2 = game.room.spawns[target]
	check(absf(hero.position.x - marker.x) <= back_size.x and absf(hero.position.y - marker.y) <= back_size.y / 2,
		label + " 落点偏离门洞标记")
	# 松开方向后接缝会保留一帧惯性，随后检查站稳。
	await physics_frame
	await safe_landing(label)
	return not failed

func secret() -> void:
	var room = game.room
	var walls: TileMapLayer = room.grid.fake_walls
	if not check(walls != null and not room.grid.fake_cells.is_empty(), game.current + " 缺少 K14 假墙"):
		return
	check(not walls.collision_enabled, game.current + " 假墙产生了碰撞")
	var cell: Vector2i = room.grid.fake_cells.keys()[0]
	hero.position = walls.to_global(walls.map_to_local(cell)) + Vector2.DOWN * hero.body_rect().size.y / 2
	hero.velocity = Vector2.ZERO
	var before := walls.modulate.a
	await create_timer(0.12).timeout
	check(walls.modulate.a < before - 0.05, game.current + " 靠近假墙未淡出")
	var specials: Array = room.by_kind.get("SpecialOrange", [])
	if not specials.is_empty():
		var fruit: Area2D = specials[0]
		var variant_key := str(fruit.get_meta("variant"))
		check(fruit.visible and fruit.collision_layer != 0 and not game.saved_special_oranges.has(variant_key), variant_key + " 初始状态异常")
		hero.position = fruit.position + Vector2.DOWN * hero.body_rect().size.y / 2
		hero.velocity = Vector2.ZERO
		for tick in 3:
			await physics_frame
		var art := fruit.get_node_or_null("Art") as Sprite2D
		var glow := fruit.get_node_or_null("Glow") as Sprite2D
		check(game.saved_special_oranges.has(variant_key) and fruit.collision_layer == 0
			and art != null and art.modulate.a < 0.35 and (glow == null or not glow.visible),
			variant_key + " 奇异橘子拾取或虚影状态异常")
		return
	for fruit: Area2D in room.by_kind.get("Orange", []):
		var key: String = fruit.get_meta("fields").orange_id
		if key != game.current.to_lower() + "_secret":
			continue
		check(fruit.visible and not game.collected.has(key), key + " 初始状态异常")
		hero._set_health(2)
		hero.position = fruit.position + Vector2.DOWN * hero.body_rect().size.y / 2
		hero.velocity = Vector2.ZERO
		for tick in 3:
			await physics_frame
		hero.try_eat_orange()
		for tick in 3:
			await physics_frame
		check(game.collected.has(key) and not fruit.visible and fruit.collision_layer == 0, key + " 真实拾取失败")
		return
	check(false, game.current + " 缺少密室橘子")

func attune() -> void:
	check(not hero.shrimp_unlocked and game.checkpoint_room != "A1_03", "触坛前应未解锁虾灵")
	for altar: Area2D in game.room.by_kind.get("Altar", []):
		if altar.get_meta("fields").ability != "shrimp":
			continue
		var feet: Vector2 = altar.get_node("Spawn").global_position
		hero.position = feet
		hero.velocity = Vector2.ZERO
		for tick in 3:
			await physics_frame
		hero.try_interact_altar()
		for tick in 3:
			await physics_frame
		check(hero.shrimp_unlocked and game.checkpoint_room == "A1_03" and game.checkpoint_spawn == feet,
			"触碰虾灵祭坛应解锁能力并更新存档点")
		var saved := SaveStore.read_save(game.source_path, game.override_path)
		check(not saved.is_empty() and saved.checkpoint_room == "A1_03"
			and saved.checkpoint_spawn == [feet.x, feet.y] and saved.abilities.shrimp,
			"虾灵能力和祭坛位置应同步落盘")
		return
	check(false, "A1_03 缺少虾灵祭坛")

func lethal_hit() -> void:
	var feet: Vector2 = game.checkpoint_spawn
	hero._hurt(hero.health_limit, "spike")
	for tick in 3:
		await physics_frame
	check(game.current == "A1_03" and revival_feet == feet and hero.position.distance_to(feet) < 1
		and hero.half_hearts == hero.health_limit and hero.shrimp_unlocked, "A1_04 致死应在 A1_03 祭坛满血复活")

func shaft_drop() -> void:
	# 食道上屏底行（第 17 行，清晰可见）的暖裂纹脆岩带。站在单格中央向下射击，打开与本体等宽的洞落入下屏。
	hero.position = Vector2(10.5 * 16, SCREEN.y - 16)
	game._update_camera()
	check(game.camera.position == SCREEN / 2, "A1_05 站立在上屏底行脆岩时应显示上屏")
	hero.velocity = Vector2.ZERO
	for tick in 3:
		await physics_frame
	check(hero.is_on_floor() and game.camera.position == SCREEN / 2, "A1_05 屏边站立时应保持上屏")
	var shot := InputEventAction.new()
	shot.action = "wr_shoot"
	Input.action_press("wr_down")
	shot.pressed = true
	hero.handle_action(shot)
	shot.pressed = false
	hero.handle_action(shot)
	Input.action_release("wr_down")
	for tick in 180:
		await physics_frame
		check(hero.position.y >= SCREEN.y - 16.1, "打碎脚下脆岩应直接下落")
		if hero.position.y >= SCREEN.y + 1:
			await process_frame
			await process_frame
			check(game.camera.position == SCREEN / 2 + Vector2.DOWN * SCREEN.y
				and not game.camera.position_smoothing_enabled, "A1_05 下落越线后应硬切整整一屏")
			return
	check(false, "A1_05 虾炮开洞后未落到下半屏")
