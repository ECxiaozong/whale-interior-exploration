extends SceneTree
## 无参数运行验收。保留试玩手册的 --playtest-log 交互入口。
const Recorder := preload("res://scripts/playtest_telemetry.gd")
const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

var failed := false
var game
var rows: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func mount(sandbox_save: String) -> void:
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.override_path = sandbox_save
	game.save_enabled = true
	root.add_child(game)
	current_scene = game

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--playtest-log"):
		var path := Recorder.cli_path(args)
		if path.is_empty() or FileAccess.file_exists(path) or FileAccess.file_exists(path + ".save.json"):
			printerr("请为这场试玩指定全新的日志路径。")
			quit(1)
			return
		mount(path + ".save.json")
		if not check(game.current == "A1_01" and game.telemetry != null and game.telemetry.is_recording(), "主场景启动遥测"):
			game.shutdown(1)
			return
		if args.has("--exercise-telemetry"):
			game.watcher.set_process(false)
			await exercise()
			game.shutdown(1 if failed else 0)
		return

	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var dir := "user://playtest_qa_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(dir) != OK:
		quit(1)
		return
	var path := dir.path_join("盲测 CLI.jsonl")
	var env_path := dir.path_join("环境变量.jsonl")
	var slot := dir.path_join("save.json")
	# 环境修改仅限本测试进程及其子进程。
	OS.unset_environment("WR_PLAYTEST_LOG")
	mount(slot)
	check(game.telemetry == null and DirAccess.get_files_at(dir).is_empty(), "默认不挂载、不写文件")
	game.free()
	OS.set_environment("WR_PLAYTEST_LOG", env_path)
	mount(slot)
	check(game.telemetry != null and game.telemetry.is_recording(), "环境变量启用")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(FileAccess.get_file_as_string(env_path).count('"session_end"') == 1, "直接释放场景也落盘")
	check(Recorder.cli_path(PackedStringArray(["--playtest-log"])).is_empty(), "缺少路径")
	# 子进程继承了指向已存在文件的环境变量，必须优先选用命令行路径。
	var output := []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://scripts/test_playtest_telemetry.gd", "--",
		"--exercise-telemetry", "--playtest-log", path], output, true)
	var transcript := "\n".join(output)
	if not check(status == 0 and "ERROR:" not in transcript and "leaked" not in transcript
			and "still in use" not in transcript, "子进程应干净退出"):
		printerr(transcript)
	check(FileAccess.file_exists(path), "命令行日志已生成")
	if FileAccess.file_exists(path):
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var row = JSON.parse_string(line)
			if check(row is Dictionary, "逐行 JSON"):
				rows.append(row)
		verify()
		verify_summary(path)
	for file in DirAccess.get_files_at(dir):
		check(DirAccess.remove_absolute(dir.path_join(file)) == OK, "清理沙盒文件")
	check(DirAccess.remove_absolute(dir) == OK, "清理沙盒目录")
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "释放后孤儿节点数")
	if not failed:
		print("PLAYTEST_TELEMETRY_PASS")
	quit(1 if failed else 0)

func verify_summary(path: String) -> void:
	var script := ProjectSettings.globalize_path("res://").path_join("../团队多人协作工具箱/summarize_playtest.py").simplify_path()
	var args := PackedStringArray([script, ProjectSettings.globalize_path(path)])
	var output := []
	var status: int
	if OS.get_name() == "Windows":
		status = OS.execute("py", PackedStringArray(["-3", "-X", "utf8"]) + args, output, true)
		if status == -1:
			status = OS.execute("python", PackedStringArray(["-X", "utf8"]) + args, output, true)
	else:
		status = OS.execute("python3", args, output, true)
	var report := "\n".join(output)
	if not check(status == 0, "Python 复盘解析成功"):
		printerr(report)
		return
	for expected in ["## 房间停留排行", "| A4_05 | 1 | 鲸魂 1 |", "| A4_05 | K12 全烛点亮 |"]:
		check(report.contains(expected), "复盘包含 " + expected)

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
	hero._set_health(2)
	hero.position = fruit.position + Vector2.DOWN * hero.body_rect().size.y / 2
	await ticks()
	hero.try_eat_orange()
	await ticks()
	game.enter("A1_03")
	hero.position = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	await ticks()
	check(hero.try_interact_altar(), "主动交互祭坛 " + game.current)
	check(hero.shrimp_unlocked and FileAccess.file_exists(game.override_path), "真实触坛并写盘")
	game.enter("A3_01")
	hero.position = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	await ticks()
	check(hero.try_interact_altar(), "主动交互祭坛 " + game.current)
	game.enter("A4_01")
	hero.position = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	await ticks()
	check(hero.try_interact_altar(), "主动交互祭坛 " + game.current)
	game.enter("A4_04")
	var anchor = game.room.by_kind.HeavyAnchor[0]
	hero.heavy_released.emit(anchor, Vector2.LEFT)
	game.room.update_gates()
	game.enter("A4_05")
	for candle in game.room.by_kind.PurpleCandle:
		game.room.on_shot(candle, candle.position)
	game.room.update_gates(game.room.SwitchLink.MAX_TRAVEL)
	check(not game.room.by_kind.Gate[0].visible and game.temp_unlocked_channels.has("A4_05:valve_a405"), "开闸并记入临时进度")
	hero._hurt(1, "acid", false)
	hero._invulnerable = 0.0
	hero.position = Vector2(83, 101)
	hero._hurt(hero.health_limit, "head", false)
	await ticks()
	check(game.current == "A4_01", "真实死亡后返回最近祭坛")
	check(game.temp_unlocked_channels.is_empty() and not game.saved_collected.is_empty(), "回滚未存机关，保留已存橘子")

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
	check(rows[0].oranges.size() >= 3 and rows[0].fake_walls.size() > 0, "房内真实发现率分母")
	check(matching("room_enter", {"room_id": "A4_01", "from_room": "A4_05"}).size() == 1, "跨房复活来源")
	check(matching("death").size() == 1 and matching("death", {"cause": "ghost", "room_id": "A4_05",
		"x": 83, "y": 101}).size() == 1, "仅致死伤害计数，保留复活前坐标")
	check(matching("orange_collect", {"orange_id": rows[0].oranges[0], "room_id": "A1_01"}).size() == 1, "橘子")
	check(matching("altar_save", {"room_id": "A1_03"}).size() == 1, "存档")
	check(matching("ability_unlock").size() == 3, "触坛解锁、复活不重复计数")
	for spirit in ["shrimp", "puffer", "octopus"]:
		var unlocked := matching("ability_unlock", {"ability": spirit})
		check(unlocked.size() == 1 and unlocked[0].elapsed_ms == unlocked[0].ts_ms, "解锁耗时 " + spirit)
	for knowledge in ["K14", "K17", "K12"]:
		check(matching("channel_unlock", {"knowledge": knowledge}).size() >= 1, knowledge)
	check(matching("channel_unlock", {"channel": "valve_a405"}).size() == 1, "全烛联动只计一次")
	check(matching("knowledge_unlock", {"knowledge": "K3"}).size() == 1, "二段虾首次达成")
	check(matching("session_end").size() == 1 and rows.back().event == "session_end", "结束时间")
