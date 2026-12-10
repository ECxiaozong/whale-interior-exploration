## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const TILE := 16.0

func route_sections() -> Array[Callable]:
	return [east_loop]

func result_name() -> String:
	return "A2_20_EAST_LOOP"

func crate_feet(crate: CharacterBody2D) -> float:
	return crate.position.y + float(crate.get_meta("size").y) * 0.5

func east_loop() -> void:
	game.enter("A2_20", "from_A2_12")
	await ticks(50)
	hero.observed.connect(func(event: String, _data: Dictionary):
		check(event not in ["player_damage", "room_reset"], "全程无伤、无重置"))
	var room = game.room
	var crate: CharacterBody2D = room.entities["105"]
	var west_gate: StaticBody2D = room.entities["101"]
	var west_plate: Area2D = room.entities["102"]
	var east_gate: StaticBody2D = room.entities["113"]
	var east_plate: Area2D = room.entities["114"]
	var pocket = room.entities["115"]
	var bridge = room.entities["107"]
	var stop = room.entities["121"]
	if not check(room.by_kind.get("Act2Platform", []).is_empty() and not hero.shrimp_unlocked
			and not game.saved_special_oranges.has("15") and stop.is_solid and not bridge.is_solid,
			"空手从北井入场，回程无升降台"):
		return
	# ANTI_CHEESE: 未入龛时，东板的自发光和承盘都不能透露暗道的位置。
	if not check(east_plate.get_meta("dark_pocket") == pocket and pocket.illumination < 0.05
			and east_plate.get_node("Glow").modulate.a <= 0.05 and east_plate.get_node("Art").modulate.r <= 0.1
			and not east_plate.has_node("WeightLink") and not west_plate.has_meta("dark_pocket"), "东龛压板在厅外隐入岩影"):
		return

	await walk(23.55)
	await walk(19.6)
	await walk(17.5, 1)
	await walk(22.45)
	await walk(22.95)
	if not check(absf(crate_feet(crate) - 12 * TILE) < 1 and hero.position.x > crate.position.x,
			"从二楼右推落箱，玩家绕到一楼原箱右侧"):
		return
	if "--skip-vault" not in OS.get_cmdline_user_args():
		await walk(20.8, 1)
		# 故意持续东推。上方横肋挡在箱顶，空手玩家仍能翻过，箱子须停在东板上。
		await walk(31, 0, 30, 180)
		if not check(absf(crate.position.x - 27.5 * TILE) < 1 and east_plate.get_meta("down", false),
				"推到底时仍能从东板右侧回收原箱"):
			return
		await walk(28.75, 1)
		var plate_size: Vector2 = east_plate.get_meta("size")
		var area := Rect2(east_plate.position - plate_size * 0.5, plate_size)
		if not check(east_plate.get_meta("down", false) and east_gate.collision_layer == 0
				and area.has_point(Vector2(crate.position.x, east_plate.position.y)) and not area.intersects(hero.body_rect())
				and pocket.illumination > 0.8 and east_plate.get_node("Glow").modulate.a > 0.8,
				"跳过骨箱后，原箱独自压住已亮起的东板"):
			return
		await walk(30.55)
		if not check(game.saved_special_oranges.has("15") and pocket.discovered and west_gate.collision_layer != 0,
				"穿过东齿门实取十五号奇异橘"):
			return
		await walk(22.3)
		if not check(crate.position.x < pocket.room_rect().position.x and east_gate.collision_layer != 0
				and not east_plate.get_meta("down", false), "原箱经低檐推回主厅，东闸复闭"):
			return
	elif not check(not pocket.discovered and not game.saved_special_oranges.has("15"), "误推落箱后可完全跳过暗龛"):
		return

	# ANTI_CHEESE: 持续左推，箱子左面必须实抵蓝块右面，西板无重，西闸保持碰撞。
	var before_push := crate.position.x
	await walk(18, 0, 24, 90)
	if not check(crate.position.x < before_push - 2 and absf(crate.position.x - 20.5 * TILE) < 1
			and absf(crate_feet(crate) - 12 * TILE) < 1 and stop.is_solid and not west_plate.get_meta("down", false)
			and west_gate.collision_layer != 0, "未拨杆的原箱抵住一楼蓝相挡箱石"):
		return

	await walk(18.65, 1)
	await walk(15.5)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	await ticks(3)
	key.pressed = false
	Input.parse_input_event(key)
	await ticks(24)
	if not check(bridge.is_solid and not room.entities["106"].is_solid and not stop.is_solid
			and pocket.illumination < 0.05 and east_plate.get_node("Glow").modulate.a <= 0.05,
			"一楼拨杆同时收起两块蓝石、架起二楼橙桥，暗龛已熄光"):
		return
	await walk(19.35)
	await walk(21.65, 1)
	await walk(11.0, 0, 60)
	await walk(6.8, 1)
	if not check(absf(crate_feet(crate) - 14 * TILE) < 1 and west_plate.get_meta("down", false)
			and west_gate.collision_layer == 0 and hero.position.x < 8 * TILE and not east_plate.get_meta("down", false),
			"原箱沿一楼平地推入西槽，玩家离板后仍压开西闸"):
		return
	await walk(0)
	check(game.current == "A2_19" and not hero.shrimp_unlocked, "由西口空手进入肋窗双升井")
