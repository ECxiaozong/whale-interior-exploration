extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 从悬阁东口进盲囊，实走中烛的点火与破顶两条路线。

var downward_recoil := false

func result_name() -> String:
	return "A2_16_CEILING_COVER"

func route_sections() -> Array[Callable]:
	return [reach_center_candle, light_candle_under_cap, open_secret_climb]

func reach_center_candle() -> void:
	hero.shrimp_unlocked = true
	game.enter("A2_17", "from_A2_16")
	await ticks(36)
	await walk(32)
	if not check(game.current == "A2_16" and game.entry == "from_A2_17", "从悬阁东口步入盲囊"):
		return
	await walk(5.0)
	await walk(9.6, 2)
	var west_jelly: Area2D = game.room.by_kind.ElectricJelly[0]
	for i in 360:
		if west_jelly.position.y >= 151.0:
			break
		await physics_frame
	await walk(14.8, 2)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(17.4)
	check(hero.is_on_floor() and absf(hero.position.y - 80.0) < 1.0, "登上中烛平台")

func light_candle_under_cap() -> void:
	var candle: Area2D
	for wick in game.room.by_kind.PurpleCandle:
		if floori(wick.position.x / 16.0) == 17:
			candle = wick
	if not check(is_instance_valid(candle) and not candle.get_meta("lit", false), "中烛在开枪前熄灭"):
		return
	for col in range(15, 18):
		if not check(game.room.grid._is_same_kind_at(col, 1, 2)
				and game.room.grid._is_same_kind_at(col, 0, 0), "井盖读为脆岩，出口行保持畅通"):
			return
	jump_input()
	await ticks(3)
	if not check(not hero.is_on_floor() and hero.velocity.y < 0, "起跳后在空中点火"):
		return
	hero.shot_fired.connect(record_candle_shot, CONNECT_ONE_SHOT)
	fire_input(Vector2.DOWN)
	var hit_cap := false
	for i in 48:
		await physics_frame
		if game.current != "A2_16":
			break
		for j in hero.get_slide_collision_count():
			var hit: KinematicCollision2D = hero.get_slide_collision(j)
			var body := hit.get_collider()
			if hit.get_normal().y > 0.9 and body.is_in_group("brittle_rock"):
				var cell: Vector2i = body.get_meta("cell")
				hit_cap = hit_cap or (cell.y == 1 and cell.x >= 15 and cell.x <= 17)
	# ANTI_CHEESE: 向下点火的后坐力必须撞到完整井盖，落回中烛平台。
	if not check(game.current == "A2_16" and downward_recoil and hit_cap and hero.is_on_floor(), "反冲撞顶后仍在盲囊"):
		return
	check(candle.get_meta("lit", false), "向下射击点亮中烛")
	for col in range(15, 18):
		check(not game.room.grid.broken_cells.has(Vector2i(col, 1)), "点火后井盖保持完整")

func record_candle_shot(aim: Vector2, _target: Object, granted_recoil: bool) -> void:
	downward_recoil = aim == Vector2.DOWN and granted_recoil

func open_secret_climb() -> void:
	# 脆岩逐格碎裂；最左格从平台西缘起跳向上打。
	for col in [17, 16, 15]:
		await walk(15.9 if col == 15 else col + 0.5)
		jump_input()
		await ticks(3)
		await shoot(Vector2.UP)
		if not check(game.current == "A2_16" and game.room.grid.broken_cells.has(Vector2i(col, 1))
				and game.room.grid._is_same_kind_at(col, 1, 0), "向上射击打碎第 %d 列井盖" % col):
			return
	await walk(16.5)
	jump_input()
	await ticks(9)
	fire_input(Vector2.DOWN)
	await ticks(36)
	check(game.current == "A2_S1" and game.entry == "from_A2_16", "穿过敞开的井口进入密室")
