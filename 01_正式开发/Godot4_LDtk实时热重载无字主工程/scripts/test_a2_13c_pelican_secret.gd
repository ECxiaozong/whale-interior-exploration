extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

const ROOM := "A2_13C"

func result_name() -> String:
	return "A2_13C_PELICAN_SECRET"

func route_sections() -> Array[Callable]:
	return [cross_east_well, cross_upper_door, collect_behind_pelican]

func idle_at_entry(spawn_id: String) -> void:
	await ticks(18)
	check(game.current == ROOM and game.entry == spawn_id, "expected room entry " + spawn_id)
	# ANTI_CHEESE: standing still after either arrival must leave the secret available.
	check(not game.saved_special_oranges.has("16"), "automatic pickup at " + spawn_id)

func cross_east_well() -> void:
	game.enter("A2_21", "from_A2_13")
	hero.shrimp_unlocked = true
	await walk(10.0, 0, 12)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	for frame in 40:
		if game.current != "A2_21":
			break
		await physics_frame
	await idle_at_entry("from_A2_21")
	await ticks(70)
	check(game.current == ROOM and not hero.drop_supports().is_empty(), "从东井回升后落稳在瓣膜上")

func cross_upper_door() -> void:
	game.enter("A2_13B", "from_A2_15")
	await ticks(70)
	await walk(14.5, 0, 90)
	if not check(game.current == "A2_13B" and not hero.drop_supports().is_empty(), "从东塔下落可在井口停留"):
		return
	await drop_through_membrane()
	for _frame in 90:
		if game.current != "A2_13B":
			break
		await physics_frame
	await idle_at_entry("from_A2_13B")
	await ticks(55)

func collect_behind_pelican() -> void:
	var fruits: Array = game.room.by_kind.get("SpecialOrange", [])
	var bosses: Array = game.room.by_kind.get("PelicanBoss", [])
	if not check(fruits.size() == 1 and bosses.size() == 1, "expected one orange and one Pelican"):
		return
	var fruit: Area2D = fruits[0]
	var boss = bosses[0]
	check(fruit.get_meta("variant") == 16 and fruit.get_meta("fields").orange_id == "special_16_pelican",
		"wrong orange behind the Pelican")
	check(boss.z_index > fruit.z_index, "Pelican must draw over the orange")
	var body: Sprite2D = boss.rig._body
	var center := body.to_local(fruit.global_position)
	if check(body.get_rect().has_point(center), "orange center is outside the posed body sprite"):
		var pixel := Vector2i((center - body.get_rect().position).floor())
		var feathers := body.texture.get_image()
		check(feathers != null and feathers.get_pixelv(pixel).a == 1.0, "orange center must be behind opaque feathers")

	hero._set_health(1)
	check(hero.half_hearts == 1 and hero.health_limit > 1, "pickup requires an injured player")
	await walk(8.5)
	await walk(7.1, 2)
	await walk(fruit.position.x / 16.0, 0, 2)
	check(game.current == ROOM and game.saved_special_oranges.has("16"), "walking behind the Pelican must collect #16")
	check(hero.half_hearts == hero.health_limit, "secret orange must heal to full")
