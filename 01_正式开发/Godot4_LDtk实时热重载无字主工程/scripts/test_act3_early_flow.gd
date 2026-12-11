## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"

const Tiled := preload("res://scripts/tiled_world_loader.gd")
const Sacrifice := preload("res://scripts/act3_mural_fx.gd")
const FOOTPRINTS := {
	"A3_01": Rect2i(-512, 576, 512, 288), "A3_03": Rect2i(-512, 1152, 1024, 288),
	"A3_04": Rect2i(-512, 1440, 512, 288), "A3_05": Rect2i(0, 1440, 512, 288),
	"A3_06": Rect2i(512, 1440, 512, 576), "A3_12": Rect2i(2560, 3168, 512, 288)
}
var acid_deaths := 0
var bottom_exit := false

func result_name() -> String:
	return "ACT3_EARLY_FLOW"

func route_sections() -> Array[Callable]:
	return [load_worker_rooms, try_acid_without_puffer, read_breath_and_descend,
		meet_spirit, rise_to_orange, open_east_lung, cross_shallows_in_puffer,
		ride_four_geysers, inspect_sacrifice]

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
		and furthest > 5 * 16 and furthest < 27 * 16 and game.current != "A3_06",
		"本体跳跃叠加一次空中反冲，触酸死亡且未抵达东岸")

func read_breath_and_descend() -> void:
	game.enter("A3_03", "from_A3_02")
	var fog: Node = game.room.by_kind.Act3FogBreath[0]
	check(not fog.is_wind_gust_active() and absf(fog.fog_reveal_radius_px() - 28.0) < 0.1,
		"入口只能看清身边不到两格")
	var gusts := 0
	var wide := false
	var closed_again := false
	var was_on := false
	for _frame in 345:
		await physics_frame
		var on: bool = fog.is_wind_gust_active()
		if on and not was_on:
			gusts += 1
		if on and fog.fog_reveal_radius_px() > 240.0:
			wide = true
		if wide and not on and fog.fog_reveal_radius_px() <= 32.0:
			closed_again = true
		was_on = on
	if not check(gusts == 2 and wide and closed_again, "雾幕先开后合，再次呼气"):
		return
	await walk(47.45, 0, 38)
	await walk(13.3, 0, 20, 400)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(36)
	Input.action_release(&"wr_down")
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
	check(hero.puffer_unlocked and game.checkpoint_room == "A3_04"
		and game.room.has_node("AbilityCeremonyFX"), "接触河豚灵，授能并在悬台存档")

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
	await walk(6.25, 0, 8)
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
	await walk(18.7, 0, 18)
	await walk(24.0, 1, 32)
	if not check(hero.is_on_floor() and hero.position.x > 22.5 * 16, "跳到裂岩前的干岸"):
		return
	await change_form()
	await shoot(Vector2.RIGHT)
	jump_input()
	for _t in 30:
		await physics_frame
		if floori(hero.body_rect().get_center().y / 16.0) == 13:
			break
	await shoot(Vector2.RIGHT)
	var broken: Dictionary = game.broken_rocks.A3_04
	if not check(hero.inflated and broken.has(Vector2i(26, 14)) and broken.has(Vector2i(26, 13)),
			"河豚虾炮击穿东口上下两块脆岩"):
		return
	for _i in 12:
		fire_input(Vector2.LEFT)
		await ticks(14)
		if game.current != "A3_04":
			break
	check(game.current == "A3_05" and game.entry == "from_A3_04", "穿过真实裂口进入低顶酸廊")

func cross_shallows_in_puffer() -> void:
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
	check(game.current == "A3_06" and game.entry == "from_A3_05" and hero.inflated and floated
		and surface_shots >= 2 and hero.half_hearts == life and acid_deaths == 1,
		"在酸面连续向后开炮，无伤浮渡东岸")

func _see_exit(id: String, spawn_id: String, direction: Vector2, _offset: Vector2) -> void:
	bottom_exit = id == "A3_07" and spawn_id == "from_A3_06" and direction == Vector2.DOWN

func ride_four_geysers() -> void:
	await change_form()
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
	await walk(18)
	check(game.saved_special_oranges.has("18") and fruit.collision_layer == 0,
		"从西入口走过祭画，拾取第十八号奇异橘")
