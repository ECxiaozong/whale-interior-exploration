extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Store := preload("res://scripts/save_store.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const FRUIT := "a4_03_secret"
const CHANNEL := "A4_02:plug_a402"
var game
var sandbox := ""
var slot := ""
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("SAVE_STORE_FAIL ", message)

func start_game(enable_disk: bool) -> void:
	game = MAIN.instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = slot
	if enable_disk:
		game.save_enabled = true
	root.add_child(game)
	game.watcher.set_process(false)

func ticks() -> void:
	for i in 3:
		await physics_frame

func attune(id: String) -> Vector2:
	game.enter(id)
	var feet: Vector2 = game.room.by_kind.Altar[0].get_node("Spawn").global_position
	game.player._respawn_at(feet)
	await ticks()
	game.player.try_interact_altar()
	await ticks()
	check(game.checkpoint_room == id and game.checkpoint_spawn == feet, "实际触碰祭坛 " + id)
	return feet

func clean_start() -> void:
	check(game.current == "A1_01" and game.checkpoint_room == game.current
		and game.checkpoint_spawn == game.room.safe_spawn(""), "首房安全出生点")
	check(not game.player.shrimp_unlocked and not game.player.puffer_unlocked
		and not game.player.octopus_unlocked, "三灵回到初始状态")
	check(game.collected.is_empty() and game.saved_unlocked_channels.is_empty()
		and game.temp_unlocked_channels.is_empty() and not game.hud.orange_lit, "清空永久与临时进度")
	check(game.minimap.get_visited_count() == 1 and game.minimap._altars.is_empty()
		and game.crt_index == 1, "只保留出生屏，恢复默认滤镜")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var base := OS.get_environment("TMPDIR")
	if base.is_empty():
		base = OS.get_environment("TEMP")
	if base.is_empty():
		base = OS.get_cache_dir()
	sandbox = base.path_join("whale-save-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(sandbox) != OK:
		printerr("SAVE_STORE_FAIL 无法创建临时目录")
		quit(1)
		return
	slot = sandbox.path_join("progress.json")
	# 该回归会在同一物理帧反复销毁场景，隔离无关的异步混音器。
	var audio := root.get_node("AudioManager")
	var catalog: Dictionary = audio.clips
	audio.clips = {}
	var real_slot := Store.path_for_world(WORLD)
	check(real_slot.begins_with("user://whale_requiem_save_") and real_slot.ends_with(".json")
		and real_slot == Store.path_for_world(ProjectSettings.globalize_path("res://").path_join(WORLD))
		and real_slot != Store.path_for_world(WORLD.get_base_dir().path_join("another.world")), "世界路径规范化与隔离")
	start_game(true)
	clean_start()
	await attune("A3_01")
	await attune("A4_01")
	game.enter("A4_02")
	var plug: PhysicsBody2D = game.room.by_kind.LoosePlug[0]
	game.player._respawn_at(plug.position + Vector2(-16, 8))
	Input.action_press("wr_cling")
	await ticks()
	Input.action_press("wr_left")
	await ticks()
	Input.action_release("wr_left")
	Input.action_release("wr_cling")
	for i in 18:
		await physics_frame
	check(game.temp_unlocked_channels.has(CHANNEL) and not game.room.by_kind.Gate[0].visible, "章鱼拔栓开门")
	game.enter("A4_03")
	var orange: Area2D = game.room.by_kind.Orange[0]
	game.player._set_health(2)
	game.player._respawn_at(orange.position + Vector2.DOWN * game.player.body_rect().size.y / 2)
	await ticks()
	game.player.try_eat_orange()
	await ticks()
	check(game.temp_collected.has(FRUIT) and not orange.visible, "实际拾取橘子")
	game.set_crt_mode(0)
	var prior := Store.read_save(WORLD, slot)
	check(not prior.is_empty() and prior.checkpoint_room == "A4_01" and prior.crt_index == 0
		and FRUIT not in prior.saved_collected and CHANNEL not in prior.saved_unlocked_channels, "改滤镜只写已提交快照")
	var feet := await attune("A1_03")
	game.cycle_crt_mode()
	game.cycle_crt_mode()
	var visited: Dictionary = game.minimap._visited.duplicate(true)
	var altars: Dictionary = game.minimap._altars.duplicate()
	check(visited.get("A4_03", {}).has(Vector2i.RIGHT) and altars.has("A1_03"), "跨屏探索与新祭坛标记")
	game.free()

	start_game(true)
	check(game.current == "A1_03" and game.checkpoint_room == game.current
		and game.player.position == feet and game.checkpoint_spawn == feet, "重建场景精确恢复祭坛脚底")
	check(game.player.shrimp_unlocked and game.player.puffer_unlocked and game.player.octopus_unlocked,
		"重建场景恢复三灵")
	check(game.minimap._visited == visited and game.minimap._altars == altars, "重建场景恢复迷雾和祭坛")
	check(game.crt_index == 2 and is_equal_approx(game.crt_mat.get_shader_parameter("intensity"),
		game.CRT_PRESETS[2]), "恢复 CRT 档位和着色器参数")
	game.enter("A4_02")
	check(game.saved_unlocked_channels.has(CHANNEL) and game.room.by_kind.Gate[0].collision_layer == 0,
		"恢复已解锁通道和闸门碰撞")
	game.enter("A4_03")
	check(game.saved_collected.has(FRUIT) and game.hud.orange_lit
		and not game.room.by_kind.Orange[0].visible, "恢复永久橘子和 HUD 图标")
	game.override_path = sandbox.path_join("other.json")
	game.switch_world(game.Loader.SAMPLE)
	check(game.current == "R01" and not game.player.shrimp_unlocked and game.collected.is_empty()
		and game.minimap.get_visited_count() == 1, "切换世界使用独立进度")
	game.override_path = slot
	game.switch_world(Store.normalize_world(WORLD))
	check(game.current == "A1_03" and game.checkpoint_spawn == feet and game.minimap._visited == visited
		and game.minimap._altars == altars, "切回世界保留已恢复的屏格与祭坛")
	game.free()

	var committed := FileAccess.get_file_as_bytes(slot)
	var state := Store.read_save(WORLD, slot)
	check(not state.is_empty() and state.schema_version == Store.SCHEMA_VERSION, "版本化 JSON")
	check(Store.write_save(WORLD, {}, slot) != OK and FileAccess.get_file_as_bytes(slot) == committed,
		"写入无效快照保留上一份有效存档")
	start_game(false)
	check(not game.save_enabled, "无头实例默认禁止磁盘存档")
	clean_start()
	await attune("A1_03")
	game.cycle_crt_mode()
	game.reset_save_and_restart()
	check(FileAccess.get_file_as_bytes(slot) == committed, "默认无头模式忽略已有槽，触坛、改滤镜与清档均不改盘")
	var fixture: Dictionary = game.rooms
	game.free()

	# 用临时世界标识验证默认槽派生路径，不接触正式世界的玩家槽。
	game = MAIN.instantiate()
	game.source_path = sandbox.path_join("headless.world")
	root.add_child(game)
	game.watcher.set_process(false)
	game._load_world(fixture)
	var unused_slot := Store.path_for_world(game.source_path)
	check(not FileAccess.file_exists(unused_slot), "新的临时世界尚无默认槽")
	await attune("A1_03")
	check(not FileAccess.file_exists(unused_slot), "未传 override 的无头模式也不会创建玩家文件")
	game.free()
	if FileAccess.file_exists(unused_slot):
		DirAccess.remove_absolute(unused_slot)

	start_game(true)
	game.picker.open_picker()
	var restart: Button = game.picker.world_bar.get_child(-1)
	check(restart.text == "清档重来", "开发面板顶部清档入口")
	restart.pressed.emit()
	check(not paused and not game.picker.is_open, "按下清档按钮后回到游戏")
	clean_start()
	check(not FileAccess.file_exists(slot), "清档删除文件")
	game.free()
	for invalid in ["{broken", "[]", '{"schema_version":1}', '{"schema_version":999}']:
		var file := FileAccess.open(slot, FileAccess.WRITE)
		file.store_string(invalid)
		file.close()
		check(Store.read_save(WORLD, slot).is_empty(), "损坏或不支持的存档安全返回空字典")
	start_game(true)
	clean_start()
	game.free()
	state.checkpoint_room = "removed_room"
	check(Store.write_save(WORLD, state, slot) == OK, "写入已删除房间的旧快照")
	start_game(true)
	clean_start()
	game.reset_save_and_restart()
	game.free()
	check(DirAccess.get_files_at(sandbox).is_empty() and DirAccess.remove_absolute(sandbox) == OK,
		"沙盒和临时文件清理完毕")
	audio.stop_all()
	audio.clips = catalog
	await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "孤儿节点数回到基线")
	if not failed:
		print("SAVE_STORE_ALL_PASS")
	quit(1 if failed else 0)
