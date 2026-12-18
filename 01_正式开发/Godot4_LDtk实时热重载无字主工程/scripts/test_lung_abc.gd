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
		await turn_at(13.75, -1)
		var mask: Image = game.room.abc_controller.fog[0].image
		await ticks(25)
		check(mask.get_pixel(43,40).a < mask.get_pixel(18,27).a, "风口先于远端清雾")
		await ticks(109)
		check(mask.get_pixel(18,27).a < .1, "左壁祭台露出")
		await turn_at(13.75, 2)
		await ticks(120)
		check(mask.get_pixel(18,27).a > .95 and mask.get_pixel(70,22).a < .1, "收风后原处回雾，新风揭示次序")
		check(game.room.abc_controller.rotors.A.direction == 7, "壁画房转动风向")
		await walk(-0.1)
		if check(game.current == "A3_04", "从壁画房进入祭坛"):
			await candles()
		if check(game.current == "A3_05" and game.entry == "from_A3_04", "祭坛开门后落入风车房"):
			await grid()
			if not failures:
				await return_from_shrine()
				if not failures:
					await return_to_candles()
	await finish_act3("LUNG_ABC")

func boost_to(x: float) -> void:
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(16)
	await walk(x,0,50)

func east_altar() -> void:
	await walk(26.48)
	await boost_to(28.0)
	await walk(26.7)
	await boost_to(25.1)
	await boost_to(28.15)
	var abc = game.room.abc_controller
	var wrong: bool = abc.lit == [1,3]
	fire_input(Vector2.UP)
	await ticks(6)
	if wrong:
		check(abc.snuffs.size() == 3 and abc.snuffs.all(func(fx): return fx.wrong),"三烛同时熄灭")
	await ticks(48)

func west_altar() -> void:
	await walk(7.65)
	await boost_to(4.35)
	await shoot(Vector2.UP)

func center_altar() -> void:
	await walk(8.0)
	await walk(14.25,1)
	await boost_to(16.9)
	await shoot(Vector2.UP)

func candles() -> void:
	# ANTI_CHEESE: 暴露在风中的祭火不能保持，顺序错误时三烛同时熄灭。
	var abc = game.room.abc_controller
	await east_altar()
	check(abc.lit == [5],"第五根可点燃")
	await walk(8.0)
	await walk(16)
	check(abc._at_b_handle() and hero.interaction_target()==null, "唯一操风入口")
	await interact()
	check(abc.active=="B","E 接管")
	key(KEY_D,true)
	await ticks(2)
	key(KEY_D,false)
	check(abc.lit==[5],"风锋抵达前远烛仍亮")
	await ticks(36)
	check(abc.lit.is_empty() and abc.snuffs.size()==1 and not abc.snuffs[0].wrong,"吹熄一根")
	key(KEY_A,true)
	await ticks(2)
	key(KEY_A,false)
	await interact()
	check(abc.active=="" and abc.b_aim==1,"松杆不误触")
	await west_altar()
	await center_altar()
	check(abc.lit==[1,3],"错误顺序的前两根")
	await east_altar()
	check(abc.lit.is_empty() and not abc.solved,"错误组合未开门")
	await shoot(Vector2.UP)
	check(abc.lit == [5],"右上祭坛")
	await west_altar()
	check(abc.lit == [5,1],"左下祭坛")
	await center_altar()
	check(abc.solved,"点亮中央祭坛并开门")
	await walk(3.5,0,8)
	if check(not hero.drop_supports().is_empty(), "解谜后祭坛井口仍可站立"):
		await drop_through_gallery()

func grid() -> void:
	var abc = game.room.abc_controller
	await turn_at(3.75, -1)
	await walk(2.25,0,23)
	await turn_at(2.25, -2)
	await walk(3.75,0,23)
	await turn_at(3.75, 2)
	# ANTI_CHEESE: 少一束风，即使持续等待也不能开启底门。
	await ticks(45)
	check(not abc.solved and abc.coverage.size() < 9, "缺少一路风仍锁门")
	await walk(2.25,0,23)
	await turn_at(2.25, 1)
	await ticks(40)
	check(abc.solved and abc.coverage.size() == 9, "九座风车同时转动后开门")
	await walk(3.75,0,23)
	await walk(2.25,0,23)
	await walk(17.5, 0, 80)
	check(game.current == "A3_08" and game.entry == "from_A3_05", "下井抵达河豚灵圆腔")

func return_to_candles() -> void:
	# 借西侧交错的单向台返回祭坛，最后一次跳虾穿过顶口。
	await walk(2.25)
	for x in [3.75, 2.25, 3.75, 2.25, 3.75, 2.25]:
		await walk(x, 1)
	await walk(3.5, 2)
	if not check(game.current == "A3_04" and game.entry == "from_A3_05", "九轮阵沿西侧返回祭坛"):
		return
	await hold_arrival("A3_04")
