extends SceneTree
## 咽喉往返和上颚骨室。通关使用真实输入，能力绕行测试从机关旁开始。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var game
var hero
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("THROAT_FAIL ", message, " ", game.current, " ", hero.position / 16)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func walk(x: float, jump := false) -> void:
	var source: String = game.current
	var direction := signf(x * 16 - hero.position.x)
	var action := "wr_right" if direction > 0 else "wr_left"
	Input.action_press(action)
	if jump:
		hero._jump_requested = true
	for i in 270:
		await physics_frame
		if game.current != source or (hero.position.x - 16 * x) * direction >= 0:
			break
	Input.action_release(action)
	await ticks(34)

func shaft() -> void:
	game.enter("A1_06", "from_west")
	await ticks(8)
	await walk(6)
	check(hero.try_interact_altar(), "下井前交互祭坛")
	check(game.room.by_kind.DarkPocket[0].illumination < 0.01, "主路不照亮暗道")
	await walk(25.72)
	check(game.current == "A1_06" and game.room.by_kind.DarkPocket[0].illumination < 0.01, "下到井内仍应隐藏上颚暗道")
	await walk(24.3)
	await walk(25.72)
	await ticks(35)
	check(game.current == "A1_07" and game.checkpoint_room == "A1_06", "祭坛转弯下井")
	check(not hero.shrimp_unlocked and not hero.octopus_unlocked and not hero.puffer_unlocked, "首次下井不授能力")
	check(game.room.by_kind.ElectricJelly.size() == 2, "上下井各有一只电水母")
	for x in [24.35,21.44,22.52,20.45,19.4,16.45,17.5,15.42,12.49,13.6,17.55,14.5,15.6]:
		if x == 20.45:
			var before: Array = game.room.by_kind.ElectricJelly.map(func(j): return j.position)
			await ticks(90)
			for i in before.size():
				var move: Vector2 = game.room.by_kind.ElectricJelly[i].position - before[i]
				check(absf(move.x) > 1 and absf(move.y) < 0.01, "水母确实水平巡游")
			await ticks(8)
		await walk(x)
	check(game.current == "A1_07" and absf(hero.position.y - 32 * 16) < 1 and hero.half_hearts == 4, "避开鱼刺下到井底")
	for x in [14.4,15.7,14.0,12.25,14.8,16.6,16.25,18.9,20.85,20.1,21.8,21.15,23.9,25.6]:
		if x == 14.0: await ticks(144)
		await walk(x, true)
	hero._jump_requested = true
	await ticks(55)
	await walk(24.0, true)
	await walk(21.8, true)
	check(game.current == "A1_06" and absf(hero.position.y - 192) < 1 and hero.half_hearts == 4, "普通跳无伤回到祭坛侧")

func sealed() -> bool:
	# 逐像素检查右侧唯一通道。即使无限抬升也不能从上、下绕过。
	for y in range(1, int(game.room.level.pxHei) + 1):
		if game.room.clear_at(Vector2(18.9 * 16, y), hero.body_rect().size):
			return false
	return true

func pull_to(x: float) -> void:
	Input.action_press("wr_cling")
	await ticks(12)
	await walk(x)
	Input.action_release("wr_cling")
	await ticks(35)

func lock_test() -> void:
	var boxes: Array = game.room.by_kind.Crate
	var bottom: CharacterBody2D = boxes[0]
	var middle: CharacterBody2D = boxes[1]
	var cap: CharacterBody2D = boxes[2]
	await walk(16.55)
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	for aim in [Vector2.RIGHT, Vector2.DOWN]:
		check(not hero._material(hero._ray(aim,1.2))[0], "箱面和落脚处吸收射击")
		hero._shot_aim = aim
		await ticks(35)
	await walk(14.4)
	hero._try_toggle()
	check(hero.inflated, "河豚确实膨胀")
	hero._shot_aim = Vector2(-1,1).normalized()
	await ticks(36)
	hero._set_size(false)
	hero.shrimp_unlocked = false
	hero.puffer_unlocked = false
	await walk(16.55)
	check(sealed() and absf(bottom.position.x-288)<1, "虾枪和河豚不能移箱或绕行")
	hero.octopus_unlocked = true
	Input.action_press("wr_cling")
	await ticks(12)
	check(hero._grip == bottom and sealed(), "只吸住不会解谜")
	await walk(15.75)
	Input.action_release("wr_cling")
	var paused := bottom.position
	await ticks(35)
	check(paused.x < 17.6*16 and bottom.position.distance_to(paused)<0.5
		and absf(cap.position.y-96)<1, "松手停在半途，仍有支撑就不落")
	await pull_to(9.55)
	check(sealed() and absf(cap.position.y - 128)<1 and absf(middle.position.y-176)<1, "第一次抽箱只落一层")
	await walk(11.2,true)
	await walk(16.55)
	await pull_to(14.15)
	check(absf(cap.position.y-160)<1 and middle.position.x<16*16, "第二次抽箱后落成台阶")
	await walk(15.8,true)
	await walk(18,true)
	await walk(22.45)
	await walk(24.5,true)
	await walk(27,true)
	check(game.saved_special_oranges.has("6"), "仅用章鱼和普通跳到达右上秘果")
	await walk(13.2)
	await walk(11.2,true)
	await walk(8.5)
	await walk(6.55,true)
	await walk(4.55,true)
	await walk(2.55,true)
	await walk(0)
	check(game.current == "A1_06", "暗室原路返回")
	await walk(32)
	# 离房重试会清除没有压住机关的箱子，秘果进度保留。
	check(game.current == "A1_S3" and sealed() and game.saved_special_oranges.has("6"), "回访恢复箱锁并保留秘果")
	for i in 3:
		check(game.room.by_kind.Crate[i].position.distance_to(Vector2(18, [11, 9, 6][i]) * 16) < 1, "三只箱子归位")

func revisit_shaft() -> void:
	game.enter("A1_07", "from_north")
	await ticks(20)
	var spike: Area2D = game.room.by_kind.Spike[0]
	hero._respawn_at(spike.position + Vector2.DOWN * 8)
	await ticks(35)
	check(hero.half_hearts == 2, "误触壁刺扣一颗心")
	hero._respawn_at(Vector2(21.5,30)*16)
	hero.shrimp_unlocked = true
	await ticks(10)
	hero._shot_aim = Vector2.RIGHT
	await ticks(20)
	await walk(24.6)
	check(game.saved_special_oranges.has("3"), "井底原有三号橘子仍可破岩取得")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(4)
	await shaft()
	await walk(22.8)
	var pocket = game.room.by_kind.DarkPocket[0]
	var bud = game.room.by_kind.DecorProp.filter(func(n): return n.has_meta("bio_glow") and pocket.room_rect().has_point(n.position))[0]
	check(bud.get_meta("bio_glow") < 0.01, "主路海葵保持沉暗")
	await walk(25.85,true)
	# 后期回访，在起跳顶点打碎上颚的脆岩。
	hero.shrimp_unlocked = true
	hero._jump_requested = true
	await ticks(20)
	check(not pocket.light.enabled, "脆岩外起跳不能提前照亮暗道")
	hero._shot_aim = Vector2.RIGHT
	await ticks(40)
	check(game.room.grid.broken_cells.has(Vector2i(27, 8)), "虾炮应打通上颚暗道")
	hero.shrimp_unlocked = false
	await walk(27.5,true)
	await walk(28.45,true)
	check(bud.get_meta("bio_glow") > 0.9, "靠近小骨台海葵应亮起")
	check(is_equal_approx(game.room.atmosphere._hall_light.energy, 1.0), "靠近海葵不应改变主厅亮度")
	for item in game.room.atmosphere._prop_lights:
		if item.node == bud:
			check(is_zero_approx(item.light.energy), "海葵只亮触须，不照亮砖墙")
	await walk(29.45,true)
	await walk(30.45,true)
	check(pocket.illumination > 0.9 and not pocket.light.enabled, "进入暗道不应开启整片补光")
	await walk(32)
	check(game.current == "A1_S3", "右上阴影连接侧室")
	if game.current == "A1_S3":
		await lock_test()
	await revisit_shaft()
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	var drain_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出无孤儿节点")
	if failures == 0:
		print("THROAT_PASS")
	quit(0 if failures == 0 else 1)
