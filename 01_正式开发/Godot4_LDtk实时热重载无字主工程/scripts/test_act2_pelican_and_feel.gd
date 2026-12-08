extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var game
var hero
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> bool:
	if not ok:
		failed = true
		printerr("PELICAN_AND_FEEL_FAIL ", msg)
	return ok

func ticks(n := 4) -> void:
	for i in n:
		await physics_frame

func _send_action(act: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(act)
	else:
		Input.action_release(act)
	var ev := InputEventAction.new()
	ev.action = act
	ev.pressed = pressed
	hero.handle_action(ev)

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var save := "user://qa_pelican_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.override_path = save
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(3)

	await _test_a2_10_squeeze_and_glass()
	await _test_a2_09_drop_through()
	await _test_a2_18_water_exit_and_orange_full()
	await _test_pelican_boss_and_a2_01_gate()
	await _test_a2_18b_crate_dash_and_boss_cam()

	game.free()
	root.get_node("AudioManager").stop_all()
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(save)
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点数恢复基线")
	if not failed:
		print("ACT2_PELICAN_AND_FEEL_PASS")
	quit(1 if failed else 0)

func _test_a2_10_squeeze_and_glass() -> void:
	game.enter("A2_10")
	await ticks(2)
	check(game.room.by_kind.get("GlassWall", []).size() == 1, "A2_10 存在透明海玻璃墙")
	# 实机挤过 A2_10 左上缝隙 (x=8, y=5..6)
	hero._respawn_at(Vector2(6.5 * 16.0, 8.0 * 16.0))
	await ticks(6)
	Input.action_press("wr_right")
	_send_action("wr_jump", true)
	await ticks(9)
	_send_action("wr_jump", false)
	await ticks(38)
	Input.action_release("wr_right")
	check(hero.global_position.x > 8.6 * 16.0 and hero.global_position.y <= 7.5 * 16.0,
		"A2_10 左上 1 格缝应能真实跃上并水平挤过，当前=%s" % str(hero.global_position))
	# 从 A2_13 左上角密室门切入 A2_10 玻璃密室
	game.enter("A2_13")
	await ticks(2)
	check(str(game.room.settings.get("camera_mode", "")) == "snap", "A2_13 相机模式应为 snap")
	hero._respawn_at(Vector2(2.0 * 16.0, 6.0 * 16.0))
	await ticks(4)
	Input.action_press("wr_left")
	for i in 25:
		await physics_frame
		if game.current == "A2_10":
			break
	Input.action_release("wr_left")
	check(game.current == "A2_10" and game.entry == "from_A2_13_secret", "应从 A2_13 左上密室门进入 A2_10 隐藏房")

func _test_a2_09_drop_through() -> void:
	game.enter("A2_09")
	await ticks(2)
	hero._respawn_at(Vector2(20.0 * 16.0, 14.0 * 16.0))
	await ticks(8)
	var before_y: float = hero.global_position.y
	Input.action_press("wr_down")
	_send_action("wr_jump", true)
	await ticks(1)
	_send_action("wr_jump", false)
	await ticks(14)
	check(hero.global_position.y > before_y + 18.0, "A2_09 右下竖井应支持 下+跳 穿透单向台下落")
	# 再落穿 y=16 底层单向台直通 y=17 ExitDoor 到 A2_18
	_send_action("wr_jump", true)
	await ticks(1)
	_send_action("wr_jump", false)
	for i in 26:
		await physics_frame
		if game.current == "A2_18":
			break
	Input.action_release("wr_down")
	check(game.current == "A2_18" and game.entry == "from_A2_09_gallery", "A2_09 右下竖井应切入 A2_18 上廊")

func _test_a2_18_water_exit_and_orange_full() -> void:
	game.enter("A2_18")
	await ticks(2)
	# 在水池左端 (x=18.8, y=16) 向左普通跳，利用出水破面助力顺利跳上左岸台 (x=17, y=14)
	hero._respawn_at(Vector2(18.8 * 16.0, 16.0 * 16.0))
	await ticks(4)
	Input.action_press("wr_left")
	_send_action("wr_jump", true)
	await ticks(10)
	_send_action("wr_jump", false)
	await ticks(14)
	Input.action_release("wr_left")
	check(hero.global_position.x < 18.2 * 16.0 and hero.global_position.y <= 14.2 * 16.0,
		"A2_18 水池普通跳应能顺利跳上左岸，当前=%s" % str(hero.global_position))
	# 满血按 E 吃普通红橘子（且 Gate 滑行动画校验）
	game.enter("A2_12")
	await ticks(2)
	var nook_o: Area2D = game.room.by_kind["Orange"][0]
	hero._set_health(hero.health_limit)
	hero._respawn_at(nook_o.position + Vector2.DOWN * 8.0)
	await ticks(2)
	check(hero.nearby_orange() == nook_o and hero.try_eat_orange() and not nook_o.visible, "满血靠近按 E 可吃掉普通红橘子")

func _test_pelican_boss_and_a2_01_gate() -> void:
	game.enter("A2_13")
	await ticks(2)
	var bosses: Array = game.room.by_kind.get("PelicanBoss", [])
	if not check(bosses.size() == 1, "A2_13 应存在 1 个 PelicanBoss"):
		return
	var boss = bosses[0]
	hero.shrimp_unlocked = true
	# 虾炮连震 3 条池鱼喂给鹈鹕
	for i in 3:
		var fish = boss.fishes[0]
		fish.state = "swim"
		fish.pos = Vector2(boss.arena.position.x + 90.0, boss.water_y + 6.0)
		boss.launch_fish(fish)
		boss.eat_fish(fish)
		await ticks(1)
	check(boss.state == "satisfied" and boss.badge_active, "喂饱 3 条鱼后鹈鹕退回管道并掉落徽章")
	hero._respawn_at(boss.badge_pos + Vector2.DOWN * 6.0)
	await ticks(3)
	check(game.saved_unlocked_channels.has("badge:pelican") and game.hud.has_pelican_badge, "拾取鹈鹕徽章应写入存档并亮起 HUD 图标")
	# 带徽章回到 A2_01 接近西侧石柱门自动解锁 + 触发滑动关动画
	game.enter("A2_01")
	await ticks(2)
	var gate: StaticBody2D = game.room.by_kind["Gate"][0]
	check(gate.visible, "A2_01 西侧鹈鹕石柱门初始锁定")
	hero._respawn_at(gate.position + Vector2(20.0, 16.0))
	await ticks(4)
	check(not gate.visible and gate.collision_layer == 0, "持鹈鹕徽章靠近石柱门后自动打开")
	var vis = gate.get_meta("slide_visual")
	await ticks(12)
	check(vis.open_t > 0.5, "GateSlideVisual 应推进平滑开门动画")


func _test_a2_18b_crate_dash_and_boss_cam() -> void:
	# 1. 验证 A2_13 Boss 区居中平滑相机
	game.enter("A2_13")
	await ticks(2)
	var b_center: Vector2 = game.room.boss_camera_rect.get_center()
	hero._respawn_at(Vector2(b_center.x + 24.0, game.room.by_kind["PelicanBoss"][0].water_y - 4.0))
	await ticks(36)
	check(game.camera.position.distance_to(b_center) < 6.0, "进入 Boss 区镜头应平滑居中锁定擂台")

	# 2. A2_18B 无箱时纯空气横冲够不过 5 格刺坑；推下 A2_11 木箱后靠硬面反冲稳过
	game.enter("A2_18B")
	await ticks(2)
	hero.shrimp_unlocked = true
	var b_crate: PhysicsBody2D = game.room.by_kind["Crate"][0]
	check(b_crate.collision_layer == 0, "未推箱前 A2_18B 底层木箱未落下")
	hero._respawn_at(Vector2(17.6 * 16.0, 29.0 * 16.0))
	await ticks(4)
	Input.action_press("wr_right")
	_send_action("wr_shoot", true)
	_send_action("wr_shoot", false)
	Input.action_release("wr_right")
	Input.action_press("wr_left")
	await ticks(18)
	Input.action_release("wr_left")
	check(hero.global_position.x > 11.8 * 16.0, "无箱借力时空气反冲无法直接越过 5 格刺坑")

	game.enter("A2_11")
	await ticks(2)
	var chute_crate: PhysicsBody2D = game.room.by_kind["Crate"][0]
	chute_crate.global_position = game.room.by_kind["Plate"][0].global_position + Vector2(0.0, -6.0)
	await ticks(4)
	check(game.saved_unlocked_channels.has("A2_11:a2_11_crate_drop"), "A2_11 推箱落井应永久记录 a2_11_crate_drop")

	game.enter("A2_18B")
	await ticks(2)
	b_crate = game.room.by_kind["Crate"][0]
	check(b_crate.collision_layer != 0, "激活后 A2_18B 底层出现落箱硬面")
	hero._respawn_at(Vector2(18.0 * 16.0, 29.0 * 16.0))
	hero._set_health(hero.health_limit)
	await ticks(4)
	Input.action_press("wr_right")
	_send_action("wr_shoot", true)
	_send_action("wr_shoot", false)
	Input.action_release("wr_right")
	Input.action_press("wr_left")
	await ticks(18)
	Input.action_release("wr_left")
	check(hero.global_position.x <= 12.0 * 16.0, "背靠落箱贴顶横冲应稳稳越过 5 格刺坑，当前=%s" % str(hero.global_position))

	# 3. 河豚漂浮在水面时不应持续鬼畜激浪/连播破水音效
	game.enter("A2_18")
	await ticks(2)
	hero.puffer_unlocked = true
	hero._respawn_at(Vector2(18.8 * 16.0, 15.2 * 16.0))
	if not hero.inflated:
		hero._try_toggle()
	await ticks(30)
	var breach_hits := 0
	var audio := root.get_node("AudioManager")
	var cb := func(cue: String):
		if cue == "puffer_water_breach":
			breach_hits += 1
	audio.effect_played.connect(cb)
	await ticks(60)
	audio.effect_played.disconnect(cb)
	check(breach_hits == 0, "河豚水面静止漂浮时禁止连续误触发破水激浪，触发次数=%d" % breach_hits)
