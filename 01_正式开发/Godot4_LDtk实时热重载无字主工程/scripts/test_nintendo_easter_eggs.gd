## @playthrough_test
extends "res://scripts/test_altar_intro.gd"
## 沿 A3_04 → A3_17 → A3_20 正常进场。两条支路均从风井分岔口实走。
const FairyFX := preload("res://scripts/fairy_fountain_fx.gd")
const KirbyFX := preload("res://scripts/puffer_kirby_fx.gd")

func hold_space(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.physical_keycode = KEY_SPACE
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func leap_to(target_x: float, limit := 110) -> void:
	var src: String = game.current
	var dir := signf(target_x * 16.0 - hero.position.x)
	var act := &"wr_right" if dir >= 0.0 else &"wr_left"
	Input.action_press(act)
	hold_space(true)
	for f in limit:
		if f == 16:
			hold_space(false)
		await physics_frame
		if game.current != src or (hero.position.x - target_x * 16.0) * dir >= -0.2:
			break
	hold_space(false)
	Input.action_release(act)
	await ticks(22)

func find_fx(script_ref: Script) -> Node2D:
	for d in game.room.by_kind.get("DecorProp", []):
		if is_instance_valid(d) and d.get_script() == script_ref:
			return d
	return null

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if await enter_intro():
		await enter_trial()
		if failures == 0 and "--only-kirby" not in args:
			await test_fairy_fountain_route()
		if failures == 0 and "--only-fairy" not in args:
			await test_kirby_puffer_route()
		if failures == 0:
			await return_from_trial()
	await finish_act3("NINTENDO_EASTER_EGGS")

func enter_trial() -> void:
	for id in ["A3_20", "A3_18", "A3_19"]:
		var dest: Vector2i = {"A3_20": Vector2i(-1536, 1152), "A3_18": Vector2i(-1536, 864),
				"A3_19": Vector2i(-2048, 1152)}[id]
		if not check(game.rooms.has(id) and Vector2i(game.rooms[id].worldX, game.rooms[id].worldY) == dest, id + " 世界坐标"):
			return
	hero.puffer_unlocked = false
	await turn_at(23.5, -1)
	await ticks(36)
	await walk(3.45, 0, 12)
	if not check(game.saved_special_oranges.has("51"), "双轮解锁后先取得五十一号橘子"):
		return
	await shoot(Vector2.LEFT)
	await walk(0, 0, 8, 45)
	# ANTI_CHEESE: 一炮不能穿过两层脆岩。
	if not check(game.current == "A3_17" and hero.position.x > 16.0, "第二层裂岩仍封路"):
		return
	await shoot(Vector2.LEFT)
	await walk(-0.2, 0, 24)
	if not check(game.current == "A3_20" and game.entry == "from_A3_17", "双层裂岩后是暗渊裂风试炼"):
		return
	await walk(25.0)
	# ANTI_CHEESE: 在东井起跳，临近最高点向下开虾。全程检查，不能只看落地坐标。
	hold_space(true)
	var high: float = hero.position.y
	var shots: int = hero.mimic_shot_seq
	Input.action_press(&"wr_left")
	for frame in 85:
		if frame == 20:
			hold_space(false)
			fire_input(Vector2.DOWN)
		await physics_frame
		high = minf(high, hero.position.y)
	Input.action_release(&"wr_left")
	await ticks(30)
	if not check(hero.mimic_shot_seq > shots and high > 7 * 16 and hero.position.x >= 23 * 16
			and game.current == "A3_20", "无河豚跃射无法翻过十格黏液崖"):
		return
	await walk(32.1, 0, 22)
	if not check(game.current == "A3_17" and game.entry == "from_A3_20", "缺能力可回双轮房"):
		return
	hero.puffer_unlocked = true
	await walk(-0.2, 0, 24)
	if not check(game.current == "A3_20", "带河豚折返"):
		return
	await walk(25.0)
	await change_form()
	if not await wait_for(func(): return hero.position.x < 21.0 * 16, "东井接横风", 220):
		return
	await change_form()
	await ticks(50)
	if not check(hero.is_on_floor() and absf(hero.position.y - 112.0) < 1.0, "收身稳落分水台"):
		return
	# 水母往西游时从东壁落下。
	await walk(16.6, 0, 8)
	await jelly_crossing(-1)
	await walk(15.5, 0, 40)
	check(hero.is_on_floor() and hero.position.y > 13.9 * 16, "沿东壁落到中央风井底")

func jelly_crossing(direction: int) -> void:
	var jelly: Node2D = game.room.by_kind.ElectricJelly[0]
	var previous := jelly.position.x
	for frame in 180:
		await physics_frame
		var x := jelly.position.x
		if (previous - 224.0) * direction <= 0.0 and (x - 224.0) * direction > 0.0:
			return
		previous = x
	check(false, "等到水母横穿井心")

func test_fairy_fountain_route() -> void:
	# 在低廊主动踩刺，必须带真实伤势抵达，不能由奇异橘子代替海灵回血。
	await walk(11.2, 0, 24)
	await walk(8.3, 0, 60, 60)
	if not check(hero.half_hearts < hero.health_limit and hero.is_on_floor(), "踩刺受伤并回到岸边"):
		return
	await walk(12.9, 0, 15)
	await jelly_crossing(1)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_18", "避开水母，乘西风转入上井", 260):
		return
	await ticks(100)
	if not check(game.current == "A3_18" and game.entry == "from_A3_20" and hero.is_on_floor(),
			"松手站稳泉岸，不会弹回风井"):
		return
	var fountain := find_fx(FairyFX) as FairyFX
	if not check(fountain != null and fountain.remaining_fairies() == 4, "初访四只海灵"):
		return
	var before: int = hero.half_hearts
	if not check(before < hero.health_limit and not game.saved_special_oranges.has("55"), "入池前确有缺血"):
		return
	var heals: Array[int] = []
	var record := func(event: String, details: Dictionary):
		if event == "health_change" and details.get("cause") == "fairy_fountain":
			heals.append(int(details.after) - int(details.before))
	hero.observed.connect(record)
	await walk(15.0, 0, 80)
	hero.observed.disconnect(record)
	var used := ceili((hero.health_limit - before) / 2.0)
	check(heals.size() == used and heals.front() == mini(2, hero.health_limit - before),
			"首次飞扑回一整心，最后不足一心时按上限结算")
	if not check(hero.half_hearts == hero.health_limit and fountain.consumed_count >= 1
			and fountain.heal_count == used and fountain.remaining_fairies() == 4 - used,
			"每只仅回一整心，满血不再派出海灵"):
		return
	# ANTI_CHEESE: 超过旧版复活时间也不能重新出现，满血站立不消耗余下海灵。
	await ticks(180)
	check(fountain.consumed_count == used and fountain.remaining_fairies() == 4 - used,
			"疗伤后留在池中三秒，已消耗的海灵没有重生")
	await walk(17.0, 0, 12)
	hold_space(true)
	await ticks(20)
	hold_space(false)
	await ticks(180)
	check(fountain.heal_count == used and fountain.consumed_count == used + 1
			and fountain.remaining_fairies() == 3 - used, "满血触碰只消耗接触到的一只，赐福后不再出现")
	await walk(20.3, 0, 10)
	await leap_to(23.5)
	check(game.saved_special_oranges.has("55"), "东岸取得五十五号橘子")
	await walk(11.6, 0, 12)
	await leap_to(10.0)
	await walk(7.5, 0, 110)
	check(game.current == "A3_20" and game.entry == "from_A3_18" and hero.is_on_floor(),
			"沿三格井口落回，松手在风外站稳")

func test_kirby_puffer_route() -> void:
	if hero.position.y < 10.0 * 16:
		await walk(11.4, 0, 6)
		await jelly_crossing(1)
		await walk(12.55, 0, 50)
	await walk(10.75, 0, 18)
	await change_form()
	jump_input()
	if not await wait_for(func(): return hero.position.x < 6.9 * 16, "低檐漂过刺床", 80):
		return
	await change_form()
	await ticks(36)
	if not check(hero.is_on_floor() and hero.position.x >= 6 * 16, "落在脆岩东唇"):
		return
	await shoot(Vector2.LEFT)
	await walk(5.6, 0, 8)
	await shoot(Vector2.LEFT)
	await walk(-0.2, 0, 16)
	if not check(game.current == "A3_19" and game.entry == "from_A3_20", "击穿暗流封口进入珊瑚庭"):
		return
	var kirby := find_fx(KirbyFX) as KirbyFX
	if not check(kirby != null, "星梦珊瑚庭成功加载三合一彩蛋控制器"):
		return
	# ANTI_CHEESE: 未击败长脸珊瑚古树召唤传送海星前，中庭地面靠起跳加向下虾炮绝无可能够到 11 格高星台。
	await walk(12.8, 0, 12, 220)
	fire_input(Vector2.DOWN)
	await ticks(6)
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(40)
	if not check(hero.position.y > 5.8 * 16 and not game.saved_special_oranges.has("56"), "未召唤传送海星前双跳虾炮无法强登 11 格星台"):
		return
	# 走向左侧石座触碰星纹梦境海番茄，唤醒樱花粉腮红河豚！
	await walk(9.4, 0, 12, 160)
	check(kirby.tomato_taken and kirby.pink_blush_active, "触碰梦境海番茄唤醒樱花粉腮红河豚")
	await walk(14.6, 0, 12, 140)
	# 面向右侧珊瑚古树鼓气变粉胖河豚、收身吐出五角星气噗，连击 3 次触发胜利小舞并召唤传送五角海星！
	for round_i in 6:
		if kirby.phase == KirbyFX.Phase.VICTORY:
			break
		if not hero.inflated:
			await change_form()
		check(hero.body_sprite.self_modulate != Color.WHITE, "膨胀胖河豚呈现樱花粉高光染色")
		await ticks(18)
		await change_form()
		await ticks(42)
	if not check(kirby.star_puff_count >= 3 and kirby.tree_hits >= 3 and kirby.phase == KirbyFX.Phase.VICTORY and kirby.star_ready,
			"三次收身星噗气弹命中长脸珊瑚树，奏响胜利小舞并召唤金色传送五角海星"):
		return
	# ANTI_CHEESE: 未膨胀的普通瘦河马走过金色传送海星不会起飞。
	if hero.inflated:
		await change_form()
	await walk(13.0, 0, 10, 120)
	await ticks(15)
	if not check(not kirby.riding_star and not game.saved_special_oranges.has("56"), "普通瘦河马触碰传送海星不可骑乘起飞"):
		return
	# 变身胖胖河豚触碰传送五角海星 -> 拖着彩虹星尘冲上 11 格高空星台拾取五十六号奇异橘子！
	await change_form()
	var rode := false
	for _i in 120:
		await physics_frame
		if kirby.riding_star:
			rode = true
		if game.saved_special_oranges.has("56"):
			break
	await ticks(35)
	check(rode and game.saved_special_oranges.has("56"), "胖河豚骑乘传送五角海星直冲星台取得五十六号奇异橘子")
	if hero.inflated:
		await change_form()
	await walk(10.45, 0, 48, 140)
	await walk(24.2, 0, 8, 220)
	await leap_to(26.5)
	await walk(32.1, 0, 12, 140)
	check(game.current == "A3_20" and game.entry == "from_A3_19", "从珊瑚庭返回暗流")

func return_from_trial() -> void:
	if game.entry == "from_A3_19":
		# 入口重试会重置脆岩，从西侧重新开道。
		await walk(3.4, 0, 10)
		await shoot(Vector2.RIGHT)
		await walk(4.5, 0, 10)
		await shoot(Vector2.RIGHT)
		await walk(7.05, 0, 12)
		# 贴地向后开虾，利用反冲跨过低檐下的刺床。
		fire_input(Vector2.LEFT)
		await walk(11.2, 0, 32, 60)
	else:
		await walk(11.4, 0, 6)
		await jelly_crossing(1)
		await walk(12.55, 0, 50)
	await walk(15.05, 0, 16)
	await jelly_crossing(-1)
	await change_form()
	if not await wait_for(func(): return hero.position.y < 7.1 * 16, "乘中井回到东台高度", 90):
		return
	await change_form()
	await walk(26.0, 0, 60)
	await walk(32.1, 0, 30)
	check(game.current == "A3_17" and game.entry == "from_A3_20", "试炼回程通往双轮房")
	await walk(32.1, 0, 24, 340)
	check(game.current == "A3_04" and game.entry == "from_A3_17", "双轮闸仍开放，可回祭坛")
