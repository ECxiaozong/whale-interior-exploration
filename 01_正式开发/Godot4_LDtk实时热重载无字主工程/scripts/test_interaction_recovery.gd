## @playthrough_test
extends SceneTree
## 在四处真实交互交界按 E。用独立存档核对奖励、钥匙和脱困，禁止触碰玩家存档。
const Store := preload("res://scripts/save_store.gd")
const World := preload("res://scripts/ldtk_world_loader.gd")
var slot := "user://interaction-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("INTERACTION_FAIL ", detail)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)

func start() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(World.FORMAL_WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)

func verify_interaction(id: String, entry: String, first: String, last: String) -> void:
	game.enter(id, entry)
	var hero = game.player
	await ticks(38)
	var direction := &"wr_right" if id == "A5_02B" else &"wr_left"
	if not first.is_empty():
		var initial = game.room.entities[first]
		Input.action_press(direction)
		for i in 70:
			await ticks(1)
			if initial.can_interact(hero) and absf(hero.position.x - initial.position.x) <= 5:
				break
		Input.action_release(direction)
		await tap(KEY_E)
		await ticks(12)
		direction = &"wr_left" if id == "A5_02B" else &"wr_right"
	var lever = game.room.entities[last]
	var previous: float = hero.gravity_sign
	var before: String = game.checkpoint_room
	Input.action_press(direction)
	for i in 30:
		await ticks(1)
		if lever.can_interact(hero) and (hero.nearby_altar() != null or hero.nearby_orange() != null):
			break
	Input.action_release(direction)
	check(lever.can_interact(hero) and (hero.nearby_altar() != null or hero.nearby_orange() != null),
		id + " 必须实走到双目标范围")
	check(hero.interaction_target() == lever, id + " 显示拨杆提示")
	await tap(KEY_E)
	check(hero.gravity_sign == -previous, id + " 翻面一次")
	# ANTI_CHEESE: 单键翻面不应顺带存档，满血不应误食。
	check(game.collected.is_empty() and game.checkpoint_room == before, id + " 一次只执行一个动作")

func verify_box_retry() -> void:
	game.enter("A1_02", "from_a1_03_e")
	await ticks(8)
	var crate = game.room.by_kind.Crate[0]
	var origin: Vector2 = crate.get_meta("origin")
	Input.action_press(&"wr_right")
	for frame in 240:
		await ticks(1)
		if crate.position.x > origin.x + 5:
			break
	Input.action_release(&"wr_right")
	await ticks(9)
	check(crate.position.x > origin.x + 4 and not game.room.entities["35"].get_meta("down", false),
		"实推骨箱尚未落槽")
	var trial: Vector2 = crate.position
	await tap(KEY_R)
	check(crate.position.distance_to(trial) < 1, "按 R 不回退推箱")
	game.enter("A1_03")
	game.enter("A1_02", "from_a1_03_e")
	check(game.room.by_kind.Crate[0].position.distance_to(origin) < 1, "离房后试摆箱复位")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	start()
	game._special_orange(game.room.entities["16"])
	game.free()
	start()
	check(game.current == "A1_01" and game.room.entities["16"].collision_layer == 0,
		"首次存档前的收藏重启仍在，未跳到假祭坛")
	await verify_interaction("A5_03", "from_A5_18", "105", "106")
	await verify_interaction("A5_16", "from_A5_04", "8", "7")
	await verify_interaction("A5_02B", "from_A5_07", "37", "27")
	await verify_interaction("A5_20", "from_A5_19", "", "11")
	var old_room: int = game.room.get_instance_id()
	await tap(KEY_R)
	check(game.room.get_instance_id() == old_room and not InputMap.has_action("wr_reset"), "R 不应重进房间")
	await verify_box_retry()
	game.enter("A5_16")
	var chest = game.room.by_kind.KeyChest[0]
	game.room.grant_key(chest.channel, chest.position, true)
	game.enter("A5_18")
	check(game.room.consume_key(game.room.by_kind.KeyDoor[0].channel) == null, "默认钥匙不可串房")
	game.enter("A5_16")
	check(game.room.consume_key(game.room.by_kind.KeyDoor[0].channel) != null, "回房后仍能用原钥匙")
	game.enter("A1_02")
	game._altar(game.room.by_kind.Altar[0])
	game.enter("A2_28")
	game._orange(game.room.entities["27"])
	game.enter("A2_27")
	game.enter("A2_28")
	check(not game.room.entities["27"].visible and game.room.entities["28"].visible, "两个补给分开记账")
	await tap(KEY_ESCAPE)
	check(paused and game.pause_menu.is_open(), "暂停菜单")
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(not paused and game.current == "A1_02" and not game.death_pending and game.player.is_physics_processing(),
		"入口重试房也能主动回到祭坛并恢复操作")
	check(game.collected.is_empty() and game.saved_special_oranges.has("1"), "回祭坛只回滚临时收集")
	game.free()
	Store.clear_save(World.FORMAL_WORLD, slot)
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出不残留节点")
	if failures == 0:
		print("INTERACTION_RECOVERY_PASS")
	quit(int(failures > 0))
