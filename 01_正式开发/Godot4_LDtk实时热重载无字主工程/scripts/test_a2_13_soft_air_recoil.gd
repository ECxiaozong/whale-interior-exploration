## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const TILE := 16.0
const TARGET_X := 10.5
var shots: Array[Dictionary] = []

func result_name() -> String:
	return "A2_13_SOFT_AIR_RECOIL"

func route_sections() -> Array[Callable]:
	return [test_bone_platform, climb_top_shaft]

func record_shot(event: String, details: Dictionary) -> void:
	if event == "shrimp_shot":
		shots.append(details)

func on_lower_floor() -> bool:
	return game.current == "A2_13" and hero.is_on_floor() and absf(hero.position.y / TILE - 12.0) < 0.1

func on_bone_platform() -> bool:
	var feet: Vector2 = hero.position / TILE
	return game.current == "A2_13" and hero.is_on_floor() and feet.x >= 10 and feet.x < 12 and absf(feet.y - 8.0) < 0.1

func test_bone_platform() -> void:
	# 西入口的正常进度已经获得虾灵。从该入口步行至每个试射点。
	game.enter("A2_13", "from_A2_12")
	hero.shrimp_unlocked = true
	hero.observed.connect(record_shot)
	await ticks(12)
	await walk(TARGET_X)
	if not check(on_lower_floor() and absf(hero.position.x / TILE - TARGET_X) < 0.15, "从西入口走到骨台正下方"):
		return

	# ANTI_CHEESE: 普通跳确实离地，最高点仍在骨台下。
	jump_input()
	var peak: float = hero.position.y
	for frame in 64:
		await physics_frame
		peak = minf(peak, hero.position.y)
	if not check(peak < 11.0 * TILE and peak > 8.2 * TILE and on_lower_floor(), "单跳够不到四格高的骨台"):
		return

	# ANTI_CHEESE: 向下射中柔肉，整段射击双脚始终贴地。
	shots.clear()
	fire_input(Vector2.DOWN)
	for frame in 32:
		await physics_frame
		if not check(on_lower_floor(), "柔肉吸收地面虾炮"):
			return
	if not check(shots.size() == 1 and shots[0].surface == "soft_rough" and not shots[0].recoil, "已射中柔肉且未授予反冲"):
		return

	# ANTI_CHEESE: 三处地面起炮后立即向桥心横移。最后测试脆盖，以免预先打出地窖缺口。
	for x in [8.95, 17.05, 14.05]:
		if not await try_ground_approach(x, floori(x) != 14):
			return

	await walk(TARGET_X)
	if not check(on_lower_floor() and absf(hero.position.x / TILE - TARGET_X) < 0.15, "回到柔肉中央"):
		return
	shots.clear()
	await walk(TARGET_X, 2)
	check(shots.size() == 1 and shots[0].surface == "air" and shots[0].recoil and on_bone_platform(),
		"跳离柔肉后向下射空，落稳在 y=8 骨台")

func try_ground_approach(x: float, expect_recoil: bool) -> bool:
	await walk(x)
	if not check(on_lower_floor() and floori(hero.position.x / TILE) == floori(x), "抵达第 %d 列试射点" % floori(x)):
		return false
	shots.clear()
	fire_input(Vector2.DOWN)
	var direction := &"wr_right" if x < TARGET_X else &"wr_left"
	Input.action_press(direction)
	var landed_on_bone := false
	for frame in 80:
		await physics_frame
		if absf(hero.position.x / TILE - TARGET_X) < 0.12:
			Input.action_release(direction)
		landed_on_bone = landed_on_bone or on_bone_platform()
	Input.action_release(direction)
	var surface := "hard_rough" if expect_recoil else "hard_smooth"
	if not check(shots.size() == 1 and shots[0].surface == surface and shots[0].recoil == expect_recoil,
		"第 %d 列向下实射，硬梁反冲、脆盖碎裂" % floori(x)):
		return false
	if not expect_recoil and not check(game.broken_rocks.A2_13.has(Vector2i(floori(x), 12)), "向下打碎脚边地窖盖"):
		return false
	return check(not landed_on_bone and on_lower_floor(), "第 %d 列地面射击不能侧登骨台" % floori(x))

func climb_top_shaft() -> void:
	# 从 Part A 的落点继续。用角色大小的碰撞框逐格核对封岩与三格门洞。
	for y in range(2):
		for x in range(7, 14):
			var feet := Vector2(x + 0.5, y + 1.0) * TILE
			if not check(game.room.clear_at(feet, Vector2.ONE * TILE) == (x >= 11),
				"井口碰撞与出口对齐 (%d, %d)" % [x, y]):
				return

	shots.clear()
	await walk(12.5, 2)
	var feet: Vector2 = hero.position / TILE
	if not check(game.current == "A2_13" and hero.is_on_floor() and absf(feet.y - 4.0) < 0.1
		and feet.x >= 11 and feet.x < 14 and shots.size() == 1 and shots[0].surface == "air" and shots[0].recoil,
		"从 y=8 腾空向下开炮，落稳在 y=4 鲸肋骨台"):
		return

	# 右端探出半步后起跳，脚下射线越过骨台端头，向左收回三格井口。
	await walk(14.12)
	if not check(hero.is_on_floor() and absf(hero.position.y / TILE - 4.0) < 0.1, "仍站在上层骨台右端"):
		return
	shots.clear()
	jump_input()
	await ticks(3)
	if not check(not hero.is_on_floor() and hero.velocity.y < 0, "离开上层骨台后再开炮"):
		return
	fire_input(Vector2.DOWN)
	await walk(12.5, 0, 0)
	for frame in 40:
		if game.current != "A2_13":
			break
		await physics_frame
	check(game.current == "A2_13A" and game.entry == "from_A2_13"
		and shots.size() == 1 and shots[0].surface == "air" and shots[0].recoil,
		"空中向下开炮穿过井口，进入 A2_13A 南入口")
