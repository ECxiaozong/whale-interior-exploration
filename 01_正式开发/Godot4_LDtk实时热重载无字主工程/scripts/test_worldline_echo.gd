## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"
const Echo := preload("res://scripts/worldline_echo_fx.gd")

func result_name() -> String:
	return "WORLDLINE_ECHO"

func route_sections() -> Array[Callable]:
	return [visit]

func find_echo() -> Echo:
	for prop in game.room.by_kind.get("DecorProp", []):
		if prop is Echo:
			return prop
	return null

func diagonal_shot(direction: StringName) -> void:
	Input.action_press(&"wr_up")
	Input.action_press(direction)
	button(&"wr_shoot", true)
	button(&"wr_shoot", false)
	await ticks(2)
	Input.action_release(&"wr_up")
	Input.action_release(direction)

func approach_from_east() -> void:
	game.enter("A5_06", "from_A5_21")
	await ticks(40)
	await walk(25.5, 1)

func aim_at_fruit() -> void:
	await walk(21.25)
	await diagonal_shot(&"wr_left")

func visit() -> void:
	game.enter("A5_06", "from_A5_18")
	hero.shrimp_unlocked = true
	await ticks(40)
	var echo := find_echo()
	if not check(echo != null, "正式房有果串"):
		return
	check(Echo.RING is AudioStreamMP3 and not Echo.RING.loop and absf(Echo.RING.get_length() - 6.0) < 0.05,
		"来电只播放开头四小节，共 6 秒")
	await walk(7.5)
	# ANTI_CHEESE: 普通往返、仅朝果串方向远射都不应触发。
	await interact()
	await ticks(60)
	check(hero.gravity_sign < 0 and echo.phase == Echo.Phase.HANGING, "存档路不落果")
	await interact()
	await ticks(100)
	check(hero.gravity_sign > 0 and echo.phase == Echo.Phase.HANGING and not echo.voice.playing, "回程无铃")
	await walk(11.55)
	await diagonal_shot(&"wr_right")
	await ticks(60)
	check(echo.phase == Echo.Phase.HANGING, "旧位置不再落果")
	await approach_from_east()
	echo = find_echo()
	await shoot(Vector2.LEFT)
	check(echo.phase == Echo.Phase.HANGING, "右侧拉杆处远射不触发")
	await walk(21.25)
	await shoot(Vector2.LEFT)
	check(echo.phase == Echo.Phase.HANGING, "平台边缘水平射击从果串下方穿过")
	await aim_at_fruit()
	await ticks(60)
	if not check(echo.phase == Echo.Phase.IN_SHELL and not echo.voice.playing and echo.lit == 0, "命中后静候翻面"):
		return
	await walk(25.5)
	await interact()
	await ticks(20)
	check(hero.gravity_sign < 0 and echo.phase == Echo.Phase.REWIND and echo.lit == 0 and echo.voice.stream == Echo.reverse_chime, "凝胶先回枝")
	await ticks(45)
	check(echo.lit > 0 and echo.lit < 7 and not echo.voice.playing, "灯管尚未亮齐")
	await ticks(30)
	check(echo.lit == 7 and echo.voice.playing and echo.voice.stream == Echo.RING and echo.voice.bus == &"Feedback", "七管亮齐响铃")
	await ticks(155)
	var audio = root.get_node("AudioManager")
	check(audio.music.playing and audio.music.volume_db < -14.0, "来电时房间配乐保持播放并退到背景")
	check(echo.lit > 0 and echo.lit < 7, "灯管依序熄灭")
	await ticks(50)
	await interact()
	await ticks(15)
	await interact()
	await ticks(100)
	check(echo.phase == Echo.Phase.DONE and echo.lit == 0 and hero.gravity_sign < 0, "同次来访不重复触发")
	check(echo.voice.playing, "熄灯与再次翻面都不截断乐曲")
	await approach_from_east()
	echo = find_echo()
	check(audio.music.playing and audio.music.volume_db > -7.0, "重进恢复配乐")
	check(echo.phase == Echo.Phase.HANGING, "重进重新挂果")
	await aim_at_fruit()
	await walk(25.5, 0, 5)
	await interact()
	await ticks(135)
	check(echo.lit == 7 and echo.voice.playing, "快速翻面仍完整播放")
