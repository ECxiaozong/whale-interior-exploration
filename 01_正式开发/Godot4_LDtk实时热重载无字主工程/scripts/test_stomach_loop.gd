extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 先完成正式授虾路线，再验证旧胃穹内环与两处返程。
func result_name() -> String:
	return "STOMACH"

func route_sections() -> Array[Callable]:
	var sections := quest_sections()
	sections.append_array([return_by_west_wall,
		well_round_trip, cross_acid, deliver_cargo, light_wicks, open_pair, raise_raft, finish_loop,
		return_to_throat, reverse_salt_well])
	return sections

func return_by_west_wall() -> void:
	await cross_front_acid_west()
	await walk(6.5)
	await shoot(Vector2.LEFT)
	check(not game.broken_rocks.get("A2_09", {}).has(Vector2i(4, 11)), "岔厅西口由骨箱挡住，东侧不能单向穿回回井")
	await walk(6.8)
	await walk(7.65, 2)
	await walk(5.5, 1)
	await walk(5.5, 1)
	await walk(5.5, 1)
	await walk(5.5, 2)
	if game.current == "A2_09":
		await walk(5.5, 2)
	check(game.current == "A2_01", "从裂墙下厅攀回贲门")
	await walk(4.5, 0, 8)
	jump_input()
	await ticks(14)
	var west_gate: StaticBody2D = game.room.by_kind.Gate[0]
	fire_input(Vector2.LEFT)
	await ticks(40)
	# ANTI_CHEESE: 未击败鹈鹕取得徽章前，单靠虾炮绝不可强破贲门西侧石柱门
	if not check(game.current == "A2_01" and is_instance_valid(west_gate) and west_gate.visible, "无鹈鹕徽章时贲门西侧石柱门无法靠虾炮击碎"):
		return
	game.saved_unlocked_channels["badge:pelican"] = true
	game.room.badges_owned["pelican"] = true
	await walk(4.0, 1, 16)
	check(not west_gate.visible, "持鹈鹕徽章靠近石柱门后开启西侧通路")
	await walk(2.0, 1)
	await walk(0)
	check(game.current == "A2_02", "从贲门西口回到旧胃穹")
	await walk(20)
	check(hero.position.y <= 32.1 * 16 and hero.half_hearts == 4, "经贲门无伤回到原大厅")

func well_round_trip() -> void:
	await walk(17)
	for x in [16.0, 13.9, 16.1, 13.9, 16.1, 13.9]:
		await walk(x, 2, 72)
	await walk(15, 1, 55)
	await walk(15, 1, 55)
	if game.current == "A2_02":
		await walk(15, 1, 55)
	check(game.current == "A1_05", "南井上行")
	await walk(14, 2)
	check(abs(hero.position.y / 16 - 13) < 0.1, "穿过骨台回主路")
	await walk(15.5)
	await shoot(Vector2.DOWN)
	await walk(16.4)
	check(game.current == "A2_02", "破井盖下行")

func cross_acid() -> void:
	await walk(19.8, 0, 140)
	await walk(12)
	await walk(9, 2)
	check(abs(hero.position.y / 16 - 28) < 0.1, "翻过肉褶")
	await walk(0)
	check(game.current == "A2_03", "大厅西口")
	await walk(25.35)
	await walk(21.6, 1)
	await ticks(80)
	await walk(16.4)
	await walk(10, 2)
	await walk(7.8, 2)
	await walk(5, 1)
	await walk(0)
	check(game.current == "A2_04", "越过酸沟")

func deliver_cargo() -> void:
	await walk(18.6, 0, 0)
	for i in 320:
		if game.room.elapsed >= 5.3: break
		await physics_frame
	await walk(10.2)
	check(game.room.by_kind.Gate[0].visible, "只运箱不开渡槽门")
	await walk(6.5, 1)
	check(game.room.channels.has("a2_cargo"), "载箱双板")
	await walk(0)
	check(game.current == "A2_05", "渡槽西口")

func light_wicks() -> void:
	await walk(23.3)
	check(game.checkpoint_room == "A2_05", "第二处祭坛")
	await walk(20, 1)
	await walk(16.3, 2)
	await walk(17.6, 2)
	await walk(14, 2)
	await walk(11, 2)
	await shoot(Vector2.UP)
	check(game.room.by_kind.Gate[0].visible, "单烛不开盲囊门")
	await walk(16)
	await walk(21.6)
	await walk(22.3)
	await walk(25.65)
	await shoot(Vector2.RIGHT)
	check(game.room.channels.has("a2_wicks"), "双烛开门")
	await walk(11)
	await walk(8, 1)
	await walk(0)
	check(game.current == "A2_06", "盲囊西口")

func open_pair() -> void:
	await walk(16.4)
	check(game.room.by_kind.Gate[0].visible, "单箱不开双重胃闸")
	await walk(16.5, 2, 72)
	await shoot(Vector2.LEFT)
	await walk(9, 1)
	await walk(5.5, 0, 90)
	check(game.current == "A2_07", "双盘入井")

func raise_raft() -> void:
	await walk(7.8, 0, 95)
	await walk(11.7, 0, 125)
	check(not game.room.by_kind.Salt[0].visible, "盐溶升筏")
	await walk(16, 2)
	await walk(20.6)
	await walk(23.8, 1)
	await walk(32)
	check(game.current == "A2_08", "盐井东岸")

func finish_loop() -> void:
	await walk(7.6, 0, 80)
	await walk(10)
	check(game.room.toggle_phases.get("a2_valve", 0) == 0, "穿过西杆不改变初始相位")
	check(pull_lever("a2_valve"), "拨西杆放行西闸")
	await walk(18)
	await walk(16)
	check(pull_lever("a2_valve"), "拨中杆放行东闸")
	await walk(15)
	await walk(21.8, 1)
	await walk(24)
	check(pull_lever("a2_valve"), "拨东杆凝实烛龛跳台")
	await walk(26.4)
	await shoot(Vector2.RIGHT)
	await walk(29.6)
	check(game.saved_special_oranges.has("7"), "东壁暗龛")
	await walk(22.7)
	await walk(24)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(8)
	await walk(25.5)
	await shoot(Vector2.UP)
	check(game.room.channels.has("a2_loop"), "环路点烛")
	await walk(22.5, 2)
	await walk(20.6, 2)
	check(hero.half_hearts == 4, "内环健康返回")
	check(game.current == "A2_05", "内环回廊")

func return_to_throat() -> void:
	await walk(15.5)
	await walk(15.5, 2, 66)
	await walk(19.3, 2)
	await walk(24)
	await walk(32)
	check(game.current == "A2_04", "回到渡槽")
	await walk(7.2)
	await walk(13, 2)
	await walk(19.5)
	await walk(19.5, 2)
	await walk(23, 1)
	await walk(32)
	check(game.current == "A2_03", "回酸沟")
	await walk(10.5)
	await walk(17, 2)
	await walk(21.6)
	await walk(25.7, 1)
	await walk(32)
	check(game.current == "A2_02", "回胃穹")
	await walk(9.5)
	await shoot(Vector2.RIGHT)
	check(not game.broken_rocks.A2_02.is_empty(), "破岩穿回大厅")
	await walk(20.3)
	await walk(26, 2)
	await walk(32)
	check(game.current == "A2_01", "回贲门")
	await walk(4.5, 1, 16)
	await walk(10, 2)
	await walk(32)
	check(game.current == "A1_07", "带虾返回井底")

func reverse_salt_well() -> void:
	# 另测刚才没有走过的反向分支，保留同一局谜题状态。
	game.enter("A2_08", "start")
	await ticks(48)
	# 从盐井东岸反向回渡。
	await walk(0)
	await walk(21.0, 1)
	await walk(15)
	await walk(10, 1)
	await walk(3.6)
	await walk(3.5, 2)
	await walk(5.5, 1)
	await walk(4.4, 2)
	await walk(4.4, 1)
	check(game.current == "A2_06", "从盐井穿回双闸")
	await walk(6.6, 1)
	await walk(32)
	check(game.current == "A2_05", "双盘回程保持")
