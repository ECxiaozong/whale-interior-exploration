## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"

func turn_at(x: float, steps: int) -> void:
	await walk(x)
	await interact()
	for i in absi(steps):
		var code := KEY_D if steps > 0 else KEY_A
		key(code, true)
		await ticks(2)
		key(code, false)
		await ticks(14)
	await interact()

func run() -> void:
	if await start_act3("A3_03", "from_A3_04", Rect2i(0, 1152, 512, 288)):
		await turn_at(13.75, 1)
		check(game.room.abc_controller.rotors.A.direction == 7, "壁画房转动风向")
		await walk(-0.1)
		if check(game.current == "A3_04", "从壁画房进入祭坛"):
			await candles()
		if check(game.current == "A3_05" and game.entry == "from_A3_04", "祭坛开门后落入风车房"):
			await grid()
	await finish_act3("LUNG_ABC")

func candles() -> void:
	await walk(28.6)
	jump_input()
	await ticks(14)
	fire_input(Vector2.DOWN)
	await ticks(4)
	await walk(27.5)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(6)
	await walk(25.5)
	jump_input()
	await ticks(15)
	fire_input(Vector2.DOWN)
	await ticks(11)
	await walk(27.95)
	await shoot(Vector2.UP)
	check(game.room.abc_controller.lit == [5], "右上祭坛")
	await walk(4.4)
	jump_input()
	await ticks(15)
	await walk(5.5)
	await shoot(Vector2.UP)
	check(game.room.abc_controller.lit == [5, 1], "点亮左下祭坛")
	await walk(8.5, 1)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(7)
	await walk(11)
	await walk(17)
	await shoot(Vector2.UP)
	check(game.room.abc_controller.solved, "点亮中央祭坛并开门")
	await walk(3.5, 0, 80)

func grid() -> void:
	var abc = game.room.abc_controller
	await turn_at(5.5, -1)
	await turn_at(10.5, -2)
	await turn_at(15.5, 2)
	# ANTI_CHEESE: 少一束风，即使持续等待也不能开启底门。
	await ticks(45)
	check(not abc.solved and abc.coverage.size() < 9, "缺少一路风仍锁门")
	await turn_at(20.5, 1)
	await ticks(40)
	check(abc.solved and abc.coverage.size() == 9, "九座风车同时转动后开门")
	await walk(17.5, 0, 80)
	check(game.current == "A3_08" and game.entry == "from_A3_05", "下井抵达河豚灵圆腔")
