## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"

const Tiled := preload("res://scripts/tiled_world_loader.gd")
const Sacrifice := preload("res://scripts/act3_mural_fx.gd")
const FOOTPRINTS := {
	"A3_01": Rect2i(-512, 576, 512, 288), "A3_03": Rect2i(-1024, 1152, 512, 288),
	"A3_04": Rect2i(-1024, 1440, 512, 288), "A3_05": Rect2i(-512, 1440, 512, 288),
	"A3_06": Rect2i(208, 1728, 512, 288), "A3_12": Rect2i(1280, 2304, 512, 288)
}
var acid_deaths := 0
var bottom_exit := false

func result_name() -> String:
	return "ACT3_EARLY_FLOW"

func route_sections() -> Array[Callable]:
	return [load_worker_rooms, try_acid_without_puffer, side_galleries, read_breath_and_descend,
		meet_spirit, rise_to_orange, open_east_lung, compare_gallery_jumps, cross_shallows_in_puffer,
		take_wind_branch, return_from_geyser_inlet, ride_four_geysers, return_from_fan_inlet, inspect_sacrifice]

func load_worker_rooms() -> void:
	# Before world integration, import only the unregistered TMJs through the
	# real Tiled loader. Production registrations always take precedence.
	var index := {"maps": []}
	for id: String in FOOTPRINTS:
		if not game.rooms.has(id):
			var rect: Rect2i = FOOTPRINTS[id]
			index.maps.append({"fileName": "03_第三幕_肺腔/%s.tmj" % id,
				"x": rect.position.x, "y": rect.position.y, "width": rect.size.x, "height": rect.size.y})
	if not index.maps.is_empty():
		var loader := Tiled.new()
		var dependencies := loader.read_dependencies(index, game.source_path)
		var staged := loader.assemble_rooms(index, dependencies)
		if not check(staged.size() == index.maps.size(), "测试分片必须完整加载实际 TMJ"):
			return
		game.rooms.merge(staged)
	for id: String in FOOTPRINTS:
		var level: Dictionary = game.rooms[id]
		check(Rect2i(level.worldX, level.worldY, level.pxWid, level.pxHei) == FOOTPRINTS[id], id + " 世界坐标及房型")
	hero.shrimp_unlocked = true # Arrives from the Act 2 shrimp quest.
	hero.observed.connect(_observe_health)

func _observe_health(event: String, details: Dictionary) -> void:
	if event == "player_damage" and details.get("cause") == "acid" and details.get("after") == 0:
		acid_deaths += 1

func try_acid_without_puffer() -> void:
	game.enter("A3_05", "from_A3_04")
	await ticks(12)
	await walk(4.5, 0, 2)
	var before_shots: int = hero.mimic_shot_seq
	var furthest: float = hero.position.x
	jump_input()
	Input.action_press(&"wr_right")
	for i in 100:
		if i == 12:
			fire_input(Vector2.LEFT)
		if game.current != "A3_05" or acid_deaths > 0:
			break
		furthest = maxf(furthest, hero.position.x)
		await physics_frame
	Input.action_release(&"wr_right")
	await ticks(12)
	# ANTI_CHEESE: start at the lip with shrimp already unlocked. Jump and fire
	# backwards in midair; the low roof and 22-tile acid surface defeat the attempt.
	check(not hero.puffer_unlocked and hero.mimic_shot_seq > before_shots and acid_deaths == 1
		and furthest > 5 * 16 and furthest < 27 * 16 and game.current != "A3_13",
		"本体跳跃叠加一次空中反冲，触酸死亡且未抵达东岸")

func jump_through_rock(edge: float) -> void:
	jump_input()
	await ticks(14)
	fire_input(Vector2.DOWN)
	await ticks(9)
	await walk(edge, 0, 40)

func side_galleries() -> void:
	game.enter("A3_01W", "from_A3_01")
	await ticks(45)
	await walk(18.5)
	# ANTI_CHEESE: 上方补给隔着脆岩，不能直接跃射穿进果龛。
	await jump_through_rock(20.5)
	if not check(hero.position.y > 14 * 16, "未破岩时留在主路"):
		return
	await walk(18.5)
	jump_input()
	await ticks(12)
	await shoot(Vector2.UP)
	await jump_through_rock(21)
	await walk(25.5)
	check(hero.nearby_orange() != null, "西廊上方破岩取补给")
	await walk(18.5)
	check(hero.is_on_floor() and hero.position.y > 14 * 16, "从原缺口回到西廊")

	game.enter("A3_03", "from_A3_03E")
	await ticks(45)
	await walk(32, 0, 35)
	if not check(game.current == "A3_03E" and game.entry == "from_A3_03", "从雾室下层进入东廊"):
		return
	await walk(18.2)
	for x in [21.0, 24.5, 27.5]:
		await walk(x, 1)
	await shoot(Vector2.UP)
	await jump_through_rock(25)
	if not check(hero.is_on_floor() and absf(hero.position.y - 80) < 1, "下廊经三级骨阶返回上廊"):
		return
	await walk(0, 0, 15, 480)
	check(game.current == "A3_03" and game.entry == "from_A3_03E_high", "东廊上层回到雾室高处")

func read_breath_and_descend() -> void:
	game.enter("A3_03", "from_A3_02")
	await ticks(45)
	await walk(21.5, 0, 45)
	await drop_through_gallery()
	await walk(27.5, 0, 45)
	await shoot(Vector2.DOWN)
	check(hero.nearby_orange() != null, "右侧支管可到达橘子")
	await walk(22.5, 2, 40)
	await walk(17.25, 1, 45)
	check(game.current == "A3_04", "橘子支路回到中央出口")
	game.enter("A3_03", "from_A3_02")
	await ticks(45)
	await follow_fog()
	game.enter("A3_03", "from_A3_02")
	await ticks(45)
	var wick: Area2D = game.room.by_kind.PurpleCandle[0]
	check(not wick.has_node("BreathRelief"), "未点烛不显示壁画")
	await walk(6.85, 0, 38)
	await walk(3.7, 0, 40)
	await walk(6.8, 0, 15)
	await shoot(Vector2.RIGHT)
	check(wick.get_meta("lit", false) and not wick.has_node("BreathRelief"), "左路虾炮点烛显画")
	await ticks(30)
	var veil = game.room.by_kind.Act3FogBreath[0]
	check(veil.cleared and veil.panel.modulate.a < 0.01, "点亮后整间房散雾")
	await walk(17.25, 0, 45)
	check(game.current == "A3_04", "壁画支路汇入下方出口")
	game.enter("A3_03", "from_A3_02")
	await ticks(45)
	check(game.room.by_kind.PurpleCandle[0].get_meta("lit",false), "重进房间仍显示已点亮的壁画")
	check(not game.room.by_kind.Act3FogBreath[0].panel.visible, "已点亮的房间没有黑雾")
	await descend_bridge()

func follow_fog() -> void:
	var fog: Node = game.room.by_kind.Act3FogBreath[0]
	check(not fog.is_wind_gust_active() and absf(fog.fog_reveal_radius_px() - 48.0) < 0.1,
		"入口视野为三格")
	var gusts := 0
	var wide := false
	var closed_again := false
	var was_on := false
	var first_gust := -1
	for _frame in 1000:
		await physics_frame
		var on: bool = fog.is_wind_gust_active()
		if on and not was_on:
			gusts += 1
			if first_gust < 0:
				first_gust = _frame
			else:
				check(abs(_frame - first_gust - 684) <= 1, "Fog cycle lasts 11.4 seconds at 60 Hz")
		check(fog.fog_reveal_radius_px() <= 128.01, "雾中视野不超过八格")
		if on and absf(fog.fog_reveal_radius_px() - 128.0) < 0.1:
			wide = true
		if wide and not on and fog.fog_reveal_radius_px() <= 48.01:
			closed_again = true
		was_on = on
	if not check(gusts == 2 and wide and closed_again, "雾幕先开后合，再次呼气"):
		return
	await descend_bridge()

func descend_bridge() -> void:
	await walk(15.5, 0, 12)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(36)
	Input.action_release(&"wr_down")
	await walk(12.75, 0, 40)
	await walk(17.25, 0, 45)
	check(game.current == "A3_04" and game.entry == "from_A3_03", "沿鲸肋岔路落入授能圆腔")

func meet_spirit() -> void:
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
	await walk(18.25, 0, 20)
	check(not hero.puffer_unlocked and shrine.can_offer(), "等待主动交互")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await ticks(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await ticks(4)
	check(hero.puffer_unlocked and game.checkpoint_room == "A3_04"
		and game.room.has_node("AbilityCeremonyFX"), "主动与河豚灵互动，授能并在悬台存档")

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
	await walk(6.25, 1, 8)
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
	await walk(10.85, 1, 30)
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
	jump_input()
	for _t in 30:
		await physics_frame
		if floori(hero.body_rect().get_center().y / 16.0) == 13:
			break
	await shoot(Vector2.RIGHT)
	var broken: Dictionary = game.broken_rocks.get("A3_04", {})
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
	for _i in 12:
		fire_input(Vector2.LEFT)
		await ticks(14)
		if game.current != "A3_04":
			break
	check(game.current == "A3_05" and game.entry == "from_A3_04", "穿过真实裂口进入低顶酸廊")

func compare_gallery_jumps() -> void:
	game.enter("A3_05", "from_A3_04")
	await ticks(35)
	if hero.inflated:
		await change_form()
	await walk(3.45, 0, 12)
	await gallery_jump()
	if not check(hero.nearby_orange() != null and hero.try_eat_orange(), "河马跃射登上左龛取橘"):
		return
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(40)
	Input.action_release(&"wr_down")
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
	if not check(game.current == "A3_05" and hero.is_on_floor(), "浮渡到右岸"):
		return
	await walk(28.5, 0, 12)
	await change_form()
	var candle: Area2D = game.room.by_kind.PurpleCandle[0]
	var gallery = candle.get_node("SongGallery")
	check(not gallery.illuminated, "点烛前只有石刻")
	await gallery_jump()
	if not check(hero.is_on_floor() and absf(hero.position.y - 160) < 1, "河豚跃射登上右龛"):
		return
	await shoot(Vector2.DOWN)
	await ticks(40)
	check(candle.get_meta("lit", false) and gallery.layer.modulate.a > 0.99, "右龛点烛显现鲸歌长卷")
	await change_form()
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(50)
	Input.action_release(&"wr_down")
	check(hero.is_on_floor() and hero.position.y > 14.9 * 16, "点烛后返回右岸")
	game.enter("A3_05", "from_A3_04")
	await ticks(35)
	check(game.room.by_kind.PurpleCandle[0].get_node("SongGallery").illuminated, "回房保留长卷")

func gallery_jump() -> void:
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(105)

func cross_shallows_in_puffer() -> void:
	await float_across_acid(1)

func float_across_acid(expected_deaths: int) -> void:
	if not hero.inflated:
		await change_form()
	var life: int = hero.half_hearts
	var floated := false
	var surface_shots := 0
	var last_shot: int = hero.mimic_shot_seq
	for i in 800:
		if game.current != "A3_05":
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
		if game.current == "A3_05" and hero.position.x > 7 * 16 and hero.position.x < 25 * 16:
			floated = floated or absf(hero.position.y - 15 * 16) < 6.0
			if hero.mimic_shot_seq > last_shot:
				surface_shots += 1
		last_shot = hero.mimic_shot_seq
	check(game.current == "A3_13" and game.entry == "from_A3_05" and hero.inflated and floated
		and surface_shots >= 2 and hero.half_hearts == life and acid_deaths == expected_deaths,
		"在酸面连续向后开炮，无伤浮渡东岸")

func _see_exit(id: String, spawn_id: String, direction: Vector2, _offset: Vector2) -> void:
	bottom_exit = id == "A3_07" and spawn_id == "from_A3_06" and direction == Vector2.DOWN

func challenge_wind_grate(core_owned: bool) -> void:
	# ANTI_CHEESE: press down and jump against the valve from the hall side.
	await walk(11.5, 0, 65)
	var life: int = hero.half_hearts
	await drop_through_gallery()
	await ticks(45)
	check(game.saved_unlocked_channels.has("A3_08:perm_lung_core_a") == core_owned
		and game.current == "A3_13" and hero.is_on_floor() and hero.half_hearts == life
		and absf(hero.position.x / 16 - 11.5) < 0.5 and absf(hero.position.y / 16 - 14) < 0.25,
		"the receiving valve supports the player and only opens from below")

func take_wind_branch() -> void:
	if hero.inflated and hero.position.y > 10 * 16:
		for _frame in 120:
			if hero.position.y < 8.8 * 16:
				break
			await physics_frame
	if hero.inflated:
		await change_form()
	await walk(17.0, 0, 2, 650)
	await drop_through_gallery()
	await challenge_wind_grate(false)
	if failures:
		return
	await walk(17.0, 0, 12)
	await drop_through_gallery()
	for _frame in 120:
		if game.current == "A3_06":
			break
		await physics_frame
	check(game.current == "A3_06" and game.entry == "from_A3_13", "穿过下层风叶井，落在喷水阶梯脚下")

func return_from_geyser_inlet() -> void:
	await walk(3.8, 0, 25)
	await change_form()
	for _frame in 360:
		if game.current == "A3_13" and hero.position.y < 13.8 * 16:
			break
		await physics_frame
	if not check(game.current == "A3_13" and game.entry == "from_A3_06"
			and absf(hero.position.x / 16 - 17) < 2, "喷水房入口能沿同一口井返厅"):
		return
	await change_form()
	await ticks(45)
	await drop_through_gallery()
	check(game.current == "A3_06" and game.entry == "from_A3_13", "从总厅原井重入喷水房")

func return_from_fan_inlet() -> void:
	await walk(29.5, 0, 15)
	await change_form()
	for _frame in 300:
		if game.current == "A3_06":
			break
		await physics_frame
	if not check(game.current == "A3_06" and game.entry == "from_A3_07"
			and absf(hero.position.x / 16 - 27.5) < 2, "从四风扇的顶井返回第四股水柱"):
		return
	await change_form()
	await walk(27.5, 0, 70)
	check(game.current == "A3_07" and game.entry == "from_A3_06", "从第四股水柱原井落回四风扇")

func drop_through_gallery() -> void:
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(55)
	Input.action_release(&"wr_down")

func ride_four_geysers() -> void:
	if hero.inflated:
		await change_form()
	await ticks(65)
	await walk(3.2)
	for x: float in [4.9, 6.9, 8.9, 10.9, 12.55]:
		await walk(x, 1, 24)
	var jets: Array = game.room.by_kind.Act3LungFan
	if not check(jets.size() == 4 and hero.position.y < 5.1 * 16, "由西侧阶梯登顶，面前有四股水柱"):
		return
	var life: int = hero.half_hearts
	game.room.travel.connect(_see_exit)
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
			if not check(hero.position.x >= jet.position.x - 10.0, "反冲越过两柱间的刺床"):
				return
			await change_form()
			await walk(jet.position.x / 16 - 0.25, 0, 8, 45)
			for _t in 120:
				if hero.position.y >= top + 38.0:
					break
				await physics_frame
			if i == jets.size() - 1 and hero.position.x > 29.1 * 16:
				await walk(28.7, 0, 8, 30)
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
	await walk(27.4, 0, 0, 45)
	for _t in 180:
		if bottom_exit:
			break
		await physics_frame
	await ticks(2)
	check(bottom_exit and hero.half_hearts == life, "无伤落入右下真实出口")
	if game.rooms.has("A3_07"):
		check(game.current == "A3_07" and game.entry == "from_A3_06", "接续房已注册，实际进入下一屏")

func inspect_sacrifice() -> void:
	game.enter("A3_12", "from_A3_11")
	await ticks(10)
	var mural: Node2D = game.room.by_kind.DecorProp[0]
	if not check(mural is Sacrifice and mural.is_visible_in_tree() and mural.pixel_scale >= 1,
			"祭厅实例化程序化壁画"):
		return
	var fruit: Area2D = game.room.by_kind.SpecialOrange[0]
	check(fruit.get_meta("fields").orange_id == "lung_special_18_sacrifice"
		and not game.saved_special_oranges.has("18"), "供果编号独立且未拾取")
	await climb_mural_sill()
	await walk(18)
	check(game.saved_special_oranges.has("18") and fruit.collision_layer == 0,
		"从西入口走过祭画，拾取第十八号奇异橘")

func climb_mural_sill() -> void:
	await walk(5.5, 0, 8)
	await walk(9, 1, 22)
