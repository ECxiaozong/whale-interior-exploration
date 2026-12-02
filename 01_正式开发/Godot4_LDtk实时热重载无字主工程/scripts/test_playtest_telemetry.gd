extends SceneTree
## 无参数运行验收。带 --playtest-log 时，同一入口挂载记录器并运行正式主场景。
const Recorder := preload("res://scripts/playtest_telemetry.gd")
const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var failed := false
var game
var log_node: Node
var rows: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func mount(log_file: String, sandbox_save: String, testing: bool) -> void:
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.override_path = sandbox_save
	game.save_enabled = true
	log_node = Recorder.new()
	log_node.enabled = testing
	log_node.log_path = log_file
	game.add_child(log_node)
	root.add_child(game)
	current_scene = game

func run() -> void:
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	if args.has("--playtest-log"):
		var path := Recorder.cli_path(args)
		if path.is_empty() or FileAccess.file_exists(path) or FileAccess.file_exists(path + ".save.json"):
			printerr("请为这场试玩指定全新的日志路径。")
			quit(1)
			return
		mount(path, path + ".save.json", false)
		if not log_node.is_recording() or game.current != "A1_01":
			printerr("正式关卡或试玩日志打开失败。")
			quit(1)
		return

	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var dir := "user://playtest_qa_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(dir) != OK:
		quit(1)
		return
	var path := dir.path_join("run.jsonl")
	var slot := dir.path_join("save.json")
	mount(path, slot, true)
	check(log_node.is_recording(), "显式启用应打开日志")
	var silent := Recorder.new()
	silent.log_path = dir.path_join("disabled.jsonl")
	game.add_child(silent)
	check(not silent.is_recording() and not FileAccess.file_exists(silent.log_path), "默认关闭")
	check(Recorder.cli_path(PackedStringArray(["--playtest-log", "路径 空格"])) == "路径 空格", "路径解析")
	check(Recorder.cli_path(PackedStringArray(["--playtest-log"])).is_empty(), "缺少路径")
	game.watcher.set_process(false)
	if check(game.current == "A1_01", "正式世界首房"):
		await exercise()
	game.free()
	root.get_node("AudioManager").stop_all()
	if FileAccess.file_exists(path):
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var row = JSON.parse_string(line)
			if check(row is Dictionary, "逐行 JSON"):
				rows.append(row)
		verify()
	for file in DirAccess.get_files_at(dir):
		check(DirAccess.remove_absolute(dir.path_join(file)) == OK, "清理沙盒文件")
	check(DirAccess.remove_absolute(dir) == OK, "清理沙盒目录")
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "释放后孤儿节点数")
	if not failed:
		print("PLAYTEST_TELEMETRY_PASS")
	quit(1 if failed else 0)

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("PLAYTEST_TELEMETRY_FAIL ", message)
	return ok

func ticks() -> void:
	for i in 4:
		await physics_frame

func exercise() -> void:
	var hero = game.player
	# 初次接触地面前注入 shot_fired 信号对，覆盖方向、反冲和首次达成的判据。
	for aim in [Vector2.LEFT, Vector2.DOWN, Vector2.DOWN]:
		hero.shot_fired.emit(aim, game.room.grid.terrain, true)
		hero.shot_fired.emit(Vector2.DOWN, null, true)
	var wall: TileMapLayer = game.room.grid.fake_walls
	var cell: Vector2i = game.room.grid.fake_cells.keys()[0]
	hero.set_physics_process(false)
	hero.position = wall.to_global(wall.map_to_local(cell)) + Vector2.DOWN * hero.body_rect().size.y / 2
	await process_frame
	await process_frame
	check(wall.modulate.a < 1.0, "假墙已在画面中淡出")
	hero.set_physics_process(true)
	var fruit = game.room.by_kind.Orange[0]
	hero.position = fruit.position + Vector2.DOWN * hero.body_rect().size.y / 2
	await ticks()
	game.enter("A1_03")
	hero.position = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	await ticks()
	check(hero.shrimp_unlocked and FileAccess.file_exists(game.override_path), "真实触坛并写盘")
	game.enter("A4_01")
	hero.position = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	await ticks()
	game.enter("A4_04")
	var anchor = game.room.by_kind.HeavyAnchor[0]
	hero.heavy_released.emit(anchor, Vector2.LEFT)
	game.room.update_gates()
	game.enter("A4_05")
	for candle in game.room.by_kind.PurpleCandle:
		game.room.on_shot(candle, candle.position)
	game.room.update_gates()
	hero._hurt(1, "acid", false)
	hero._invulnerable = 0.0
	hero.position = Vector2(83, 101)
	hero._hurt(hero.health_limit, "head", false)
	await ticks()
	check(game.current == "A4_01", "真实死亡后返回最近祭坛")

func matching(event: String, fields: Dictionary = {}) -> Array:
	return rows.filter(func(row):
		if row.event != event:
			return false
		for key in fields:
			if row.get(key) != fields[key]:
				return false
		return true)

func verify() -> void:
	if not check(not rows.is_empty(), "日志不能为空"):
		return
	var last := -1
	for row in rows:
		check(row.ts_ms >= last, "毫秒时间戳单调")
		last = int(row.ts_ms)
	check(rows[0].event == "room_enter" and rows[0].room_id == "A1_01" and rows[0].from_room == "", "首房")
	check(rows[0].oranges.size() == 3 and rows[0].fake_walls.size() > 0, "房内真实发现率分母")
	check(matching("room_enter", {"room_id": "A4_01", "from_room": "A4_05"}).size() == 1, "跨房复活来源")
	check(matching("death").size() == 1 and matching("death", {"cause": "ghost", "room_id": "A4_05",
		"x": 83, "y": 101}).size() == 1, "仅致死伤害计数，保留复活前坐标")
	check(matching("orange_collect", {"orange_id": rows[0].oranges[0], "room_id": "A1_01"}).size() == 1, "橘子")
	check(matching("altar_save", {"room_id": "A1_03"}).size() == 1, "存档")
	check(matching("ability_unlock").size() == 2, "触坛解锁、复活不重复计数")
	for spirit in ["shrimp", "octopus"]:
		var unlocked := matching("ability_unlock", {"ability": spirit})
		check(unlocked.size() == 1 and unlocked[0].elapsed_ms == unlocked[0].ts_ms, "解锁耗时 " + spirit)
	for knowledge in ["K14", "K17", "K12"]:
		check(matching("channel_unlock", {"knowledge": knowledge}).size() >= 1, knowledge)
	check(matching("channel_unlock", {"channel": "valve_a405"}).size() == 1, "全烛联动只计一次")
	check(matching("knowledge_unlock", {"knowledge": "K3"}).size() == 1, "二段虾首次达成")
	check(rows.back().event == "session_end", "结束时间")
