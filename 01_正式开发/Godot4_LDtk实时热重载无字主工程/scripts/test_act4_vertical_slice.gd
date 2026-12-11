extends SceneTree

const SaveStore := preload("res://scripts/save_store.gd")
const MAIN := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const ROUTE := ["A4_01", "A4_02", "A4_03", "A4_04", "A4_05"]
const DT := 1.0 / 60.0

var game
var hero
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, context: String) -> bool:
	if not ok:
		failed = true
		printerr("ACT4_VERTICAL_SLICE_FAIL ", context)
	return ok

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var slot := "user://qa_act4_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	if check(game.rooms.has_all(ROUTE), "正式世界缺少第四幕房间"):
		await play_act()
	if not failed:
		await raft_motion()
	game.free()
	root.get_node("AudioManager").stop_all()
	if FileAccess.file_exists(slot):
		check(DirAccess.remove_absolute(slot) == OK, "删除测试祭坛存档")
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "场景释放后出现孤儿节点")
	if failed:
		quit(1)
	else:
		print("ACT4_VERTICAL_SLICE_PASS")
		quit(0)

func check_camera() -> bool:
	var corridor: bool = game.current == "A4_03"
	var size := Vector2(game.room.level.pxWid, game.room.level.pxHei)
	var mode := "follow" if corridor else "lock"
	game._update_camera()
	return check(size == Vector2(1024 if corridor else 512, 288)
		and game.effective_camera_mode() == mode and game.camera.position_smoothing_enabled == corridor
		and game.camera.position == (hero.position if corridor else size / 2), game.current + " 房型或镜头错误")

func cross_to(dest: String) -> bool:
	var source_id: String = game.current
	var label := source_id + " → " + dest
	var side := signi(ROUTE.find(dest) - ROUTE.find(source_id))
	for door: Area2D in game.room.by_kind.get("ExitDoor", []):
		var f: Dictionary = door.get_meta("fields")
		if f.target_room != dest:
			continue
		if not check(f.direction == ("right" if side > 0 else "left"), label + " 门朝向错误"):
			return false
		var size: Vector2 = door.get_meta("size")
		var hull: Vector2 = hero.body_rect().size
		var floor_y := door.position.y + size.y / 2
		var start := Vector2(door.position.x - side * (size.x / 2 + hull.x / 2 + 2), floor_y - 1)
		if not check(game.room.clear_at(start, hull), label + " 起步点卡墙"):
			return false
		hero._respawn_at(start)
		var action := "wr_right" if side > 0 else "wr_left"
		var health: int = hero.half_hearts
		Input.action_press(action)
		for tick in 30:
			await physics_frame
			if game.current != source_id:
				break
		Input.action_release(action)
		if not check(game.current == dest and game.entry == f.target_spawn and game.room.spawns.has(game.entry),
				label + " 未通过指定门和出生点"):
			return false
		var edge_x: float = 12.0 if side > 0 else game.room.level.pxWid - 12.0
		if not check(absf(hero.position.x - edge_x) < 2 and absf(hero.position.y - floor_y) < 2,
				label + " 落点偏离接缝 " + str(hero.position)):
			return false
		for tick in 6:
			if not check(game.current == dest and game.room.clear_at(hero.position, hull)
					and hero.half_hearts == health, label + " 到达后受伤、卡墙或弹回"):
				return false
			await physics_frame
		return check(hero.is_on_floor(), label + " 落点不能站立") and check_camera()
	return check(false, label + " 缺少出口")

func touch_altar() -> bool:
	var altars: Array = game.room.by_kind.get("Altar", [])
	if not check(altars.size() == 1, game.current + " 缺少祭坛"):
		return false
	var feet: Vector2 = altars[0].get_node("Spawn").global_position
	hero._respawn_at(feet)
	await ticks(3)
	check(hero.try_interact_altar(), "靠近后主动交互祭坛")
	return check(game.checkpoint_room == game.current and game.checkpoint_spawn == feet, game.current + " 触坛存档失败")

func plug_state(pulled: bool) -> bool:
	var plugs: Array = game.room.by_kind.get("LoosePlug", [])
	var gates: Array = game.room.by_kind.get("Gate", [])
	if not check(plugs.size() == 1 and gates.size() == 1, "A4_02 应有一个骨栓和一道闸门"):
		return false
	var plug: PhysicsBody2D = plugs[0]
	var gate: PhysicsBody2D = gates[0]
	var origin: Vector2 = plug.get_meta("origin")
	return check((plug.collision_layer == 0) == pulled and gate.visible != pulled
		and (gate.collision_layer == 0) == pulled and plug.position == origin + Vector2.DOWN * (6 if pulled else 0)
		and plug.get_node("Art").region_rect == game.room.prop_rect("spring_plug", "pulled" if pulled else ""),
		"A4_02 骨栓和闸门的碰撞或外观错误，预期拔出=" + str(pulled))

func pull_plug() -> bool:
	if not plug_state(false) or not check(hero.octopus_unlocked and not hero.shrimp_unlocked, "须仅用章鱼"):
		return false
	var plug: PhysicsBody2D = game.room.by_kind.LoosePlug[0]
	hero._respawn_at(plug.position + Vector2(-16, 8))
	Input.action_press("wr_cling")
	await ticks(3)
	check(hero._grip == plug, "章鱼未吸附骨栓")
	Input.action_press("wr_left")
	await ticks(3)
	Input.action_release("wr_left")
	Input.action_release("wr_cling")
	await ticks(18)
	return plug_state(true) and not failed

func die_at_checkpoint(id: String) -> bool:
	# 两次致死用例之间允许上一击的无敌帧正常结束。
	await ticks(ceili(hero._invulnerable * Engine.physics_ticks_per_second) + 1)
	hero._hurt(hero.health_limit, "spike")
	await ticks(3)
	return check(game.current == id and hero.position.distance_to(game.checkpoint_spawn) < 1
		and hero.half_hearts == hero.health_limit and game.temp_unlocked_channels.is_empty(),
		"致死应回到 %s/%s，实际 %s/%s" % [id, game.checkpoint_spawn, game.current, hero.position])

func play_act() -> void:
	game.enter(ROUTE[0])
	if not check_camera() or not await touch_altar():
		return
	if not await cross_to("A4_02") or not await pull_plug():
		return
	# 先重访未存档的通道，再死亡，分别验证切房保留与死亡复位。
	if not await cross_to("A4_03") or not await cross_to("A4_02") or not plug_state(true):
		return
	if not await die_at_checkpoint("A4_01") or not await cross_to("A4_02") or not await pull_plug():
		return
	if not await cross_to("A4_03") or not await touch_altar():
		return
	var disk := SaveStore.read_save(game.source_path, game.override_path)
	if not check(not disk.is_empty() and "A4_02:plug_a402" in disk.saved_unlocked_channels
			and game.temp_unlocked_channels.is_empty(), "异房祭坛未提交骨栓通道"):
		return
	if not await cross_to("A4_02") or not plug_state(true) or not await die_at_checkpoint("A4_03"):
		return
	if not await cross_to("A4_02") or not plug_state(true):
		return
	if not await cross_to("A4_03") or not await cross_to("A4_04"):
		return
	# 单幕入口跳过了第一幕授予虾灵的祭坛。
	hero.shrimp_unlocked = true
	if not await open_anchor_and_plate() or not await cross_to("A4_05") or not await light_valve():
		return
	if not await cross_to("A4_04") or not check_revisited_anchor_and_plate():
		return
	if not await cross_to("A4_05") or not valve_state(2):
		return
	for i in range(ROUTE.size() - 2, -1, -1):
		if not await cross_to(ROUTE[i]):
			return

func open_anchor_and_plate() -> bool:
	var props: Dictionary = game.room.by_kind
	if not check(props.get("Plate", []).size() == 1 and props.get("HeavyAnchor", []).size() == 1
			and props.get("Gate", []).size() == 2, "A4_04 需要两个独立通道"):
		return false
	var plate: Area2D = props.Plate[0]
	var anchor: PhysicsBody2D = props.HeavyAnchor[0]
	hero._respawn_at(plate.position + Vector2.DOWN * 2)
	await ticks(21)
	for gate in props.Gate:
		var on_plate_channel: bool = gate.get_meta("fields").channel == plate.get_meta("fields").channel
		if not check(gate.visible != on_plate_channel, "踩板应只打开压板通道"):
			return false
	# 离板后 momentary 压板闸必须回落关闭，杜绝空脚逃课绕过骨箱。
	hero._respawn_at(anchor.position + Vector2(-16, 8))
	await ticks(3)
	for gate in props.Gate:
		if gate.get_meta("fields").channel == plate.get_meta("fields").channel:
			if not check(gate.visible and gate.collision_layer != 0, "A4_04 离板后压板闸应自动回落"):
				return false
	Input.action_press("wr_cling")
	await ticks(3)
	check(hero._grip == anchor, "章鱼未吸附重锚")
	hero._fire(Vector2.RIGHT, false, DT)
	Input.action_release("wr_cling")
	await ticks(18)
	return check_revisited_anchor_and_plate()

func check_revisited_anchor_and_plate() -> bool:
	var props: Dictionary = game.room.by_kind
	var anchor: PhysicsBody2D = props.HeavyAnchor[0]
	var plate_ch: String = props.Plate[0].get_meta("fields").channel
	if not check(not anchor.visible and anchor.collision_layer == 0 and not props.Plate[0].get_meta("down", false),
			"A4_04 重锚应保持拔出，压力板应已松开"):
		return false
	for gate in props.Gate:
		var is_plate_gate: bool = gate.get_meta("fields").channel == plate_ch
		if is_plate_gate:
			if not check(gate.visible and gate.collision_layer != 0, "A4_04 压板闸在无箱压住时应保持闭合"):
				return false
		else:
			if not check(not gate.visible and gate.collision_layer == 0, "A4_04 重锚闸门应永久保持开启"):
				return false
	return true

func valve_state(lit_count: int) -> bool:
	var candles: Array = game.room.by_kind.get("PurpleCandle", [])
	var gates: Array = game.room.by_kind.get("Gate", [])
	if not check(candles.size() == 2 and gates.size() == 1, "A4_05 双烛瓣膜缺失"):
		return false
	for i in candles.size():
		var candle: Area2D = candles[i]
		var lit := i < lit_count
		if not check(candle.get_meta("lit", false) == lit
				and candle.get_node("Art").region_rect == game.room.prop_rect("candle", "flame_1" if lit else ""),
				"A4_05 紫烛状态错误 " + str(i)):
			return false
	var gate: PhysicsBody2D = gates[0]
	return check(gate.visible == (lit_count < 2) and (gate.collision_layer != 0) == gate.visible, "A4_05 最终瓣膜状态错误")

func light_valve() -> bool:
	if not valve_state(0):
		return false
	var candles: Array = game.room.by_kind.PurpleCandle
	for step in 3:
		var candle: Area2D = candles[1 if step == 2 else 0]
		var distance := 25.7 if step == 0 else 25.6
		hero._respawn_at(candle.position + Vector2(-distance, hero.body_rect().size.y / 2))
		hero._fire(Vector2.LEFT, false, DT)
		await ticks(18 if step == 2 else 2)
		if not valve_state(step):
			return false
	return true

func raft_motion() -> void:
	if not check(game.rooms.has("A2_01"), "缺少正式酸筏房"):
		return
	game.enter("A2_01")
	var room = game.room
	var rafts: Array = room.by_kind.get("AcidRaft", [])
	var salts: Array = room.by_kind.get("Salt", [])
	if not check(rafts.size() == 1 and salts.size() == 1, "A2_01 酸筏或盐块缺失"):
		return
	var lift: AnimatableBody2D = rafts[0]
	var salt: CharacterBody2D = salts[0]
	var fields: Dictionary = lift.get_meta("fields").duplicate()
	if not check(fields.get("vertical", false), "A2_01 正式酸筏应启用垂直升降"):
		return
	var travel := float(fields.range_px)
	var start: Vector2 = lift.get_meta("origin")
	fields["vertical"] = false
	# 生成同通道默认水平往返酸筏，与 A2_01 正式垂直升降台对照验证。
	var origin := start + Vector2.RIGHT * 80
	room.make_entity({"__identifier": "AcidRaft", "iid": "horizontal", "px": [origin.x, origin.y],
		"__pivot": [0.5, 0.5], "fieldInstances": Tiled.field_instances(fields)}, Vector2.ZERO)
	var horizontal: AnimatableBody2D = room.entities.horizontal
	await ticks(15)
	if not check(salt.visible and horizontal.position == origin and lift.position == start, "盐块溶解前酸筏应静止"):
		return
	# 盐块必须落入胃酸池才会真正溶解并激活同通道酸筏。
	var acid: Rect2 = room.grid.acid_bounds[0]
	salt.position = Vector2(acid.get_center().x, acid.position.y + 8.0)
	await ticks(6)
	if not check(not salt.visible, "盐块落入胃酸池后未溶解"):
		return
	var left := 0.0
	var right := 0.0
	var previous := start.y
	var intermediate := false
	var dock_ticks := 0
	for tick in 320:
		await physics_frame
		var y := lift.position.y
		if not check(is_equal_approx(lift.position.x, start.x) and y <= previous + 0.001
				and previous - y < travel / 10 and y >= start.y - travel - 0.001
				and is_equal_approx(horizontal.position.y, origin.y), "酸筏运动轴、步长或行程错误"):
			return
		previous = y
		intermediate = intermediate or (y < start.y - 1 and y > start.y - travel + 1)
		if is_equal_approx(y, start.y - travel):
			dock_ticks += 1
		left = minf(left, horizontal.position.x - origin.x)
		right = maxf(right, horizontal.position.x - origin.x)
	check(intermediate and dock_ticks > 30 and is_equal_approx(previous, start.y - travel), "升降台未平滑升满并停靠")
	check(absf(left + travel) < 0.1 and absf(right - travel) < 0.1, "默认酸筏未完整水平往返")
