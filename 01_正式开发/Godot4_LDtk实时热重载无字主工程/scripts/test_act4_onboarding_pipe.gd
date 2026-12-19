## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 沿用心房的听拍输入和通用回放器的释放、停音及孤立节点检查。

func result_name() -> String:
	return "ACT4_ONBOARDING_PIPE"

func route_sections() -> Array[Callable]:
	if "--east-first" in OS.get_cmdline_user_args():
		return [east_return]
	return [opening_drum, shrine_pipe, hub_plug, anchor_lab]

func opening_drum() -> void:
	game.enter("A4_03", "from_A4_02")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	hero.octopus_unlocked = false
	await ticks(12)
	var drum = game.room.by_kind.Act4Pulse[0]
	check(drum.fields.score == "call" and drum.position.y + drum.floor_y + 4 == 14 * 16, "鼓脚与地面齐平")
	await walk(19)
	await answer([[4], [0, 4]])
	if not check(game.room.channels.has("perm_call"), "两句回奏打开西闸"):
		return
	# 三格口在第二行收为两格，走到井心松开左键。
	await walk(7.5, 0, 95)
	check(game.current == "A4_04" and game.entry == "from_A4_03" and hero.is_on_floor()
		and hero.position.y > 13 * 16 and not hero.octopus_unlocked, "自然落井抵达圣龛")

func try_recoil() -> float:
	var peak: float = hero.position.y
	jump_input()
	for frame in 110:
		if frame == 16:
			fire_input(Vector2.DOWN)
		await physics_frame
		peak = minf(peak, hero.position.y)
	return peak

func shrine_pipe() -> void:
	# ANTI_CHEESE: 在黏液井底起跳并开炮，再尝试吸附回爬。
	await walk(7.5)
	var peak := await try_recoil()
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(170)
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	if not check(game.current == "A4_04" and peak > 2 * 16 and peak < 12 * 16
			and hero.is_on_floor() and hero.position.y > 13 * 16, "不能沿黏液井退回鼓厅"):
		return
	# ANTI_CHEESE: 先路过祭坛不交互，贴紧右壁测试竖管全程最高点。
	await walk(16.55)
	if not check(hero.position.x >= 16.4 * 16 and not hero.octopus_unlocked, "未授能已对准管口"):
		return
	peak = await try_recoil()
	if not check(peak > 5 * 16 and peak < 12 * 16 and hero.is_on_floor(), "跳射不能登上弯管"):
		return
	await walk(12)
	await interact()
	await ticks(125)
	if not check(hero.octopus_unlocked and game.checkpoint_room == "A4_04", "祭坛授予章鱼"):
		return
	# ANTI_CHEESE: 已授能时能吸住井座，但不能沿左侧黏液继续上行。
	await walk(7.45)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	peak = hero.position.y
	for frame in 170:
		await physics_frame
		peak = minf(peak, hero.position.y)
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	await ticks(40)
	if not check(peak > 10 * 16 and peak < 12 * 16 and game.current == "A4_04", "黏液截断攀爬"):
		return
	# 从平地到弯管全程不跳，抵达管顶后松吸附，沿管底往东走。
	await walk(16.55)
	await climb_to_bend()
	Input.action_release(&"wr_cling")
	if not check(hero.position.y <= 5 * 16 and floori(hero.position.x / 16) == 16, "只吸附上行到弯头"):
		return
	await walk(22)
	if not check(hero.position.x >= 22 * 16 and hero.position.y <= 5 * 16, "横穿一格高管道"):
		return
	await walk(27)
	check(hero.is_on_floor() and hero.position.y > 13 * 16, "东井落地")
	# 回访从东井贴左墙，原路回到底，再保持吸附走另一种转弯。
	await walk(25.4)
	await climb_bend(&"wr_left")
	await walk(16.45)
	if not check(hero.is_on_floor() and hero.position.y > 13 * 16, "东井反向爬回祭坛"):
		return
	await walk(16.55)
	await climb_bend(&"wr_right")
	await walk(32)
	check(game.current == "A4_05" and game.entry == "from_A4_04", "进入轻栓祭坛庭")

func climb_to_bend() -> void:
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for frame in 180:
		await physics_frame
		if hero.position.y <= 5 * 16:
			break
	Input.action_release(&"wr_up")

func climb_bend(direction: StringName) -> void:
	await climb_to_bend()
	Input.action_press(direction)
	await ticks(50)
	Input.action_release(direction)
	Input.action_release(&"wr_cling")
	check(hero.position.y <= 5 * 16 and hero.position.x > 18 * 16 and hero.position.x < 24 * 16, "吸附转过弯头")

func hub_plug() -> void:
	await walk(8)
	await interact()
	check(game.checkpoint_room == "A4_05", "普通祭坛存档")
	await walk(17.55)
	var plug = game.room.by_kind.LoosePlug[0]
	Input.action_press(&"wr_cling")
	await ticks(5)
	check(hero._grip == plug and game.room.by_kind.Gate[0].visible, "吸住轻栓尚未拔出")
	Input.action_press(&"wr_left")
	await ticks(12)
	Input.action_release(&"wr_left")
	Input.action_release(&"wr_cling")
	check(plug.collision_layer == 0 and game.room.channels.has("perm_hub_plug"), "向左拔出轻栓")
	await ticks(24)
	if not check(not game.room.by_kind.Gate[0].visible, "拔栓信号传到东闸"):
		return
	if "--reflux" in OS.get_cmdline_user_args():
		await walk(14.55)
		await drop_valve()
		await ticks(70)
		if not check(game.current == "A4_09" and game.entry == "from_A4_05", "穿膜进入回流井"):
			return
		await walk(14.45)
		await climb_left_wall()
		if not check(game.current == "A4_05" and game.entry == "from_A4_09", "向上穿膜回到庭内"):
			return
	await walk(32)
	check(game.current == "A4_07" and game.entry == "from_A4_05", "进入重锚拔河实验室")

func anchor_lab() -> void:
	await walk(11.55)
	var anchor = game.room.by_kind.HeavyAnchor[0]
	var gate = game.room.by_kind.Gate[0]
	Input.action_press(&"wr_cling")
	await ticks(5)
	# ANTI_CHEESE: 先吸住重锚再照搬轻栓拉法，不开炮不能开门。
	check(hero._grip == anchor, "抓住重锚")
	Input.action_press(&"wr_left")
	await ticks(30)
	Input.action_release(&"wr_left")
	check(anchor.visible and gate.visible and not game.room.channels.has("perm_anchor_lab"), "单拉重锚无效")
	await walk(11.55)
	await ticks(5)
	check(hero._grip == anchor, "开炮前确认吸住锚")
	key(KEY_J, true)
	await ticks(3)
	key(KEY_J, false)
	Input.action_release(&"wr_cling")
	await ticks(50)
	check(not anchor.visible and not gate.visible and game.room.channels.has("perm_anchor_lab"), "吸附开炮拔锚通关")
	await walk(23.5)
	await climb_left_wall()
	check(game.current == "A4_06", "越过东闸沿井上攀")

# 独立入口回放，未授能时从东翼落入闸后仍能返回。
func east_return() -> void:
	game.enter("A4_06", "from_A4_02")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	hero.octopus_unlocked = false
	await ticks(24)
	await walk(7.5)
	var shutter = game.room.by_kind.ToggleBlock[0]
	await wait_phase(shutter, false)
	jump_input()
	await ticks(10)
	await shoot(Vector2.UP)
	await walk(24.5)
	await drop_valve()
	if not check(game.current == "A4_07" and game.room.by_kind.Gate[0].visible, "从东翼落入锚闸外"):
		return
	await drop_valve()
	await drop_valve()
	if not check(hero.is_on_floor() and hero.position.y > 13 * 16, "穿过两道瓣膜到达井底"):
		return
	for step in 3:
		await walk(24.5, 2, 100)
	check(game.current == "A4_06", "无章鱼也能返回东翼")
