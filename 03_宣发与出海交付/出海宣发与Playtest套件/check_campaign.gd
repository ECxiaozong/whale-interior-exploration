extends SceneTree
## 从导出的 PCK 加载全部房间，检查玩家入口。只验资源与程序，不代替按键实走。
var game
var failed := false

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("CAMPAIGN_FAIL ", reason)

func tap(key: Key, reset := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.shift_pressed = reset
	event.ctrl_pressed = reset
	event.pressed = true
	game._input(event)
	event.pressed = false
	game._input(event)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	game.title_enabled = true
	game.override_path = "user://export-check-%d.json" % OS.get_process_id()
	root.add_child(game)
	current_scene = game
	var rooms: Dictionary = game.rooms
	var qa := OS.get_cmdline_user_args().has("--qa")
	expect(OS.has_feature("qa_tools") == qa, "测试功能与目标包不匹配")
	expect(OS.has_feature("five_act") and not game.watcher.is_processing(), "未进入正式模式")
	expect(game.current == "A1_01" and game.title_screen.visible, "起始房或标题被启动参数覆盖")
	expect(rooms.has_all(["A1_01", "A2_05", "A3_08", "A4_21", "A5_16", "A5_21"])
		and not rooms.has("A5_01") and not rooms.has("A6_01"), "五幕世界不完整")
	if not failed:
		game.title_screen.close_all()
		if qa:
			tap(KEY_TAB)
			var tools = game.picker
			expect(tools != null and tools.is_open and paused, "Tab 测试面板")
			if tools != null:
				expect(tools.show_room_tag and game.player.debug_invincible and game.player.debug_all_skills, "测试功能默认值")
				tools.world_bar.get_child(3).pressed.emit()
				expect(tools.room_grid.get_child_count() > 0 and tools.room_grid.get_child_count() < rooms.size(), "分幕选房")
				for room_button in tools.room_grid.get_children():
					expect(room_button.text.contains("A3_"), "第三幕筛选混入 " + room_button.text)
				tools.close_picker()
				tap(KEY_M)
				expect(game.minimap.is_open() and game.minimap.warp_to_room("A2_13") and game.current == "A2_13", "全图选房")
		else:
			expect(not game.player.debug_invincible and not game.player.debug_all_skills, "正式包意外开启作弊")
			var revision: int = game.revision
			for key in [KEY_TAB, KEY_F1, KEY_F2, KEY_F3]:
				tap(key)
			tap(KEY_R, true)
			tap(KEY_M)
			var map = game.minimap
			expect(game.picker == null and not game.patterns and game.revision == revision, "开发入口未关闭")
			expect(map.is_open() and not map.reveal_all_rooms and not map.warp_to_room("A5_17"), "地图跳关")
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = map._canvas.project(map._rooms["A1_01"].bounds).get_center()
			click.pressed = true
			game._input(click)
			expect(map.is_open() and game.current == "A1_01", "点击已探索房间触发跳转")
			map.set_open(false)
		for id in rooms:
			game.enter(id)
			expect(game.current == id, str(id))
			await process_frame
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.25).timeout
	if not failed:
		print("CAMPAIGN_PASS ", rooms.size())
	quit(1 if failed else 0)
