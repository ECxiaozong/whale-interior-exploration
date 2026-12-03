extends SceneTree
## 验收：键盘斜向反冲手感四件套（反冲保护窗 / 双键解耦 / 蔚蓝反向冲 / 无字准星）。

const MAIN_SCENE := preload("res://scenes/main.tscn")

var failures: Array[String] = []
var last_aim := Vector2.ZERO

func _on_shot(aim: Vector2, _hit: Object, _recoil: bool) -> void:
	last_aim = aim

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> bool:
	if not ok:
		failures.append(msg)
		push_error("FAIL: " + msg)
	return ok

func step(frames: int) -> void:
	for _i in frames:
		await physics_frame

func _run() -> void:
	var game := MAIN_SCENE.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join("../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world").simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await step(2)
	game.enter("A1_01")
	await step(4)
	var hero = game.player
	hero.shrimp_unlocked = true

	# 1. 验证默认开启双键独立模式且存在纯无字准星节点
	check(hero.twin_stick_arrows == true, "默认应开启 WASD + 方向键独立开炮")
	check(hero._aim_reticle != null and hero._aim_reticle is Node2D, "应挂载无字准星节点")

	# 2. 验证「反冲保护窗」：按住 wr_left+wr_down 瞄左下开炮，不应被自己的左键抵消反冲！
	hero.global_position = Vector2(220, 176)
	hero.velocity = Vector2.ZERO
	hero.air_shot_ready = true
	await step(2)
	var x0: float = hero.global_position.x
	Input.action_press("wr_left")
	Input.action_press("wr_down")
	var ev := InputEventAction.new()
	ev.action = "wr_shoot"
	ev.pressed = true
	hero.handle_action(ev)
	await step(8)
	Input.action_release("wr_left")
	Input.action_release("wr_down")
	ev.pressed = false
	hero.handle_action(ev)
	var dx_protected: float = hero.global_position.x - x0
	check(dx_protected > 14.0, "按住左下开炮应靠反冲保护窗明显向右飞出，实际 dx=%.2f" % dx_protected)

	# 3. 验证「蔚蓝反向冲模式」：按右上 + 开炮，自动朝左下喷射并向右上飞出！
	hero.reverse_dash_aim = true
	hero.global_position = Vector2(220, 176)
	hero.velocity = Vector2.ZERO
	hero.air_shot_ready = true
	await step(12)
	last_aim = Vector2.ZERO
	hero.shot_fired.connect(_on_shot)
	var p0: Vector2 = hero.global_position
	Input.action_press("wr_right")
	Input.action_press("wr_up")
	ev.pressed = true
	hero.handle_action(ev)
	await step(8)
	Input.action_release("wr_right")
	Input.action_release("wr_up")
	ev.pressed = false
	hero.handle_action(ev)
	hero.shot_fired.disconnect(_on_shot)
	check(last_aim.x < -0.5 and last_aim.y > 0.5, "蔚蓝模式下按右上开炮应朝左下喷射，实际 %s" % [last_aim])
	check(hero.global_position.x - p0.x > 16.0 and hero.global_position.y - p0.y < -10.0,
		"蔚蓝模式下按右上开炮应向右上飞出，实际位移 %s" % [hero.global_position - p0])

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	if failures.is_empty():
		print("KEYBOARD_AIM_FEEL_PASS dx=%.1f reverse_aim=%s" % [dx_protected, last_aim])
		quit(0)
	else:
		quit(1)
