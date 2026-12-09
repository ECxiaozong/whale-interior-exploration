extends SceneTree
## @playthrough_test
## A2_S1: spawn naturally, no free pickup on entry, jump across to #13.
const MAIN = preload("res://scenes/main.tscn")
func _initialize() -> void:
	run.call_deferred()
func jump_event(pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = "wr_jump"
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
func run() -> void:
	var game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join("../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world").simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if not game.rooms.has("A2_S1"):
		printerr("A2_S1 missing from formal world")
		quit(1)
		return
	game.enter("A2_S1", "from_A2_16")
	for i in 12:
		await physics_frame
	var layer = game.room.grid.midground
	var rewards: Array = game.room.by_kind.get("SpecialOrange", [])
	if layer == null or layer.collision_enabled or layer.get_used_cells().size() < 40 or rewards.size() != 1 or rewards[0].get_meta("variant") != 13:
		printerr("A2_S1 failed to load the built silhouette and variant 13")
		quit(1)
		return
	var fruit: Area2D = rewards[0]
	print("start ", game.player.position, " fruit ", fruit.position)
	# ANTI_CHEESE: entering alone must not auto-collect the reward.
	if game.saved_special_oranges.has("13"):
		printerr("variant 13 collected on entry before input")
		quit(1)
		return
	var target_x := fruit.position.x
	jump_event(true)
	Input.action_press("wr_right")
	for i in 44:
		await physics_frame
		if game.player.position.x >= target_x - 2.0:
			Input.action_release("wr_right")
		if i == 11:
			jump_event(false)
		if game.saved_special_oranges.has("13") or game.current != "A2_S1":
			break
	Input.action_release("wr_right")
	jump_event(false)
	var ok: bool = game.saved_special_oranges.has("13") and not game.saved_special_oranges.has("12")
	print("A2_S1_PICKUP_", "PASS" if ok else "FAIL", " pos=", game.player.position, " saved=",game.saved_special_oranges.keys())
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.3, true, false, true).timeout
	quit(0 if ok else 1)
