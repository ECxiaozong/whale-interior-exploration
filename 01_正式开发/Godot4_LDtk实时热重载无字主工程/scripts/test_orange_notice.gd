## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

func result_name() -> String:
	return "ORANGE_NOTICE"

func route_sections() -> Array[Callable]:
	return [first_orange]

func click_at(point: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = point
	e.pressed = true
	root.push_input(e, true)

func first_orange() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var page = game.orange_notice
	page.enabled = true
	game.enter("A1_01", "from_east")
	await ticks(12)
	await walk(26.5)
	await walk(20.5,0,10,70)
	if not check(page.visible and paused and page.current == 1 and page.count == 1, "首枚奇异橘子必须暂停并展示"):
		return
	var at: Vector2 = hero.position
	check(page.position.is_equal_approx(root.get_visible_rect().size/2), "收藏页须居中")
	await ticks(360)
	# ANTI_CHEESE: 等待、按键重复、点击页外和地图键均不得跳过确认。
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_E
	key.echo = true
	root.push_input(key)
	key.echo = false
	key.keycode = KEY_M
	root.push_input(key)
	click_at(Vector2(10,10))
	await ticks(4)
	check(paused and page.visible and not game.minimap.is_open() and hero.position.is_equal_approx(at), "确认前须静止且不响应地图")
	click_at(page.position + page.BUTTON.get_center())
	check(not paused and not page.visible, "点击确认后应解除暂停")
	await walk(20.5,0,10,70)
	check(hero.position.x < at.x-8, "确认后应可继续走动")
	game.enter("A1_01", "from_east")
	await ticks(12)
	await walk(26.5)
	await walk(20.5,0,10,70)
	check(not page.visible and not paused and game.hud.special_count == 1, "重复经过虚影不能再次弹页或计数")
