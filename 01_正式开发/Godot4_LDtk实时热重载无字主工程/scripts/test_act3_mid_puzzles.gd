## @playthrough_test
extends "res://scripts/test_act3_jelly_boss.gd"
## Check the registered positions and play each case from its real incoming doorway.
const MAIN := preload("res://scenes/main.tscn")
const World := preload("res://scripts/ldtk_world_loader.gd")
const WindJelly := preload("res://scripts/act3_wind_jelly_fx.gd")
const SlowGate := preload("res://scripts/act3_slow_gate_fx.gd")
const Seesaw := preload("res://scripts/act3_seesaw_fx.gd")
const PLACEMENT := {
	"A3_06": Rect2i(192,1728,512,288), "A3_13": Rect2i(0,1440,512,288),
	"A3_07": Rect2i(160,2016,512,288), "A3_07S": Rect2i(672,2016,512,288),
	"A3_08": Rect2i(-320,1728,512,288), "A3_09": Rect2i(0,1152,512,288),
	"A3_10": Rect2i(512,1152,512,288)
}
var exit_target := ""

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

func four_fans() -> void:
	if not await start_case("A3_07", "A3_06"):
		return
	await stride_to(16.5)
	await interact()
	if not check(game.room.channels.get("a3_07_master_fans", false), "ground lever powers the gills"):
		return
	var hatch = gate("")
	for i in 4:
		var x := 8.5 + 5.0 * i
		await stride_to(x)
		await ticks(12)
		await tap(&"wr_inflate")
		if not await wait_for(func(): return hero.position.y < 57, "ride fan %d to the ceiling" % (i + 1), 180):
			return
		await interact()
		if not check(game.room.channels.get("f4_%d" % (i + 1), false), "ceiling pawl latches"):
			return
		await tap(&"wr_inflate")
		await wait_for(func(): return hero.is_on_floor(), "land after releasing puffer")
		if i == 2:
			# ANTI_CHEESE: stand on the actual hatch with three pawls latched.
			await stride_to(5.5, 200)
			await ticks(30)
			if not check(game.current == "A3_07" and hatch.progress == 0.0 and hero.is_on_floor() and hero.position.x > 6 * 16, "three pawls still support the player"):
				return
	await stride_to(5.5, 200)
	if not await wait_for(func(): return hatch.progress >= 0.99, "fourth pawl opens the west passage"):
		return
	await stride_to(3.5, 700)
	await tap(&"wr_inflate")
	await wait_for(func(): return game.current == "A3_08", "rise through the west pipe into the maze")

func hidden_loop() -> void:
	if not await start_case("A3_07", "A3_06"):
		return
	await stride_to(29.5)
	await jump_to(32)
	if not check(game.current == "A3_07S", "jump through the shadowed east seam"):
		return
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
	await wait_for(func(): return game.current == "A3_07" and hero.position.x > 27 * 16,
		"the secret room's east exit returns to the right-hand landing")

func wall_between(a: Vector2, b: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(a * 16, b * 16, 1)
	var hit: Dictionary = hero.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("safe_floor")

func wind_maze() -> void:
	if not await start_case("A3_08", "A3_07"):
		return
	if hero.inflated:
		await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.is_on_floor(), "land in the original lower starting chamber"):
		return
	# ANTI_CHEESE: the three red boxes in the sketch are physical terrain.
	await stride_to(20, 130)
	if not check(hero.position.x < 16 * 16 and wall_between(Vector2(14,16), Vector2(20,16))
			and wall_between(Vector2(12,13), Vector2(12,10))
			and wall_between(Vector2(23,6), Vector2(23,10)), "all three cuts are sealed by rock"):
		return
	await stride_to(11.5)
	await interact()
	await stride_to(2.5)
	await ticks(12)
	await tap(&"wr_inflate")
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
	if not check(game.current == "A3_08" and absf(hero.position.x / 16 - 26) < 1.0
			and not game.saved_unlocked_channels.has("A3_08:perm_lung_core_a"),
			"the unclaimed core seals the only return shaft"):
		return
	await stride_to(23.5)
	await interact()
	if not check(game.saved_unlocked_channels.has("A3_08:perm_lung_core_a"), "take the wind core on the landing"):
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
	if not await start_case("A3_09", "A3_13"):
		return
	var left: CharacterBody2D = game.room.by_kind.Crate[0]
	var right: CharacterBody2D = game.room.by_kind.Crate[1]
	var initial := [left.position, right.position]
	# Reproduce both underside traps, then escape through the outboard ledges.
	for x in [9.0, 23.0]:
		hero._respawn_at(Vector2(x, 17) * 16)
		await ticks(6)
		var target := 5.5 if x < 16 else 27.8
		await stride_to(target, 90)
		await ticks(5)
		key(KEY_SPACE, true)
		await ticks(30)
		key(KEY_SPACE, false)
		await ticks(40)
		check(hero.is_on_floor() and absf(hero.position.y / 16 - 14) < 0.1, "escape under beam")
	right.position.x = 26.05 * 16
	hero._respawn_at(Vector2(25.1, 14) * 16)
	await ticks(5)
	await stride_to(28.5, 90)
	check(right.position.x > initial[1].x + 12 and right.position.x <= 26.6 * 16, "stop leaves room at gate")
	# Gate-side trap: start directly under the crate and recover using only jump and left.
	right.position = Vector2(28.5, 13.5) * 16
	hero._respawn_at(Vector2(28.5, 17) * 16)
	await ticks(20)
	check(right.position.x <= 26.6 * 16, "recover a crate already against the gate")
	key(KEY_SPACE, true)
	await ticks(30)
	key(KEY_SPACE, false)
	await ticks(40)
	check(hero.is_on_floor() and absf(hero.position.y / 16 - 14) < 0.1 and hero.position.x > right.position.x, "jump up behind the recovered crate")
	await stride_to(25, 75)
	check(right.position.x < 25.2 * 16, "push crate back toward beam")
	left.position.x -= 12
	var old_id: int = game.room.get_instance_id()
	await tap(&"wr_reset")
	await ticks(40)
	check(game.room.get_instance_id() != old_id, "reset rebuilt the room")
	for i in 2:
		check(game.room.by_kind.Crate[i].position.distance_to(initial[i]) < 0.5, "reset restores both crates")

func seesaw() -> void:
	if not await start_case("A3_09", "A3_13"):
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
	# Jump the waiting right crate to get behind it, then roll it onto the arm.
	key(KEY_SPACE, true)
	await ticks(13)
	Input.action_press(&"wr_down")
	await tap(&"wr_shoot")
	Input.action_release(&"wr_down")
	await stride_to(27.5)
	key(KEY_SPACE, false)
	await ticks(40)
	await stride_to(23.6)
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
	await wait_for(func(): return game.current == "A3_10", "two real crates release the east exit")

func tiers() -> void:
	if not await start_case("A3_10", "A3_09"):
		return
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	var lift = gate("tier_a")
	var shutter = gate("tier_c")
	var exit_gate = gate("tier_exit")
	await jump_to(4.5)
	await interact()
	await jump_to(7.5)
	# ANTI_CHEESE: vertical jets must shift tracks without reversing the
	# horizontal stroke. Sample paired positions away from collision endpoints.
	var drifting := false
	for _i in 520:
		var before: Vector2 = jelly.position
		var heading: int = jelly.vx_dir
		await physics_frame
		var movement: Vector2 = jelly.position - before
		if absf(movement.y) > 0.3 and absf(movement.x) > 0.75:
			if not check(signf(movement.x) == heading and jelly.vx_dir == heading, "jet preserves horizontal swimming direction"):
				return
			drifting = true
		if drifting and lift.progress > 0.97 and hero.position.y < 10 * 16:
			break
	if not check(drifting and lift.progress > 0.9 and not shutter.latched and not exit_gate.latched, "a lifts the rider while d and exit stay closed"):
		return
	await jump_to(12.5)
	if not check(not bool(game.room.toggle_phases.get("tier_fans", 0)), "b shuts down the fans"):
		return
	var stopped_y: float = jelly.position.y
	if not await wait_for(func(): return shutter.latched, "unpowered middle track reaches c"):
		return
	if not check(absf(jelly.position.y - stopped_y) < 4 and not exit_gate.latched, "stopped jets hold the tier and the top latch stays shut"):
		return
	await stride_to(14)
	await ticks(45)
	await stride_to(17.5)
	if not check(hero.position.x > 17*16, "c opens the passage into the aquarium"):
		return
	await stride_to(14)
	await ticks(25)
	await stride_to(4.5)
	await interact()
	if not await wait_for(func(): return exit_gate.progress > 0.99, "restore lift through d and strike the top contact", 850):
		return
	game.room.travel.connect(_observe_exit)
	await stride_to(3.5)
	await interact()
	if not check(game.saved_unlocked_channels.has("A3_10:perm_lung_core_b"), "take the tide core beyond the tier gate"):
		return
	await wait_for(func(): return exit_target == "A3_13", "return valve emits travel to the hub")
	if game.rooms.has("A3_13"):
		await wait_for(func(): return game.current == "A3_13" and game.entry == "from_A3_10", "arrive in the integrated hub")

func _observe_exit(target: String, _spawn: String, _direction: Vector2, _offset: Vector2) -> void:
	exit_target = target

func check_wind_exits(rooms: Dictionary) -> void:
	var routes := {
		"A3_13": ["A3_06/down"], "A3_06": ["A3_07/down", "A3_13/up"],
		"A3_07": ["A3_06/up", "A3_08/up"],
		"A3_08": ["A3_13/up"]
	}
	for id: String in routes:
		var seen: Array[String] = []
		for layer in rooms[id].layerInstances:
			for entity in layer.get("entityInstances", []):
				if entity.__identifier != "ExitDoor":
					continue
				var fields := World.fields(entity.fieldInstances)
				if routes.has(fields.target_room):
					check(not fields.get("use_authored_spawn", false),
						id + " uses a physical seam to " + str(fields.target_room))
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
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	check_wind_exits(rooms)
	for id: String in PLACEMENT:
		var level: Dictionary = rooms[id]
		check(Rect2i(level.worldX, level.worldY, level.pxWid, level.pxHei) == PLACEMENT[id],
			id + " registered world footprint")
	for section: Callable in [four_fans, hidden_loop, wind_maze, seesaw_recovery, seesaw, tiers]:
		await section.call()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	await finish_playthrough_audio()
	if failures == 0:
		print("ACT3_MID_PUZZLES_PASS")
	quit(0 if failures == 0 else 1)
