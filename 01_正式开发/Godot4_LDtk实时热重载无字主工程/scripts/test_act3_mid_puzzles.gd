## @playthrough_test
extends SceneTree
## Each case starts at a real incoming doorway. The small in-memory world
## index allows this suite to run before the shared world index is merged.
const MAIN := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const World := preload("res://scripts/ldtk_world_loader.gd")
const WindJelly := preload("res://scripts/act3_wind_jelly_fx.gd")
const SlowGate := preload("res://scripts/act3_slow_gate_fx.gd")
const Seesaw := preload("res://scripts/act3_seesaw_fx.gd")
const PLACEMENT := {
	"A3_07": Rect2i(512,2016,512,288), "A3_07S": Rect2i(1024,2016,512,288),
	"A3_08": Rect2i(512,2304,1024,576), "A3_09": Rect2i(1024,2880,512,288),
	"A3_10": Rect2i(1536,2880,512,576)
}
var game
var hero
var failures := 0
var exit_target := ""

func _initialize() -> void:
	run.call_deferred()

func snapshot() -> Dictionary:
	var maps: Array = []
	for id: String in PLACEMENT:
		var r: Rect2i = PLACEMENT[id]
		maps.append({"fileName":"03_第三幕_肺腔/%s.tmj" % id, "x":r.position.x,
			"y":r.position.y, "width":r.size.x, "height":r.size.y})
	var index := {"maps":maps}
	var path := ProjectSettings.globalize_path("res://").path_join(World.FORMAL_WORLD).simplify_path()
	var registered := World.parse_world_from_path(path)
	if registered.has_all(PLACEMENT.keys()):
		return registered
	var loader := Tiled.new()
	var files := loader.read_dependencies(index, path)
	return loader.assemble_rooms(index, files)

func ticks(count: int) -> void:
	for _i in count:
		await physics_frame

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

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func interact() -> void:
	key(KEY_E, true)
	await ticks(3)
	key(KEY_E, false)
	await ticks(3)

func tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	await ticks(2)
	event.pressed = false
	root.push_input(event)
	await ticks(2)

func walk(tile_x: float, limit := 420) -> void:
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
	await walk(tile_x, 90)
	key(KEY_SPACE, false)
	await ticks(40)

func gate(channel: String) -> SlowGate:
	for body in game.room.by_kind.Act3SlowGate:
		if body.fields.get("channel", "") == channel:
			return body
	return null

func start_case(id: String, from_room: String) -> void:
	game.enter(id, "from_" + from_room)
	# Both spirits are granted upstream in the campaign.
	hero.puffer_unlocked = true
	hero.shrimp_unlocked = true
	await ticks(70)

func four_fans() -> void:
	await start_case("A3_07", "A3_06")
	await walk(16.5)
	await interact()
	if not check(game.room.channels.get("a3_07_master_fans", false), "ground lever powers the gills"):
		return
	var hatch = gate("")
	for i in 4:
		var x := 7.5 + 6.0 * i
		await walk(x)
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
			await walk(5)
			await ticks(30)
			if not check(game.current == "A3_07" and hatch.progress == 0.0 and hero.is_on_floor() and absf(hero.position.x - 80) < 3.0, "three pawls still support the player"):
				return
	await walk(5)
	await wait_for(func(): return game.current == "A3_08", "fourth pawl opens the down exit")

func hidden_loop() -> void:
	await start_case("A3_07", "A3_06")
	await walk(28.5)
	await jump_to(32)
	if not check(game.current == "A3_07S", "jump through the shadowed east seam"):
		return
	var b = gate("hs_b")
	var c = gate("hs_c")
	var d = gate("hs_d")
	await walk(6.5)
	if not await wait_for(func(): return b.progress > 0.98, "rising jelly opens b"):
		return
	# ANTI_CHEESE: take no action. After contact ends the open blade actually
	# passes through a partial closing position, then seals the original gap.
	if not await wait_for(func(): return b.progress > 0.2 and b.progress < 0.8, "b returns gradually"):
		return
	if not await wait_for(func(): return b.progress <= 0.01, "unheld b closes"):
		return
	await walk(15.5, 520)
	await jump_to(18.5)
	await jump_to(24.5)
	if not check(bool(game.room.toggle_phases.get("hs_fans", 0)), "upper gallery powers both currents"):
		return
	await walk(20.5)
	await ticks(30)
	await wait_for(func(): return c.progress > 0.96, "open return jet delivers the bell to c", 650)
	if not check(not d.latched, "repeated c sweeps cannot release the escape gate"):
		return
	await walk(25.5)
	await interact()
	if not check(bool(game.room.toggle_phases.get("hs_baffle", 0)), "cross c and deploy the wind shutter"):
		return
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	if not await wait_for(func(): return jelly.rebound_channels.has("hs_baffle"), "bell completes a new bottom rebound", 740):
		return
	if not await wait_for(func(): return d.progress > 0.99, "redirected upstroke reaches d", 600):
		return
	await walk(30.4)
	await ticks(4)
	if not check(game.saved_special_oranges.has("17"), "collect the hidden orange before the return seam"):
		return
	await walk(32)
	await wait_for(func(): return game.current == "A3_07" and hero.position.x > 26 * 16,
		"east escape returns to the authored right-hand landing")

func wall_between(a: Vector2, b: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(a * 16, b * 16, 1)
	var hit: Dictionary = hero.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("safe_floor")

func wind_maze() -> void:
	await start_case("A3_08", "A3_07")
	await wait_for(func(): return hero.is_on_floor(), "drop the full entry shaft")
	# ANTI_CHEESE: the three red boxes in the sketch are physical terrain.
	await walk(40, 450)
	if not check(hero.position.x < 33 * 16 and wall_between(Vector2(31,32), Vector2(42,32))
			and wall_between(Vector2(31,26), Vector2(31,18))
			and wall_between(Vector2(49,12), Vector2(49,18)), "all three cuts are sealed by rock"):
		return
	await walk(28.5)
	await interact()
	await walk(11.5)
	await ticks(12)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x > 53 * 16, "F1 and F2 carry the puffer around A", 850):
		return
	await tap(&"wr_inflate")
	await ticks(70)
	await walk(57.5)
	await interact()
	if not check(gate("maze_b").latched, "open north lock at B"):
		return
	await walk(50.5)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x < 20 * 16, "F3 carries the player across B", 510):
		return
	await tap(&"wr_inflate")
	await ticks(100)
	await walk(23.5)
	key(KEY_SPACE, true)
	await ticks(45)
	key(KEY_SPACE, false)
	if not check(gate("maze_c").latched, "jump into the recessed C switch"):
		return
	await walk(19)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.x > 33 * 16 and hero.position.y < 19 * 16,
			"F4 feeds the cleared F5 shaft", 420):
		return
	await tap(&"wr_inflate")
	await ticks(60)
	await walk(44, 150)
	if not check(hero.position.x < 43 * 16 and not gate("").latched, "control door holds before collecting the orange"):
		return
	await walk(29.5)
	await interact()
	if not check(gate("").latched and game.temp_collected.get("lung_maze_core", false), "eating the center orange withdraws the door"):
		return
	await walk(50)
	await wait_for(func(): return game.current == "A3_09", "leave through the east downshaft")

func seesaw() -> void:
	await start_case("A3_09", "A3_08")
	var plank: Seesaw = game.room.by_kind.Act3Seesaw[0]
	var low: CharacterBody2D = game.room.by_kind.Crate[0]
	var high: CharacterBody2D = game.room.by_kind.Crate[1]
	# Step off the outer edge of the catch shelf, then push inward off the loading lip.
	await walk(12.2)
	key(KEY_SPACE, true)
	Input.action_press(&"wr_left")
	await ticks(14)
	Input.action_release(&"wr_left")
	Input.action_press(&"wr_right")
	await tap(&"wr_shoot")
	Input.action_release(&"wr_right")
	await walk(2.5, 160)
	key(KEY_SPACE, false)
	await ticks(40)
	await walk(8)
	await ticks(50)
	if not check(low.position.x > 7 * 16 and plank.rotation < 0, "loaded left arm depresses"):
		return
	await jump_to(12.3) # Clear the loaded crate before crossing the beam.
	await walk(22.5)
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
	await walk(27.5)
	key(KEY_SPACE, false)
	await ticks(40)
	await walk(23.6)
	await ticks(40)
	await jump_to(19.5)
	await walk(8.8)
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
	await walk(21.5)
	await jump_to(27.5)
	await walk(32)
	await wait_for(func(): return game.current == "A3_10", "two real crates release the east exit")

func tiers() -> void:
	await start_case("A3_10", "A3_09")
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	var lift = gate("tier_a")
	var shutter = gate("tier_c")
	var exit_gate = gate("tier_exit")
	await walk(4.5)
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
		if drifting and lift.progress > 0.97 and hero.position.y < 23 * 16:
			break
	if not check(drifting and lift.progress > 0.9 and not shutter.latched and not exit_gate.latched, "a lifts the rider while d and exit stay closed"):
		return
	await jump_to(12.5)
	if not await wait_for(func(): return jelly.position.y >= 15 * 16 and jelly.position.y < 16.8 * 16,
			"time b on the middle track"):
		return
	await interact()
	if not check(not bool(game.room.toggle_phases.get("tier_fans", 0)), "b shuts down the fans"):
		return
	var stopped_y: float = jelly.position.y
	if not await wait_for(func(): return shutter.latched, "unpowered middle track reaches c"):
		return
	if not check(absf(jelly.position.y - stopped_y) < 4 and not exit_gate.latched, "stopped jets hold the tier and the top latch stays shut"):
		return
	await walk(14)
	await ticks(70)
	await walk(4.5)
	await interact()
	if not await wait_for(func(): return exit_gate.progress > 0.99, "restore lift through d and strike the top contact", 850):
		return
	game.room.travel.connect(_observe_exit)
	await walk(32)
	await wait_for(func(): return exit_target == "A3_11", "east doorway emits travel to A3_11")
	if game.rooms.has("A3_11"):
		await wait_for(func(): return game.current == "A3_11", "arrive in the integrated east room")

func _observe_exit(target: String, _spawn: String, _direction: Vector2, _offset: Vector2) -> void:
	exit_target = target

func run() -> void:
	var rooms := snapshot()
	if not rooms.has_all(PLACEMENT.keys()):
		printerr("ACT3_MID_FAIL could not load the five authored maps")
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
	for section: Callable in [four_fans, hidden_loop, wind_maze, seesaw, tiers]:
		await section.call()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.25).timeout
	if failures == 0:
		print("ACT3_MID_PUZZLES_PASS")
	quit(0 if failures == 0 else 1)
