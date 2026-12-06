extends SceneTree
## Formal-world checks using authored entrances and real player inputs.
const MAIN := preload("res://scenes/main.tscn")
const AERO := preload("res://scripts/frutiger_aero_fx.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const OPENING := Vector2i(20, 1)
const TIERS := [1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3]
const LINKS := [
	["A1_S1", "FA_01"],
	["FA_01", "A1_S1", "FA_02", "FA_04", "FA_06"],
	["FA_02", "FA_01", "FA_03", "FA_07"],
	["FA_03", "FA_02"],
	["FA_04", "FA_01", "FA_05"],
	["FA_05", "FA_04", "FA_06", "FA_08"],
	["FA_06", "FA_01", "FA_05", "FA_07", "FA_09"],
	["FA_07", "FA_02", "FA_06", "FA_10"],
	["FA_08", "FA_05", "FA_09", "FA_11"],
	["FA_09", "FA_06", "FA_08", "FA_10", "FA_12"],
	["FA_10", "FA_07", "FA_09"],
	["FA_11", "FA_08", "FA_12"],
	["FA_12", "FA_09", "FA_11"],
]
const DIRECTIONS := {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}

var game
var hero
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("FRUTIGER_AERO_FAIL ", message)
	return ok

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func action(key: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = key
	event.pressed = pressed
	Input.parse_input_event(event)

func walk(to_x: float, limit := 180) -> void:
	var start: String = game.current
	var direction := signf(to_x - hero.position.x)
	if direction == 0.0:
		return
	var key := &"wr_right" if direction > 0 else &"wr_left"
	Input.action_press(key)
	for i in limit:
		await physics_frame
		if game.current != start or direction * (hero.position.x - to_x) >= 0.0:
			break
	Input.action_release(key)
	await ticks(2)

func jump(after := 2) -> void:
	action(&"wr_jump", true)
	await ticks(after)
	action(&"wr_jump", false)

func shoot(direction: StringName, after: int) -> void:
	Input.action_press(direction)
	action(&"wr_shoot", true)
	await ticks(2)
	Input.action_release(direction)
	action(&"wr_shoot", false)
	await ticks(after)

func entrance_round_trip() -> void:
	game.enter("A1_S1", "from_west")
	await ticks(6)
	check(game.room.grid.terrain.get_cell_source_id(OPENING) != -1, "鲸背裂口初次访问有脆岩封顶")
	await walk(285)
	# Start from a late-game visit, then use the same controls as a player.
	hero.shrimp_unlocked = true
	await shoot(&"wr_down", 24)
	await shoot(&"wr_down", 0)
	await walk(327, 28)
	await ticks(55)
	check(absf(hero.position.y - 96.0) < 1.0, "借硬地和空中反冲到达上方石台")
	await jump(8)
	await shoot(&"wr_up", 50)
	check(game.broken_rocks.A1_S1.has(OPENING), "跳起向上开炮打碎裂口")
	await jump(9)
	await ticks(29)
	check(game.current == "A1_S1", "普通跳够不到已打开的鲸背裂口")
	await ticks(18)
	await jump(9)
	await shoot(&"wr_down", 22)
	if not check(game.current == "FA_01", "空中反冲穿过接缝进入鲸背"):
		return
	await ticks(28)
	check(hero.is_on_floor() and absf(hero.position.y - 256.0) < 0.1,
		"鲸背侧玻璃台承接入场")
	check_theme(1)
	await walk(360, 26)
	await ticks(32)
	if check(game.current == "A1_S1", "可从玻璃台旁落回 A1_S1"):
		await walk(327)
		await ticks(55)
		check(hero.position.y >= 95.0 and hero.half_hearts == hero.health_limit, "回到上方石台，往返无伤")

func trunk_loop() -> void:
	game.enter("FA_01", "start")
	await ticks(6)
	await walk(271)
	await ticks(65)
	if not check(game.current == "FA_06" and hero.is_on_floor(), "连续晶泡登上树干枢纽"):
		return
	await walk(325)
	await ticks(50)
	check(game.current == "FA_01", "树干枢纽的落口返回破晓厅")

func check_theme(tier: int) -> void:
	var room = game.room
	var name_: String = game.current
	check(room.settings.visual_theme == AERO.THEME and room.settings.aero_tier == tier and room.settings.act == 0,
		name_ + " 主题、远景层与幕编号")
	check(room.settings.shader_id == 8 and room.settings.camera_mode == "lock" and room.settings.bgm_track == "act6_escape",
		name_ + " 锁屏和房间配乐设置")
	var sky := room.get_node_or_null("FrutigerAero/DaylightPanorama") as Sprite2D
	check(sky != null and sky.texture != null and sky.texture.resource_path == AERO.SKY_PATHS[tier - 1] and sky.texture.get_width() > 0,
		name_ + " 对应远景可用")
	check(room.grid.terrain.material is ShaderMaterial and
		room.grid.terrain.material.get_shader_parameter("terrain_cells") is ImageTexture,
		name_ + " 挂载亮面地形")
	for plank in room.grid.get_children().filter(func(node): return node.is_in_group("one_way")):
		var rail := plank.get_node("OneWayPlank").material as ShaderMaterial
		check(rail != null and rail.get_shader_parameter("glass_plank"),
			name_ + " 单向台挂载玻璃材质")
	check(room.grid._cavern_core == null and room.backdrop == null and room.cavern_decor == null and
		room.atmosphere == null and room.dark_canvas == null, name_ + " 永昼环境隔离")
	check(game.crt_mat.get_shader_parameter("aero_daylight") == true, name_ + " 玻璃光晕后处理")

func bubble_cycle() -> void:
	game.enter("FA_02", "from_FA_01")
	await ticks(6)
	var floor_y: float = hero.position.y
	var ordinary_peak := floor_y
	await jump()
	for i in 55:
		await physics_frame
		ordinary_peak = minf(ordinary_peak, hero.position.y)
	var bubble = game.room.by_kind.AeroBubble[0]
	check(absf(bubble.respawn_seconds - 2.2) < 0.001 and absf(bubble.bounce_boost - 1.22) < 0.001, "可选字段默认值")
	# Fire into empty space at the apex, then descend onto the bubble.
	await walk(118)
	await jump(18)
	await shoot(&"wr_down", 7)
	check(not hero.air_shot_ready, "落到晶泡前已用完空中反冲")
	await walk(142, 24)
	for i in 75:
		if bubble.pop_count > 0:
			break
		await physics_frame
	if not check(bubble.pop_count == 1 and bubble.burst_left > 0 and bubble.respawn_left > 0,
		"触碰晶泡，开始爆裂与重生计时"):
		return
	var boost_speed: float = float(hero.cfg.movement.jump_speed) * hero.tile * bubble.bounce_boost
	check(hero.velocity.y <= -boost_speed + 13.0 and hero.air_shot_ready, "晶泡弹速和反冲刷新")
	var peak: float = hero.position.y
	for i in 60:
		await physics_frame
		peak = minf(peak, hero.position.y)
	check(peak < ordinary_peak - 14.0 and peak < floor_y - 60.0, "晶泡弹跳明显高于普通跳")
	check(bubble.respawn_left > 0.0 and bubble.pop_count == 1, "限时内没有重复触发")
	await walk(98)
	await ticks(125)
	check(bubble.respawn_left == 0.0 and bubble.inflate_left == 0.0 and bubble.armed, "晶泡重新膨胀并可用")
	await walk(142, 45)
	check(bubble.pop_count == 2, "重生后再次弹跳")

func terrain_at(level: Dictionary, world_tile: Vector2i) -> int:
	var origin := Vector2i(int(level.worldX), int(level.worldY))
	var cell := (world_tile - origin) / 16
	for layer in level.layerInstances:
		if layer.__identifier == "Terrain":
			return layer.intGridCsv[cell.y * int(layer.__cWid) + cell.x]
	return -1

func check_room_seams(row: Array) -> void:
	var id: String = row[0]
	game.enter(id)
	var level: Dictionary = game.room.level
	var origin := Vector2i(int(level.worldX), int(level.worldY))
	var visited := []
	for door in game.room.by_kind.ExitDoor:
		var fields: Dictionary = door.get_meta("fields")
		var target: String = fields.target_room
		if not target.begins_with("FA_") and id == "A1_S1":
			continue
		if not check(game.rooms.has(target), id + " 出口目的房存在"):
			continue
		visited.append(target)
		var dest: Dictionary = game.rooms[target]
		var direction: Vector2i = DIRECTIONS[fields.direction]
		var size: Vector2 = door.get_meta("size")
		var corner := origin + Vector2i(door.position - size * 0.5)
		var aperture := int(size.x if direction.y != 0 else size.y) / 16
		var tangent := Vector2i.RIGHT if direction.y != 0 else Vector2i.DOWN
		if not check(aperture >= 3, id + " → " + target + " 接缝净空至少三格"):
			continue
		for step in aperture:
			var near := corner + tangent * step
			var far := near + direction * 16
			var bounds := Rect2i(int(dest.worldX), int(dest.worldY), int(dest.pxWid), int(dest.pxHei))
			check(bounds.has_point(far) and terrain_at(level, near) == 0 and terrain_at(dest, far) == 0,
				id + " → " + target + " 共边开口相对")
		var found := false
		for layer in dest.layerInstances:
			for entity in layer.get("entityInstances", []):
				if entity.__identifier == "Spawn":
					var f := preload("res://scripts/world_room_format.gd").fields(entity.fieldInstances)
					found = found or f.spawn_id == fields.target_spawn
		check(found, id + " → " + target + " 落点存在")
	visited.sort()
	check(visited == row.slice(1), id + " 拓扑与登记一致")

func branch_rooms() -> void:
	for row in LINKS:
		if not check(game.rooms.has(row[0]), row[0] + " 已加载到正式世界"):
			return
	for i in LINKS.size():
		check_room_seams(LINKS[i])
		if i > 0:
			await ticks(2)
			check_theme(TIERS[i - 1])
	game.enter("FA_09", "from_FA_08")
	game.enter("FA_12", "from_FA_09", false, Vector2.UP)
	check(absf(hero.position.x - 192.0) < 1.0, "上行从西侧玻璃台入圣殿")
	await ticks(40)
	check(game.current == "FA_12" and hero.is_on_floor(), "上行平台承接后不能原竖孔掉返")
	game.enter("FA_09", "from_FA_12", false, Vector2.DOWN)
	check(absf(hero.position.x - 384.0) < 1.0, "圣殿回程进入东侧独立落口")

func puzzle_routes() -> void:
	game.enter("FA_05", "from_FA_06")
	await ticks(6)
	await walk(382)
	await ticks(6)
	check(game.room.toggle_phases.get("fa_pool") == 1 and not game.room.by_kind.ToggleBlock[0].is_solid,
		"泳池相位切换为另一组玻璃块")

	game.enter("FA_06", "from_FA_05")
	await ticks(5)
	await walk(137)
	await jump()
	await walk(185)
	await ticks(42)
	await walk(271)
	await ticks(45)
	check(game.room.channels.has("fa_trunk"), "推箱压板并踩另一块，开启树干中门")

	game.enter("FA_07", "from_FA_06")
	await ticks(5)
	await walk(265)
	await ticks(42)
	check(game.room.channels.has("fa_echo") and not game.room.by_kind.EchoMimic[0].in_sight(),
		"玩家和遮挡中的替身同时踩板")

	game.enter("FA_09", "from_FA_12")
	await ticks(60)
	await walk(357)
	await jump()
	await walk(320)
	await ticks(45)
	check(game.room.channels.has("fa_gaze"), "锁屏下停步面向凝视眼，打开白瓷门")

	game.enter("FA_10", "start")
	await ticks(6)
	await walk(174)
	await jump()
	await ticks(70)
	check(game.room.toggle_phases.get("fa_prism") == 1, "借晶泡够到彩虹塔的高位相位钮")
	await walk(375)
	await ticks(20)
	await shoot(&"wr_down", 60)
	check(game.current == "FA_07" and game.broken_rocks.FA_10.has(Vector2i(23, 14)),
		"切相后破开晶岩井盖，落回视窗迷廊")

	game.enter("FA_12", "start")
	await ticks(7)
	await jump()
	await walk(167)
	await ticks(35)
	await jump()
	await walk(193)
	await ticks(42)
	check(game.room.pending_keys().has("fa_crown_key"), "攀上晶冠台获得宝箱奖励")
	await walk(325, 135)
	await ticks(70)
	check(game.room.by_kind.KeyDoor[0].unlocked, "宝箱钥匙开启直落闸")
	await walk(386, 35)
	await ticks(45)
	check(game.current == "FA_09" and hero.position.x > 352.0 and hero.is_on_floor(),
		"直落捷径返回白瓷廊且安全落地")

func deep_sea_restored() -> void:
	game.enter("A1_01", "start")
	await ticks(4)
	var room = game.room
	check(room.settings.visual_theme.is_empty() and room.aero_fx == null, "返回口腔时恢复默认主题")
	check(room.grid.terrain.material == null and room.grid._cavern_core != null, "恢复原版瓦片和深海岩芯")
	check(room.backdrop != null and room.backdrop.has_node("Far") and room.cavern_decor != null and room.atmosphere != null, "恢复视差和洞腔氛围")
	check(game.crt_mat.get_shader_parameter("aero_daylight") == false and
		game.crt_mat.get_shader_parameter("intensity") == 0.35 and game.picture.material != null and game.picture.material.shader == game.SHADERS[0],
		"恢复深海后处理及原 CRT 强度")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(6)
	if check(game.rooms.has_all(["A1_S1", "FA_01", "FA_02", "FA_12"]), "正式世界读入鲸背分支"):
		await entrance_round_trip()
		await trunk_loop()
		await bubble_cycle()
		await branch_rooms()
		await puzzle_routes()
		await deep_sea_restored()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	# The audio thread also needs real time when this probe runs with --fixed-fps.
	var audio_drain := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < audio_drain:
		await process_frame
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orphans
	check(orphan_delta == 0, "orphan_delta = %s" % orphan_delta)
	if failures == 0:
		print("FRUTIGER_AERO_BRANCH_PASS orphan_delta=0")
	quit(0 if failures == 0 else 1)
