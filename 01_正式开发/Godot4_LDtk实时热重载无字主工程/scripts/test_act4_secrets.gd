## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 无章鱼的东翼初访与旧存档回流。各段从正式入口出发。
func result_name() -> String:
	return "ACT4_SECRETS"

func route_sections() -> Array[Callable]:
	return [east_arm, shrine_visit, cross_pipe, pull_hub_plug, lab_prize,
		old_save, book_progress, hidden_duet, upper_loft]

func east_arm() -> void:
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	game.enter("A4_02", "from_A4_01")
	await ticks(60)
	await walk(32)
	if not check(game.current == "A4_06" and game.entry == "from_A4_02", "低门进入飓风廊"):
		return
	# ANTI_CHEESE: 未授能时按住吸附也不能顶风接近重锚。
	Input.action_press(&"wr_cling")
	await walk(17.5, 0, 4)
	Input.action_release(&"wr_cling")
	check(not hero.wind_anchored and hero.position.x < 6*16 and gate_closed("perm_stem_bass"), "未授能不能逆风")
	await walk(2)
	await walk(0, 1)
	check(game.current == "A4_02" and game.entry == "from_A4_06", "从东翼下层回中殿")
	# 另从重锚实验室正式东井入口验证未授能回程。
	game.enter("A4_07", "from_A4_06")
	await ticks(45)
	await drop_valve()
	await drop_valve()
	check(hero.is_on_floor() and hero.position.y > 13*16, "穿过两层瓣膜落到东井底")
	await walk(20, 0, 8, 60)
	# ANTI_CHEESE: 从东井落到闸后也不能绕过重锚。
	check(not hero.octopus_unlocked and game.room.by_kind.Gate[0].visible and hero.position.x > 22*16, "锚闸从东侧也封闭")
	await walk(24.5)
	for step in 3:
		await walk(24.5, 2, 100)
	if not check(game.current == "A4_06", "无章鱼也能经双膜返回飓风廊"):
		return
	check(gate_closed("perm_stem_bass"), "从实验室回到东侧不授予低音")

func shrine_visit() -> void:
	game.enter("A4_04", "from_A4_03")
	await ticks(96)
	await earn_octopus()

func old_save() -> void:
	game.enter("A4_18","from_A4_17")
	await ticks(65)
	await tune_organ()
	if failures:
		return
	await climb_to_bells()
	if failures:
		return
	await walk(57.5)
	check(game.room.by_kind.Gate[0].visible, "旧存档无双烛记录")
	await interact()
	await ticks(45)
	check(not game.room.by_kind.Gate[0].visible, "东井背面回程杆")
	game.enter("A4_18","from_A4_19")
	await ticks(30)
	await walk(6.5)
	check_shortcut("perm_stem_lead")
	check(hero.position.x > 5*16 and game.saved_special_oranges.has("54"), "西口重入保留主旋律与54号果")

func book_progress() -> void:
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	key(KEY_J, true)
	key(KEY_J, false)
	await process_frame
	var menu = game.pause_menu
	check(paused and menu.reading and menu.item_count() == 8, "暂停中翻到心脏谱页")
	if menu.book != null:
		check(menu.book.oranges.size() == 9 and menu.book.oranges.has(57) and menu.book.collected.has("54"), "按本幕实体与收藏记录展示果实")
		check(menu.book.songs.size() == 3 and not menu.book.songs[0].done, "未完成的乐师不泄题")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await process_frame
	check(not paused and not menu.visible, "退出谱页恢复游戏")

func wait_duet(duet) -> bool:
	for frame in 420:
		if duet.state == duet.State.ANSWER:
			return true
		await physics_frame
	return check(false, "双豆示范没有结束")

func hidden_duet() -> void:
	game.enter("A4_21","from_A4_20")
	await ticks(30)
	await walk(21.46)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	# 脚越过井沿就松手开炮，持续按上会翻到左边的平台。
	for frame in 100:
		await physics_frame
		if hero.position.y <= 7 * 16:
			break
	check(hero.last_cling == Vector2.LEFT and hero.position.y <= 7 * 16, "沿窄井左墙抵达井沿")
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	fire_input(Vector2.DOWN)
	await walk(24.5)
	await walk(27)
	check(hero.position.y < 7.1 * 16 and hero.position.x > 26 * 16, "窄井脱手反冲进入双豆暗龛")
	var duet = game.room.get_node("BeanDuet")
	# ANTI_CHEESE: 贴门走和同侧连跳都不能开门。
	await walk(32,0,4,35)
	if not check(game.current == "A4_21" and hero.position.x < 29*16, "听音前暗门封闭"):
		return
	await walk(26.4,0,4)
	if not await wait_duet(duet):
		return
	for i in 4:
		jump_input()
		await ticks(50)
	if not check(game.room.by_kind.Gate[0].visible and duet.state == duet.State.RETRY, "错序重听"):
		return
	if not await wait_duet(duet):
		return
	for x in [26.4,24.4,24.4,26.4]:
		await walk(x,0,4)
		jump_input()
		await ticks(50)
	if not check(not game.room.by_kind.Gate[0].visible, "只回跳倒吸声的四个位置"):
		return
	await walk(30.5,0,12)
	check(hero.position.x > 30*16 and hero.nearby_orange()!=null, "开门后能碰到上龛红橘")
	# ANTI_CHEESE: 红橘后是井壁，不能穿过房间边界。
	await walk(32,0,8,30)
	check(game.current=="A4_21" and hero.position.x < 31*16, "上龛东端封闭")
	await walk(21.6)
	await ticks(45)
	check(hero.position.y > 13 * 16, "原路落回余音井下层")

func upper_loft() -> void:
	game.enter("A4_03", "from_A4_02")
	await ticks(30)
	await walk(26.6)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(16)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for frame in 140:
		await physics_frame
		if hero.last_cling == Vector2.UP:
			break
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.UP, "攀到东井顶部")
	await walk(20, 0, 0, 130)
	Input.action_release(&"wr_cling")
	await ticks(30)
	await walk(14.5)
	check(hero.position.y < 5.1*16 and hero.nearby_orange() != null, "从东井沿顶廊回访上层橘龛")
	await walk(26.5)
	await ticks(60)
	check(hero.position.y > 13*16 and game.room.by_kind.Gate[0].visible, "原路回鼓厅不绕过听答锁")
