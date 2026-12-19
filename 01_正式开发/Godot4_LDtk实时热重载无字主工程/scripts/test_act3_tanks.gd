## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"
## Each case starts with a new game. Only real E presses move the baffles.
var a: WindJelly
var b: WindJelly
var exit_door: StaticBody2D
var start_tick: int

# 全套含独立新局的双向解法，使用与中段实走相同的 1/60 秒固定物理步长。
# 创建角色和重进倒影房时恢复原始时钟，以便校验角色标定频率。
func tank_clock(scale: int) -> void:
	Engine.physics_ticks_per_second = 60 * scale
	Engine.time_scale = float(scale)

func opened() -> bool:
	return exit_door.collision_layer == 0 and game.room.entities["34"].collision_layer == 0

func touched(id: String) -> bool:
	return game.room.channels.get("a315_"+id+"_touch",false)

func check_lamps(mask: int) -> void:
	await ticks(5)
	check((exit_door.collision_layer == 0) == bool(mask & 1), "琥珀门状态")
	check((game.room.entities["34"].collision_layer == 0) == bool(mask & 2), "薄荷门状态")

func approach(id: String) -> void:
	await walk(20.5 if id=="a" else 27.5,0,5)
	check(hero.interaction_target()!=null,"lever "+id)

func flip(id: String) -> void:
	await approach(id)
	await interact()

func setup_case() -> bool:
	tank_clock(1)
	if game:
		game.free()
		await process_frame
	if not await start_act3("A3_15","from_A3_02",Rect2i(512,864,512,288)):
		return false
	tank_clock(4)
	start_tick = Engine.get_physics_frames()
	a = game.room.by_kind.Act3WindJelly[0]
	b = game.room.by_kind.Act3WindJelly[1]
	exit_door = game.room.by_kind.Gate[0]
	await ticks(35)
	return check(hero.is_on_floor() and hero.position.x < 3*16 and not hero.puffer_unlocked, "仅虾炮，从倒影房西口落地")

func single(id: String) -> void:
	if not await setup_case():
		return
	var first := a.position
	var second := b.position
	await ticks(100)
	# ANTI_CHEESE: 踩井口、下穿、开虾炮或经过拉杆都不能提前开门。
	check(not opened() and not touched("a") and not touched("b"),"T01 closed")
	check(absf(a.position.x-first.x)>2 and absf(b.position.y-second.y)>2 and a.position.y==first.y and b.position.x==second.x,"T01 original axes")
	await walk(11.0)
	await drop_through_gallery()
	# 下穿单向瓣膜后应落在上层闸门的实际顶面，两扇闸都必须仍有碰撞。
	var top := exit_door.position.y - float(exit_door.get_meta("size").y) * 0.5
	if not check(game.current == "A3_15" and hero.is_on_floor() and absf(hero.position.y - top) < 0.8
			and exit_door.collision_layer != 0 and game.room.entities["34"].collision_layer != 0, "T01 双缸未解锁，闸门挡住落井"):
		return
	var shots: int = hero.mimic_shot_seq
	await shoot(Vector2.DOWN)
	if not check(hero.mimic_shot_seq > shots and game.current == "A3_15" and not opened(), "T01 直击井盖不能绕过双触点"):
		return
	await walk(28.6,0,3)
	fire_input(Vector2.UP)
	await ticks(12)
	await check_lamps(0)
	check(not opened() and not touched("a") and not touched("b"), "T01 远射与经过双杆均不触发")
	await flip(id)
	if not await wait_for(func(): return touched(id),"T02/03 physical contact "+id,1050):
		print(a.position,b.position,game.room.channels)
		return
	await check_lamps(1 if id=="a" else 2)
	var edge_a := a.position
	var edge_b := b.position
	var stroke := 0.0
	for i in 180:
		await physics_frame
		stroke = maxf(stroke, absf(a.position.x-edge_a.x) if id=="a" else absf(b.position.y-edge_b.y))
	print("T11 ", id, " pos ", a.position/16, b.position/16, " distance ", stroke)
	check(not opened() and touched("a")!=touched("b"),"T12 only one channel")
	if id=="a":
		check(a.position.y<5.5*16 and stroke>8 and b.position.x==second.x,"T11 horizontal patrol at ceiling")
	else:
		check(b.position.x>29.5*16 and stroke>8 and a.position.y==first.y,"T11 vertical patrol at right wall")
	await interact()
	await ticks(70)
	check(touched(id) and not opened(),"T09 individual latch")
	await check_lamps(1 if id=="a" else 2)
	await walk(11.0)
	await drop_through_gallery()
	check(game.current == "A3_15" and hero.is_on_floor(), "仅一灯仍不能通过")

func interrupt_jet(id: String) -> void:
	if not await setup_case():
		return
	await approach(id)
	var blade := gate("a315_"+id)
	var original := blade.position
	for i in 6:
		await interact()
		await interact()
		await ticks(24)
		var target := original if i%2 else original+blade.travel*(-1 if id=="a" else 1)
		check(blade.position==target,"T08 exact endpoint and input lock "+id)
	# 六次拨杆可能已把水母推到缸壁。重新从同一个入口独立测试中途截风。
	if not await setup_case():
		return
	await approach(id)
	blade = gate("a315_"+id)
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
	await check_lamps(3)
	check(game.saved_unlocked_channels.has_all(["A3_15:a315_exit_a", "A3_15:a315_exit_b"]), "双灯全亮即时永久记录")
	if not quick:
		await interact()
		await ticks(35)
		check(opened(),"T10 latch after closing shutter")
	await walk(11.0,0,50)
	print("T13 ",first," quick=",quick," seconds=",(Engine.get_physics_frames()-start_tick)/60.0)
	# 井盖开启后仍保留单向瓣膜，按下跳主动下穿。
	await drop_through_gallery()
	if not check(game.current == "A3_11" and game.entry == "from_A3_15", "从井口实际落到潮核房"):
		return
	# 回读夹具仅检验状态复原。完整往返通过 test_act3_mid_puzzles 的 --tide-only 实走。
	if quick:
		game.room_puzzles.erase("A3_15")
	game.enter("A3_15","from_A3_11")
	await ticks(12)
	exit_door = game.room.by_kind.Gate[0]
	check(touched("a") and touched("b") and opened(), "T14 回程重进恢复两个触点及门")
	await check_lamps(3)
	tank_clock(1)
	await walk(8.5, 1)
	await walk(-0.1)
	check(game.current == "A3_02" and game.entry == "from_A3_15", "越过已开落井回到倒影房")

func reset_during_travel() -> void:
	if not await setup_case():
		return
	await approach("a")
	var blade := gate("a315_a")
	var before := blade.position
	await interact()
	await ticks(6)
	check(blade.position != before and not blade.can_depart(), "T14 in transit")
	var checkpoint: String = game.checkpoint_room
	hero._hurt(hero.half_hearts, "crush", false)
	await ticks(20)
	check(game.current == checkpoint and hero.half_hearts == hero.health_limit, "T14 death return")
	game.enter("A3_15", "from_A3_02")
	await ticks(35)
	var restored := gate("a315_a")
	check(restored.position == before and restored.can_depart() and not touched("a"), "T14 restart baffle")

func run() -> void:
	for id in ["a","b"]:
		await interrupt_jet(id)
		await single(id)
	await reset_during_travel()
	await solve_pair("a",false)
	await solve_pair("b",false)
	await solve_pair("a",true)
	tank_clock(1)
	await finish_act3("ACT3_TANKS")
