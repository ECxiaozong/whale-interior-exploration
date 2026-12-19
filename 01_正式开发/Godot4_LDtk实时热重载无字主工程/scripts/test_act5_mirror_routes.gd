extends "res://scripts/test_stomach_loop.gd"
## @playthrough_test
## 正式鲸脑，从真实入口走到倒挂祭坛、双箱气闸和跨房烛。只有旧档样本写入历史存档坐标。
const Store := preload("res://scripts/save_store.gd")
var slot := "user://act5-route-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var deaths := 0

func start_session() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	hero.died.connect(func(): deaths += 1)
	await ticks(6)

func run() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	await start_session()
	# 第五幕入口的能力配置。
	hero.shrimp_unlocked = true
	hero.octopus_unlocked = true
	hero.puffer_unlocked = true
	await checkpoint_route()
	var checkpoint_only := "--checkpoint-only" in OS.get_cmdline_user_args()
	if not checkpoint_only:
		Engine.physics_ticks_per_second = 240
		Engine.time_scale = 4.0
		for route in [plate_route, airlock_route, red_line_route, bridge_route, wind_route,
				ferry_route, key_route, cargo_route, rock_route, hourglass_route, gallery_route, sample_route]:
			if failures:
				break
			await route.call()
	Input.action_release(&"wr_cling")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	var delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - before
	if delta != 0:
		failures += 1
	print("ACT5_CHECKPOINT_" if checkpoint_only else "ACT5_MIRROR_ROUTES_", "PASS" if not failures else "FAIL", " orphan_delta=", delta)
	quit(1 if failures else 0)

func flip() -> void:
	var previous: float = hero.gravity_sign
	for lever in game.room.by_kind.get("ToggleSwitch", []):
		if lever is LeverFX.Lever and lever.interact_now(hero):
			break
	await ticks(18)
	check(hero.gravity_sign == -previous, "站稳拨杆后应翻面")

func checkpoint_route() -> void:
	game.enter("A5_06", "from_A5_18")
	await ticks(40)
	await walk(7.5)
	await interact()
	await walk(10.5)
	# ANTI_CHEESE: 经过祭坛不能自动覆盖存档。
	if not check(game.checkpoint_room != "A5_06" and hero.is_on_floor() and hero.gravity_sign < 0,
			"翻到倒挂面，站上祭坛未自动存档"):
		return
	await interact()
	if not check(game.checkpoint_room == "A5_06", "按 E 激活倒挂祭坛"):
		return
	var safe: Vector2 = game.checkpoint_spawn
	Input.action_press(&"wr_right")
	await ticks(20)
	Input.action_release(&"wr_right")
	await ticks(140)
	check(deaths == 0 and hero.half_hearts == hero.health_limit - 2 and hero.is_on_floor() and hero.gravity_sign < 0,
		"首次触碰裸露红线扣1整心并回安全点")
	Input.action_press(&"wr_right")
	await ticks(10)
	Input.action_release(&"wr_right")
	await ticks(150)
	check(deaths == 1 and hero.is_on_floor() and hero.gravity_sign < 0 and hero.position.distance_to(safe) < 1,
		"再次触碰裸露红线致死一次，重生后保持站稳")
	await walk(7.5, 1)
	await interact()
	await ticks(18)
	if not check(hero.gravity_sign > 0 and hero.is_on_floor(), "复活后可以拨杆翻回上舱"):
		return
	# A5_18 只向下进入本房。现有上舱西门通往沙漏殿。
	await walk(0)
	check(game.current == "A5_23" and game.entry == "from_A5_06", "从上舱西门正常离开")
	await walk(32)
	check(game.current == "A5_06" and game.entry == "from_A5_23", "从沙漏殿返回上舱")
	var state := Store.read_save(game.source_path, slot)
	if not check(state.get("checkpoint_room") == "A5_06", "独立磁盘存档"):
		return
	await reload_checkpoint(safe, -1, "新档")
	# 悬空旧档需迁到同侧祭坛。曾在上舱存的有效旧档应保持原位。
	for feet in [Vector2(264, 208), Vector2(168, 112)]:
		state.checkpoint_spawn = [feet.x, feet.y]
		if not check(Store.write_save(game.source_path, state, slot) == OK, "准备旧版存档"):
			return
		if feet.y == 208:
			await reload_checkpoint(safe, -1, "悬空旧档")
		else:
			await reload_checkpoint(feet, 1, "上舱旧档")

func reload_checkpoint(expected: Vector2, gravity: int, label: String) -> void:
	game.free()
	await start_session()
	await ticks(150)
	check(game.current == "A5_06" and game.checkpoint_spawn == expected and deaths == 1
		and hero.is_on_floor() and hero.position.distance_to(expected) < 1 and hero.gravity_sign == gravity,
		label + "读档后保持站稳")

func plate_route() -> void:
	game.enter("A5_07", "from_A5_18")
	await ticks(50)
	await walk(5.55)
	await grip()
	await walk(21.65, 0, 48, 340)
	await interact()
	release_box()
	var gate = game.room.entities["7"]
	# ANTI_CHEESE: 只把第一箱带到上层压住一块板仍然无法开门。
	check(hero.gravity_sign > 0 and gate.collision_layer != 0, "单板不可开双板门")
	await walk(14.55)
	await walk(12.5, 1)
	check(hero.nearby_altar() != null, "上舱可达祭坛")
	await walk(8.42)
	await grip()
	await walk(5.5)
	await interact()
	await walk(10.61)
	check(hero.gravity_sign < 0 and gate.collision_layer == 0, "第二箱翻回下舱，双板联动")
	await walk(13.55)
	check(gate.collision_layer != 0, "拖离下板后闸门复位")
	await walk(10.65)
	release_box()
	await walk(27.5)
	await walk(32, 1)
	check(game.current == "A5_02B" and game.entry == "from_A5_07", "留下两箱压板，实际走过东闸")

func grip() -> void:
	Input.action_press(&"wr_cling")
	await ticks(6)

func release_box() -> void:
	Input.action_release(&"wr_cling")

func airlock_route() -> void:
	game.enter("A5_22", "from_A5_02B_top")
	await ticks(40)
	var initial_deaths := deaths
	await walk(7.5)
	await grip()
	await flip()
	await walk(5.75)
	release_box()
	# ANTI_CHEESE: 外板只开第一道门，不能直接抵达紫烛。
	check(game.room.entities["9"].collision_layer == 0 and game.room.entities["10"].collision_layer != 0,
		"压住外板仍须双箱接力")
	await walk(8.4, 1)
	await walk(11.5)
	await flip()
	await walk(21.4)
	await flip()
	await walk(21.55)
	await grip()
	await walk(14.5)
	release_box()
	await walk(18, 1)
	await walk(22.7)
	await flip()
	await walk(11.5)
	await flip()
	await walk(7.6)
	await grip()
	await walk(11.55)
	await flip()
	await walk(17.6)
	release_box()
	await walk(21.5)
	await flip()
	await walk(16.35)
	await grip()
	await walk(18.2)
	release_box()
	await walk(26.5)
	await flip()
	await walk(28.4)
	fire_input(Vector2.DOWN)
	await ticks(38)
	if not check(game.saved_unlocked_channels.has("candle_sync:a5_21_from_a5_22"), "右上点烛"):
		return
	# 两箱依次经过内板、外板，回程分压上下两块终点板。
	await walk(26.5)
	await flip()
	await walk(16.4)
	await walk(22.7)
	await flip()
	await walk(11.55)
	await grip()
	await flip()
	await walk(7.38)
	release_box()
	await walk(11.5)
	await flip()
	await walk(21.5)
	await flip()
	await walk(16.35)
	await grip()
	await walk(22.7)
	await flip()
	await walk(11.5, 0, 44, 300)
	await flip()
	await walk(8.4)
	await flip()
	release_box()
	await walk(6.94)
	await walk(8.34)
	await flip()
	await walk(5.89)
	check(game.room.entities["8"].collision_layer == 0, "终点双板开启下层出口")
	await walk(0, 1)
	check(game.current == "A5_02B" and hero.gravity_sign < 0 and deaths == initial_deaths, "无死亡返回下路")
	game.enter("A5_21", "from_A5_02B")
	await ticks(12)
	check(game.room.entities["33"].get_meta("lit", false) and not game.room.entities["32"].get_meta("lit", false)
		and not game.room.entities["34"].get_meta("lit", false) and game.room.entities["18"].collision_layer != 0,
		"跨房只同步一盏，三烛门保持关闭")


func red_line_route() -> void:
	var before := deaths
	game.enter("A5_19", "from_A5_20")
	await ticks(40)
	# ANTI_CHEESE: 未点烛时从两侧分别抵住下层闸门，翻面也不能穿门。
	await walk(17, 0, 20, 160)
	check(hero.gravity_sign < 0 and hero.position.x > 14 * 16 and hero.position.x < 15 * 16,
		"未点烛从西侧停在闸前")
	game.enter("A5_19", "from_A5_04")
	await ticks(40)
	await walk(26.5)
	await interact()
	await walk(22.55)
	await walk(14, 1, 20, 140)
	check(hero.gravity_sign < 0 and hero.position.x > 16 * 16 and hero.position.x < 17 * 16,
		"东侧翻面也无法越过闸门")
	await walk(26.5)
	await interact()
	check(hero.gravity_sign > 0 and hero.is_on_floor(), "原路翻回东岸樱树旁")
	await walk(19.75)
	await walk(17.5, 1)
	if not check(game.current == "A5_19" and hero.is_on_floor(), "借镜轴骨箱站稳"):
		return
	# ANTI_CHEESE: 到达箱顶不应自动破墙或点亮上方的烛。
	check(game.broken_rocks.A5_19.is_empty() and not game.saved_unlocked_channels.has("candle_sync:a5_21_from_a5_19"),
		"上方两块脆岩仍在")
	jump_input()
	await ticks(11)
	fire_input(Vector2.UP)
	await ticks(51)
	await walk(16.55)
	jump_input()
	await ticks(11)
	fire_input(Vector2.UP)
	await ticks(50)
	check(game.broken_rocks.A5_19.size() == 2, "跳起向上破开两块脆岩")
	jump_input()
	await ticks(15)
	fire_input(Vector2.DOWN)
	await ticks(12)
	await walk(14.5)
	await shoot(Vector2.DOWN)
	check(deaths == before and game.saved_unlocked_channels.has("candle_sync:a5_21_from_a5_19"), "登台点烛")
	check(game.room.entities["38"].collision_layer == 0, "本房点烛立即开启回程闸门")
	game.enter("A5_19", "from_A5_20")
	await ticks(40)
	await walk(26.5)
	await interact()
	await walk(32)
	check(game.current == "A5_04" and hero.gravity_sign > 0 and deaths == before, "重进后可穿过下层翻回东口")
	await walk(0)
	await walk(26.5)
	await interact()
	await walk(22.55)
	await walk(2.55, 1)
	await walk(0, 1)
	check(game.current == "A5_20" and hero.gravity_sign < 0 and deaths == before, "从东口反向翻面返回西口")
	game.enter("A5_21", "from_A5_19")
	await ticks(12)
	check(game.room.entities["32"].get_meta("lit", false) and game.room.entities["33"].get_meta("lit", false)
		and not game.room.entities["34"].get_meta("lit", false) and game.room.entities["18"].collision_layer != 0,
		"两盏同步仍不足以开门")
	# ANTI_CHEESE: 两盏时也要实际撞门，不能从风井的另一侧回穿。
	await approach_candle_gate()
	check(game.current == "A5_21" and hero.position.x > 26 * 16 and hero.position.x < 27 * 16, "两盏时在闸门西侧被挡")
	game.enter("A5_16", "from_A5_21_lower")
	await ticks(50)
	await walk(0)
	await walk(25, 0, 20, 90)
	check(game.current == "A5_21" and hero.position.x > 28 * 16 and hero.position.x < 29 * 16, "风井侧不能回穿闸门")
	await walk(32)
	check(game.current == "A5_16" and not game.saved_unlocked_channels.has(Store.COMPLETED), "未开门回到风井不能通关")

func approach_candle_gate() -> void:
	game.enter("A5_21", "from_A5_19")
	await ticks(50)
	# 倒挂侧从拉杆台反冲越过镜轴缺口，落到水道上缘。
	Input.action_press(&"wr_right")
	jump_input()
	await ticks(13)
	fire_input(Vector2.UP)
	await ticks(42)
	Input.action_release(&"wr_right")
	await walk(26.4, 1)
	await walk(32, 1, 48, 100)

func bridge_route() -> void:
	game.enter("A5_17", "from_A5_02")
	await ticks(40)
	var before := deaths
	await walk(27.6)
	await walk(25.8, 1)
	# ANTI_CHEESE: 踏上第一段隐形桥不会直接收果。
	if not check(hero.is_on_floor() and not game.saved_special_oranges.has("21"), "21 号果悬在桥上方"):
		return
	await walk(23.5, 2)
	check(game.saved_special_oranges.has("21"), "反冲跳取 21 号奇异橘子")
	await walk(21, 1)
	await walk(17.35, 1)
	check(game.current == "A5_17" and deaths == before and hero.is_on_floor() and hero.position.y < 7.1 * 16,
		"穿过三段隐形桥回到中央台")

func inflate_input() -> void:
	button(&"wr_inflate", true)
	button(&"wr_inflate", false)

func wind_route() -> void:
	game.enter("A5_16", "from_A5_04")
	await ticks(40)
	var before := deaths
	await walk(20.55)
	await walk(17.66, 0, 0)
	jump_input()
	inflate_input()
	Input.action_press(&"wr_left")
	await ticks(119)
	Input.action_release(&"wr_left")
	inflate_input()
	await ticks(36)
	if not check(game.current == "A5_16" and deaths == before, "倒挂河豚逆向穿过风道"):
		return
	await flip()
	await walk(5.5)
	await shoot(Vector2.DOWN)
	check(game.saved_unlocked_channels.has("candle_sync:a5_21_from_a5_16"), "左侧紫烛同步")
	game.enter("A5_21", "from_A5_16")
	await ticks(12)
	for candle in game.room.by_kind.PurpleCandle:
		check(candle.get_meta("lit", false), "三处来源均已点亮")
	check(game.room.entities["18"].collision_layer == 0, "三烛齐亮后才开门")

	check(not game.saved_unlocked_channels.has(Store.COMPLETED), "点齐三烛本身不结算")
	var checkpoint: String = game.checkpoint_room
	game.title_enabled = true
	await approach_candle_gate()
	var cleared := Store.read_save(game.source_path, slot)
	check(Store.COMPLETED in cleared.saved_unlocked_channels and cleared.checkpoint_room == checkpoint,
		"正向越过三烛门后立即记入通关，保留原祭坛")
	check(game.current == "A5_16" and game.entry == "from_A5_21_lower", "三烛点齐后倒挂穿过新通道")
	if not check(game.epilogue != null and not hero.is_physics_processing(), "首次过门冻结操作并开始尾声"):
		return
	await create_timer(17.5).timeout
	if not check(game.epilogue == null and game.title_screen.visible and game.title_screen.slots[0].get("completed", false)
			and not game.title_screen.slots[1].get("completed", false), "尾声自动回标题，仅当前槽显示通关"):
		return
	game.title_screen.open_slots()
	game.title_screen._activate_slot(0)
	await ticks(12)
	check(game.current == checkpoint and hero.is_physics_processing(), "通关档从原祭坛继续")
	# ANTI_CHEESE: 重访同一出口不会把玩家再次送回标题，风井回程仍然可走。
	await approach_candle_gate()
	check(game.epilogue == null and game.current == "A5_16", "重访三烛门恢复双向探索")
	await walk(0)
	await walk(24.5)
	check(game.current == "A5_21" and game.entry == "from_A5_16_lower" and hero.position.x < 25 * 16,
		"重进后仍能从风井回穿三烛门")

func ferry_route() -> void:
	game.enter("A5_02", "from_A5_17")
	await ticks(50)
	var hp: int = hero.half_hearts
	await walk(6.45, 1)
	for frame in 300:
		if game.room.entities["19"].position.x < 9.8 * 16:
			break
		await ticks(1)
	await walk(9, 1)
	for frame in 240:
		if hero.position.x > 12.2 * 16:
			break
		await ticks(1)
	await walk(15.5, 1)
	check(hero.is_on_floor() and hero.half_hearts == hp and hero.position.distance_to(Vector2(15.5, 6) * 16) < 3,
		"乘移动台无伤越过渡廊地刺")
	game.enter("A5_02B", "from_A5_07")
	await ticks(50)
	await walk(5.5)
	await interact()
	await walk(12.35)
	await walk(15.5, 1)
	await walk(20.5, 1)
	check(game.current == "A5_02B" and hero.position.distance_to(Vector2(20.5, 7) * 16) < 3 and hero.half_hearts == hp,
		"隔岸换箱可经升降台抵达东岸翻面杆")

func key_route() -> void:
	game.enter("A5_03", "from_A5_02_top")
	await ticks(50)
	await walk(14.5, 1)
	await interact()
	await walk(20.5)
	if not check(hero.gravity_sign < 0 and game.room.entities["205"].opened, "倒挂进入宝箱范围拿钥匙"):
		return
	await walk(22.5, 1)
	await interact()
	check(hero.gravity_sign > 0 and hero.is_on_floor(), "东杆在矮坎下可拨动并翻回上舱")
	await walk(32)
	check(game.current == "A5_18" and game.entry == "from_A5_03", "钥匙解锁东口")

func cargo_route() -> void:
	game.enter("A5_18", "from_A5_03")
	await ticks(50)
	# ANTI_CHEESE: 推箱到中墙再起跳，角色与箱子都不能挤过窥视窗。
	await walk(12.4)
	await walk(18.55, 1, 24, 90)
	check(hero.position.x < 15 * 16 and game.room.entities["4"].position.x < 14 * 16, "窥视窗不能直接穿过")
	game.enter("A5_03", "from_A5_18")
	await ticks(12)
	game.enter("A5_18", "from_A5_03")
	await ticks(50)
	await walk(12.58)
	await grip()
	await walk(11.45)
	await interact()
	await walk(17.5)
	await interact()
	await walk(19.3)
	release_box()
	await walk(28.5, 1)
	check(game.room.entities["9"].collision_layer == 0 and game.room.entities["16"].opened, "隔镜运箱压板后可取钥匙")
	await walk(21.55)
	await walk(17.5, 1)
	await interact()
	await walk(20.5)
	await walk(27, 1)
	await walk(32, 1)
	check(game.current == "A5_07" and hero.gravity_sign < 0, "从倒挂东口前往双板房")

func rock_route() -> void:
	game.enter("A5_20", "from_A5_06")
	await ticks(50)
	var hp: int = hero.half_hearts
	await walk(5.5)
	await interact()
	await walk(6.55)
	await walk(10.5, 1)
	await shoot(Vector2.RIGHT)
	await walk(15.5)
	await interact()
	await walk(18.45, 1)
	await shoot(Vector2.RIGHT)
	await walk(18.5)
	jump_input()
	await ticks(5)
	fire_input(Vector2.RIGHT)
	await ticks(22)
	await walk(18.5)
	await walk(21.6, 1)
	await walk(25.45, 1)
	await shoot(Vector2.RIGHT)
	await walk(29.45)
	if not check(game.current == "A5_20" and game.room.entities["35"].opened, "击碎上下两格脆岩，借落脚台抵达钥匙宝箱"):
		return
	await walk(28.55)
	await interact()
	await walk(30, 1)
	await walk(32, 1)
	check(game.current == "A5_19" and hero.half_hearts == hp, "隔镜破岩无伤开锁进入红线跳板")

func recoil_to(x: float, aim: Vector2, delay: int) -> void:
	jump_input()
	await ticks(13)
	fire_input(aim)
	await ticks(delay)
	await walk(x)

func hourglass_route() -> void:
	game.enter("A5_06", "from_A5_23")
	await ticks(50)
	var before := deaths
	await walk(0)
	await walk(20.5)
	await walk(22.5)
	if not check(game.current == "A5_23" and hero.gravity_sign < 0 and hero.is_on_floor(), "从真实西门进入沙漏并随沙翻面"):
		return
	await recoil_to(24.5, Vector2.UP, 12)
	await walk(23.5)
	await recoil_to(18.5, Vector2.UP, 1)
	# ANTI_CHEESE: 下层先到达锁门，没有钥匙不能取果。
	await walk(14.5, 0, 24, 60)
	check(hero.position.x > 17 * 16 and not game.saved_special_oranges.has("25"), "秘果位于锁门内")
	await walk(17.5)
	await interact()
	await walk(14.5)
	check(game.room.entities["21"].opened, "从倒挂杆翻进上层宝箱龛")
	await walk(17.5)
	await interact()
	await walk(14.5)
	check(game.saved_special_oranges.has("25"), "带钥匙翻回下层取 25 号果")
	await walk(22.5)
	await walk(20.5)
	await interact()
	await walk(22.5)
	await recoil_to(23.5, Vector2.DOWN, 12)
	await recoil_to(27.5, Vector2.DOWN, 9)
	await walk(32)
	check(game.current == "A5_06" and deaths == before, "取果后经右侧石阶回到倒挂祭坛房")

func gallery_route() -> void:
	game.enter("A5_17", "from_A5_24")
	await ticks(50)
	fire_input(Vector2.DOWN)
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(65)
	check(game.current == "A5_24" and hero.is_on_floor(), "镜厅反冲进入上画廊")
	await walk(17.5)
	await ticks(40)
	check(game.current == "A5_17" and hero.gravity_sign > 0, "上画廊从台沿落回镜厅")
	await walk(16.5)
	await interact()
	await walk(15.5)
	jump_input()
	await ticks(102)
	# ANTI_CHEESE: 从镜厅实际穿门后松手，倒挂重力不应把人吸回镜厅。
	check(game.current == "A5_25" and hero.gravity_sign < 0 and hero.is_on_floor(), "下画廊停在出口西侧")
	await walk(16)
	check(game.current == "A5_17" and hero.gravity_sign < 0, "下画廊能倒挂返回镜厅")

func sample_route() -> void:
	game.enter("A5_01", "start")
	await ticks(50)
	await walk(11)
	check(hero.nearby_altar() != null, "独立样板房保留原祭坛")
	await walk(21)
	await walk(21.3, 2)
	await walk(25.5, 1)
	check(game.current == "A5_01" and hero.nearby_orange() != null, "经单向台到达东侧补给台")
