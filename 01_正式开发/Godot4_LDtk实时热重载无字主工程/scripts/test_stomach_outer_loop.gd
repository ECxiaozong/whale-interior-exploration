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
	await walk(11.5, 2)
	await walk(6.5, 2)
	await walk(11.5, 2)
	await walk(14.5)
	fire_input(Vector2.DOWN)
	await ticks(14)
	fire_input(Vector2.DOWN)
	await ticks(36)
	await walk(11.5, 2)
	await walk(15.5, 1)
	if game.current == "A2_13":
		await walk(15.5, 1)
	check(game.current == "A2_14", "沿大腔西井攀上西塔耦合廊")
	# A2_14 新谜题（一动双效耦合）：借虾炮两拍跃上右岸蓝实台 -> 向左起跳腾空回头向右开虾炮，一枪同时完成反冲左飞与射中东壁水晶凝实左岸橙台！
	await walk(11.8, 0, 12, 80)
	await walk(15.2, 2, 42)
	await walk(18.0, 2, 42)
	check(absf(hero.position.y / 16.0 - 6.0) < 0.35 and game.room.by_kind.ToggleBlock[0].is_solid
		and not game.room.by_kind.ToggleBlock[1].is_solid, "起跳前稳站右岸蓝实台、对岸橙台为虚")
	await recoil_cross_left(13.3)
	check(not game.room.by_kind.ToggleBlock[0].is_solid and game.room.by_kind.ToggleBlock[1].is_solid
		and hero.position.x <= 14.1 * 16 and hero.position.y <= 5.2 * 16, "腾空背射一枪两用：后坐力左飞同时远程击中东壁水晶凝实橙台接脚")
	await walk(9.6, 2, 36)
	await walk(9.2, 1, 32)
	if game.current == "A2_14":
		await walk(9.2, 2, 36)
	check(game.current == "A2_17", "登顶进入塔顶悬秤双舱阁")

func release_scale() -> void:
	# A2_17 新谜题（隔舱一格窄窗落箱）：登左侧肋骨狙击台对准一格窄窗横射碎岩，骨箱落入二楼封闭悬钟秤阁压开东门！
	await walk(9.2, 2)
	await walk(6.0, 1, 28)
	await walk(7.0, 1, 28)
	await walk(9.2, 1, 28)
	await walk(13.6, 1, 28)
	await walk(17.4, 1, 28)
	check(game.room.by_kind.Gate[0].visible, "悬箱落下前东口石闸关闭")
	await shoot(Vector2.RIGHT)
	await ticks(48)
	check(game.room.channels.has("a2_crown_scale") and not game.room.by_kind.Gate[0].visible, "隔一格窄窗横射碎岩，骨箱落入悬阁压板常开东门")
	await walk(11.0, 0, 36)
	await walk(32)
	check(game.current == "A2_16", "从悬钟秤阁下方三格拱廊东出抵达漆黑盲囊")

func collect_crown_fruit() -> void:
	# A2_16 塔冠唯一真漆黑暗室：破左上脆岩取奇异橘子#8，再点亮高悬独烛开启东落井！
	check(bool(game.room.settings.get("dark_room", false)), "盲囊为塔冠唯一真漆黑暗室")
	await walk(8.8, 1, 28)
	await walk(9.6, 1, 28)
	await walk(9.4, 2, 36)
	await shoot(Vector2.UP)
	await walk(10.3, 0, 14)
	await shoot(Vector2.UP)
	await walk(8.4, 2, 36)
	await walk(6.0)
	check(game.saved_special_oranges.has("8"), "破左上裂岩取得奇异橘子#8")
	await walk(11.6, 0, 48)
	await walk(16.8, 2, 36)
	await shoot(Vector2.UP)
	check(game.room.channels.has("a2_16_candles"), "暗室枪火点亮高悬独烛打开落井石闸")
	await walk(13.2, 0, 48)
	await walk(18.6, 0, 80)
	check(game.current == "A2_15", "穿过已开石闸从盲囊落入东塔釉壁井")
	# A2_15 东壁不碎光滑硬壁(S)反冲横掠电水母池回归大腔东井
	await walk(25.8, 1, 56)
	await recoil_cross_left(16.4)
	await walk(16.55, 0, 80)
	check(game.current == "A2_13", "借东壁光滑釉面强反冲横跃水母池落回大腔东井")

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
	# 从归井升入双升井下段，轰开脆岩井盖并越过中轴肋骨窗往东去胃褶双舱室。
	await climb_to_west_shaft()
	if not check(game.current == "A2_19", "从底层归井升入回升井"):
		return
	await walk(8.8, 1, 24)
	await shoot(Vector2.UP)
	await walk(8.5, 2, 36)
	await walk(12.2, 0, 28)
	await walk(16.5, 2, 42)
	await walk(22.0, 1, 36)
	# 主线已用双板开过同一扇门。清掉此门记录以覆盖首次从西侧抵达的回程杆。
	var key := "A2_20:a2_west_fold_return"
	game.saved_unlocked_channels.erase(key)
	game.temp_unlocked_channels.erase(key)
	await walk(32)
	if not check(game.current == "A2_20" and game.room.by_kind.Gate[0].visible, "回升井来路落在西闸外侧"):
		return
	await walk(3.7)
	await walk(2.3)
	check(not game.room.channels.has("a2_west_fold_return"), "走过西闸回程杆不开闸")
	check(pull_lever("a2_west_fold_return"), "靠近回程杆后拨动")
	check(game.room.channels.has("a2_west_fold_return"), "只从回升井侧拨开西闸")
	await walk(19)
	await solve_folds()

func return_to_stomach() -> void:
	await walk(7.8, 1, 24)
	await walk(7.8, 1, 24)
	await walk(14.5, 1, 28)
	await walk(15.8, 2, 36)
	await walk(15.8, 2, 36)
	if game.current == "A2_18":
		await walk(16.2, 2, 36)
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
