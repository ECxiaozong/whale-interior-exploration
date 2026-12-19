## @playthrough_test
extends "res://scripts/test_lung_abc.gd"
## 从胃袋侧抵达肺门，仅首间指定入口。后续每次换房、解锁、授能和重试均由正式游戏驱动。

func start_case(id: String, from_room: String) -> bool:
	if not check(game.current == id and game.entry == "from_" + from_room, "实走进入 " + id):
		return false
	await ticks(70)
	return check(game.current == id, "换房落点稳定")

func through_mirror() -> void:
	await ticks(40)
	await walk(21, 1, 20)
	await walk(2.5, 0, 60, 420)
	await walk(2.5, 1, 70)
	await drop_through_gallery()
	if not check(game.current == "A3_02" and game.entry == "from_A3_01", "前厅下井抵达倒影房"):
		return
	for item in game.room.by_kind.Act3MirrorV14:
		if item is Mirror:
			puzzle = item
	if not check(is_instance_valid(puzzle), "倒影控制器存在"):
		return
	travelled = ""
	game.room.travel.connect(func(target: String, spawn: String, _dir: Vector2, _offset: Vector2):
		travelled = target + "/" + spawn)
	await ticks(60)
	await traverse()

func through_altar() -> void:
	# ANTI_CHEESE: 潮核由水母实触取得，九轮解开之前没有河豚。
	if not check(game.current == "A3_03" and game.entry == "from_A3_11"
			and game.saved_unlocked_channels.has(Jelly.Ritual.CORE_B) and not hero.puffer_unlocked, "水槽出门时持潮核，无河豚"):
		return
	await walk(-0.1, 0, 48, 460)
	if not check(game.current == "A3_04", "穿过壁画房进入祭坛"):
		return
	await walk(26.5)
	await interact()
	if not check(game.checkpoint_room == "A3_04" and hero.is_on_floor(), "A3_04 挑战前在入口平地按 E 存档"):
		return
	await candles()
	if not check(game.current == "A3_05", "祭火打开九轮阵入口"):
		return
	await grid()
	await ticks(45)

func finish_campaign() -> void:
	if not check(game.current == "A3_13" and game.entry == "from_A3_12"
			and hero.puffer_unlocked and game.saved_unlocked_channels.has(Jelly.Ritual.CORE_A)
			and game.saved_unlocked_channels.has(Jelly.Ritual.CORE_B), "实走取得河豚与双核"):
		return
	if not locate_boss() or not await summon_jelly():
		return
	if not await wait_for(func(): return boss.rite == null and boss.bell.visible, "独眼水母显形"):
		return
	# 保留真实祭坛记录，承受放电致死，验证本房的就近重试。
	var old_room_id: int = game.room.get_instance_id()
	if not await wait_for(func(): return not is_instance_id_valid(old_room_id), "战败后重新进入", 2700):
		return
	await ticks(8)
	if not check(game.current == "A3_13" and game.entry == "from_A3_12" and game.checkpoint_room == "A3_08"
			and hero.half_hearts == hero.health_limit, "重试落回水母厅，河豚祭坛不被覆盖"):
		return
	if not locate_boss() or not check(boss.rite == null and boss.bell.visible, "免去重复点燃三烛"):
		return
	travelled = ""
	game.room.travel.connect(func(target: String, spawn: String, _dir: Vector2, _offset: Vector2):
		travelled = target + "/" + spawn)
	physics_frame.connect(observe)
	await fight()
	physics_frame.disconnect(observe)
	await visit_west_branch()

func visit_west_branch() -> void:
	if failures:
		return
	await ticks(45)
	await walk(0)
	if not check(game.current == "A3_13" and game.entry == "from_A4_01", "战胜后从第四幕回访"):
		return
	if not locate_boss() or not check(boss.rite == null and boss.state == Jelly.State.DEFEATED, "水母不再出现"):
		return
	await walk(28.5)
	await walk(25.5, 1)
	await walk(0, 0, 48, 360)
	if not check(game.current == "A3_14" and game.entry == "from_A3_13", "水母厅西闸通往拱廊"):
		return
	await climb_wings()
	if failures:
		return
	await walk(3.5)
	await walk(6.5, 1)
	await walk(32, 0, 48, 360)
	check(game.current == "A4_01" and game.entry == "start", "取果后经水母厅东闸再入第四幕")

func run() -> void:
	if "--boss-only" in OS.get_cmdline_user_args():
		if await start_act3("A3_13", "from_A3_12", Rect2i(512,2304,512,288)):
			await test_ritual()
			await visit_west_branch()
		await finish_act3("ACT3_BOSS_LOOP")
		return
	if await start_act3("A3_01", "from_A2_05", Rect2i(-512,576,512,288)):
		hero.observed.connect(_observe_health)
		for stage in [through_mirror, tiers, through_altar, meet_spirit, rise_to_orange, open_east_lung,
				cross_acid, balance_return, ride_three_geysers, wind_maze, finish_campaign]:
			await stage.call()
			print("ROUTE ", stage.get_method(), " ", game.current, "/", game.entry, " ", hero.position / 16)
			if failures:
				break
	await finish_act3("ACT3_MACRO_LOOPS")

func cross_acid() -> void:
	await float_across_acid(0)

func balance_return() -> void:
	if hero.inflated:
		await change_form()
	await ticks(60)
	await walk(3.5, 0, 8)
	await change_form()
	await ticks(140)
	if not check(game.current == "A3_07" and game.entry == "from_A3_10", "从喷泉房上行到秤房"):
		return
	await change_form()
	await seesaw()
	if failures or not check(game.current == "A2_28" and game.entry == "from_A3_07", "双闸开后通往深胃回升井"):
		return
	await walk(4, 0, 12)
	await change_form()
	if not await wait_for(func(): return game.saved_special_oranges.has("19"), "借回升井取得十九号奇异橘子"):
		return
	await change_form()
	await ticks(95)
	await walk(-0.1)
	if not check(game.current == "A3_07" and game.entry == "from_A2_28", "从回升井重返肋骨秤"):
		return
	await walk(27.8)
	await walk(21.5, 2)
	await walk(14.5, 2)
	await walk(8, 1)
	jump_input()
	await ticks(44)
	await walk(2.52, 1, 30, 80)
	if not check(not hero.drop_supports().is_empty(), "越过秤轴，从西侧台下踏上瓣膜"):
		return
	await drop_through_gallery()
	await ticks(90)
	check(game.current == "A3_10" and game.entry == "from_A3_07", "重返喷泉西岸")
