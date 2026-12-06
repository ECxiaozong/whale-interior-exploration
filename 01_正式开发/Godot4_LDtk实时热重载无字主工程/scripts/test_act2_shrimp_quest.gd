extends SceneTree
## 正式地图连续试玩。运动、跳跃和射击均通过游戏输入，机关由房间自行结算。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const MOVE_ACTIONS := [&"wr_left", &"wr_right", &"wr_up", &"wr_down"]
var game
var hero
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("ACT2_FAIL ", message, " ", game.current, " ", hero.position / 16)
	return ok

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func button(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)

func jump_input() -> void:
	button(&"wr_jump", true)
	button(&"wr_jump", false)

func fire_input(aim: Vector2) -> void:
	var held: Array[StringName] = []
	for action in MOVE_ACTIONS:
		if Input.is_action_pressed(action):
			held.append(action)
			Input.action_release(action)
	var action: StringName = MOVE_ACTIONS[[Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].find(aim)]
	Input.action_press(action)
	button(&"wr_shoot", true)
	button(&"wr_shoot", false)
	Input.action_release(action)
	for previous in held:
		Input.action_press(previous)

## jump 为 1 时普通跳，为 2 时起跳后向下开虾。
func walk(x: float, jump := 0, settle := 48, limit := 260) -> void:
	var source: String = game.current
	var direction := signf(x * 16 - hero.position.x)
	var action := &"wr_right" if direction > 0 else &"wr_left"
	if jump:
		jump_input()
	for i in limit:
		if jump == 2 and i == 16:
			fire_input(Vector2.DOWN)
		if game.current != source:
			break
		if (hero.position.x - 16 * x) * direction >= -0.1:
			Input.action_release(action)
			if i >= 17 or jump != 2:
				break
		else:
			Input.action_press(action)
		await physics_frame
	Input.action_release(action)
	await ticks(settle)
	if "--trace-route" in OS.get_cmdline_user_args():
		print(source, " -> ", game.current, " x=", x, " jump=", jump, " feet=", hero.position / 16, " health=", hero.half_hearts)

func shoot(aim: Vector2) -> void:
	fire_input(aim)
	await ticks(54)

func wait_for_drop() -> bool:
	var emitter: Node2D = game.room.by_kind.Act2AcidDrop[0]
	for _i in 200:
		if emitter.get_meta("landed"):
			return true
		await physics_frame
	return false

func recoil_cross_left(target_x: float) -> void:
	jump_input()
	Input.action_press(&"wr_left")
	for i in 80:
		if i == 17:
			fire_input(Vector2.RIGHT)
		if hero.position.x <= target_x * 16:
			break
		await physics_frame
	Input.action_release(&"wr_left")
	await ticks(36)

func quest_sections() -> Array[Callable]:
	return [enter_outer_hall, cross_folds, climb_return_wells, reach_shrine, open_sanctuary, return_via_gallery]

func route_sections() -> Array[Callable]:
	var sections := quest_sections()
	sections.append_array([open_east_door, return_via_north])
	return sections

func result_name() -> String:
	return "ACT2_SHRIMP_QUEST"

func run() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(6)
	# 四倍速保持 1/60 秒的物理步长。
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	for section in route_sections():
		await section.call()
		if failures:
			break
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.35, true, false, true).timeout
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - before
	if orphans != 0:
		failures += 1
		printerr("ACT2_FAIL 孤立节点差值：", orphans)
	print(result_name(), "_PASS" if failures == 0 else "_FAIL", " orphan_delta=", orphans)
	quit(0 if failures == 0 else 1)

func enter_outer_hall() -> void:
	game.enter("A1_07", "from_south")
	await ticks(10)
	await walk(0)
	if not check(game.current == "A2_01" and not hero.shrimp_unlocked, "空手从咽喉到贲门"):
		return
	await walk(6.55)
	if not check(game.current == "A2_09", "从贲门落进裂墙下厅"):
		return
	await walk(0, 0, 12, 60)
	check(hero.position.x >= 5 * 16 and game.broken_rocks.A2_09.is_empty(), "西侧裂墙挡住空手玩家")
	await walk(8.7)
	await walk(12.4, 1)
	jump_input()
	await ticks(9)
	await walk(13.9)
	check(absf(hero.position.y / 16 - 10.0) < 0.1, "空手登上酸沟后的两格骨台")
	await walk(16.45)
	await shoot(Vector2.DOWN)
	check(game.current == "A2_09" and game.broken_rocks.A2_09.is_empty(), "井盖挡住空手玩家")
	await walk(20)
	check(game.current == "A2_09", "副井骨台只容上返")
	await walk(24.4)
	check(await wait_for_drop(), "等岔厅胃酸滴落地再过")
	await walk(32)
	if not check(game.current == "A2_10" and hero.half_hearts == hero.health_limit, "无伤越过酸沟和滴酸"):
		return
	var lamps: Array = game.room.by_kind.get("AnglerLure", [])
	check(lamps.size() == 2 and lamps.any(func(lamp): return lamp.position.x < 16 * 16),
		"落管左岸与井口各有一盏垂须灯")
	await walk(17.6)
	await walk(18.75, 0, 0)
	await walk(26, 1, 48, 65)
	check(game.current == "A2_10" and hero.position.x < 25 * 16, "土狼跳也够不到东岸")
	await walk(22.5, 0, 100)
	if not check(game.current == "A2_12" and game.entry == "from_A2_10" and not hero.shrimp_unlocked, "空手绕不过落管，进入圣堂外厅"):
		return
	var spirit: Node2D = game.room.by_kind.Spirit[0]
	var sprite: AnimatedSprite2D = spirit.get_node("Spirit")
	var frame := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	var spirit_bounds := Rect2(spirit.position - frame.get_size() * 0.5, frame.get_size())
	var shrine: Node2D = game.room.by_kind.Altar[0]
	check(game.camera_world_rect().has_point(shrine.position) and game.room.clear_at(spirit.position + Vector2(0, 5), Vector2(10, 10)),
		"祭坛与虾灵在同一镜头，虾灵所在位置未被地形填住")
	check(sprite.is_visible_in_tree() and sprite.is_playing() and game.camera_world_rect().encloses(spirit_bounds),
		"虾灵动画完整位于外厅当前镜头内")
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	check(hero.position.x > gate.position.x and spirit.position.x < gate.position.x and gate.collision_layer != 0,
		"虾灵在骨栅内殿一侧")
	await walk(13.5, 1, 30, 65)
	check(game.current == "A2_12" and hero.position.x > gate.position.x and not hero.shrimp_unlocked,
		"沿骨栅尝试空手跳入仍无法取得虾灵")
	await walk(29.2, 1, 36, 90)
	check(game.current == "A2_12" and not hero.shrimp_unlocked, "空手不能东出回流大腔")
	await walk(24.6)
	await walk(23.1, 0, 110)
	check(game.current == "A2_20" and game.entry == "from_A2_12", "外厅沿南井下潜")

func cross_folds() -> void:
	# 1. Verify east exit to A2_21 is blocked by brittle rock for empty-handed players!
	await walk(30.0, 0, 12, 90)
	check(game.current == "A2_20" and hero.position.x < 28 * 16 and game.broken_rocks.A2_20.is_empty(),
		"东口脆岩挡住空手玩家，无法误入后期跑酷区")
	# 2. Solve westbound 3-chamber alternating A/B phase fold puzzle!
	var blocks: Array = game.room.by_kind.ToggleBlock
	# Chamber 1: hop onto east balcony (c19..21, r10) from left & push Lever 1 RIGHT -> flips to B -> opens Gate 1!
	await walk(18.5)
	await walk(19.5, 1) # hop up onto east balcony
	await walk(21.5) # walk RIGHT across Lever 1 (col 20) -> flips to B!
	check(not blocks[0].is_solid and blocks[1].is_solid and not blocks[2].is_solid,
		"登东台向右推杆后第一瓣开启、中瓣闭合")
	await walk(22.4) # drop off right edge of east balcony & walk under balcony through open Gate 1!
	# Chamber 2: hop onto mid balcony (c13..15, r10) from right & push Lever 2 LEFT -> flips back to A -> opens Gate 2!
	await walk(16.2)
	await walk(15.2, 1) # hop up onto mid balcony
	await walk(13.2) # walk LEFT across Lever 2 (col 14) -> flips to A!
	check(blocks[0].is_solid and not blocks[1].is_solid and blocks[2].is_solid,
		"登中台向左推杆后中瓣开启、西瓣闭合")
	# Chamber 3: drop left through open Gate 2, hop onto west balcony (c7..9, r10) from left & push Lever 3 RIGHT!
	await walk(6.5)
	await walk(7.5, 1) # hop up onto west balcony
	await walk(9.5) # walk RIGHT across Lever 3 (col 8) -> flips to B -> opens Gate 3!
	check(not blocks[2].is_solid, "登西台向右推杆后西瓣开启")
	await walk(10.4) # drop off right edge of west balcony & walk under balcony through open Gate 3!
	await walk(0)
	check(game.current == "A2_19" and not hero.shrimp_unlocked, "空手解开三瓣折返谜题进入滴酸归井")

func solve_folds() -> void:
	var had_shrimp: bool = hero.shrimp_unlocked
	await walk(32, 0, 0, 230)
	var blocks: Array = game.room.by_kind.ToggleBlock
	check(not blocks[0].is_solid and blocks[1].is_solid, "东拨第一杆后第二瓣仍挡路")
	await walk(25.6)
	check(blocks[0].is_solid and not blocks[1].is_solid, "中间反拨后第二瓣开启")
	await walk(28.3, 1)
	await walk(32)
	check(game.current == "A2_21" and hero.shrimp_unlocked == had_shrimp, "跳过杆轴空手穿过两瓣")

func cross_salt_ferry() -> void:
	var had_shrimp: bool = hero.shrimp_unlocked
	await walk(11.55)
	var raft: AnimatableBody2D = game.room.by_kind.AcidRaft[0]
	check(not game.room.by_kind.Salt[0].visible and game.room.salt_activation_times.has("east_brine"), "把盐推进酸池后启动酸筏")
	await ticks(95)
	await walk(15.5, 1)
	check(hero.is_on_floor() and absf(hero.position.y - raft.position.y + 3.0) < 1.0, "L0 落在盐筏上")
	await walk(15.5, 1)
	check(game.current == "A2_21" and hero.is_on_floor() and absf(hero.position.y - raft.position.y + 3.0) < 1.0,
		"在最高的盐筏上空手仍够不到大腔西井")
	await walk(21, 1)
	await walk(32)
	check(game.current == "A2_22" and hero.shrimp_unlocked == had_shrimp, "空手从盐筏跳上东岸")

func descend_to_altar() -> void:
	var had_shrimp: bool = hero.shrimp_unlocked
	var health: int = hero.half_hearts
	await walk(16)
	await walk(18.5, 1)
	await walk(18.5, 1)
	check(game.current == "A2_22" and absf(hero.position.y / 16 - 12.0) < 0.1, "空手进不了大腔东井")
	await walk(19.45)
	if not check(await wait_for_drop(), "等回水口胃酸滴落地再过"):
		return
	await walk(23.55, 0, 100)
	if not check(game.current == "A2_26" and hero.shrimp_unlocked == had_shrimp and hero.half_hearts == health,
		"无伤穿过滴酸落入沉井"):
		return
	await walk(15)
	check(game.checkpoint_room == "A2_26" and hero.half_hearts == hero.health_limit, "沉井祭坛保存并补满血")
	await walk(8.3)
	await walk(5.5, 1)
	await walk(0)
	check(game.current == "A2_25", "进入胃底逆流")

func cross_shallows() -> void:
	await walk(28.1, 1)
	await walk(27.1)
	await walk(24.3, 1)
	if not check(absf(hero.position.y / 16 - 8.0) < 0.1, "从沉井侧空手登上逆流东骨台"):
		return
	await walk(21.3)
	await walk(18.0, 0, 0, 66)
	if not check(hero.position.x >= 20.75 * 16 and absf(hero.position.y / 16 - 12.0) < 0.1,
		"低处按住向左仍被向右的逆流挡回"):
		return
	await walk(26.55)
	await walk(27.85, 1)
	await walk(27.1)
	await walk(24.6, 1)
	await walk(23.1)
	await walk(19.4, 1)
	if not check(absf(hero.position.y / 16 - 8.0) < 0.1, "越过三格风口落在中段骨台"):
		return
	await walk(14.35)
	await walk(11.3, 1)
	if not check(absf(hero.position.y / 16 - 8.0) < 0.1, "越过第二段风口落在西骨台"):
		return
	await walk(9.25)
	await walk(6.5, 1)
	await walk(0)
	if not check(game.current == "A2_24", "抵达蓝泪浅滩"):
		return
	var jellies: Array = game.room.by_kind.get("ElectricJelly", [])
	if not check(jellies.size() == 2, "蓝泪浅滩左右各有一只水母"):
		return
	await walk(22.1)
	if not check(await wait_for_jelly_dive(jellies[1]), "东潭水母正潜入水面以下"):
		return
	await walk(18.35, 1)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 12.0) < 0.1
		and hero.position.x > 13 * 16 and hero.position.x < 19 * 16
		and hero.half_hearts == hero.health_limit, "空手跃过东潭，无伤落在池心礁石"):
		return
	await walk(13.18)
	if not check(await wait_for_jelly_dive(jellies[0]), "西潭水母正潜入水面以下"):
		return
	await walk(9.5, 1)
	await walk(0)
	check(game.current == "A2_23" and hero.half_hearts == hero.health_limit, "空手两跳无伤通过蓝泪浅滩")

func wait_for_jelly_dive(jelly: Node2D) -> bool:
	for _i in 200:
		if jelly.position.y >= 12.5 * 16:
			return true
		await physics_frame
	return false

func climb_to_west_shaft() -> void:
	await walk(16)
	await walk(13.7, 1)
	await walk(3.5)
	var pocket: Node2D = game.room.by_kind.DarkPocket[0]
	var orange: Node2D = game.room.by_kind.Orange[0]
	check(pocket.discovered and hero.body_rect().has_point(orange.position), "走进暗檐点亮暗龛并摸到补给橘")
	await walk(5.7)
	for x in [6.6, 7.6, 8.7, 9.3, 9.5, 9.5]:
		if game.current == "A2_23":
			await walk(x, 1)
	check(game.current == "A2_19", "沿两格骨台攀上归井")

func wait_drop_index(idx: int) -> bool:
	var emitters: Array = game.room.by_kind.Act2AcidDrop
	if idx >= emitters.size():
		return false
	var emitter: Node2D = emitters[idx]
	for _i in 240:
		if emitter.get_meta("landed"):
			return true
		await physics_frame
	return false

func climb_return_wells() -> void:
	# Cross blue-tears pool, confirm brittle lid blocks empty-handed drop to A2_23,
	# then climb the 5-step dual staggered acid-drip ascent to A2_18!
	await walk(18.2)
	await walk(13.2, 1) # leap cleanly over 4-tile blue-tears pool
	await walk(9.5)
	check(game.current == "A2_19" and absf(hero.position.y / 16 - 12.0) < 0.2 and game.broken_rocks.A2_19.is_empty(),
		"归井底口脆岩井盖稳稳托住空手玩家（不误坠底排）")
	await walk(7.2)
	await wait_drop_index(0) # wait west acid drop (col 5)
	await walk(6.3, 1, 24) # Step 1 (c4..6, r10), safe on col 6!
	await wait_drop_index(1) # wait east acid drop (col 9)
	await walk(8.4, 1, 24) # Step 2 (c8..10, r08), safe on col 8!
	await walk(6.3, 1, 24) # Step 3 (c4..6, r07), safe on col 6!
	await wait_drop_index(1) # wait east acid drop (col 9)
	await walk(8.4, 1, 24) # Step 4 (c8..10, r05), safe on col 8!
	await walk(7.2, 1, 24) # Step 5 (c6..7, r03)!
	await walk(7.2, 1, 36) # jump UP into A2_18!
	check(game.current == "A2_18" and game.entry == "from_A2_19",
		"空手看准双列错拍发光酸滴间隙，沿五级骨台攀上观潮下厅")

func reach_shrine() -> void:
	await walk(10, 1)
	await walk(11.55)
	await walk(14.6, 1)
	await walk(25.55)
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	if not check(not game.room.channels.has("a2_tide_gallery") and gate.collision_layer != 0
		and hero.position.x < gate.position.x, "平走穿过杆轴下方，圣堂门保持关闭"):
		return
	await walk(18.5)
	await walk(17.1, 1)
	if not check(hero.is_on_floor() and absf(hero.position.y / 16 - 13.0) < 0.1, "从下厅干地空手跃上两格骨台"):
		return
	await walk(15.7)
	check(game.room.channels.has("a2_tide_gallery"), "落上骨台后向左拨杆，圣堂门常开")
	await walk(32)
	if not check(game.current == "A2_12" and game.entry == "from_A2_18_service" and not hero.shrimp_unlocked,
		"下厅近道通往虾灵内殿"):
		return
	await walk(14)
	check(hero.shrimp_unlocked and game.checkpoint_room == "A2_12", "抵达祭坛获得虾灵并存档")
	check(game.saved_unlocked_channels.has("A2_18:a2_tide_gallery"), "祭坛保存观潮廊近道")

func open_sanctuary() -> void:
	await walk(0, 0, 0, 135)
	if not check(game.current == "A2_12" and game.room.by_kind.Gate[1].collision_layer != 0,
		"西侧落闸挡住原路掉头，虾灵内殿只剩裂柱方向"):
		return
	# 连续覆盖旧单向顶板的三列，先试硬地反冲，再试起跳叠加虾炮。
	for x in [11.5, 12.5, 13.5]:
		await walk(x)
		var peak_y := await recoil_peak()
		jump_input()
		await ticks(5)
		peak_y = minf(peak_y, await recoil_peak())
		if not check(peak_y > 11.0 * 16 and game.current == "A2_12"
			and game.broken_rocks.A2_12.is_empty() and not game.room.channels.has("a2_shrimp_grille"),
			"裂柱完整时，直接向上反冲始终够不到第 11 行"):
			return
	await walk(15.55)
	await shoot(Vector2.RIGHT)
	if not check(game.broken_rocks.A2_12.has(Vector2i(16, 14)), "第一枪击碎封路裂柱"):
		return
	await walk(17.4)
	check(await recoil_peak() > 14.9 * 16, "向左侧柔肉打炮，脚底不离地")
	await walk(18.45, 1)
	check(absf(hero.position.y / 16 - 15.0) < 0.1, "普通跳够不到四格骨台")
	check(await recoil_peak() < 11.0 * 16, "向相邻硬骨打炮，反冲越过骨台")
	check(absf(hero.position.y / 16 - 11.0) < 0.1, "向脚下硬骨开炮反冲登台")
	await walk(14.6)
	check(game.room.channels.has("a2_shrimp_grille"), "高台骨杆开启外厅")
	await walk(21.65)
	check(hero.position.x > 21.5 * 16 and absf(hero.position.y / 16 - 13.0) < 0.1, "从内殿穿过骨栅返回外厅")
	await walk(18.45)
	await shoot(Vector2.DOWN)
	await walk(14.6)

func recoil_peak() -> float:
	var peak: float = hero.position.y
	fire_input(Vector2.DOWN)
	for _i in 54:
		await physics_frame
		peak = minf(peak, hero.position.y)
	return peak

func return_via_gallery() -> void:
	await walk(11.1, 1)
	await walk(8.55)
	await walk(6.4, 1)
	await walk(4.6)
	await walk(0, 1)
	if not check(game.current == "A2_18" and game.entry == "from_A2_12", "沿内殿返程台进入观潮上廊"):
		return
	await walk(28.15)
	await walk(21.6, 1, 48, 70)
	check(hero.position.x > 22 * 16 and absf(hero.position.y / 16 - 10.0) < 0.1, "普通跳落在干槽")
	await walk(21.5, 2, 48, 65)
	check(hero.position.x > 22 * 16 and hero.position.y > 8 * 16, "干槽软底无法向下开炮跳上左岸")
	await walk(27.6)
	for _step in 3:
		await walk(28.6, 1)
	await walk(28.15)
	await recoil_cross_left(20.6)
	check(hero.position.x < 22.8 * 16 and hero.position.y <= 4.2 * 16, "第二拍背身横射飞越六格断崖")
	await walk(20.0, 2, 80)
	check(game.current == "A2_09" and game.broken_rocks.A2_09.is_empty(), "观潮上廊单向返程，主井盖仍封闭")
	await walk(20.2, 2)
	await walk(18.5, 2)

func open_east_door() -> void:
	await walk(32)
	if not check(game.current == "A2_10", "从岔厅向东重走落管"):
		return
	await walk(22.5, 0, 100)
	if not check(game.current == "A2_12" and game.room.channels.has("a2_shrimp_grille"), "重进外厅时骨栅持续开启"):
		return
	await walk(27.1)
	await walk(28.48, 2)
	await shoot(Vector2.RIGHT)
	await walk(32)
	check(game.current == "A2_13", "破开东口裂岩进入回流大腔")

func return_via_north() -> void:
	await walk(0)
	if not check(game.current == "A2_12" and game.entry == "from_A2_13", "由大腔西岸折返圣堂"):
		return
	await walk(27, 1)
	await walk(24.85)
	jump_input()
	await ticks(9)
	await walk(22.5)
	await walk(21.55, 2)
	await walk(23.43, 1)
	if game.current == "A2_12":
		fire_input(Vector2.DOWN)
		for _i in 54:
			if game.current != "A2_12":
				break
			await physics_frame
	if not check(game.current == "A2_10", "虾炮反冲攀出圣堂北管"):
		return
	await walk(21.6)
	await walk(16, 2)
	await walk(0)
	if not check(game.current == "A2_09", "经落管西岸回到裂墙下厅"):
		return
	await cross_front_acid_west()
	await walk(6.8)
	for x in [7.65, 5.5, 5.5, 5.5, 5.5]:
		if game.current == "A2_09":
			await walk(x, 2)
	check(game.current == "A2_01", "从裂墙下厅攀回贲门")

func cross_front_acid_west() -> void:
	await walk(15.48)
	await walk(13.55, 1)
	await walk(8.6, 1)
