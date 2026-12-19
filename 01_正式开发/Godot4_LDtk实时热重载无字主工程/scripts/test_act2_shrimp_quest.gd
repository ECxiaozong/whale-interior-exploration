## @playthrough_test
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

func drop_through_membrane() -> void:
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(5)
	Input.action_release(&"wr_down")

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
	sections.append_array([open_east_door, return_via_north, verify_a2_09_west_alcove])
	return sections

func result_name() -> String:
	return "ACT2_SHRIMP_QUEST"

# Fixed FPS advances scene timers faster than the audio mixer runs.
func finish_playthrough_audio() -> void:
	root.get_node("AudioManager").stop_all()
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame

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
	await finish_playthrough_audio()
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
	check(hero.position.x >= 4.8 * 16 and game.broken_rocks.A2_09.is_empty(), "西侧裂墙和骨箱挡住空手玩家")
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
	check(game.current == "A2_09" and hero.is_on_floor() and absf(hero.position.y - 192) < 1, "走过副井瓣膜不会自动下落")
	await walk(24.4)
	check(await wait_for_drop(), "等岔厅胃酸滴落地再过")
	await walk(32)
	if not check(game.current == "A2_10" and hero.half_hearts == hero.health_limit, "无伤越过酸沟和滴酸"):
		return
	var lamps: Array = game.room.by_kind.get("AnglerLure", [])
	check(lamps.size() == 2 and lamps.any(func(lamp): return lamp.position.x < 16 * 16),
		"落管左岸与井口各有一盏垂须灯")
	await walk(16.5)
	await walk(26, 1, 48, 65)
	if not check(game.current == "A2_12" and game.entry == "from_A2_10" and not game.saved_special_oranges.has("11"),
			"空手跳过落管会先落入圣堂，够不到上层秘果"):
		return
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
	# ANTI_CHEESE: 隔墙看得见虾灵，空手不能穿过裂岩授能或东出。
	await walk(13.5, 1, 30, 65)
	check(game.current == "A2_12" and hero.position.x > 21 * 16 and not hero.shrimp_unlocked
		and game.broken_rocks.A2_12.is_empty(), "西侧裂柱挡住空手玩家")
	await walk(22.5)
	await walk(29.2, 1, 36, 90)
	check(game.current == "A2_12" and hero.position.x < 28 * 16 and not hero.shrimp_unlocked, "空手不能东出回流大腔")
	await walk(24.6)
	await walk(23.1, 0, 110)
	check(game.current == "A2_20" and game.entry == "from_A2_12", "外厅沿南井下潜")

func cross_folds() -> void:
	await walk(23.5, 0, 36)
	await walk(19.5, 0, 36)
	await walk(21.5, 0, 60)
	check(game.current == "A2_20" and absf(hero.position.y / 16.0 - 12.0) < 0.1, "从北井落到东侧平箱道")
	var upper_stop = game.room.entities["106"]
	var bridge = game.room.entities["107"]
	var lower_stop = game.room.entities["121"]
	var crate: PhysicsBody2D = game.room.entities["105"]
	var gate: StaticBody2D = game.room.entities["101"]
	# ANTI_CHEESE: 未拨杆时直接登二楼推箱，蓝相挡闸应阻止落箱。
	await walk(20.65, 1)
	await walk(23.55, 1)
	await walk(20.2, 1)
	await walk(16.6, 0, 24, 90)
	check(upper_stop.is_solid and lower_stop.is_solid and not bridge.is_solid and absf(crate.position.x - 17.5 * 16) < 1,
		"贪心直推二楼骨箱被蓝相挡闸锁住，且前方橙桥为虚影")
	# 2. 单长按压板验证：走过一楼拉杆不自动触发；自己踩下压板虽开门，但松开走近门即复闭
	await walk(21.5, 0, 72)
	await walk(20.8)
	await walk(13.2, 1)
	check(upper_stop.is_solid and lower_stop.is_solid and not bridge.is_solid, "走过一楼换相骨杆不自动换相")
	await walk(9.8)
	check(not gate.visible, "单人踩住长按压板时西闸开启")
	await walk(6.8, 1)
	check(gate.visible and gate.collision_layer != 0, "离开长按压板后西闸立即关闭")
	# 3. 正解：靠近一楼拉杆按交互键拨动 -> 二楼橙桥凝实且蓝闸收起 -> 推骨箱落槽长按压板开西门
	await walk(8.3)
	await walk(12.2, 1)
	await walk(15.5)
	check(pull_lever("deep_fold"), "靠近一楼换相骨杆后手动拨动")
	await ticks(24)
	check(not upper_stop.is_solid and not lower_stop.is_solid and bridge.is_solid, "拨动拉杆后两处蓝块收起、二楼四格橙桥凝实")
	await walk(21.6)
	await walk(20.65, 1)
	await walk(23.55, 1)
	await walk(20.2, 1)
	await walk(11.2, 0, 80, 260)
	check(crate.position.y > 12.5 * 16 and crate.position.x < 11.2 * 16, "骨箱越过橙桥坠入一楼承重深槽")
	await walk(6.8, 0, 60)
	check(not gate.visible, "骨箱持续压住西槽压板，保持西口长按骨闸开启")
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
	check(hero.try_interact_altar(), "靠近沉井祭坛按 E 保存")
	await ticks(12)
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
	# A2_19：先登东夹层触碰水晶使西井橙台凝实 -> 攀橙台登中台悬石 -> 轻跳碰水晶切换蓝台登顶入 A2_18
	var blocks: Array = game.room.by_kind.ToggleBlock
	check(not blocks[0].is_solid and not blocks[1].is_solid and blocks[2].is_solid, "初始西井橙台为虚、高处蓝台为实")
	await walk(18.0)
	await walk(18.0, 1)
	await walk(20.0, 1)
	await walk(22.0, 1)
	if not check(blocks[0].is_solid and blocks[1].is_solid and not blocks[2].is_solid,
			"登上东夹层触碰水晶，西井下中双级橙台凝实、高层蓝台虚化"):
		return
	await walk(18.5, 0, 24)
	await walk(21.0, 0, 48)
	await walk(11.4)
	await walk(9.2, 1, 32)
	await walk(6.0, 1, 32)
	await walk(11.2, 1, 32)
	await walk(12.5)
	await walk(12.5, 1, 48)
	check(not blocks[0].is_solid and blocks[2].is_solid and blocks[3].is_solid, "登中台触碰水晶后切换相位，高层蓝台凝实")
	await walk(10.0, 1, 24)
	await walk(9.2)
	await walk(6.8, 1, 24)
	await walk(6.8, 1, 24)
	if game.current == "A2_19":
		await walk(7.2, 1, 40)
	check(game.current == "A2_18" and game.entry == "from_A2_19", "借蓝橙双相折返攀上观潮下厅")

func reach_shrine() -> void:
	await walk(8.35, 0, 36)
	await walk(10.0, 1, 40)
	await walk(12.5, 1, 24)
	await walk(14.6, 1)
	await walk(18.7, 1)
	# 低顶压缩了腾空时间，从骨台边缘跑出后再起跳。
	await walk(20.7, 0, 0)
	await walk(26.4, 1)
	if not check(game.current == "A2_18" and hero.position.x > 24 * 16 and hero.half_hearts == hero.health_limit,
			"从沉锚顶跳上骨台，无伤越过酸池"):
		return
	await walk(32)
	if not check(game.current == "A2_12" and game.entry == "from_A2_18_service" and not hero.shrimp_unlocked,
			"从观潮下厅进入虾灵内殿"):
		return
	await walk(2.5)
	await climb_shrine_steps()
	await climb_crate_ledge()
	await walk(2.5, 1)
	var anchor: Node2D = game.room.by_kind.CounterweightAnchor[0]
	var start_y := anchor.position.y
	await walk(5.4)
	await walk(9.6, 1)
	# ANTI_CHEESE: 只留第一只箱子在托盘上，离开后沉锚不能保持高位。
	if not check(anchor.position.y > start_y - 16, "单箱不能保持沉锚升起"):
		return
	await walk(7.4)
	if not check(anchor.position.y < start_y - 5 * 16, "从右侧推第二只箱子上托盘，沉锚升起"):
		return
	await climb_shrine_steps()
	await walk(9.5, 1)
	await walk(12.8, 1)
	await walk(16.7, 1)
	# ANTI_CHEESE: 首次进坛就封住上层退路，空手回头仍能按 E，不能摔入试射区。
	await walk(0, 0, 12, 50)
	if not check(not hero.shrimp_unlocked and hero.position.x >= 16 * 16 and hero.position.y <= 5.1 * 16,
			"未按 E 不授虾，向左仍留在祭坛旁"):
		return
	check(hero.try_interact_altar(), "按 E 触碰虾灵神龛开启授能仪式")
	await ticks(25)
	check(hero.shrimp_unlocked and game.checkpoint_room == "A2_12", "抵达祭坛获得虾灵并存档")

func climb_shrine_steps() -> void:
	await walk(4, 1)
	await walk(2.5, 1)
	await walk(4.5, 1)

func climb_crate_ledge() -> void:
	await walk(5.8)
	jump_input()
	await ticks(14)
	await walk(4.5)

# 默认方向键走物理键轮询，不能用 wr_shoot 代替。
func shoot_arrow(key: Key, direction: Vector2) -> void:
	var shots := []
	var observe := func(aim: Vector2, _hit: Object, _recoil: bool): shots.append(aim)
	hero.shot_fired.connect(observe)
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await ticks(6)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await ticks(64)
	hero.shot_fired.disconnect(observe)
	check(shots == [direction], "单按方向键应向对应方向发射一次：" + str(direction))

func open_sanctuary() -> void:
	# ANTI_CHEESE: 领虾后持续向左、空炮、只破一列均不能从维修口退回观潮厅。
	await walk(0, 0, 16, 180)
	if not check(game.current == "A2_12" and hero.position.x >= 15 * 16 and hero.position.y > 14 * 16,
			"领虾后可落到试射区，左门仍锁"):
		return
	await shoot_arrow(KEY_RIGHT, Vector2.RIGHT)
	await walk(0, 0, 12, 48)
	if not check(hero.position.x >= 15 * 16 and game.broken_rocks.A2_12.is_empty(), "打空后仍不可向左"):
		return
	await shoot_arrow(KEY_UP, Vector2.UP)
	await shoot_arrow(KEY_DOWN, Vector2.DOWN)
	await shoot_arrow(KEY_LEFT, Vector2.LEFT)
	await walk(18.5)
	for column in 2:
		jump_input()
		await ticks(12)
		await shoot_arrow(KEY_RIGHT, Vector2.RIGHT)
		if not check(game.broken_rocks.A2_12.has(Vector2i(19 + column, 11)), "跳射逐列打通内外厅裂柱"):
			return
		if column == 0:
			await walk(0, 0, 12, 60)
			if not check(hero.position.x >= 15 * 16, "只打穿第一列不能退回"):
				return
			await walk(18.5)
	await walk(22.5, 1)
	check(hero.position.x > 21 * 16 and hero.is_on_floor(), "从内殿跳穿裂柱到达外厅")

func return_via_gallery() -> void:
	await walk(21.45, 0, 30)
	await walk(14.5, 1)
	await walk(9.5, 1)
	await walk(5.6, 1)
	await walk(4.4, 2)
	# 存档后托盘仍在下方。从骨台边缘跳出岩檐，向下开虾折返上层。
	await walk(5.25, 0, 0)
	await walk(5.85, 1, 11)
	fire_input(Vector2.DOWN)
	await ticks(9)
	await walk(2.5)
	await shoot(Vector2.LEFT)
	await walk(0)
	if not check(game.current == "A2_18" and game.entry == "from_A2_12", "沿内殿返程台进入观潮上廊"):
		return
	# 上廊东侧有脆岩，单独破开，不能破坏主井盖。
	await walk(27.5)
	await shoot(Vector2.LEFT)
	await walk(22.5)
	await walk(20.4, 2)
	if not check(game.current == "A2_09" and game.entry == "from_A2_18_gallery" and game.broken_rocks.A2_09.is_empty(),
			"观潮上廊反冲回副井，主井盖仍封闭"):
		return
	await walk(20.4, 2)

func open_east_door() -> void:
	await walk(32)
	if not check(game.current == "A2_10", "从岔厅向东重走落管"):
		return
	await walk(16.5)
	await walk(26, 1, 48, 65)
	await walk(22.5, 0, 100)
	if not check(game.current == "A2_12" and game.broken_rocks.A2_12.has(Vector2i(20, 11)),
			"重进外厅时裂柱保持打通"):
		return
	await walk(26.6, 1)
	jump_input()
	await ticks(14)
	await shoot(Vector2.RIGHT)
	await walk(31, 1, 48, 90)
	check(game.current == "A2_13" and game.entry == "from_A2_12", "破开东口裂岩进入回流大腔")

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
	await walk(21.4, 2)
	await walk(19.5, 0, 12)
	fire_input(Vector2.DOWN)
	await ticks(4)
	await walk(21.5, 0, 36)
	await walk(21.5, 1)
	await walk(16.5, 1)
	await walk(11.4, 1)
	await walk(10.5, 1)
	await walk(8.5, 1)
	await walk(4.5)
	await walk(0, 1)
	if not check(game.current == "A2_09", "经落管西岸回到裂墙下厅"):
		return
	await cross_front_acid_west()
	await walk(6.5)
	await shoot(Vector2.LEFT)
	check(not game.broken_rocks.A2_09.has(Vector2i(4, 11)), "A2_09东侧开枪被骨箱挡住，打不到西向脆岩")
	await walk(6.8)
	await walk(7.65, 2)
	await walk(5.5, 1)
	await walk(5.5, 1)
	await walk(5.5, 1)
	await walk(5.5, 2)
	if game.current == "A2_09":
		await walk(5.5, 2)
	check(game.current == "A2_01", "从裂墙下厅攀回贲门")

func verify_a2_09_west_alcove() -> void:
	game.enter("A2_09", "from_A2_11")
	await ticks(12)
	await walk(3.0, 0, 8)
	await shoot(Vector2.RIGHT)
	check(game.broken_rocks.A2_09.has(Vector2i(4, 11)), "从A2_11西侧击碎c04脆岩")
	await walk(6.8, 0, 48)
	if not check(game.current == "A2_09", "推箱未退出西门"):
		return
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	var crate: PhysicsBody2D = game.room.by_kind.Crate[0]
	check(not gate.visible and crate.position.x >= 6.8 * 16, "骨箱推入沉槽长按压板开启顶龛闸门")
	await walk(7.65, 2)
	await walk(8.5, 0, 8)
	await walk(10.8, 2, 24)
	await walk(15.3, 0, 36)
	check(game.saved_special_oranges.has("9"), "顶龛收取奇异橘子#9")

func cross_front_acid_west() -> void:
	await walk(15.48)
	await walk(13.55, 1)
	await walk(8.6, 1)
