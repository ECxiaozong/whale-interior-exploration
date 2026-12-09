extends SceneTree
## @playthrough_test
## Read the authored Tiled world and play M15 from its real spawn.
const MAIN := preload("res://scenes/main.tscn")
const SHOWCASE := "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"
var game
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("SHRIMP_SHOWCASE_FAIL ", msg)
func steps(n: int) -> void:
	for i in n:
		await physics_frame
func tap(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	ev.strength = 1.0
	Input.parse_input_event(ev)
	await steps(3)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await steps(3)
func walk(x: float) -> void:
	var right: bool = game.player.position.x < x
	var action := "wr_right" if right else "wr_left"
	Input.action_press(action)
	for i in 130:
		await physics_frame
		var current_x: float = game.player.position.x
		if (right and current_x >= x) or (not right and current_x <= x):
			break
	Input.action_release(action)
	await steps(4)
func run() -> void:
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(SHOWCASE).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await steps(4)
	if not game.rooms.has("M15"):
		printerr("SHRIMP_SHOWCASE_FAIL Tiled room M15 missing")
		quit(1)
		return
	game.enter("M15", "start")
	await steps(10)
	var drop = game.room.by_kind.get("ShrimpDropPlatform", [null])[0]
	if drop == null:
		printerr("SHRIMP_SHOWCASE_FAIL suspension object missing")
		quit(1)
		return
	var before_y: float = drop.position.y
	# ANTI_CHEESE: before the ability is acquired, pressing fire near the target cannot release the platform.
	await tap("wr_shoot")
	check(not drop.has_released() and drop.collision_layer == 0, "empty-fire must leave slab suspended")
	await walk(72.0)
	var interact := InputEventKey.new()
	interact.physical_keycode = KEY_E
	interact.keycode = KEY_E
	interact.pressed = true
	Input.parse_input_event(interact)
	await steps(3)
	var interact_up := InputEventKey.new()
	interact_up.physical_keycode = KEY_E
	interact_up.keycode = KEY_E
	interact_up.pressed = false
	Input.parse_input_event(interact_up)
	await steps(25)
	check(game.player.shrimp_unlocked, "the practice altar grants shrimp from gameplay input")
	await walk(104.0)
	await tap("wr_shoot")
	check(drop.has_released() and not drop.is_landed(), "direct shrimp hit must start but not teleport the fall")
	await steps(45)
	check(drop.is_landed() and drop.position.y > before_y + 80.0, "lowered slab becomes solid")
	await walk(203.0)
	check(absf(game.player.position.x-203.0) < 8.0 and game.player.is_on_floor()
		and absf(game.player.position.y - 192.0) < 2.0, "player can really walk onto and stand on the dropped slab")
	await walk(290.0)
	await tap("wr_shoot")
	await steps(60)
	var gate = game.room.by_kind["Gate"][0]
	check(gate.collision_layer == 0, "second shot-only target opens the linked gate")
	game.enter("M13","start")
	game.enter("M15","start")
	await steps(12)
	check(game.room.by_kind["ShrimpDropPlatform"][0].is_landed(), "leaving and returning preserves released platform")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.3, true, false, true).timeout
	if failures == 0:
		print("SHRIMP_SHOWCASE_PASS")
	quit(0 if failures == 0 else 1)
