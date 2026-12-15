## @playthrough_test
extends "res://scripts/test_act3_mirror_v14.gd"
const FLAG := "A3_12:perm_lung_core_a"
func attempt(solved: bool):
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	hero.puffer_unlocked = true
	hero.shrimp_unlocked = true
	if solved:
		game.saved_unlocked_channels[FLAG] = true
	game.enter("A3_12", "from_A3_13")
	await ticks(48)
	var hatch = game.room.entities["17"]
	check((hatch.collision_layer == 0) == solved, "风核存档控制下层闸")
	print("START ",solved," ",game.current," gate_layer=",hatch.collision_layer, " at ",hero.position/16)
	await walk(28.47,0,24)
	await walk(29.5,0,24)
	if not solved:
		check(game.current=="A3_12" and hero.position.x > 29.4*16 and hero.position.x < 29.6*16 and hero.position.y > 16.99*16, "未取核已抵达闸门正上方")
		Input.action_press(&"wr_down")
		await ticks(60)
		Input.action_release(&"wr_down")
		print("HOLD_DOWN ",game.current, " at ", hero.position/16)
		check(game.current=="A3_12" and hero.position.y < 17.01*16, "按下不能过闸")
	for i in 3:
		if game.current!="A3_12":
			break
		await drop_through_gallery()
		print("DROP ",i," ",game.current," ",game.entry," at ",hero.position/16)
	if solved:
		if not check(game.current == "A3_13" and game.entry == "from_A3_12", "风核已取，可入水母厅"):
			return
		# 从右台跃上风口下的高台，走至台沿再向上反冲。落回风廊后松手。
		await ticks(35)
		var health: int = hero.half_hearts
		await walk(26.8, 2, 60)
		if not check(hero.is_on_floor() and hero.position.y < 5 * 16, "登上右侧高台"):
			return
		await walk(27.8, 0, 0)
		await walk(29.5, 2)
		await ticks(90)
		check(game.current == "A3_12" and game.entry == "from_A3_13" and hero.is_on_floor()
			and hero.half_hearts == health and game.saved_unlocked_channels.has(FLAG),
			"从水母厅返回风廊，保留风核且不会落回水母厅")
	else:
		# ANTI_CHEESE: 连按下穿不能越过风核闸。
		check(game.current=="A3_12" and hero.position.y/16.0<=17.01 and not game.saved_unlocked_channels.has(FLAG), "风核未取仍封门")
func run():
	await attempt(false)
	game.free()
	await process_frame
	await attempt(true)
	await finish_act3("SEAM_12_13")
