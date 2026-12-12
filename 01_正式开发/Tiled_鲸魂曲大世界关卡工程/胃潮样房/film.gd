## 实机摄影，完整按键验证另见 test_gastric.gd
extends "res://scripts/test_stomach_loop.gd"

func run() -> void:
	root.set_meta("alive",OS.get_environment("STILL")!="1")
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	load(get_script().resource_path.get_base_dir().path_join("tiles.gd")).bind(self,preload("res://scripts/ldtk_world_loader.gd").path_for_session())
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(60)
	if check(game.current == "A2_HULK","船底入口"):
		await sail()
	game.free()
	await finish_playthrough_audio()
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == before,"释放场景")
	print("FILM_PASS" if failures == 0 else "FILM_FAIL")
	quit(int(failures>0))

func sail() -> void:
	await walk(6.65,0,6)
	await walk(11.7,1,16)
	if not check(hero.half_hearts==4 and hero.position.x>10*16 and hero.position.y<=14.01*16,"跳进舱底"):
		return
	await walk(16,1,14)
	await walk(21.25)
	await walk(14.5,0,7)
	await walk(12.1,1,25)
	await walk(8.7,1,24)
	await walk(5.3,1)
	check(game.saved_special_oranges.has("41"),"船首收藏")
	await walk(9.72,0,4)
	await walk(12.6,0,28)
	await walk(16.35,1,11)
	await walk(19.7,0,5)
	await walk(23,1,9)
	await walk(29,0,67)
	check(game.current=="A2_HULK" and hero.half_hearts==4 and hero.position.y<97, "穿过高舱")
	await walk(32,0,42)
	if not check(game.current=="A2_FOLD","腺谷"): return
	await walk(6.1,0,8)
	await walk(8.0,0,50)
	Input.action_press(&"wr_down")
	await ticks(23)
	jump_input()
	await ticks(4)
	Input.action_release(&"wr_down")
	await walk(4.4,0,39)
	check(game.saved_special_oranges.has("43"),"下层藏果")
	await walk(5.2,0,7)
	await walk(8.15,1,23)
	await walk(10.8,1,22)
	await walk(19.65,0,32)
	await walk(24.75,1,36)
	await walk(21.4,0,42)
	await walk(25.0,1,25)
	await walk(29,0,65)
	check(game.current=="A2_FOLD" and hero.half_hearts==4 and hero.position.x>28*16, "穿过腺谷")
