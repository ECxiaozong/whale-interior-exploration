extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var game
var hero
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> bool:
	if not ok:
		printerr("ACT5_WIND_URCHIN_FAIL ", msg)
		failed = true
	return ok

func ticks(count: int) -> void:
	for _i in count:
		await physics_frame

func _has_shift_cling() -> bool:
	for ev in InputMap.action_get_events("wr_cling"):
		if ev is InputEventKey and ev.physical_keycode == KEY_SHIFT:
			return true
	return false

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://" + FORMAL)
	root.add_child(game)
	game.watcher.set_process(false)
	hero = game.player
	if check(game.rooms.has("A5_04"), "A5_04 did not load"):
		await test_urchin()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0.0, "orphan_delta=%s" % orphan_delta)
	if not failed:
		print("ACT5_WIND_URCHIN_PASS orphan_delta=0")
	quit(1 if failed else 0)

func test_urchin() -> void:
	check(_has_shift_cling(), "wr_cling must include KEY_SHIFT")
	game.enter("A5_04")
	await ticks(4)
	check(game.room.by_kind.get("RollingUrchin", []).is_empty(), "A5_04 should not use legacy RollingUrchin")
	var ctrls: Array = game.room.by_kind.get("Act5WindUrchin", [])
	# 两个发射点共用挡风板，各自管理生成周期和右腔上限。
	if not check(ctrls.size() == 2, "A5_04 的两个海胆发射点应均已加载"):
		return
	check(ctrls[0].spawn_origin != ctrls[1].spawn_origin, "两个发射点不能重合")
	for source in ctrls:
		check(source.channel == "wind_gate" and source.urchins.size() == 1, "初始各生成一只海胆")
	var ctrl = ctrls[0]
	check(not ctrl.is_baffle_closed(), "wind_gate starts open")
	if not check(ctrl.urchins.size() == 1, "initial urchin spawned"):
		return
	var u0 = ctrl.urchins[0]
	var x0: float = u0.position.x
	check(u0.mode == "left" and (is_equal_approx(u0.lane_y, 88.0) or is_equal_approx(u0.lane_y, 104.0)),
		"initial urchin spawns in top or bottom corridor lane")
	ctrl.tick_controller(1.0, hero)
	check(u0.position.x < x0 - 40.0, "open mode blows urchin left")

	# 5.0 more seconds reaches the 6s spawn interval -> 2nd urchin spawns.
	for _s in 50:
		ctrl.tick_controller(0.1, hero)
	check(ctrl.urchins.size() == 2, "6s spawn interval adds a second urchin (got %d)" % ctrl.urchins.size())

	# Advance enough time for u0 to pass despawn_x (80.0).
	for _s in 30:
		ctrl.tick_controller(0.1, hero)
	await process_frame
	check(not is_instance_valid(u0), "left urchin despawns cleanly past despawn_x=80")

	# Clear and verify random spawn covers both corridor lanes.
	for u in ctrl.urchins:
		if is_instance_valid(u):
			u.queue_free()
	ctrl.urchins.clear()
	var lanes := {}
	for _i in 24:
		var u = ctrl.spawn_now()
		lanes[int(roundf(u.lane_y))] = true
	check(lanes.has(88) and lanes.has(104), "random spawn hits both top(88) and bottom(104) lanes")
	for u in ctrl.urchins:
		u.queue_free()
	ctrl.urchins.clear()

	# Already-exited corridor urchin keeps flying left even after baffle closes.
	var outer = ctrl.spawn_now(0)
	outer.position.x = 260.0
	var sw = game.room.entities["48"]
	sw.trigger_switch(true)
	await ticks(2)
	check(ctrls.all(func(c): return c.is_baffle_closed()), "wind_gate switch phase 1 closes both baffles")
	var looper = ctrl.spawn_now(1)
	check(looper != null and looper.mode == "loop", "closed baffle spawns loop urchin in right chamber")
	var p_start: Vector2 = looper.position
	for _s in 12:
		ctrl.tick_controller(0.1, hero)
	check(looper.position != p_start and looper.position.x >= 400.0 and looper.position.y <= 112.0,
		"loop urchin orbits clockwise inside right chamber")
	for _s in 45:
		ctrl.tick_controller(0.1, hero)
	await process_frame
	check(not is_instance_valid(outer), "already-exited corridor urchin still exits past despawn_x")

	# Cap at 5 in right chamber across many 6s intervals.
	for _c in 8:
		for _s in 60:
			ctrl.tick_controller(0.1, hero)
	check(ctrl.loop_urchin_count() == 5 and ctrl.urchins.size() == 5,
		"right chamber caps strictly at 5 urchins (got %d)" % ctrl.loop_urchin_count())

	# Re-opening wind_gate keeps high-orbit urchins looping until descending to corridor height (y >= 80).
	var high_u = ctrl.urchins[0]
	high_u.position = Vector2(420.0, 56.0)
	high_u.mode = "loop"
	sw.trigger_switch(true)
	await ticks(2)
	check(ctrls.all(func(c): return not c.is_baffle_closed()), "toggling switch reopens both baffles")
	ctrl.tick_controller(0.1, hero)
	check(high_u.mode == "loop" and high_u.position.x >= 400.0,
		"high-orbit urchin stays looping until reaching corridor height")
	for _s in 30:
		ctrl.tick_controller(0.1, hero)
	check(ctrl.urchins.all(func(u): return u.mode == "left"), "all looped urchins release left after reaching corridor")

	# Player contact deals urchin poke damage.
	var probe = ctrl.urchins[0]
	var hp_before: int = hero.half_hearts
	hero._respawn_at(probe.global_position + Vector2(0.0, 6.0))
	ctrl.tick_controller(0.016, hero)
	check(hero.half_hearts == hp_before - 1, "contact with Act5WindUrchin damages player")
	await ticks(4)
