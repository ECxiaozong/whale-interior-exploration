## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"
## Each case starts with a new game. Only real E presses move the baffles.
var a: WindJelly
var b: WindJelly
var exit_door: StaticBody2D
var start_tick: int

func opened() -> bool:
	return exit_door.collision_layer == 0

func touched(id: String) -> bool:
	return game.room.channels.get("a316_"+id+"_touch",false)

func approach(id: String) -> void:
	await walk(14.5 if id=="a" else 24.5,0,5)
	check(hero.interaction_target()!=null,"lever "+id)

func flip(id: String) -> void:
	await approach(id)
	await interact()

func setup_case() -> bool:
	if game:
		game.free()
		await process_frame
	if not await start_act3("A3_16","from_A3_13",Rect2i(0,2304,512,288)):
		return false
	start_tick = Engine.get_physics_frames()
	a = game.room.by_kind.Act3WindJelly[0]
	b = game.room.by_kind.Act3WindJelly[1]
	exit_door = game.room.by_kind.Gate[0]
	await walk(5.4,0,64,380)
	return check(hero.position.y>15*16 and hero.position.x<8*16,"T13 upper corridor and left descent")

func single(id: String) -> void:
	if not await setup_case():
		return
	var first := a.position
	var second := b.position
	await ticks(100)
	# ANTI_CHEESE: swimming, firing and walking past both levers cannot unlock the exit.
	check(not opened() and not touched("a") and not touched("b"),"T01 closed")
	check(absf(a.position.x-first.x)>2 and absf(b.position.y-second.y)>2 and a.position.y==first.y and b.position.x==second.x,"T01 original axes")
	await walk(28.6,0,3)
	fire_input(Vector2.UP)
	await ticks(12)
	check(not opened() and hero.position.x<29*16,"T01 gate physically blocks the passage")
	await flip(id)
	if not await wait_for(func(): return touched(id),"T02/03 physical contact "+id,1050):
		print(a.position,b.position,game.room.channels)
		return
	var edge_a := a.position
	var edge_b := b.position
	await ticks(117)
	check(not opened() and touched("a")!=touched("b"),"T12 only one channel")
	if id=="a":
		check(a.position.y<5.5*16 and absf(a.position.x-edge_a.x)>8 and b.position.x==second.x,"T11 horizontal patrol at ceiling")
	else:
		check(b.position.x>26.5*16 and absf(b.position.y-edge_b.y)>8 and a.position.y==first.y,"T11 vertical patrol at right wall")
	await interact()
	await ticks(70)
	check(touched(id) and not opened(),"T09 individual latch")

func interrupt_jet(id: String) -> void:
	if not await setup_case():
		return
	await approach(id)
	var blade := gate("a316_"+id)
	var original := blade.position
	for i in 6:
		await interact()
		await interact()
		await ticks(24)
		var target := original if i%2 else original+blade.travel*(-1 if id=="a" else 1)
		check(blade.position==target,"T08 exact endpoint and input lock "+id)
	var jelly := a if id=="a" else b
	var start := jelly.position
	var axis := Vector2.UP if id=="a" else Vector2.RIGHT
	await interact()
	if not await wait_for(func(): return (jelly.position-start).dot(axis)>3 and blade.can_depart(),"T07 jet pickup "+id,720):
		return
	await interact()
	await ticks(35)
	var paused := jelly.position
	await ticks(60)
	check((paused-start).dot(axis)>2 and (paused-start).dot(axis)<31 and (jelly.position-paused).dot(axis)==0 and jelly.position.distance_to(paused)>2,"T07 resume original stroke "+id)
	await interact()
	await wait_for(func(): return touched(id),"T07 finish remaining travel "+id,1050)

func solve_pair(first: String, quick: bool) -> void:
	if not await setup_case():
		return
	await flip(first)
	if not quick:
		await wait_for(func(): return touched(first),"first contact",1050)
	await flip("b" if first=="a" else "a")
	if not await wait_for(opened,"T04/05/06 joint unlock",1200):
		return
	check(touched("a") and touched("b"),"both contacts physically acquired")
	if not quick:
		await interact()
		await ticks(50)
		check(opened(),"T10 latch after closing shutter")
	await walk(28.4,0,4)
	await walk(32.1,1,35)
	print("T13 ",first," quick=",quick," seconds=",(Engine.get_physics_frames()-start_tick)/60.0)
	check(game.current=="A3_13" and game.entry=="from_A3_16","return through actual exit")
	if game.current=="A3_13":
		game.enter("A3_16","from_A3_13")
		await ticks(12)
		check(touched("a") and touched("b") and game.room.by_kind.Gate[0].collision_layer==0,"T14 solved gate restored")

func reset_during_travel() -> void:
	if not await setup_case():
		return
	await approach("a")
	var blade := gate("a316_a")
	var before := blade.position
	await interact()
	await ticks(6)
	check(blade.position != before and not blade.can_depart(), "T14 in transit")
	var checkpoint: String = game.checkpoint_room
	hero._hurt(hero.half_hearts, "crush", false)
	await ticks(20)
	check(game.current == checkpoint and hero.half_hearts == hero.health_limit, "T14 death return")
	game.enter("A3_16", "from_A3_13")
	await ticks(35)
	var restored := gate("a316_a")
	check(restored.position == before and restored.can_depart() and not touched("a"), "T14 restart baffle")

func enter_tanks() -> void:
	if not await start_act3("A3_13","from_A3_12",Rect2i(512,2304,512,288)):
		return
	if not locate_boss() or not await approach_plinth():
		return
	await go(260,224,true)
	await go(193,224)
	await go(116,-80+500*Jelly.S,true,true)
	await go(158,-80+365*Jelly.S,true,true)
	await go(111,-58+230*Jelly.S,true,true)
	await walk(-0.5,0,40)
	check(game.current=="A3_16" and game.entry=="from_A3_13" and hero.is_on_floor(),"T13 actual upper entrance")

func run() -> void:
	await enter_tanks()
	for id in ["a","b"]:
		await interrupt_jet(id)
		await single(id)
	await reset_during_travel()
	await solve_pair("a",false)
	await solve_pair("b",false)
	await solve_pair("a",true)
	# 重新进入时只保留解锁记录，排除同一进程的临时机关快照。
	if game.current == "A3_16":
		game.enter("A3_13", "from_A3_16")
		game.room_puzzles.erase("A3_16")
		game.enter("A3_16", "from_A3_13")
		await ticks(12)
		check(touched("a") and touched("b") and game.room.by_kind.Gate[0].collision_layer == 0, "T14 gate record restores sensors")
	await finish_act3("ACT3_TANKS")
