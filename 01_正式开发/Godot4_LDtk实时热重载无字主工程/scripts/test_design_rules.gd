extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const WIDTH := 14
const FLOOR_ROW := 16
const LEFT_EDGE := 3
const RIGHT_EDGE := LEFT_EDGE + 7
var game
var hero
var tile: float
var failures := 0
var shots: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("DESIGN_RULES_FAIL ", message)

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	check(game.rooms.has("A1_01"), "正式世界缺少 A1_01")
	if game.rooms.has("A1_01"):
		game.enter("A1_01")
		tile = float(hero.cfg.tile_px)
		check(tile == 16 and Engine.physics_ticks_per_second == int(hero.cfg.simulation_hz), "物理标定单位")
		check(camera_and_crt(), "相机与 CRT 测试执行完毕")
		check(await formal_props(), "正式房道具与假墙测试执行完毕")
		hero.shrimp_unlocked = true
		hero.shot_fired.connect(record_shot)
		check(await physics_rules(), "跳跃实测执行完毕")
		check(await mechanism_feedback(), "机关反馈与重建测试执行完毕")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.18, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "销毁后孤儿节点数应回到基线")
	if failures == 0:
		print("DESIGN_RULES_ALL_PASS")
	quit(0 if failures == 0 else 1)

func camera_and_crt() -> bool:
	var room = game.room
	var camera: Camera2D = game.camera
	var size := Vector2(room.level.pxWid, room.level.pxHei)
	check(game.current == "A1_01" and room.settings.camera_mode == "lock", "正式样板房锁镜")
	hero.position = Vector2(80, 96)
	game._update_camera()
	check(camera.position == size / 2 and not camera.position_smoothing_enabled, "锁镜居中")
	room.settings.camera_mode = "auto"
	check(game.effective_camera_mode() == "lock", "auto 单屏")
	game.cycle_zoom()
	check(game.effective_camera_mode() == "follow", "auto 超过一屏")
	room.settings.camera_mode = "snap"
	var screen := (Vector2(game.source.size) / camera.zoom).round()
	hero.position = screen
	game._update_camera()
	check(camera.position == Vector2(size.x - screen.x / 2, screen.y / 2), "snap 横向切屏，脚底压线仍在上屏")
	hero.position.y += 1
	game._update_camera()
	check(camera.position.y == size.y - screen.y / 2 and not camera.position_smoothing_enabled, "snap 越线一像素切往下屏")
	room.settings.camera_mode = "follow"
	game._update_camera()
	check(camera.position == hero.position and camera.position_smoothing_enabled, "follow 平滑跟随")
	var start: int = game.crt_index
	var intensities := {}
	for step in range(1, 4):
		game.cycle_crt_mode()
		var index := (start + step) % 3
		var intensity: float = game.crt_mat.get_shader_parameter("intensity")
		check(game.crt_index == index and is_equal_approx(intensity, game.CRT_PRESETS[index]), "CRT 档位 %d" % index)
		intensities[intensity] = true
	return intensities.size() == 3

func glow_of(entity: Node) -> Sprite2D:
	var glow := entity.get_node_or_null("Glow") as Sprite2D
	check(glow != null and glow.texture is ImageTexture and glow.material is CanvasItemMaterial
		and glow.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, entity.name + " 程序化加色光晕")
	return glow

func formal_props() -> bool:
	var room = game.room
	var fruit: Area2D = room.by_kind.Orange[0]
	var orange_glow := glow_of(fruit)
	var altar_glow := glow_of(room.by_kind.Altar[0])
	if orange_glow == null or altar_glow == null:
		return false
	check(orange_glow.texture == altar_glow.texture and orange_glow.material == altar_glow.material, "房间内共用纹理与材质")
	var before := altar_glow.modulate.a
	await create_timer(0.12).timeout
	check(not is_equal_approx(before, altar_glow.modulate.a), "祭坛光晕呼吸")
	hero._set_health(2)
	hero.position = fruit.position + Vector2.DOWN * tile / 2
	for i in 3:
		await physics_frame
	check(hero.try_eat_orange(), "靠近后主动吃橘子")
	check(game.collected.has(fruit.get_meta("fields").orange_id) and not orange_glow.is_visible_in_tree(), "拾取橘子同步熄光")
	hero.set_physics_process(false)
	var walls: TileMapLayer = room.grid.fake_walls
	if walls == null or room.grid.fake_cells.is_empty():
		return false
	var cell: Vector2i = room.grid.fake_cells.keys()[0]
	# 在固定渲染步长采样两条过渡曲线，避免依赖无头渲染帧率。
	hero.position = walls.to_global(walls.map_to_local(cell)) + Vector2.DOWN * tile / 2
	walls.modulate.a = 1.0
	room._process(1.0 / 60)
	check(walls.modulate.a < 1 and walls.modulate.a > 0.25, "假墙靠近时首帧部分淡出")
	for i in 60:
		room._process(1.0 / 60)
	check(absf(walls.modulate.a - 0.25) < 0.005, "假墙淡至半透明")
	hero.position = Vector2(-200, -200)
	var faded := walls.modulate.a
	room._process(1.0 / 60)
	check(walls.modulate.a > faded and walls.modulate.a < 1, "假墙离开时首帧部分恢复")
	for i in 60:
		room._process(1.0 / 60)
	return walls.modulate.a > 0.995

# 只在内存构建标尺房，地形经过与正式房相同的 Grid.configure 和碰撞合并。
func enter_fixture(ground: int, shaft := false) -> void:
	var cells := PackedInt32Array()
	cells.resize(WIDTH * (FLOOR_ROW + 1))
	for x in WIDTH:
		cells[FLOOR_ROW * WIDTH + x] = ground
	if shaft:
		for y in FLOOR_ROW:
			cells[y * WIDTH + LEFT_EDGE - 1] = 3
			if y >= FLOOR_ROW - 9:
				cells[y * WIDTH + RIGHT_EDGE] = 3
	game.rooms["Fixture"] = {
		"identifier": "Fixture",
		"pxWid": WIDTH * tile, "pxHei": (FLOOR_ROW + 1) * tile,
		"fieldInstances": game.rooms.A1_01.fieldInstances,
		"layerInstances": [{"__identifier": "Terrain", "__cWid": WIDTH, "intGridCsv": cells}]
	}
	game.enter("Fixture")
	var x := LEFT_EDGE + 0.6 if shaft else WIDTH * 0.5
	hero.position = Vector2(x, FLOOR_ROW) * tile
	for i in 4:
		await physics_frame
	check(hero.is_on_floor(), "实测起点接地")
	shots.clear()

func action(name_: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = name_
	event.pressed = pressed
	hero.handle_action(event)

func shoot(side := 0) -> void:
	var horizontal := "wr_left" if side < 0 else "wr_right"
	Input.action_press("wr_down")
	if side != 0:
		Input.action_press(horizontal)
	action("wr_shoot", true)
	action("wr_shoot", false)
	Input.action_release("wr_down")
	if side != 0:
		Input.action_release(horizontal)

func record_shot(_aim: Vector2, target: Object, granted: bool) -> void:
	shots.append({"hit": target, "granted": granted})

# 在首段上升的顶点补射，记录真实脚底位移直到落地。
func measure_height(ground_shot: bool, boost: bool, shaft := false) -> float:
	var start: float = hero.position.y
	var peak := 0.0
	var boosted := false
	var cd := int(hero.cfg.shrimp.cooldown_frames)
	var step_gravity := float(hero.cfg.movement.gravity) * tile / float(hero.cfg.simulation_hz)
	if ground_shot:
		shoot()
	else:
		action("wr_jump", true)
	for frame in range(int(hero.cfg.simulation_hz) * 3):
		await physics_frame
		peak = maxf(peak, (start - hero.position.y) / tile)
		if boost and not boosted and peak > 1 and hero.velocity.y >= -step_gravity:
			if shaft:
				Input.action_release("wr_right")
			shoot()
			if shaft:
				Input.action_press("wr_right")
			boosted = true
		elif shaft and frame == cd + 1:
			shoot(-1)
			Input.action_press("wr_right")
		elif shaft and boosted and frame % cd == 0 and hero.position.x >= (RIGHT_EDGE - 1.5) * tile:
			shoot(1)
			Input.action_press("wr_right")
		if frame > 2 and hero.is_on_floor():
			break
	Input.action_release("wr_right")
	check(hero.is_on_floor() and (not boost or boosted), "在时限内完成起跳、指定补射与落地")
	return peak

func physics_rules() -> bool:
	await enter_fixture(1)
	var normal := await measure_height(false, false)
	check(normal >= 2 and normal < 3.5 and shots.is_empty(), "L0 普通跳")
	await enter_fixture(1)
	var air := await measure_height(false, true)
	check(air >= 5 and air < 6.5 and shots.size() == 1 and shots[0].hit == null and shots[0].granted, "L1 空中虾炮")
	await enter_fixture(1)
	var hard := await measure_height(true, true)
	check(hard >= 7 and shots.size() == 2 and shots[0].hit != null and shots[0].hit.is_in_group("hard_bone")
		and shots[0].granted and shots[1].hit == null and shots[1].granted, "L2 硬骨反冲接空中虾")
	await enter_fixture(3)
	var soft := await measure_height(true, false)
	check(soft < 0.1 and shots.size() == 1 and shots[0].hit != null and shots[0].hit.is_in_group("soft_flesh")
		and not shots[0].granted, "柔肉吸收打地反冲")
	await enter_fixture(1, true)
	var shaft := await measure_height(true, true, true)
	var side_hits := {}
	var air_boost := false
	for shot in shots:
		if shot.hit == null:
			air_boost = air_boost or shot.granted
		elif shot.hit.is_in_group("soft_flesh"):
			check(not shot.granted, "柔肉井壁吸收斜射")
			side_hits[shot.hit.get_instance_id()] = true
	check(side_hits.size() == 2 and air_boost and shaft >= 7 and shaft < 9, "七格井双侧实际命中，无法登上九格台")
	print("JUMP_TILES L0=%.2f L1=%.2f L2=%.2f soft=%.2f shaft=%.2f" % [normal, air, hard, soft, shaft])
	return true

func add_prop(kind: String, id: String, at: Vector2, fields: Dictionary) -> Node2D:
	game.room.make_entity({"__identifier": kind, "iid": id, "px": [at.x, at.y],
		"__pivot": [0.5, 0.5], "fieldInstances": Tiled.field_instances(fields)}, Vector2.ZERO)
	return game.room.entities[id]

func mechanism_feedback() -> bool:
	await enter_fixture(1)
	var room = game.room
	var candle := add_prop("PurpleCandle", "wick", Vector2(30, 32), {"channel": "test_1"})
	var second := add_prop("PurpleCandle", "wick2", Vector2(60, 32), {"channel": "test_1"})
	var gate := add_prop("Gate", "gate", Vector2(90, 32), {"channel": "test_1", "requires_plates": 0})
	var plate := add_prop("Plate", "pad", Vector2(32, FLOOR_ROW * tile - 4), {"channel": "test_2", "linked_gate": null})
	var salt := add_prop("Salt", "salt", Vector2(48, 96), {"channel": "test_3"})
	var anchor := add_prop("HeavyAnchor", "anchor", Vector2(80, 96), {"channel": "test_4", "is_final": false})
	for entity in [candle, second, plate, salt, anchor]:
		if glow_of(entity) == null:
			return false
	var plate_glow := glow_of(plate)
	var idle := plate_glow.self_modulate.a
	hero.position.x = plate.position.x
	for i in 4:
		await physics_frame
	check(plate.get_meta("down", false) and plate_glow.self_modulate.a > idle, "踩板青绿光亮起")
	hero.position.x += 3 * tile
	for i in 4:
		await physics_frame
	check(not plate.get_meta("down", false) and is_equal_approx(plate_glow.self_modulate.a, idle), "离板恢复微光")
	var glow := glow_of(candle)
	var unlit := glow.self_modulate.a
	room.on_shot(candle, candle.position)
	room.on_shot(candle, candle.position)
	room.update_gates()
	check(gate.visible and glow.self_modulate.a > unlit and candle.find_children("*", "CPUParticles2D", false, false).size() == 1, "首次点烛爆发，双烛门保持关闭")
	var embers := candle.find_children("*", "CPUParticles2D", false, false)
	if embers.size() != 1:
		return false
	var ember_id: int = embers[0].get_instance_id()
	await create_timer(1.0).timeout
	check(not is_instance_id_valid(ember_id), "紫烛萤火播完自动释放")
	room.on_shot(second, second.position)
	room.update_gates(room.SwitchLink.MAX_TRAVEL)
	room.update_gates()
	var dust: Array = room.find_children("*", "CPUParticles2D", false, false)
	check(not gate.visible and dust.size() == 1, "闸门开启只爆发一次")
	var resources := [weakref(glow.texture), weakref(glow.material)]
	var ids := [glow.get_instance_id(), plate_glow.get_instance_id()]
	for burst in dust:
		ids.append(burst.get_instance_id())
	game.enter("Fixture", "", true)
	for id in ids:
		check(not is_instance_id_valid(id), "重建释放旧光晕及粒子")
	for ref in resources:
		check(ref.get_ref() == null, "重建释放旧纹理与材质")
	var fresh := glow_of(add_prop("Salt", "new_salt", Vector2(48, 96), {"channel": "test_3"}))
	if fresh == null:
		return false
	var fresh_texture: WeakRef = weakref(fresh.texture)
	var room_id: int = room.get_instance_id()
	game.enter("A1_01")
	check(not is_instance_id_valid(room_id) and fresh_texture.get_ref() == null, "直接换房释放缓存")
	room = game.room
	room.clear_contents()
	return room.get_child_count() == 0
