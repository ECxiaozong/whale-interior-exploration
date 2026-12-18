## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"
## 分别以 --fixed-fps 30 和 60 运行。沿用正式主场景与默认输入，物理保持 60 Hz。

var shots: Array[Dictionary] = []
var impacts := 0
var fired := 0

func result_name() -> String:
	return "SHRIMP_AIR_SHOT"

func route_sections() -> Array[Callable]:
	return [test_air_shot]

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func down_j() -> void:
	key(KEY_S, true)
	tap(KEY_J)
	key(KEY_S, false)

func record(event: String, data: Dictionary) -> void:
	if event == "shrimp_shot":
		shots.append(data)
		if "--trace-route" in OS.get_cmdline_user_args():
			print("SHOT frame=", Engine.get_physics_frames(), " feet=", hero.position / 16,
				" floor=", hero.is_on_floor(), " ", data)

func test_air_shot() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.enter("A2_13", "from_A2_12")
	hero.shrimp_unlocked = true
	hero.observed.connect(record)
	hero.shot_fired.connect(func(_aim, _target, _recoil): fired += 1)
	hero.shot_impact.connect(func(_target, _point): impacts += 1)
	await ticks(12)
	await walk(10.5)
	# ANTI_CHEESE: 同帧请求跳跃和 J，发射时尚未离地，仍由柔肉吸收。
	key(KEY_SPACE, true)
	down_j()
	await ticks(1)
	key(KEY_SPACE, false)
	if not check(shots.size() == 1 and shots[0].surface == "soft_rough" and not shots[0].recoil,
			"跳跃请求不能代替实际离地"):
		return
	await ticks(55)
	for mode in ["J", "短点", "长按", "跳炮同按"]:
		if not await one_jump(mode, "soft_rough"):
			return
	await walk(13.45)
	if not await one_jump("硬墙", "soft_rough"):
		return
	await walk(10.5)
	if not await one_jump("空炮", "air"):
		return
	if not check(absf(hero.position.y / 16 - 8.0) < 0.1, "空炮登上硬骨台"):
		return
	await one_jump("J", "hard_rough")

func one_jump(mode: String, surface: String) -> bool:
	shots.clear()
	impacts = 0
	fired = 0
	if not check(hero.is_on_floor() and hero.air_shot_ready, "落稳后重新获得首发"):
		return false
	var floor_y: float = hero.position.y
	key(KEY_SPACE, true)
	if mode == "跳炮同按":
		key(KEY_DOWN, true)
	await ticks(1)
	var first_gap: float = floor_y - hero.position.y
	check(not hero.is_on_floor() and first_gap > 0 and first_gap < 8, "首帧已离地且距地不足半格")
	if mode == "空炮":
		await ticks(15)
	var rise: float = hero.velocity.y
	match mode:
		"J", "空炮", "硬墙": down_j()
		"短点": tap(KEY_DOWN)
		"长按": key(KEY_DOWN, true)
	key(KEY_SPACE, false)
	await ticks(4 if mode in ["长按", "跳炮同按"] else 1)
	if mode != "长按":
		key(KEY_DOWN, false)
	if not check(shots.size() == 1 and shots[0].surface == surface and shots[0].recoil
			and hero.velocity.y < rise and not hero.air_shot_ready, "近地向下打出向上反冲 " + mode):
		return false
	await ticks(13 if surface == "hard_rough" else 10)
	if mode == "长按":
		key(KEY_DOWN, false)
		await ticks(1)
	# ANTI_CHEESE: 顿帧和冷却结束后再按同键、换方向、混用 J，不能再次触发命中。
	check(not hero.is_on_floor() and hero._cooldown == 0, "仍在空中且已过冷却")
	if mode == "硬墙":
		var ray: Dictionary = hero._ray(Vector2.RIGHT, hero.cfg.shrimp.reach_tiles)
		check(not ray.is_empty() and hero._material(ray)[0], "第二发确实对准射程内的硬墙")
	if mode == "J":
		down_j()
	else:
		key(KEY_DOWN if mode == "短点" else KEY_RIGHT, true)
	await ticks(5)
	key(KEY_RIGHT, false)
	key(KEY_DOWN, false)
	if mode == "J":
		tap(KEY_RIGHT)
	else:
		tap(KEY_J)
	await ticks(5)
	check(not hero.is_on_floor() and shots.size() == 1 and impacts == 1 and fired == 1, "单次滞空只结算一次 " + mode)
	await ticks(48)
	return check(hero.is_on_floor() and hero.air_shot_ready and shots.size() == 1 and impacts == 1 and fired == 1,
		"落地后没有补射 " + mode)
