## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "STOMACH_RETURN_PATHS"

func route_sections() -> Array[Callable]:
	return [key_stair, acid_crossing, pulley_reward]

func key_stair() -> void:
	game.enter("A2_01B", "from_citrus_niche")
	await ticks(8)
	await walk(4.2, 0, 40)
	await walk(8.0, 0, 40)
	await walk(8.7, 0, 40)
	# ANTI_CHEESE: 空手从果龛跌落后不能穿过锁门。
	if not check(game.current == "A2_01B" and game.room.by_kind.KeyDoor[0].collision_layer != 0
			and not game.room.by_kind.KeyDoor[0].unlocked and hero.position.x < 9 * 16, "无钥匙不能从坑底离开"):
		return
	for step in [[6.0, 15], [4.5, 13], [7.4, 11], [7.9, 9], [10.5, 7]]:
		await walk(step[0], 1, 40)
		check(hero.is_on_floor() and absf(hero.position.y - 16 * step[1]) < 1, "空手从坑底登到第 %d 行" % step[1])
	await walk(5.6, 0, 40)
	await walk(8.2, 0, 40)
	await walk(11.0, 0, 40)
	check(game.current == "A2_01" and game.entry == "from_trial", "取钥匙后从底层回贲门")

func acid_crossing() -> void:
	game.enter("A2_01B", "from_fork")
	await ticks(8)
	await walk(27, 0, 40)
	for x in [24.6, 20.6, 16.5]:
		await walk(x, 1, 40)
		check(hero.is_on_floor() and hero.half_hearts == hero.health_limit, "无伤落在酸筏上")
	await walk(15.6, 0, 2)
	await walk(10.6, 1, 40)
	check(not hero.shrimp_unlocked and absf(hero.position.y - 112) < 1, "普通跳越过酸池抵达钥匙台")
	await walk(7, 0, 40)
	await walk(5, 0, 40)
	await walk(8.5, 0, 40)
	await walk(11, 0, 40)
	check(game.current == "A2_01" and game.entry == "from_trial" and hero.half_hearts == hero.health_limit, "从岔路无伤回贲门")

func pulley_reward() -> void:
	game.enter("A2_10", "from_A2_09")
	await ticks(8)
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var tray = game.room.by_kind.CounterweightTray[0]
	var start_y: float = anchor.position.y
	var tray_y: float = tray.position.y
	await walk(5.5, 0, 40)
	# ANTI_CHEESE: 空手不能触发沉锚，仍有一格支撑时也不能抬升托盘。
	await shoot(Vector2.UP)
	check(game.broken_rocks.A2_10.is_empty() and is_equal_approx(anchor.position.y, start_y), "空手不破支撑")
	hero.shrimp_unlocked = true
	await shoot(Vector2.UP)
	await walk(6.5, 0, 40)
	await shoot(Vector2.UP)
	check(game.broken_rocks.A2_10.size() == 2 and is_equal_approx(anchor.position.y, start_y), "最后一格支撑仍承重")
	await walk(7.5, 0, 40)
	await shoot(Vector2.UP)
	await walk(9.2, 0, 40)
	check(anchor.position.y - start_y > 48 and tray_y - tray.position.y > 48, "沉锚带起托盘")
	await walk(12.4, 2, 40)
	await walk(13.3, 0, 40)
	check(hero.is_on_floor() and absf(hero.position.y / 16 - 10.1) < 0.1, "站稳升起的托盘")
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(6)
	await walk(15.3, 0, 40)
	await walk(17.3, 0, 40)
	await walk(21, 1, 40)
	await walk(21.5, 0, 40)
	await walk(23.5, 2, 40)
	check(game.current == "A2_10" and game.saved_special_oranges.has("11")
			and hero.half_hearts == hero.health_limit, "从托盘穿过上层窄廊取得十一号秘果")
