extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

func result_name() -> String:
	return "A2_30_BROKEN_POOL"

func route_sections() -> Array[Callable]:
	return [enter_pool, test_crumble]

func enter_pool() -> void:
	hero.shrimp_unlocked = true
	game.enter("A2_30", "from_18")
	await ticks(8)
	var rafts: Array = game.room.by_kind.get("Act2Platform", [])
	if not check(rafts.size() == 2, "两个断跨各有一段落骨"):
		return
	for raft in rafts:
		var fields: Dictionary = raft.get_meta("fields")
		check(is_equal_approx(fields.crumble_delay, 0.45) and is_equal_approx(fields.reset_seconds, 4), "两块桥板采用相同的警告与复原时长")
		var art := raft.get_node_or_null("MechanismArt") as Sprite2D
		if not check(art != null and art.texture is ImageTexture, "落骨使用像素纹理"):
			return
		check(art.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and art.texture.get_width() > 0,
			"单像素骨纹与桥板尺寸相符")

func on_plank(raft: Node2D) -> bool:
	var feet: Vector2 = hero.position
	var size: Vector2 = raft.get_meta("size")
	return hero.is_on_floor() and absf(feet.x - raft.position.x) < size.x * 0.5 and absf(feet.y - raft.position.y + size.y * 0.5) < 1.0

func test_crumble() -> void:
	var plank: Node2D = game.room.by_kind.Act2Platform[0]
	var art: Sprite2D = plank.get_node("MechanismArt")
	await walk(28.5, 0, 15)
	await walk(25.0, 1, 24)
	await walk(20.5, 2, 0)
	for tick in 60:
		if plank.has_meta("crumble_started"):
			break
		await physics_frame
	if not check(on_plank(plank) and plank.has_meta("crumble_started"), "站定在浮桥的落骨上"):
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
	if not check(on_plank(plank) and plank.collision_layer == 1 and art.visible, "站满一秒仍有承重"):
		return
	check(settled and flashed, "先轻微下沉，再亮起裂纹")
	jump_input()
	Input.action_press(&"wr_left")
	var break_tick := 0
	for tick in range(61, 83):
		await physics_frame
		if break_tick == 0 and plank.collision_layer == 0:
			break_tick = tick
	Input.action_release(&"wr_left")
	var ghost := plank.get_node_or_null("CrumbleGhost") as Node2D
	if not check(break_tick in [75, 76] and not art.visible and ghost != null and ghost.visible, "1.25 秒失去承重，1.35 秒后显示虚线"):
		return
	# Count from the observed loss of collision, allowing one physics tick for rounding.
	await ticks(break_tick + 239 - 82)
	check(plank.collision_layer == 0 and ghost.visible and ghost.progress > 0.9, "4 秒届满前残影仍不能承重")
	await ticks(3)
	check(plank.collision_layer == 1 and art.visible and not ghost.visible, "复原后恢复承重")
	await ticks(15)
	check(art.position.is_zero_approx() and art.modulate.is_equal_approx(Color.WHITE) and not cracks.visible, "复原闪光结束，骨板归位")
