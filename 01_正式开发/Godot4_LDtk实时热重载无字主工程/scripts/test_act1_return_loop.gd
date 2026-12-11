extends SceneTree
## 正式第一幕。本体走东口，带虾回访走底道。全程使用真实碰撞和门口。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var game
var hero
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("ACT1_LOOP_FAIL ", message, " ", game.current, " ", hero.position / 16)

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
	for i in 300:
		await physics_frame
		if game.current != source or (hero.position.x - 16 * x) * direction >= 0:
			break
	Input.action_release(action)
	await ticks(44)

func main_path() -> void:
	game.enter("A1_02", "from_east")
	await ticks(6)
	await walk(64)
	check(game.current == "A1_05" and not hero.shrimp_unlocked, "本体从二号房东口进入")
	await walk(7)
	hero._jump_requested = true
	await ticks(44)
	await walk(8.4)
	var tide = game.room.by_kind.ToggleSwitch[0]
	check(tide.phase == 0 and not game.room.channels.has("a1_05_weight"), "走过换色杆不释放悬骨")
	check(tide.interact_now(hero), "在杆台上拨动换色杆")
	await ticks(70)
	check(game.room.channels.has("a1_05_weight") and tide.phase == 1, "悬骨落盘，琥珀闸闭合")
	check(tide.interact_now(hero) and tide.phase == 0, "原地再拨一次让出通路")
	await walk(21.9)
	await walk(25, true)
	await walk(32)
	check(game.current == "A1_05B", "落箱室东口进入回声室")
	await walk(7.58)
	await walk(10.1, true)
	await walk(13, true)
	await walk(14)
	var screen_lever = game.room.by_kind.ToggleSwitch[0]
	check(screen_lever.phase == 0, "经过遮板拉杆不自动换相")
	check(screen_lever.interact_now(hero), "拨出遮板后让回声通过")
	await walk(18)
	var echo = game.room.by_kind.EchoMimic[0]
	Input.action_press("wr_right")
	await ticks(125)
	check(echo.position.y > 7.9 * 16 and game.room.by_kind.Gate[0].visible, "回声穿过下层回廊")
	hero._jump_requested = true
	await ticks(46)
	Input.action_release("wr_right")
	await ticks(6)
	check(absf(echo.position.y - 6 * 16) < 1 and game.room.by_kind.Gate[0].visible, "右端第一跳仅抵达中阶")
	await walk(19, true)
	check(game.room.channels.has("a1_echo_pair"), "骨箱和害羞鬼合力开闸")
	await walk(32)
	await walk(6)
	check(hero.try_interact_altar(), "靠近后主动交互祭坛")
	check(game.checkpoint_room == "A1_06" and not hero.shrimp_unlocked, "祭坛存档但不授虾")
	await walk(0)
	check(game.current == "A1_05B" and game.room.channels.has("a1_echo_pair"), "祭坛回程回声闸保持解锁")
	await walk(11.6)
	await walk(8, true)
	await walk(0)
	check(game.current == "A1_05" and game.room.channels.has("a1_05_weight"), "回程保留开闸状态")
	await walk(0)
	check(game.current == "A1_02", "主路可原路返回")

func hidden_path() -> void:
	game.enter("A1_01", "from_east")
	await ticks(12)
	await walk(26.5)
	await walk(20.5)
	Input.action_press("wr_left")
	await ticks(20)
	Input.action_release("wr_left")
	check(hero.position.x >= 320 and hero.position.y > 270, "首次探索底道脆岩挡路")
	# 模拟后期已有能力的存档，第一幕没有授虾点。
	hero.shrimp_unlocked = true
	hero._shot_aim = Vector2.LEFT
	await ticks(35)
	await walk(0)
	check(game.current == "A1_S2", "碎岩后从底道进入竖井")
	await walk(2)
	for i in 6:
		hero._jump_requested = true
		await ticks(44)
	await walk(2.55)
	await walk(32, true)
	check(game.current == "A1_01" and hero.position.y < 50, "竖井通一号房顶道")
	await walk(32)
	await walk(3.5)
	await walk(4.0, true)
	check(game.current == "A1_03", "二号房顶部暗道上行")
	if game.current != "A1_03":
		return
	await walk(6.8, true)
	await walk(11.5, true)
	var before: Vector2 = hero.position
	hero._shot_aim = Vector2.RIGHT
	await ticks(50)
	check(hero.position.distance_to(before) < 0.1, "破岩点烛应留在原地")
	check(game.room.by_kind.PurpleCandle[0].get_meta("lit", false) and not game.room.channels.has("a1_03_wick"), "第一烛亮，骨栅仍闭合")
	await walk(19)
	hero._jump_requested = true
	await ticks(20)
	hero._shot_aim = Vector2.DOWN
	await walk(15.5)
	hero._shot_aim = Vector2.UP
	await ticks(50)
	check(game.room.channels.has("a1_03_wick"), "烛龛第二烛开门")
	await walk(24.5)
	await walk(32, true)
	check(game.current == "A1_S1", "进入奖励房")
	await walk(17.8)
	hero._shot_aim = Vector2.DOWN
	await ticks(26)
	hero._shot_aim = Vector2.DOWN
	await walk(22.5)
	check(game.saved_special_oranges.has("2"), "硬地加空中反冲取得二号奇异橘")
	await walk(26.5)
	await ticks(80)
	check(game.current == "A1_02" and absf(hero.position.y - 208) < 1 and hero.position.x > 900, "捷径落到二号房东侧地面")

func level_gap() -> void:
	game.enter("A1_01", "from_east")
	for x in [388, 405, 409, 418, 422, 438, 450]:
		hero._respawn_at(Vector2(x, 208))
		await ticks(12)
		var direction := 1 if x < 424 else -1
		hero._shot_aim = Vector2(-direction, 0)
		await ticks(22)
		check(absf(hero.position.x - (x + direction * 48)) < 0.15 and absf(hero.position.y - 208) < 0.15,
			"贴地横冲应完整越过同高暗道口，起点 %d" % x)
	# 底道内右面是真墙，不能把角色抬回上层。
	hero._respawn_at(Vector2(413, 240))
	await ticks(12)
	hero._shot_aim = Vector2.LEFT
	await ticks(22)
	check(hero.position.x < 432 and hero.position.y > 239, "反冲不能越过真实高墙")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(5)
	await main_path()
	await hidden_path()
	await level_gap()
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) != orphans:
		failures += 1
		printerr("ACT1_LOOP_FAIL 孤儿节点")
	if failures == 0:
		print("ACT1_RETURN_LOOP_PASS")
	quit(0 if failures == 0 else 1)
