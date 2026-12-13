## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const Store := preload("res://scripts/save_store.gd")
const DROP := "A2_11:a2_11_crate_drop"

func result_name() -> String:
	return "ACT2_CRATE_CHUTE"

func route_sections() -> Array[Callable]:
	return [chute]

func chute() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var slot := "user://qa_crate_chute_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.override_path = slot
	game.save_enabled = true
	hero.shrimp_unlocked = true
	await salt_raft()
	if failures == 0:
		await restart(slot)
		hero.shrimp_unlocked = true
		await without_box()
	if failures == 0:
		await restart(slot)
		hero.shrimp_unlocked = true
		await push_and_cross(slot)
	if failures == 0:
		await revisit(slot)
	game.save_enabled = false
	Store.clear_save(WORLD, slot)

func descend() -> void:
	await walk(20.62, 0, 40)
	check(not hero.drop_supports().is_empty(), "北井闸边有下穿瓣膜")
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(5)
	Input.action_release(&"wr_down")
	await ticks(40)
	check(hero.is_on_floor() and absf(hero.position.y - 192) < 1, "瓣膜下方是井口东岸")

func salt_raft() -> void:
	game.enter("A2_11", "from_A2_02")
	await ticks(53)
	await descend()
	await walk(20.6, 0, 40)
	await walk(16.45, 1, 40)
	var salt = game.room.by_kind.Salt[0]
	var raft = game.room.by_kind.AcidRaft[0]
	var initial_y: float = raft.position.y
	check(salt.visible and not game.room.channels.has("acid1"), "盐块未推入酸池前筏不启动")
	await walk(15.5, 0, 110)
	check(not salt.visible and initial_y - raft.position.y > 15, "向左推盐升筏")
	check(not game.saved_unlocked_channels.has(DROP), "盐块不会激活井底借力箱")

func descend_vault() -> void:
	# 落井后先解队友的双箱配重。下层借力箱必须独立于这两只箱子。
	await ticks(95)
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var start_y: float = anchor.position.y
	await walk(11.4, 0, 35)
	await walk(14.75, 0, 1)
	await walk(11.9, 1, 45)
	await walk(8.9, 1, 35)
	await walk(13.7, 0, 70)
	check(start_y - anchor.position.y > 30, "双箱压盘，沉锚抬升")
	await walk(17.5, 1, 90)
	await walk(24.4, 0, 120)
	await walk(19.5, 0, 75)
	await walk(17.55, 1, 125)

func fire_across() -> void:
	await descend_vault()
	await walk(17.56, 0, 40)
	check(hero.is_on_floor() and absf(hero.position.y - 464) < 1, "在刺坑右缘贴地起冲")
	fire_input(Vector2.RIGHT)
	Input.action_press(&"wr_left")
	await ticks(18)
	Input.action_release(&"wr_left")

func landing_box():
	for box in game.room.by_kind.Crate:
		if box.get_meta("requires_channel", "") == DROP:
			return box
	return null

func without_box() -> void:
	game.enter("A2_11", "from_A2_02")
	await ticks(53)
	await descend()
	await walk(19.1, 0, 40)
	if not check(game.current == "A2_18B" and game.entry == "from_A2_11_chute", "不推箱也能下井"):
		return
	# ANTI_CHEESE: 角色独自落井不触发箱子，贴地空气反冲不能过五格刺坑。
	check(not game.saved_unlocked_channels.has(DROP) and landing_box().collision_layer == 0,
			"空井没有借力点")
	await fire_across()
	check(hero.position.x > 12 * 16 and not game.saved_special_oranges.has("12"), "无箱不能借力取果")

func push_and_cross(slot: String) -> void:
	hero.observed.connect(func(event, _data):
		check(event != "player_damage", "从破盖到取果往返全程无伤"))
	game.enter("A2_02", "from_next")
	await ticks(8)
	await walk(9.3, 0, 40)
	await shoot(Vector2.RIGHT)
	await walk(23.5, 0, 40)
	await shoot(Vector2.DOWN)
	if not check(game.current == "A2_11" and game.entry == "from_A2_02", "破井盖进入盐纹回井"):
		return
	await descend()
	await walk(20.6, 0, 40)
	await walk(16.45, 1, 40)
	var box = game.room.by_kind.Crate[0]
	check(hero.is_on_floor() and hero.position.x < box.position.x and box.collision_layer != 0,
			"跃过井口和骨箱，落在箱子西侧")
	check(hero.half_hearts == hero.health_limit, "推箱前无伤")
	await walk(18.5, 0, 40)
	if not check(game.current == "A2_18B" and game.entry == "from_A2_11_chute", "向东推箱，跟着箱子入下井"):
		return
	check(game.saved_unlocked_channels.has(DROP) and landing_box().collision_layer != 0, "骨箱在井底生效")
	check(DROP in Store.read_save(WORLD, slot).get("saved_unlocked_channels", []), "尚未取果或触坛就已写入测试存档")
	await fire_across()
	check(hero.position.x <= 12 * 16 and hero.half_hearts == hero.health_limit and game.saved_special_oranges.has("12"),
			"背靠骨箱反冲无伤过刺并拾取十二号秘果")

func restart(slot: String) -> void:
	game.free()
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(8)

func revisit(slot: String) -> void:
	await ticks(40)
	fire_input(Vector2.LEFT)
	Input.action_press(&"wr_right")
	await ticks(19)
	Input.action_release(&"wr_right")
	await ticks(12)
	check(hero.position.x > 17 * 16 and hero.half_hearts == hero.health_limit, "取果后借左墙反冲越刺返回")
	await restart(slot)
	check(game.saved_unlocked_channels.has(DROP), "重启后保留落箱记录")
	game.enter("A2_11", "from_A2_02")
	await ticks(8)
	check(game.room.by_kind.Crate[0].collision_layer == 0, "上游不重复刷箱")
	game.enter("A2_18B", "from_A2_11_chute")
	await ticks(8)
	check(landing_box().collision_layer != 0, "下游保留借力点")
