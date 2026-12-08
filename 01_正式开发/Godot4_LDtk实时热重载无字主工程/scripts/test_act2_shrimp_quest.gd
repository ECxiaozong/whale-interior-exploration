extends SceneTree
## 正式地图连续试玩。运动、跳跃和射击均通过游戏输入，机关由房间自行结算。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const LeverFX := preload("res://scripts/lever_fx.gd")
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

func pull_lever(channel: String) -> bool:
	for lever in game.room.by_kind.get("ToggleSwitch", []):
		if lever is LeverFX.Lever and lever.channel == channel and lever.interact_now(hero):
			return true
	return false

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
	await walk(25.5, 0, 95)
	await walk(30.0, 0, 12, 70)
	check(game.current == "A2_20" and hero.position.x < 28 * 16 and game.broken_rocks.A2_20.is_empty(),
		"东口脆岩挡住空手玩家，无法误入后期胃底区")
	var blocks: Array = game.room.by_kind.ToggleBlock
	var crate: PhysicsBody2D = game.room.by_kind.Crate[0]
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	# 1. 贪心验证：未触碰一楼换相水晶直接登二楼推箱，被蓝相竖闸死死挡住
	await walk(22.6)
	await walk(21.6, 1)
	await walk(21.6, 1)
	await walk(19.6, 1)
	await walk(16.6, 0, 24, 90)
	check(blocks[0].is_solid and not blocks[1].is_solid and crate.position.x > 17.0 * 16,
		"贪心直推二楼骨箱被蓝相挡闸锁住，且前方橙桥为虚影")
	# 2. 防跳关验证：落回一楼先踩门前单板，双板闸门保持紧闭
	await walk(24.5, 0, 72)
	await walk(16.8)
	await walk(13.2, 1)
	await walk(11.4)
	await walk(7.0, 1)
	check(gate.visible and gate.collision_layer != 0, "仅人踩门前单板无法开启双板骨闸")
	# 3. 顿悟正解：触碰一楼换相水晶架实四格橙桥并收起蓝闸 -> 登二楼推骨箱落槽压住底板 -> 人踩门前板常开西门
	await walk(8.3)
	await walk(11.8, 1)
	await walk(15.8)
	check(not blocks[0].is_solid and blocks[1].is_solid, "触碰一楼水晶后蓝闸收起、二楼四格橙桥凝实")
	await walk(22.6)
	await walk(21.6, 1)
	await walk(21.6, 1)
	await walk(19.8, 1)
	await walk(11.2, 0, 80, 260)
	check(crate.position.y > 12.5 * 16 and crate.position.x < 11.2 * 16, "骨箱越过橙桥精准坠入一楼承重深槽")
	await walk(6.8, 0, 60)
	check(game.room.channels.has("a2_west_fold_return") and not gate.visible, "人箱双板同踩永久开启西门")
	await walk(0)
	check(game.current == "A2_19" and not hero.shrimp_unlocked, "空手解开双舱架桥落箱谜题进入肋窗双升井")

func solve_folds() -> void:
	# 从西侧进入 A2_20 向东去 A2_21（拿到虾炮后轰碎东口脆岩）
	await walk(8.3)
	await walk(11.8, 1)
	await walk(26.5)
	if game.broken_rocks.get("A2_20", {}).is_empty():
		await shoot(Vector2.RIGHT)
	await walk(32)
	check(game.current == "A2_21", "击碎胃摺室东口裂岩进入盐笼室")

func cross_salt_ferry() -> void:
	# A2_21 新谜题：登上西侧肋台对准二楼骨笼 1 格射击窄窗横射水晶，抽虚蓝托板漏盐入酸升筏！
	await walk(4.5)
	await walk(5.8, 1)
	await walk(7.8, 1)
	await walk(10.2, 1)
	check(game.room.by_kind.Salt[0].visible and game.room.by_kind.ToggleBlock[0].is_solid, "开枪前二楼岩盐稳托在封闭骨笼蓝板上")
	await shoot(Vector2.RIGHT)
	await ticks(70)
	var raft: AnimatableBody2D = game.room.by_kind.AcidRaft[0]
	check(not game.room.by_kind.ToggleBlock[0].is_solid and not game.room.by_kind.Salt[0].visible
		and game.room.salt_activation_times.has("east_brine"), "隔一格窄窗远程射中水晶抽虚蓝板，岩盐坠酸启动升降骨筏")
	await ticks(60)
	await walk(11.3, 0, 48)
	await walk(15.5, 1)
	check(hero.is_on_floor() and hero.half_hearts == hero.health_limit, "无伤登上浮起的胃酸骨筏")
	await walk(21.0, 1)
	await walk(32)
	check(game.current == "A2_22", "乘骨筏横渡胃酸池抵达东岸回水口")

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
	if game.current == "A2_23":
		await climb_to_west_shaft()
		await walk(8.5, 2, 36)
		await climb_left_stairs(true)
		return
	# A2_19 新谜题：借右副井蓝实踏台跃过中轴肋骨窗触碰水晶，显形左主井橙台折返攀升！
	var blocks: Array = game.room.by_kind.ToggleBlock
	check(blocks[0].is_solid and not blocks[1].is_solid, "进入双升井时右蓝台为实、左橙台为虚")
	await walk(21.4)
	await walk(19.6, 1)
	await walk(17.8, 1)
	await walk(15.6, 1)
	await walk(10.0, 1, 56)
	check(not blocks[0].is_solid and blocks[1].is_solid and blocks[2].is_solid, "穿过中轴肋骨窗触碰水晶后左主井双级橙梯同时凝实")
	if not hero.shrimp_unlocked:
		await walk(8.0, 0, 56)
		check(game.current == "A2_19" and absf(hero.position.y / 16 - 12.0) < 0.25 and game.broken_rocks.A2_19.is_empty(),
			"归井底口脆岩井盖稳稳托住空手玩家")
	else:
		await walk(6.5, 0, 40)
	await climb_left_stairs()

func climb_left_stairs(returning := false) -> void:
	await walk(4.5)
	await walk(5.8, 1, 24)
	await walk(6.8, 0, 12)
	if returning:
		# 返程可借第二拍反冲升到晶体高度，并在下落时横射换相。
		await walk(9.6, 2, 0)
		if game.room.toggle_phases.get("a2_19_ladder", 0) == 0:
			var crystal: Node2D = game.room.by_kind.ToggleSwitch[0]
			for i in 30:
				if absf(hero.body_rect().get_center().y - crystal.position.y) <= 8.0 and hero._cooldown == 0:
					fire_input(Vector2.RIGHT)
					break
				await physics_frame
		await ticks(42)
		var blocks: Array = game.room.by_kind.ToggleBlock
		check(not blocks[0].is_solid and blocks[1].is_solid and blocks[2].is_solid,
			"沿归井返程时可射中晶体并踩实橙梯")
	else:
		await walk(9.6, 1, 24)
	await walk(9.2, 0, 12)
	await walk(6.2, 1, 24)
	await walk(6.8, 0, 12)
	await walk(8.6, 1, 24)
	await walk(8.2, 0, 12)
	await walk(6.8, 1, 36)
	if game.current == "A2_19":
		await walk(7.4, 1, 40)
	check(game.current == "A2_18" and game.entry == "from_A2_19", "借显形的双级橙梯一气折返攀上观潮下厅")

func reach_shrine() -> void:
	# A2_18 下厅新谜题：先沿池面骨柱验证双门封路，再登观瀑露台踩限时压板，飞跃瀑布冲进气闸舱拨下常驻近道杆！
	await walk(10.0, 1, 28)
	await walk(19.5, 1, 24)
	await walk(21.1)
	var rush_gate: StaticBody2D = game.room.by_kind.Gate[0]
	var perm_gate: StaticBody2D = game.room.by_kind.Gate[1]
	if not check(rush_gate.visible and perm_gate.visible and hero.position.x < rush_gate.position.x,
		"未踩限时压板前潮汐能量闸与圣堂门均关闭"):
		return
	await walk(12.5, 0, 12, 150)
	await walk(10.2, 1, 28)
	await walk(7.8, 1, 28)
	await walk(7.8, 1, 28)
	await walk(11.8, 1, 28)
	check(not rush_gate.visible, "登上观瀑露台踩下限时压板打开潮汐能量闸")
	await walk(15.3, 0, 24)
	await walk(20.0, 1, 24)
	await walk(25.2, 1, 48)
	await walk(24.5, 0, 24)
	check(perm_gate.visible and not game.room.channels.has("a2_tide_gallery"), "走过气闸舱拉杆不开近道")
	check(pull_lever("a2_tide_gallery"), "在气闸舱内靠近拉杆后拨动")
	await ticks(24)
	check(game.room.channels.has("a2_tide_gallery") and not perm_gate.visible, "限时内跃瀑踏浪冲入气闸舱拨开圣堂常驻近道")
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
	await walk(15.1)
	check(not game.room.channels.has("a2_shrimp_grille"), "登上高台经过骨杆不自动开栅")
	check(pull_lever("a2_shrimp_grille"), "靠近高台骨杆后拨动")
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
