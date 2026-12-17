extends "res://scripts/test_atmosphere_and_water.gd"
## 正式世界逐房检查。与玩法路线测试分开，避免测试存档影响实际进度。

# 保持两列净高相同，仅在右上方放一块顶檐，验证斜光遮挡与单向台透光。
func check_overhang() -> void:
	const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
	var fx := Atmosphere.new()
	var cells := PackedInt32Array()
	cells.resize(8 * 10)
	var grid := {"_terrain_w": 8, "_terrain_h": 10, "_terrain_raw": cells,
		"terrain": {"position": Vector2.ZERO}}
	var mist := ShaderMaterial.new()
	mist.shader = Atmosphere.MIST_SHADER
	for kind in [1, 5]:
		cells[2 * 8 + 4] = kind
		fx._bake_cavity_light(grid, mist, fx.ACT_SHAFT[1])
		var field: Texture2D = mist.get_shader_parameter("cavity")
		var img := field.get_image()
		var open := img.get_pixel(1, 6).r
		var below := img.get_pixel(3, 6).r
		check(open > 0.25, "无遮挡的斜光须能到达洞腔中部")
		if kind == 1:
			check(below > 0.0 and below < open * 0.35, "岩檐下应留有弱散射光")
		else:
			check(is_equal_approx(below, open), "单向台不应截断斜光")
	fx.free()

func run() -> void:
	check_overhang()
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
		check(room.dark_occluders != null and room.dark_occluders.get_child_count() > 0, id + " 缺少投影墙体")
		check(atm._hero_light != null and atm._hero_light.shadow_enabled, id + " 随身光应受墙体遮挡")
		var flash = room.shrimp_flash_light if room.settings.dark_room else atm._muzzle_light
		check(flash != null and flash.shadow_enabled, id + " 虾炮闪光应受墙体遮挡")
		var creatures := 0
		var shadows := 0
		for item in atm._prop_lights:
			if item.get("jelly", false) or item.get("lure", false):
				creatures += 1
				if item.light.shadow_enabled:
					shadows += 1
		check(shadows == mini(creatures, atm.MAX_CREATURE_SHADOWS), id + " 生物光源投影数异常")
		var fog = atm.get_node_or_null("AtmosphericMist")
		var baked: bool = fog != null and fog.material.get_shader_parameter("use_cavity")
		var realm := str(room.settings.get("act5_realm", ""))
		var temple: bool = int(room.settings.act) == 5 and (room.mirror_y_px() > 0 or realm in ["upper", "lower"])
		if temple and not room.settings.dark_room:
			var expected: float = room.level.pxHei if realm == "upper" else (0.0 if realm == "lower" else room.mirror_y_px())
			check(fog != null and is_equal_approx(fog.material.get_shader_parameter("sanctuary_height"), expected),
				id + " 晨光应止于镜轴，独立里界不应透入上界光")
			var sunlight := room.get_node_or_null("Act5TempleBackdropFX/SanctuaryLight") as ColorRect
			if expected <= 0.0:
				check(sunlight == null, id + " 里界不应加载晨金背景")
			else:
				check(sunlight != null and sunlight.position == Vector2.ZERO and
					sunlight.size == Vector2(room.level.pxWid, expected) and
					sunlight.mouse_filter == Control.MOUSE_FILTER_IGNORE, id + " 晨金背景应仅覆盖上界")
				if sunlight != null:
					var mat := sunlight.material as ShaderMaterial
					check(mat != null and mat.shader == preload("res://scripts/act5_sanctuary.gdshader") and
						is_equal_approx(mat.get_shader_parameter("axis"), expected), id + " 晨金着色器或镜轴不匹配")
		if room.settings.dark_room or temple or room.by_kind.has("DarkPocket"):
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
