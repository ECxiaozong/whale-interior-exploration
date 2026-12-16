## @playthrough_test
extends "res://scripts/test_lung_abc.gd"
## A3_04 左下进 A3_17，右口自由往返，双轮仅开左闸。复用九轮阵的真实按键序列。

func check_dials(first: bool, second: bool) -> void:
	var abc = game.room.abc_controller
	if not check(abc.gate_wheels.size() == 2, "双轮闸保留两枚实体风轮图案"):
		return
	for i in 2:
		var on: bool = first if i == 0 else second
		var angle: float = abc.fan_angle[i+1] if on else 0.0
		var dial: Sprite2D = abc.gate_wheels[i]
		check(dial.is_visible_in_tree() and dial.texture == abc.Wheel.wheel(9, angle, on)
			and (dial.self_modulate == Color.WHITE) == on, "门楣风轮逐个跟随实际风路")

func enter_intro() -> bool:
	if game:
		game.free()
		await process_frame
	if not await start_act3("A3_04", "from_A3_03", Rect2i(-512,1152,512,288)):
		return false
	await walk(-0.1, 0, 12, 440)
	if not check(game.current == "A3_17" and game.entry == "from_A3_04", "祭坛左下入口"):
		return false
	var abc = game.room.abc_controller
	check_dials(true, false)
	return check(hero.position.x > 29*16 and hero.is_on_floor() and abc.coverage.keys() == [1]
		and abc.fan_speed[1] > 0.0 and abc.fan_speed[2] == 0.0 and not abc.solved, "右端出入口进场，只有蓝轮转动")

func return_to_altar() -> void:
	var abc = game.room.abc_controller
	await ticks(36)
	check_dials(true, true)
	if not check(abc.coverage.size() == 2 and abc.solved and game.room.by_kind.Gate[0].collision_layer == 0, "双轮同转开门"):
		return
	await walk(3.5, 0, 10)
	if not check(hero.position.x < 5*16 and hero.is_on_floor(), "解谜后可走过左闸"):
		return
	check(game.saved_special_oranges.has("51") and not game.saved_special_oranges.has("12"), "双轮奖励单独记录，不占落箱井十二号")
	await walk(32.1, 0, 10, 360)
	check(game.current == "A3_04" and game.entry == "from_A3_17" and hero.is_on_floor(), "沿平地返回祭坛")

func one_turn() -> void:
	if not await enter_intro():
		return
	var start := Engine.get_physics_frames()
	var abc = game.room.abc_controller
	await turn_at(23.5, -1)
	check(abc.rotors.D.direction == 0 and abc.rotors.B.direction == 5 and abc.coverage.has(2), "只调黄杆一档直吹第二轮")
	check_dials(true, true)
	check(not abc.solved and abc.held < 0.5, "沿用半秒同时覆盖")
	await return_to_altar()
	print("ONE_TURN_SECONDS ", (Engine.get_physics_frames() - start) / 60.0)
	if game.current == "A3_04":
		await walk(-0.1, 0, 15)
		check(game.current == "A3_17" and game.room.by_kind.Gate[0].collision_layer == 0, "永久捷径门重进仍开")

# 逐轮走完八向，检查黄、蓝两路覆盖仅由本色风源产生。按键退出后能继续走动。
func sweep_directions(x: float, rotor: String, target: int, correct: int) -> void:
	var abc = game.room.abc_controller
	await walk(x, 0, 12)
	await interact()
	if not check(abc.active == rotor, "行走可达对应拉杆"):
		return
	var initial: int = abc.rotors[rotor].direction
	var feet: Vector2 = hero.position
	for i in 8:
		key(KEY_D, true)
		await ticks(2)
		key(KEY_D, false)
		await ticks(15)
		var direction := (initial + i + 1) % 8
		check(abc.rotors[rotor].direction == direction, "每次只转动一档")
		check(abc.coverage.has(target) == (direction == correct), "只能直接命中本室风轮")
		check(abc.beams[rotor].y < 13 * 16 and hero.position.distance_to(feet) < 1.0, "气流停在隔层以上")
		check(not abc.solved, "单轮不会开门")
	await interact()

func wrong_turns() -> void:
	if not await enter_intro():
		return
	await walk(32.1, 0, 12, 60)
	if not check(game.current == "A3_04" and game.entry == "from_A3_17" and hero.is_on_floor(), "未解谜也可从右口返回祭坛"):
		return
	await walk(-0.1, 0, 12, 80)
	if not check(game.current == "A3_17" and game.entry == "from_A3_04" and hero.is_on_floor(), "可随时重进教学房"):
		return
	var abc = game.room.abc_controller
	var gate = game.room.by_kind.Gate[0]
	var right_edge: float = gate.position.x + gate.get_meta("size").x * 0.5
	# ANTI_CHEESE: 未解谜往返后，左闸仍挡住步行、起跳和反冲。
	for jump in [0, 1, 2]:
		await walk(8.5, 0, 5)
		await walk(4.0, jump, 18, 55)
		if not check(not abc.solved and gate.collision_layer != 0 and hero.position.x > right_edge, "未解谜不能穿过左闸"):
			return
	await walk(8.5, 0, 15)
	var kicks := []
	hero.shot_fired.connect(func(aim, _hit, recoil): kicks.append(recoil and aim == Vector2.RIGHT), CONNECT_ONE_SHOT)
	fire_input(Vector2.RIGHT)
	await walk(4.0, 0, 15, 45)
	if not check(kicks == [true] and gate.collision_layer != 0 and hero.position.x > right_edge, "水平反冲不能穿左闸"):
		return
	await sweep_directions(9.5, "D", 1, 0)
	await turn_at(9.5, 1)
	check(abc.rotors.D.direction == 1 and abc.rotors.B.direction == 6 and abc.coverage.is_empty(), "蓝杆独立")
	check_dials(false, false)
	await sweep_directions(23.5, "B", 2, 5)
	await turn_at(23.5, 1)
	await ticks(40)
	check(abc.coverage.is_empty() and hero.is_on_floor(), "误转黄杆仍可行走")
	await turn_at(23.5, -2)
	await ticks(45)
	# ANTI_CHEESE: 黄轮独转不能借蓝轮中继开门。
	check(abc.coverage.keys() == [2] and not abc.solved and gate.collision_layer != 0, "仅黄轮不开")
	check_dials(false, true)
	await turn_at(9.5, -1)
	await return_to_altar()

func run() -> void:
	await one_turn()
	await wrong_turns()
	await finish_act3("ALTAR_INTRO")
