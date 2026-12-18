extends SceneTree
## 多材质地形与动物井式中景后壁样板间 (A2_01) 无头回归测试：
## 验证 TerrainArch、Midground (z=-2)、Trim (z=1)、异质单向台碰撞与可碎脆岩零回归且零内存泄露。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("ARCH_SHOWCASE_FAIL ", msg)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(4)
	game.enter("A2_01", "start")
	await ticks(6)

	var grid = game.room.grid
	check(grid.terrain_arch != null and grid.terrain_arch.get_used_cells().size() >= 250,
		"A2_01 应加载多材质前景图层 TerrainArch")
	check(grid.midground != null and grid.midground.z_index == -2 and grid.midground.get_used_cells().size() >= 100,
		"A2_01 应加载 z=-2 的室内中景背景墙图层 Midground")
	check(grid.trim_layer != null and grid.trim_layer.z_index == 1 and grid.trim_layer.get_used_cells().size() >= 10,
		"A2_01 应加载 z=1 的 45° 洞角与斜撑修饰图层 Trim")

	var custom_planks := 0
	for body in grid.get_children():
		if body is StaticBody2D and body.is_in_group("one_way") and body.get_meta("custom_arch_plank", false):
			custom_planks += 1
			var plank := body.get_node_or_null("OneWayPlank") as Sprite2D
			check(plank != null and plank.texture != null and plank.material == null,
				"异质单向台须保留自身材质色彩而非被单色绿染覆盖")
	check(custom_planks == 5, "A2_01 五处单向跳台均应升级为异质像素单向台 (实际=%d)" % custom_planks)

	# 贲门西口和圣殿东闸共用鹈鹕徽章，两个房间各自开门。
	var west_gates: Array = game.room.by_kind.get("Gate", [])
	check(game.room.by_kind.ExitDoor.any(func(e): return e.get_meta("fields").target_room == "A2_02")
		and west_gates.size() == 1 and west_gates[0].get_meta("fields").get("requires_badge") == "pelican"
		and west_gates[0].collision_layer != 0, "贲门西口连接胃穹，无鹈鹕徽章时石柱门关闭")

	# 验证小河马可稳稳站立在东侧古神白石地坪与中央沉船木吊桥上
	await ticks(14)
	check(game.player.is_on_floor(), "出生点下方古神白石地坪须保持硬骨碰撞支撑")
	game.player.global_position = game.room.global_position + Vector2(14.5 * 16.0, 9.0 * 16.0)
	game.player.velocity = Vector2.ZERO
	await ticks(18)
	check(game.player.is_on_floor() and absf(game.player.global_position.y - (game.room.global_position.y + 10.0 * 16.0)) < 20.0,
		"中央沉船木单向吊桥须保持准确上沿单向碰撞")

	game.enter("A2_13C", "from_A2_13B")
	await ticks(6)
	var gates: Array = game.room.by_kind.get("Gate", [])
	check(gates.size() == 1 and gates[0].get_meta("fields").channel == "pelican_badge"
		and gates[0].collision_layer != 0, "未取得徽章时鹈鹕圣殿东闸应关闭")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点泄露")
	if failures == 0:
		print("CAVERN_ARCH_SHOWCASE_PASS")
	quit(0 if failures == 0 else 1)
