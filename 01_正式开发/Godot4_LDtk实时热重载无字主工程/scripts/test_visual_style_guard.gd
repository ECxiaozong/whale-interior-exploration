extends SceneTree
## 视觉防退化守护测试（对应手册 06：深海巨鲸实机视觉定调与防退化红线）：
## 防止后续任意 Agent 在建新关或美化时退回“2px 空心黑线框 / 纯黑矩形暗室 / 视差压黑 / 矢量占位符 / 巨型顶部 HUD”。

const PlateArt := preload("res://scripts/pressure_plate_art.gd")
const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const WALL_TEX := preload("res://assets/environment/tilesets/wall_2x2_autotile_sheet.png")
const TogglePuzzle := preload("res://scripts/toggle_block_fx.gd")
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
