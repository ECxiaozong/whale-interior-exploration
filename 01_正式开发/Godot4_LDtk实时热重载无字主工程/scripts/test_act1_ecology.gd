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

func _run() -> void:
	var game := MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await _step(4)

	# 1) 验证 A1_01 的光柱与两处暗室
	check(game.rooms.has("A1_01"), "正式大世界应包含 A1_01")
	game.enter("A1_01", "start")
	await _step(6)
	var beams: Array = game.room.by_kind.get("Sunbeam", [])
	var pockets: Array = game.room.by_kind.get("DarkPocket", [])
	check(beams.size() >= 1, "A1_01 应挂载丁达尔光柱")
	check(pockets.size() >= 2, "A1_01 应挂载多处暗室")
	var pocket = pockets[0]
	var hall: PointLight2D = game.room.atmosphere._hall_light
	var full_hall := hall.energy
	var rock_texture: Texture2D = game.room.grid._cavern_core.texture
	check(pocket.focus < 0.01 and not pocket.light.enabled, "出生时暗室灯应熄灭")
	game.player.set_physics_process(false)
	# A1_01 的下方暗室从顶端进入。用身体中心跨界，停在门口也应保持中间亮度。
	var mouth: Vector2 = pocket.position - Vector2(0, pocket.box_size.y * 0.5)
	var feet_offset: Vector2 = game.player.position - game.player.body_rect().get_center()
	game.player.position = mouth + feet_offset + Vector2(0, 4)
	await _step(30)
	check(pocket.focus > 0.2 and pocket.focus < 0.8, "入口应可停在半明半暗")
	game.player.position = pocket.position + feet_offset
	await _step(36)
	check(pocket.focus > 0.97 and pocket.light.energy > 0.95 and hall.energy < full_hall * 0.5, "深入暗室后主厅应退暗")
	check(not pockets[1].light.enabled, "相邻暗室应独立保持熄灭")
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
	await _step(6)
	var planks := 0
	for child in game.room.grid.get_children():
		if child.is_in_group("one_way") and child.has_node("OneWayPlank"):
			planks += 1
	check(planks >= 5, "A1_02 应生成轻薄单向骨台 OneWayPlank，实际=%d" % planks)

	# 3) 验证 A1_04 含滚动海胆、发光水母与红蓝交替方块
	game.enter("A1_04", "from_north_w")
	await _step(4)
	var urchins: Array = game.room.by_kind.get("RollingUrchin", [])
	var jellies: Array = game.room.by_kind.get("ElectricJelly", [])
	check(urchins.size() >= 1 and jellies.size() >= 1, "A1_04 应含滚动海胆与发光水母")
	var u0: Node2D = urchins[0]
	var x0 := u0.global_position.x
	await _step(24)
	check(absf(u0.global_position.x - x0) > 4.0, "滚动海胆应持续滚行位移")

	# 4) 验证 A1_05 镜像替身灵 + 红蓝交替开关存在
	game.enter("A1_05", "from_west")
	await _step(4)
	check(game.room.by_kind.get("EchoMimic", []).size() >= 1, "A1_05 应含镜像替身灵")
	check(game.room.by_kind.get("ToggleSwitch", []).size() >= 1, "A1_05 应含红蓝交替开关")

	if failures == 0:
		print("ACT1_ECOLOGY_AND_DARK_POCKET_PASS")
	game.free()
	var am := root.get_node_or_null("AudioManager")
	if am != null and am.has_method("stop_all"):
		am.stop_all()
	await create_timer(0.2).timeout
	quit(0 if failures == 0 else 1)
