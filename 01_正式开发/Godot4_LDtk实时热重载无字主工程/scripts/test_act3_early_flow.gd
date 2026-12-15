## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"

const Tiled := preload("res://scripts/tiled_world_loader.gd")
var acid_deaths := 0

func result_name() -> String:
	return "ACT3_EARLY_FLOW"

func route_sections() -> Array[Callable]:
	return [start_lung, try_acid_without_puffer, enter_shrine, meet_spirit, rise_to_orange,
		open_east_lung, compare_gallery_jumps, cross_shallows_in_puffer, visit_balance, ride_three_geysers, return_from_wind]

func start_lung() -> void:
	hero.shrimp_unlocked = true
	hero.observed.connect(_observe_health)

func enter_shrine() -> void:
	game.enter("A3_08", "from_A3_05")
	await ticks(80)

func _observe_health(event: String, details: Dictionary) -> void:
	if event == "player_damage" and details.get("cause") == "acid" and details.get("after") == 0:
		acid_deaths += 1
		print("ACID_RETRY ", game.current, " ", hero.position / 16)

func try_acid_without_puffer() -> void:
	game.enter("A3_09", "from_A3_08")
	await ticks(12)
	await walk(4.5, 0, 2)
	var before_shots: int = hero.mimic_shot_seq
	var furthest: float = hero.position.x
	jump_input()
	Input.action_press(&"wr_right")
	for i in 100:
		if i == 12:
			fire_input(Vector2.LEFT)
		if game.current != "A3_09" or acid_deaths > 0:
			break
		furthest = maxf(furthest, hero.position.x)
		await physics_frame
	Input.action_release(&"wr_right")
	await ticks(12)
	# ANTI_CHEESE: start at the lip with shrimp already unlocked. Jump and fire
	# backwards in midair; the low roof and 22-tile acid surface defeat the attempt.
	check(not hero.puffer_unlocked and hero.mimic_shot_seq > before_shots and acid_deaths == 1
		and furthest > 5 * 16 and furthest < 27 * 16 and game.current != "A3_10",
		"本体跳跃叠加一次空中反冲，触酸死亡且未抵达东岸")

func meet_spirit() -> void:
	# 上层是实体台，须从右沿落到祭坛，向下跳不会穿过它。
	await walk(19.55, 0, 26)
	var shrine: Node = game.room.by_kind.Act3PufferShrine[0]
	await walk(16.6, 0, 0)
	for _t in 80:
		if shrine.stage > 0:
			break
		await physics_frame
	await walk(15.5, 0, 1)
	if not check(not hero.puffer_unlocked and shrine.stage > 0, "站在悬台触发酸面翻涌"):
		return
	var emerged_low := false
	var rose := false
	var low_y := -INF
	for _frame in 165:
		await physics_frame
		if shrine.spirit.visible:
			low_y = maxf(low_y, shrine.spirit.position.y)
			emerged_low = true
			rose = rose or low_y - shrine.spirit.position.y > 16
	if not check(emerged_low and rose and not hero.puffer_unlocked, "河豚灵从酸面升起，远看仍未授能"):
		return
	var altar: Area2D = game.room.by_kind.Altar[0]
	await walk(altar.position.x / 16.0, 0, 12)
	await interact()
	check(hero.puffer_unlocked and game.checkpoint_room == "A3_08",
		"与独立祭坛互动，获得河豚能力并存档")

func change_form() -> void:
	var before: bool = hero.inflated
	button(&"wr_inflate", true)
	button(&"wr_inflate", false)
	for _t in 14:
		await physics_frame
		if hero.inflated != before:
			return
	check(false, "形态键应在当前净空内完成切换")

func rise_to_orange() -> void:
	await walk(14.75, 0, 8)
	await walk(10.85, 1, 12)
	await ticks(40)
	jump_input()
	var hippo_reached := false
	for frame in 80:
		if frame == 16:
			fire_input(Vector2.DOWN)
		await physics_frame
		hippo_reached = hippo_reached or hero.nearby_orange() != null
	check(not hippo_reached, "河马跃射够不到风道高处的橘子")
	var bank_y: float = hero.position.y
	await change_form()
	var lifted := false
	for _frame in 120:
		await physics_frame
		lifted = lifted or (hero.in_wind and bank_y - hero.position.y > 50.0)
		if lifted and hero.nearby_orange() != null:
			break
	var interact := InputEventKey.new()
	interact.keycode = KEY_E
	interact.physical_keycode = KEY_E
	interact.pressed = true
	Input.parse_input_event(interact)
	Input.flush_buffered_events()
	await ticks(2)
	var release := interact.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	check(hero.inflated and lifted and game.temp_collected.has("lung_fan_orange"),
		"膨胀后由左鳃风托起，在高处取橘")

func open_east_lung() -> void:
	await change_form()
	await ticks(32)
	await drop_through_gallery()
	await ticks(15)
	await walk(11.3, 0, 42)
	await walk(16.25, 1, 25)
	await walk(18.7, 0, 18)
	await change_form()
	for i in 8:
		fire_input(Vector2.LEFT)
		await ticks(14)
		if hero.position.x >= 24 * 16:
			break
	await ticks(45)
	if not check(hero.inflated and hero.position.x > 22.5 * 16, "浮在裂岩前的酸液"):
		return
	await shoot(Vector2.RIGHT)
	Input.action_press(&"wr_right")
	Input.action_press(&"wr_up")
	button(&"wr_shoot", true)
	button(&"wr_shoot", false)
	Input.action_release(&"wr_right")
	Input.action_release(&"wr_up")
	await ticks(36)
	var broken: Dictionary = game.broken_rocks.get("A3_08", {})
	if not check(hero.inflated and broken.has(Vector2i(26, 14)) and broken.has(Vector2i(26, 13)),
			"河豚虾炮击穿东口上下两块脆岩"):
		return
	# ANTI_CHEESE: 在真实破岩位置只按方向键不能上岸，同一位置再用水平虾炮。
	var before_x: float = hero.position.x
	Input.action_press(&"wr_right")
	await ticks(100)
	Input.action_release(&"wr_right")
	check(hero.inflated and hero.position.x < 26 * 16 and absf(hero.position.x - before_x) < 0.1,
		"只按向右不能从酸面走上右岸")
	fire_input(Vector2.LEFT)
	await ticks(14)
	check(hero.inflated and hero.position.x > 26 * 16 and hero.is_on_floor(), "河豚从酸面水平炮冲登上同高岸沿")
	await change_form()
	await walk(32.3, 1, 20)
	check(game.current == "A3_09" and game.entry == "from_A3_08", "穿过真实裂口进入低顶酸廊")

func compare_gallery_jumps() -> void:
	if not check(game.current == "A3_09" and game.entry == "from_A3_08", "从河豚祭坛实走进入酸廊"):
		return
	await ticks(35)
	if hero.inflated:
		await change_form()
	await walk(4.15, 0, 8)
	await change_form()
	await ticks(150)
	# ANTI_CHEESE: 左龛现在是鲸歌三烛奖励，先到达也不能直接领橘。
	if not check(hero.in_wind and hero.position.y < 5 * 16 and hero.nearby_orange() == null, "未集齐鲸歌不能提前取得奖励"):
		return
	await change_form()
	await drop_through_gallery()
	await walk(7, 0, 4)
	await change_form()
	for i in 60:
		if hero.position.x >= 27.5 * 16:
			await change_form()
			break
		if hero.position.x >= 25.2 * 16:
			Input.action_press(&"wr_left")
			Input.action_press(&"wr_down")
			button(&"wr_shoot", true)
			button(&"wr_shoot", false)
			Input.action_release(&"wr_left")
			Input.action_release(&"wr_down")
		else:
			fire_input(Vector2.LEFT)
		for frame in 14:
			await physics_frame
			if hero.position.x >= 28.5 * 16:
				break
	await ticks(50)
	if not check(game.current == "A3_09" and hero.is_on_floor(), "浮渡到右岸"):
		return
	await walk(29.45, 0, 12)
	var candle: Area2D = game.room.by_kind.PurpleCandle[0]
	var gallery = candle.get_node("SongGallery")
	check(not gallery.illuminated, "点烛前只有石刻")
	await gallery_jump()
	if not check(hero.is_on_floor() and absf(hero.position.y - 160) < 1, "本体跃射登上右龛"):
		return
	await shoot(Vector2.DOWN)
	await ticks(40)
	check(candle.get_meta("lit", false) and gallery.layer.modulate.a > 0.99, "右龛点烛显现鲸歌长卷")
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(50)
	Input.action_release(&"wr_down")
	check(hero.is_on_floor() and hero.position.y > 14.9 * 16, "点烛后返回右岸")
	await walk(32.1)
	if not check(game.current == "A3_10" and game.entry == "from_A3_09", "从右岸进入喷泉"):
		return
	await walk(-0.1)
	if not check(game.current == "A3_09" and game.entry == "from_A3_10", "从喷泉返回酸廊右岸"):
		return
	await walk(27.5)
	await change_form()
	for frame in 540:
		if game.current != "A3_09" or hero.position.x < 7.8 * 16:
			break
		if frame % 14 == 0:
			fire_input(Vector2.RIGHT)
		await physics_frame
	if not check(game.current == "A3_09" and hero.position.x < 7.8 * 16 and acid_deaths == 1, "反向浮渡后避开左风井"):
		return
	await change_form()
	await walk(-0.1)
	if not check(game.current == "A3_08" and game.entry == "from_A3_09", "从酸廊回到祭坛东岸"):
		return
	await walk(32.1, 1, 35)
	if not check(game.current == "A3_09" and game.entry == "from_A3_08", "重新经过脆岩口"):
		return
	check(game.room.by_kind.PurpleCandle[0].get_node("SongGallery").illuminated, "回房保留长卷")

func gallery_jump() -> void:
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(105)

func cross_shallows_in_puffer() -> void:
	await float_across_acid(1)

func drop_through_gallery() -> void:
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(55)
	Input.action_release(&"wr_down")

func float_across_acid(expected_deaths: int) -> void:
	if hero.inflated:
		await change_form()
	await walk(7.0, 0, 4)
	if not hero.inflated:
		await change_form()
	var life: int = hero.half_hearts
	var floated := false
	var surface_shots := 0
	var last_shot: int = hero.mimic_shot_seq
	for i in 800:
		if game.current != "A3_09":
			break
		if i % 14 == 0:
			if hero.position.x >= 25.2 * 16:
				Input.action_press(&"wr_left")
				Input.action_press(&"wr_down")
				button(&"wr_shoot", true)
				button(&"wr_shoot", false)
				Input.action_release(&"wr_left")
				Input.action_release(&"wr_down")
			else:
				fire_input(Vector2.LEFT)
		await physics_frame
		if game.current == "A3_09" and hero.position.x > 7 * 16 and hero.position.x < 25 * 16:
			floated = floated or absf(hero.position.y - 15 * 16) < 6.0
			if hero.mimic_shot_seq > last_shot:
				surface_shots += 1
		last_shot = hero.mimic_shot_seq
	check(game.current == "A3_10" and game.entry == "from_A3_09" and hero.inflated and floated
		and surface_shots >= 2 and hero.half_hearts == life and acid_deaths == expected_deaths,
		"在酸面连续向后开炮，无伤浮渡东岸")

func ride_three_geysers() -> void:
	if hero.inflated:
		await change_form()
	await ticks(65)
	await walk(3.2)
	for x: float in [4.9, 6.9, 8.9, 10.9, 12.55]:
		await walk(x, 1, 24)
	var jets: Array = game.room.by_kind.Act3LungFan.filter(func(fan): return fan.geyser)
	if not check(jets.size() == 3 and hero.position.y < 5.1 * 16, "由西侧阶梯登顶，面前有三股水柱"):
		return
	var life: int = hero.half_hearts

	for i in jets.size():
		var jet: Area2D = jets[i]
		var top: float = jet.position.y - 0.5 * jet.get_meta("size").y
		if i > 0:
			# Recoil to the next column, deflate to brake, then drop into its mouth.
			for t in 150:
				if hero.position.x >= jet.position.x - 10.0:
					break
				if t % 15 == 0:
					fire_input(Vector2.LEFT)
				await physics_frame
			if not check(hero.position.x >= jet.position.x - 10.0, "反冲越过两柱间的酸面"):
				return
			await change_form()
			await walk(jet.position.x / 16 - 0.25, 0, 8, 45)
			for _t in 120:
				if hero.position.y >= top + 38.0:
					break
				await physics_frame
		var entry_y: float = hero.position.y
		await change_form()
		var rose := false
		for _t in 40:
			await physics_frame
			if hero.in_wind and entry_y - hero.position.y >= 12.0 and hero.velocity.y < 0:
				rose = true
				break
		if not check(rose and hero.half_hearts == life and jet.get_meta("wind_velocity") == Vector2(0, -10.5),
				"第 %d 股水柱托起河豚" % (i + 1)):
			return
	await change_form()
	await walk(30.7, 0, 0, 94)

	for _t in 180:
		if game.current != "A3_10":
			break
		await physics_frame
	await ticks(2)
	check(hero.half_hearts == life, "无伤落入右下真实出口")
	check(game.current == "A3_12" and game.entry == "from_A3_10", "从喷泉下井进入风廊")


func visit_balance() -> void:
	var life: int = hero.half_hearts
	if hero.inflated:
		await change_form()
	await ticks(60)
	await walk(3.5,0,8)
	await change_form()
	await ticks(140)
	if not check(game.current=="A3_07" and game.entry=="from_A3_10" and hero.is_on_floor(), "喷泉西侧升风井上到肋骨秤"):
		return
	await change_form()
	await ticks(5)
	await walk(2.5,0,7,50)
	await drop_through_membrane()
	await ticks(90)
	check(game.current=="A3_10" and game.entry=="from_A3_07" and hero.half_hearts==life, "左端双向瓣膜无伤返回喷泉西岸")

func return_from_wind() -> void:
	await ticks(72)
	if not check(game.current=="A3_12" and hero.is_on_floor(), "下井后站稳"):
		return
	var life: int = hero.half_hearts
	await change_form()
	for i in 240:
		if game.current!="A3_12":
			break
		await physics_frame
	await ticks(100)
	check(game.current=="A3_10" and game.entry=="from_A3_12" and hero.is_on_floor() and hero.half_hearts==life, "河豚沿井上浮回到喷泉东岸")
