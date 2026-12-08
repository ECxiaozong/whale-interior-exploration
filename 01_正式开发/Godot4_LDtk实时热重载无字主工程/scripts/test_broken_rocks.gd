extends SceneTree

const Store := preload("res://scripts/save_store.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const CELL := Vector2i(19, 16)
var slot := "user://test_rocks_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("BROKEN_ROCKS_FAIL ", message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func start() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.save_enabled = true
	game.override_path = slot
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(4)

func break_rock() -> void:
	game.player.shrimp_unlocked = true
	game.player._respawn_at(Vector2(328, 272))
	await ticks(10)
	game.player._shot_aim = Vector2.LEFT
	await ticks(30)
	check_rock(false)

func check_rock(present: bool) -> void:
	var grid = game.room.grid
	check((grid.terrain.get_cell_source_id(CELL) >= 0) == present, "贴图与破碎状态一致")
	check(grid.solids.any(func(r: Rect2): return r.has_point(Vector2(312, 264))) == present, "碰撞与贴图一致")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await start()
	await break_rock()
	game.enter("A1_S2", "from_secret_east")
	game.enter("A1_01", "from_secret_west")
	check_rock(true)
	await break_rock()
	var reset := InputEventAction.new()
	reset.action = &"wr_reset"
	reset.pressed = true
	game.player.handle_action(reset)
	await ticks(4)
	check_rock(true)
	await break_rock()
	game._load_world(game.rooms)
	check_rock(false)
	check(Store.read_save(WORLD, slot).get("broken_rocks", {}).is_empty(), "未触坛不能提交")
	game.player._die()
	await ticks(5)
	check_rock(true)
	await break_rock()
	game.enter("A1_02", "from_west")
	game.player._respawn_at(game.room.by_kind.Altar[0].get_node("Spawn").global_position)
	await ticks(6)
	var saved := Store.read_save(WORLD, slot)
	check(saved.get("broken_rocks", {}).has("A1_01"), "异房祭坛提交")
	game.free()
	await start()
	game.enter("A1_01", "from_east")
	check_rock(true)
	await break_rock()
	var edited: Dictionary = game.rooms.duplicate(true)
	for layer in edited.A1_01.layerInstances:
		if layer.__identifier == "Terrain":
			layer.intGridCsv[CELL.y * layer.__cWid + CELL.x] = 1
	game._load_world(edited)
	check_rock(true)
	check(not game.broken_rocks.A1_01.has(CELL), "换成硬墙应丢弃过期记录")
	game.reset_save_and_restart()
	check(game.saved_broken_rocks.is_empty(), "重开清除旧记录")
	game.free()
	saved.erase("broken_rocks")
	check(Store.write_save(WORLD, saved, slot) == OK, "兼容没有碎岩字段的旧档")
	await start()
	game.enter("A1_01", "from_east")
	check_rock(true)
	game.free()
	Store.clear_save(WORLD, slot)
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出无孤儿节点")
	if failures == 0:
		print("BROKEN_ROCKS_PASS")
	quit(0 if failures == 0 else 1)
