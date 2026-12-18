extends SceneTree
## @playthrough_test
const MAIN := preload("res://scenes/main.tscn")
var game
var failed := false
func _initialize() -> void:
	run.call_deferred()
func steps(n: int) -> void:
	for i in n:
		await physics_frame
func input_event(action: StringName, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	e.strength = 1.0 if on else 0.0
	Input.parse_input_event(e)
func assert_case(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("A5_WIND_SEAM_FAIL ", label, " ", game.current, " ", game.player.position)
func run() -> void:
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await steps(4)
	game.enter("A5_04","from_A5_16")
	# Previous acts have already granted puffer; near-seam fixture starts at the authored return spawn.
	game.player.puffer_unlocked = true
	game.player.shrimp_unlocked = true
	var hp: int = game.player.half_hearts
	await steps(60)
	# ANTI_CHEESE: the authored spawn must not trigger the exit without input.
	assert_case(game.current == "A5_04" and game.player.half_hearts == hp, "落稳前不会自动换房或被首轮海胆击中")
	input_event("wr_jump", true)
	await steps(12)
	input_event("wr_jump", false)
	input_event("wr_inflate", true)
	await steps(3)
	input_event("wr_inflate", false)
	for i in 75:
		if game.current == "A5_16":
			break
		await steps(1)
	assert_case(game.current == "A5_16", "puffer rides real wind into the upper room")
	if game.current == "A5_16":
		assert_case(game.player.position.x > 352 and game.player.position.x < 384, "landing uses physical opening")
		assert_case(game.player.gravity_sign < 0.0, "retains correct inverted gravity in lower half")
		if game.player.inflated:
			input_event("wr_inflate", true)
			await steps(3)
			input_event("wr_inflate", false)
		for i in 60:
			if game.player.is_on_floor():
				break
			await steps(1)
		assert_case(game.player.is_on_floor(), "can come to rest in the landing pocket")
		# 镜面落脚点与井口相隔八格。先借实心顶反冲，再在空中补第二发。
		input_event("wr_up", true)
		input_event("wr_shoot", true)
		await steps(2)
		input_event("wr_shoot", false)
		await steps(14)
		input_event("wr_shoot", true)
		await steps(2)
		input_event("wr_shoot", false)
		input_event("wr_up", false)
		for i in 75:
			if game.current == "A5_04":
				break
			await steps(1)
		assert_case(game.current == "A5_04", "inverted recoil uses the same shaft to return")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.25).timeout
	if not failed:
		print("A5_WIND_SEAM_PASS")
	quit(1 if failed else 0)
