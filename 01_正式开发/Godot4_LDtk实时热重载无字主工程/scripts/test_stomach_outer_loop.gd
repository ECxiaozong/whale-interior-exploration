extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 从虾灵圣堂东口攀上西塔，实走塔冠，再经东井开回程闸并抵达鹈鹕房。

func result_name() -> String:
	return "STOMACH_OUTER"

func route_sections() -> Array[Callable]:
	var sections := quest_sections()
	sections.append_array([open_east_door, west_shaft, blind_sac, return_east])
	return sections

func west_shaft() -> void:
	if not check(game.entry == "from_A2_12" and hero.shrimp_unlocked, "从圣堂携虾进入回流大腔"):
		return
	await walk(10.5)
	await walk(10.5, 2)
	await walk(12.5, 2)
	await walk(14.12)
	jump_input()
	await ticks(3)
	fire_input(Vector2.DOWN)
	await walk(12.5, 0, 0)
	await ticks(1)
	if not check(game.current == "A2_13A", "从骨台攀入东廊"):
		return
	fire_input(Vector2.DOWN)
	await walk(17.55)
	await walk(17.55, 2)
	await walk(16.5)
	fire_input(Vector2.DOWN)
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(52)
	await walk(16.5, 2)
	if not check(game.current == "A2_14", "借虾炮穿过北井进入西塔"):
		return
	await walk(16.5, 2)
	await walk(20.55, 2)
	await walk(21, 2)
	await walk(13.5, 1)
	# ANTI_CHEESE: 未点烛时向西走，脆岩和烛门应阻挡通行。
	await walk(9.5, 0, 12, 36)
	check(hero.position.x > 13 * 16 and game.room.by_kind.Gate[0].visible, "西塔封口不能直接通过")
	await shoot(Vector2.LEFT)
	if not check(game.room.channels.has("a2_14_exit") and not game.room.by_kind.Gate[0].visible, "破岩时点亮首烛，开启北闸"):
		return
	await walk(9.5)
	await walk(9.5, 2)
	if not check(game.current == "A2_17", "击碎脆岩并点烛后进入悬阁"):
		return
	# 新入口在井底，先越过西侧台阶到中烛，再从中台折回西壁上方。
	await walk(6.5, 2)
	await walk(14.5, 2)
	await shoot(Vector2.UP)
	await walk(12.5)
	await walk(8.7, 2)
	await walk(6.5)
	await shoot(Vector2.UP)
	if not check(game.current == "A2_17" and hero.position.y < 5.1 * 16, "在西侧高台点烛"):
		return
	await walk(15)
	await walk(25.55)
	await walk(25.4, 2)
	await walk(25.65)
	await walk(25.55, 2, 0)
	await walk(22.55)
	await shoot(Vector2.UP)
	await walk(24.8)
	await walk(28.6, 2)
	await walk(32)
	check(game.current == "A2_16", "点亮三烛后经东口进入盲囊")

func blind_sac() -> void:
	await walk(5)
	await walk(9.6, 2)
	var west: Area2D = game.room.by_kind.ElectricJelly[0]
	await wait_for_west_gap(west)
	await walk(14.8, 2)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(17.4)
	await shoot(Vector2.UP)
	await wait_for_west_gap(west)
	await walk(15.7, 0, 0)
	await recoil_cross_left(10.5)
	fire_input(Vector2.LEFT)
	await walk(5.0)
	if not check(game.saved_special_oranges.has("8"), "破左上裂岩取得奇异橘子 8"):
		return
	await walk(7.55)
	await walk(10.5, 1)
	await wait_for_west_gap(west)
	await walk(17.4, 1)
	await shoot(Vector2.UP)
	check(game.room.by_kind.Gate[0].visible, "只点两盏烛时东井仍然封闭")
	await walk(19.8, 0, 0)
	var east: Area2D = game.room.by_kind.ElectricJelly[1]
	for i in 360:
		if east.position.x > 430:
			break
		await physics_frame
	# 从下层台沿背射横过刺沟，避开上层倒刺。
	await walk(23.5, 0, 0)
	fire_input(Vector2.LEFT)
	await walk(27.5)
	if game.current != "A2_16":
		check(false, "东侧平台")
		return
	for i in 360:
		if east.position.x < 370:
			break
		await physics_frame
	await walk(27.5, 2)
	await walk(27.5, 2)
	await shoot(Vector2.UP)
	check(game.room.channels.has("a2_16_candles"), "点齐三烛开启东井")
	await wait_for_east_gap(east)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(15)
	Input.action_release(&"wr_down")
	await ticks(24)
	await wait_for_east_gap(east)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(30)
	Input.action_release(&"wr_down")
	await walk(27.3, 0, 0)
	jump_input()
	Input.action_press(&"wr_left")
	await ticks(36)
	Input.action_release(&"wr_left")
	await walk(17.45)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(60)
	Input.action_release(&"wr_down")
	check(game.current == "A2_15", "从盲囊东井下行")

func return_east() -> void:
	await walk(20.5)
	await walk(21.5)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(32)
	Input.action_release(&"wr_down")
	await shoot(Vector2.LEFT)
	await walk(15.5)
	for i in 3:
		if game.current != "A2_15":
			break
		Input.action_press(&"wr_down")
		jump_input()
		await ticks(35)
		Input.action_release(&"wr_down")
	if not check(game.current == "A2_13B", "点亮东塔烛芯后沿落井进入鹈鹕前厅"):
		return
	await walk(12.5)
	await walk(17.5, 1)
	await walk(23)
	check(hero.try_interact_altar(), "交互祭坛")
	await walk(15.55, 1)
	fire_input(Vector2.RIGHT)
	await walk(11.5)
	await walk(0)
	if not check(game.current == "A2_13A" and game.entry == "from_A2_13B", "前厅西门回到东廊"):
		return
	await walk(28.5)
	check(pull_lever("a2_13a_east_shortcut"), "回程杆")
	await walk(23.5)
	check(hero.position.x < 384, "拉杆打开东廊后能穿过闸门")
	await walk(32)
	if not check(game.current == "A2_13B", "从捷径再次进入前厅"):
		return
	await walk(0)
	if not check(game.current == "A2_13A" and game.room.channels.has("a2_13a_east_shortcut"), "回程闸持久开启"):
		return
	await walk(32)
	await walk(14.5, 0, 90)
	# ANTI_CHEESE: 从西廊折返时停在井口，未主动下穿不能进入首领房。
	if not check(game.current == "A2_13B" and not hero.drop_supports().is_empty(), "前厅井口应能站稳"):
		return
	await drop_through_membrane()
	await ticks(60)
	check(game.current == "A2_13C" and game.entry == "from_A2_13B", "从前厅经落井到达白鹈鹕圣殿")


func wait_for_east_gap(jelly: Area2D) -> void:
	for i in 360:
		if 360 < jelly.position.x and jelly.position.x < 395:
			return
		await physics_frame
	check(false, "东侧水母未让出落脚区")

func wait_for_west_gap(jelly: Area2D) -> void:
	for i in 360:
		if jelly.position.y >= 151:
			return
		await physics_frame
	check(false, "西侧水母未潜入桥下")
