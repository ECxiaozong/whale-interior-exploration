## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"

var samples := PackedStringArray()
func sample() -> void:
	samples.append("%s %s %s %s" % [game.current, var_to_str(hero.position), var_to_str(hero.velocity), hero.half_hearts])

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
	physics_frame.connect(sample)
	await ticks(16)
	if check(game.current == "A2_HULK","船底入口"):
		await sail()
	physics_frame.disconnect(sample)
	if not OS.get_environment("TRACE_PATH").is_empty():
		var file = FileAccess.open(OS.get_environment("TRACE_PATH"),FileAccess.WRITE)
		file.store_line("\n".join(samples))
		file.close()
	game.free()
	await finish_playthrough_audio()
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == before,"释放场景")
	print("GASTRIC_PASS" if failures == 0 else "GASTRIC_FAIL")
	quit(int(failures>0))

func check_rhythm(timber: bool) -> void:
	var rhythm = game.room.grid.get_node("GastricRhythm")
	var c: Dictionary = rhythm.counts
	print(game.current, " effects ", c)
	if root.get_meta("alive"):
		check(c.pulses>0 and c.drops>0 and c.landings>0 and c.acid>0,"收缩、滴落、落地和酸面")
		check((c.chips>0)==timber,"木屑只在船内出现")
	else:
		check(c.values().all(func(v): return v==0),"静态对照无反馈")

func sail() -> void:
	await walk(6.65)
	await walk(11.7,1)
	if not check(hero.half_hearts==4 and hero.position.x>10*16 and hero.position.y<=14.01*16,"跳进舱底"):
		return
	# ANTI_CHEESE: 龙骨上原地跳仍落回舱底，无法跳穿两层甲板。
	await walk(11.65,1)
	check(hero.position.y>13.8*16 and hero.position.x<13*16,"需先借船肋上层")
	await walk(16,1)
	await walk(21.25)
	await walk(14.5)
	await walk(12.1,1)
	await walk(8.7,1)
	await walk(5.3,1)
	check(game.saved_special_oranges.has("41"),"船首收藏")
	await walk(9.72)
	await walk(12.6)
	await walk(16.35,1)
	await walk(19.7)
	await walk(23,1)
	check_rhythm(true)
	await walk(32)
	if not check(game.current=="A2_FOLD" and hero.half_hearts==4,"完整穿过船尾"): return
	await walk(6.1)
	await walk(8.0)
	if root.get_meta("alive"):
		check(game.room.grid.get_node("GastricRhythm").on_slats,"下穿提示出现在腺谷薄板上")
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(4)
	Input.action_release(&"wr_down")
	await walk(4.4)
	check(not game.room.grid.get_node("GastricRhythm").on_slats,"实地无下穿提示")
	check(game.saved_special_oranges.has("43"),"探入下层采果")
	await walk(5.2)
	await walk(8.15,1)
	await walk(10.8,1)
	await walk(19.65)
	await walk(24.75,1)
	check(hero.position.y<=160.1,"上侧补给褶壁")
	await walk(21.4)
	await walk(25.0,1)
	check_rhythm(false)
	await walk(32)
	if not check(game.current=="A3_DEMO" and hero.half_hearts==4,"抵达肺腔"): return
	await walk(0,0,35)
	await walk(24.35)
	await walk(19.65,1)
	await walk(19.2,1)
	await walk(16.55,1)
	await walk(13.55)
	await walk(10.5,1)
	await walk(6,1)
	await walk(0,0,35)
	check(game.current=="A2_HULK","顺利返航")
	await walk(18.3)
	await walk(12.35)
	Input.action_press(&"wr_down")
	jump_input()
	await ticks(45)
	Input.action_release(&"wr_down")
	await walk(10.2)
	await walk(4.5,1)
	await walk(0,0,35)
	check(game.current=="A1_DEMO" and hero.half_hearts==4,"返抵浅滩")
