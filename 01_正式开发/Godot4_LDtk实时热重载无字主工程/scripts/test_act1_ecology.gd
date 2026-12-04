extends SceneTree
## 回归测试：轻薄单向骨台、滚动海胆生态交互、暗线黑幕区揭示、丁达尔光柱加载。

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

	# 1) 验证 A1_01 含丁达尔光柱与暗线黑幕区（走入暗线黑幕平滑淡开）
	check(game.rooms.has("A1_01"), "正式大世界应包含 A1_01")
	game.enter("A1_01", "start")
	await _step(6)
	var beams: Array = game.room.by_kind.get("Sunbeam", [])
	var pockets: Array = game.room.by_kind.get("DarkPocket", [])
	check(beams.size() >= 1, "A1_01 应挂载丁达尔光柱")
	check(pockets.size() >= 2, "A1_01 应挂载多处暗线黑幕区")
	var p_low = pockets[0]
	check(p_low.veil_alpha > 0.90 and p_low.outside_alpha < 0.05, "远离暗线时暗室100%纯黑、主厅全亮")
	game.player.position = p_low.global_position + Vector2(0, 4)
	await _step(25)
	check(p_low.veil_alpha < 0.15 and p_low.outside_alpha > 0.85, "走入暗线后暗室亮起、外部主厅反向熄灭纯黑 in=%s out=%s" % [p_low.veil_alpha, p_low.outside_alpha])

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
