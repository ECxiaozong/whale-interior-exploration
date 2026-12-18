extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 东廊现为两侧隔开的果龛。东塔钥匙开的是前厅西门。

const EAST_KEY := "a2_15_13b_key"

func result_name() -> String:
	return "A2_13A_EAST_SHORTCUT"

func route_sections() -> Array[Callable]:
	return [approach_from_hall, try_locked_door, start_east_tower, take_east_key, revisit_shortcut]

func press_e() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await ticks(2)

# 东廊和东塔的锚各由两列脆岩托住，逐列打掉下层和上层。
func raise_tray(x: float, first_jump := 0) -> bool:
	var tray: Node2D = game.room.by_kind.CounterweightTray[0]
	var start_y := tray.position.y
	for column in 2:
		await walk(x, first_jump if column == 0 else 0)
		await shoot(Vector2.RIGHT)
		await walk(x)
		jump_input()
		await ticks(6)
		await shoot(Vector2.RIGHT)
		if column == 0 and not check(is_equal_approx(tray.position.y, start_y), "余下一列脆岩仍能承重"):
			return false
	return check(tray.position.y < start_y - 1.8 * 16, "破完锚底两列脆岩，托盘上升")

func approach_from_hall() -> void:
	game.enter("A2_13A", "from_A2_13")
	hero.shrimp_unlocked = true
	await ticks(30)
	if not await raise_tray(18.3, 1):
		return
	await walk(22.5, 1)
	var orange: Area2D = hero.nearby_orange()
	if not check(game.current == "A2_13A" and orange != null, "跨过沉锚到达红橘"):
		return
	await press_e()
	check(not orange.visible, "在东廊按 E 可吃掉红橘")
	# ANTI_CHEESE: 不能从南井一侧翻过或轰穿果龛隔墙。
	await walk(32, 2, 12, 80)
	await shoot(Vector2.RIGHT)
	await walk(32, 0, 12, 80)
	check(game.current == "A2_13A" and hero.position.x < 24 * 16
		and not game.saved_special_oranges.has("24"), "未绕塔不能从红橘侧直取秘果")

func try_locked_door() -> void:
	game.enter("A2_13B", "from_A2_15")
	await ticks(80)
	await walk(12.5)
	var door = game.room.by_kind.KeyDoor[0]
	# ANTI_CHEESE: 无钥匙时，贴门跳跃、交互和虾炮均不能开门。
	await walk(0, 0, 12, 60)
	if not check(door.channel == EAST_KEY and absf(hero.position.x - 9.4 * 16) < 1, "无钥匙止步于前厅锁门"):
		return
	await walk(0, 1, 12, 60)
	await press_e()
	var hits: Array = []
	hero.shot_fired.connect(func(direction, target, _recoil): hits.append([direction, target]), CONNECT_ONE_SHOT)
	await shoot(Vector2.LEFT)
	check(hits == [[Vector2.LEFT, door]], "虾炮确实命中锁门")
	await walk(0, 0, 12, 60)
	check(game.current == "A2_13B" and not door.unlocked and door.collision_layer != 0
		and hero.position.x >= 9 * 16, "无钥匙不能穿过前厅西门")

func start_east_tower() -> void:
	game.enter("A2_15", "from_A2_16")
	await ticks(48)

func wait_for_tower_gap() -> void:
	var jelly: Area2D = game.room.by_kind.ElectricJelly[0]
	for frame in 480:
		if jelly.position.y > 8.35 * 16:
			return
		await physics_frame
	check(false, "东塔水母未让开上层入口")

func take_east_key() -> void:
	if not await raise_tray(22.8):
		return
	if not check(game.room.channels.has("a2_15_finish"), "破岩时点亮东塔紫烛"):
		return
	await walk(17.6)
	await wait_for_tower_gap()
	await walk(15.55, 2, 0)
	await walk(12.6, 0, 14)
	await walk(8.5, 1)
	if not check(game.current == "A2_15" and game.room.pending_keys().has(EAST_KEY), "从东塔上层宝箱取得前厅钥匙"):
		return
	await walk(12.8)
	await wait_for_tower_gap()
	await walk(17.4, 1)
	await walk(15.5)
	if not check(game.current == "A2_15" and not hero.drop_supports().is_empty(), "从抬起的托盘下方走到井底瓣膜"):
		return
	await drop_through_membrane()
	await ticks(65)
	check(game.current == "A2_13B" and game.entry == "from_A2_15" and game.room.pending_keys().has(EAST_KEY),
		"携钥匙从东塔下行到前厅")

func revisit_shortcut() -> void:
	await walk(12.5)
	await walk(9.5)
	var door = game.room.by_kind.KeyDoor[0]
	if not check(door.unlocked and door.collision_layer == 0 and not game.room.pending_keys().has(EAST_KEY),
			"靠近锁门后消耗东塔钥匙并解除碰撞"):
		return
	await walk(0)
	if not check(game.current == "A2_13A" and game.entry == "from_A2_13B", "从前厅西口走入东廊果龛"):
		return
	await walk(28)
	check(game.saved_special_oranges.has("24"), "从果龛取得二十四号奇异橘")
	await walk(32)
	if not check(game.current == "A2_13B" and game.entry == "from_A2_13A", "取果后经原门返回前厅"):
		return
	door = game.room.by_kind.KeyDoor[0]
	check(door.unlocked and not door.visible and door.collision_layer == 0, "换房后门锁保持开启")
	await walk(14.5, 0, 90)
	check(game.current == "A2_13B" and not hero.drop_supports().is_empty(), "从西侧穿过已开锁门，在南井口站稳")
