extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 验证第2幕深胃闭环（A2_13C -> A2_21..26 / 91..95 -> A2_93 -> A2_27/28/29 -> A2_03）真实连通、机关与防偷鸡。

func result_name() -> String:
	return "ACT2_DEEP_STOMACH_LOOP"

func route_sections() -> Array[Callable]:
	return [
		wait_world_ready,
		test_anti_cheese_a2_03_cap,
		test_boss_descent_and_wings,
		test_lower_loop_and_hub,
		test_sanctuary_and_western_ascent,
	]

func wait_world_ready() -> void:
	for _i in 240:
		if game.current == "A1_01" and is_instance_valid(game.room):
			break
		await physics_frame
	await ticks(6)
	check(game.rooms.has("A2_27") and game.rooms.has("A2_28") and game.rooms.has("A2_29"), "正式大世界已加载新建 A2_27/28/29")

func test_anti_cheese_a2_03_cap() -> void:
	game.enter("A2_03", "from_next", false)
	await ticks(12)
	check(game.current == "A2_03", "进入 A2_03 滴酸梯田")
	hero.shrimp_unlocked = false
	await walk(7.5, 0, 12)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(28)
	Input.action_release(&"wr_down")
	# ANTI_CHEESE: 未获虾灵时无法打碎 A2_03 底部脆岩井盖进入 A2_29
	await shoot(Vector2.DOWN)
	check(game.current == "A2_03" and hero.position.y <= 14.5 * 16, "无虾炮时站在 A2_03 脆岩盖上无法偷鸡落入 A2_29")
	hero.shrimp_unlocked = true
	await shoot(Vector2.DOWN)
	await ticks(48)
	check(game.current == "A2_29", "获虾炮向下击碎 A2_03 脆岩盖可直接落入 A2_29")

func test_boss_descent_and_wings() -> void:
	game.enter("A2_13C", "from_A2_21", false)
	await ticks(10)
	await walk(29.4, 0, 36)
	check(game.current == "A2_21", "Boss 房 A2_13C 底部出口落入逻辑起点 A2_21")
	game.enter("A2_21", "from_95", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_95" and game.room.by_kind.SpecialOrange.size() == 1, "A2_21 西口连通心形拼镜圣殿 A2_95（含奇异橘子 #3）")
	await walk(31.2, 0, 24)
	check(game.current == "A2_21", "A2_95 东口回连 A2_21")
	game.enter("A2_21", "from_22", false)
	await ticks(8)
	await walk(7.5, 0, 12)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(28)
	Input.action_release(&"wr_down")
	check(game.current == "A2_22", "A2_21 底口直落 A2_22")
	game.enter("A2_22", "from_91", false)
	await ticks(8)
	await walk(31.2, 0, 24)
	check(game.current == "A2_91" and game.room.by_kind.ToggleSwitch.size() >= 1 and game.room.by_kind.ElectricJelly.size() >= 1, "A2_22 东口连通 A2_91 黄红换相室")
	await walk(0.2, 0, 24)
	check(game.current == "A2_22", "A2_91 西口回连 A2_22")
	game.enter("A2_22", "from_92", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_92", "A2_22 西口连通 A2_92 蓝紫顶井")
	game.enter("A2_22", "from_23", false)
	await ticks(8)
	await walk(15.5, 0, 8)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(36)
	Input.action_release(&"wr_down")
	check(game.current == "A2_23", "A2_22 底口直落 A2_23")

func test_lower_loop_and_hub() -> void:
	game.enter("A2_23", "from_24", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_24", "A2_23 西口连通 A2_24")
	game.enter("A2_24", "from_25", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_25", "A2_24 西口连通 A2_25")
	game.enter("A2_25", "from_26", false)
	await ticks(8)
	await walk(7.5, 2, 36)
	check(game.current == "A2_26", "A2_25 顶口回升连通逻辑终点枢纽 A2_26")
	game.enter("A2_26", "from_93", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_93", "A2_26 西口连通 A2_93 左暗室")
	# ANTI_CHEESE: 未踩 A2_93 压板前，A2_94 顶井回程闸门保持锁闭
	game.enter("A2_94", "from_25", false)
	await ticks(16)
	var ret_gate: Node2D = game.room.by_kind.Gate[0]
	check(is_instance_valid(ret_gate) and ret_gate.visible, "未踩 A2_93 压板前 A2_94 顶井回程闸门不可开启")
	check(game.room.by_kind.ElectricJelly.size() >= 1 and game.room.by_kind.ToggleBlock.size() == 4, "A2_94 电水母蓝紫相位室正常加载")
	await walk(31.2, 0, 24)
	check(game.current == "A2_25", "A2_94 东口回连 A2_25")

func test_sanctuary_and_western_ascent() -> void:
	game.enter("A2_93", "from_27", false)
	await ticks(8)
	await walk(0.2, 0, 24)
	check(game.current == "A2_27", "A2_93 西口接入新建深胃蓝泪圣殿 A2_27")
	await walk(23.5, 0, 12, 500)
	await walk(20.5, 1, 24, 260)
	check(hero.try_interact_altar(), "抵达并交互 A2_27 深胃古神祭坛")
	await ticks(6)
	check(game.checkpoint_room == "A2_27" and game.room.by_kind.Altar.size() == 1, "A2_27 蓝泪圣殿古神祭坛存档生效")
	game.enter("A2_27", "from_28", false)
	await ticks(8)
	await walk(14.5, 2, 36)
	if game.current == "A2_27":
		await walk(14.5, 1, 30)
	check(game.current == "A2_28", "A2_27 顶口直连 A2_28")
	game.enter("A2_28", "from_29", false)
	await ticks(8)
	await walk(14.5, 2, 36)
	if game.current == "A2_28":
		await walk(14.5, 1, 30)
	check(game.current == "A2_29", "A2_28 顶口直连 A2_29")
	game.enter("A2_29", "from_A2_03", false)
	await ticks(8)
	await walk(6.5, 2, 36)
	if game.current == "A2_29":
		await walk(6.5, 1, 30)
	check(game.current == "A2_03", "A2_29 顶口对齐 A2_03 破盖回归")
