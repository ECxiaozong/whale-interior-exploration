extends SceneTree

# 验证第五幕「镜中隐形桥」：
# 1. mirror_y 兼容格数（12 -> 192px）、像素（192 -> 192px）及自动识别镜面水顶行
# 2. MirrorBridge 空中本体隐形但单向碰撞常开，河马可直接跳上站稳并触发 step_pulse
# 3. 加载 K13 展厅房时自动启用 05 镜面水着色器且 MirrorBridgeOverlay 可见

const MainScene := preload("res://scenes/main.tscn")
const RoomScript := preload("res://scripts/ldtk_room.gd")
const Loader := preload("res://scripts/ldtk_world_loader.gd")

func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var world_path := ProjectSettings.globalize_path("res://../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world")
	var game := MainScene.instantiate()
	game.save_enabled = false
	game.source_path = world_path
	root.add_child(game)
	for _i in range(40):
		await process_frame
		if game.rooms.has("K13"):
			break
	if not game.rooms.has("K13"):
		_fail("展厅大世界未包含 K13")
		return
	game.enter("K13")
	await process_frame
	if game.room == null:
		_fail("K13 房间未加载")
		return
	var r: Node2D = game.room
	if not is_equal_approx(r.mirror_y_px(), 192.0):
		_fail("K13 mirror_y=12 应自动换算为 192.0px，实际: %s" % str(r.mirror_y_px()))
		return
	# 验证自动识别镜面水（mirror_y=-1 时）与像素直填（192）
	r.settings.mirror_y = -1
	if not is_equal_approx(r.mirror_y_px(), 192.0):
		_fail("mirror_y=-1 且存在镜面水时应自动识别 192.0px，实际: %s" % str(r.mirror_y_px()))
		return
	r.settings.mirror_y = 192
	if not is_equal_approx(r.mirror_y_px(), 192.0):
		_fail("mirror_y=192 应保持 192.0px，实际: %s" % str(r.mirror_y_px()))
		return
	r.settings.mirror_y = 12
	if game._effective_shader_id() != 5:
		_fail("K13 应启用 5 号镜面水着色器")
		return
	var bridges: Array = r.by_kind.get("MirrorBridge", [])
	if bridges.size() < 2:
		_fail("K13 应包含至少 2 座 MirrorBridge")
		return
	var b0: StaticBody2D = bridges[0]
	var art := b0.get_node_or_null("Art")
	if art != null and art.visible:
		_fail("MirrorBridge 空中本体 Art 必须保持隐形")
		return
	if b0.collision_layer != 1:
		_fail("MirrorBridge 碰撞层应默认开启（空中可直接站立）")
		return
	if r.revealed:
		_fail("未触水前 revealed 应为 false")
		return
	# 把河马放到第一座隐形桥正上方 4px，验证直接落稳并点亮 step_pulse
	var b_size: Vector2 = b0.get_meta("size")
	var b_top: float = b0.position.y - b_size.y * 0.5
	game.player._respawn_at(Vector2(b0.position.x, b_top - 4.0))
	for _i in range(20):
		await physics_frame
	if not game.player.is_on_floor():
		_fail("河马未能站稳在空中隐形桥上，pos=%s b_top=%s" % [str(game.player.position), str(b_top)])
		return
	if absf(game.player.position.y - b_top) > 2.5:
		_fail("河马落点高度不匹配隐形桥顶面: %s vs %s" % [str(game.player.position.y), str(b_top)])
		return
	if float(b0.get_meta("step_pulse", 0.0)) <= 0.1:
		_fail("踩在隐形桥上应触发 step_pulse 脚底微光")
		return
	await process_frame
	if not game._mirror_overlay.visible:
		_fail("MirrorBridgeOverlay 应处于可见状态以绘制水下倒影")
		return
	# 可选：若带 --shot <path> 参数则导出实机渲染图供盲审
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--shot")
	if idx >= 0 and idx + 1 < args.size():
		for _j in range(4):
			await process_frame
		var img := root.get_texture().get_image()
		if img != null:
			img.save_png(args[idx + 1])
	print("MIRROR_BRIDGE_INVISIBLE_AIR_REFLECT_PASS")
	game.free()
	var am := root.get_node_or_null("AudioManager")
	if am != null and am.has_method("stop_all"):
		am.stop_all()
	await create_timer(0.2).timeout
	quit(0)
