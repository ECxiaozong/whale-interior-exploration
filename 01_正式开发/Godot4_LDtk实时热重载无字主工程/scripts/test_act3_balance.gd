## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"
## A3_07 双臂肋骨秤。入口、两种装箱次序、轻落重试和东侧鲸烛均靠实际输入。

var east_only := false
var sweep_error := false
var drift_error := false

var fan_samples := [0,0]
var prior_motion := {}

func new_trial(spawn := "from_A3_06") -> bool:
	if game:
		game.free()
		await process_frame
	if not await start_act3("A3_07", spawn, Rect2i(512,1440,512,288)):
		return false
	hero.puffer_unlocked = true
	await ticks(20)
	return bind_balance()

func check_sweep() -> void:
	var grid = game.room.grid
	var tile := RectangleShape2D.new()
	tile.size = Vector2(16,16)
	var slab := RectangleShape2D.new()
	slab.size = beam.beam_size
	var lip := RectangleShape2D.new()
	lip.size = Vector2(4,8)
	for curb in beam.curbs:
		check(curb.get_child(0).shape.size == lip.size, "挡边半格高")
	for i in range(-160,161):
		var pose := Transform2D(beam.max_tilt * float(i) / 160.0, beam.position)
		for cell in grid._terrain_raw.size():
			if not grid._terrain_raw[cell]:
				continue
			var center := Vector2(cell % grid._terrain_w, floori(float(cell)/grid._terrain_w))*16 + Vector2(8,8)
			if absf(center.y - beam.position.y) > 64:
				continue
			var wall := Transform2D(0,center)
			if slab.collide(pose,tile,wall):
				sweep_error = true
			for curb in beam.curbs:
				if not curb.top_level and lip.collide(pose*curb.transform, tile, wall):
					sweep_error = true
	check(not sweep_error, "全摆幅检查梁和两端挡边不切砖")
	print("SWEEP samples=321 contact=",sweep_error)

func inspect_motion() -> void:
	if not is_instance_valid(beam) or game.current != "A3_07":
		return
	if not is_equal_approx(doors[0].progress,doors[1].progress):
		drift_error = true
	if east_only and doors[0].progress > 0.0:
		drift_error = true
	# 箱子穿过两股风时，逐帧检查自由飞行阶段的水平冲量和重力。
	for crate in [west,east]:
		if not beam.airborne_crates.has(crate):
			prior_motion.erase(crate)
			continue
		var vy: float = hero._box_fall[crate]
		var before: Vector2 = prior_motion.get(crate, Vector2.INF)
		prior_motion[crate] = Vector2(crate.position.x,vy)
		if not before.is_finite() or is_zero_approx(vy) or vy > -5.0:
			continue
		for fan in game.room.by_kind.Act3LungFan:
			if not fan.enabled or not Rect2(fan.position - fan.extent*0.5,fan.extent).has_point(crate.position):
				continue
			fan_samples[int(fan.flow.x != 0)] += 1
			check(absf(vy - before.y - hero.cfg.movement.gravity*hero.tile/60.0) < 0.01, "风口内仅受竖向重力")
			check(absf(crate.position.x - before.x - beam.airborne_crates[crate]/60.0) < 0.01, "横风不改弹道")

func right_only() -> void:
	if not await new_trial():
		return
	east_only = true
	check_sweep()
	await load_west(true)
	await load_east()
	await launch_east()
	# ANTI_CHEESE: 仅压高盘，即便东西两风口全开也不能解锁。
	check(doors[0]._weighted_pan_count() == 1 and not drift_error and not doors[0].latched and not doors[1].latched, "仅高盘未解锁")
	east_only = false

func retry_and_leave() -> void:
	if not await new_trial("from_A3_10"):
		return
	await load_west(false)
	await load_east()
	jump_input()
	await ticks(130)
	print("RETRY drop=",beam.last_drop," rise=",beam.last_launch_height," box=",east.position/16)
	check(absf(east.position.y/16 - 12.5) < 0.1 and doors[0].progress == 0.0, "轻落不够高，箱子回装箱台")
	await walk(22.5,0,25,155)
	await load_east()
	await launch_east()
	check(doors[0].progress == 1.0 and doors[1].progress == 1.0 and not drift_error, "双闸同帧同步开启")
	await leave_balance()

func run() -> void:
	if await new_trial():
		await walk(-0.1,0,15,70)
		check(game.current == "A3_06", "西门出")
		await walk(32.1,0,15,70)
		check(game.current == "A3_07", "西门入")
	physics_frame.connect(inspect_motion)
	await right_only()
	await retry_and_leave()
	physics_frame.disconnect(inspect_motion)
	print("FAN_SAMPLES up/left=",fan_samples)
	check(fan_samples[0]>0 and fan_samples[1]>0, "两股风内均有箱子飞行实测")
	await finish_act3("ACT3_BALANCE")
