## @playthrough_test
extends "res://scripts/test_act3_jelly_boss.gd"
## Check the registered positions and play each case from its real incoming doorway.
const MAIN := preload("res://scenes/main.tscn")
const World := preload("res://scripts/ldtk_world_loader.gd")
const WindJelly := preload("res://scripts/act3_wind_jelly_fx.gd")
const SlowGate := preload("res://scripts/act3_slow_gate_fx.gd")
const Seesaw := preload("res://scripts/act3_seesaw_fx.gd")
const PLACEMENT := {
	"A3_06": Rect2i(0, 1440, 512, 288),
	"A3_07": Rect2i(512, 1440, 512, 288),
	"A3_10": Rect2i(512, 1728, 512, 288),
	"A3_11": Rect2i(512, 1152, 512, 288),
	"A3_12": Rect2i(512, 2016, 512, 288),
	"A3_13": Rect2i(512, 2304, 512, 288),
	"A3_14": Rect2i(0, 2304, 512, 288),
	"A3_15": Rect2i(512, 864, 512, 288)
}

var beam: Seesaw
var west: CharacterBody2D
var east: CharacterBody2D
var doors: Array

func check(ok: bool, detail: String) -> bool:
	if not ok:
		failures += 1
		printerr("ACT3_MID_FAIL ", detail, " room=", game.current, " feet=", hero.position / 16.0)
	return ok

func wait_for(probe: Callable, detail: String, limit := 420) -> bool:
	for _i in limit:
		if probe.call():
			return true
		await physics_frame
	return check(probe.call(), detail)

func tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	await ticks(2)
	event.pressed = false
	root.push_input(event)
	await ticks(2)

func gate(channel: String) -> SlowGate:
	for body in game.room.by_kind.Act3SlowGate:
		if body.fields.get("channel", "") == channel:
			return body
	return null

func start_case(id: String, from_room: String) -> bool:
	game.enter(id, "from_" + from_room)
	# 潮核水槽在河豚祭坛之前，首次通关只能使用虾炮。
	hero.puffer_unlocked = id not in ["A3_02", "A3_15", "A3_11"]
	hero.shrimp_unlocked = true
	await ticks(70)
	return check(game.current == id and game.entry == "from_" + from_room and game.room.spawns.has(game.entry), "从真实入口稳定进入 " + id)

func hold_arrival(id: String) -> bool:
	# ANTI_CHEESE: 逐帧核对，禁止中途掉回原房后再次升入目标房。
	var hp: int = hero.half_hearts
	for frame in 420:
		await physics_frame
		if not check(game.current == id and hero.half_hearts == hp, "松手留在 " + id):
			return false
	return true

func hidden_loop() -> void:
	if not await start_case("A3_06", "A3_07"):
		return
	var b = gate("hs_b")
	var c = gate("hs_c")
	var d = gate("hs_d")
	var hp: int = hero.half_hearts
	await walk(17.55, 0, 4)
	# ANTI_CHEESE: 错过第一轮，B 闸必须逐渐回落并完全封口，等下一轮再过。
	if not await wait_for(func(): return b.progress > 0.98, "水母触顶打开 B"):
		return
	if not await wait_for(func(): return b.progress > 0.2 and b.progress < 0.8, "B 缓慢回落"):
		return
	if not await wait_for(func(): return b.progress == 0, "B 完全复位"):
		return
	if not await wait_for(func(): return b.progress > 0.98, "下一轮重新打开 B"):
		return
	await walk(15.64, 0, 6)
	await walk(14.5, 1, 20)
	await walk(13.5, 2, 25)
	await walk(8.0, 1, 25)
	await walk(7.5, 0, 40)
	await interact()
	if not check(not game.room.toggle_phases.get("hs_fans",0), "左侧停风开关不能误送风"):
		return
	await walk(9.0, 0, 8)
	await interact()
	if not check(bool(game.room.toggle_phases.get("hs_fans", 0)), "按 E 送风开关送风"):
		return
	await walk(10.94, 0, 22)
	await walk(12.55, 0, 12)
	if not await wait_for(func(): return c.progress > 0.95, "回风送水母触及 C", 680):
		return
	if not check(d.progress == 0 and not d.latched, "仅触及 C 不能打开终闸"):
		return
	await walk(7.85, 0, 3)
	await interact()
	# 在拉杆室错过退路，恢复回风即可再次放行，无须死亡或切房。
	await ticks(420)
	if not check(c.progress == 0 and game.room.toggle_phases.get("hs_baffle", 0), "挡风后 C 关门"):
		return
	await interact()
	if not await wait_for(func(): return c.progress > 0.95, "复位挡板重开 C", 1500):
		return
	await interact()
	await walk(10.85, 1, 1)
	await walk(11.55, 0, 0)
	await walk(12.55, 1, 10, 40)
	if not await wait_for(func(): return c.progress == 0, "退回右侧台阶等待 C 降下"):
		return
	await walk(10.5, 2)
	await walk(8.85, 1)
	await walk(6.5, 1)
	await walk(4.25)
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	if not await wait_for(func(): return jelly.rebound_channels.has("hs_baffle"), "挡风后发生底部反弹", 740):
		return
	if not await wait_for(func(): return d.progress > 0.95, "反弹后水母抵达 D", 1200):
		return
	await walk(1.7)
	if not check(game.saved_special_oranges.has("17"), "取得暗廊奇异橘子"):
		return
	await walk(4.2)
	await walk(5.55, 2)
	for x in [8.4, 10.5, 13.4, 17.5]:
		await walk(x, 1)
	await walk(32.1)
	if not check(game.current == "A3_07" and game.entry == "from_A3_06" and hero.half_hearts == hp,
			"取果后沿原路无伤返回肋骨秤"):
		return
	await walk(-0.1)
	if not check(game.current == "A3_06" and game.entry == "from_A3_07", "从秤房重新进入暗廊"):
		return
	for ch in ["hs_b", "hs_c", "hs_d"]:
		check(gate(ch).progress > 0.99, "暗廊重进保留闸门 " + ch)

func return_from_shrine() -> void:
	# 接九轮解谜后的实际落点。气流在实体悬台上方，先绕右沿跳虾登台。
	await ticks(45)
	await meet_spirit()
	if failures:
		return
	await walk(19.46, 0, 2)
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(12)
	await walk(17.5)
	if not check(hero.is_on_floor() and hero.position.y < 7.1*16, "回到入口悬台"):
		return
	await change_form()
	if not await wait_for(func(): return game.current == "A3_05", "河豚沿中央风井返回九轮阵", 180):
		return
	if not await hold_arrival("A3_05"):
		return
	if not check(game.entry == "from_A3_08" and hero.is_on_floor()
			and game.saved_unlocked_channels.has("A3_05:abc_C_exit"), "重返九轮阵，保留开门记录"):
		return
	await change_form()
	await walk(10.5)
	check(game.current == "A3_05" and hero.position.x < 11*16, "收身走离回程井")

func wind_shaft_return() -> void:
	if not await start_case("A3_12", "A3_10"):
		return
	await change_form()
	if not await wait_for(func(): return game.current == "A3_10", "无风核也能沿来路返回喷泉", 160):
		return
	check(game.entry == "from_A3_12", "风井回程落点")
	await hold_arrival("A3_10")
	if hero.inflated:
		await change_form()

func wall_between(a: Vector2, b: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(a * 16, b * 16, 1)
	var hit: Dictionary = hero.get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("safe_floor")

func wind_maze() -> void:
	const CORE := "A3_12:perm_lung_core_a"
	if not await start_case("A3_12", "A3_10"):
		return
	if hero.inflated:
		await change_form()
	if not await wait_for(func(): return hero.is_on_floor(), "落在风廊东井"):
		return
	var hp: int = hero.half_hearts
	# ANTI_CHEESE: 先绕到井底正对下穿口测试，不能从入口直接掉到水母厅。
	await walk(28.47, 0, 24)
	await walk(29.5, 0, 24)
	if not check(hero.position.y > 16.9*16 and game.room.entities["17"].collision_layer != 0
			and game.room.entities["133"].collision_layer != 0, "风核台和下穿口两闸都关闭"):
		return
	await drop_through_gallery()
	if not check(game.current == "A3_12" and not game.saved_unlocked_channels.has(CORE), "下穿不能越过未解锁风核闸"):
		return
	# 分层岩壁分别挡住底廊直达风核、顶板穿越与北门绕入回程井。
	if not check(wall_between(Vector2(22.5,16), Vector2(22.5,12))
			and wall_between(Vector2(12.5,13), Vector2(12.5,7))
			and wall_between(Vector2(23.5,6), Vector2(23.5,10))
			and wall_between(Vector2(25.5,6), Vector2(29.5,6)), "四处隔岩均有实体碰撞"):
		return
	await walk(11.5)
	await interact()
	if not check(gate("maze_a").latched, "拉动西井开关 A"):
		return
	await walk(2.5, 0, 12)
	await change_form()
	if not await wait_for(func(): return hero.position.x > 4.6*16 and hero.position.y < 4*16, "沿西井进入顶廊"):
		return
	fire_input(Vector2.RIGHT)
	for n in 15:
		var prev: float = hero.position.x
		await physics_frame
		check(hero.position.x >= prev-0.05, "逆风射击不倒退")
	for px in [7.4, 17.4]:
		if not await wait_for(func(): return hero.position.x >= px*16, "到达顶廊刺前", 150):
			return
		if hero.is_on_floor():
			jump_input()
		else:
			fire_input(Vector2.DOWN)
	if not await wait_for(func(): return hero.position.x > 25*16, "顶廊送达北门"):
		return
	await change_form()
	await ticks(65)
	await walk(23.55)
	await interact()
	if not check(gate("maze_b").latched, "打开北门 B"):
		return
	await change_form()
	# 回风道先过一根地刺，再连续越过三根地刺。
	for px in [19.5, 14.3, 11.3]:
		if not await wait_for(func(): return hero.position.x < px*16, "到达回风道刺前", 120):
			return
		if hero.is_on_floor():
			jump_input()
		else:
			fire_input(Vector2.DOWN)
	if not await wait_for(func(): return hero.position.x < 7*16, "回风送入下层"):
		return
	await change_form()
	await walk(6.8, 0, 48)
	await walk(12.5)
	# ANTI_CHEESE: 普通跳达不到凹槽内的顶压板，补一次虾炮才开门。
	jump_input()
	await ticks(60)
	if not check(not gate("maze_c").latched, "普通跳不能压到顶板"):
		return
	jump_input()
	await ticks(12)
	fire_input(Vector2.DOWN)
	await ticks(65)
	if not check(gate("maze_c").latched, "跳虾触发顶压板 C"):
		return
	await walk(6.5)
	await change_form()
	if not await wait_for(func(): return hero.position.x > 15*16 and hero.position.y < 10.7*16, "横风接中央上升井"):
		return
	await change_form()
	await ticks(65)
	await walk(23.5)
	if not check(not game.saved_unlocked_channels.has(CORE) and hero.half_hearts == hp, "无伤到达风核，未交互仍封门"):
		return
	await interact()
	if not check(game.saved_unlocked_channels.has(CORE), "取得风核"):
		return
	if not await wait_for(func(): return (game.room.entities["17"].collision_layer == 0
			and game.room.entities["133"].collision_layer == 0), "取得风核打开两闸", 60):
		return
	await drop_through_gallery()
	await walk(29.5)
	if game.current == "A3_12":
		await drop_through_gallery()
	if not check(game.current == "A3_13" and game.entry == "from_A3_12", "穿过底闸进入水母厅"):
		return
	await ticks(60)
	check(hero.is_on_floor() and game.current == "A3_13", "在水母厅安全落地")

func seesaw_recovery() -> void:
	if not await start_case("A3_07", "A3_06"):
		return
	var crates = game.room.by_kind.Crate
	var initial := [crates[0].position, crates[1].position]
	await mount_west()
	await walk(8)
	if not check(crates[0].position.x > initial[0].x + 16 and not gate("perm_double_crate_gate").latched, "仅装箱不得开闸"):
		return
	await walk(2.5, 2)
	await walk(-0.1, 1)
	if not check(game.current == "A3_06", "从西门离开未完成的秤房"):
		return
	await walk(32.1)
	if not check(game.current == "A3_07", "从暗廊返回秤房"):
		return
	for i in 2:
		check(game.room.by_kind.Crate[i].position.distance_to(initial[i]) < 0.5, "重进后两只骨箱各归原位")
	# 装箱台下方已经挖空，从西口落至底膜后直接返回。
	await walk(3.3, 0, 32)
	await drop_through_gallery()
	if not check(game.current == "A3_10" and game.entry == "from_A3_07", "底膜回到喷泉房"):
		return
	await walk(3.5)
	await change_form()
	if not await wait_for(func(): return game.current == "A3_07", "借风返回肋骨秤"):
		return
	await ticks(90)
	await change_form()
	check(hero.is_on_floor() and game.entry == "from_A3_10", "落在底膜上方")

func seesaw() -> void:
	if not await start_case("A3_07", "A3_10") or not bind_balance():
		return
	await load_west(false)
	await load_east()
	await launch_east()
	check(doors[0].progress == 1 and doors[1].progress == 1, "轻重两次落箱同步开启双门")
	await leave_balance()

func bind_balance() -> bool:
	beam = game.room.by_kind.Act3Seesaw[0]
	west = game.room.by_kind.Crate[0]
	east = game.room.by_kind.Crate[1]
	doors = game.room.by_kind.Act3SlowGate
	return check(beam.curbs.size() == 4 and doors.size() == 2, "四挡边及双闸")

func mount_west() -> void:
	await walk(1.54,int(hero.position.y > 15*16),45)
	jump_input()
	await ticks(17)
	await walk(4.45,0,22)
	check(hero.is_on_floor() and absf(hero.position.y - 13*16) < 1.0, "站稳左箱外侧")

func load_west(skip: bool) -> void:
	await mount_west()
	await walk(8,int(skip),40,120)
	if not skip:
		check(west.position.x > 7*16 and beam.rotation < 0, "装入左箱后左臂下沉")
	await walk(12.3,int(not skip),40,100)
	await walk(22.5,0,25,150)
	jump_input()
	await ticks(150)
	# ANTI_CHEESE: 上升风无法把未发射的箱子托上压板，单板绝不抬闸。
	check(doors[0]._weighted_pan_count() == int(not skip) and doors[0].progress == 0.0 and doors[1].progress == 0.0, "只有低盘或空盘，双闸均保持关闭")
	if not skip:
		print("WEST drop=",beam.last_drop," rise=",beam.last_launch_height," box=",west.position/16, " gates=",doors[0].progress,",",doors[1].progress)
		check(beam.last_launch_height == beam.low_rise and west.position.y < 11*16, "普通跳轻砸左箱入低盘")

func load_east() -> void:
	await walk(27.85,0,12,110)
	jump_input()
	await ticks(13)
	fire_input(Vector2.DOWN)
	await walk(27.7,0,65,40)
	if hero.position.y > 13.5*16:
		jump_input()
		await ticks(52)
	check(hero.is_on_floor() and absf(hero.position.y - 13*16) < 1 and hero.position.x > east.position.x, "绕到右箱背面")
	await walk(23.6,0,40,120)
	check(east.position.x < 25.2*16, "右箱推上秤臂")
	await walk(19.5,1,40,100)
	await walk(8.8,0,10,155)

func launch_east() -> void:
	jump_input()
	await ticks(10)
	await tap(&"wr_inflate")
	if not await wait_for(func(): return hero.position.y < 4.65*16, "借上升风取得高度", 180):
		return
	await tap(&"wr_inflate")
	await ticks(150)
	print("EAST drop=",beam.last_drop," rise=",beam.last_launch_height," box=",east.position/16, " gates=",doors[0].progress,",",doors[1].progress)
	check(beam.last_launch_height == beam.high_rise and east.position.y < 5*16, "重落入高盘")

func leave_balance() -> void:
	await walk(22.5,0,25,200)
	await walk(27.85,0,12,110)
	await walk(29.7,1,25,60)
	fire_input(Vector2.UP)
	await ticks(32)
	check(game.room.by_kind.PurpleCandle[0].get_meta("lit",false), "可点亮双门间鲸烛")
	await walk(32.15,0,16,90)
	check(game.current == "A2_28", "东门实走")

func tide_route() -> void:
	if not await start_case("A3_02", "A3_01"):
		return
	for node in game.room.by_kind.Act3MirrorV14:
		if node is Mirror:
			puzzle = node
	if not check(is_instance_valid(puzzle), "倒影控制器存在"):
		return
	game.room.travel.connect(func(target: String, spawn: String, _dir: Vector2, _offset: Vector2):
		travelled = target + "/" + spawn)
	await traverse()
	if failures or not check(game.current == "A3_15", "解完倒影到达折返廊"):
		return
	await ticks(65)
	await walk(-0.1)
	await walk(38.7, 0, 5, 620)
	if not check(game.current == "A3_02" and absf(hero.position.x / 16.0 - 39.0) < 0.6, "从折返廊回到潮核井口"):
		return
	# 潮核回程闸已移除：A3_02 井口与 A3_03 常开双向往返。
	if not check(not game.room.entities.has("45"), "潮核回程闸已移除"):
		return
	await walk(64.0, 0, 35, 660)
	if not check(game.current == "A3_15" and game.entry == "from_A3_02", "折返廊再次进入"):
		return
	await solve_tiers()
	if failures:
		return
	await walk(32.1)
	if not check(game.current == "A3_11" and game.entry == "from_A3_03" and gate("perm_lung_core_b").latched,
			"从壁画房东门重进水槽仍开门"):
		return
	await walk(5.1)
	if not await ascend_tiers():
		return
	await walk(6.4)
	await walk(11.0, 2, 65)
	Input.action_press(&"wr_up")
	await ticks(60)
	Input.action_release(&"wr_up")
	if not check(game.current == "A3_15" and game.entry == "from_A3_11", "水槽顶台返回折返廊"):
		return
	await walk(8.5, 1)
	await walk(-0.1)
	if not check(game.current == "A3_02" and game.entry == "from_A3_15" and not hero.puffer_unlocked,
			"未授能也能跳过落井回到倒影房"):
		return
	await walk(38.7, 0, 5, 620)
	if game.current == "A3_02":
		await drop_through_gallery()
	if not check(game.current == "A3_03" and game.entry == "from_A3_02", "井口下穿往返 A3_03"):
		return
	await walk(6.0, 0, 8, 620)
	Input.action_press(&"wr_up")
	jump_input()
	await ticks(70)
	Input.action_release(&"wr_up")
	check(game.current == "A3_02" and game.entry == "from_A3_03", "A3_03 上返 A3_02")

func tiers() -> void:
	if not await start_case("A3_15", "A3_02"):
		return
	await solve_tiers()

func solve_tiers() -> void:
	await walk(6.5)
	await interact()
	if not check(game.checkpoint_room == "A3_15" and hero.is_on_floor(), "A3_15 挑战前在入口平地按 E 存档"):
		return
	const CORE := "A3_11:perm_lung_core_b"
	var hatch = game.room.entities["15"]
	if not check(hatch.collision_layer != 0, "双缸未解时水槽入口封闭"):
		return
	for x in [20.5, 27.5]:
		await walk(x, 0, 8, 330)
		await interact()
	if not await wait_for(func(): return hatch.collision_layer == 0, "双水母触发后落井开启", 1350):
		return
	await walk(11.0, 0, 80)
	# 井盖开启后仍保留单向瓣膜，按下跳主动下穿。
	await drop_through_gallery()
	if not check(game.current == "A3_11" and game.entry == "from_A3_15", "从折返廊落在水槽上台"):
		return
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	var lift := gate("tier_a")
	var exit_gate := gate("perm_lung_core_b")
	await walk(7.4)
	await walk(5.1)
	check(not game.room.toggle_phases.get("tier_fans",0),"经过送风开关不会误触")
	await interact()
	await walk(7.8, 1, 4)
	if not await wait_for(func(): return lift.progress > 0.96, "右触点抬起第一升降台", 500):
		return
	# ANTI_CHEESE: 首次送风不能跳过中层停风与横撤杆直接解锁。
	check(not exit_gate.latched and not game.saved_unlocked_channels.has(CORE), "首个触点不能给潮核")
	await ticks(6)
	await walk(9.5, 1, 40)
	await walk(11.4, 0, 4)
	# 等下行风把水母送回两个触点重叠的高度，再停风让它往返驱动两台。
	if not await wait_for(func(): return jelly.position.x > 27 * 16 and jelly.position.y > 9.4 * 16, "回到双触点高度", 640):
		return
	await interact()
	check(not game.room.toggle_phases.get("tier_fans", 0), "停风拉杆生效")
	var stopped_y: float = jelly.position.y
	# 粉杆上方已换成普通单向台，从左侧缺口落到杆底。
	await walk(14.5)
	await walk(11.55, 0, 30)
	await walk(14.5, 0, 4)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16.0 - 17.0) < 0.1, "从左侧缺口走到横撤杆"):
		return
	await interact()
	if not await wait_for(func(): return gate("tier_c").progress > 0.9, "左触点抬起第二升降台", 500):
		return
	await ticks(32)
	check(absf(jelly.position.y - stopped_y) < 4 and gate("tier_d_plate").progress == 1.0, "停风后拨杆向右撤去横挡")
	check(not game.saved_unlocked_channels.has(CORE), "横挡撤去还需要重新送风")
	var before_return: int = hero.half_hearts
	await walk(11.55,0,2)
	await walk(9.5,1,32)
	# 隔墙下沿已延长一格。右触点抬起左台后从台底穿回送风杆。
	if not await wait_for(func(): return lift.progress > 0.8, "右触点再次抬起左台", 640):
		return
	await walk(7.7, 0, 3)
	if not check(hero.is_on_floor() and hero.position.x < 9 * 16 and hero.half_hearts == before_return, "从台底无伤返回左侧"):
		return
	await walk(5.1)
	await interact()
	if not await wait_for(func(): return game.saved_unlocked_channels.has(CORE), "水母抵达上层触点取得潮核", 650):
		return
	check(exit_gate.latched, "取核时打开回程门")
	if not await ascend_tiers():
		return
	await walk(7.65, 0, 100)
	await walk(3.4)
	await walk(-0.1, 1)
	check(game.current == "A3_03" and game.entry == "from_A3_11", "从水槽左门返回壁画房")

func ascend_tiers() -> bool:
	var jelly: WindJelly = game.room.by_kind.Act3WindJelly[0]
	var lift := gate("tier_a")
	if not await wait_for(func(): return lift.progress < 0.01 and jelly.position.x < 25 * 16, "等待升降台复位", 780):
		return false
	await walk(7.8, 1, 42)
	if not await wait_for(func(): return lift.progress > 0.95, "再次乘升降台回程", 780):
		return false
	await ticks(6)
	await walk(9.5, 1, 42)
	await walk(3.95, 1, 42)
	return check(hero.position.y < 6.1*16, "乘升降台登上西上层")

func climb_wings() -> void:
	var inlay := game.room.grid.terrain.material as ShaderMaterial
	check(inlay != null and inlay.get_shader_parameter("pearl_inlay") == true, "拱廊实体砖启用珠母嵌色")
	await walk(28.5, 1)
	await walk(26.5)
	await walk(25.5, 1)
	await walk(24.5)
	await interact()
	if not check(game.temp_collected.has("A3_11S_orange_2"), "由东门落入低龛取右果"):
		return
	# 从东侧果龛出发，两次跳虾登上拱顶，沿西翼逐级下行。
	await walk(25.5, 1)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(9)
	await walk(23.5)
	await walk(22.5, 1)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(21.5)
	await walk(20.5, 1)
	for x in [19, 18, 14, 13]:
		if not game.broken_rocks.A3_14.has(Vector2i(x, 1)):
			await shoot(Vector2.LEFT)
		if x == 18:
			await walk(16.5, 1)
			if not check(game.saved_special_oranges.has("18"), "拱顶取得十八号果"):
				return
		elif x == 19 or x == 14:
			await walk(20.5 if x == 19 else 16.5, 1)
	if not check(game.broken_rocks.A3_14.size() == 4, "拱顶两侧脆岩均已打通"):
		return
	await walk(12.5, 1)
	for x in [10.5, 9.5, 6.5, 4.5, 2.5, 1.5, 0.0]:
		await walk(x)
	# ANTI_CHEESE: 西井尽头是实墙，不能从旧门穿出。
	if not check(game.current == "A3_14" and hero.position.x > 16, "西井不再连接主路"):
		return
	# 从两格宽的西井垂直起跳，反冲超过左侧石阶再向右落脚。
	await walk(1.5)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(16)
	await walk(3.5)
	await interact()
	if not check(game.temp_collected.has("A3_11S_orange_1"), "西井第一阶取得左果"):
		return
	for x in [4.4, 6.5, 9.5, 10.5]:
		await walk(x, 1)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(12.5, 0, 64)
	for x in [16.5, 21.5]:
		await walk(x, 1)
	for x in [23.3, 24.5, 25.5, 24.5]:
		await walk(x)
	await walk(26.5, 1)
	await walk(32)
	check(game.current == "A3_13" and game.entry == "from_A3_14", "三枚果实到手后沿东翼返回水母厅")


func check_wind_exits(rooms: Dictionary) -> void:
	# 仅登记 Tiled 出口。A3_12 → A3_10 为上升风井，单独实走验证。
	var routes := {
		"A3_06": ["A3_07/right"],
		"A3_07": ["A2_28/right", "A3_06/left", "A3_10/down"],
		"A3_10": ["A3_07/up", "A3_09/left", "A3_12/down"],
		"A3_11": ["A3_03/left", "A3_15/up"],
		"A3_12": ["A3_13/down"],
		"A3_13": ["A3_12/up", "A3_14/left", "A4_01/right"],
		"A3_14": ["A3_13/right"],
		"A3_15": ["A3_02/left", "A3_11/down"]
	}
	for id in rooms:
		var seen: Array[String] = []
		for layer in rooms[id].layerInstances:
			for entity in layer.get("entityInstances", []):
				if entity.__identifier != "ExitDoor":
					continue
				var fields := World.fields(entity.fieldInstances)
				var target: String = fields.target_room
				if target == "A3_14":
					check(id == "A3_13", "拱廊只与水母厅相连")
				if target == "A3_07":
					check(id in ["A3_06", "A3_10", "A2_28"], "肋骨秤无废弃入口")
				if target == "A3_12":
					check(id in ["A3_10", "A3_13"], "风廊无废弃入口")
					check(bool(fields.get("use_authored_spawn", false)) == (id == "A3_13"), "风廊回程使用指定落点")
				seen.append(target + "/" + str(fields.direction))
		if routes.has(id):
			seen.sort()
			check(seen == routes[id], id + " 出口与方向 " + str(seen))

func run() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(World.FORMAL_WORLD).simplify_path()
	var rooms := World.parse_world_from_path(path)
	if not rooms.has_all(PLACEMENT.keys()):
		printerr("ACT3_MID_FAIL could not load the registered branch rooms")
		quit(1)
		return
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game._load_world(rooms)
	hero = game.player
	if "--tier-controls" in OS.get_cmdline_user_args():
		await tiers()
		if failures == 0:
			await walk(32.1)
			check(game.current == "A3_11" and gate("perm_lung_core_b").latched, "重进水槽仍开门")
		await finish_act3("ACT3_TIER_CONTROLS")
		return
	if "--tide-only" in OS.get_cmdline_user_args():
		await tide_route()
		await finish_act3("ACT3_TIDE_ROUTE")
		return
	# 倒影分身须以 60 Hz 加载，完整井口往返由上方 --tide-only 运行。
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var sanctuary_only := "--sanctuary-only" in OS.get_cmdline_user_args()
	for id: String in PLACEMENT:
		if sanctuary_only and id != "A3_14":
			continue
		var level: Dictionary = rooms[id]
		check(Rect2i(level.worldX, level.worldY, level.pxWid, level.pxHei) == PLACEMENT[id],
			id + " registered world footprint")
	if not sanctuary_only:
		check_wind_exits(rooms)
		for section: Callable in [wind_shaft_return, hidden_loop, wind_maze, seesaw_recovery, seesaw, tiers]:
			if failures:
				break
			await section.call()
	if not failures and await start_case("A3_14", "A3_13"):
		await climb_wings()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	await finish_playthrough_audio()
	if failures == 0:
		print("ACT3_SANCTUARY_PASS" if sanctuary_only else "ACT3_MID_PUZZLES_PASS")
	quit(0 if failures == 0 else 1)
