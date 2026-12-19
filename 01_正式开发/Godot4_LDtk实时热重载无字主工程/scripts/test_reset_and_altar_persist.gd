## @playthrough_test
extends "res://scripts/test_stomach_return_paths.gd"
## 沿用正式入口、钥匙阶和授虾路线。父脚本统一释放场景、停止音频并等待混音线程。
const Store := preload("res://scripts/save_store.gd")

func result_name() -> String:
	return "RESET_AND_ALTAR_PERSIST"

func route_sections() -> Array[Callable]:
	return [retry_box, partial_pair, return_doors, save_pulleys]

func tap_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await ticks(3)

func retry_box() -> void:
	game.enter("A1_02", "from_a1_03_e")
	await ticks(8)
	var room_id: int = game.room.get_instance_id()
	var box = game.room.by_kind.Crate[0]
	var origin: Vector2 = box.get_meta("origin")
	Input.action_press(&"wr_right")
	for i in 240:
		await ticks(1)
		if box.position.x > origin.x + 5:
			break
	Input.action_release(&"wr_right")
	await ticks(10)
	var trial: Vector2 = box.position
	if not check(trial.x > origin.x + 4 and game.room.entities["36"].visible, "推离出生点，尚未落槽"):
		return
	var resets := []
	hero.room_reset_requested.connect(func(): resets.append(true), CONNECT_ONE_SHOT)
	await tap_key(KEY_R)
	# ANTI_CHEESE: R 不能触发重开信号、换房或撤销试推。
	check(resets.is_empty() and not InputMap.has_action("wr_reset") and game.room.get_instance_id() == room_id
			and box.position.distance_to(trial) < 1, "按 R 保持现场")
	game.enter("A1_03")
	game.enter("A1_02", "from_a1_03_e")
	check(game.room.by_kind.Crate[0].position.distance_to(origin) < 1, "未完成的箱子离房归位")
	await walk(64, 0, 32, 420)
	if not check(game.current == "A1_05", "落槽压开东门后穿过接缝"):
		return
	await walk(0)
	check(game.current == "A1_02" and game.room.entities["36"].collision_layer == 0
			and game.room.entities["35"].get_meta("down", false), "落槽箱持续撑开回程门")

func partial_pair() -> void:
	hero.octopus_unlocked = true
	game.enter("A5_07", "from_A5_18")
	await ticks(50)
	var origins: Array = game.room.by_kind.Crate.map(func(c): return c.position)
	await walk(5.55)
	Input.action_press(&"wr_cling")
	await ticks(6)
	await walk(21.65, 0, 48, 340)
	await tap_key(KEY_E)
	Input.action_release(&"wr_cling")
	await walk(14.55)
	# ANTI_CHEESE: 单箱确实压住一块板，不能开双板门，也不能把半解状态锁在房内。
	check(game.room.entities["9"].get_meta("down", false) and game.room.entities["7"].visible, "单板未解")
	game.enter("A5_18", "from_A5_03")
	game.enter("A5_07", "from_A5_18")
	await ticks(50)
	for i in origins.size():
		check(game.room.by_kind.Crate[i].position.distance_to(origins[i]) < 1, "半解双箱各归原位")
	hero.octopus_unlocked = false

func return_doors() -> void:
	await key_stair()
	if failures:
		return
	game.enter("A2_01B", "from_citrus_niche")
	check(game.room.by_kind.KeyChest[0].opened and game.room.by_kind.KeyDoor[0].unlocked
			and game.room.pending_keys().is_empty(), "回访保留空箱与已开的钥匙门")
	game.enter("A2_91", "tunnel_92")
	await ticks(5)
	await walk(29, 0, 25, 350)
	await walk(32, 0, 35)
	if not check(game.current == "A2_95" and game.saved_unlocked_channels.has("A2_91:heart_roof_gate"), "内侧踩板开捷径"):
		return
	await walk(0)
	check(game.current == "A2_91" and game.room.by_kind.Gate[0].collision_layer == 0, "从外侧原路返回")

func save_pulleys() -> void:
	var slot := "user://reset-altar-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.override_path = slot
	game.save_enabled = true
	await save_weighted_tray()
	if failures == 0:
		await save_broken_support()
	if failures == 0:
		await salt_and_drop()
	game.save_enabled = false
	Store.clear_save(WORLD, slot)

func save_weighted_tray() -> void:
	game.enter("A2_18", "from_A2_19")
	await ticks(48)
	await reach_shrine()
	if failures:
		return
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var tray = game.room.by_kind.CounterweightTray[0]
	var lift: float = anchor.travel
	var boxes: Array = game.room.by_kind.Crate.map(func(c): return c.position)
	if not check(lift < -80 and hero.try_interact_altar(), "双箱撑起沉锚后再次存档"):
		return
	check(anchor.travel == lift and tray.travel == lift and boxes == game.room.by_kind.Crate.map(func(c): return c.position),
			"存档同帧锚、托盘和双箱不动")
	game.enter("A2_18", "from_A2_19")
	game.enter("A2_12", "from_A2_18_service")
	check(game.room.by_kind.CounterweightAnchor[0].travel == lift, "双箱称重完成后切房保留")
	game.return_to_altar()
	await ticks(12)
	check(game.current == "A2_12" and hero.is_on_floor() and hero.shrimp_unlocked
			and is_zero_approx(game.room.by_kind.CounterweightAnchor[0].travel), "强制回坛重置配重，保留授能")

func save_broken_support() -> void:
	game.enter("A2_10", "from_A2_09")
	await ticks(8)
	await walk(5.5, 0, 40)
	await shoot(Vector2.UP)
	check(game.broken_rocks.A2_10.size() == 1, "单列破岩尚未沉锚")
	game.enter("A2_09", "from_A2_10")
	game.enter("A2_10", "from_A2_09")
	await ticks(8)
	check(game.broken_rocks.A2_10.is_empty(), "未完成的支撑离房后复原")
	for x in [5.5, 6.5, 7.5]:
		await walk(x, 0, 40)
		await shoot(Vector2.UP)
	await walk(9.2, 0, 40)
	await walk(17.5)
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var travel: float = anchor.travel
	var broken: Dictionary = game.broken_rocks.A2_10.duplicate()
	if not check(travel > 48 and broken.size() == 3 and hero.nearby_altar() != null, "破岩沉锚后走到祭坛"):
		return
	await tap_key(KEY_E)
	var disk := Store.read_save(WORLD, game.override_path)
	check(disk.get("checkpoint_room") == "A2_10" and not disk.broken_rocks.has("A2_10"), "磁盘只保存可重试的支撑")
	check(is_instance_valid(anchor) and anchor.travel == travel and game.broken_rocks.A2_10 == broken,
			"当前房间保留破岩与锚的位置，存档不重建机关")
	game.enter("A2_09", "from_A2_10")
	game.enter("A2_10", "from_A2_09")
	check(game.room.by_kind.CounterweightAnchor[0].travel == travel and game.broken_rocks.A2_10 == broken,
			"已落稳的锚和支撑破口切房保留")
	hero._die()
	await ticks(30)
	check(game.current == "A2_10" and game.broken_rocks.A2_10.is_empty() and hero.is_on_floor()
			and is_zero_approx(game.room.by_kind.CounterweightAnchor[0].travel), "同房死亡后锚和支撑一起复原")

func salt_and_drop() -> void:
	const DROP := "A2_11:a2_11_crate_drop"
	game.enter("A2_11", "from_A2_02")
	await ticks(53)
	await walk(20.62, 0, 40)
	await drop_through_membrane()
	await ticks(40)
	await walk(20.6, 0, 40)
	await walk(16.45, 1, 40)
	await walk(15.5, 0, 110)
	check(not game.room.by_kind.Salt[0].visible and not game.saved_unlocked_channels.has(DROP),
			"溶盐不触发跨房骨箱")
	await walk(18.5, 0, 40)
	if not check(game.current == "A2_18B" and DROP in Store.read_save(WORLD, game.override_path).saved_unlocked_channels,
			"推箱下井即提交跨房频道"):
		return
	game.enter("A2_11", "from_A2_02")
	check(game.room.by_kind.Crate[0].collision_layer == 0 and not game.room.by_kind.Salt[0].visible
			and game.room.salt_activation_times.has("acid1"), "上游落箱不重复生成，已溶盐仍激活酸筏")
