## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "ACT2_RETURN_LOCKS"

func route_sections() -> Array[Callable]:
	return [west_niche, candle_shaft, separate_towers, pulley_return, lower_tray_limit]

func candle_shaft() -> void:
	game.enter("A2_14", "from_A2_17")
	hero.shrimp_unlocked = true
	await ticks(48)
	await drop_through_membrane()
	await ticks(42)
	# ANTI_CHEESE: 原地连发不能从井底穿过回程瓣膜绕开首烛。
	for x in [9.5, 8.5, 10.5, 11.5]:
		await walk(x)
		if not check(absf(hero.position.x - x * 16) < 3 and absf(hero.position.y - 12 * 16) < 1, "走到西塔井底起跳点"):
			return
		fire_input(Vector2.DOWN)
		await ticks(16)
		fire_input(Vector2.DOWN)
		await ticks(56)
		await walk(x, 2)
		if not check(game.current == "A2_14" and not game.room.by_kind.PurpleCandle[0].get_meta("lit", false)
				and absf(hero.position.y - 12 * 16) < 1, "未点烛不能由井底反冲上悬阁"):
			return

func pulley_return() -> void:
	game.reset_save_and_restart()
	game.enter("A2_18", "from_A2_19")
	await ticks(48)
	hero.shrimp_unlocked = true
	var hp: int = hero.half_hearts
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var gate = game.room.by_kind.Gate[0]
	await walk(8.35, 0, 36)
	check(gate.collision_layer != 0, "未踩板时西闸关闭")
	await walk(10, 1, 40)
	await walk(12.5, 1)
	await walk(11.5)
	await walk(13.5)
	for x in [14.5, 15.5]:
		await walk(x)
		for layer in 2:
			# ANTI_CHEESE: 仍有支撑时，不能提前沉锚。
			if not check(is_zero_approx(anchor.travel), "最后一块支撑断裂前锚不下沉"):
				return
			if layer == 1:
				jump_input()
				await ticks(10)
			await shoot(Vector2.UP)
	await walk(12.55)
	await walk(11.5, 1)
	await walk(10, 1)
	await walk(12.5, 1)
	await ticks(440)
	if not check(game.current == "A2_18" and game.broken_rocks.A2_18.size() == 4
			and game.room.by_kind.Plate[0].get_meta("down")
			and gate.collision_layer == 0, "离开深坑后，沉锚独立压住深板开闸"):
		return
	# 等下一滴酸落地，避免把能否过闸和进房时的滴酸相位绑在一起。
	var drip = game.room.by_kind.Act2AcidDrop[0]
	for frame in 200:
		if not drip.get_meta("landed"):
			break
		await physics_frame
	if not check(await wait_for_drop(), "锚井滴酸落地后起跳"):
		return
	await ticks(10)
	await walk(16.55, 1, 40)
	await walk(19.5, 1, 32)
	await walk(23.65, 2, 36)
	await walk(26, 1, 28)
	await walk(32)
	check(game.current == "A2_12" and game.entry == "from_A2_18_service" and hero.half_hearts == hp,
			"托盘升起后，仍能无伤越酸回到圣堂")

func lower_tray_limit() -> void:
	# ANTI_CHEESE: 实测旧走法。从低托盘连发两次，达不到抬高后的果龛。
	game.reset_save_and_restart()
	game.enter("A2_10", "from_A2_09")
	hero.shrimp_unlocked = true
	await ticks(18)
	await walk(12.4)
	await walk(17, 1)
	await walk(18.1)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 14) < 0.1, "站稳未抬升的托盘"):
		return
	fire_input(Vector2.DOWN)
	await ticks(21)
	fire_input(Vector2.DOWN)
	var peak: float = hero.position.y
	for frame in 60:
		await physics_frame
		peak = minf(peak, hero.position.y)
	check(game.current == "A2_10" and not game.saved_special_oranges.has("11")
			and game.broken_rocks.A2_10.is_empty() and is_zero_approx(game.room.by_kind.CounterweightAnchor[0].travel)
			and peak > 4 * 16 and peak < 9 * 16, "实射两次仍低于果龛台面")

func west_niche() -> void:
	game.enter("A2_13", "from_A2_12")
	hero.shrimp_unlocked = true
	await ticks(15)
	await walk(2.5)
	await walk(2.5, 2, 0)
	await walk(5.5)
	check(game.current == "A2_13" and hero.nearby_orange() != null, "柔肉井西龛可取红橘")
	await walk(2.5)
	await walk(0)
	check(game.current == "A2_12" and game.entry == "from_A2_13", "从西龛安全退回圣堂")

func separate_towers() -> void:
	game.enter("A2_14", "from_A2_17")
	await ticks(48)
	await drop_through_membrane()
	await ticks(42)
	# ANTI_CHEESE: 西塔与东塔不再横向直通，不能绕过两间三烛房。
	await walk(32)
	if not check(game.current == "A2_14" and hero.position.x < 27 * 16, "初访不能从西塔直穿东塔"):
		return
	# 东塔需经盲囊进入，旧横廊已经封闭。
	game.enter("A2_15", "from_A2_16")
	await ticks(48)
	await walk(0, 1, 18, 100)
	check(game.current == "A2_15" and not game.saved_special_oranges.has("24"), "不能从东塔直接穿回西塔或取果")
