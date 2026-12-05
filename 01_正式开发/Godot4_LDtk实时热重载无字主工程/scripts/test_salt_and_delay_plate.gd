extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

var game
var hero
var room
var failed := false
var hit: Object

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	if not ok:
		failed = true
		printerr("SALT_AND_DELAY_PLATE_FAIL ", detail)
	return ok

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if check(game.rooms.has("A2_01"), "未载入正式 A2_01"):
		game.enter("A2_01")
		hero = game.player
		room = game.room
		await salt_and_raft()
		await delay_plate()
	hit = null
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "残留孤儿节点")
	if not failed:
		print("SALT_AND_DELAY_PLATE_PASS")
	quit(1 if failed else 0)

func salt_and_raft() -> void:
	var salt: CharacterBody2D = room.by_kind.Salt[0]
	var raft: AnimatableBody2D = room.by_kind.AcidRaft[0]
	var origin: Vector2 = raft.get_meta("origin")
	var start := salt.position
	hero._respawn_at(start + Vector2(-24, 8))
	await ticks(8)
	hero.shot_impact.connect(func(target, _point): hit = target, CONNECT_ONE_SHOT)
	hero._fire(Vector2.RIGHT, false, 1.0 / Engine.physics_ticks_per_second)
	if not check(hit == salt and salt.visible and not room.channels.has("acid1")
			and raft.position == origin, "干岸命中盐块时应保持可见，酸筏应静止"):
		return
	var slid_on_land := false
	var touching_last_frame := false
	for i in 60:
		await physics_frame
		var bounds := Rect2(salt.position - Vector2(8, 8), Vector2(16, 16))
		var touching := false
		for acid: Rect2 in room.grid.acid_bounds:
			touching = touching or acid.intersects(bounds, true)
		if not salt.visible:
			if not check(touching, "盐块未接触酸区就消失"):
				return
			break
		if not check(not touching_last_frame, "盐块接触胃酸后未在物理帧中立即溶解"):
			return
		touching_last_frame = touching
		if not check(raft.position == origin and not room.channels.has("acid1"), "酸筏提前启动"):
			return
		slid_on_land = slid_on_land or (not touching and salt.position.x > start.x + 1.0)
	if not check(slid_on_land and not salt.visible and salt.collision_layer == 0
			and room.channels.has("acid1"), "实弹应推动干岸盐块滑行，入酸后解除碰撞并激活 acid1"):
		return
	var previous := origin.y
	var intermediate := false
	for i in 120:
		await physics_frame
		var y := raft.position.y
		if not check(is_equal_approx(raft.position.x, origin.x) and y <= previous + 0.001
				and previous - y < 3.0 and y >= origin.y - 64.001, "酸筏移动轴、步长或方向异常"):
			return
		intermediate = intermediate or (y < origin.y - 1 and y > origin.y - 63)
		previous = y
	check(intermediate and is_equal_approx(raft.position.y, origin.y - 64), "酸筏未平滑上升 64 px")

func fixture(kind: String, id: String, center: Vector2, fields: Dictionary) -> Node2D:
	room.make_entity({"__identifier": kind, "iid": id, "px": [center.x, center.y],
		"__pivot": [0.5, 0.5], "fieldInstances": Tiled.field_instances(fields)}, Vector2.ZERO)
	return room.entities[id]

func delay_plate() -> void:
	var gate := fixture("Gate", "test_gate", Vector2(148, 200),
		{"channel": "delay", "requires_plates": 2}) as StaticBody2D
	var plate := fixture("Plate", "test_plate", Vector2(72, 200),
		{"channel": "delay", "linked_gate": {"entityIid": "test_gate"}, "hold_seconds": 1.5}) as Area2D
	fixture("Plate", "crate_plate", Vector2(112, 200), {"channel": "delay", "linked_gate": null})
	fixture("Crate", "test_crate", Vector2(112, 200), {})
	var glow := plate.get_node("Glow") as Sprite2D
	var idle := glow.self_modulate
	hero._respawn_at(Vector2(48, 208))
	await ticks(4)
	if not check(gate.visible and gate.collision_layer != 0, "单块骨箱压板不足以开启双板闸门"):
		return
	hero._respawn_at(Vector2(72, 208))
	await ticks(4)
	check(gate.visible and gate.collision_layer != 0, "第二块压板的光没到门口应保持关闭")
	await ticks(18)
	if not check(plate.overlaps_body(hero) and not gate.visible and gate.collision_layer == 0,
			"玩家和骨箱分别踩下两板应开门"):
		return
	hero._respawn_at(Vector2(48, 208))
	await ticks(roundi(0.8 * Engine.physics_ticks_per_second))
	if not check(not plate.overlaps_body(hero) and plate.get_meta("down", false) and not gate.visible
			and gate.collision_layer == 0 and glow.self_modulate.a > idle.a, "离板 0.8 秒应亮灯并保持开门"):
		return
	var brightness := glow.self_modulate.a
	await ticks(4)
	check(not is_equal_approx(brightness, glow.self_modulate.a), "倒计时微光未脉动")
	await ticks(roundi(0.9 * Engine.physics_ticks_per_second) - 4)
	check(not plate.get_meta("down", true) and gate.visible and gate.collision_layer != 0
		and glow.self_modulate == idle, "离板 1.7 秒应熄灯并恢复闸门碰撞")
