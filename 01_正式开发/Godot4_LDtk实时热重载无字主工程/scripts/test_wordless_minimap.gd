extends SceneTree

const Minimap := preload("res://scripts/wordless_minimap.gd")
const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var failed := false
var draws := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("WORDLESS_MINIMAP_FAIL ", message)
	return ok

func check_subtree(node: Node) -> void:
	# Exact native types also exclude every derived text or interactive widget.
	check(node.get_class() in ["CanvasLayer", "Control"], "意外的地图节点 " + node.get_class())
	for child in node.get_children(true):
		check_subtree(child)

func check_cells(map: Minimap, id: String, expected: Array) -> void:
	var cells: Dictionary = map._visited.get(id, {})
	check(cells.size() == expected.size(), id + " 屏格数")
	for cell in expected:
		check(cells.has(cell), id + " 缺少屏格 " + str(cell))

func redraw(canvas: Control) -> void:
	var before := draws
	canvas.queue_redraw()
	await process_frame
	await process_frame
	check(draws > before, "重绘请求须到达画布")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	# Use a fresh in-memory session. Prevent the loader from restoring a personal save.
	game.save_path = "user://altar_%s.cfg" % game.source_path.sha256_text()
	root.add_child(game)
	game.watcher.set_process(false)
	game.player.set_physics_process(false)
	var map := Minimap.new()
	game.add_child(map)
	map.setup(game)
	if check(game.rooms.size() == 14 and game.rooms.has_all(["A1_01", "A1_05", "A4_03"]), "正式世界应包含 14 间房"):
		await exercise(map, game)
	var map_id := map.get_instance_id()
	var canvas_id := map._canvas.get_instance_id()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(not is_instance_id_valid(map_id) and not is_instance_id_valid(canvas_id), "地图及画布须随主场景销毁")
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "孤儿节点数须回到基线")
	if not failed:
		print("WORDLESS_MINIMAP_PASS")
	quit(1 if failed else 0)

func exercise(map: Minimap, game: Node) -> void:
	check_subtree(map)
	var source: String = map.get_script().source_code
	check(not source.is_empty() and not source.contains("draw_string"), "地图源码无文字绘制调用")
	check(map.layer == 25 and not map.is_open(), "图层与初始关闭状态")
	map._canvas.draw.connect(func(): draws += 1)
	map.toggle()
	check(map.is_open(), "打开地图")
	await redraw(map._canvas)
	map.toggle()
	check(not map.is_open(), "关闭地图")

	map.reset_exploration()
	map.mark_visited("A1_01")
	map.mark_visited("A1_01")
	map.mark_visited("A1_01", Vector2i.RIGHT)
	map.mark_visited("A1_05", Vector2i.UP)
	map.mark_visited("missing")
	check_cells(map, "A1_01", [Vector2i.ZERO])
	check(map.get_visited_count() == 1, "重复与越界坐标不可增加进度")
	check(map._silhouettes() == {"A1_02": true}, "初始迷雾只显示通门的邻室")

	map.mark_visited("A1_05", Vector2i.ZERO)
	map.set_open(true)
	await redraw(map._canvas)
	check_cells(map, "A1_05", [Vector2i.ZERO])
	check(not map._silhouettes().has("A2_01"), "上屏不可揭示下屏的出口")
	map.mark_visited("A1_05", Vector2i.DOWN)
	check_cells(map, "A1_05", [Vector2i.ZERO, Vector2i.DOWN])
	check(map._silhouettes().has("A2_01"), "下屏应揭示通往第二幕的出口")

	map.mark_visited("A4_03")
	check_cells(map, "A4_03", [Vector2i.ZERO])
	map.mark_visited("A4_03", Vector2i.RIGHT)
	check_cells(map, "A4_03", [Vector2i.ZERO, Vector2i.RIGHT])
	check(map.get_visited_count() == 5, "三间房共五个独立屏格")
	map.mark_altar("A1_01")
	map.mark_altar("A1_01")
	check(map._altars == {"A1_01": true} and game.checkpoint_room == "A1_01", "祭坛与最近存档点")
	await redraw(map._canvas)

	# Cross both seams with the overlay closed, then open it at the new position.
	map.set_open(false)
	map.reset_exploration()
	check(map.get_visited_count() == 0 and map._altars.is_empty() and map._silhouettes().is_empty(), "重置迷雾与祭坛")
	game.enter("A1_05")
	game.player.set_physics_process(false)
	game.player.position = Vector2(160, 288)
	await process_frame
	await process_frame
	check_cells(map, "A1_05", [Vector2i.ZERO])
	game.player.position.y += 1
	await process_frame
	await process_frame
	check_cells(map, "A1_05", [Vector2i.ZERO, Vector2i.DOWN])
	game.enter("A4_03")
	game.player.set_physics_process(false)
	game.player.position = Vector2(511, 100)
	await process_frame
	await process_frame
	game.player.position.x += 1
	map.set_open(true)
	await redraw(map._canvas)
	check_cells(map, "A4_03", [Vector2i.ZERO, Vector2i.RIGHT])
	check(map._here == "A4_03" and map._cell == Vector2i.RIGHT, "玩家光点应在横廊右屏")
	check_subtree(map)
