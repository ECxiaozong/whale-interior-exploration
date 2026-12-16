## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 无章鱼的东翼初访与旧存档回流。各段从正式入口出发。
func result_name() -> String:
	return "ACT4_SECRETS"

func route_sections() -> Array[Callable]:
	return [east_first, lift_prize, old_save, water_prize, book_progress, hidden_duet, upper_loft]

func east_first() -> void:
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	game.enter("A4_04", "from_A4_05")
	await ticks(12)
	await walk(24.5)
	# ANTI_CHEESE: 走到闸前无法用身体触发高靶。
	check(game.room.by_kind.Gate[0].visible, "东侧先到也要解锁")
	jump_input()
	await ticks(18)
	await shoot(Vector2.UP)
	check(not game.room.by_kind.Gate[0].visible, "东侧朝上射开回声池")
	await reverse_wings()

func ride_west_lift() -> void:
	await walk(19.5,0,4,420)
	var lift = game.room.by_kind.Act2Platform[0]
	for i in 165:
		if lift.position.y < 10 * 16:
			break
		await physics_frame
	for i in 165:
		if lift.position.y > 12.2 * 16:
			break
		await physics_frame
	await walk(16.5,1,4)
	for i in 165:
		if hero.is_on_floor() and hero.position.y < 8.2 * 16:
			return
		await physics_frame
	check(false, "搭上逆搏井西台")

func lift_prize() -> void:
	game.enter("A4_07","from_A4_05")
	await ticks(24)
	await ride_west_lift()
	jump_input()
	await ticks(10)
	fire_input(Vector2.LEFT)
	await ticks(50)
	check(not game.saved_special_oranges.has("53"), "击碎入口不直接取果")
	await ride_west_lift()
	await walk(11.5,1,30,140)
	check(game.saved_special_oranges.has("53"), "逆搏井升台侧跳取果")
	await walk(13)
	await shoot(Vector2.RIGHT)
	await walk(19.5)
	check(hero.position.y > 12*16, "原路落地")

func old_save() -> void:
	hero.octopus_unlocked = true
	game.enter("A4_18","from_A4_17")
	await ticks(45)
	await walk(24.5,2)
	if not check(game.current == "A4_17", "从离心岔口上跳回到悬铃楼"):
		return
	await walk(57.5)
	check(game.room.by_kind.Gate[0].visible, "旧存档无双烛记录")
	await interact()
	await ticks(45)
	check(not game.room.by_kind.Gate[0].visible, "东井背面回程杆")
	game.enter("A4_18","from_A4_19")
	await ticks(30)
	await walk(2.5)
	await interact()
	await ticks(45)
	check(not game.room.by_kind.Gate[0].visible, "西口背面回程杆")

func water_prize() -> void:
	await walk(6.6,0,30,400)
	await float_up(100)
	fire_input(Vector2.RIGHT)
	await ticks(35)
	await walk(6.6)
	button(&"wr_inflate", true)
	button(&"wr_inflate", false)
	await ticks(100)
	fire_input(Vector2.LEFT)
	await ticks(24)
	button(&"wr_inflate", true)
	button(&"wr_inflate", false)
	await walk(10.5)
	check(game.saved_special_oranges.has("54"), "浮出水柱，反冲收身入龛")
	await walk(6.5)
	await ticks(100)
	check(hero.position.y > 13*16, "水柱可收身回落")

func book_progress() -> void:
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	key(KEY_J, true)
	key(KEY_J, false)
	await process_frame
	var menu = game.pause_menu
	check(paused and menu.reading and menu.item_count() == 7, "暂停中翻到心脏谱页")
	if menu.book != null:
		check(menu.book.oranges.size() == 8 and menu.book.collected.has("54"), "按本幕实体与收藏记录展示果实")
		check(menu.book.songs.size() == 5 and not menu.book.songs[0].done, "未完成的乐师不泄题")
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
	await ticks(100)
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
	await walk(32)
	if not check(game.current == "A4_22", "穿过上龛进入唱片室"):
		return
	await walk(25)
	jump_input()
	await ticks(50)
	check(game.room.get_node("TideRecord").section == 2, "羽毛旁起跳点播尾段")
	for x in [22.5,9.5]:
		await walk(x)
		await drop_valve()
		await walk(21.2 if x > 16 else 10.8,0,18)
		check(hero.position.y > 14*16, "薄膜外缘能下到听音池")
		jump_input()
		await ticks(14)
		fire_input(Vector2.DOWN)
		await ticks(56)
		check(absf(hero.position.y-10*16) < 1, "水下起跳接反冲落上骨台")
		jump_input()
		await ticks(65)
		check(absf(hero.position.y-7*16) < 1, "从左右两池均可跳回唱片层")
	var record = game.room.get_node("TideRecord")
	check(record.stylus.playing and is_equal_approx(record.record.get_length(),30.0), "三段间奏完整播放")
	await walk(0,0,35,360)
	if not check(game.current == "A4_21" and not game.room.by_kind.Gate[0].visible, "回程保留开门记录"):
		return
	await walk(21.6)
	await ticks(45)
	check(hero.position.y > 13 * 16, "原路落回余音井下层")

func upper_loft() -> void:
	game.enter("A4_03","from_A4_02")
	await ticks(30)
	await walk(24.5)
	await wait_phase(game.room.by_kind.ToggleBlock[0], true)
	await wait_phase(game.room.by_kind.ToggleBlock[0], false)
	await walk(6.5,0,30,450)
	var lift = game.room.by_kind.Act2Platform[0]
	for i in 165:
		if lift.position.y > 11.4*16: break
		await physics_frame
	await walk(9,1,4)
	for i in 170:
		if hero.is_on_floor() and hero.position.y < 7.05*16:
			break
		await physics_frame
	await walk(23.5)
	check(hero.position.y < 7.1*16 and hero.position.x > 23*16, "西井侧跳登台，经顶廊到达跳豆橘龛")
	await walk(6.5)
	await ticks(60)
	check(hero.position.y > 13*16, "原路回到西井")
