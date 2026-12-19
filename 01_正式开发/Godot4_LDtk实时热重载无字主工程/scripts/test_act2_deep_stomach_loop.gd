extends "res://scripts/test_stomach_loop.gd"
## @playthrough_test

const JellyNiche := preload("res://scripts/jelly_phase_niche.gd")

func result_name() -> String:
	return "ACT2_DEEP_STOMACH_LOOP"

func route_sections() -> Array[Callable]:
	return [locked_shortcuts, explore_chutes, test_anti_cheese_a2_03_cap, enter_deep_stomach, cross_pool, cross_switchbacks,
		cross_ribs, climb_rebound_well, climb_shard_well, open_west_exit, cross_sanctuary,
		visit_balance_gate, ascend_stomach, climb_cap, light_upper_wick, try_locked_gate, light_lower_wick,
		return_to_east, open_side_shortcuts, jelly_beats]

func locked_shortcuts() -> void:
	hero.shrimp_unlocked = true
	# ANTI_CHEESE: 圣殿双向开放不应解锁刺井、顶道两处单向捷径。
	game.enter("A2_25", "lower_93")
	await ticks(5)
	await walk(17.5, 2, 40)
	check(game.current == "A2_25" and game.room.by_kind.Gate[0].visible, "刺井顶口挡住反向虾跳")
	game.enter("A2_91", "tunnel_95")
	await ticks(5)
	await walk(28, 0, 32)
	check(game.current == "A2_91" and hero.position.x > 31 * 16 and game.room.by_kind.Gate[0].visible,
		"从拼镜侧进顶道时，闸门把玩家和压板隔开")

# 从原有出生点开始，试探侧路后必须能回到断池。主路由 enter_deep_stomach 单独覆盖。
func explore_chutes() -> void:
	hero.shrimp_unlocked = true
	game.enter("A2_21", "from_A2_13")
	await ticks(5)
	await walk(18.8, 0, 30)
	# ANTI_CHEESE: 同一落脚点只起跳，不开虾，落回下层而非上层橘子支路。
	await walk(26.0, 1, 20, 64)
	if not check(game.current == "A2_21" and hero.position.y > 22 * 16, "普通跳落回主路"):
		return
	await walk(33.0, 0, 40)
	await walk(10.5, 0, 30, 260)
	if not check(game.current == "A2_21" and hero.position.x < 17 * 16 and hero.position.y > 30 * 16,
			"从下层折回水龛，不得穿入拼镜室"):
		return
	await walk(15.5, 0, 12, 90)
	await walk(19.0, 1, 24, 100)
	await walk(38.0, 0, 40, 240)
	if not check(game.current == "A2_31", "水龛可返回主落井"):
		return
	game.enter("A2_21", "from_A2_13")
	await ticks(5)
	await walk(18.8, 0, 30)
	await walk(26.0, 2, 25, 85)
	await walk(32.5, 1, 20, 70)
	await walk(37.5, 1, 20, 70)
	if not check(game.current == "A2_21" and hero.position.distance_to(Vector2(37.5, 9) * 16) < 8,
			"虾炮反冲登上折肋，抵达橘子"):
		return
	await walk(41.5, 0, 80, 75)
	await walk(38.0, 0, 55, 70)
	if not check(game.current == "A2_31", "上路从东井汇合"):
		return
	game.enter("A2_31", "from_chute")
	await ticks(5)
	await walk(12.0, 0, 25, 80)
	await walk(19.5, 2, 25, 85)
	if not check(game.current == "A2_31" and hero.position.distance_to(Vector2(19.5, 15) * 16) < 8,
			"直井侧跳到观察台的橘子"):
		return
	await walk(24, 0, 65, 70)
	await walk(19.0, 0, 15, 100)
	await walk(14.5, 1, 15, 100)
	await walk(0.0, 0, 12, 250)
	check(game.current == "A2_30" and hero.half_hearts == hero.health_limit, "东侧落水后无伤回到断池")

func enter_deep_stomach() -> void:
	hero.shrimp_unlocked = true
	game.saved_unlocked_channels["badge:pelican"] = true
	game.enter("A2_13C", "from_A2_21")
	await ticks(5)
	await walk(29.5, 0, 35)
	check(game.current == "A2_21" and hero.half_hearts == hero.health_limit, "无伤进入 A2_21")
	await walk(38.0, 0, 48, 480)
	check(game.current == "A2_31" and hero.half_hearts == hero.health_limit, "无伤进入 A2_31")
	await walk(5.5, 0, 55)
	await interact()
	check(game.checkpoint_room == "A2_31", "沿落井主路可在断池前存档")
	await walk(0, 0, 28)
	check(game.current == "A2_30" and hero.half_hearts == hero.health_limit, "无伤进入 A2_30")

func cross_pool() -> void:
	await walk(28.5, 0, 15)
	await walk(25.0, 1, 24)
	await walk(20.5, 2, 24)
	await walk(16.2, 1, 24)
	await walk(15.5, 0, 24)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(16)
	fire_input(Vector2.RIGHT)
	await ticks(22)
	Input.action_release(&"wr_left")
	await ticks(20)
	await walk(1.5, 1, 12)
	await walk(0, 1, 25)
	await walk(0, 1, 30)
	check(game.current == "A2_22" and hero.half_hearts == hero.health_limit, "无伤进入 A2_22")

func cross_switchbacks() -> void:
	await walk(28.8, 0, 24)
	await walk(27.5, 1, 24)
	await walk(25.5, 1, 24)
	await walk(22.5, 2, 24)
	await walk(19.6, 0, 35)
	await walk(15.5, 2, 30)
	Input.action_press(&"wr_left")
	await ticks(20)
	fire_input(Vector2.RIGHT)
	await ticks(32)
	Input.action_release(&"wr_left")
	await ticks(24)
	await walk(0, 1, 30)
	check(game.current == "A2_23" and hero.half_hearts == hero.health_limit, "无伤进入 A2_23")

func cross_ribs() -> void:
	await walk(0, 0, 30)
	await walk(28.3, 1, 32)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(18)
	fire_input(Vector2.RIGHT)
	await ticks(37)
	Input.action_release(&"wr_left")
	await ticks(24)
	await walk(13.0, 2, 30)
	await walk(8.4, 2, 20)
	await walk(2.0, 2, 26)
	await walk(0, 1, 32)
	check(game.current == "A2_24" and hero.half_hearts == hero.health_limit, "无伤进入 A2_24")

func climb_rebound_well() -> void:
	await walk(21.75, 0, 24)
	await walk(15.0, 2, 26)
	await walk(14.5, 1, 24)
	await walk(12.9, 0, 24)
	Input.action_press(&"wr_left")
	fire_input(Vector2.RIGHT)
	await ticks(25)
	Input.action_release(&"wr_left")
	await ticks(35)
	await walk(5.6, 0, 24)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await ticks(7)
	fire_input(Vector2.DOWN)
	await ticks(8)
	await walk(6.5, 0, 32)
	# 先站稳在左侧骨台，下一跳再补一发出井。
	await walk(5.6, 2)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 5.0) < 0.1, "反冲井左台真实落地"):
		return
	await walk(5.6, 2, 16)
	check(game.current == "A2_25" and hero.half_hearts == hero.health_limit, "无伤进入 A2_25")
	await ticks(20)

func climb_shard_well() -> void:
	await walk(9.6, 1, 24)
	await walk(12.7, 2, 36)
	await walk(14.5, 1, 24)
	await walk(18.1, 2, 32)
	await walk(17.0, 0, 24)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(14)
	fire_input(Vector2.RIGHT)
	await ticks(27)
	Input.action_release(&"wr_left")
	await ticks(28)
	await walk(3.7, 0, 24)
	await walk(3.7, 2, 42)
	check(game.current == "A2_26" and hero.half_hearts == hero.health_limit, "无伤进入 A2_26")

func open_west_exit() -> void:
	await walk(21.4, 1, 24)
	await walk(17.7, 2, 24)
	await walk(16.3, 0, 24)
	await walk(11.4, 2, 44)
	await walk(8.3, 1, 38)
	await shoot(Vector2.LEFT)
	await walk(8.45, 0, 24)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(13)
	fire_input(Vector2.LEFT)
	# ANTI_CHEESE: 冷却结束后仍在空中，不能再击碎正下方的中排。
	await ticks(11)
	check(not hero.is_on_floor() and hero._cooldown == 0 and not hero.air_shot_ready
		and game.broken_rocks.A2_26.has(Vector2i(5, 10)), "首发破上排也消耗空中炮")
	fire_input(Vector2.DOWN)
	await ticks(13)
	Input.action_release(&"wr_left")
	await ticks(32)
	if not check(hero.is_on_floor() and hero.position.x < 6 * 16 and not game.broken_rocks.A2_26.has(Vector2i(5, 11)),
			"中排完好，落稳后才能向下打通"):
		return
	await walk(5.5)
	await shoot(Vector2.DOWN)
	await walk(3.8, 0, 24)
	await walk(0, 0, 40)
	check(game.current == "A2_27" and hero.half_hearts == hero.health_limit, "无伤进入 A2_27")

func cross_sanctuary() -> void:
	check(game.room.by_kind.get("KeyDoor", []).is_empty(), "东口不再需要圣殿钥匙")
	await walk(51.5, 1)
	await walk(37.5, 1, 12, 360)
	await walk(27, 0, 12)
	await walk(23.5, 1, 32)
	await walk(20.5, 1, 24, 260)
	await interact()
	check(game.checkpoint_room == "A2_27" and game.room.by_kind.Altar.size() == 1, "从东岸抵达西岸祭坛并存档")
	await walk(19.4)
	fire_input(Vector2.DOWN)
	await walk(17.6, 0, 0)
	fire_input(Vector2.DOWN)
	await ticks(50)
	await walk(14.5, 2, 36)
	if game.current == "A2_27":
		await walk(14.5, 1, 30)
	check(game.current == "A2_28" and game.entry == "from_27" and hero.half_hearts == hero.health_limit,
		"从双暗口无钥匙、无伤连续上行至回升井")
	await ticks(45)

func open_side_shortcuts() -> void:
	game.enter("A2_91", "tunnel_92")
	await ticks(5)
	await walk(29, 0, 25, 350)
	check(game.saved_unlocked_channels.has("A2_91:heart_roof_gate"), "从顶道内侧踩板开门")
	await walk(32, 0, 35)
	check(game.current == "A2_95", "开闸后从顶道进入拼镜室")
	game.enter("A2_93", "lower_23")
	await ticks(5)
	await walk(9.4, 0, 18)
	check(game.saved_unlocked_channels.has("A2_93:stomach_lower_shortcut_gate"), "从碎镜侧踩板开通刺井")
	game.enter("A2_25", "lower_93")
	await ticks(5)
	await walk(17.5, 2, 35)
	check(game.current == "A2_93", "开门后同一虾跳可以通过刺井回程口")

func jelly_beats() -> void:
	for pair in [["A2_92", "from_21"], ["A2_94", "from_93"]]:
		game.enter(pair[0], pair[1])
		await ticks(5)
		var nodes = game.room.get_children().filter(func(node): return node is JellyNiche)
		if not check(nodes.size() == 1, "%s 的水母节奏机关已加载" % pair[0]):
			return
		var niche: JellyNiche = nodes[0]
		if not check(is_equal_approx(niche.beat_seconds, 1.4) and niche.banks.size() == 5, "%s 五块台共用 1.4 秒换相时钟" % pair[0]):
			return
		var phase := niche.active
		for beat in range(1, 5):
			await ticks(21)
			if not check(niche.lit_count == beat and niche.active == (phase if beat < 4 else 1 - phase)
					and (niche.arc_left > 0) == (beat == 4), "%s 每 0.35 秒一拍，只在第四拍放电换相" % pair[0]):
				return
		var shaft: bool = pair[0] == "A2_92"
		if shaft:
			await ticks(49)
			await walk(11.5, 2, 43, 55)
		else:
			await walk(4.35)
			await walk(5.65, 1, 36, 52)
			for i in 170:
				if niche.beat_clock > 2.55:
					break
				await ticks(1)
			await walk(8.9, 1, 26, 55)
		if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 12) < 0.1
				and hero.half_hearts == hero.health_limit, "%s 无伤登上第一块蓝台" % pair[0]):
			return
		var targets := [15.55, 18.4, 15.3, 10.15] if shaft else [11.9, 16.0, 20.35, 24.3]
		var rows := [9, 8, 6, 5] if shaft else [10, 10, 8, 7]
		for i in targets.size():
			for frame in 90:
				if niche.lit_count == 4:
					break
				await ticks(1)
			if not check(niche.lit_count == 4, "等到第四拍才起跳"):
				return
			await walk(targets[i], 1, 19, 50)
			if not check(game.current == pair[0] and hero.is_on_floor() and absf(hero.position.y / 16 - rows[i]) < 0.1
					and hero.half_hearts == hero.health_limit, "%s 无伤落在第 %d 块换相台" % [pair[0], i + 2]):
				return
		if shaft:
			await walk(7.65, 1, 18, 65)
			await walk(5.75)
		else:
			await walk(28, 1, 36, 75)
		check(game.saved_unlocked_channels.has("A2_95:mirror_shard_2" if shaft else "A2_95:mirror_shard_5")
			and hero.half_hearts == hero.health_limit, "%s 无伤取得镜片" % pair[0])

func test_anti_cheese_a2_03_cap() -> void:
	game.enter("A2_03", "from_next", false)
	await ticks(12)
	check(game.current == "A2_03", "进入 A2_03 滴酸梯田")
	hero.shrimp_unlocked = false
	# 从骨台东缘绕下，站到实体井盖上再分别尝试空手与虾炮。
	await walk(9.5)
	await walk(7.5)
	if not check(hero.is_on_floor() and absf(hero.position.y - 224) < 1, "落到井盖"):
		return
	# ANTI_CHEESE: 未获虾灵时无法打碎 A2_03 底部脆岩井盖进入 A2_29
	await shoot(Vector2.DOWN)
	check(game.current == "A2_03" and hero.position.y <= 14.5 * 16, "无虾炮时站在 A2_03 脆岩盖上无法偷鸡落入 A2_29")
	hero.shrimp_unlocked = true
	await shoot(Vector2.DOWN)
	await ticks(48)
	check(game.current == "A2_29", "获虾炮向下击碎 A2_03 脆岩盖可直接落入 A2_29")
	# 恢复出发前的井盖，确保下路实走必须自己从下方破盖。
	game.return_to_altar()
	await ticks(20)
	check(game.broken_rocks.get("A2_03", {}).is_empty(), "下路从井盖完整的存档开始")

func visit_balance_gate() -> void:
	# 先往返肺腔侧口，再从同一座井上行，不重载房间。
	await walk(13.55)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(6)
	fire_input(Vector2.RIGHT)
	await ticks(25)
	Input.action_release(&"wr_left")
	await walk(0, 0, 24, 95)
	if not check(game.current == "A3_07" and game.entry == "from_A2_28", "回升井西口进入肋骨秤门厅"):
		return
	# ANTI_CHEESE: 尚未从肺腔解开双箱闸，门厅不能直通秤台。
	await walk(28, 0, 16, 40)
	check(game.current == "A3_07" and hero.position.x > 31 * 16, "秤闸仍有效")
	await walk(32, 0, 48, 40)
	check(game.current == "A2_28", "门厅能原路退出")

	# 回程贴地直走会被刺击退，从低顶下反冲横越。
	await walk(8.45)
	Input.action_press(&"wr_right")
	jump_input()
	await ticks(6)
	fire_input(Vector2.LEFT)
	await ticks(25)
	Input.action_release(&"wr_right")
	await walk(15.35, 0, 25, 220)
	check(hero.half_hearts == hero.health_limit and hero.is_on_floor(), "从秤门厅无伤回到井底")

func return_to_east() -> void:
	game.enter("A2_27", "from_28")
	await ticks(8)
	await walk(41.5, 1, 24, 360)
	await walk(51.5, 0, 24, 300)
	await walk(56, 2)
	await walk(64)
	check(game.current == "A2_26" and not game.room.pending_keys().has("A2_27:key1"), "无钥匙从西岸返回双暗口")

func climb_cap() -> void:
	await ticks(60)
	await walk(8.5)
	await walk(8.5, 2)
	await walk(8.5, 2, 14)
	await walk(10.6)
	await walk(7.5, 1)
	await walk(7.5, 2, 1)
	if not check(game.current == "A2_03", "从下方抵达井盖"):
		return
	fire_input(Vector2.UP)
	await ticks(98)
	if not check(game.current == "A2_29" and hero.is_on_floor(), "破盖后落回骨台"):
		return
	fire_input(Vector2.DOWN)
	await ticks(19)
	fire_input(Vector2.DOWN)
	await walk(9.75, 0, 24, 60)
	if not check(game.current == "A2_03" and hero.is_on_floor(), "双反冲穿井并落稳在西岸"):
		return
	await walk(5.5, 2)
	await walk(0, 1)
	await walk(0, 0, 36, 350)
	check(game.current == "A2_05", "穿西廊直达圣井")

func ascend_stomach() -> void:
	# 南口至北口连续实走。趁板还没碎，从空侧上升、越过台沿再横移。
	var health: int = hero.half_hearts
	await walk(15.35, 0, 6)
	# ANTI_CHEESE: 本体跳无法跳到第一块易碎板。
	await walk(15.35, 1, 50)
	if not check(hero.is_on_floor() and hero.position.y > 32.9 * 16, "普通跳无法登上落板"):
		return
	const STEPS := [
		[15.35, 4, 17.0, 29, 29],
		[17.5, 3, 20.2, 23, 24],
		[18.0, 4, 16.45, 30, 19],
		[16.5, 8, 15.6, 21, 14],
		[16.6, 9, 19.0, 25, 10],
		[18.7, 10, 16.2, 28, 5],
	]
	for step in STEPS:
		await walk(step[0], 2, step[1])
		await walk(step[2], 0, step[3])
		if not check(game.current == "A2_28" and hero.is_on_floor() and absf(hero.position.y - step[4] * 16) < 0.5
				and hero.half_hearts == health, "无伤落在回升井第 %d 行" % step[4]):
			return
		if step[4] == 10:
			await walk(18.65)
	await walk(15.6, 2, 48)
	check(game.current == "A2_29" and game.entry == "from_28" and hero.half_hearts == health, "从井底连续回升至破盖回环室")
