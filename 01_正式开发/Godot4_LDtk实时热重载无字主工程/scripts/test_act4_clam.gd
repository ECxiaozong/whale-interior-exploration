## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
const Clam := preload("res://scripts/act4_clam.gd")

func result_name() -> String:
	return "ACT4_CLAM"

func route_sections() -> Array[Callable]:
	return [recital]

func tap(k: Key = KEY_E) -> void:
	key(k,true)
	key(k,false)

func find_shell() -> void:
	game.enter("A4_15","from_A4_14")
	await ticks(12)
	await walk(26.4)
	fire_input(Vector2.DOWN)
	await ticks(21)
	fire_input(Vector2.DOWN)
	await ticks(8)
	await walk(23,0,48,65)

func recital() -> void:
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await find_shell()
	var shell: Clam = game.room.get_node("PearlClam")
	# ANTI_CHEESE: 身体与奖励重叠、连按和播放示范均不能计分。
	if not check(shell != null and shell.near_time>0.38 and not game.saved_special_oranges.has("57"),"虾炮进入灯龛，碰壳不发果"):
		return
	tap()
	await ticks(16)
	tap()
	await ticks(270)
	if not check(not paused and shell.state==Clam.State.READY and shell.index==0,"示范后仍要自己抛接"):
		return
	tap()
	await ticks(20)
	tap()
	await ticks(75)
	check(shell.index==0 and shell.misses==1,"抢拍失败")
	tap()
	await ticks(300)
	check(shell.index==0 and shell.misses==2,"不接失败")
	tap()
	await ticks(12)
	await walk(22,0,12)
	check(shell.state==Clam.State.ROOM and not shell.backing.playing and not paused,"走开打断演奏并恢复探索")
	await walk(23,0,42)
	check(not paused and not game.saved_special_oranges.has("57"),"中途退出不发奖")
	tap()
	await ticks(280)
	for i in 15:
		tap()
		await ticks(roundi(21600.0 / Clam.TEMPO[i]))
		tap()
		if not check(shell.index==i+1 and game.saved_special_oranges.has("57")==(i==14),"第 %d 颗按速接住，最后一颗才发奖" % (i+1)):
			return
		await ticks(56)
		if i==3:
			jump_input()
			await ticks(88)
			check(shell.state==Clam.State.ROOM and shell.index==4,"起跳退出，进度保留")
			tap()
			await ticks(278)
	await ticks(145)
	check(not paused and shell.earned and game.saved_special_oranges.size()==1,"收尾归还控制")
	await find_shell()
	shell = game.room.get_node("PearlClam")
	check(shell.earned and shell.fruit.collision_layer==0 and game.saved_special_oranges.size()==1,"折返保留果实虚影")
