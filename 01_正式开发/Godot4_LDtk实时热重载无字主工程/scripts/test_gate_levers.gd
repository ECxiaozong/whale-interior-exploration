extends SceneTree
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("GATE_LEVERS_FAIL ", message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func push(action: String, frames: int) -> void:
	Input.action_press(action)
	await ticks(frames)
	Input.action_release(action)
	await ticks(2)

func set_e(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(4)
	game.enter("A1_05", "from_east")
	var p = game.player
	var kinds: Dictionary = game.room.by_kind
	var back = kinds.ToggleSwitch[1]
	p._respawn_at(back.position + Vector2(16, 8))
	await ticks(6)
	await push("wr_left", 12)
	check(p.position.x < back.position.x and back.phase == 0 and kinds.Gate[0].visible,
		"穿过回程杆不按 E，闸门保持关闭")
	p._respawn_at(back.position + Vector2(24, 8))
	await ticks(6)
	set_e(true)
	await ticks(2)
	await push("wr_left", 12)
	check(back._in_range and back.phase == 0, "在范围外按住 E 再走近，仍须松开重按")
	set_e(false)
	await ticks(2)
	set_e(true)
	await ticks(18)
	set_e(false)
	check(not kinds.Gate[0].visible and back.phase == 1 and back._light.energy == 0, "回程拉杆单独开门后放平熄灭")
	check(not back.can_interact(p) and not back.interact_now(p), "已锁定的回程杆无法再次交互")
	p._respawn_at(Vector2(460,192))
	await ticks(25)
	check(not back.trigger_switch() and not kinds.Gate[0].visible, "松开或再次碰触不能关门")
	game.reset_save_and_restart()
	game.enter("A1_05", "from_west")
	kinds = game.room.by_kind
	back = kinds.ToggleSwitch[1]
	var switch = kinds.ToggleSwitch[0]
	var plate = kinds.Plate[0]
	var link = plate.get_node("WeightLink")
	check(plate.get_meta("size").x >= 3 * kinds.Crate[0].get_meta("size").x, "箱底两侧露出承盘")
	check(switch.position.x == 128, "换色杆应在四格单向台中央")
	p._respawn_at(Vector2(128, 208))
	await ticks(6)
	p._jump_requested = true
	await ticks(48)
	check(switch.phase == 0 and absf(p.position.y - 176) < 1, "从下方跳上拉杆不能翻档")
	p._respawn_at(Vector2(150, 208))
	await ticks(6)
	p._jump_requested = true
	await ticks(48)
	await push("wr_left", 22)
	check(switch.phase == 0 and p.position.x < switch.position.x, "向左穿过换色杆不按 E 不翻档")
	p.shrimp_unlocked = true
	game.room.on_shot(null, switch.position)
	check(switch.phase == 0, "远程射击不能翻档")
	await push("wr_right", 16)
	check(switch.phase == 0 and p.position.x > switch.position.x and switch._in_range, "向右穿过换色杆只显示提示")
	set_e(true)
	await ticks(2)
	check(switch.phase == 1 and not link.down and kinds.Gate[0].visible, "承台先虚化，落箱未触板不开门")
	for i in 60:
		if link.down:
			break
		await physics_frame
	check(link.down and kinds.Crate[0].position.y >= 134 and kinds.Gate[0].visible, "触板后传光，骨栅暂时保持")
	await ticks(25)
	check(not kinds.Gate[0].visible and back.phase == 1 and switch.phase == 1, "光抵达开门，长按 E 不重复拨杆")
	set_e(false)
	await ticks(2)
	set_e(true)
	await ticks(2)
	check(switch.phase == 0, "原地重新按 E 拨回蓝档")
	set_e(false)
	await ticks(2)
	set_e(true)
	await ticks(2)
	set_e(false)
	check(switch.phase == 1, "原地再按 E 拨回橙档")
	game.enter("A1_06","from_west")
	game.enter("A1_05","from_east")
	kinds = game.room.by_kind
	link = kinds.Plate[0].get_node("WeightLink")
	check(link.down and link.elapsed == link.TRAVEL and not kinds.Gate[0].visible and kinds.ToggleSwitch[1].phase == 1, "回房当帧恢复终态，不重播")
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出无孤儿节点")
	if failures == 0:
		print("GATE_LEVERS_PASS")
	quit(0 if failures == 0 else 1)
