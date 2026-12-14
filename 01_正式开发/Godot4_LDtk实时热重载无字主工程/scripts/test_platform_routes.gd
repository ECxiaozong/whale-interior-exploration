## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const Store := preload("res://scripts/save_store.gd")

func result_name() -> String:
	return "PLATFORM_ROUTES"

func route_sections() -> Array[Callable]:
	return [south_well, gallery, stomach_shaft, well_platforms, returns]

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
	var slot := "user://qa_membrane_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await teach_and_reload(slot)
	Store.clear_save(WORLD, slot)
	game.save_enabled = false

func approach_membrane() -> void:
	game.enter("A2_09", "from_A2_10")
	await ticks(24)
	await walk(27.6, 0, 6)
	await walk(24.4, 1, 32)
	await walk(20.8, 1, 21)

func teach_and_reload(slot: String) -> void:
	game.override_path = slot
	game.save_enabled = true
	await approach_membrane()
	var leaf = support_fx()
	if not check(leaf != null and not leaf.hint, "刚踏上瓣膜不能立刻弹出按键"): return
	await ticks(45)
	check(not leaf.hint, "停留不足一秒时不提示")
	await ticks(18)
	if not check(leaf.hint, "首次站稳一秒后出现键帽"): return
	key_event(KEY_DOWN, true)
	await ticks(12)
	check(leaf.wrong_arrow and not leaf.confirm, "瞄准方向下不能点亮移动键")
	key_event(KEY_DOWN, false)
	await ticks(140)
	check(not leaf.hint, "一轮键帽动画结束后消失")
	await ticks(80)
	check(not leaf.hint, "原地停留不重播")
	await jump_with(KEY_DOWN)
	await ticks(60)
	# ANTI_CHEESE: 瞄准方向下不能代替移动下键，也不能写入教学完成记录。
	check(support_fx() == leaf and not leaf.hint and not hero.learned_membrane, "误按方向键加跳仍留在原层，短时间重踩不再弹窗")
	check(Store.read_save(WORLD, slot).is_empty(), "仅看教学不写档")
	# 等冷却结束，站在原地仍不能重播。下一次落地才可再次演示。
	await ticks(30 * 60)
	check(not leaf.hint and hero.membrane_hint_cooldown == 0.0, "冷却结束不自动重播")
	await jump_with(KEY_DOWN)
	await ticks(60)
	check(support_fx() == leaf and leaf.hint, "尚未学会，间隔足够后重踩再次提示")
	key_event(KEY_S, true)
	await ticks(58)
	check(leaf.confirm and not hero.learned_membrane and not hero.camera_pan_locked, "长按 S 不应锁入移镜")
	key_event(KEY_SPACE, true)
	await ticks(2)
	key_event(KEY_SPACE, false)
	await ticks(6)
	key_event(KEY_S, false)
	await ticks(85)
	leaf = support_fx()
	if not check(leaf != null and absf(hero.position.y - 14 * 16) < 0.1 and hero.learned_membrane and not leaf.hint, "成功下穿到第二层不再提示"): return
	var saved := Store.read_save(WORLD, slot)
	check(game.MEMBRANE_TUTORIAL in saved.get("saved_unlocked_channels", []), "首次下穿立即存档")
	game.free()
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await approach_membrane()
	await ticks(78)
	leaf = support_fx()
	check(leaf != null and hero.learned_membrane and not leaf.hint, "重启读档不再教学")
	await jump_with(KEY_S)
	check(absf(hero.position.y - 14 * 16) < 0.1, "读档后仍能下穿")
	game.reset_save_and_restart()
	await approach_membrane()
	await ticks(78)
	leaf = support_fx()
	check(leaf != null and not hero.learned_membrane and leaf.hint, "清档后恢复首次教学")

func stomach_shaft() -> void:
	await approach_membrane()
	await ticks(18)
	for y in [12, 14, 16]:
		if not check(support_fx() != null and absf(hero.position.y-16*y) < 0.1, "落到胃袋竖井第 %d 行" % y):
			return
		await jump_with(KEY_S)
	check(game.current == "A2_18" and game.entry == "from_A2_09_gallery", "三段下穿进入上廊")

	await walk(32, 0, 42, 210)
	check(game.current == "A2_12" and game.entry == "from_A2_18", "副井连通圣堂上廊")
	# ANTI_CHEESE: 走向拉杆按交互，再向东跳，既不能开栅也不能跌入圣堂深坑。
	await walk(7.5)
	key_event(KEY_E, true)
	await ticks(8)
	key_event(KEY_E, false)
	await ticks(24)
	await walk(19.5, 1)
	if not check(game.current == "A2_12" and not game.room.channels.has("a2_shrimp_grille")
			and hero.position.x < 4 * 16 and absf(hero.position.y - 5 * 16) < 1, "未授虾时止步上廊骨栅"):
		return
	await walk(0)
	if not check(game.current == "A2_18" and game.entry == "from_A2_12", "折返仍在上廊，不会误入中层"):
		return
	await walk(20)
	for i in 4:
		await walk(20, 1)
	check(game.current == "A2_09" and game.entry == "from_A2_18_gallery"
			and not hero.shrimp_unlocked and absf(hero.position.y - 12 * 16) < 1, "空手原路跳回副井顶端")

func well_platforms() -> void:
	# 当前北井整段都是双向瓣膜，旧版单向骨台已移除。
	game.enter("A2_11", "from_A2_02")
	await ticks(90)
	var leaf = support_fx()
	if not check(leaf != null and not leaf.hint and hero.learned_membrane, "换房后不再弹出键帽"): return
	await jump_with(KEY_S)
	check(game.current == "A2_11" and hero.is_on_floor() and absf(hero.position.y - 12 * 16) < 1
			and hero.position.x > 20 * 16, "北井下穿后站稳在落箱井东岸")
	game.enter("A2_18", "from_A2_09")
	await ticks(90)
	check(hero.is_on_floor() and hero.drop_supports().is_empty(), "主井骨台无下穿提示")
	await jump_with(KEY_S)
	check(game.current == "A2_18" and hero.is_on_floor() and absf(hero.position.y - 2 * 16) < 1, "不能穿透主井落脚点")
	game.enter("A2_18", "from_A2_19")
	await ticks(6)
	await walk(8.5, 1)
	# ANTI_CHEESE: 学会下穿后，西井的单向骨台仍能上穿、不能下穿。
	if not check(hero.is_on_floor() and absf(hero.position.y - 15 * 16) < 1, "从下方跳上西井骨台"): return
	await jump_with(KEY_S)
	check(game.current == "A2_18" and absf(hero.position.y - 15 * 16) < 1, "西井骨台拒绝下穿")

func returns() -> void:
	for step in [["A2_13A", "from_A2_14", 17.5, 10], ["A2_14", "from_A2_17", 10.55, 12]]:
		game.enter(step[0], step[1])
		await ticks(48)
		await walk(step[2])
		if not check(support_fx() != null, "北口沿右侧落到回程瓣膜"):
			return
		await jump_with(KEY_S)
		check(game.current == step[0] and absf(hero.position.y-16*step[3]) < 0.1, "离开入口夹层")
	for step in [["A3_07", "from_A3_10", "A3_10"], ["A2_28", "from_27", "A2_27"]]:
		game.enter(step[0], step[1])
		await ticks(48)
		await jump_with(KEY_S)
		check(game.current == step[2], "下穿返回 " + step[2])
