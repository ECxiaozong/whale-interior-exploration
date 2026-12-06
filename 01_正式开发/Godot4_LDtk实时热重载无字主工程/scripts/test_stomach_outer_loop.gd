extends "res://scripts/test_stomach_loop.gd"
## 从咽喉空手出发，在正式地图中走完塔冠、四屏大腔和底层回环。

func route_sections() -> Array[Callable]:
	return [check_layout, learn_shrimp, enter_lower_hall, climb_west_shaft, release_scale,
		collect_crown_fruit, light_east_bank, cross_deep_ring, cross_salt_branch,
		cross_deep_ring, return_to_stomach]

func check_layout() -> void:
	for number in range(9, 27):
		var id := "A2_%02d" % number
		var level: Dictionary = game.rooms.get(id, {})
		var size := Vector2i(level.get("pxWid", 0), level.get("pxHei", 0))
		var expected := Vector2i(1024, 576) if number == 13 else Vector2i(512, 288)
		check(size == expected, id + " 与草图占屏一致")

func enter_lower_hall() -> void:
	await walk(16.5)
	await shoot(Vector2.DOWN)
	check(game.broken_rocks.A2_09.has(Vector2i(16, 12)), "用试射墙教会的能力破开主井盖")
	await walk(17.55, 0, 120)
	check(game.current == "A2_18" and hero.position.y >= 10 * 16, "从主井落到观潮廊另一侧")
	await walk(21)
	await walk(23.6, 2)
	await walk(26.4)
	await walk(23)
	check(game.room.channels.has("a2_tide_gallery"), "从下厅一侧拨杆永久开闸")
	await walk(28.2, 2)
	await walk(29.2, 2)
	await walk(28.2, 2)
	await walk(32)
	check(game.current == "A2_12", "从已开启的侧闸走回授虾的管巢")
	await walk(26.2)
	check(game.saved_unlocked_channels.has("A2_18:a2_tide_gallery"), "重触虾巢祭坛记录捷径")
	await walk(10.6)
	await walk(7.5, 2)
	await walk(0)
	check(game.current == "A2_18" and not game.room.by_kind.Gate[0].visible, "回到观察廊仍可反向过闸")
	await walk(27.15)
	await recoil_cross_left(20.6)
	await walk(20.0, 2, 80)
	await walk(20.2, 2)
	await walk(18.5, 2)
	await walk(17.55)
	await shoot(Vector2.DOWN)
	await ticks(140)
	await walk(10.3, 1)
	await walk(9.5, 1)
	await walk(8.55)
	check(game.current == "A2_19", "从蓝泪池旁的井口继续下行")
	await walk(9.4, 2)
	await walk(12.8, 2)
	await climb_back_to_tide_pool()
	await walk(7.4, 1)
	await walk(10.2, 2)
	await walk(11)
	await walk(15.7, 2)
	await walk(21.5, 2)
	await walk(32)
	check(game.current == "A2_12" and hero.position.y > 12 * 16, "下层维护通道独立贯通")
	await walk(13.1)
	await walk(16, 1)
	await walk(20, 1)
	for x in [22.6, 23.6, 24.6, 25.6, 27.6, 29.0]:
		await walk(x, 1)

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
	hero._jump_requested = true
	await ticks(10)
	await shoot(Vector2.UP)
	hero._jump_requested = true
	await ticks(16)
	hero._shot_aim = Vector2.DOWN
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

func cross_deep_ring() -> void:
	await walk(23.55, 0, 100)
	check(game.current == "A2_26", "落入沉井")
	await walk(15)
	check(game.checkpoint_room == "A2_26", "经过沉井祭坛")
	await walk(8.3)
	await walk(5.5, 1)
	await walk(0)
	check(game.current == "A2_25", "进入逆流")
	await walk(12)
	await walk(9.5, 1)
	await walk(6.5, 1)
	await walk(0)
	check(game.current == "A2_24", "抵达水母浅滩")
	await walk(10.55)
	await walk(10.65, 1)
	await walk(8.4, 1)
	await walk(0)
	check(game.current == "A2_23", "从水母下方穿到归井")
	await walk(7.3)
	await walk(7.5, 2)
	await walk(8.8, 2)
	await walk(9.4, 2)
	await walk(9.5, 2)
	check(game.current == "A2_19", "底层大环接回回升井")
	await walk(9.4, 2)
	await walk(12.8, 2)

func cross_salt_branch() -> void:
	await walk(18.4)
	await walk(20.5, 1)
	await walk(32)
	check(game.current == "A2_20", "回升井向东通折瓣")
	await walk(32)
	check(hero.position.x < 22 * 16, "第一扇瓣开时第二扇仍挡路")
	await walk(16.2)
	await walk(21, 1)
	await walk(32)
	check(game.current == "A2_21", "向左拨杆并跳过杆轴穿第二瓣")
	await walk(11.8)
	check(not game.room.by_kind.Salt[0].visible, "把岩盐推进酸沟，盐筏升起")
	await walk(16, 2)
	await walk(22, 2)
	await walk(32)
	check(game.current == "A2_22", "从盐钟渡口接回沉井支路")
	await walk(13.5)
	await walk(16, 1)

func climb_back_to_tide_pool() -> void:
	await walk(7)
	await walk(5.8, 2)
	await walk(7.4, 2)
	for step in 2:
		if game.current != "A2_19": break
		await walk(7.4, 2)
	check(game.current == "A2_18", "从回升井上行至蓝泪池")

func return_to_stomach() -> void:
	await climb_back_to_tide_pool()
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
	hero._jump_requested = true
	await ticks(12)
	hero._shot_aim = Vector2.DOWN
	await ticks(4)
	await walk(12.3, 0, 90)
	await return_by_west_wall()
