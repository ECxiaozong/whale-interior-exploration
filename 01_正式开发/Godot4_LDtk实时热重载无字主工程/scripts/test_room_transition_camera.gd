extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

func result_name() -> String:
	return "ROOM_TRANSITION_CAMERA"

func route_sections() -> Array[Callable]:
	return [cross_seams]

func cross_seams() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.transition_fx.force_enabled_for_test = true
	game.enter("A2_10", "from_A2_09")
	await ticks(8)
	await walk(0.0, 0, 0)
	await inspect_slide("A2_09", Vector2.LEFT)
	var arrival_x: float = hero.position.x
	await ticks(1)
	var coasting_x: float = hero.position.x
	check(coasting_x < arrival_x and coasting_x > arrival_x - 3.0, "released stride carries through the seam")
	await ticks(1)
	check(is_equal_approx(hero.position.x, coasting_x), "released stride ends after its first tick")
	await walk(32.0, 0, 0)
	await inspect_slide("A2_10", Vector2.RIGHT)

	game.enter("A2_29", "from_28")
	await ticks(8)
	Input.action_press(&"wr_down")
	jump_input()
	await wait_for_crossing("A2_29")
	Input.action_release(&"wr_down")
	await inspect_slide("A2_28", Vector2.DOWN)

	# 使用刚才下行切屏的真实落点。等移镜结束、接住第一块落板再向上起跳。
	hero.shrimp_unlocked = true
	for tick in 48:
		if hero.is_on_floor() and not game.transition_fx.is_transitioning():
			break
		await physics_frame
	if not check(game.current == "A2_28" and hero.is_on_floor() and absf(hero.position.y-80) < 0.5, "接缝下方落板"):
		return
	jump_input()
	for i in 60:
		if game.current != "A2_28":
			break
		if i == 16:
			fire_input(Vector2.DOWN)
		await physics_frame
	await inspect_slide("A2_29", Vector2.UP)
	await ticks(70)
	check(game.current == "A2_29" and hero.is_on_floor(), "upward momentum clears the receiving sill")

	# The parent harness frees the game with this pan still active.
	game.enter("A2_09", "from_A2_10")
	await ticks(8)
	await walk(32.0, 0, 0)
	check(game.current == "A2_10" and game.transition_fx.is_transitioning(), "active pan at teardown")

func wait_for_crossing(source_id: String) -> void:
	for tick in 80:
		if game.current != source_id:
			return
		await physics_frame

func inspect_slide(target: String, direction: Vector2) -> void:
	var fx = game.transition_fx
	if not check(game.current == target and fx.is_transitioning(), "directional crossing into " + target):
		return
	var feet: Vector2 = hero.position
	var hull: Rect2 = hero.body_rect()
	var velocity: Vector2 = hero.velocity
	var room_size := Vector2(game.room.level.pxWid, game.room.level.pxHei)
	var edge_distance := feet.x
	if direction == Vector2.LEFT:
		edge_distance = room_size.x - feet.x
	elif direction == Vector2.UP:
		edge_distance = room_size.y - feet.y
	elif direction == Vector2.DOWN:
		edge_distance = hull.position.y
	var expected := 12.0 if direction.x != 0.0 else 2.0
	check(is_equal_approx(edge_distance, expected) and game.room.clear_at(feet, hull.size), "clear opposite edge")
	# ANTI_CHEESE: Falling back to the inward marker would skip the lip and the return doorway.
	check(edge_distance < 28.0 and feet.distance_to(game.room.spawns[game.entry]) > 12.0, "inward marker skipped")
	var hud_transform: Transform2D = game.hud.global_transform
	var offset: Vector2 = game.picture.position
	var extent: float = game.picture.size.dot(direction.abs())
	var previous := offset.dot(direction)
	var progressed := false
	check(previous > 0.0 and previous <= extent and velocity.dot(direction) > 0.0, "incoming side and seam momentum")
	for tick in 45:
		if not fx.is_transitioning():
			break
		offset = game.picture.position
		var outgoing: Vector2 = fx._snapshot.position
		check((offset - outgoing).is_equal_approx(direction * game.picture.size), "two frames share one moving seam")
		var remaining := offset.dot(direction)
		check(remaining <= previous and is_zero_approx(offset.cross(direction)), "monotonic push along the crossing axis")
		progressed = progressed or (remaining < previous and remaining > 0.0)
		previous = remaining
		check(not hero.is_physics_processing() and feet.is_equal_approx(hero.position), "feet held during pan")
		check(game.hud.global_transform == hud_transform, "HUD pinned during pan")
		await physics_frame
	check(progressed and not fx.is_transitioning() and game.picture.position.is_zero_approx(), "slide completed at origin")
	check(hero.is_physics_processing() and velocity.is_equal_approx(hero.velocity), "physics resumed with seam momentum")
	print(target, " feet=", feet, " edge_distance=", edge_distance)
