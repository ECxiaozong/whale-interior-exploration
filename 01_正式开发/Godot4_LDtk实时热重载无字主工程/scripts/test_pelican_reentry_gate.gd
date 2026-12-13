extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

const BOSS_ROOM := "A2_13C"
const BADGE := "badge:pelican"
const GATE_KEY := "A2_13C:pelican_badge"

func result_name() -> String:
	return "PELICAN_REENTRY_GATE"

func route_sections() -> Array[Callable]:
	return [bank_alone_cannot_feed, beat_pelican_and_return, restore_old_saves]

func east_gate() -> StaticBody2D:
	for gate: StaticBody2D in game.room.by_kind.get("Gate", []):
		if gate.get_meta("fields").channel == "pelican_badge":
			return gate
	return null

func check_restored() -> bool:
	if not check(game.current == BOSS_ROOM and game.room.by_kind.get("PelicanBoss", []).size() == 1, "应已回到鹈鹕房"):
		return false
	var boss = game.room.by_kind.PelicanBoss[0]
	var gate := east_gate()
	check(root.get_node("AudioManager").current_track == "02_stomach_acid_drip", "喂饱再进保持探索曲")
	return check(boss.state == "satisfied" and boss.badge_taken and not boss.badge_active
			and game.room.badges_owned.has("pelican") and game.room.channels.has(boss.channel)
			and gate != null and not gate.visible and gate.collision_layer == 0
			and is_equal_approx(gate.get_meta("slide_visual").open_t, 1.0),
			"进房时鹈鹕须已吃饱、徽章已领取、东闸已完全打开")

func reach_east_bank() -> void:
	await walk(25.55, 0, 24)
	await walk(26.75, 2)

func drop_to_a2_21() -> bool:
	await walk(30.0, 0, 80)
	return check(game.current == "A2_21" and game.entry == "from_A2_13", "越过东闸应落入 A2_21 北井")

func bank_alone_cannot_feed() -> void:
	game.enter(BOSS_ROOM, "from_A2_13B")
	hero.shrimp_unlocked = true
	var boss = game.room.by_kind.PelicanBoss[0]
	await reach_east_bank()
	await walk(31.0, 0, 12, 45)
	# ANTI_CHEESE: 重放旧版东岸连射，远端鱼群不应在原地排队送入口中。
	for volley in 40:
		fire_input(Vector2.LEFT)
		await ticks(15)
	check(root.get_node("AudioManager").current_track == "08_pelican", "鹈鹕苏醒后应切换战斗曲")
	check(boss.fed_count == 1 and not boss.badge_active and east_gate().collision_layer != 0, "贴闸连射无法喂饱鹈鹕")
	game.reset_save_and_restart()

func beat_pelican_and_return() -> void:
	game.enter(BOSS_ROOM, "from_A2_13B")
	if not check(game.current == BOSS_ROOM and game.room.by_kind.get("PelicanBoss", []).size() == 1, "北井入口应通往鹈鹕房"):
		return
	var gate := east_gate()
	var boss = game.room.by_kind.PelicanBoss[0]
	hero.shrimp_unlocked = true
	await reach_east_bank()
	await walk(31.0, 0, 12, 45)
	# ANTI_CHEESE: 从池边持续向东走，必须碰到闸门西沿并留在房内。
	if not check(game.current == BOSS_ROOM and gate != null and gate.visible and gate.collision_layer != 0
			and not boss.badge_taken and not game.saved_unlocked_channels.has(BADGE)
			and absf(hero.body_rect().end.x - (gate.position.x - gate.get_meta("size").x * 0.5)) < 1.0,
			"无徽章时，东闸必须实际挡住走向落井的玩家"):
		return

	# 从池底上岸时的反冲惊起第一条鱼。等它吞完，再潜过第一扑。
	if not check(boss.fed_count == 1, "上岸时的飞鱼已被叼走"):
		return
	await ticks(90)
	var hp: int = hero.half_hearts
	await walk(13.75, 0, 2, 400)
	check(hero.half_hearts == hp and boss.state == "idle", "潜入深水躲过扑击")
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(60)
	if not check(boss.fed_count == 2 and not boss.badge_active, "西侧水面跃鱼转移扑击"):
		return
	await walk(21.2, 0, 3, 400)
	jump_input()
	await ticks(14)
	fire_input(Vector2.DOWN)
	for frame in 130:
		if boss._badge_spat:
			break
		await physics_frame
	check(boss._badge_spat and boss._badge_arc_t > 0.0 and not boss.badge_taken and gate.collision_layer != 0, "徽章飞行中东闸仍锁闭")
	await ticks(84)
	check(not boss.badge_taken and boss._badge_arc_t == 0.0, "徽章落在东跳台等待拾取")
	if not check(boss.fed_count == 3 and boss.state == "satisfied", "鹈鹕应捕到三条鱼"):
		return
	if not boss.badge_taken:
		await walk(boss.badge_pos.x / 16.0)
	await ticks(2)
	check(boss.badge_taken and game.saved_unlocked_channels.has(BADGE)
			and game.temp_unlocked_channels.has(GATE_KEY), "拾取须同时记录永久徽章和本房开门频道")
	if not check(not gate.visible and gate.collision_layer == 0, "拾取后东闸须打开"):
		return
	if not await drop_to_a2_21():
		return
	# 井口现位于第 9–10 列。对齐真实洞口，跳起后向下开虾返回。
	await walk(10.0, 0, 12)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	for tick in 40:
		if game.current != "A2_21":
			break
		await physics_frame
	if check_restored():
		check(game.entry == "from_A2_21", "应由东井返回鹈鹕房")
		await drop_to_a2_21()

func restore_old_saves() -> void:
	for key in [BADGE, "A2_13:pelican_badge", GATE_KEY]:
		# 每次从独立的单键旧档开始；清除上一局的临时频道和房间快照。
		game.reset_save_and_restart()
		game.saved_unlocked_channels[key] = true
		game.enter(BOSS_ROOM, "from_A2_13B" if key == BADGE else "from_A2_13")
		if not check_restored():
			return
		check(game.temp_unlocked_channels.is_empty() and game.saved_unlocked_channels.size() == 1,
				"恢复已有徽章时不应重复写入解锁记录")
		if key == BADGE:
			hero.shrimp_unlocked = true
			await reach_east_bank()
			if not await drop_to_a2_21():
				return
