extends SceneTree

const Minimap := preload("res://scripts/wordless_minimap.gd")
const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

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
	check(node.get_class() in ["CanvasLayer", "Control", "Node2D"], "意外的界面节点 " + node.get_class())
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

func send_key(code: Key, pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)

func tap_key(code: Key) -> void:
	send_key(code)
	send_key(code, false)

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	var slot := "user://qa_minimap_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.override_path = slot
	game.save_enabled = false
	root.add_child(game)
	game.watcher.set_process(false)
	game.player.set_physics_process(false)
	var map := game.get("minimap") as Minimap
	var map_id := 0
	var canvas_id := 0
	if check(game.rooms.size() == 14 and game.rooms.has_all(["A1_01", "A1_05", "A4_03"]), "正式世界应包含 14 间房"):
		if check(is_instance_valid(map) and map.get_parent() == game, "主场景须自动挂载小地图"):
			map_id = map.get_instance_id()
			canvas_id = map._canvas.get_instance_id()
			await exercise(map, game)
	game.free()
	if FileAccess.file_exists(slot):
		check(DirAccess.remove_absolute(slot) == OK, "清理测试祭坛存档")
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(not is_instance_id_valid(map_id) and not is_instance_id_valid(canvas_id), "地图及画布须随主场景销毁")
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "孤儿节点数须回到基线")
	if not failed:
		print("WORDLESS_MINIMAP_PASS")
	quit(1 if failed else 0)

func exercise(map: Minimap, game: Node) -> void:
	check_subtree(map)
	check_subtree(game.hud)
	var source: String = map.get_script().source_code
	check(not source.is_empty() and not source.contains("draw_string"), "地图源码无文字绘制调用")
	check(map.layer == 25 and not map.is_open(), "图层与初始关闭状态")
	map._canvas.draw.connect(func(): draws += 1)
	check(game.current == "A1_01", "正式世界起点")
	check_cells(map, "A1_01", [Vector2i.ZERO])
	send_key(KEY_M)
	check(map.is_open(), "M 打开地图")
	send_key(KEY_M, true, true)
	send_key(KEY_M, false)
	check(map.is_open(), "长按与松键保持地图打开")
	await redraw(map._canvas)
	tap_key(KEY_M)
	check(not map.is_open(), "M 关闭地图")
	tap_key(KEY_M)
	tap_key(KEY_ESCAPE)
	check(not map.is_open() and not paused, "Esc 优先收起地图")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_M)
	check(paused and not map.is_open(), "暂停期间忽略 M")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_TAB)
	tap_key(KEY_M)
	check(game.picker.is_open and not map.is_open(), "选关期间忽略 M")
	game.picker.minimap_btn.pressed.emit()
	check(not game.picker.is_open and not paused and map.is_open(), "面板地图按钮返回游戏并打开地图")
	tap_key(KEY_M)

	map.mark_visited("A1_01")
	map.mark_visited("A1_01", Vector2i.RIGHT)
	map.mark_visited("A1_05", Vector2i.UP)
	map.mark_visited("missing")
	check_cells(map, "A1_01", [Vector2i.ZERO])
	check(map.get_visited_count() == 1, "重复与越界坐标不可增加进度")
	check(map._silhouettes() == {"A1_02": true}, "初始迷雾只显示通门的邻室")

	check(map._altars.is_empty(), "触碰前祭坛应未点亮")
	var altar: Area2D = game.room.by_kind.Altar[0]
	var feet: Vector2 = altar.get_node("Spawn").global_position
	game.save_enabled = true
	game.player._respawn_at(feet)
	game.player.set_physics_process(true)
	for tick in 4:
		await physics_frame
	check(map._altars.is_empty(), "踩上祭坛不按 E 不可触发点亮与存档")
	check(game.player.try_interact_altar(), "在祭坛旁按 E 应激活祭坛")
	await physics_frame
	check(map._altars == {"A1_01": true} and game.checkpoint_spawn == feet
		and FileAccess.file_exists(game.override_path), "触坛须存档并点亮地图")
	game.save_enabled = false

	game.enter("A1_05", "from_a1_04")
	game.player.set_physics_process(false)
	check_cells(map, "A1_05", [Vector2i.ZERO])
	check(not map._silhouettes().has("A2_01"), "上屏不可揭示下屏的出口")
	game.player.position = Vector2(160, 288)
	await process_frame
	await process_frame
	check_cells(map, "A1_05", [Vector2i.ZERO])
	game.player.position.y += 1
	await process_frame
	await process_frame
	check_cells(map, "A1_05", [Vector2i.ZERO, Vector2i.DOWN])
	check(map._silhouettes().has("A2_01"), "下屏应揭示第二幕入口")
	game.enter("A4_03")
	game.player.set_physics_process(false)
	game.player.position = Vector2(511, 100)
	await process_frame
	await process_frame
	game.player.position.x += 1
	tap_key(KEY_M)
	await redraw(map._canvas)
	check_cells(map, "A4_03", [Vector2i.ZERO, Vector2i.RIGHT])
	check(map._here == "A4_03" and map._cell == Vector2i.RIGHT, "玩家光点应在横廊右屏")
	check_subtree(map)
	check(map.get_visited_count() == 5, "三间房共五个独立屏格")

	var other_world: String = game.picker.WORLDS[2].rel
	game.switch_world(ProjectSettings.globalize_path("res://").path_join(other_world).simplify_path())
	check(game.rooms.has("K01") and not game.rooms.has("A1_01"), "切换至展厅世界")
	check(map._altars.is_empty() and map._visited.keys() == [game.current]
		and map.get_visited_count() == 1, "切换世界后仅点亮新出生屏，旧祭坛清空")
