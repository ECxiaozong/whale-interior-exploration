## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"

const WIND_KEY := "A3_12:perm_lung_core_a"
const TIDE_KEY := "A3_11:perm_lung_core_b"
const VALVE_KEY := "A3_13:perm_lung_valve"

# Each campaign starts at its named entrance with the Act 2 shrimp. All subsequent
# transitions, the puffer ceremony, both cores and the valve use the live game.
func fresh_campaign(id: String, entrance: String) -> void:
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	game.enter(id, entrance)
	hero.shrimp_unlocked = true
	hero.observed.connect(_observe_health)
	acid_deaths = 0
	bottom_exit = false
	travelled = ""
	visited.clear()
	observed_hits.clear()
	hit_count = 0
	movement_fault = false
	moving_without_wind = false
	last_state = -1
	await ticks(8)

func close_campaign() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	game.free()
	await finish_playthrough_audio()

# The standalone puzzle suite loads each case independently. Here each case
# must have actually been reached from the preceding room with both spirits.
func start_case(id: String, from_room: String) -> bool:
	await ticks(50)
	return check(game.current == id and game.entry == "from_" + from_room
		and hero.shrimp_unlocked and hero.puffer_unlocked, "continuous arrival in " + id)

func remember_travel(target: String, marker: String, _dir: Vector2, _offset: Vector2) -> void:
	travelled = target + "/" + marker

func blade(channel: String) -> StaticBody2D:
	for body in game.room.by_kind.get("Gate", []):
		if body.get_meta("fields").channel == channel:
			return body
	return null

func try_stomach_face() -> void:
	# ANTI_CHEESE: press E and shoot the visible valve from the stomach side;
	# keep walking against its collision and verify that neither face unlocked.
	await fresh_campaign("A2_28", "from_27")
	# 井底西岸现为三格连刺，借一次水平反冲通过低檐。
	await walk(13.7, 0, 0)
	jump_input()
	await ticks(6)
	fire_input(Vector2.RIGHT)
	await walk(8.5, 0, 30)
	await walk(4, 0, 8)
	if not check(hero.half_hearts == 4 and absf(hero.position.x - 64) < 3, "stand below visible orange 19"):
		await close_campaign()
		return
	# ANTI_CHEESE: jump and shrimp upward inside the smooth-walled draft.
	var shots: int = hero.mimic_shot_seq
	await tap(&"wr_inflate")
	jump_input()
	await ticks(14)
	fire_input(Vector2.DOWN)
	await ticks(85)
	check(not hero.puffer_unlocked and not hero.inflated and hero.mimic_shot_seq > shots
		and not game.saved_special_oranges.has("19"), "shrimp alone cannot take the fruit")
	var valve := blade("lung_west_valve")
	await walk(0, 0, 5, 80)
	await interact()
	await shoot(Vector2.LEFT)
	await walk(0, 0, 2, 120)
	check(game.current == "A2_28" and is_instance_valid(valve)
		and hero.position.x > valve.position.x and valve.collision_layer != 0
		and not game.saved_unlocked_channels.has(VALVE_KEY), "the stomach face cannot open L1")
	await close_campaign()

func enter_hub() -> void:
	await light_upper_wick()
	if failures:
		return
	await try_locked_gate()
	await light_lower_wick()
	if failures or not check(game.current == "A3_01", "enter the lung foyer from A2_05"):
		return
	await walk(0, 0, 15, 720)
	if not check(game.current == "A3_01W", "enter the west nave"):
		return
	await cross_west()
	if not await wait_for(func(): return game.current == "A3_02", "enter V14 at the west roof"):
		return
	await ticks(55)
	for part in game.room.by_kind.Act3MirrorV14:
		if part is Mirror:
			puzzle = part
	if not check(is_instance_valid(puzzle), "live V14 controller"):
		return
	game.room.travel.connect(remember_travel)
	await traverse()
	if failures or not check(game.current == "A3_03", "倒影房接雾室"):
		return
	await ticks(50)

	game.room.travel.connect(remember_travel)
	await follow_fog()
	check(travelled == "A3_03E/from_A3_03", "雾室真实东出口通向四风殿")
	if failures or not check(game.current == "A3_08" and game.entry == "from_A3_03E", "四扣落井进入授能室"):
		return
	await meet_spirit()
	if failures:
		return
	await rise_to_orange()
	await open_east_lung()
	if failures:
		return
	await float_across_acid(0)
	if not failures:
		await ride_four_geysers()

func upper_gallery() -> void:
	if hero.inflated:
		await change_form()
	# Let the tide return settle on the upper gallery before moving.
	if hero.position.y < 3 * 16 and hero.position.x > 25 * 16:
		await walk(27.5, 0, 48)
	if hero.position.y > 10 * 16:
		await walk(7.5, 0, 2)
		await change_form()
		if not await wait_for(func(): return hero.position.y < 8.8 * 16, "rise through the bronchial trunk"):
			return
		await change_form()
	await ticks(60)

func lower_gallery() -> void:
	await upper_gallery()
	await walk(17.0, 0, 5, 600)
	await drop_through_gallery()
	check(hero.position.y >= 13 * 16, "drop through the membrane to the lower gallery")

func branch_a() -> void:
	await upper_gallery()
	await take_wind_branch()
	if failures:
		return
	# 喷泉已经在进入总厅之前通过。

	await wind_maze()

func branch_b() -> void:
	await upper_gallery()
	await walk(2.5, 0, 3, 600)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_07", "ascend the tide inlet"):
		return
	await seesaw()
	if failures:
		return
	await tiers()

func try_one_core(wind_first: bool) -> void:
	if not check(game.current == "A3_13" and game.saved_unlocked_channels.has(WIND_KEY) == wind_first
		and game.saved_unlocked_channels.has(TIDE_KEY) != wind_first, "exactly the first core persisted"):
		return
	await lower_gallery()
	# ANTI_CHEESE: challenge both permutations by actually pushing into the
	# tunnel. A alone must stop at B, and B alone must stop at A.
	var missing := blade("lung_core_b" if wind_first else "lung_core_a")
	var earned := blade("lung_core_a" if wind_first else "lung_core_b")
	await walk(28, 0, 1, 650)
	jump_input()
	await stride(1, 25)
	if not check(game.current == "A3_13" and is_instance_valid(missing) and is_instance_valid(earned), "reach the locked boss threshold"):
		return
	check(missing.collision_layer != 0 and earned.collision_layer == 0
		and absf(hero.position.x - missing.position.x) <= 19, "one core cannot enter the boss arena")

func open_valve_and_return() -> void:
	await upper_gallery()
	await walk(13.5, 0, 3, 600)
	await change_form()
	if not await wait_for(func(): return hero.position.y < 3.9 * 16, "rise above the crown lever"):
		return
	await change_form()
	await ticks(50)
	await interact()
	if not check(game.saved_unlocked_channels.has(VALVE_KEY), "open L1 from the bronchial crown"):
		return
	await drop_through_gallery()
	await walk(32, 0, 15, 750)
	if not check(game.current == "A2_28" and game.entry == "from_A3_13"
		and blade("lung_west_valve").collision_layer == 0, "cross the open valve to Act 2"):
		return
	await walk(4, 0, 12)
	await change_form()
	if not await wait_for(func(): return game.saved_special_oranges.has("19"), "puffer reaches orange 19 in the valve shaft"):
		return
	await change_form()
	await ticks(95)
	await walk(0, 0, 12)
	check(game.current == "A3_13" and game.entry == "from_A2_28", "return directly to the hub")

func retreat_from_arena() -> void:
	# Climb the western decks and leave through the roof before fighting.
	var life: int = hero.half_hearts
	if not await go(100, 256, true) or not await go(116, -80 + 500 * Jelly.S, true, true):
		return
	if not await go(158, -80 + 365 * Jelly.S, true, true) or not await go(111, -58 + 230 * Jelly.S, true, true):
		return
	if not await go(72, -58 + 230 * Jelly.S):
		return
	await walk(4.5, 2, 0)
	if not await wait_for(func(): return game.current == "A3_14", "西井撤退", 70):
		return
	await change_form()
	if not await wait_for(func(): return game.current == "A3_13", "乘风回总厅", 240):
		return
	await ticks(45)
	if not check(game.current == "A3_13" and game.entry == "from_A3_14" and hero.half_hearts == life, "retreat to the boss side of the valves without damage"):
		return
	for frame in 120:
		if not check(game.current == "A3_13" and hero.is_on_floor() and hero.position.x > 25 * 16
				and absf(hero.position.y - 14 * 16) < 1, "hands off on the return ledge without falling back"):
			return
		await physics_frame
	await walk(28, 0, 20)
	await wait_for(func(): return game.current == "A3_13", "walk back into the arena")

func finish_campaign(retreat: bool) -> void:
	if not check(game.current == "A3_13" and game.saved_unlocked_channels.has(WIND_KEY)
		and game.saved_unlocked_channels.has(TIDE_KEY) and blade("lung_core_a").collision_layer == 0
		and blade("lung_core_b").collision_layer == 0, "both independently earned cores opened the boss door"):
		return
	await open_valve_and_return()
	if failures:
		return
	await lower_gallery()
	await walk(28, 0, 20, 600)
	if not await wait_for(func(): return game.current == "A3_13", "cross both physical boss blades"):
		return
	await walk(1.45, 0, 55)
	if retreat:
		if not locate_boss():
			return
		await retreat_from_arena()
		if failures:
			return
	await walk(1.45, 0, 45)
	if not locate_boss() or not check(boss.rite != null and boss.rite.fires == int(retreat), "西井跳出时点亮左烛，重进保留"):
		return
	if not await summon_jelly(retreat) or not await go(340,256) or not await go(221,224,true):
		return
	if not await wait_for(func(): return boss.rite == null and boss.bell.visible, "显形完毕"):
		return
	travelled = ""
	game.room.travel.connect(remember_travel)
	physics_frame.connect(observe)
	await fight(true)
	physics_frame.disconnect(observe)
	if failures or not check(game.current == "A3_14", "击败水母进入双角圣龛"):
		return
	await ticks(45)
	await walk(0)
	if not check(game.current == "A3_13", "双角圣龛返回追猎厅"):
		return
	await ticks(2)
	if not locate_boss() or not check(boss.rite == null and boss.state == Jelly.State.DEFEATED, "战胜后重进不再召唤"):
		return
	for exit_node in game.room.by_kind.ExitDoor:
		check(exit_node.get_meta("fields").target_room != "A4_01", "第四幕暂封")
	await walk(25.8, 1)
	await walk(20.5)
	await walk(19.2, 1)
	await walk(24.9, 2, 75)
	await walk(25.8, 2, 75)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_14", "追猎厅右上回程井"):
		return
	for exit_node in game.room.by_kind.ExitDoor:
		check(exit_node.get_meta("fields").target_room != "A4_01", "第四幕暂封")

	if not await wait_for(func(): return game.current == "A2_27", "ride the one-way exhaust to the south stomach", 800):
		return
	check(game.entry == "from_A3_14", "L2 arrived at its own named south landing")
	for exit_node in game.room.by_kind.ExitDoor:
		check(exit_node.get_meta("fields").target_room != "A3_14", "south landing has no reverse L2 entrance")

func run() -> void:
	# 与单房套件保持相同的 1/60 秒物理步长，两种核心顺序均完整实走。
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	await try_stomach_face()
	for wind_first: bool in [true, false]:
		if failures:
			break
		await fresh_campaign("A2_05", "start")
		await enter_hub()
		if not failures:
			if wind_first:
				await branch_a()
			else:
				await branch_b()
		if not failures:
			await try_one_core(wind_first)
		if not failures:
			if wind_first:
				await branch_b()
			else:
				await branch_a()
		if not failures:
			await finish_campaign(wind_first)
			if not failures:
				print("ACT3_MACRO_ORDER_PASS ", "A -> B" if wind_first else "B -> A",
					" L2=", game.current, "/", game.entry)
		await close_campaign()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	if not failures:
		print("ACT3_MACRO_LOOPS_PASS")
	quit(int(failures != 0))
