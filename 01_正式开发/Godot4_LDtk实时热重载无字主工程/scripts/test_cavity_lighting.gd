extends "res://scripts/test_atmosphere_and_water.gd"
## 正式世界逐房检查。与玩法路线测试分开，避免测试存档影响实际进度。

func run() -> void:
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(3)
	var peak := 0
	var acts := {}
	var excluded := 0
	for id in game.rooms.keys():
		game.enter(id)
		await ticks(2)
		var room = game.room
		var atm = room.atmosphere
		if room.is_aero():
			check(atm == null, id + " 鲸背应使用独立环境")
			continue
		check(atm != null, id + " 缺少场景光照")
		if atm == null:
			continue
		var fog = atm.get_node_or_null("AtmosphericMist")
		var baked: bool = fog != null and fog.material.get_shader_parameter("use_cavity")
		if room.settings.dark_room or (int(room.settings.act) == 5 and room.mirror_y_px() > 0) or room.by_kind.has("DarkPocket"):
			check(not baked and not atm.has_node("CavityBounce"), id + " 特殊光照被覆盖")
			excluded += 1
			continue
		check(baked, id + " 缺少洞腔光照")
		if not baked:
			continue
		var lights: int = room.find_children("*", "PointLight2D", true, false).size()
		peak = maxi(peak, lights)
		check(lights <= 16, id + " 含机关点光超预算")
		var field: Texture2D = fog.material.get_shader_parameter("cavity")
		check(field.get_size() == Vector2(room.grid._terrain_w, room.grid._terrain_h), id + " 光照与地形大小不一致")
		check(fog.material.get_shader_parameter("reflected") == atm.BOUNCE[int(room.settings.act)], id + " 反光色温错误")
		if not acts.has(int(room.settings.act)):
			acts[int(room.settings.act)] = []
		acts[int(room.settings.act)].append(id)
	check(acts.size() == 6, "六幕均须覆盖普通房")
	print("CAVITY_ROOMS ", game.rooms.size(), " special=", excluded, " peak=", peak, " acts=", acts)
	game.free()
	root.get_node("AudioManager").stop_all()
	var until := Time.get_ticks_msec() + 600
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < until:
		await process_frame
	if failures == 0:
		print("CAVITY_LIGHTING_PASS")
	quit(int(failures != 0))
