extends SceneTree

const Link := preload("res://scripts/switch_link_fx.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0
var open_sounds := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("SWITCH_LINK_FAIL ", message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func pulses(room: Node) -> Array:
	return room.get_children().filter(func(child): return child is Link)

func orthogonal(pulse: Link) -> bool:
	var path := pulse.path
	for i in range(1, path.size()):
		var step := (path[i] - path[i - 1]).abs()
		if step != Vector2.RIGHT and step != Vector2.DOWN:
			return false
	return path[0] == pulse.start and path[-1] == pulse.destination

func check_arrival(pulse: Link) -> void:
	var gate := pulse.target
	var before := open_sounds
	check(pulse.age < pulse.travel, "开门前应能看到光在路上")
	for i in 40:
		if pulse.age >= pulse.travel:
			check(open_sounds == before + 1, "抵达时只播一次开门声")
			check(not gate.visible and gate.collision_layer == 0 and pulse.response() == Link.MINT,
				"光到门口的同一帧开门并解除碰撞")
			return
		check(open_sounds == before and gate.visible and gate.collision_layer == 1, "光未抵达，门体和碰撞都保持")
		await physics_frame
	check(false, "信号未到达")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var g = load("res://scenes/main.tscn").instantiate()
	g.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	g.save_enabled = false
	root.add_child(g)
	current_scene = g
	g.watcher.set_process(false)
	root.get_node("AudioManager").effect_played.connect(func(id):
		if id == "gate_open":
			open_sounds += 1)
	await ticks(4)
	g.enter("A1_02", "from_west")
	g.player._respawn_at(Vector2(360,128))
	await ticks(6)
	var active := pulses(g.room)
	check(active.size() == 1, "普通压板只提示对应门")
	if active.size() == 1:
		var pulse: Link = active[0]
		check(orthogonal(pulse), "开门脉冲逐像素直角转弯")
		check(pulse.target.get_meta("fields").channel == "a1_02_echo" and pulse.response() == Link.AMBER,
			"双板未齐不应显示成功")
		check(pulse.exposure(pulse.target.position) < 0.01, "未探索暗室不能照出门")
	await ticks(78)
	check(pulses(g.room).is_empty(), "持续踩住不重复传光")
	g.room.by_kind.Crate[0].position = Vector2(904,216)
	g.room.update_gates()
	active = pulses(g.room)
	check(active.size() == 1, "骨箱落槽开始传光")
	if active.size() == 1:
		await check_arrival(active[0])
	g.enter("A1_05", "from_west")
	g.enter("A1_02", "from_east")
	await ticks(4)
	active = pulses(g.room)
	check(active.size() == 1 and active[0].held_by != null and not active[0].flash_source
		and active[0].age >= active[0].travel + Link.ARRIVAL, "切房只恢复持续流光")
	await ticks(78)
	check(pulses(g.room).size() == 1, "箱子持续压住不熄灭")
	if pulses(g.room).size() == 1:
		var stream: Link = pulses(g.room)[0]
		check(orthogonal(stream), "持续流光逐像素直角转弯")
		var plate := stream.held_by
		var gate := stream.target
		plate.get_meta("fields").hold_seconds = 0.5
		await ticks(3)
		g.room.by_kind.Crate[0].position = Vector2(860,200)
		await ticks(15)
		check(not gate.visible and Link.charge(plate) > 0 and Link.charge(plate) < 1, "延时期间渐暗")
		await ticks(25)
		check(gate.visible and pulses(g.room).is_empty(), "延时结束断光关门")
		plate.get_meta("fields").hold_seconds = 0.0
		g.room.by_kind.Crate[0].position = Vector2(904,216)
		await ticks(3)
		check(gate.visible and pulses(g.room).size() == 1, "短踩开始传光")
		g.room.by_kind.Crate[0].position = Vector2(860,200)
		for i in 22:
			await physics_frame
			check(gate.visible and gate.collision_layer == 1, "中途卸压不能误开")
		check(gate.visible and pulses(g.room).is_empty(), "普通持续门松开断光")
		# 同一落槽改成常开门后，短踩必须把已经发出的信号送完。
		gate.get_meta("fields").momentary = false
		g.room.by_kind.Crate[0].position = Vector2(904,216)
		await ticks(3)
		active = pulses(g.room)
		g.room.by_kind.Crate[0].position = Vector2(860,200)
		check(active.size() == 1 and active[0].held_by == null, "常开门短踩锁存")
		if active.size() == 1:
			await check_arrival(active[0])
	g.enter("A1_05", "from_west")
	g.player._respawn_at(Vector2(110,176))
	await ticks(5)
	Input.action_press("wr_right")
	await ticks(16)
	Input.action_release("wr_right")
	var tide = g.room.by_kind.ToggleSwitch[0]
	check(tide.phase == 0 and pulses(g.room).is_empty(), "走过换色杆不会拨杆")
	check(tide.interact_now(g.player), "靠近换色杆后交互")
	active = pulses(g.room)
	check(active.is_empty() and tide.phase == 1, "拨杆换色不画连线")
	var wire = g.room.by_kind.Plate[0].get_node("WeightLink")
	var before := open_sounds
	for i in 44:
		await physics_frame
		var arrived: bool = wire.elapsed >= wire.TRAVEL
		check(wire.gate.visible != arrived and wire.gate.collision_layer == int(not arrived)
			and open_sounds == before + int(arrived), "落箱承盘到达、开门、音效同步")
	check(not g.room.by_kind.Gate[0].visible and pulses(g.room).all(func(p): return p.target.get_meta("kind") != "Gate"),
		"专用承盘不重复叠加普通联动")
	await ticks(35)
	check(wire.down and wire.wire_strength() == 0.0, "箱子压住承盘，常开门连线熄灭")
	g.enter("A1_03", "from_south_w")
	g.room.light_candle(g.room.by_kind.PurpleCandle[0])
	active = pulses(g.room)
	check(active.size() == 1 and active[0].response() == Link.AMBER, "第一烛提示尚未开锁")
	g.room.light_candle(g.room.by_kind.PurpleCandle[1])
	g.room.update_gates()
	active = pulses(g.room)
	check(active.size() == 2, "两烛各自向门传光")
	if active.size() == 2:
		await check_arrival(active[0] if active[0].travel >= active[1].travel else active[1])
	g.enter("A1_05", "from_west")
	await ticks(6)
	wire = g.room.by_kind.Plate[0].get_node("WeightLink")
	check(not g.room.by_kind.Gate[0].visible and wire.down and wire.wire_strength() == 0.0
		and pulses(g.room).is_empty(), "回到已解锁房间，盘面仍受压但不重播")
	g.reset_save_and_restart()
	g.enter("A1_05", "from_east")
	g.player._respawn_at(g.room.by_kind.ToggleSwitch[1].position + Vector2(16, 8))
	await ticks(6)
	Input.action_press("wr_left")
	await ticks(12)
	Input.action_release("wr_left")
	var back = g.room.by_kind.ToggleSwitch[1]
	check(back.phase == 0 and pulses(g.room).is_empty(), "走过回程杆不会发出开门信号")
	check(back.interact_now(g.player), "靠近回程杆后交互")
	check(not back.interact_now(g.player), "回程杆在同一物理帧内也只能拨动一次")
	active = pulses(g.room)
	check(active.size() == 1 and active[0].target == g.room.by_kind.Gate[0]
		and orthogonal(active[0]), "回程拉杆直接开门，保留直角连线")
	if active.size() == 1:
		await check_arrival(active[0])
	g.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出无孤儿节点")
	if failures == 0:
		print("SWITCH_LINK_PASS")
	quit(0 if failures == 0 else 1)
