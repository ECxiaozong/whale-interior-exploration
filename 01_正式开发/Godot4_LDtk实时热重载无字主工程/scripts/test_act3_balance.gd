## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"
## A3_07 双臂肋骨秤。入口、两种装箱次序、轻落重试和东侧鲸烛均靠实际输入。

var highest_foot := INF
var single_pan_only := false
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
	lip.size = Vector2(4,11)
	for curb in beam.curbs:
		var expected := Vector2(4,8) if curb.top_level else lip.size
		check(curb.get_child(0).shape.size == expected, "梁端加高、装箱台保留半格")
		if curb.top_level:
			check(curb.position.x in [76.0,436.0], "外挡边内收，留可站立的推箱位")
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
	if single_pan_only and (doors[0].progress > 0.0 or doors[0].latched or doors[1].latched):
		drift_error = true
	# 箱子穿过两股风时，逐帧检查自由飞行阶段的水平冲量和重力。
	for crate in [west,east]:
		if not beam.airborne_crates.has(crate):
			prior_motion.erase(crate)
			continue
		if crate == east:
			highest_foot = minf(highest_foot, east.position.y + east.get_meta("size").y * 0.5)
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
	single_pan_only = true
	check_sweep()
	await load_west(true)
	await load_east()
	await launch_east()
	# ANTI_CHEESE: 仅压高盘，即便东西两风口全开也不能解锁。
	check(doors[0]._weighted_pan_count() == 1 and not drift_error and not doors[0].latched and not doors[1].latched, "仅高盘未解锁")
	single_pan_only = false

func retry_and_leave() -> void:
	if not await new_trial("from_A3_10"):
		return
	single_pan_only = true
	await load_west(false)
	await load_east()
	check(hero.is_on_floor(), "站稳秤臂")
	await tap(&"wr_inflate")
	check(hero.inflated, "秤臂上直接膨胀")
	await wait_for(func(): return hero.position.y < 4.8*16, "顺风上升", 160)
	await tap(&"wr_inflate")
	check(not hero.inflated, "收起河豚")
	fire_input(Vector2.LEFT)
	await walk(12.65,0,56)
	check(hero.is_on_floor() and absf(hero.position.y/16 - 9.0) < 0.1, "站稳 A 台")
	highest_foot = INF
	await walk(8.65,1,145)
	var gap: float = highest_foot - 5.0 * hero.tile
	print("A apex misses shelf by ",gap," px")
	# ANTI_CHEESE: 从 A 台起跳再落下，箱底接近高台，但不可越过平台顶面。
	check(gap > 0.0 and gap < hero.tile, "A 台起跳差不到一格")
	print("RETRY drop=",beam.last_drop," rise=",beam.last_launch_height," box=",east.position/16)
	check(absf(east.position.y/16 - 12.5) < 0.1 and not drift_error and doors[0]._weighted_pan_count() == 1, "右箱落回装箱台，全程不误开门")
	single_pan_only = false
	await walk(22.5,0,25,155)
	await load_east()
	await launch_east()
	check(doors[0].progress == 1.0 and doors[1].progress == 1.0 and not drift_error, "双闸同帧同步开启")
	await leave_balance()

# 平台挡板单向性：内侧向外推须被挡住（防坠崖死档），落到外侧后能推回平台。
# 用 test-only 碰撞探测，不真正移动箱子；坐标按挡板实际位置计算。
func probe_curb(box, from_x: float, dx: float, fixed: Array) -> bool:
	for curb in beam.curbs:
		box.remove_collision_exception_with(curb)
	box.global_position.x = from_x
	await physics_frame
	await physics_frame
	var hit = box.move_and_collide(Vector2(dx, 0), true, 0.001)
	return hit != null and hit.get_collider() in fixed

func check_curb_one_way() -> void:
	var fixed := []
	for curb in beam.curbs:
		if curb.top_level:
			fixed.append(curb)
	check(fixed.size() == 2, "两块平台挡板存在")
	var half := float(west.get_meta("size").x) * 0.5
	var right_x: float = (fixed[1] as StaticBody2D).global_position.x
	var left_x: float = (fixed[0] as StaticBody2D).global_position.x
	# 右挡板：内侧外推被挡、外侧推回放行
	check(await probe_curb(east, right_x - half - 4, 40, fixed), "右平台挡板挡住内侧外推，防死档")
	check(not await probe_curb(east, right_x + half + 8, -40, fixed), "右平台挡板放行外侧推回")
	# 左挡板同理
	check(await probe_curb(west, left_x + half + 4, -40, fixed), "左平台挡板挡住内侧外推，防死档")
	check(not await probe_curb(west, left_x - half - 8, 40, fixed), "左平台挡板放行外侧推回")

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
	# 平台挡板单向性独立验证（重开一局，不干扰上面的装箱流程）
	if await new_trial():
		await check_curb_one_way()
	await finish_act3("ACT3_BALANCE")
