## @playthrough_test
extends "res://scripts/test_act4_secrets.gd"
func result_name() -> String:
	return "ACT4_TRACES"

func route_sections() -> Array[Callable]:
	return [traces]

func traces() -> void:
	game.enter("A4_22","from_A4_21")
	await ticks(24)
	await walk(7)
	jump_input()
	await ticks(48)
	jump_input()
	await ticks(48)
	# ANTI_CHEESE: 未做现场演出的唱片，连跳也只能听原创间奏。
	var album = game.room.get_node("TideRecord")
	check(album.gag == -1 and not album.found.has(true), "不能靠点播取得印记")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	for route in [["A4_11","from_A4_10","A4_23"],["A4_15","from_A4_14","A4_24"],["A4_18","from_A4_17","A4_25"]]:
		game.enter(route[0],route[1])
		await ticks(28)
		if route[0] == "A4_18":
			await drop_valve()
			await drop_valve()
		var west: bool = route[0] == "A4_11"
		# ANTI_CHEESE: 平走抵住裂壁不换房。
		await walk(0 if west else 32,0,4,295)
		check(game.current == route[0], "裂壁挡住步行")
		await walk(5 if west else 27)
		await shoot(Vector2.LEFT if west else Vector2.RIGHT)
		await walk(0 if west else 32,0,24,110)
		if not check(game.current == route[2],"穿过裂壁进入 "+route[2]):
			continue
		var scene = game.room.get_node("MusicTrace")
		match route[2]:
			"A4_23": await dance(scene)
			"A4_24": await flowers(scene)
			"A4_25": await catch_feather(scene)
		check(scene.won and game.saved_unlocked_channels.has(game.current+":"+scene.Recital.FLIPS[scene.side]),"在现场拿到唱片印记")
		await walk(32 if west else 0,0,32,365)
		check(game.current == route[0],"不解谜也可退出")
		await walk(7 if west else 25)
		check(game.current == route[0] and absf(hero.position.x/16 - (7 if west else 25)) < 0.5,"返程无卡点")

func dance(scene) -> void:
	# ANTI_CHEESE: 跑过第一束红光，或直接站到终点都不算。
	await walk(8)
	check(scene.progress == 0, "抢跑无效")
	for i in 3:
		await walk([24,16,8][i],0,3)
		for frame in 260:
			if scene.progress > i:
				break
			await physics_frame
		if not check(scene.progress > i, "停拍集齐舞伴 "+str(i)):
			return

func sow(scene, bed: int) -> void:
	await walk([6,16,25][bed],0,6)
	for frame in 350:
		if scene.awake:
			break
		await physics_frame
	fire_input(Vector2.UP)
	await ticks(20)

func flowers(scene) -> void:
	await sow(scene,0)
	# ANTI_CHEESE: 猜错必须重新听，不能对着一株花连发。
	check(scene.combo==0 and not scene.awake and scene.progress==0,"错花重听")
	for i in [1,0,2]:
		await sow(scene,i)
	if not check(scene.progress==1 and scene.planted==[true,true,true] and not scene.won,"三声部还要加花"):
		return
	for i in [2,1,0,2,1]:
		await sow(scene,i)

func catch_feather(scene) -> void:
	await walk(16)
	jump_input()
	await ticks(60)
	jump_input()
	await ticks(60)
	# ANTI_CHEESE: 提早接住会让羽毛飘走，不能连跳刷到。
	check(scene.progress==0 and scene.takeoff<0, "连跳未接住")
	for i in 3:
		jump_input()
		await ticks(roundi([4,6,8][i]*60.0*60.0/78))
		jump_input()
		await ticks(54)
		if not check(scene.progress==i+1, "羽毛回潮 "+str(i)):
			return
