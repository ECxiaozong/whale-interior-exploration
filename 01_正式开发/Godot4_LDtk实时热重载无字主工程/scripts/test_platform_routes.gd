## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "PLATFORM_ROUTES"

func route_sections() -> Array[Callable]:
	return [south_well, gallery, stomach_shaft, guarded_wells, returns]

func key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func jump_with(code: Key) -> void:
	key_event(code, true)
	await ticks(8)
	key_event(KEY_SPACE, true)
	await ticks(2)
	key_event(KEY_SPACE, false)
	await ticks(6)
	key_event(code, false)
	await ticks(60)

func check_lighting(can_drop: bool) -> void:
	var count := 0
	for body in game.room.grid.get_children():
		var fx = body.get_node_or_null("PlatformFX")
		if fx == null or fx.leaf != can_drop: continue
		count += 1
		check(fx.material == null, "骨托与瓣膜应随房间光照，不自发光")
		check(not fx.hint, "远处的平台不应显示教学按键")
	check(count > 0, "房间应包含待验收的平台")

func south_well() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.enter("A1_05", "from_west")
	await ticks(45)
	check_lighting(false)
	await walk(13.5, 0, 24)
	# ANTI_CHEESE: 空手从西入口不能借骨台绕过脆岩和东闸，直达第二幕。
	check(hero.is_on_floor() and not hero.shrimp_unlocked and hero.position.y < 209, "南井上沿")
	await jump_with(KEY_S)
	await walk(15.5, 0, 24)
	await jump_with(KEY_S)
	check(game.current == "A1_05" and hero.position.y < 209 and not hero.learned_membrane, "南井拒绝下穿")
	game.enter("A1_05", "from_south")
	await ticks(45)
	await walk(14.45)
	await walk(13.6, 1)
	check(game.current == "A1_05" and hero.is_on_floor() and hero.position.y < 209, "从下方仍能向上穿过骨台")

func support_fx():
	var bodies = hero.drop_supports()
	return bodies[0].get_node("PlatformFX") if bodies.size() == 1 else null

func gallery() -> void:
	game.enter("A2_05", "start")
	await ticks(45)
	await walk(12.5, 0, 45)
	key_event(KEY_S, true)
	await ticks(32)
	check(hero.camera_pan_locked, "多屏房的普通骨台仍可用 S 移镜")
	key_event(KEY_S, false)
	await ticks(45)
	game.enter("A3_13", "from_A2_28")
	await ticks(45)
	check_lighting(true)
	await walk(17.5, 0, 6, 600)
	var leaf = support_fx()
	if not check(leaf != null and not leaf.hint, "刚踏上瓣膜不能立刻弹出按键"): return
	await ticks(39)
	if not check(leaf != null and leaf.hint, "总厅上廊停步后出现键帽"):
		return
	key_event(KEY_DOWN, true)
	await ticks(12)
	check(leaf.wrong_arrow and not leaf.confirm, "瞄准方向下不能点亮移动键")
	key_event(KEY_DOWN, false)
	await jump_with(KEY_DOWN)
	check(hero.is_on_floor() and absf(hero.position.y-144) < 0.1 and leaf.hint, "误按方向键加跳仍留在上廊")
	key_event(KEY_S, true)
	await ticks(58)
	check(leaf.confirm and not hero.learned_membrane and not hero.camera_pan_locked, "跟随键帽长按 S 不应锁入移镜")
	key_event(KEY_SPACE, true)
	await ticks(2)
	key_event(KEY_SPACE, false)
	await ticks(6)
	key_event(KEY_S, false)
	await ticks(60)
	await walk(17.0, 0, 52)
	leaf = support_fx()
	if not check(leaf != null and hero.learned_membrane and not leaf.hint, "成功下穿后不再重复提示"):
		return
	await jump_with(KEY_S)
	await ticks(60)
	check(game.current == "A3_08" and game.entry == "from_A3_13", "第二次下穿进入避刺风廊")

func stomach_shaft() -> void:
	game.enter("A2_09", "from_A2_10")
	await ticks(24)
	await walk(20.5)
	for y in [12, 14, 16]:
		if not check(support_fx() != null and absf(hero.position.y-16*y) < 0.1, "落到胃袋竖井第 %d 行" % y):
			return
		await jump_with(KEY_S)
	check(game.current == "A2_18" and game.entry == "from_A2_09_gallery", "三段下穿进入上廊")

	await walk(32, 0, 42, 210)
	check(game.current == "A2_12" and game.entry == "from_A2_18", "副井连通圣堂上廊")
	await walk(16, 0, 90)
	check(game.current == "A2_12" and hero.position.y <= 12 * 16 and not hero.shrimp_unlocked, "上廊未直达虾灵")

func guarded_wells() -> void:
	# ANTI_CHEESE: 北回程口的骨台不能像副井瓣膜一样向下穿过。
	game.enter("A2_11", "from_A2_02")
	await ticks(65)
	await jump_with(KEY_S)
	check(game.current == "A2_11" and hero.is_on_floor() and absf(hero.position.y - 112) < 1, "上返骨台拒绝下穿")
	game.enter("A2_18", "from_A2_09")
	await ticks(45)
	await jump_with(KEY_S)
	check(game.current == "A2_18" and hero.is_on_floor() and absf(hero.position.y - 32) < 1, "主井骨台挡住向下穿行")

func returns() -> void:
	for step in [["A2_13A", "from_A2_14", 17.5, 10], ["A2_14", "from_A2_17", 10.55, 12]]:
		game.enter(step[0], step[1])
		await ticks(48)
		await walk(step[2])
		if not check(support_fx() != null, "北口沿右侧落到回程瓣膜"):
			return
		await jump_with(KEY_S)
		check(game.current == step[0] and absf(hero.position.y-16*step[3]) < 0.1, "离开入口夹层")
	for step in [["A3_09", "from_A3_13", "A3_13"], ["A2_28", "from_27", "A2_27"]]:
		game.enter(step[0], step[1])
		await ticks(48)
		await jump_with(KEY_S)
		check(game.current == step[2], "下穿返回 " + step[2])
