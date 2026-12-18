## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"

func result_name() -> String:
	return "ACT4_PUMP_FLIGHT"

func route_sections() -> Array[Callable]:
	return [approach, warm_up, fly, sanctuary]

func beat(offset := 0.0) -> void:
	for i in 80:
		if absf(wrapf(game.room.elapsed - offset * 0.625, -0.625, 0.625)) < 0.009:
			return
		await physics_frame
	check(false, "两拍内应抵达目标拍")

func trace_step(stage: String) -> void:
	if "--trace-route" in OS.get_cmdline_user_args():
		print(stage, " ", game.current, " ", hero.position / 16, " ", hero.velocity / 16, " ", hero.last_cling, " ", game.room.elapsed)

func grip_pad() -> void:
	jump_input()
	await ticks(5)
	Input.action_press(&"wr_left")
	await ticks(11)
	Input.action_release(&"wr_left")
	Input.action_press(&"wr_cling")
	await ticks(4)
	trace_step("grip")
	check(hero.last_cling == Vector2.LEFT and game.room.by_kind.Act4PumpPad[0].touching(), "贴住井口左侧心肌")

func approach() -> void:
	game.enter("A4_16", "from_A4_15")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	fire_input(Vector2.DOWN)
	await ticks(46)
	check(not hero.octopus_unlocked, "初访无章鱼")
	await walk(23.45)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(11)
	await walk(24.65)
	if not check(hero.is_on_floor() and absf(hero.position.y/16-9) < 0.1, "踏上反牵室锚台"):
		return
	# ANTI_CHEESE: 无章鱼即使对拍，跳到左壁再按跳也不能获得泵血。
	await beat(1.5)
	jump_input()
	await ticks(5)
	Input.action_press(&"wr_left")
	await ticks(11)
	Input.action_release(&"wr_left")
	await beat()
	if not check(game.room.by_kind.Act4PumpPad[0].touching(), "无章鱼时也能碰到心肌"):
		return
	jump_input()
	await ticks(6)
	await walk(24.6)
	check(game.current == "A4_16" and game.room.by_kind.Act4PumpPad[0].last_launch < 0, "未授能无法借拍上井")
	# ANTI_CHEESE: 硬骨双炮也不能触到井口。
	fire_input(Vector2.DOWN)
	await ticks(24)
	fire_input(Vector2.DOWN)
	await ticks(70)
	if not check(game.current == "A4_16" and hero.is_on_floor(), "双炮无法代替章鱼"):
		return
	hero.octopus_unlocked = true
	await grip_pad()
	if failures:
		return
	# ANTI_CHEESE: 吸墙后错开整整一拍，松手普通跳不能冲过上井。
	await beat(1)
	jump_input()
	Input.action_release(&"wr_cling")
	await ticks(5)
	await walk(24.6)
	check(game.current == "A4_16" and game.room.by_kind.Act4PumpPad[0].last_launch < 0, "弱拍脱落")
	await grip_pad()
	if failures:
		return
	await beat()
	jump_input()
	await ticks(3)
	Input.action_release(&"wr_cling")
	await ticks(65)
	trace_step("arrival")
	check(game.current == "A4_22" and hero.is_on_floor(), "井口重拍上行，稳落侧孔膜")

func warm_up() -> void:
	await walk(5.44,0,8)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(1)
	Input.action_release(&"wr_up")
	await ticks(4)
	if not check(hero.last_cling == Vector2.LEFT and game.room.by_kind.Act4PumpPad[0].touching(), "下廊折向西壁"):
		return
	await beat()
	fire_input(Vector2.LEFT)
	Input.action_release(&"wr_cling")
	await ticks(21)
	check(game.room.by_kind.Act4PumpPad[0].perfect and hero.air_shot_ready, "贴囊开炮命中完美拍并续炮")
	await walk(8.45,0,40)
	check(absf(hero.position.y/16-10) < 0.1, "热身泵送上西台")

func take_off() -> void:
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(1)
	Input.action_release(&"wr_up")
	await ticks(4)
	trace_step("takeoff")
	check(hero.last_cling == Vector2.LEFT and game.room.by_kind.Act4PumpPad[1].touching(), "高台贴住主垫")
	await beat()
	jump_input()
	Input.action_release(&"wr_cling")
	Input.action_press(&"wr_right")
	await ticks(18)
	Input.action_release(&"wr_right")

func retry_from_pit() -> void:
	for i in 85:
		if hero.is_on_floor():
			break
		await physics_frame
	var start: float = game.room.elapsed
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 13) < 0.1, "失手落在柔肉上"):
		return
	trace_step("retry")
	if hero.position.x > 16 * 16:
		await walk(16,0,0)
	await walk(12,1,0)
	for i in 32:
		if hero.is_on_floor():
			break
		await physics_frame
	await walk(8.45,1,4)
	trace_step("ready")
	check(hero.is_on_floor() and game.room.elapsed - start < 1.8, "落地后两阶回到主垫用时小于 1.8 秒")

func fly() -> void:
	var bells: Array = game.room.by_kind.Act4PulseBell
	var gate = game.room.by_kind.Gate[0]
	var health: int = hero.half_hearts
	await take_off()
	# ANTI_CHEESE: 同一条飞行线提前约四分之一秒开炮，闭瓣只溅火花，空中炮照常消耗。
	await ticks(4)
	trace_step("miss")
	fire_input(Vector2.DOWN)
	await ticks(2)
	trace_step("miss_end")
	if not check(bells[0].misses == 1 and not bells[0].lit and not hero.air_shot_ready and gate.visible, "闭瓣不点亮、不续炮、不开门"):
		return
	await retry_from_pit()
	if failures:
		return
	# ANTI_CHEESE: 只敲第一钟，落地后不能补齐上一轮的尾音。
	await take_off()
	await beat(1)
	fire_input(Vector2.RIGHT)
	await ticks(3)
	check(bells[0].lit and gate.visible, "只敲首钟尚未通关")
	await retry_from_pit()
	if not check(not bells[0].lit and gate.visible and hero.half_hearts == health, "落地熄灯，无伤重试"):
		return
	await take_off()
	await beat(1)
	trace_step("bell1")
	fire_input(Vector2.RIGHT)
	await ticks(2)
	if not check(bells[0].lit and hero.air_shot_ready and not hero.is_on_floor() and gate.visible, "首钟托举，仍缺第二音"):
		return
	await beat(1.5)
	trace_step("bell2")
	fire_input(Vector2.RIGHT)
	await ticks(2)
	check(bells[1].lit and bells[1].perfect and hero.air_shot_ready, "次钟接力")
	await ticks(29)
	trace_step("land")
	if not check(not gate.visible and game.saved_unlocked_channels.has("A4_22:perm_aorta_chord") and hero.is_on_floor() and hero.position.x > 22*16, "和弦闸开"):
		return
	await walk(25.5)
	if not check(hero.interaction_target() == game.room.by_kind.Orange[0], "飞抵红橘"):
		return
	await interact()
	check(game.room.by_kind.Orange[0].collision_layer == 0, "吃到红橘")
	await walk(29.5,0,23)
	await walk(27.5,0,23)
	await walk(32)
	if not check(game.current == "A4_19", "进入静息廊西侧门外"):
		return
	# ANTI_CHEESE: 贴门开炮再按交互，拉杆仍在远侧，不能由动脉逃课。
	await walk(5,0,3,35)
	await interact()
	await shoot(Vector2.RIGHT)
	if game.current == "A4_22":
		await walk(32)
	await walk(5,0,3,35)
	if not check(game.current == "A4_19" and hero.position.x < 32 and game.room.by_kind.Gate[0].visible and not game.room.channels.has("perm_sanctuary_artery"), "西侧隔门无法扳杆"):
		return
	await return_to_anchor()
	check(not game.saved_unlocked_channels.has("A4_19:perm_sanctuary_artery"), "初访可以安全折返，西闸仍锁")

func sanctuary() -> void:
	game.enter("A4_19","from_A4_18")
	await ticks(11)
	await walk(10.5,0,12,250)
	await interact()
	if not check(game.saved_unlocked_channels.has("A4_19:perm_sanctuary_artery"), "皇冠主线到达后拨杆"):
		return
	await walk(0)
	if not check(game.current == "A4_22" and not game.room.by_kind.Gate[0].visible, "捷径重入和弦仍在"):
		return
	await walk(32)
	await walk(4.5)
	if not check(game.current == "A4_19" and hero.position.x > 4*16, "反向通过永久西闸"):
		return
	await return_to_anchor()

func return_to_anchor() -> void:
	await walk(0)
	if not check(game.current == "A4_22" and not game.room.by_kind.Gate[0].visible, "和弦闸保持开启，允许原路返回"):
		return
	await walk(28.5)
	for i in 3:
		await walk(28.5,1,48)
	await walk(25.5,1)
	await walk(20.5)
	await walk(16,0,0)
	await walk(12,1,20)
	await walk(8.5,1)
	await walk(5.5,1)
	await walk(24.5)
	await drop_through_membrane()
	await ticks(65)
	check(game.current == "A4_16" and hero.is_on_floor(), "穿过底井落回反牵室")
