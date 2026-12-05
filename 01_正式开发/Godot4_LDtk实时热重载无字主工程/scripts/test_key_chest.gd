extends SceneTree
## 验收：A1_02 钥匙宝箱->跟随钥匙->钥匙锁门 + 1格压板槽落箱 + 持续踩住能量门开合 + 零泄露退出。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("KEY_CHEST_FAIL ", msg)

func round_trip(game) -> void:
	game.enter("A1_03", "from_east")
	game.enter("A1_02", "from_east", false, Vector2.LEFT)

func check_east(game, pit: Vector2, gate_id: String) -> void:
	var gate = game.room.entities[gate_id]
	var plate_down := false
	for plate in game.room.by_kind.Plate:
		if plate.get_meta("fields").channel == "east_hold":
			plate_down = plate.get_meta("down", false)
	check(game.room.by_kind.Crate[0].position.distance_to(pit) < 0.2, "回房箱子必须留在坑内")
	check(plate_down and not gate.visible and gate.collision_layer == 0, "回房当帧压板和持续门必须同步")
	check(game.room.by_kind.KeyChest[0].opened and game.room.by_kind.KeyDoor[0].unlocked
		and game.room.by_kind.KeyDoor[0].collision_layer == 0 and game.room.active_keys.is_empty(), "宝箱、锁门保持开启且无重复钥匙")

func walk_across(game, action: String, destination: String) -> void:
	var source: String = game.current
	Input.action_press(action)
	for _i in 120:
		await physics_frame
		if game.current != source:
			break
	Input.action_release(action)
	check(game.current == destination, "步行切房 %s -> %s" % [source, destination])

func walk_back(game, gate_x: float) -> void:
	check(game.player.position.x > gate_x, "应从门右侧返回")
	Input.action_press("wr_left")
	for _i in 75: await physics_frame
	Input.action_release("wr_left")
	check(game.current == "A1_02" and game.player.position.x < gate_x - 16, "应能步行穿过持续门回到左侧")
	check(game.player.position.x < game.room.by_kind.Crate[0].position.x - 16, "返回时应能平走越过落槽骨箱")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	for _i in 4: await physics_frame
	game.enter("A1_02", "from_west")
	for _i in 4: await physics_frame

	var chests: Array = game.room.by_kind.get("KeyChest", [])
	var kdoors: Array = game.room.by_kind.get("KeyDoor", [])
	check(chests.size() == 1 and kdoors.size() == 1, "A1_02 应包含 1 个钥匙宝箱与 1 扇钥匙锁门")
	if chests.size() == 1 and kdoors.size() == 1:
		var chest = chests[0]
		var kdoor = kdoors[0]
		check(not chest.opened and not kdoor.unlocked, "初始宝箱关闭且钥匙门上锁")
		# 1) 碰触宝箱获得跟随飞行钥匙
		game.player._respawn_at(chest.position + Vector2(0, 8))
		for _i in 8: await physics_frame
		check(chest.opened and game.room.active_keys.size() == 1, "碰触宝箱应打开并生成跟随钥匙")
		round_trip(game)
		chest = game.room.by_kind.KeyChest[0]
		kdoor = game.room.by_kind.KeyDoor[0]
		check(chest.opened and not kdoor.unlocked and game.room.active_keys.size() == 1, "未开门切房往返应保留唯一钥匙")
		game.player._respawn_at(kdoor.position + Vector2(-18, 16))
		kdoor.tick_door(game.player, game.room)
		check(kdoor._unlocking, "钥匙应开始飞向门锁")
		round_trip(game)
		kdoor = game.room.by_kind.KeyDoor[0]
		check(not kdoor.unlocked and game.room.active_keys.size() == 1, "飞行中切房应退回钥匙")
		# 2) 带着钥匙靠近钥匙门 -> 钥匙飞入锁孔永久开门
		game.player._respawn_at(kdoor.position + Vector2(-18, 16))
		for _i in 160: await physics_frame
		check(kdoor.unlocked and kdoor.collision_layer == 0, "带钥匙靠近钥匙门应永久解锁")

	# 3) 持续踩住能量门 + 1 格压板槽落箱测试
	var hold_gate: StaticBody2D = null
	for g in game.room.by_kind.get("Gate", []):
		if str(g.get_meta("fields").channel) == "east_hold":
			hold_gate = g
	var crate: CharacterBody2D = game.room.by_kind.get("Crate", [null])[0]
	check(hold_gate != null and crate != null, "A1_02 东侧应存在持续能量门与可推硬骨箱")
	if hold_gate != null and crate != null:
		var sounds: Array[String] = []
		var listen := func(id: String) -> void:
			if game.current == "A1_02" and id in ["plate_press", "gate_open", "teeth_snap"]:
				sounds.append(id)
		root.get_node("AudioManager").effect_played.connect(listen)
		check(hold_gate.visible, "未踩压板时持续能量门应紧闭")
		# 主角踩住压板 -> 光抵达开门；离开压板 -> 立即关门！
		game.player._respawn_at(Vector2(904, 224))
		for _i in 6: await physics_frame
		check(hold_gate.visible and hold_gate.collision_layer != 0 and sounds == ["plate_press"], "光未抵达只响压板，闸门仍关闭")
		for _i in 14: await physics_frame
		check(not hold_gate.visible, "踩住压板时持续能量门应开启")
		game.player._respawn_at(Vector2(820, 208))
		for _i in 6: await physics_frame
		check(hold_gate.visible, "离开压板后持续能量门应立刻关闭")
		# 把箱子推过 1 格压板槽口 (896..912) -> 应顺滑落进凹槽 (y > 210) 并持续压住压板开门！
		var initial: Vector2 = crate.get_meta("origin")
		var gate_id: String = hold_gate.get_meta("iid")
		var gate_x := hold_gate.position.x
		game.player._respawn_at(crate.position + Vector2(-20, 8))
		Input.action_press("wr_right")
		for _i in 45:
			await physics_frame
			if crate.position.x >= 900:
				break
		Input.action_release("wr_right")
		for _i in 35: await physics_frame
		check(crate.position.y > 212.0, "硬骨箱应能顺滑落进 1 格压板槽，实际 y=%.1f" % crate.position.y)
		check(not hold_gate.visible, "硬骨箱压住压板后持续能量门应保持开启")
		check(sounds == ["plate_press", "gate_open", "teeth_snap", "plate_press", "gate_open"],
			"实际踩下、松开、推箱落槽应各播放一次对应音效，实际 %s" % str(sounds))
		sounds.clear()

		var pit := crate.position
		# 正式东口接 A1_05，先走真实接缝，再覆盖 A1_03 指定东口返回。
		# 只按方向键，验证落槽箱顶与两侧地面能双向平走。
		await walk_across(game, "wr_right", "A1_05")
		if game.current == "A1_05":
			await walk_across(game, "wr_left", "A1_02")
		if game.current == "A1_02":
			check_east(game, pit, gate_id)
			await walk_back(game, gate_x)
		round_trip(game)
		check_east(game, pit, gate_id)
		await walk_back(game, gate_x)
		game._load_world(game.rooms)
		check_east(game, pit, gate_id)
		game.player._die()
		for _i in 3: await physics_frame
		check(not game.death_pending and game.current == game.checkpoint_room, "死亡应回到检查点")
		game.enter("A1_02", "from_east")
		check_east(game, pit, gate_id)
		for _i in 3: await physics_frame
		check(sounds.is_empty(), "回房、热重载和复活恢复机关应静音，实际 %s" % str(sounds))
		sounds.clear()
		game.room.by_kind.Crate[0].position = initial
		for _i in 4: await physics_frame
		check(game.room.entities[gate_id].visible, "回房后移走骨箱应关门")
		game.room.by_kind.Crate[0].position = pit
		for _i in 20: await physics_frame
		check(not game.room.entities[gate_id].visible and sounds == ["teeth_snap", "plate_press", "gate_open"],
			"恢复后再次松开和压下仍应正常播放音效，实际 %s" % str(sounds))
		root.get_node("AudioManager").effect_played.disconnect(listen)

		var restart := InputEventKey.new()
		restart.keycode = KEY_R
		restart.pressed = true
		restart.ctrl_pressed = true
		restart.shift_pressed = true
		game._input(restart)
		check(game.current == "A1_01", "重开应回到首房")
		game.enter("A1_02", "from_west")
		check(game.room.by_kind.Crate[0].position == initial and game.room.entities[gate_id].visible, "重开应还原箱子与持续门")
		check(not game.room.by_kind.KeyChest[0].opened and not game.room.by_kind.KeyDoor[0].unlocked
			and game.room.by_kind.KeyDoor[0].collision_layer != 0 and game.room.active_keys.is_empty(), "重开应还原宝箱、锁门与钥匙")
		game.room.by_kind.Crate[0].position = pit
		game.player.reset_room()
		for _i in 3: await physics_frame
		check(game.room.by_kind.Crate[0].position.distance_to(pit) < 0.2 and not game.room.entities[gate_id].visible,
			"普通房间重置应保留刚移动的箱子")
		game.player._respawn_at(game.room.by_kind.KeyChest[0].position + Vector2(0, 8))
		for _i in 3: await physics_frame
		game.enter("A1_03", "from_east")
		check(game.room.active_keys.size() == 1, "钥匙应跨房跟随")
		game.player._die()
		for _i in 3: await physics_frame
		check(game.room.active_keys.size() == 1, "复活应保留未使用钥匙")
		game.reset_save_and_restart()
		game.enter("A1_02", "from_west")
		check(game.room.active_keys.is_empty() and not game.room.by_kind.KeyChest[0].opened, "异房重开应清空未用钥匙和已开宝箱")

	game.free()
	# 等音频线程处理最后一次切房的播放请求，再停止并释放音源。
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await process_frame
	await process_frame
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后零孤儿节点泄露")
	if failures == 0:
		print("KEY_CHEST_AND_HOLD_GATE_PASS")
	quit(0 if failures == 0 else 1)
