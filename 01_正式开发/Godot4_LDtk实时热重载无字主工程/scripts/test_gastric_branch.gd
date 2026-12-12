## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"

var samples := PackedStringArray()
func sample() -> void:
	samples.append("%s %s %s %s" % [game.current, var_to_str(hero.position), var_to_str(hero.velocity), hero.half_hearts])

func run() -> void:
	root.set_meta("alive",OS.get_environment("STILL")!="1")
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	var inside := OS.get_environment("GASTRIC_LEGACY") == "1"
	hero.shrimp_unlocked = not inside and OS.get_environment("GASTRIC_EMPTY") != "1"
	physics_frame.connect(sample)
	if inside:
		# 旧档或测试地图直达时，前厅的裂隙可能还没有打通。
		game.enter("A2_HULK","start")
		await ticks(80)
		await sail()
	else:
		game.enter("A2_13B","from_A2_15")
		await ticks(80)
		await walk(12.5)
		await walk(17.5,1)
		await walk(23)
		await check_secret_entry()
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

func check_secret_entry() -> void:
	# ANTI_CHEESE: walk and jump against the eastern wall before shooting.
	await walk(32,1,20,85)
	if not check(game.current=="A2_13B" and hero.position.x<28*16,"普通跳与向右跑不能穿墙"): return
	await shoot(Vector2.RIGHT)
	if not hero.shrimp_unlocked:
		await walk(32,1,20,85)
		check(game.current=="A2_13B","空手不能从前厅开启暗道")
		return
	check(not game.room.grid.broken_cells.is_empty(),"破岩后露出暗道")
	await walk(27.58,1)
	await walk(32)
	if check(game.current=="A2_HULK" and hero.half_hearts==4,"从暗道登船"):
		await sail()

func check_rhythm(timber: bool) -> void:
	var rhythm = game.room.grid.get_node("GastricRhythm")
	var c: Dictionary = rhythm.counts
	print(game.current, " effects ", c)
	if root.get_meta("alive"):
		check(c.pulses>0 and c.drops>0 and c.landings>0 and c.acid>0,"收缩、滴落、落地和酸面")
		check((c.chips>0)==timber,"木屑只在船内出现")
		check(c.surges>0 and c.waves>0, "强收缩与落地涟漪")
		if not timber:
			check(c.contacts>0 and c.threads>0 and c.flinches>0, "褶壁回弹、黏丝与腺体回缩")
	else:
		check(c.values().all(func(v): return v==0),"静态对照无反馈")

func sail() -> void:
	await walk(2.45)
	await shoot(Vector2.UP)
	check((game.room.grid.get_node("GastricStory").breaches>0)==hero.shrimp_unlocked,"只有虾炮能震鱼离水")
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
	# ANTI_CHEESE: 只读结不接受近身射击，抵住桅杆也不能提前拿果。
	await walk(5.3,1,20,55)
	await shoot(Vector2.UP)
	check(hero.position.x>9*16 and not game.saved_special_oranges.has("41") and lit_wicks()==0,"受压前桅封住船首")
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
	await ticks(310)
	check_rhythm(false)
	await walk(30)
	# ANTI_CHEESE: the closed pylorus must not bypass the pre-boss gate.
	await walk(32,0,10,35)
	if not check(game.current=="A2_FOLD" and hero.position.x>28*16 and hero.half_hearts==4,"幽门封闭且补给岸可达"): return
	check(lit_wicks()==0 and not game.saved_unlocked_channels.has("candle_sync:foregut_mast"),"等待和取果不能代替开炮")
	await walk(28.55)
	await shoot(Vector2.RIGHT)
	await ticks(105)
	if hero.shrimp_unlocked:
		if not check(lit_wicks()==1 and game.saved_unlocked_channels.has("candle_sync:foregut_mast"),"右岸腺结收缩"): return
		check(game.room.grid.get_node("GastricStory").releases==1,"断桅信号只触发一次")
	else:
		# ANTI_CHEESE: 贴近源烛但未获虾灵，必须保留原先的退路。
		check(lit_wicks()==0 and game.room.grid.get_node("GastricStory").releases==0,"空手不能震开腺结")
	await walk(24.35)
	await walk(19.65,1)
	await walk(19.2,1)
	await walk(16.55,1)
	await walk(13.55)
	await walk(10.5,1)
	await walk(6,1)
	await walk(0,0,35)
	check(game.current=="A2_HULK","顺利返航")
	if hero.shrimp_unlocked:
		check(lit_wicks()==1 and game.room.toggle_phases.get("foregut_mast")==1,"回船时倒桅搭桥")
		await walk(18.3)
		await walk(12.35)
		check(hero.position.y<=8.01*16 and hero.is_on_floor(),"站稳在倒桅上")
		await walk(9.55)
		await walk(5.3,1)
		check(game.saved_special_oranges.has("41"),"回程取得船首收藏")
		await walk(2.45)
		check(hero.position.y>13*16,"从左舱口落回西岸")
	else:
		check(lit_wicks()==0 and game.room.toggle_phases.get("foregut_mast")==0,"未刺激时维持封舱")
		await walk(18.3)
		await walk(12.35)
		Input.action_press(&"wr_down")
		jump_input()
		await ticks(45)
		Input.action_release(&"wr_down")
		await walk(10.2)
		await walk(4.5,1)
		check(not game.saved_special_oranges.has("41"),"空手只能沿原航线折返")
	await walk(0,0,35)
	check(game.current=="A2_13B" and game.entry=="from_A2_HULK" and hero.half_hearts==4,"原路无伤返抵祭坛东侧")
	if not hero.shrimp_unlocked:
		check(game.room.grid.broken_cells.is_empty() and hero.position.x < 28*16,"裂隙未开也能安全回到外侧")
	if hero.shrimp_unlocked and OS.get_environment("REVISIT")=="1":
		await walk(28,1)
		await walk(32)
		await walk(6.65)
		await walk(11.7,1)
		await walk(16,1)
		await walk(14.5)
		await walk(12.1,1)
		await walk(12.1,1)
		check(hero.is_on_floor() and hero.position.y<=8.01*16 and hero.position.x>10*16,"回访能从下方穿过倒桅")
		await walk(19)
		await walk(23,1)
		await walk(32)
		check(game.current=="A2_FOLD" and lit_wicks()==1 and hero.half_hearts==4,"回访腺谷保持已解")
		return
	await walk(23)
	check(hero.is_on_floor() and hero.position.x<24*16,"回到祭坛")
