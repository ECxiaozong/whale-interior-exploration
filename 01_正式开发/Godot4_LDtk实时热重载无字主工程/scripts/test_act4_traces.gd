## @playthrough_test
extends "res://scripts/test_act4_secrets.gd"
func result_name() -> String:
	return "ACT4_TRACES"

func route_sections() -> Array[Callable]:
	return [traces]

func traces() -> void:
	game.enter("A4_22","from_A4_21")
	await ticks(24)
	var album = game.room.get_node("TideRecord")
	var previous: Array = album.found.duplicate()
	await walk(7)
	jump_input()
	await ticks(48)
	jump_input()
	await ticks(48)
	# ANTI_CHEESE: 未做现场演出的唱片，连跳也只能听原创间奏。
	check(album.found==previous and album.gag==(0 if previous[0] else -1), "不能靠点播取得印记，只回放主路上已听过的曲子")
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
		check(scene.track.stream is AudioStreamOggVorbis and scene.track.stream.loop, "现场使用分轨循环")
		for part in scene.track.voices:
			if part.stream:
				check(absf(part.stream.get_length()-scene.period*16)<0.001,"声部循环同长")
		match route[2]:
			"A4_23": await dance(scene)
			"A4_24": await flowers(scene)
			"A4_25": await catch_feather(scene)
		check(scene.won and game.saved_unlocked_channels.has(game.current+":"+scene.Recital.FLIPS[scene.side]),"在现场拿到唱片印记")
		if west:
			await walk(12,0,3)
			await walk(19,1,3)
			await walk(27,1,4)
		elif route[2]=="A4_25":
			await walk(42,0,4)
			await walk(38,1,4)
		await walk(32 if west else 0,0,32,460)
		check(game.current == route[0],"通关后沿来路退出")
		await walk(7 if west else 25)
		check(game.current == route[0] and absf(hero.position.x/16 - (7 if west else 25)) < 0.5,"返程无卡点")

func dance(scene) -> void:
	# ANTI_CHEESE: 跑过第一束红光，或直接站到终点都不算。
	await walk(28,0,3)
	await walk(25,1,15)
	await walk(8,1,30)
	check(scene.progress == 0, "抢跑无效")
	await walk(12,0,3)
	await walk(19,1,3)
	await walk(22,1,6)
	for i in 3:
		await walk([22,16,8][i],0,3)
		for frame in 285:
			if scene.progress > i:
				break
			await physics_frame
		if not check(scene.progress > i, "停拍集齐舞伴 "+str(i)):
			return
	check(scene.track.levels[1] > .9,"第二条舞伴带出应答")

func climb_bed(bed: int) -> void:
	if bed==0:
		await walk(8,0,26)
		return
	if hero.position.y>13*16:
		await walk(14,0,2)
		await walk(16.5,1,24)
		await walk(18,1,32)
	if bed==1:
		await walk(21,0,22)
	elif hero.position.y>7*16:
		await walk(18,0,14)
		jump_input()
		await ticks(46)
		await walk(15,0,6)
		await walk(13,1,30)

func sow(scene, bed: int) -> void:
	await climb_bed(bed)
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
	check(scene.track.levels==[1.0,1.0,1.0],"花开后完整三声部")

func flight(i: int) -> void:
	var start := Engine.get_physics_frames()
	jump_input()
	await ticks(9)
	if i==1:
		await walk(28,0,2)
		await walk(33,1,5)
	await walk([20,37,54][i],0,3)
	var duration := roundi([4,6,8][i]*60.0*60.0/78)
	var remaining := duration-int(Engine.get_physics_frames()-start)
	if remaining > 0:
		await ticks(remaining)
	jump_input()
	await ticks(54)

func catch_feather(scene) -> void:
	await walk(6)
	jump_input()
	await ticks(60)
	jump_input()
	await ticks(60)
	# ANTI_CHEESE: 提早接住会让羽毛飘走，不能连跳刷到。
	check(scene.progress==0 and scene.takeoff<0, "连跳未接住")
	for i in 3:
		await flight(i)
		if not check(scene.progress==i+1, "羽毛回潮 "+str(i)):
			return
