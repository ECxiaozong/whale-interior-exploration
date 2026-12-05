extends SceneTree
const Deferred := preload("res://scripts/deferred_exits.gd")
const Fields := preload("res://scripts/tiled_world_loader.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var dest := {"fieldInstances":Fields.field_instances({"act":1, "defer_cross_act":true}), "layerInstances":[]}
	var source := {"fieldInstances":Fields.field_instances({"act":2}), "layerInstances":[
		{"__identifier":"Entities","entityInstances":[{"__identifier":"ExitDoor", "iid":"a",
		"fieldInstances":Fields.field_instances({"target_room":"dest"}), "px":[8,8], "__pivot":[0.5,0.5], "width":16, "height":16}]},
		{"__identifier":"Terrain","__cWid":1,"__cHei":1,"intGridCsv":[0]}]}
	var snapshot := {"src":source, "dest":dest}
	var rooms := snapshot.duplicate()
	Deferred.apply(rooms)
	var ok: bool = rooms.src.layerInstances[0].entityInstances.is_empty() and rooms.src.layerInstances[1].intGridCsv == [1]
	# 原始快照不变。解封后，原出口与开口必须一起恢复。
	dest.fieldInstances = Fields.field_instances({"act":1})
	rooms = snapshot.duplicate()
	Deferred.apply(rooms)
	ok = ok and rooms.src.layerInstances[0].entityInstances.size() == 1 and rooms.src.layerInstances[1].intGridCsv == [0]
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://").path_join("../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world").simplify_path()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if Fields.fields(game.rooms.A1_07.fieldInstances).get("defer_cross_act", false):
		game.enter("A2_01", "start")
		Input.action_press("wr_left")
		for i in 60:
			await physics_frame
		Input.action_release("wr_left")
		ok = ok and game.current == "A2_01" and game.player.is_on_floor()
		var start: float = game.player.position.x
		Input.action_press("wr_right")
		for i in 16:
			await physics_frame
		Input.action_release("wr_right")
		ok = ok and game.player.position.x > start + 16
		ok = ok and game.room.by_kind.ExitDoor.any(func(e): return e.get_meta("fields").target_room == "A2_02")
	game.free()
	root.get_node("AudioManager").stop_all()
	var drained := Time.get_ticks_msec() + 300
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drained:
		await process_frame
	ok = ok and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == before
	print("DEFERRED_EXITS_PASS" if ok else "DEFERRED_EXITS_FAIL")
	quit(0 if ok else 1)
