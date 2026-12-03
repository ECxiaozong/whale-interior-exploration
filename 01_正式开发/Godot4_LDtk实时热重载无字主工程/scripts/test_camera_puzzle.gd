extends SceneTree
## 验收：K18 移镜窥隙 + GazeEye 凝视开门 + ShyGate 离屏开启 + EchoMimic 屏外镜像替身踩板开门。

const MAIN := preload("res://scenes/main.tscn")
const SHOWCASE := "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("CAMERA_PUZZLE_FAIL ", msg)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(SHOWCASE).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(2)

	check(game.rooms.has("M14"), "机制展厅应包含 M14 摄像机与替身展厅")
	if game.rooms.has("M14"):
		game.enter("M14")
		await ticks(4)
		var room = game.room
		var shy_gates: Array = room.by_kind.get("ShyGate", [])
		var gaze_eyes: Array = room.by_kind.get("GazeEye", [])
		var mimics: Array = room.by_kind.get("EchoMimic", [])
		check(shy_gates.size() == 1 and gaze_eyes.size() == 1 and mimics.size() == 1, "M14 应挂载 ShyGate / GazeEye / EchoMimic")

		# 1. 默认视野在第一屏：ShyGate 在视野内应紧闭，GazeEye 在屏外未触发
		var sgate = shy_gates[0]
		var eye = gaze_eyes[0]
		var mimic = mimics[0]
		check(not sgate.is_open, "初始视野看到 ShyGate 时应保持紧闭")
		check(not eye.activated, "初始视野看不到 GazeEye 时不应触发")

		# 2. 平移摄像机至第二屏并钉住（pin=true）：ShyGate 离屏自动开启，凝视 GazeEye 0.6s 开闸
		game.set_camera_pan_target(Vector2(512.0, 0.0), true)
		for _f in 55:
			game._process(1.0 / 60.0)
			await physics_frame
		check(sgate.is_open and sgate.collision_layer == 0, "镜头移离后 ShyGate 应悄悄开启")
		check(eye.activated and room.channels.has("m14_gaze"), "移镜凝视 GazeEye 后应激活通道 m14_gaze")

		# 3. 镜头钉在第二屏时，操控主角向右走+跳过2格台阶，第二屏的 EchoMimic 实时同步踩上压板开 m14_mimic 闸门！
		var mx0: float = mimic.position.x
		Input.action_press("wr_right")
		await ticks(52)
		var jev := InputEventAction.new()
		jev.action = "wr_jump"
		jev.pressed = true
		game.player.handle_action(jev)
		await ticks(75)
		jev.pressed = false
		game.player.handle_action(jev)
		Input.action_release("wr_right")
		await ticks(6)
		check(mimic.position.x - mx0 > 80.0, "EchoMimic 应实时同步主角位移与跳跃，实际 dx=%.1f" % (mimic.position.x - mx0))
		var mimic_gate_open := false
		for g in room.by_kind.get("Gate", []):
			if str(g.get_meta("fields").channel) == "m14_mimic" and not g.visible:
				mimic_gate_open = true
		check(mimic_gate_open, "EchoMimic 踩上第二屏压板后应打开第一屏的 m14_mimic 闸门")

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点")
	if failures == 0:
		print("CAMERA_PUZZLE_PASS")
	quit(0 if failures == 0 else 1)
