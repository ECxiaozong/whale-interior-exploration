## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "STOMACH_RETURN_PATHS"

func route_sections() -> Array[Callable]:
	return [key_stair, acid_crossing, niche_dash, pulley_reward, check_niche_return]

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
	await walk(6.0, 1, 40)
	await walk(4.5, 1, 40)
	await walk(1.5, 1, 40, 54)
	check(game.current == "A2_01B" and absf(hero.position.y - 11 * 16) < 1, "坑底最高一级不能普通跳上暗龛")
	await walk(4.7, 0, 30)
	await walk(8.5, 1, 40)
	await walk(10.5, 1, 40)
	check(game.room.by_kind.KeyChest[0].opened, "失足后仍能沿右侧折返取钥匙")
	await walk(5.6, 0, 40)
	await walk(8.2, 0, 40)
	await walk(11.0, 0, 40)
	check(game.current == "A2_01" and game.entry == "from_trial", "取钥匙后从底层回贲门")

func reach_key() -> void:
	game.enter("A2_01B", "from_fork")
	await ticks(8)
	await walk(27, 0, 40)
	for x in [24.6, 20.6, 16.5]:
		await walk(x, 1, 40)
		check(hero.is_on_floor() and hero.half_hearts == hero.health_limit, "无伤落在酸筏上")
	await walk(15.6, 0, 2)
	await walk(10.6, 1, 40)
	check(not hero.shrimp_unlocked and absf(hero.position.y - 112) < 1, "普通跳越过酸池抵达钥匙台")

func acid_crossing() -> void:
	await reach_key()
	# ANTI_CHEESE: 走出钥匙台再利用宽限帧跳，仍够不到左上岩檐。
	await walk(9.1, 0, 2)
	Input.action_press(&"wr_left")
	await ticks(11)
	jump_input()
	await ticks(62)
	Input.action_release(&"wr_left")
	check(game.current == "A2_01B" and hero.position.y > 10 * 16, "空手不能从钥匙台越过竖井")
	await walk(5, 0, 40)
	await walk(8.5, 0, 40)
	await walk(11, 0, 40)
	check(game.current == "A2_01" and game.entry == "from_trial" and hero.half_hearts == hero.health_limit, "从岔路无伤回贲门")

func niche_dash() -> void:
	await reach_key()
	hero.shrimp_unlocked = true
	await walk(9.1, 0, 2)
	Input.action_press(&"wr_left")
	jump_input()
	await ticks(18)
	fire_input(Vector2.RIGHT)
	await ticks(54)
	Input.action_release(&"wr_left")
	check(game.current == "A2_02" and game.entry == "from_acid_steps", "向右开虾，反冲进左上藏橘暗龛")
	await walk(32, 0, 36)
	check(game.current == "A2_01B" and hero.is_on_floor() and absf(hero.position.y - 7 * 16) < 1, "暗龛可原路退回岩檐")
	hero.shrimp_unlocked = false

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
	await walk(15.4, 2, 30)
	await walk(17.4, 2, 36)
	check(hero.is_on_floor() and absf(hero.position.y / 16 - 10.1) < 0.1 and absf(hero.position.x - tray.position.x) < 16, "站稳升起的托盘")
	await walk(18.1)
	fire_input(Vector2.DOWN)
	await ticks(21)
	fire_input(Vector2.DOWN)
	await ticks(11)
	await walk(23.5)
	check(game.current == "A2_10" and game.saved_special_oranges.has("11")
			and hero.half_hearts == hero.health_limit, "从托盘穿过上层窄廊取得十一号秘果")

func check_niche_return() -> void:
	# ANTI_CHEESE: 旧西井已封闭。取得果实后从原路回到落管。
	await walk(32, 2, 24, 70)
	check(game.current == "A2_10" and hero.position.x < 26 * 16, "秘果龛东侧封墙不能穿越")
	await walk(17.4)
	await walk(21.4, 1)
	await walk(22.5)
	check(game.current == "A2_12" and game.entry == "from_A2_10", "从果龛退回落管进入圣堂外厅")
