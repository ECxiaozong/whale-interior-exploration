## @playthrough_test
extends "res://scripts/test_act3_jelly_boss.gd"
## Check the registered positions and play each case from its real incoming doorway.
const MAIN := preload("res://scenes/main.tscn")
const World := preload("res://scripts/ldtk_world_loader.gd")
const WindJelly := preload("res://scripts/act3_wind_jelly_fx.gd")
const SlowGate := preload("res://scripts/act3_slow_gate_fx.gd")
const Seesaw := preload("res://scripts/act3_seesaw_fx.gd")
const PLACEMENT := {
	"A3_10": Rect2i(512, 1440, 512, 288),
	"A3_06": Rect2i(0, 1728, 512, 288),
	"A3_12": Rect2i(208, 2016, 512, 288),
	"A3_07": Rect2i(0, 1152, 512, 288),
	"A3_11": Rect2i(512, 1152, 512, 288),
	"A3_14": Rect2i(1024, 2304, 512, 288),
	"A3_13": Rect2i(512, 1728, 512, 288)
}


func check(ok: bool, detail: String) -> bool:
	if not ok:
		failures += 1
		printerr("ACT3_MID_FAIL ", detail, " room=", game.current, " feet=", hero.position / 16.0)
	return ok

func wait_for(probe: Callable, detail: String, limit := 420) -> bool:
	for _i in limit:
		if probe.call():
			return true
		await physics_frame
	return check(probe.call(), detail)

func tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	await ticks(2)
	event.pressed = false
	root.push_input(event)
	await ticks(2)

func stride_to(tile_x: float, limit := 420) -> void:
	var origin: String = game.current
	var goal := 16.0 * tile_x
	var direction := signf(goal - hero.position.x)
	var action := &"wr_right" if direction > 0.0 else &"wr_left"
	Input.action_press(action)
	for _i in limit:
		if game.current != origin or (goal - hero.position.x) * direction <= 0.5:
			break
		await physics_frame
	Input.action_release(action)

func jump_to(tile_x: float) -> void:
	key(KEY_SPACE, true)
	await stride_to(tile_x, 90)
	key(KEY_SPACE, false)
	await ticks(40)

func gate(channel: String) -> SlowGate:
	for body in game.room.by_kind.Act3SlowGate:
		if body.fields.get("channel", "") == channel:
			return body
	return null

func start_case(id: String, from_room: String) -> bool:
	game.enter(id, "from_" + from_room)
	# Both spirits are granted upstream in the campaign.
	hero.puffer_unlocked = true
	hero.shrimp_unlocked = true
	await ticks(70)
	return check(game.current == id, "stay inside the authored fixture entrance")

func hold_arrival(id: String) -> bool:
	# ANTI_CHEESE: 逐帧核对，禁止中途掉回原房后再次升入目标房。
	var hp: int = hero.half_hearts
	for frame in 420:
		await physics_frame
		if not check(game.current == id and hero.half_hearts == hp, "松手留在 " + id):
			return false
	return true

func return_shafts() -> void:
	hero.shrimp_unlocked = true
	await read_breath_and_descend()
	if game.current != "A3_08":
		return
	await meet_spirit()
	await walk(17.5)
	jump_input()
	await ticks(11)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_03E", "授能后能乘风返回四风殿", 180):
		return
	if not await hold_arrival("A3_03E"):
		return
	check(hero.is_on_floor() and hero.position.x < 16*16, "返回时站在已开地闸左侧")
	await walk(10.5)
	check(game.current == "A3_03E" and hero.position.x < 11*16, "能走离地闸")

	await start_case("A3_02", "A3_01")
	await walk(2.5)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_01W", "倒影井返回西廊", 240):
		return
	if not await hold_arrival("A3_01W"):
		return
	fire_input(Vector2.LEFT)
	await ticks(45)
	await change_form()
	await ticks(45)
	check(game.current == "A3_01W" and hero.is_on_floor() and hero.position.x > 4*16,
		"反冲离开风柱，收身落在西廊地面")

func hidden_loop() -> void:
	await start_case("A3_06","A3_13")
	var b = gate("hs_b")
	var c = gate("hs_c")
	var d = gate("hs_d")
	await stride_to(6.5)
	if not await wait_for(func(): return b.progress > 0.98, "rising jelly opens b"):
		return
	# ANTI_CHEESE: take no action. After contact ends the open blade actually
	# passes through a partial closing position, then seals the original gap.
	if not await wait_for(func(): return b.progress > 0.2 and b.progress < 0.8, "b returns gradually"):
		return
	if not await wait_for(func(): return b.progress <= 0.01, "unheld b closes"):
		return
	await stride_to(15.5, 520)
	await jump_to(18.5)
	await jump_to(24.5)
	if not check(bool(game.room.toggle_phases.get("hs_fans", 0)), "upper gallery powers both currents"):
		return
	await stride_to(20.5)
	await ticks(30)
	await wait_for(func(): return c.progress > 0.96, "open return jet delivers the bell to c", 650)
	if not check(not d.latched, "repeated c sweeps cannot release the escape gate"):
		return
	await stride_to(25.5)
	await interact()
	if not check(bool(game.room.toggle_phases.get("hs_baffle", 0)), "cross c and deploy the wind shutter"):
		return
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	if not await wait_for(func(): return jelly.rebound_channels.has("hs_baffle"), "bell completes a new bottom rebound", 740):
		return
	if not await wait_for(func(): return d.progress > 0.99, "redirected upstroke reaches d", 600):
		return
	await stride_to(30.4)
	await ticks(4)
	if not check(game.saved_special_oranges.has("17"), "collect the hidden orange before the return seam"):
		return
	await stride_to(32)
	await wait_for(func(): return game.current == "A3_13","暗廊回到总厅")
	await start_case("A3_06", "A3_13")
	for ch in ["hs_b", "hs_c", "hs_d"]:
		check(gate(ch).progress > 0.99, "暗廊重进保留闸门 " + ch)

func wall_between(a: Vector2, b: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(a * 16, b * 16, 1)
	var hit: Dictionary = hero.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("safe_floor")

func wind_maze() -> void:
	if not await start_case("A3_12", "A3_13"):
		return
	if hero.inflated:
		await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.is_on_floor(), "land in the original lower starting chamber"):
		return
	# ANTI_CHEESE: the three red boxes in the sketch are physical terrain.
	await stride_to(23.5, 230)
	await jump_to(23.5)
	if not check(hero.position.y > 15 * 16 and wall_between(Vector2(23,16), Vector2(23,12))
			and wall_between(Vector2(12,13), Vector2(12,10))
			and wall_between(Vector2(23,6), Vector2(23,10)), "all three cuts are sealed by rock"):
		return
	await stride_to(11.5)
	await interact()
	await stride_to(2.5)
	await ticks(12)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x > 4.6*16 and hero.position.y < 4*16, "进入上风道",850):return
	fire_input(Vector2.RIGHT)
	for n in 15:
		var prev: float=hero.position.x
		await physics_frame
		check(hero.position.x >= prev-0.05,"逆风射击不倒退")
	for px in [7.4,17.4]:
		await wait_for(func(): return hero.position.x >= px*16,"到达刺前",150)
		if hero.is_on_floor():jump_input()
		else:fire_input(Vector2.DOWN)
	if not await wait_for(func(): return hero.position.x > 25 * 16, "F1 and F2 carry the puffer around A", 850):
		return
	await tap(&"wr_inflate")
	await ticks(70)
	await stride_to(25.5)
	# ANTI_CHEESE: the upper puzzle track shares a partition with the exhaust.
	if not check(wall_between(Vector2(25.5,6), Vector2(29.5,6)),
			"the north lock has no opening into the core return"):
		return
	await interact()
	if not check(gate("maze_b").latched, "open north lock at B"):
		return
	await stride_to(21.5)
	await tap(&"wr_inflate")
	await wait_for(func(): return hero.position.x < 14.5*16,"中段刺前")
	if hero.is_on_floor():jump_input()
	else:fire_input(Vector2.DOWN)
	if not await wait_for(func(): return hero.position.x < 7 * 16, "F3 carries the player across B", 510):
		return
	await tap(&"wr_inflate")
	await ticks(100)
	await stride_to(6.5)
	key(KEY_SPACE, true)
	await ticks(45)
	key(KEY_SPACE, false)
	if not check(gate("maze_c").latched, "jump into the recessed C switch"):
		return
	await stride_to(6.5)
	await ticks(50)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x > 15 * 16 and hero.position.y < 10.7 * 16,
			"F4 feeds the cleared F5 shaft", 420):
		return
	await tap(&"wr_inflate")
	await ticks(60)
	await stride_to(21, 90)
	if not check(hero.position.x < 20 * 16 and not gate("").latched, "control door holds before collecting the orange"):
		return
	await stride_to(12.5)
	await interact()
	if not check(gate("").latched and game.temp_collected.get("lung_maze_core", false), "eating the center orange withdraws the door"):
		return
	await stride_to(23.5)
	await ticks(90)
	# ANTI_CHEESE: push against the exhaust valve before touching the core.
	await stride_to(29.5, 210)
	if not check(game.current == "A3_12" and absf(hero.position.x / 16 - 26) < 1.0
			and not game.saved_unlocked_channels.has("A3_12:perm_lung_core_a"),
			"the unclaimed core seals the only return shaft"):
		return
	await stride_to(23.5)
	await interact()
	if not check(game.saved_unlocked_channels.has("A3_12:perm_lung_core_a"), "take the wind core on the landing"):
		return
	await stride_to(29.5)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return game.current == "A3_13" and game.entry == "from_A3_08",
			"rise across the maze ceiling into the hall"):
		return
	if not check(hero.position.y > 14 * 16 and hero.position.x / 16 > 10 and hero.position.x / 16 < 15,
			"arrive at the matching floor opening"):
		return
	if not await wait_for(func(): return hero.position.y < 13.8 * 16, "clear the receiving grate"):
		return
	await tap(&"wr_inflate")
	await ticks(45)
	await challenge_wind_grate(true)

func seesaw_recovery() -> void:
	if not await start_case("A3_07", "A3_13"):
		return
	var left: CharacterBody2D = game.room.by_kind.Crate[0]
	var right: CharacterBody2D = game.room.by_kind.Crate[1]
	var initial := [left.position, right.position]
	# Push the left load off its rest, then leave through the actual return
	# membrane. Room-local puzzle pieces must reset on the next visit.
	await stride_to(8.0)
	await ticks(50)
	if not check(left.position.x > initial[0].x + 16 and not gate("").latched, "disturb one crate without opening the gate"):
		return
	await jump_to(2.5)
	await ticks(15)
	await drop_through_gallery()
	if not check(game.current == "A3_13" and game.entry == "from_A3_09", "return through the tide inlet"):
		return
	await walk(2.5, 0, 15)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return game.current == "A3_07", "reenter the seesaw from below"):
		return
	await ticks(5)
	for i in 2:
		check(game.room.by_kind.Crate[i].position.distance_to(initial[i]) < 0.5, "reentry restores both crates")
	if hero.inflated:
		await tap(&"wr_inflate")

func seesaw() -> void:
	if not await start_case("A3_07", "A3_13"):
		return
	if not hero.inflated:
		await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x >= 7 * 16 and hero.position.y < 6 * 16, "the side inlet feeds the existing left fan"):
		return
	fire_input(Vector2.LEFT)
	for _frame in 60:
		if hero.position.x >= 13 * 16:
			break
		await physics_frame
	await tap(&"wr_inflate")
	await stride_to(16.5)
	await ticks(40)
	var plank: Seesaw = game.room.by_kind.Act3Seesaw[0]
	var low: CharacterBody2D = game.room.by_kind.Crate[0]
	var high: CharacterBody2D = game.room.by_kind.Crate[1]
	# Step off the outer edge of the catch shelf, then push inward off the loading lip.
	await stride_to(12.2)
	key(KEY_SPACE, true)
	Input.action_press(&"wr_left")
	await ticks(14)
	Input.action_release(&"wr_left")
	Input.action_press(&"wr_right")
	await tap(&"wr_shoot")
	Input.action_release(&"wr_right")
	await stride_to(2.5, 160)
	key(KEY_SPACE, false)
	await ticks(40)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 14) < 0.1,
			"west inlet lands flush with the left loading lip"):
		return
	await stride_to(8)
	await ticks(50)
	if not check(low.position.x > 7 * 16 and plank.rotation < 0, "loaded left arm depresses"):
		return
	await jump_to(12.3) # Clear the loaded crate before crossing the beam.
	await stride_to(22.5)
	key(KEY_SPACE, true)
	await ticks(34)
	key(KEY_SPACE, false)
	var low_apex := low.position.y
	for _i in 105:
		await physics_frame
		low_apex = minf(low_apex, low.position.y)
	# ANTI_CHEESE: the ordinary landing seats only the low crate.
	if not check(plank.last_launch_height == plank.low_rise and low.position.y <= 11 * 16
			and low_apex > 5 * 16 and not gate("").latched, "ordinary impact cannot release the two-pan latch"):
		return
	# Walk under the raised beam and recover at the gate without resetting.
	await stride_to(28.5, 105)
	await ticks(12)
	if not check(hero.position.y > 16 * 16 and high.position.x <= 26.6 * 16, "curb leaves standing room under the east landing"):
		return
	key(KEY_SPACE, true)
	await ticks(13)
	Input.action_press(&"wr_down")
	await tap(&"wr_shoot")
	Input.action_release(&"wr_down")
	await stride_to(28.4)
	key(KEY_SPACE, false)
	await ticks(60)
	if not check(hero.is_on_floor() and absf(hero.position.y - 14 * 16) < 1 and hero.position.x > high.position.x, "jump out behind the waiting crate"):
		return
	await stride_to(23.6)
	if not check(high.position.x < 25.2 * 16, "push the crate back onto the beam"):
		return
	await ticks(40)
	await jump_to(19.5)
	await stride_to(8.8)
	await ticks(12)
	key(KEY_SPACE, true)
	await ticks(10)
	key(KEY_SPACE, false)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.y < 5.5 * 16, "ride the left jet above the second load", 180):
		return
	await tap(&"wr_inflate")
	if not await wait_for(func(): return plank.last_launch_height == plank.high_rise, "deflate in flight and slam", 160):
		return
	if not await wait_for(func(): return gate("").latched and high.position.y <= 5 * 16, "second crate lands on the upper plate", 230):
		return
	await stride_to(21.5)
	await jump_to(27.5)
	await stride_to(32)
	await wait_for(func(): return game.current == "A3_11", "two real crates release the east exit")

func tiers() -> void:
	const CORE := "A3_11:perm_lung_core_b"
	if not await start_case("A3_15", "A3_02"):
		return
	await walk(11.0, 0, 80)
	if not check(game.current == "A3_11" and game.entry == "from_A3_15", "从折返廊落在水槽上台"):
		return
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	var lift := gate("tier_a")
	var exit_gate := gate("perm_lung_core_b")
	await walk(7.4)
	await walk(5.1)
	check(not game.room.toggle_phases.get("tier_fans",0),"经过送风开关不会误触")
	await interact()
	await walk(7.8, 1, 4)
	if not await wait_for(func(): return lift.progress > 0.96, "右触点抬起第一升降台", 500):
		return
	# ANTI_CHEESE: 首次送风不能跳过中层停风与横撤杆直接解锁。
	check(not exit_gate.latched and not game.saved_unlocked_channels.has(CORE), "首个触点不能给潮核")
	await ticks(6)
	await walk(9.5, 1, 40)
	await walk(11.4, 0, 4)
	await interact()
	check(not game.room.toggle_phases.get("tier_fans", 0), "停风拉杆生效")
	var stopped_y: float = jelly.position.y
	await walk(14.5)
	await drop_through_gallery()
	await interact()
	if not await wait_for(func(): return gate("tier_c").progress > 0.9, "左触点抬起第二升降台", 500):
		return
	await ticks(32)
	check(absf(jelly.position.y - stopped_y) < 4 and gate("tier_d_plate").progress == 1.0, "停风后拨杆向右撤去横挡")
	check(not game.saved_unlocked_channels.has(CORE), "横挡撤去还需要重新送风")
	await walk(11.55,0,2)
	await walk(9.5,1,32)
	await walk(7.7, 1)
	await walk(5.1)
	await interact()
	if not await wait_for(func(): return game.saved_unlocked_channels.has(CORE), "水母抵达上层触点取得潮核", 650):
		return
	check(exit_gate.latched, "取核时打开回程门")
	if not await wait_for(func(): return lift.progress < 0.01 and jelly.position.x < 25 * 16, "等待升降台复位", 780):
		return
	await walk(7.8, 1, 42)
	if not await wait_for(func(): return lift.progress > 0.95, "再次乘升降台回程", 780):
		return
	await ticks(6)
	await walk(9.5, 1, 42)
	await walk(3.95, 1, 42)
	await walk(7.65,0,100)
	await walk(3.4)
	await walk(-0.1,1)
	check(game.current == "A3_03" and game.entry == "from_A3_11", "从水槽左门返回壁画房")

func climb_wings(to_heart := false) -> void:
	# A3_14 已按 32x18 重排（原 39x23 等距内收 7 列 / 5 行），路线坐标同比折算。
	await walk(3.5)
	await interact()
	check(game.temp_collected.has("A3_11S_orange_1"), "左侧橘子可取")
	for n in 4:
		if hero.position.y>5.2*16:
			await walk(3.5,2,75)
	await walk(6.5,2)
	await walk(9.5,2)
	await walk(13.5,2)
	await walk(16.5,2)
	check(game.saved_special_oranges.has("18"),"拿到特殊果")
	for x in [21.5,25.5,28.5]:
		await walk(x,2,45)
	for step in 8:
		if hero.position.y > 15.0 * 16:
			break
		await drop_through_gallery()
		await ticks(42)
	await interact()
	check(game.temp_collected.has("A3_11S_orange_2"), "沿右侧瓣膜落回地面并取果")
	if to_heart:
		await walk(31.5)
		check(game.current == "A4_01" and game.entry == "start", "由右翼进入第四幕")
		return
	for step in 5:
		if hero.position.y > 5.2*16:
			await walk(28.5,2,72)
	for x in [25.5,23.5,19.5,16.5,13.5,11.5,7.5,4.5,3.5]:
		await walk(x,2,45)
	for step in 8:
		if hero.position.y > 15.0 * 16:
			break
		await drop_through_gallery()
		await ticks(42)
	await walk(0)
	check(game.current=="A3_13" and game.entry=="from_A3_14","三枚果实到手后沿左翼返回水母厅")


func check_wind_exits(rooms: Dictionary) -> void:
	var routes := {
		"A3_13": ["A3_10/up", "A3_12/down"],
		"A3_10": ["A3_13/down"],
		"A3_12": ["A3_13/up"]
	}
	for id in rooms:
		for layer in rooms[id].layerInstances:
			for entity in layer.get("entityInstances", []):
				if entity.__identifier != "ExitDoor":
					continue
				var target = World.fields(entity.fieldInstances).target_room
				if target == "A3_14":
					check(id in ["A3_13", "A4_01"], "双角圣龛只与水母厅和心脏门廊相连")
				check(target not in ["A3_07", "A3_12"], "无旧房残留出口")

	for id: String in routes:
		var seen: Array[String] = []
		for layer in rooms[id].layerInstances:
			for entity in layer.get("entityInstances", []):
				if entity.__identifier != "ExitDoor":
					continue
				var fields := World.fields(entity.fieldInstances)
				if routes.has(fields.target_room):
					check(bool(fields.get("use_authored_spawn", false)) == (id == "A3_13" and fields.target_room == "A3_12"),
						id + " uses the intended landing to " + str(fields.target_room))
					seen.append(str(fields.target_room) + "/" + str(fields.direction))
		seen.sort()
		check(seen == routes[id], id + " registered wind exits and directions")

func run() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(World.FORMAL_WORLD).simplify_path()
	var rooms := World.parse_world_from_path(path)
	if not rooms.has_all(PLACEMENT.keys()):
		printerr("ACT3_MID_FAIL could not load the registered branch rooms")
		quit(1)
		return
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game._load_world(rooms)
	hero = game.player
	if "--tier-controls" in OS.get_cmdline_user_args():
		await tiers()
		if failures == 0:
			await start_case("A3_11","A3_03")
			check(gate("perm_lung_core_b").latched,"重进水槽仍开门")
		await finish_act3("ACT3_TIER_CONTROLS")
		return
	if "--tide-only" in OS.get_cmdline_user_args():
		await start_case("A3_02", "A3_15")
		check(game.room.by_kind.Gate[0].collision_layer != 0, "未取潮核不能走回程捷径")
		await tiers()
		if failures == 0:
			await start_case("A3_11", "A3_03")
			check(gate("perm_lung_core_b").latched, "重进水槽仍开门")
			await start_case("A3_02", "A3_15")
			await walk(60.0)
			await drop_through_gallery()
			check(game.current == "A3_03" and game.entry == "from_A3_02", "潮核解锁回程捷径")
		await finish_act3("ACT3_TIDE_ROUTE")
		return
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var sanctuary_only := "--sanctuary-only" in OS.get_cmdline_user_args()
	for id: String in PLACEMENT:
		if sanctuary_only and id != "A3_14":
			continue
		var level: Dictionary = rooms[id]
		check(Rect2i(level.worldX, level.worldY, level.pxWid, level.pxHei) == PLACEMENT[id],
			id + " registered world footprint")
	if not sanctuary_only:
		check_wind_exits(rooms)
		for section: Callable in [return_shafts, hidden_loop, wind_maze, seesaw_recovery, seesaw, tiers]:
			await section.call()
	await start_case("A3_14", "A3_13")
	await climb_wings()
	if sanctuary_only:
		await start_case("A3_14", "A3_13")
		await climb_wings(true)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	await finish_playthrough_audio()
	if failures == 0:
		print("ACT3_SANCTUARY_PASS" if sanctuary_only else "ACT3_MID_PUZZLES_PASS")
	quit(0 if failures == 0 else 1)
