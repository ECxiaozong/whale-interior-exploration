extends SceneTree
## 回归测试：轻薄单向骨台、滚动海胆生态交互、暗室光照过渡、丁达尔光柱加载。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("ACT1_ECO_FAIL: ", msg)

func _step(frames: int) -> void:
	for _i in frames:
		await physics_frame

func check_tide(grid: Node, layer_name: String) -> void:
	var layer := grid.get_node_or_null(layer_name) as TileMapLayer
	check(layer != null and layer.z_index == -2 and not layer.collision_enabled, layer_name + " 应在水帘后方且无碰撞")
	if not layer: return
	check(not grid.has_node("GastricRhythm"), "口腔独立播放，不启动胃部事件")
	var source := layer.tile_set.get_source(0) as TileSetAtlasSource
	check(source.get_tile_animation_frames_count(Vector2i.ZERO) == 64, "潮窗应播放完整的潮汐周期")
	check(is_equal_approx(source.get_tile_animation_speed(Vector2i.ZERO), 12.5), "单帧应保持 80 毫秒")

func _run() -> void:
	var game := MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await _step(4)

	# 1) 验证 A1_01 的光柱与西侧暗影暗道
	check(game.rooms.has("A1_01"), "正式大世界应包含 A1_01")
	game.enter("A1_01", "start")
	check_tide(game.room.grid, "初潮鲸须")
	await _step(6)
	var beams: Array = game.room.by_kind.get("Sunbeam", [])
	var pockets: Array = game.room.by_kind.get("DarkPocket", [])
	check(beams.size() >= 1, "A1_01 应挂载丁达尔光柱")
	check(pockets.size() >= 1, "A1_01 应挂载暗影暗道")
	var pocket = pockets[0]
	var hall: PointLight2D = game.room.atmosphere._hall_light
	var full_hall := hall.energy
	var rock_texture: Texture2D = game.room.grid._cavern_core.texture
	check(pocket.focus < 0.01 and not pocket.light.enabled, "出生时暗室灯应熄灭")
	game.player.set_physics_process(false)
	# A1_01 的西暗道从右侧入口进入。用身体中心跨界，停在门口也应保持中间亮度。
	var mouth: Vector2 = pocket.position + Vector2(pocket.box_size.x * 0.5, 0)
	var feet_offset: Vector2 = game.player.position - game.player.body_rect().get_center()
	game.player.position = mouth + feet_offset + Vector2(-4, 0)
	await _step(30)
	check(pocket.focus > 0.2 and pocket.focus < 0.8, "入口应可停在半明半暗")
	game.player.position = pocket.position + feet_offset
	await _step(36)
	check(pocket.focus > 0.97 and pocket.light.energy > 0.95 and hall.energy < full_hall * 0.5, "深入暗室后主厅应退暗")
	game.player.position = game.player.room_spawn
	await _step(40)
	check(not pocket.light.enabled and hall.energy > full_hall * 0.98, "退回主厅应复原")
	check(game.room.grid._cavern_core.texture == rock_texture, "穿过入口不能重建地形阴影")

	pocket.rehide = false
	game.player.position = pocket.position + feet_offset
	await _step(36)
	game.player.position = game.player.room_spawn
	await _step(40)
	check(pocket.light.energy > 0.95 and hall.energy > full_hall * 0.98, "常亮暗室应在离开后恢复主厅亮度")

	# 2) 验证 A1_02 轻薄单向骨台（碰撞厚 4px 且带 OneWayPlank 精灵）
	game.enter("A1_02", "from_west")
	check_tide(game.room.grid, "双汐梳窗")
	await _step(6)
	var planks := 0
	for child in game.room.grid.get_children():
		if child.is_in_group("one_way") and child.has_node("OneWayPlank"):
			planks += 1
	check(planks >= 5, "A1_02 应生成轻薄单向骨台 OneWayPlank，实际=%d" % planks)

	# 3) 当前水母在竖井。海胆在测试里单独加载，保留正式凝视房的布局。
	game.enter("A1_06", "from_west")
	check_tide(game.room.grid, "沉蓝归汐")
	game.enter("A1_07", "from_north")
	check(game.room.by_kind.get("ElectricJelly", []).size() >= 1, "A1_07 应含发光水母")
	game.enter("A1_04", "from_north_w")
	check(game.room.by_kind.get("GazeEye", []).size() == 1, "A1_04 凝视机关缺失")
	var eye = game.room.by_kind.GazeEye[0]
	var mat: ShaderMaterial = eye._whale_material
	check(mat != null, "第一幕无频道鲸眼应使用曲面材质")
	if mat != null:
		var view := Rect2(0, 0, 512, 288)
		eye.tick_gaze(view, false, 0.5, eye.global_position + Vector2(-100, 80))
		var left: Vector2 = mat.get_shader_parameter("gaze")
		eye.tick_gaze(view, false, 2.15, eye.global_position + Vector2(100, -80))
		var right: Vector2 = mat.get_shader_parameter("gaze")
		check(left.x < 0 and left.y > 0 and right.x > 0 and right.y < 0, "鲸眼应随玩家左右、上下转动")
		check(mat.get_shader_parameter("blink") > 0.99, "鲸眼应能合拢")
		eye.tick_gaze(view, true, 0.6, eye.global_position)
		check(mat.get_shader_parameter("blink") == 0.0, "鲸眼眨眼后应睁开")
		check(not eye.activated and eye.charge == 0.0, "装饰鲸眼不触发凝视机关")
	game.room.make_entity({"__identifier":"RollingUrchin","fieldInstances":[],
		"iid":"test_urchin","px":[192,240]}, Vector2.ZERO)
	await _step(4)
	var urchins: Array = game.room.by_kind.get("RollingUrchin", [])
	check(not urchins.is_empty(), "海胆应正常生成")
	if not urchins.is_empty():
		var u0: Node2D = urchins[0]
		var x0 := u0.global_position.x
		await _step(24)
		check(absf(u0.global_position.x - x0) > 4.0, "滚动海胆应持续滚行位移")

	# 4) A1_05 用交替骨台释放悬骨。
	game.enter("A1_05", "from_west")
	await _step(4)
	check(game.room.by_kind.get("Crate", []).size() == 1 and game.room.by_kind.get("ToggleBlock", []).size() == 2, "A1_05 应含悬骨和两相骨块")
	check(game.room.by_kind.get("ToggleSwitch", []).size() >= 1, "A1_05 应含红蓝交替开关")

	if failures == 0:
		print("ACT1_ECOLOGY_AND_DARK_POCKET_PASS")
	game.free()
	var am := root.get_node_or_null("AudioManager")
	if am != null and am.has_method("stop_all"):
		am.stop_all()
	await create_timer(0.2).timeout
	quit(0 if failures == 0 else 1)
