extends SceneTree
## @playthrough_test
## A hit opens the linked gate; a wall, walking and a touching crate must not.
const MAIN := preload("res://scenes/main.tscn")
var game
var fails := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, text: String) -> void:
	if not ok:
		fails += 1
		printerr("SHOT_SWITCH_FAIL ", text)
func steps(n: int) -> void:
	for i in n:
		await physics_frame
func use_action(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)
func fire() -> void:
	use_action("wr_shoot", true)
	await steps(3)
	use_action("wr_shoot", false)
	await steps(3)
func ent(kind: String, id: String, x: int, y: int, attrs: Dictionary, h := 16) -> Dictionary:
	var fields := []
	for k in attrs:
		fields.append({"__identifier": k, "__value": attrs[k]})
	return {"__identifier": kind, "iid":id, "px":[x,y], "width":16, "height":h,
		"__pivot":[0.5, 0.5], "fieldInstances":fields}
func fixture(mode: String) -> Dictionary:
	var walls := []
	walls.resize(32 * 18)
	walls.fill(0)
	for x in 32:
		walls[16 * 32 + x] = 1
		walls[17 * 32 + x] = 1
	if mode == "walled":
		walls[15 * 32 + 6] = 1
	var entities := [
		ent("Spawn", "spawn", 80, 244, {"spawn_id":"start"}),
		ent("ToggleSwitch", "shot", 116, 247 if mode != "miss" else 228, {"channel":"shot", "shot_only":true}),
		ent("Gate", "gate", 184, 232, {"channel":"shot", "requires_plates":0}, 48),
	]
	if mode == "air":
		entities[1] = ent("ToggleSwitch", "shot", 116, 170, {"channel":"shot", "shot_only":true}, 32)
	if mode == "crate":
		entities.append(ent("Crate", "crate", 112, 248, {}))
	var fields := []
	for key in {"act": 2, "bgm_track": "act2_stomach", "shader_id": 1, "mirror_y": -1, "camera_mode": "lock"}:
		fields.append({"__identifier":key,"__value":{"act": 2, "bgm_track": "act2_stomach", "shader_id": 1, "mirror_y": -1, "camera_mode": "lock"}[key]})
	return {"identifier":mode,"worldX":0,"worldY":0,"pxWid":512,"pxHei":288,"fieldInstances":fields,"layerInstances":[
		{"__identifier":"Terrain","__cWid":32,"__cHei":18,"intGridCsv":walls},
		{"__identifier":"Fluids","__cWid":32,"__cHei":18,"intGridCsv":[]},
		{"__identifier":"Entities","entityInstances":entities}]}
func run() -> void:
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if game.watcher.world_ready.is_connected(game._load_world):
		game.watcher.world_ready.disconnect(game._load_world)
	var rooms := {}
	for mode in ["clear", "walled", "crate", "miss", "air"]:
		rooms[mode] = fixture(mode)
	game._load_world(rooms)
	# ANTI_CHEESE: physically visit the crystal without firing. Even touch/box overlap must do nothing.
	game.enter("clear", "start")
	await steps(12)
	Input.action_press("wr_right")
	for i in 48:
		await physics_frame
		if game.player.position.x >= 116:
			break
	Input.action_release("wr_right")
	check(game.player.position.x >= 115.0 and not game.room.channels.has("shot"), "physical contact must not activate")
	game.player.shrimp_unlocked = true
	for mode in ["walled", "crate", "miss"]:
		game.enter(mode, "start")
		await steps(20)
		check(not game.room.channels.has("shot"), mode + " resting state must stay off")
		await fire()
		check(not game.room.channels.has("shot"), mode + " shot must stay off")
	game.enter("clear", "start")
	await steps(30)
	check(game.room.entities["gate"].visible, "gate closed on entry")
	await fire()
	await steps(50)
	check(game.room.channels.has("shot") and game.room.entities["gate"].collision_layer == 0, "real shot latches the linked gate")
	# ANTI_CHEESE: 同一高处横射，先跳再打硬地会耗尽空中炮，地面起炮则保留一发。
	for jump_first in [true, false]:
		game.enter("air", "start")
		await steps(24)
		if jump_first:
			use_action("wr_jump", true)
			await steps(2)
			use_action("wr_jump", false)
		Input.action_press("wr_down")
		await fire()
		Input.action_release("wr_down")
		await steps(14)
		check(not game.player.is_on_floor() and game.player._cooldown == 0 and
			absf(game.player.body_rect().get_center().y - 170) < 16, "冷却结束时空中对准水晶")
		Input.action_press("wr_right")
		await fire()
		Input.action_release("wr_right")
		await steps(12)
		check(game.room.channels.has("shot") != jump_first, "只有空中首发能点亮高处水晶")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.25, true, false, true).timeout
	if fails == 0:
		print("SHRIMP_SHOT_ONLY_PASS")
	quit(0 if fails == 0 else 1)
