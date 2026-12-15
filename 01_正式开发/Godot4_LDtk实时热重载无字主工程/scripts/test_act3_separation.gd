## @playthrough_test
extends "res://scripts/test_act3_mirror_v14.gd"
## 正式世界上下两房已封井。按旧触发窗口检测物理位置和按键，防止绕过地图直接切房。

func enter_from(id: String, origin: String, former: String) -> void:
	game.enter(id, "from_" + origin)
	await ticks(12)
	check(game.current == id and game.room.spawns.has("from_" + origin), "沿正式入口进入 " + id)
	check(not game.room.spawns.has("from_" + former), "清除旧竖井落点")
	for door in game.room.by_kind.get("ExitDoor", []):
		check(door.get_meta("fields").target_room != former, "不再有旧竖井出口")

func updraft() -> void:
	await enter_from("A3_09", "A3_08", "A3_06")
	await walk(4.15, 0, 8)
	var start_y: float = hero.position.y
	await change_form()
	var lifted := false
	for i in 150:
		await physics_frame
		if game.current != "A3_09":
			break
		lifted = lifted or (hero.inflated and hero.in_wind and start_y - hero.position.y > 128.0)
	var hull: Rect2 = hero.body_rect()
	print("UPDRAFT inflated=", hero.inflated, " wind=", hero.in_wind, " lift=", start_y-hero.position.y, " x=", hull.get_center().x, " top=", hull.position.y)
	# ANTI_CHEESE: 河豚随风上浮，到达旧入口后继续按上，不能直接穿入水母房。
	check(lifted and hull.get_center().x >= 48 and hull.get_center().x <= 96 and hull.position.y <= 40, "实际借左侧上升风贴顶")
	Input.action_press(&"wr_up")
	await ticks(60)
	Input.action_release(&"wr_up")
	check(game.current == "A3_09" and hero.inflated, "随风或按上均不能上穿 A3_06")

func descent() -> void:
	# 已收集隐藏橘子的回访存档确保三道水母闸全开，不受机关节拍干扰。
	game.saved_special_oranges["17"] = true
	await enter_from("A3_06", "A3_07", "A3_09")
	await walk(15.6, 0, 6)
	await walk(14.5, 1, 20)
	await walk(13.5, 2, 25)
	await walk(8.0, 1, 25)
	await walk(4.2, 0, 42)
	var hull: Rect2 = hero.body_rect()
	print("DESCENT x=", hull.get_center().x, " bottom=", hull.end.y, " floor=", hero.is_on_floor())
	check(hero.is_on_floor() and hull.get_center().x >= 48 and hull.get_center().x <= 120 and hull.end.y >= 254, "实际走入旧下行入口")
	# ANTI_CHEESE: 已过入房保护期，站在旧入口按下也不能跳转到酸廊。
	Input.action_press(&"wr_down")
	await ticks(60)
	Input.action_release(&"wr_down")
	check(game.current == "A3_06" and hero.is_on_floor(), "按下不能进入 A3_09")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await updraft()
	await descent()
	await finish_act3("ACT3_SEPARATION")
