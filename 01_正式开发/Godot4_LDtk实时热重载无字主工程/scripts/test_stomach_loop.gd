extends "res://scripts/test_pelican_reentry_gate.gd"
## @playthrough_test
## 两次出发分别覆盖空手直达圣井，以及喂饱鹈鹕取章后探索暗龛和跨幕折返。

func result_name() -> String:
	return "STOMACH"

func route_sections() -> Array[Callable]:
	return [approach_without_shrimp, beat_pelican_and_return, cross_acid_terraces, explore_west_hall,
		light_upper_wick, try_locked_gate, light_lower_wick, visit_lung]

func lit_wicks() -> int:
	var count := 0
	for candle in game.room.by_kind.PurpleCandle:
		if candle.get_meta("lit", false):
			count += 1
	return count

func approach_without_shrimp() -> void:
	game.enter("A2_03", "from_next")
	await ticks(8)
	await walk(0)
	await walk(0, 0, 36, 350)
	if not check(game.current == "A2_05" and not hero.shrimp_unlocked and not game.saved_special_oranges.has("7"),
			"空手可从酸梯西口一路穿过前厅，主路无需取暗龛橘子"):
		return
	await walk(21.6)
	await walk(25.65)
	await shoot(Vector2.RIGHT)
	await walk(11)
	await walk(8, 1)
	await walk(0, 0, 12, 80)
	# ANTI_CHEESE: 空手在下烛旁射击，再向西抵住门，不会点烛或进入肺腔。
	check(game.current == "A2_05" and lit_wicks() == 0 and game.room.by_kind.Gate[0].visible
		and hero.position.x > 5 * 16 and hero.position.x < 6 * 16, "空手在西闸内侧被挡住")

func cross_acid_terraces() -> void:
	if not check(hero.shrimp_unlocked and game.saved_unlocked_channels.has(BADGE), "已取得鹈鹕徽章和虾炮"):
		return
	game.enter("A2_03", "start")
	await ticks(5)
	# 东岸已撤去钥匙门。走到池边再越过滴酸区，不应踩酸。
	var hp: int = hero.half_hearts
	await walk(24.5)
	await walk(17.2, 2, 12)
	await walk(16.45)
	await walk(11.0, 2)
	# 从硬骨台原地双反冲到西侧高口。单跳高度不够。
	await walk(9.45)
	fire_input(Vector2.DOWN)
	await ticks(20)
	fire_input(Vector2.DOWN)
	await ticks(5)
	await walk(4.5)
	await walk(0, 0, 32)
	check(game.current == "A2_04" and hero.half_hearts == hp, "穿过滴酸梯田，由东口进入西廊")

func explore_west_hall() -> void:
	await walk(23, 0, 36)
	check(not game.saved_special_oranges.has("7"), "上层经过不误拾下层收藏")
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(36)
	Input.action_release(&"wr_down")
	await walk(25.5, 0, 20)
	check(game.saved_special_oranges.has("7"), "穿过骨栅在暗龛拾到第七号奇异橘")
	await walk(23, 1, 24)
	await walk(23, 2, 36)
	await walk(0, 0, 36, 300)
	check(game.current == "A2_05", "回到上廊，穿西门进入水母圣井")

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func interact() -> void:
	key(KEY_E, true)
	await ticks(3)
	key(KEY_E, false)
	await ticks(3)

func light_upper_wick() -> void:
	await walk(25.5, 0, 30)
	await interact()
	check(game.checkpoint_room == "A2_05", "东岸圣井祭坛仍可存档")
	await walk(23.3)
	await walk(20, 1)
	await walk(16.3, 2)
	await walk(17.6, 2)
	await walk(14, 2)
	await walk(11, 2)
	await shoot(Vector2.UP)
	check(lit_wicks() == 1 and game.room.by_kind.Gate[0].visible, "持虾点亮上烛后西闸仍闭合")

func try_locked_gate() -> void:
	await walk(16)
	await walk(20.5)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(42)
	Input.action_release(&"wr_down")
	check(game.current == "A2_05" and hero.position.y < 33 * 16, "旧井口为实心地板，无法下穿")
	await walk(11)
	await walk(8, 1)
	await walk(0, 0, 12, 80)
	await walk(0, 2, 20, 60)
	# ANTI_CHEESE: 只点上烛时，走路和虾跳都不能越过西闸。
	check(game.current == "A2_05" and lit_wicks() == 1 and game.room.by_kind.Gate[0].visible
		and hero.position.x > 5 * 16 and hero.position.x < 6 * 16, "单烛实走、虾跳均被闸挡住")

func light_lower_wick() -> void:
	await walk(25.65)
	await shoot(Vector2.RIGHT)
	check(lit_wicks() == 2 and game.room.channels.get("a2_wicks", false) and not game.room.by_kind.Gate[0].visible,
		"持章用虾炮点亮下龛第二盏烛，西闸打开")
	await walk(11)
	await walk(8, 1)
	await walk(0)
	check(game.current == "A3_01" and game.entry == "from_A2_05", "沿同一西口步入第三幕")

func visit_lung() -> void:
	# 肺门东岸有两格深的凹槽，双向都要跳出。
	await walk(27)
	await walk(24, 1)
	await walk(21.5)
	check(game.current == "A3_01" and hero.position.x < 22 * 16, "从肺门走到内厅")
	await walk(25, 1)
	await walk(30, 1)
	await walk(32)
	check(game.current == "A2_05" and game.entry == "from_A3_01" and not game.room.by_kind.Gate[0].visible,
		"从肺腔东门原路返回圣井，双烛闸保持开启")
	await walk(7)
	check(game.current == "A2_05" and hero.position.x > 6 * 16, "回程能从闸外走回井内")
