extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

func result_name() -> String:
	return "A2_21_BROKEN_POOL"

func route_sections() -> Array[Callable]:
	return [enter_pool, test_crumble, cross_pool_and_drop]

func enter_pool() -> void:
	game.enter("A2_13C", "from_A2_21", false)
	await ticks(10)
	await walk(29.4, 0, 45)
	if not check(game.current == "A2_21" and game.entry == "from_A2_13", "由上房的门缝进入断池"):
		return
	check(hero.is_on_floor() and hero.position.y < 100, "东侧石岸接住从顶门落下的玩家")
	var rafts: Array = game.room.by_kind.get("Act2Platform", [])
	if not check(rafts.size() == 2, "两个断跨各有一段落骨"):
		return
	for raft in rafts:
		var fields: Dictionary = raft.get_meta("fields")
		check(is_equal_approx(fields.crumble_delay, 1.25) and is_equal_approx(fields.reset_seconds, 2.4), "两块桥板采用相同的警告与复原时长")
		var art := raft.get_node_or_null("MechanismArt") as Sprite2D
		if not check(art != null and art.texture is ImageTexture, "落骨使用像素纹理"):
			return
		check(art.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and art.texture.get_size() == Vector2(48, 12),
			"单像素骨纹与桥板尺寸相符")

func on_plank(raft: Node2D) -> bool:
	var feet: Vector2 = hero.position
	var size: Vector2 = raft.get_meta("size")
	return hero.is_on_floor() and absf(feet.x - raft.position.x) < size.x * 0.5 and absf(feet.y - raft.position.y + size.y * 0.5) < 1.0

func test_crumble() -> void:
	var east: Node2D = game.room.by_kind.Act2Platform[1]
	var art: Sprite2D = east.get_node("MechanismArt")
	await walk(25.5, 0, 40)
	await walk(23.9, 1, 0)
	for tick in 60:
		if east.has_meta("crumble_started"):
			break
		await physics_frame
	if not check(on_plank(east) and east.has_meta("crumble_started"), "站定在东跨的落骨上"):
		return
	var cracks := art.get_node("Cracks") as Sprite2D
	var settled := false
	var flashed := false
	# ANTI_CHEESE: A full second of stationary contact must still support the player.
	for tick in 60:
		await physics_frame
		if tick < 30:
			settled = settled or art.position.y == 1.0
		else:
			flashed = flashed or cracks.visible
	if not check(on_plank(east) and east.collision_layer == 1 and art.visible, "站满一秒仍有承重"):
		return
	check(settled and flashed, "先轻微下沉，再亮起裂纹")
	jump_input()
	Input.action_press(&"wr_right")
	var break_tick := 0
	for tick in range(61, 83):
		await physics_frame
		if break_tick == 0 and east.collision_layer == 0:
			break_tick = tick
	Input.action_release(&"wr_right")
	var ghost := east.get_node_or_null("CrumbleGhost") as Node2D
	if not check(break_tick in [75, 76] and not art.visible and ghost != null and ghost.visible, "1.25 秒失去承重，1.35 秒后显示虚线"):
		return
	# Count from the observed loss of collision, allowing one physics tick for rounding.
	await ticks(break_tick + 143 - 82)
	check(east.collision_layer == 0 and ghost.visible and ghost.progress > 0.9, "2.4 秒届满前残影仍不能承重")
	await ticks(3)
	check(east.collision_layer == 1 and art.visible and not ghost.visible, "复原后恢复承重")
	await ticks(15)
	check(art.position.is_zero_approx() and art.modulate.is_equal_approx(Color.WHITE) and not cracks.visible, "复原闪光结束，骨板归位")

func cross_pool_and_drop() -> void:
	var east: Node2D = game.room.by_kind.Act2Platform[1]
	var west: Node2D = game.room.by_kind.Act2Platform[0]
	var health: int = hero.half_hearts
	await walk(23.0, 0, 5)
	if not check(on_plank(east), "重新踏上东跨"):
		return
	await walk(19.5, 1, 32)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16.0 - 12.0) < 0.1, "安全落在池心石墩"):
		return
	await walk(16.0, 1, 18)
	if not check(on_plank(west), "踏上西跨"):
		return
	await walk(12.5, 1, 30)
	await walk(10.4)
	await walk(7.9, 1, 24)
	await walk(4.6, 1, 24)
	await walk(1.8, 1, 24)
	await walk(0.0, 0, 18)
	if not check(game.current == "A2_95" and hero.half_hearts == health, "无伤穿过西岸进入 A2_95"):
		return
	await walk(32.0, 0, 24)
	if not check(game.current == "A2_21" and game.entry == "from_95", "从西门折返"):
		return
	await walk(7.5, 0, 20)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(52)
	Input.action_release(&"wr_down")
	check(game.current == "A2_22" and game.entry == "from_21", "从西侧干井落入 A2_22")
