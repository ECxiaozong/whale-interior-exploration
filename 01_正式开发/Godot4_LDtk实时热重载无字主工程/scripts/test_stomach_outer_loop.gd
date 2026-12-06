extends "res://scripts/test_stomach_loop.gd"
## 从虾灵圣堂出东口，验证塔冠、大腔、胃底近道与观潮主井。

func result_name() -> String:
	return "STOMACH_OUTER"

func route_sections() -> Array[Callable]:
	var sections: Array[Callable] = [check_layout]
	sections.append_array(quest_sections())
	sections.append_array([open_east_door, climb_west_shaft, release_scale,
		collect_crown_fruit, light_east_bank, descend_to_altar, cross_shallows, open_west_shortcut,
		cross_salt_ferry, descend_to_altar, cross_shallows, climb_return_wells, return_to_stomach])
	return sections

func check_layout() -> void:
	for number in range(9, 27):
		var id := "A2_%02d" % number
		var level: Dictionary = game.rooms.get(id, {})
		var size := Vector2i(level.get("pxWid", 0), level.get("pxHei", 0))
		var expected := Vector2i(1024, 576) if number == 13 else Vector2i(512, 288)
		check(size == expected, id + " 与草图占屏一致")

func climb_west_shaft() -> void:
	await walk(32)
	check(game.current == "A2_13", "从伏流西岸进入四屏大腔")
	await walk(30)
	await shoot(Vector2.RIGHT)
	check(game.room.by_kind.Gate[0].visible, "西岸隔闸不能点燃东岸的烛芯")
	await walk(11.5)
	for x in [11.5, 14.2, 11.4, 14.0, 11.7, 14.6, 16.4]:
		await walk(x, 2)
	if game.current == "A2_13":
		await walk(16.4, 2)
	check(game.current == "A2_14", "沿大腔西井攀上悬骨桥")
	await walk(13.7, 2)
	await walk(8.6, 2)
	await walk(9.1, 2)
	if game.current == "A2_14":
		await walk(9.1, 2)
	check(game.current == "A2_17", "上井接悬箱秤")

func release_scale() -> void:
	await walk(9.2, 2)
	await walk(15, 1)
	await walk(17.5, 1)
	check(game.room.by_kind.Gate[0].visible, "悬箱落下前秤闸关闭")
	await shoot(Vector2.RIGHT)
	check(game.room.channels.has("a2_crown_scale"), "横射碎岩让悬箱压秤")
	await walk(22)
	await walk(26, 1)
	await walk(32)
	check(game.current == "A2_16", "秤闸打开后抵达果龛")

func collect_crown_fruit() -> void:
	await walk(9.45)
	await walk(9.45, 1)
	jump_input()
	await ticks(10)
	await shoot(Vector2.UP)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(7)
	await walk(12.5)
	check(game.saved_special_oranges.has("8"), "破顶取奇异橘子")
	await walk(9)
	await walk(18.55)
	check(game.current == "A2_15", "从果龛落入东塔")
	await walk(16.6)
	check(game.current == "A2_13", "东塔落回大腔东井")

func light_east_bank() -> void:
	await walk(52.6, 0, 90)
	await walk(40.6)
	await walk(55)
	check(game.checkpoint_room == "A2_13", "从东井落到大腔祭坛")
	await walk(38)
	await shoot(Vector2.LEFT)
	check(game.room.channels.has("foregut_underflow"), "从东岸近身点烛打开西岸闸门")
	await walk(51.5)
	await shoot(Vector2.DOWN)
	if game.current == "A2_13":
		await walk(51.55, 0, 90)
	check(game.current == "A2_22", "从大腔东井下到回水口")

func open_west_shortcut() -> void:
	# 从归井先上到回升井，但留在中段往东去折瓣房。
	await climb_to_west_shaft()
	if not check(game.current == "A2_19", "从底层归井升入回升井"):
		return
	await walk(9.4, 1)
	await walk(9.4, 1)
	await walk(13.6)
	await walk(17.4)
	await walk(20.3, 1)
	await walk(32)
	if not check(game.current == "A2_20" and game.room.by_kind.Gate[0].visible, "回升井来路落在西闸外侧"):
		return
	await walk(3.7)
	await walk(1.65)
	check(game.room.channels.has("a2_west_fold_return"), "只从回升井侧拨开西闸")
	await walk(19)
	await solve_folds()

func return_to_stomach() -> void:
	await walk(10, 1)
	await walk(10.2, 2)
	await walk(15.7, 2)
	await walk(15.8, 2)
	await walk(16.4, 2)
	await walk(16.4, 2)
	check(game.current == "A2_09", "从下方认出已打通的主井")
	await walk(16.4, 2, 90)
	await shoot(Vector2.UP)
	await walk(15.6)
	await shoot(Vector2.UP)
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(4)
	await walk(12.3, 0, 90)
	await return_by_west_wall()
