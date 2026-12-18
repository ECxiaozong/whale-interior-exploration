## @playthrough_test
extends "res://scripts/test_shrimp_air_shot.gd"
## 正式酸廊的左右方向键、WASD + J。分别用 --fixed-fps 30 / 60 跑，物理固定 60 Hz。

func result_name() -> String:
	return "PUFFER_ACID_SLIDE"

func route_sections() -> Array[Callable]:
	return [enter_acid, coast_both_ways, brake_and_repeat]

func enter_acid() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	game.enter("A3_09", "from_A3_08")
	await ticks(45)
	await walk(7.0, 0, 4)
	tap(KEY_F)
	await ticks(52)
	for i in 3:
		tap(KEY_LEFT)
		await ticks(40)
	check(game.current == "A3_09" and hero.inflated and not hero.is_on_floor() and absf(hero.position.y - 240) < 0.1,
		"从西岸开炮浮到酸廊中段")

func leftward_j() -> void:
	key(KEY_D, true)
	tap(KEY_J)
	key(KEY_D, false)

func coast_both_ways() -> void:
	for dir in [1, -1]:
		var start: float = hero.position.x
		var seq: int = hero.mimic_shot_seq
		var wet: bool = hero._water_at_feet() != null
		var distance: float = hero.cfg.shrimp.air_tiles * hero.cfg.puffer.recoil_scale * hero.tile
		if wet:
			distance *= hero.cfg.water.recoil_scale
		if dir > 0:
			tap(KEY_LEFT)
		else:
			leftward_j()
		await ticks(1)
		var launch: float = hero.velocity.x * dir
		check(absf(launch - distance * 60 / hero.cfg.shrimp.pulse_frames) < 0.1, "保留水平炮初速")
		await ticks(11)
		var tail: float = hero.velocity.x * dir
		check(hero._pulse_left == 0 and tail > 0 and tail < launch, "脉冲收尾前已开始减速")
		for tick in 23:
			await physics_frame
			var speed: float = hero.velocity.x * dir
			check(speed >= 0 and speed <= tail, "干湿交替时仍连续减速，不折返")
			tail = speed
		var advance: float = (hero.position.x - start) * dir
		print("ACID_COAST wet=", wet, " dir=", dir, " launch=", launch, " px=", advance, " extra=", advance - distance)
		check(tail == 0 and advance > distance + 2.0 and advance < distance + 8.0
			and hero.mimic_shot_seq == seq + 1, "单炮略有余程，半格内停住")
	# ANTI_CHEESE: 余速耗尽后只按移动键不能浮渡。
	var stopped: float = hero.position.x
	key(KEY_D, true)
	await ticks(36)
	key(KEY_D, false)
	check(absf(hero.position.x - stopped) < 0.05, "移动键不能代替虾炮推进")

func brake_and_repeat() -> void:
	var seq: int = hero.mimic_shot_seq
	tap(KEY_LEFT)
	await ticks(12)
	check(hero.velocity.x > 0, "余速尚在")
	leftward_j()
	await ticks(1)
	check(is_zero_approx(hero.velocity.x), "反推先刹停")
	await ticks(3)
	check(hero.velocity.x < 0, "顿帧结束后向左推进")
	await ticks(8)
	tap(KEY_RIGHT)
	await ticks(1)
	check(hero.velocity.x < 0 and is_equal_approx(hero.velocity.x, hero._pulse_vx)
		and hero.mimic_shot_seq == seq + 3, "同向续炮不叠加速度")
	# 脚刚露出水面时向下开炮。脚仍浸水的那一拍会按原浮力规则贴回水面。
	await ticks(12)
	check(hero._water_at_feet() == null and hero.velocity.x < 0, "脚离水时仍有滑速")
	tap(KEY_DOWN)
	await ticks(1)
	check(hero.velocity.y < 0 and is_zero_approx(hero.velocity.x) and hero.mimic_shot_seq == seq + 4,
		"改向下射后纵向反冲，不把滑行带入空中")
