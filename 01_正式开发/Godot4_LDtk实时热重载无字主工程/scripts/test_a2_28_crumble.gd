## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "A2_28_CRUMBLE"

func route_sections() -> Array[Callable]:
	return [enter_shaft, wait_for_collapse, climb_after_pause]

func enter_shaft() -> void:
	hero.shrimp_unlocked = true
	game.enter("A2_27", "from_28")
	await ticks(8)
	await walk(14.5, 2, 36)
	if game.current == "A2_27":
		await walk(14.5, 1, 30)
	if not check(game.current == "A2_28" and game.entry == "from_27", "穿过蓝泪圣殿顶口进入回升井"):
		return
	await ticks(45)
	for id in ["30", "31"]:
		var fields: Dictionary = game.room.entities[id].get_meta("fields")
		check(fields.get("crumble_warning_seconds", 0.0) == 0.0, "上区碎台沿用原警告节奏")

func land_on(id: String, row: int) -> bool:
	var raft: Node2D = game.room.entities[id]
	for tick in 60:
		if raft.has_meta("crumble_started"):
			break
		await physics_frame
	return check(raft.has_meta("crumble_started") and hero.is_on_floor() and absf(hero.position.y - row * 16) < 0.5,
		"落稳在第 %d 行碎台并触发计时" % row)

func reach_first() -> bool:
	await walk(15.35, 0, 6)
	await walk(15.35, 2, 4)
	await walk(17.0, 0, 0)
	return await land_on("5", 29)

func wait_for_collapse() -> void:
	if not await reach_first():
		return
	var raft: Node2D = game.room.entities["5"]
	var art: Sprite2D = raft.get_node("MechanismArt")
	var cracks: Sprite2D = art.get_node("Cracks")
	var dipped := false
	var warm_tick := 0
	var break_tick := 0
	var first_alpha := 0.0
	for tick in range(1, 96):
		await physics_frame
		if raft.collision_layer == 0:
			break_tick = tick
			break
		dipped = dipped or art.position.y == 1.0
		if tick == 35:
			first_alpha = cracks.self_modulate.a
		if tick == 72:
			check(dipped and cracks.visible and first_alpha > 0.0 and first_alpha < cracks.self_modulate.a,
				"先轻颤，裂纹逐步显现")
		if warm_tick == 0 and not art.modulate.is_equal_approx(Color.WHITE):
			warm_tick = tick
			check(art.modulate.g < 0.6 and absf(art.position.x) == 1.0, "最后一刻红闪并左右晃动")
	check(warm_tick in [78, 79], "前 1.30 秒不闪色")
	# ANTI_CHEESE: 久站仍会掉回井底，复原前残影不能承重。
	if not check(break_tick in [93, 94] and not art.visible, "1.55 秒碎裂"):
		return
	var ghost: Node2D = raft.get_node("CrumbleGhost")
	await ticks(148)
	check(raft.collision_layer == 0 and ghost.visible and hero.is_on_floor() and absf(hero.position.y - 33 * 16) < 0.5,
		"掉回底膜，复原前只有残影")
	await ticks(3)
	check(raft.collision_layer == 1 and art.visible and not ghost.visible and not cracks.visible, "2.5 秒复原")

func climb_after_pause() -> void:
	var health: int = hero.half_hearts
	if not await reach_first():
		return
	await ticks(80)
	if not check(hero.is_on_floor() and absf(hero.position.y - 29 * 16) < 0.5, "复原后等 80 帧仍可起跳"):
		return
	await walk(17.5, 2, 3)
	await walk(20.2, 0, 0)
	if not await land_on("6", 24):
		return
	await ticks(76)
	var art: Sprite2D = game.room.entities["6"].get_node("MechanismArt")
	check(art.modulate.is_equal_approx(Color.WHITE) and art.get_node("Cracks").visible, "第二台也有观察时间")
	await ticks(4)
	check(hero.is_on_floor() and art.modulate.g < 0.6, "第二台末段警告时仍能起跳")
	await walk(18.0, 2, 4)
	await walk(16.45, 0, 30)
	check(game.current == "A2_28" and hero.is_on_floor() and absf(hero.position.y - 19 * 16) < 0.5
		and hero.half_hearts == health, "两次等到末段才起跳仍可无伤登上固定台")
