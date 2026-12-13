## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const WEST_KEY := "a2_13_to_13a_key"

func result_name() -> String:
	return "ACT2_RETURN_LOCKS"

func route_sections() -> Array[Callable]:
	return [west_key, candle_return, middle_passage, candle_shaft, tower_link, pulley_return, skilled_orange]

func candle_shaft() -> void:
	game.enter("A2_14", "from_A2_13")
	hero.shrimp_unlocked = true
	await ticks(16)
	await walk(16.5, 2)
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
		if not check(game.current == "A2_14" and not game.room.channels.has("a2_14_exit")
				and absf(hero.position.y - 12 * 16) < 1, "未点烛不能由井底反冲上悬阁"):
			return

func pulley_return() -> void:
	game.reset_save_and_restart()
	game.enter("A2_19", "from_A2_20")
	await ticks(48)
	await climb_return_wells()
	if not check(game.current == "A2_18", "从折返井进入观潮厅"):
		return
	hero.shrimp_unlocked = true
	var hp: int = hero.half_hearts
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var gate = game.room.by_kind.Gate[0]
	await walk(8.35, 0, 36)
	check(gate.collision_layer != 0, "未踩板时东闸关闭")
	await walk(10, 1, 40)
	await walk(12.5, 1)
	await walk(11.5)
	await walk(13.5)
	for x in [14.5, 15.5]:
		await walk(x)
		for layer in 3:
			# ANTI_CHEESE: 仍有支撑时，不能提前沉锚。
			if not check(is_zero_approx(anchor.travel), "最后一块支撑断裂前锚不下沉"):
				return
			if layer == 2:
				jump_input()
				await ticks(10)
			await shoot(Vector2.UP)
	await walk(12.55)
	await walk(11.5, 1)
	await walk(10, 1)
	await walk(12.5, 1)
	await ticks(440)
	if not check(game.current == "A2_18" and game.broken_rocks.A2_18.size() == 6
			and not game.room.entities["127"].get_meta("down") and game.room.entities["121"].get_meta("down")
			and gate.collision_layer == 0, "离开深坑且西板六秒超时后，沉锚独立压住深板开闸"):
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
			"托盘升起后，仍能无伤越酸穿闸回到圣堂")

func skilled_orange() -> void:
	# 当前用例关闭存档，单独验证未取钥匙时的高阶走法。
	game.reset_save_and_restart()
	game.enter("A2_10", "from_A2_09")
	hero.shrimp_unlocked = true
	await ticks(18)
	await walk(12.4)
	await walk(17, 1)
	await walk(19.51)
	if not check(not game.saved_special_oranges.has("11"), "从落管下方进场时秘果尚在"):
		return
	fire_input(Vector2.DOWN)
	await ticks(22)
	fire_input(Vector2.DOWN)
	await ticks(17)
	await walk(21.5)
	await walk(23.5, 2, 60)
	if not check(game.current == "A2_10" and game.saved_special_oranges.has("11")
			and game.broken_rocks.A2_10.is_empty() and is_zero_approx(game.room.by_kind.CounterweightAnchor[0].travel),
			"高手可借两次反冲登上果廊，无需启动沉锚"):
		return
	# ANTI_CHEESE: 取果不会解锁西井门。
	await walk(32)
	await walk(9)
	check(game.current == "A2_13A" and hero.position.x < 5 * 16
			and not game.room.by_kind.KeyDoor[0].unlocked, "无钥匙仍止步西井门外")

func west_key() -> void:
	game.enter("A2_13", "from_A2_12")
	hero.shrimp_unlocked = true
	await ticks(15)
	await walk(2.5)
	await walk(2.5, 2, 0)
	await walk(5.5)
	if not check(game.room.pending_keys().has(WEST_KEY), "登上柔肉井西龛取钥匙"):
		return
	await walk(2.5)
	await walk(10.5)
	await walk(10.5, 2)
	await walk(12.5, 2)
	await walk(14.12)
	jump_input()
	await ticks(3)
	fire_input(Vector2.DOWN)
	await walk(12.5, 0, 0)
	await ticks(1)
	if not check(game.current == "A2_13A" and game.room.pending_keys().has(WEST_KEY), "携钥匙攀入东廊"):
		return
	fire_input(Vector2.DOWN)
	await walk(23.5)
	# ANTI_CHEESE: 西井钥匙不能跳过四间暗室直达鹈鹕前厅。
	await walk(32, 0, 30, 250)
	if not check(game.current == "A2_13A" and hero.position.x < 25 * 16 and game.room.pending_keys().has(WEST_KEY), "东闸挡住玩家且不消耗钥匙"):
		return
	await walk(17.5)
	await walk(17.55, 2)
	await walk(13.55)
	await walk(9.5, 1)
	await walk(7.5, 2)
	await walk(7.5, 2, 0)
	await walk(0)
	if not check(game.current == "A2_10" and not game.saved_special_oranges.has("11"), "西井解锁后通往秘果窗，入场不自动拾取"):
		return
	await walk(23.5)
	check(game.saved_special_oranges.has("11"), "从果廊取十一号秘果")
	await walk(32)
	check(game.current == "A2_13A" and game.room.by_kind.KeyDoor[0].unlocked, "折返后西井门保持开启")

func leave_pool() -> void:
	await walk(7, 0, 10, 420)
	await walk(5, 2)
	await walk(-1)

func candle_return() -> void:
	game.enter("A2_13C", "from_A2_13B")
	await ticks(75)
	await leave_pool()
	if not check(game.current == "A2_13" and game.entry == "from_A2_13C", "未点烛从左岸进入回程门外"):
		return
	# ANTI_CHEESE: 未点烛不能穿门，也不能被夹在门与接缝之间。
	await walk(-1)
	if not check(game.current == "A2_13" and hero.position.x > 24 * 16, "未点烛不能进入柔肉井"):
		return
	await walk(32)
	if not check(game.current == "A2_13C" and game.entry == "from_A2_13", "门外可原路退回圣殿"):
		return
	await walk(25.55, 0, 24, 420)
	await walk(26.75, 2)
	await shoot(Vector2.UP)
	if not check(game.saved_unlocked_channels.has("candle_sync:foregut_underflow"), "右岸点烛写入跨房解锁状态"):
		return
	await leave_pool()
	await walk(18)
	check(game.current == "A2_13" and game.room.channels.has("foregut_underflow") and hero.position.x < 19 * 16, "点烛后从左岸穿门回到柔肉井")

func middle_passage() -> void:
	game.enter("A2_18", "from_A2_18B")
	await ticks(30)
	# 从西岸直行过缺口。贴着低门楣起跳反而会跌入下厅。
	await walk(16.4)
	await walk(24)
	if not check(game.current == "A2_18" and hero.position.x > 23 * 16
			and absf(hero.position.y - 8 * 16) < 1, "从西岸走入中层一格暗道"):
		return
	await walk(32)
	if not check(game.current == "A2_12" and game.entry == "from_A2_18_mid", "观潮厅中层窄道接入圣堂中层"):
		return
	await walk(5)
	if not check(hero.position.x > 4.5 * 16 and absf(hero.position.y - 11 * 16) < 1, "从暗道落到圣堂木板"):
		return
	await walk(2.5)
	await walk(2.5, 1)
	await walk(0, 1)
	if not check(game.current == "A2_18" and game.entry == "from_A2_12_mid", "从圣堂木板跳入竖井，回到观潮厅中层"):
		return
	await walk(21)
	await walk(15.5, 1)
	check(game.current == "A2_18" and absf(hero.position.x - 15.5 * 16) < 3
			and absf(hero.position.y - 7 * 16) < 1, "穿完整条暗道回到西岸，未掉进下厅")

func tower_link() -> void:
	game.enter("A2_14", "from_A2_13")
	await ticks(16)
	await walk(16.5, 2)
	# ANTI_CHEESE: 西塔初访不能直接从东口跳过两间三烛房。
	await walk(32)
	if not check(game.current == "A2_14" and hero.position.x < 27 * 16, "初访不能从西塔直穿东塔"):
		return
	# 从塔冠落下，点烛后跳过通往前厅的井口，向西涉水。
	game.enter("A2_15", "from_A2_16")
	await ticks(48)
	await walk(20.5)
	await walk(21.5)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(32)
	Input.action_release(&"wr_down")
	await shoot(Vector2.LEFT)
	await walk(16.8, 0, 0)
	await walk(13.5, 1, 0)
	await walk(6.5)
	await walk(4.5, 1)
	await walk(0)
	if not check(game.current == "A2_14" and game.entry == "from_A2_15", "从东塔涉水绕到横闸背面"):
		return
	await walk(29.5)
	if not check(pull_lever("a2_14_east_shortcut"), "从闸后开启两塔横廊"):
		return
	await walk(25)
	check(hero.position.x < 27 * 16, "开闸后能走进西塔")
	await walk(32)
	check(game.current == "A2_15" and game.entry == "from_A2_14", "可由横廊回到东塔")
