## @playthrough_test
extends "res://scripts/test_act3_early_flow.gd"

const Mirror := preload("res://scripts/act3_mirror_v14_fx.gd")
var puzzle: Mirror
var travelled := ""

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("ACT3_FAIL ", game.current, " ", message, " feet=", hero.position)
	return ok

# Load the shipped TMJ through the production importer, including in a worker
# checkout where the lead has not registered its neighboring rooms yet.
func start_act3(id: String, entry_id: String, bounds: Rect2i) -> bool:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	var index := {"maps": [{"fileName": "03_第三幕_肺腔/" + id + ".tmj", "x": bounds.position.x,
		"y": bounds.position.y, "width": bounds.size.x, "height": bounds.size.y}]}
	var loader := Tiled.new()
	var path := ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	var files := loader.read_dependencies(index, path)
	var levels := loader.assemble_rooms(index, files)
	if not check(levels.has(id), "production importer accepted " + id):
		return false
	game.rooms.merge(levels, true)
	game.enter(id, entry_id)
	hero.shrimp_unlocked = true
	game.room.travel.connect(func(target: String, spawn: String, _dir: Vector2, _offset: Vector2):
		travelled = target + "/" + spawn)
	await ticks(8)
	return true

func finish_act3(result: String) -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	game.free()
	await finish_playthrough_audio()
	if failures == 0:
		print(result + "_PASS")
	quit(int(failures != 0))

func x_at(cell: float) -> float:
	return (4.5 + cell) * 16

func stride(direction: int, frames: int) -> void:
	var key := &"wr_right" if direction > 0 else &"wr_left"
	Input.action_press(key)
	await ticks(frames)
	Input.action_release(key)

func march(body: Node2D, target: float, limit := 240) -> void:
	var x := x_at(target)
	var sign_x := signf(x-body.global_position.x)
	var key := &"wr_right" if sign_x > 0 else &"wr_left"
	Input.action_press(key)
	for i in limit:
		if (x-body.global_position.x)*sign_x <= 0.8 or not travelled.is_empty():
			break
		await physics_frame
	Input.action_release(key)
	check(absf(x-body.global_position.x) <= 2.4, "reach logical column " + str(target))

func leap(body: Node2D, target: float) -> void:
	jump_input()
	await ticks(7) # rise clear of the crate before applying horizontal pressure
	await march(body, target)
	await ticks(46)

func check_start_and_return() -> void:
	await ticks(30)
	for id in ["start", "from_A3_03"]:
		var marker: Vector2 = game.room.spawns[id]
		check(game.room.clear_at(marker, hero.body_rect().size) and game.room.safe_spawn(id) == marker, id + " 落点不依赖墙内纠偏")
	check(hero.is_on_floor() and absf(hero.position.x - game.room.spawns.start.x) < 0.5, "默认出生在下层地面")
	await walk(2.35, 0, 15)
	# ANTI_CHEESE: 普通形态站在风口不会自动反弹回上方房间。
	check(game.current == "A3_02" and hero.is_on_floor(), "本体可站稳风井底")
	hero.puffer_unlocked = true
	await change_form()
	for i in 180:
		if game.current != "A3_02":
			break
		await physics_frame
	if not check(game.current == "A3_01" and game.entry == "from_A3_02", "河豚借风从竖井返回肺腔入口"):
		return
	var hp: int = hero.half_hearts
	for i in 420:
		await physics_frame
		if not check(game.current == "A3_01" and hero.half_hearts == hp, "松手不会掉回竖井或受伤"):
			return
	fire_input(Vector2.LEFT)
	await ticks(45)
	await change_form()
	await ticks(45)
	check(game.current == "A3_01" and hero.is_on_floor() and hero.position.x > 4*16, "反冲离开风柱，收身落在前厅地面")

func run() -> void:
	if await start_act3("A3_02", "start", Rect2i(-512,864,1024,288)):
		await check_start_and_return()
	game.free()
	await process_frame
	travelled = ""
	if await start_act3("A3_02", "from_A3_01", Rect2i(-512,864,1024,288)):
		for node in game.room.by_kind.Act3MirrorV14:
			if node is Mirror:
				puzzle = node
		if check(is_instance_valid(puzzle), "V14 controller"):
			await traverse()
	await finish_act3("ACT3_MIRROR_V14")

func check_gate_contacts(group: String, mask: int, opened: bool) -> void:
	for gate in puzzle.gates:
		if gate.lock == group:
			check(gate.lamp_mask == mask and gate.lit == opened and (gate.solid.collision_layer == 0) == opened,
				group + " 触点灯、门闩和碰撞一致")

func traverse() -> void:
	check(puzzle.gates.size()==9,"nine visible gate headers")
	for door in puzzle.gates:
		var expected := 1 if door.lock=="G" else (4 if door.lock=="C" else 2)
		check(Mirror.INPUTS[door.lock].size()==expected,"lamp count "+door.lock)
	var twin := puzzle.twin
	# The three-cell roof mouth narrows to its western throat. Even an
	# off-center arrival must drop through to the lower lane without a ledge.
	var hull: Vector2 = hero.body_rect().size
	for offset: float in [-32.0, 0.0, 32.0]:
		var entry_feet: Vector2 = game.room.doorway_spawn("from_A3_01", "A3_01", Vector2.DOWN, Vector2(offset,0), hull)
		for y in range(16, 240, 4):
			if not check(game.room.clear_at(Vector2(entry_feet.x,y),hull), "clear vertical arrival shaft"):
				return
	var upper: CharacterBody2D = puzzle.crates[0]
	var lower: CharacterBody2D = puzzle.crates[1]
	# ANTI_CHEESE: feed out-of-order contacts to the same latch used in physics.
	var later := {"B1":true,"B2":true,"C1":true,"C2":true,"C3":true,"C4":true}
	check(Mirror.next_stage(0,later) == 0, "B cannot bypass A")
	later.erase("B2")
	check(Mirror.next_stage(1,later) == 1, "C cannot bypass B")
	for i in 4:
		var missing := later.duplicate()
		missing.erase("C" + str(i+1))
		check(Mirror.next_stage(2,missing) == 2, "missing C contact " + str(i+1))

	await ticks(420)
	check(twin.crab.frame_coords == Vector2i(5, 4) and not twin.body_sprite.visible, "idle crab fully tucked")
	await stride(1,140)
	check(twin.crab.frame_coords.y != 4, "crab emerges on movement")
	check(puzzle.stage == 0 and twin.position.x < x_at(7) and hero.position.x < x_at(13), "both A gates stop the walk")
	await march(hero,10)
	await ticks(3)
	if not check(puzzle.stage == 1, "offset pair latches A"):
		return
	check_gate_contacts("A", 3, true)
	await stride(1,160)
	# ANTI_CHEESE: the lower one-tile wall rejects walking with free space above it.
	if not check(hero.position.x < x_at(22.5) and twin.position.x < x_at(16.5), "walk cannot climb either riser"):
		return
	jump_input()
	await stride(1,110)
	check(hero.position.x > x_at(22.5) and hero.position.y < 225, "jump lands on lower wall")
	await march(hero,21)
	await ticks(30)
	if not check(puzzle.stage == 2, "B plates engage after landing together"):
		return

	check_gate_contacts("B", 3, true)
	await ticks(420)
	check(twin.crab.frame_coords == Vector2i(5, 4) and not twin.body_sprite.visible, "idle crab fully tucked")
	await stride(1,140)
	check(twin.crab.frame_coords.y != 4, "crab emerges on movement")
	var barrier := puzzle.g.position.x
	jump_input()
	await stride(1,10)
	fire_input(Vector2.DOWN)
	await stride(1,18)
	await ticks(60)
	# ANTI_CHEESE: jump and shrimp recoil against a full-height, closed G.
	if not check(not puzzle.g.lit and twin.position.x < barrier and twin.mimic_shot_seq > 0, "closed G survived real recoil"):
		return
	await march(lower,39)
	await ticks(4)
	check(puzzle.g.lit and puzzle.g.lamp_mask == 1 and puzzle.stage == 2, "only C4 is sufficient for G")
	await leap(twin,32.9)
	await leap(twin,37.4)
	await leap(hero,37.8)
	await march(upper,24.05)
	await leap(twin,22.7)
	await march(twin,17.8)
	await ticks(28)
	# The lower actor has stopped on the right face of the half-wall. Use
	# the upper riser to set a seven-cell offset, then maintain it across C.
	await march(hero,25.1)
	await ticks(3)
	jump_input()
	await ticks(7)
	await march(twin,22.5)
	await ticks(24)
	await march(upper,27)
	await ticks(12)
	if not check(puzzle.stage == 2 and puzzle.contacts.C1 and puzzle.contacts.C4, "two crates alone cannot release C"):
		return
	check_gate_contacts("C", 9, false)
	await leap(twin,29)
	if not check(puzzle.stage == 3 and puzzle.contacts.C1 and puzzle.contacts.C2 and puzzle.contacts.C3 and puzzle.contacts.C4, "four grounded C contacts together"):
		return

	check_gate_contacts("C", 15, true)
	await march(lower,45)
	await ticks(4)
	# ANTI_CHEESE: C4 releasing closes only G. The C pair remains passable.
	check(not puzzle.contacts.C4 and not puzzle.g.lit and puzzle.g.solid.collision_layer != 0 and puzzle.stage == 3, "momentary G closes independently")
	for gate in puzzle.gates:
		if gate.lock == "C":
			check(gate.solid.collision_layer == 0, "C remains latched")
	await leap(hero,46.1)
	await march(twin,51)
	await ticks(4)
	if not check(puzzle.stage == 4, "mirror and lower crate release D"):
		return
	check_gate_contacts("D", 3, true)
	await march(hero,53)
	await stride(1,60)
	check(travelled == "A3_15/from_A3_02", "倒影解锁后从右端进入折返廊")
