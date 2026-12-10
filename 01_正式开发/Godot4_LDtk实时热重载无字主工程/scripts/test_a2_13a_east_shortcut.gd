extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

const ROOM := "A2_13A"
const EAST := "A2_13B"
const CHANNEL := "a2_13a_east_shortcut"

func result_name() -> String:
	return "A2_13A_EAST_SHORTCUT"

func route_sections() -> Array[Callable]:
	return [approach_from_hall, unlock_from_east, revisit_shortcut]

func press_e() -> void:
	# The unlock lever polls the physical E key each physics tick.
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await ticks(2)

func approach_from_hall() -> void:
	game.enter(ROOM, "from_A2_13")
	hero.shrimp_unlocked = true
	fire_input(Vector2.DOWN)
	await walk(23.5)
	if not check(game.current == ROOM and hero.nearby_orange() != null, "从南井可达闸西红橘"):
		return
	var orange: Area2D = hero.nearby_orange()
	await press_e()
	check(not orange.visible, "在闸西按 E 可吃掉红橘")

	var gates: Array = game.room.by_kind.get("Gate", [])
	var switches: Array = game.room.by_kind.get("ToggleSwitch", [])
	if not check(gates.size() == 1 and switches.size() == 1, "东廊应有一扇闸和一把拉杆"):
		return
	var gate: StaticBody2D = gates[0]
	var lever = switches[0]
	check(gate.position == Vector2(408, 216) and gate.get_meta("size") == Vector2(16, 48),
		"运行时门体应填满 y=192..240 的通道")
	# ANTI_CHEESE: continuous eastward movement, jumping, E and a real shrimp shot at the gate.
	await walk(32, 0, 2, 90)
	if not check(game.current == ROOM and hero.position.x >= 390 and hero.position.x < 400, "持续右行必须停在闸西"):
		return
	var floor_y: float = hero.position.y
	var highest_y := floor_y
	Input.action_press(&"wr_right")
	jump_input()
	for frame in 60:
		await physics_frame
		highest_y = minf(highest_y, hero.position.y)
	Input.action_release(&"wr_right")
	if not check(game.current == ROOM and highest_y < floor_y - 16 and hero.position.x < 400, "贴闸向右起跳仍不能翻过闸顶"):
		return
	await press_e()
	var hits: Array = []
	hero.shot_fired.connect(func(direction, target, _recoil): hits.append([direction, target]), CONNECT_ONE_SHOT)
	fire_input(Vector2.RIGHT)
	await ticks(48)
	check(hits == [[Vector2.RIGHT, gate]], "向东的虾炮须命中闸体")
	await walk(32, 0, 4, 90)
	if not check(game.current == ROOM and hero.position.x >= 390 and hero.position.x < 400, "跳跃和虾炮不能越闸进入鹈鹕前厅"):
		return
	check(gate.visible and gate.collision_layer != 0 and lever.phase == 0, "西侧按键和射击后闸门仍锁闭")

func unlock_from_east() -> void:
	game.enter(EAST, "from_A2_13A")
	await walk(-1)
	if not check(game.current == ROOM and game.entry == "from_A2_13B", "从鹈鹕前厅西口实走进入东廊"):
		return
	await walk(28.5)
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	var lever = game.room.by_kind.ToggleSwitch[0]
	if not check(gate.visible and lever.phase == 0 and lever.channel == CHANNEL and lever.can_interact(hero),
			"走到东侧拉杆旁仍需按 E"):
		return
	await press_e()
	await ticks(40)
	if not check(not gate.visible and gate.collision_layer == 0 and lever.phase == 1, "按 E 后闸门开启，拉杆锁存"):
		return
	await walk(23.5)
	check(hero.position.x < 384 and game.current == ROOM, "从东向西穿过已开启的闸门")

func revisit_shortcut() -> void:
	await walk(33)
	if not check(game.current == EAST and game.entry == "from_A2_13A", "开闸后向东走入鹈鹕前厅"):
		return
	await walk(-1)
	if not check(game.current == ROOM and game.entry == "from_A2_13B", "经同一房门返回东廊"):
		return
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	var lever = game.room.by_kind.ToggleSwitch[0]
	check(not gate.visible and gate.collision_layer == 0 and lever.phase == 1, "重新进房时闸门保持开启、拉杆保持锁存")
	await walk(23.5)
	check(game.current == ROOM and hero.position.x < 384, "重新进房后仍可向西过闸")
	await walk(33)
	check(game.current == EAST and game.entry == "from_A2_13A", "从闸西再次向东穿回鹈鹕前厅")
