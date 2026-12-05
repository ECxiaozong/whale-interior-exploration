extends SceneTree
## 正式地图连续试玩。只注入方向、跳跃与射击，不修改能力、箱位或机关状态。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var game
var hero
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("STOMACH_FAIL ", message, " ", game.current, " ", hero.position / 16)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

## jump 为 1 时普通跳，为 2 时起跳后向下开虾。
func walk(x: float, jump := 0, settle := 48) -> void:
	var source: String = game.current
	var direction := signf(x * 16 - hero.position.x)
	var action := "wr_right" if direction > 0 else "wr_left"
	if jump: hero._jump_requested = true
	for i in 260:
		if jump == 2 and i == 16: hero._shot_aim = Vector2.DOWN
		if game.current != source: break
		if (hero.position.x - 16 * x) * direction >= -0.1:
			Input.action_release(action)
			if i >= 17 or jump != 2: break
		else: Input.action_press(action)
		await physics_frame
	Input.action_release(action)
	await ticks(settle)

func shoot(dir: Vector2) -> void:
	hero._shot_aim = dir
	await ticks(54)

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
	# 四倍速，物理步长仍为 1/60 秒。
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	for section in [enter_stomach, well_round_trip, cross_acid, deliver_cargo, light_wicks, open_pair, raise_raft, finish_loop, return_to_throat, reverse_salt_well]:
		await section.call()
		if failures: break
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	root.get_node("AudioManager").stop_all()
	var drained := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drained: await process_frame
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) != before: failures += 1
	print("STOMACH_PASS" if failures == 0 else "STOMACH_FAIL")
	quit(0 if failures == 0 else 1)

func enter_stomach() -> void:
	game.enter("A1_07", "from_south")
	await ticks(10)
	await walk(0)
	check(game.current == "A2_01" and not hero.shrimp_unlocked, "井底西口")
	await walk(32)
	check(game.current == "A1_07", "原路回井")
	await walk(0)
	await walk(15)
	check(hero.position.x > 17 * 16 and not hero.shrimp_unlocked, "空手被裂岩挡住")
	for x in [18.6, 21.7, 24.6, 21.4]:
		await walk(x, 1)
	await walk(19)
	check(hero.shrimp_unlocked and game.checkpoint_room == "A2_01", "高台授虾")
	await walk(28)
	await walk(17.5)
	await shoot(Vector2.LEFT)
	await walk(10)
	await shoot(Vector2.LEFT)
	await walk(0)
	check(game.current == "A2_02", "破墙点烛")

func well_round_trip() -> void:
	await walk(17)
	for x in [16.0, 13.9, 16.1, 13.9, 16.1, 13.9]:
		await walk(x, 2, 72)
	await walk(15, 1, 55)
	await walk(15, 1, 55)
	check(game.current == "A1_05", "南井上行")
	await walk(14, 2)
	check(abs(hero.position.y / 16 - 13) < 0.1, "穿过骨台回主路")
	await walk(15.5)
	await shoot(Vector2.DOWN)
	await walk(16.4)
	check(game.current == "A2_02", "破井盖下行")

func cross_acid() -> void:
	await walk(19.8, 0, 140)
	await walk(12)
	await walk(9, 2)
	check(abs(hero.position.y / 16 - 28) < 0.1, "翻过肉褶")
	await walk(0)
	check(game.current == "A2_03", "大厅西口")
	await walk(25.35)
	await walk(21.6, 1)
	await ticks(80)
	await walk(16.4)
	await walk(10, 2)
	await walk(7.8, 2)
	await walk(5, 1)
	await walk(0)
	check(game.current == "A2_04", "越过酸沟")

func deliver_cargo() -> void:
	await walk(18.6, 0, 0)
	for i in 320:
		if game.room.elapsed >= 5.3: break
		await physics_frame
	await walk(10.2)
	check(game.room.by_kind.Gate[0].visible, "只运箱不开渡槽门")
	await walk(6.5, 1)
	check(game.room.channels.has("a2_cargo"), "载箱双板")
	await walk(0)
	check(game.current == "A2_05", "渡槽西口")

func light_wicks() -> void:
	await walk(23.3)
	check(game.checkpoint_room == "A2_05", "第二处祭坛")
	await walk(20, 1)
	await walk(16.3, 2)
	await walk(17.6, 2)
	await walk(14, 2)
	await walk(11, 2)
	await shoot(Vector2.UP)
	check(game.room.by_kind.Gate[0].visible, "单烛不开盲囊门")
	await walk(16)
	await walk(21.6)
	await walk(22.3)
	await walk(25.65)
	await shoot(Vector2.RIGHT)
	check(game.room.channels.has("a2_wicks"), "双烛开门")
	await walk(11)
	await walk(8, 1)
	await walk(0)
	check(game.current == "A2_06", "盲囊西口")

func open_pair() -> void:
	await walk(16.4)
	check(game.room.by_kind.Gate[0].visible, "单箱不开双重胃闸")
	await walk(16.5, 2, 72)
	await shoot(Vector2.LEFT)
	await walk(9, 1)
	await walk(5.5, 0, 90)
	check(game.current == "A2_07", "双盘入井")

func raise_raft() -> void:
	await walk(7.8, 0, 95)
	await walk(11.7, 0, 125)
	check(not game.room.by_kind.Salt[0].visible, "盐溶升筏")
	await walk(16, 2)
	await walk(20.6)
	await walk(23.8, 1)
	await walk(32)
	check(game.current == "A2_08", "盐井东岸")

func finish_loop() -> void:
	await walk(7.6, 0, 80)
	await walk(18)
	await walk(15)
	await walk(21.8, 1)
	await walk(26.4)
	await shoot(Vector2.RIGHT)
	await walk(29.6)
	check(game.saved_special_oranges.has("7"), "东壁暗龛")
	await walk(22.7)
	await walk(24)
	hero._jump_requested = true
	await ticks(16)
	hero._shot_aim = Vector2.DOWN
	await ticks(8)
	await walk(25.5)
	await shoot(Vector2.UP)
	check(game.room.channels.has("a2_loop"), "环路点烛")
	await walk(22.5, 2)
	await walk(20.6, 2)
	check(hero.half_hearts == 4, "内环健康返回")
	check(game.current == "A2_05", "内环回廊")

func return_to_throat() -> void:
	await walk(15.5)
	await walk(15.5, 2, 66)
	await walk(19.3, 2)
	await walk(24)
	await walk(32)
	check(game.current == "A2_04", "回到渡槽")
	await walk(7.2)
	await walk(13, 2)
	await walk(19.5)
	await walk(19.5, 2)
	await walk(23, 1)
	await walk(32)
	check(game.current == "A2_03", "回酸沟")
	await walk(10.5)
	await walk(17, 2)
	await walk(21.6)
	await walk(25.7, 1)
	await walk(32)
	check(game.current == "A2_02", "回胃穹")
	await walk(9.5)
	await shoot(Vector2.RIGHT)
	check(not game.broken_rocks.A2_02.is_empty(), "破岩穿回大厅")
	await walk(32)
	check(game.current == "A2_01", "回贲门")
	await walk(15.5)
	await shoot(Vector2.RIGHT)
	await walk(32)
	check(game.current == "A1_07", "带虾返回井底")

func reverse_salt_well() -> void:
	# 另测刚才没有走过的反向分支，保留同一局谜题状态。
	game.enter("A2_08", "start")
	await ticks(48)
	# 从盐井东岸反向回渡。
	await walk(0)
	await walk(21.0, 1)
	await walk(15)
	await walk(10, 1)
	await walk(3.6)
	await walk(3.5, 2)
	await walk(5.5, 1)
	await walk(4.4, 2)
	await walk(4.4, 1)
	check(game.current == "A2_06", "从盐井穿回双闸")
	await walk(6.6, 1)
	await walk(32)
	check(game.current == "A2_05", "双盘回程保持")
