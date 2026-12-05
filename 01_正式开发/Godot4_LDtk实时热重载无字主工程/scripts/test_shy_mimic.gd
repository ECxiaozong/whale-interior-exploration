extends SceneTree

const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("SHY_MIMIC_FAIL ", message)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(5)
	game.enter("A1_02", "from_west")
	var m = game.room.by_kind.EchoMimic[0]
	var p = game.player
	var gate = game.room.by_kind.Gate.filter(func(g): return g.get_meta("fields").channel == "a1_02_echo")[0]
	var art = gate.get_node("Art")
	check(m.collision_layer == 0 and m._light.energy == 0, "进房时不能闪现或误压机关")
	p._respawn_at(Vector2(260, 208))
	game._update_camera(true)
	await ticks(30)
	check(m.get_shape_owners().size() == 1 and absf(m.position.y - 208) < 0.2, "替身应贴地")
	check(art._glow.self_modulate.a < 0.01, "暗道外锁石不应自发光")
	p._respawn_at(Vector2(401, 256))
	game._update_camera(true)
	await ticks(40)
	check(art._glow.self_modulate.a > 0.75, "进入暗道应渐亮")
	check(m.collision_layer == 16 and not m.in_sight(), "底道与替身分处两屏，靠近仍能现身")
	# 右屏低台与东门前的替身之间，视线会擦过箱顶。
	var saved_pos: Vector2 = m.position
	m.position = Vector2(918, 208)
	p._respawn_at(Vector2(669, 176))
	game._update_camera(true)
	await ticks(1)
	var eye_ray := PhysicsRayQueryParameters2D.create(m.position + Vector2.UP * 9,
		p.body_rect().get_center() + Vector2.UP * 2, 1, [m.get_rid(), p.get_rid()])
	var hit: Dictionary = m.get_world_2d().direct_space_state.intersect_ray(eye_ray)
	check(hit.get("collider") == game.room.by_kind.Crate[0], "复现站位必须确实被箱顶遮挡")
	check(m.in_sight() and m._shy_alpha == 0 and m._light.energy == 0 and m.collision_layer == 0,
		"同区即使隔箱也须当帧熄光、消失、停用碰撞")
	var high_plate = game.room.by_kind.Plate[0]
	m.position = Vector2(high_plate.position.x, 128)
	await ticks(3)
	check(not high_plate.get_meta("down", false), "同区隐藏的替身不能踩板")
	p._respawn_at(Vector2(260, 208))
	m.position = Vector2(521, 208)
	await ticks(16)
	check(m._shy_alpha > 0.99, "位于另一屏仍可模仿")
	Input.action_press("wr_left")
	await ticks(1)
	Input.action_release("wr_left")
	check(m.position.x < 520 and m._shy_alpha == 0 and m.collision_layer == 0, "替身跨界当帧不能露出半截")
	m.position = saved_pos
	p._respawn_at(Vector2(620,208))
	await ticks(20)
	check(m.collision_layer == 0 and m._light.energy == 0, "走到同侧无遮挡应躲藏")
	p.mimic_jump_seq += 1
	p.mimic_shot_seq += 1
	await ticks(3)
	p._respawn_at(Vector2(260, 208))
	game.set_camera_pan_target(Vector2(512, 0), true)
	await ticks(5)
	check(m.is_on_floor() and m._pulse == 0, "远处移镜时不能重放隐藏期间的动作")
	await ticks(35)
	check(m._shy_alpha > 0.99 and art._glow.self_modulate.a < 0.01, "移镜应看到替身，离开暗道应复暗")
	game.reset_camera_pan()
	p._respawn_at(Vector2(820, 208))
	game._update_camera(true)
	for direction in [-1, 1]:
		p.facing = direction
		await ticks(15)
		check(m._shy_alpha == 0 and m.collision_layer == 0, "普通镜头同屏时应躲藏，与角色朝向无关")
	# 从真实西口重新进房，利用东侧骨箱阻挡替身，校正两人间距再同步登台。
	game.enter("A1_01", "from_east")
	game.enter("A1_02", "from_west")
	await ticks(20)
	for leg in [["wr_right", 165, [65, 105, 141]], ["wr_right", 39, []],
			["wr_left", 167, [0, 106]], ["wr_right", 138, [28, 68, 104]]]:
		Input.action_press(leg[0])
		for i in leg[1]:
			if i in leg[2]:
				p._jump_requested = true
			await physics_frame
		Input.action_release(leg[0])
		await ticks(40)
	check(game.room.channels.has("a1_02_echo"), "同步踩双板应开启暗道门")
	game.enter("A1_01", "from_east")
	game.enter("A1_02", "from_west")
	check(game.room.channels.has("a1_02_echo"), "切房回来暗道门应保持解锁")
	m = game.room.by_kind.EchoMimic[0]
	game.room.by_kind.Crate[0].position = Vector2(904, 216)
	m.position = Vector2(995, 208)
	Input.action_press("wr_right")
	await ticks(50)
	Input.action_release("wr_right")
	check(m.position.x <= 1018 and m.is_on_floor(), "东门开启后替身不能走出地图")
	m.position = m.get_meta("origin")
	p._respawn_at(Vector2(970, 208))
	game._update_camera(true)
	await ticks(20)
	var original: Rect2 = game.camera_world_rect()
	key(KEY_S, true)
	await ticks(30)
	key(KEY_D, true)
	await ticks(12)
	key(KEY_D, false)
	await ticks(24)
	check(game.camera_pan_offset.x > 24 and game.camera_world_rect() == original, "S 加 D 贴右界推镜应仍在原屏")
	check(m._shy_alpha == 0 and m.collision_layer == 0 and m._light.energy == 0, "无效移镜不能让同屏替身现身")
	key(KEY_S, false)
	game.set_camera_pan_target(Vector2(-48, 0), true)
	await ticks(30)
	check(m._shy_alpha == 0 and m.collision_layer == 0, "小幅移镜并钉住也不能窥见原屏内的替身")
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	var drained := Time.get_ticks_msec() + 300
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drained:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后零孤儿节点")
	if failures == 0:
		print("SHY_MIMIC_PASS")
	quit(0 if failures == 0 else 1)
