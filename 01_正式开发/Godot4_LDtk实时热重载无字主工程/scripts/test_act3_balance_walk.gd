## @playthrough_test
extends "res://scripts/test_act3_balance.gd"
## 空梁、单箱均从西口实走。支点附近力矩可为零，接地要看角色与实际支撑物。
var steps := 0
var lost := 0
var max_gap := 0.0

func run() -> void:
	if await new_trial():
		await mount_west()
		await walk(8, 1, 60)
		await stand_still()
		await cross_to(22.5)
		await stand_still()
		await cross_to(9.5)
		await cross_to(22.5)
		await ticks(45)
		key(KEY_SPACE, true)
		await ticks(6)
		key(KEY_SPACE, false)
		check(not hero.is_on_floor() and hero.velocity.y < 0, "梁端正常起跳，不会被吸回")
		await ticks(74)
		await stand_still()
		await load_east()
		await ticks(60)
		check(beam._supports(east, east.get_meta("size")), "右箱落在秤梁上")
		await cross_to(19.25, true)
		await cross_to(9.25, true)
		await stand_still()
		# ANTI_CHEESE: 带箱过轴、换向不算砸板，不能抛箱开闸。
		check(beam.airborne_crates.is_empty() and doors[0].progress == 0.0 and doors[1].progress == 0.0,
				"单箱走动不能误发射")
		print("BALANCE_WALK steps=", steps, " lost=", lost, " max_gap=", max_gap)
		check(lost == 0 and max_gap < 1.0, "空梁和带箱全程接地，脚底距转动后的梁面不到一像素")
	await finish_act3("ACT3_BALANCE_WALK")

func stand_still() -> void:
	await ticks(30)
	var here: Vector2 = hero.position
	for i in 45:
		await physics_frame
		if not check(hero.is_on_floor() and hero.position.distance_to(here) < 0.1, "停稳后双脚不漂移"):
			return

func cross_to(cell: float, loaded := false) -> void:
	var target: float = cell * hero.tile
	var direction := signf(target - hero.position.x)
	var code := KEY_D if direction > 0 else KEY_A
	key(code, true)
	for i in 180:
		await physics_frame
		steps += 1
		if not hero.is_on_floor() or hero._ray(Vector2.DOWN, 0.3).get("collider") != beam:
			lost += 1
		# 以矩形脚底靠坡上方的一角量法向距离，排除斜坡本身造成的中心空隙。
		var foot: Vector2 = beam.to_local(hero.global_position)
		var corner: float = absf(sin(beam.rotation)) * hero.body_rect().size.x * 0.5
		max_gap = maxf(max_gap, absf(foot.y + corner + beam.beam_size.y * 0.5))
		if loaded and not beam._supports(east, east.get_meta("size")):
			check(false, "走动时右箱始终由梁面支撑")
			break
		if (hero.position.x - target) * direction >= -0.1:
			break
	key(code, false)
	check(absf(hero.position.x - target) < 3.0 and is_zero_approx(hero.floor_snap_length), "抵达落脚点且贴坡未外溢")
