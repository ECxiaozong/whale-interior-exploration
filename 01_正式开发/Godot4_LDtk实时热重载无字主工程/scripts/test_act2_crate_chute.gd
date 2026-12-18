## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const Store := preload("res://scripts/save_store.gd")
const DROP := "A2_11:a2_11_crate_drop"

func result_name() -> String:
	return "ACT2_CRATE_CHUTE"

func route_sections() -> Array[Callable]:
	return [chute]

func chute() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var slot := "user://qa_crate_chute_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.override_path = slot
	game.save_enabled = true
	hero.shrimp_unlocked = true
	await salt_raft()
	if failures == 0:
		await restart(slot)
		hero.shrimp_unlocked = true
		await without_box()
		Store.clear_save(WORLD, slot)
	if failures == 0:
		await restart(slot)
		hero.shrimp_unlocked = true
		await push_and_cross(slot)
	if failures == 0:
		await revisit(slot)
	game.save_enabled = false
	Store.clear_save(WORLD, slot)

func descend() -> void:
	await walk(20.62, 0, 40)
	check(not hero.drop_supports().is_empty(), "北井闸边有下穿瓣膜")
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(5)
	Input.action_release(&"wr_down")
	await ticks(40)
	check(hero.is_on_floor() and absf(hero.position.y - 192) < 1, "瓣膜下方是井口东岸")

func salt_raft() -> void:
	game.enter("A2_11", "from_A2_02")
	await ticks(53)
	await descend()
	await walk(20.6, 0, 40)
	await walk(16.45, 1, 40)
	var salt = game.room.by_kind.Salt[0]
	var raft = game.room.by_kind.AcidRaft[0]
	var initial_y: float = raft.position.y
	check(salt.visible and not game.room.channels.has("acid1"), "盐块未推入酸池前筏不启动")
	await walk(15.5, 0, 110)
	check(not salt.visible and initial_y - raft.position.y > 15, "向左推盐升筏")
	check(not game.saved_unlocked_channels.has(DROP), "盐块不会激活井底借力箱")

func tray_boxes(tray) -> int:
	var count := 0
	var top: float = tray.position.y - tray.tray_size.y * 0.5
	for box in game.room.by_kind.Crate:
		if absf(box.position.x - tray.position.x) < tray.tray_size.x * 0.5 and absf(box.position.y + 8 - top) < 1:
			count += 1
	return count

func descend_vault() -> void:
	await ticks(120)
	if not check(game.room.by_kind.Crate.size() == 3 and landing_box() != null
			and game.room.by_kind.get("CounterweightTray", []).size() == 1
			and game.room.by_kind.get("CounterweightAnchor", []).size() == 1, "双配重箱和独立落箱位齐全"):
		return
	var anchor = game.room.by_kind.CounterweightAnchor[0]
	var tray = game.room.by_kind.CounterweightTray[0]
	check(hero.is_on_floor() and absf(hero.position.y - (anchor.position.y - anchor.anchor_size.y * 0.5)) < 1
			and absf(hero.position.x - anchor.position.x) < 16, "从北井落到配重锚上")
	await walk(15.5, 1)
	await walk(14)
	await walk(9.5, 1)
	await walk(12.6)
	# ANTI_CHEESE: 一箱上盘时，沉锚仍封住东侧矮廊。
	check(tray.required_weight == 2 and tray_boxes(tray) == 1 and absf(anchor.travel) < 1, "单箱不能举起配重锚")
	await walk(14.5)
	await walk(18)
	check(tray_boxes(tray) == 2 and anchor.travel < -31 and hero.is_on_floor() and absf(hero.position.y - 16 * 16) < 1,
			"双箱沉盘举锚，穿过锚下矮廊")
	await walk(22.5)
	await walk(25)
	await walk(19.7)
	check(hero.is_on_floor() and absf(hero.position.y - 29 * 16) < 1, "沿东井落到刺坑右岸")

func fire_across() -> void:
	await descend_vault()
	await walk(17.56, 1, 40)
	check(hero.is_on_floor() and absf(hero.position.y - 464) < 1, "在刺坑右缘贴地起冲")
	fire_input(Vector2.RIGHT)
	Input.action_press(&"wr_left")
	await ticks(18)
	Input.action_release(&"wr_left")

func landing_box():
	for box in game.room.by_kind.Crate:
		if box.get_meta("requires_channel", "") == DROP:
			return box
	return null

func without_box() -> void:
	game.enter("A2_11", "from_A2_02")
	await ticks(53)
	await descend()
	await walk(19.1, 0, 40)
	if not check(game.current == "A2_18B" and game.entry == "from_A2_11_chute", "不推箱也能下井"):
		return
	# ANTI_CHEESE: 角色独自落井不触发箱子，贴地空气反冲不能过五格刺坑。
	check(not game.saved_unlocked_channels.has(DROP) and landing_box().collision_layer == 0,
			"空井没有借力点")
	check(not landing_box().get_node("HeartStud").is_visible_in_tree(), "空井看不到心扣")
	await fire_across()
	check(hero.position.x > 12 * 16 and not game.saved_special_oranges.has("12"), "无箱不能借力取果")
	await ticks(50)
	await climb_with_key()
	if failures == 0:
		await exit_to_gallery()

func push_and_cross(slot: String) -> void:
	hero.observed.connect(func(event, _data):
		check(event != "player_damage", "从破盖到两枚果实及出门全程无伤"))
	game.enter("A2_02", "from_next")
	await ticks(8)
	await walk(9.3, 0, 40)
	await shoot(Vector2.RIGHT)
	await walk(23.5, 0, 40)
	await shoot(Vector2.DOWN)
	if not check(game.current == "A2_11" and game.entry == "from_A2_02", "破井盖进入盐纹回井"):
		return
	await descend()
	await walk(20.6, 0, 40)
	await walk(16.45, 1, 40)
	if not check(game.room.by_kind.get("Crate", []).size() == 1, "北井放置跨房骨箱"):
		return
	var box = game.room.by_kind.Crate[0]
	check(box.has_node("HeartStud"), "井口骨箱有粉心扣")
	check(hero.is_on_floor() and hero.position.x < box.position.x and box.collision_layer != 0,
			"跃过井口和骨箱，落在箱子西侧")
	check(hero.half_hearts == hero.health_limit, "推箱前无伤")
	await walk(18.5, 0, 40)
	if not check(game.current == "A2_18B" and game.entry == "from_A2_11_chute", "向东推箱，跟着箱子入下井"):
		return
	check(game.saved_unlocked_channels.has(DROP) and landing_box().collision_layer != 0, "骨箱在井底生效")
	check(DROP in Store.read_save(WORLD, slot).get("saved_unlocked_channels", []), "尚未取果或触坛就已写入测试存档")
	check(landing_box().get_node("HeartStud").is_visible_in_tree() and
		game.room.by_kind.Crate.filter(func(c): return c.has_node("HeartStud")).size() == 1,
		"井底只有落箱保留心扣，双配重箱无心扣")
	await fire_across()
	check(hero.position.x <= 12 * 16 and hero.half_hearts == hero.health_limit and game.saved_special_oranges.has("12"),
			"背靠骨箱反冲无伤过刺并拾取十二号秘果")

func restart(slot: String) -> void:
	game.free()
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(8)

func revisit(slot: String) -> void:
	await ticks(40)
	fire_input(Vector2.LEFT)
	Input.action_press(&"wr_right")
	await ticks(19)
	Input.action_release(&"wr_right")
	await ticks(12)
	check(hero.position.x > 17 * 16 and hero.half_hearts == hero.health_limit, "取果后借左墙反冲越刺返回")
	await climb_with_key()
	if failures == 0:
		await optional_phase_loft()
	if failures == 0:
		await exit_to_gallery()
	if failures:
		return
	await restart(slot)
	check(game.saved_unlocked_channels.has(DROP), "重启后保留落箱记录")
	game.enter("A2_11", "from_A2_02")
	await ticks(8)
	check(game.room.by_kind.Crate[0].collision_layer == 0, "上游不重复刷箱")
	game.enter("A2_18B", "from_A2_11_chute")
	await ticks(8)
	check(landing_box().collision_layer != 0, "下游保留借力点")

func climb_with_key() -> void:
	# 碎台有实体底面，沿东侧空隙纵跳，再向左落到下层碎台。
	await walk(25)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(17)
	await walk(21, 0, 15)
	await walk(17, 1, 8)
	await walk(13.5, 0, 12)
	if not check(game.room.pending_keys().has("A2_18B:key1"), "从右侧回登，西行开宝箱拿钥匙"):
		return
	# 待宝箱旁的碎台复原后，循原路折回，再从两级碎台之间转身上行。
	var bridge: Array = game.room.by_kind.Act2Platform.filter(func(p):
		return p.get_meta("fields").get("channel") == "crumble_18b_vault")
	if not check(bridge.size() == 1 and bridge[0].has_meta("crumble_started"), "取钥匙前已踩过暗龛碎台"):
		return
	for i in 300:
		if not bridge[0].has_meta("crumble_started"):
			break
		await physics_frame
	if not check(bridge[0].collision_layer != 0, "宝箱旁的碎台在有限时间内恢复承重"):
		return
	await walk(17.7, 1, 8)
	await walk(23, 1, 17)
	await walk(25.55, 2, 4)
	await walk(22.4, 0, 12)
	await walk(21.4, 1)
	await walk(17.1)
	await walk(16.3, 1)
	await walk(18.8, 1)
	await walk(22.5, 1)
	check(absf(hero.position.y - 12 * 16) < 1, "取钥匙后回到祭坛")

func exit_to_gallery() -> void:
	await walk(21, 1)
	await walk(25.5, 2)
	await walk(32)
	check(game.current == "A2_18" and game.entry == "from_A2_18B", "用钥匙开东门回观潮厅")

func optional_phase_loft() -> void:
	await walk(21, 1)
	await walk(15.5, 1)
	await walk(13.4, 1)
	jump_input()
	await ticks(15)
	await shoot(Vector2.UP)
	check(game.room.toggle_phases.get("ab_18b", 0) == 1, "向上打水晶切到橙相")
	await walk(11.9)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(7)
	await walk(10.5)
	check(hero.is_on_floor() and absf(hero.position.y - 8 * 16) < 1, "落在西侧橙相踏台")
	await walk(8.5, 1)
	await walk(5)
	check(game.saved_special_oranges.has("23"), "切相进入西侧暗阁取二十三号秘果")
	await walk(13.5)
	# 回到西岸切回蓝相，移开祭坛上方的实体橙台。
	jump_input()
	await ticks(15)
	await shoot(Vector2.UP)
	check(game.room.toggle_phases.get("ab_18b", 0) == 0, "切回蓝相，清出东门起跳空间")
	await walk(16.3, 1)
	await walk(18.8, 1)
	await walk(22.5, 1)
