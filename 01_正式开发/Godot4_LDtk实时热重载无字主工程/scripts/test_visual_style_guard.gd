extends SceneTree
## 视觉防退化守护测试（对应手册 06：深海巨鲸实机视觉定调与防退化红线）：
## 防止后续任意 Agent 在建新关或美化时退回“2px 空心黑线框 / 纯黑矩形暗室 / 视差压黑 / 矢量占位符 / 巨型顶部 HUD”。

const PlateArt := preload("res://scripts/pressure_plate_art.gd")
const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const WALL_TEX := preload("res://assets/environment/tilesets/wall_2x2_autotile_sheet.png")
const TogglePuzzle := preload("res://scripts/toggle_block_fx.gd")
const LungControl := preload("res://scripts/lung_control_fx.gd")
const Act1Eco := preload("res://scripts/act1_ecology_fx.gd")
const WordlessHUD := preload("res://scripts/wordless_hud.gd")

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("VISUAL_GUARD_FAIL ", msg)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func check_crates_and_levers() -> void:
	const Lever := preload("res://scripts/lever_fx.gd").Lever
	const Mirror := preload("res://scripts/brain_mirror_fx.gd").FlipLever
	const Art := preload("res://scripts/mechanism_art.gd")
	for rid in ["A1_S3", "A3_07"]:
		game.enter(rid)
		for box in game.room.by_kind.Crate:
			var sprite := box.get_node("Art") as Sprite2D
			var size: Vector2 = box.get_meta("size")
			check(sprite.scale == Vector2.ONE and sprite.texture.get_size() == size.round(),
				rid + " 骨箱须按实际尺寸绘制，不能拉伸小图")
			check(sprite.texture == Art.crate(size), "骨箱按尺寸复用纹理")
	for p in 2:
		var x := 3 if p == 0 else 12
		var stamp := Lever._make_texture(p).get_image()
		var mirror := Mirror.stamp(p).get_image()
		var grip := Color("#ff7589") if p == 0 else Color("#b595ff")
		check(stamp.get_pixel(x, 2).a > 0 and stamp.get_pixel(15 - x, 2).a == 0, "两相握柄须分居两侧")
		check(mirror.get_pixel(x, 2).is_equal_approx(grip), "镜面拉杆握柄须使用对应相位色")
	check(Lever._make_texture(3).get_image().get_used_rect().position.y >= 8, "一次性拉杆解锁后须放平")

func check_lung_lighting() -> void:
	const Presets := preload("res://scripts/cavern_neon_rim.gd")
	const Art := preload("res://scripts/mechanism_art.gd")
	# 先检查正式房。树层关闭时必须保留原生机关、地形及风口反光。
	for rid in ["A3_01", "A3_02", "A3_06", "A3_07", "A3_08", "A3_10", "A3_11", "A3_12"]:
		game.enter(rid)
		await ticks(3)
		# 风口在物理帧更新，反光由 _process 同步。低帧率下多个物理帧会先于一次绘制。
		await process_frame
		await process_frame
		var room = game.room
		var lights = room.atmosphere
		check(not room.grid.has_node("LungForest") and room.grid.terrain.visible, rid + " 隐藏肺林后须显示原地形")
		check(not lights._prop_lights.any(func(item): return item.get("sac", false)), rid + " 隐藏枝叶不能留下肺泡光斑")
		check(lights._light_count <= lights.MAX_LIGHTS, rid + " 点光超出预算")
		check(lights._ambient.color.is_equal_approx(Presets.PRESETS.act_3.ambient), rid + " 肺腔环境光")
		var fans: Array = room.by_kind.get("Act3LungFan", []).filter(func(fan): return not fan.visual_only)
		var glints: Array = lights._prop_lights.filter(func(item): return item.get("fan", false))
		var available: int = lights.MAX_LIGHTS - (lights._light_count - glints.size())
		check(glints.size() == mini(fans.size(), available), rid + " 应按剩余灯位给风口补光")
		for i in glints.size():
			check(i < fans.size() and glints[i].node == fans[i] and glints[i].light.enabled == fans[i].enabled,
				rid + " 风口反光应随机关开关")
		if rid == "A3_06":
			var palette := {}
			for sw in room.by_kind.ToggleSwitch:
				var fields: Dictionary = sw.get_meta("fields")
				if sw.channel == "hs_fans":
					check(sw is LungControl and not sw.shot_only and not sw.jelly_sensor, "回风开关改为按 E 的停送风双开关")
					check(str(fields.get("switch_mode", "")) in ["ON", "OFF"], "回风开关区分停风与送风")
					continue
				check(sw.jelly_sensor == (sw.channel != "hs_baffle"), "仅槽顶压板接收水母信号")
				var tint := Color(fields.get("signal_color", "#00000000"))
				check(tint.a > 0 and tint not in palette.values(), "回风机关各组配色独立")
				palette[sw.channel] = tint
			check(palette.size() == 4 and fans.size() == 2, "回风三组压板与一组挡风杆，双风口共用开关")
			for gate in room.by_kind.Act3SlowGate:
				check(gate.accent() == palette.get(gate.fields.channel), "回风机关配色与对应开关同色")
				check(gate._shows_vertical_track() == (gate.fields.channel == "hs_baffle"), "仅挡风板保留行程虚线，三处行程机关无虚线")
		if rid == "A3_12":
			var vents := fans.filter(func(fan): return not fan.petals.is_empty())
			if vents.size() == 1:
				var vent = vents[0]
				var foot: Vector2 = vent.position + Vector2.DOWN * vent.extent.y * 0.5 + vent.petal_offset
				check(vent.petals.size() == 6 and vent.enabled and vent.flow.y < 0, "关闭树层仍保留海葵风井")
				check(room.grid.solids.any(func(r: Rect2): return absf(r.position.y-foot.y) < 0.01 and r.position.x <= foot.x-16 and r.end.x >= foot.x+16), "海葵底缘应与实体承托面贴合")
			else:
				check(false, "无树风廊中只保留一处独立海葵")
		if rid == "A3_07":
			for arm in room.by_kind.Act3Seesaw:
				check(not arm.has_bark and arm.branch_art.is_empty() and arm.curbs.size() == 4, "原生秤梁须保留四处挡边")
			for plate in room.by_kind.Plate:
				check(not plate.has_meta("leaf_states") and plate.get_node("Art").texture.get_width() == plate.get_meta("size").x,
					"原生压板按碰撞宽度绘制")
			for gate in room.by_kind.Act3SlowGate:
				check(gate.valve == null and gate.visible, "未挂载树皮时显示原生肋闸")
		if rid == "A3_11":
			check(lights._prop_lights.any(func(item): return item.get("pool_jelly",false)), "水母游动时应有局部反光")
	# 仅在内存副本中打开可选图层，保持美术兼容性回归。总厅使用正式的双核脉络配置。
	for rid in ["A3_12", "A3_07", "A3_11", "A3_13"]:
		var original: Dictionary = game.rooms[rid]
		if rid != "A3_13":
			var preview := original.duplicate(true)
			for layer in preview.scenery.layers:
				if layer.get("class") == "Scenery":
					layer.visible = true
			game.rooms[rid] = preview
		game.enter(rid)
		game.rooms[rid] = original
		await ticks(3)
		var forest = game.room.grid.get_node_or_null("LungForest")
		var lights = game.room.atmosphere
		check(forest != null and forest.material == null, rid + " 树皮应接受场景点光")
		if forest == null:
			continue
		if rid == "A3_07":
			check(forest.living and forest.has_node("Breath") and forest.sacs.size()==4,"四簇肺泡和独立枝叶")
			for arm in game.room.by_kind.Act3Seesaw:
				check(not arm.has_bark and arm.branch_art.beam.get_width()==arm.beam_size.x,"秤梁不重复盖树皮")
			for plate in game.room.by_kind.Plate:
				check(plate.has_meta("leaf_states") and plate.get_node("Art").texture in plate.get_meta("leaf_states"),"压板有两态原生贴图")
			for fan in game.room.by_kind.Act3LungFan:
				check(fan.petals.size()==6,"风口舒张和回落")
			for gate in game.room.by_kind.Act3SlowGate:
				check(gate.valve != null and gate.valve.get_size()==gate.get_meta("size").round(),"门心和肋闸对齐")
			var far = game.room.backdrop.get_node("Far/Plate")
			check(far.texture.get_size() == Vector2(320,180), "沿用肺腔原生远景")
			check(forest.modular and forest.skin == null, "独立树枝不可再覆盖格子树皮")
			check(forest.sacs.size() >= 2, "肋骨秤应有独立肺泡")
			for i in forest.sacs.size():
				var sac = forest.get_node_or_null("AirSac%d" % i)
				check(sac is AnimatedSprite2D and sac.position + forest.position + sac.get_meta("anchor") == forest.sacs[i]
					and sac.sprite_frames.get_frame_count(&"default") >= 4 and sac.is_playing() and sac.scale == Vector2.ONE,
					"呼吸帧应与灯位对齐，禁止缩放和裁切")
		check(forest.modular and forest.living and forest.has_node("Breath"),rid + " 肺林应有独立枝干和呼吸")
		if rid == "A3_13":
			check(forest.veins.size() == 2,"总厅应有两条独立脉络")
			for mask in 4:
				var channels := {}
				if mask & 1: channels["A3_12:perm_lung_core_a"] = true
				if mask & 2: channels["A3_11:perm_lung_core_b"] = true
				forest.restore_veins(channels)
				var lit := 0
				for vein in forest.veins:
					if vein.visible: lit += 1
				check(lit == channels.size(),"单核只亮对应树脉")
			forest.restore_veins({})
		if rid == "A3_11":
			check(lights._prop_lights.any(func(item): return item.get("pool_jelly",false)), "水母游动时应有局部反光")
		check(lights._ambient.color.is_equal_approx(Presets.PRESETS.act_3.ambient), rid + " 不应覆盖肺腔环境光")
		var sacs: Array = lights._prop_lights.filter(func(item): return item.get("sac", false))
		check(sacs.size() >= 2 and lights._light_count <= lights.MAX_LIGHTS, rid + " 肺泡应使用剩余灯位")
		for item in sacs:
			check(item.light.position in forest.sacs, rid + " 肺泡灯必须跟随背景图格")
		for item in lights._prop_lights:
			if item.get("fan", false):
				check(item.light.enabled == item.node.enabled, rid + " 关闭风口后熄灭暖光")
		for spike in game.room.by_kind.get("Spike", []):
			var sprite := spike.get_node("Art") as Sprite2D
			check(sprite.scale == Vector2.ONE and not sprite.region_enabled, "尖刺不拉伸")
	for direction in ["left", "right", "up", "down"]:
		var stamp := Art.spikes(Vector2(15.5, 16), direction)
		check(stamp.get_size() == Vector2(15, 16), "横竖尖刺不可越过旧图集边界")

func check_plates() -> void:
	for width in [14, 16, 20, 24, 32, 40, 48]:
		var up := PlateArt.texture(width, false).get_image()
		var down := PlateArt.texture(width, true).get_image()
		check(up.get_width() == width and up.get_size() == down.get_size(), "踏板须按实宽绘制")
		check(down.get_used_rect().position.y - up.get_used_rect().position.y >= 2, "压下后轮廓必须收平")
		for x in [1, width - 2]:
			var a := up.get_pixel(x, 5)
			var b := down.get_pixel(x, 5)
			check(a.r > a.g and b.g > b.r and minf(a.a,b.a) == 1, "两端灯必须从琥珀切到青绿")
	for rid in ["A5_22", "A1_05B"]:
		game.enter(rid)
		for plate in game.room.by_kind.Plate:
			var art := plate.get_node("Art") as Sprite2D
			var size: Vector2 = plate.get_meta("size")
			var inverted: bool = plate.has_meta("mirror_inverted")
			var sign_y := -1 if inverted else 1
			check(art.flip_v == inverted and art.position.y == sign_y * (size.y / 2 + PlateArt.CENTER_Y),
				"正反压板须贴地，连线不可挪动踏面")
			check(art.scale == Vector2.ONE and art.texture.get_width() == roundi(size.x), "宽板不可拉伸")
			if plate.has_node("WeightLink"):
				check(plate.get_node("WeightLink").position.y == sign_y * size.y / 2, "连线须锚定受力面")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)

	# 1. 瓦片集防掏空：Panel 0 实心内砖 (1,1) 中心 10x10 区域须含丰富雕纹，严禁退化为空心黑壳
	var wall_img := WALL_TEX.get_image()
	check(wall_img != null and wall_img.get_width() == 320 and wall_img.get_height() == 160, "墙面瓦片集尺寸须为 320x160")
	if wall_img != null:
		var luma_sum := 0.0
		var cnt := 0
		for y in range(19, 29):
			for x in range(19, 29):
				luma_sum += wall_img.get_pixel(x, y).get_luminance()
				cnt += 1
		var avg_luma := luma_sum / float(maxi(1, cnt))
		check(avg_luma > 0.08, "实心硬骨内砖疑似被掏空成空壳线框，中心均亮=%.4f (需 >0.08)" % avg_luma)

	# 1b. 47-Tile 自动接边索引防中空：四个材质面板的全实心掩码 255 必须指向真正的实心内砖，严禁被右下角 (7..9, 4) 透明空槽覆盖！
	var GridScript := preload("res://scripts/room_grid.gd")
	GridScript.index_tiles()
	for p_idx in 4:
		var inner_coord: Vector2i = GridScript.atlas_masks.get(p_idx * 256 + 255, Vector2i(-1, -1))
		var expected := Vector2i((p_idx % 2) * 10 + 1, (p_idx / 2) * 5 + 1)
		check(inner_coord == expected, "面板 %d 的实心内砖掩码 255 应为 %s，实际=%s（疑似被透明空槽覆盖导致墙体中空！）" % [p_idx, str(expected), str(inner_coord)])

	# 2. 像素机关与极简 HUD 防退化：海胆/红蓝交替块须有预烘焙 16x16 像素贴图，心形须保持紧凑 9x8
	var urchin_tex := Act1Eco.RollingUrchinNode._get_urchin_tex(0)
	var sw_tmp := TogglePuzzle.ToggleSwitchNode.new()
	var sw_tex := sw_tmp._switch_tex(0)
	sw_tmp.free()
	var blk_tex := TogglePuzzle.ToggleBlockNode._block_tex(0)
	var heart_tex := WordlessHUD._get_heart(2)
	check(urchin_tex != null and urchin_tex.get_size() == Vector2(16, 16), "滚动海胆须使用 16x16 像素贴图")
	check(sw_tex != null and sw_tex.get_size() == Vector2(16, 16), "交替开关须使用 16x16 像素贴图")
	check(blk_tex != null and blk_tex.get_size() == Vector2(16, 16), "交替方块须使用 16x16 像素贴图")
	check(heart_tex != null and heart_tex.get_size() == Vector2(9, 8), "HUD 心形须保持 9x8 极简边角规格")

	# 3. 实机加载 A1_01：验证欧氏深海岩影零 #000、视差垂直平铺且未压死、DarkPocket 走真 PointLight2D 动态光照
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL_WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(4)
	game.enter("A1_01", "start")
	await ticks(4)

	var room = game.room
	check(room.grid.terrain.material == null, "第一幕前景砖须沿用原始材质")
	var core := room.grid.get_node_or_null("CavernCoreShade") as Sprite2D
	check(core != null and core.texture != null, "A1_01 缺少有机岩深阴影层 CavernCoreShade")
	if core != null and core.texture != null:
		var cimg := core.texture.get_image()
		var pure_black := 0
		for y in cimg.get_height():
			for x in cimg.get_width():
				var p := cimg.get_pixel(x, y)
				if p.a > 0.5 and p.r < 0.004 and p.g < 0.004 and p.b < 0.004:
					pure_black += 1
		check(pure_black == 0, "岩深阴影层严禁使用纯黑 #000000，检测到 %d 个纯黑子格" % pure_black)
		if room.grid.fake_walls != null:
			check(room.grid.fake_walls.z_index <= core.z_index, "FakeWall 层级须 <= CavernCoreShade 防止暗处突出亮砖头")

	check(room.backdrop != null and room.backdrop.modulate.get_luminance() >= 0.38,
		"视差背景亮度被过度压黑 (%.2f < 0.38)" % (room.backdrop.modulate.get_luminance() if room.backdrop != null else -1.0))
	if room.backdrop != null:
		var far := room.backdrop.get_node_or_null("Far") as Parallax2D
		var mid := room.backdrop.get_node_or_null("Mid") as Parallax2D
		check(far != null and far.repeat_size.y >= 180.0 and mid != null and mid.repeat_size.y >= 180.0,
			"第一幕 Far/Mid 视差须开启垂直平铺 (repeat_size.y >= 180) 防止下半屏黑空洞")

	var pockets: Array = room.by_kind.get("DarkPocket", [])
	check(pockets.size() >= 1, "A1_01 应含 DarkPocket 动态光照暗室")
	if not pockets.is_empty():
		var dp = pockets[0]
		var plt: PointLight2D = dp.light if ("light" in dp and dp.light != null) else (dp.get_node_or_null("PocketRevealLight") as PointLight2D)
		check(plt != null and not plt.enabled and plt.energy <= 0.01, "未进入暗室时暗室 PointLight2D 应处于关闭态")
		game.player.position = dp.global_position + Vector2(0, 4)
		await ticks(24)
		check(plt != null and plt.enabled and plt.energy >= 0.85, "进入暗室后应由 PointLight2D 柔和照亮 (energy=%.2f)" % (plt.energy if plt != null else -1.0))

	# 胃穹同时有单向骨台、脆岩和柔肉，验证前景色板随房间加载。
	game.enter("A2_02", "start")
	await ticks(4)
	var grid: Node2D = game.room.grid
	var bone_palette := grid.terrain.material as ShaderMaterial
	check(bone_palette != null and bone_palette.get_shader_parameter("seam") == Color("#081612"),
		"胃袋前景须应用酸蚀幽绿砖缝色")
	for entry in [["one_way", "OneWayPlank"], ["brittle_rock", "BrittleCrack"]]:
		var sprites := get_nodes_in_group(entry[0])
		check(not sprites.is_empty(), "A2_02 缺少 %s" % entry[1])
		for body in sprites:
			var art := body.get_node_or_null(entry[1]) as Sprite2D
			var ok_mat := (art != null) and (art.material == null if body.get_meta("custom_arch_plank", false) else art.material == bone_palette)
			check(ok_mat, "%s 须与地形共用胃袋色板或使用精装异质单向台贴图" % entry[1])
	var stomach_core := grid.get_node_or_null("CavernCoreShade") as Sprite2D
	check(stomach_core != null and stomach_core.texture.get_image().get_pixel(0, 0).to_html(false) == "040d0a",
		"胃袋岩芯须使用同幕极暗绿")
	game.enter("A2_15", "from_A2_14")
	await ticks(4)
	var shoal = game.room.grid.get_node_or_null("GastricStory")
	check(shoal != null and not shoal.fish.is_empty() and not game.room.grid.has_node("GastricRhythm"),
		"东塔浅池只启用银鱼，不挂载胃潮或船体反馈")
	game.enter("A1_01", "start")
	check(game.room.grid.terrain.material == null, "从胃袋返回口腔时须恢复原始材质")

	await check_lung_lighting()
	check_crates_and_levers()
	check_plates()
	game.free()
	root.get_node("AudioManager").stop_all()
	# 固定帧率时，场景计时可能早于音频线程完成。沿用实走测试的混音等待时间。
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点泄露")
	if failures == 0:
		print("VISUAL_STYLE_GUARD_PASS")
	quit(0 if failures == 0 else 1)
