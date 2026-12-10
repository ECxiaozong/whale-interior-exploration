extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test

const BOSS_ROOM := "A2_13C"
const BADGE := "badge:pelican"
const GATE_KEY := "A2_13C:pelican_badge"

func result_name() -> String:
	return "PELICAN_REENTRY_GATE"

func route_sections() -> Array[Callable]:
	return [beat_pelican_and_return, restore_old_saves]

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

	# 从东岸朝池内开炮震鱼离水，让鹈鹕自行捕食。
	for volley in 160:
		if boss.state == "satisfied":
			break
		fire_input(Vector2.LEFT)
		await ticks(15)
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
	# 从 A2_21 攀上两级骨台，在井口下方向下开虾返回。
	await walk(27.6, 1)
	await walk(28.5, 1)
	await walk(29.75, 1, 0)
	await ticks(5)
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
