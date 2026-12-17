extends SceneTree
## 正式主线初遇。两人同屏不等于视线相通，切换实体与虚影应可反复验证。
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("ECHO_GALLERY_FAIL ", message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func press(action: String, n: int) -> void:
	Input.action_press(action)
	await ticks(n)
	Input.action_release(action)
	await ticks(15)

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = load("res://scenes/main.tscn").instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(4)
	game.enter("A1_05B", "from_west")
	var p = game.player
	var props: Dictionary = game.room.by_kind
	var grid = game.room.grid
	var planks := 0
	for body in grid.get_children():
		if not body.is_in_group("one_way"):
			continue
		planks += 1
		var texture: Texture2D = body.get_node("OneWayPlank").texture
		if body.position.y < props.ToggleSwitch[0].position.y:
			var img := texture.get_image()
			var gaps := 0
			for x in img.get_width():
				if not img.get_region(Rect2i(x, 0, 1, img.get_height())).get_used_rect().has_area():
					gaps += 1
			check(gaps >= 6 and gaps < 12, "窗口骨架须保留贯通的透明间隙和落脚骨片")
		else:
			check(body.get_meta("custom_arch_plank", false) and texture.get_width() == 4 * 16
				and texture != grid.open_rib_texture(), "拉杆下方四格铁栅台保留精装贴图")
	check(planks == 2, "检查两条单向台")
	var m = props.EchoMimic[0]
	var strip = props.Plate[1].get_node_or_null("EchoStrip")
	check(not props.Plate[0].has_node("EchoStrip") and strip != null, "只有上层回声台带灯条")
	var idle_blue: Color = strip.self_modulate if strip != null else Color.TRANSPARENT
	await ticks(20)
	check(m.shy and m.collision_layer == 16 and m._shy_alpha == 1.0, "隔墙同屏初遇")
	p._respawn_at(Vector2(13.5,10) * 16)
	m.position = Vector2(12,6) * 16
	await ticks(2)
	check(m._scatter_remaining > 0.4 and m._gaze_remaining > 0.3,
		"直视消散当帧应触发惊散粒子与品红视线")
	await ticks(18)
	check(m.in_sight() and m.collision_layer == 0 and m._shy_alpha == 0, "虚框和薄骨架不挡视线")
	var screen_lever = props.ToggleSwitch[0]
	check(screen_lever.phase == 0, "走到遮板拉杆旁不改变相位")
	check(screen_lever.interact_now(p), "靠近遮板拉杆后拨出遮板")
	await press("wr_right", 11)
	check(not m.in_sight() and m.collision_layer == 16 and m.position.x > 12 * 16,
		"实体遮板隔开视线，替身恢复模仿")
	var flash_on_cover := false
	for cover in props.ToggleBlock:
		if cover.is_solid:
			var surface := Rect2(cover.global_position - cover.box_size * 0.5, cover.box_size).grow(0.1)
			flash_on_cover = surface.has_point(m._last_block_pos) and surface.has_point(m._block_flash_pos)
			if flash_on_cover:
				break
	check(m._reveal_remaining > 0 and flash_on_cover, "遮板交点须触发现身星光")
	check(screen_lever.interact_now(p), "靠近遮板拉杆后拨回虚框")
	await press("wr_left", 11)
	check(m.in_sight() and m.collision_layer == 0, "反拨后重新躲藏")
	check(m._reveal_remaining == 0, "遮挡解除时应撤下现身星光")
	# 替身单独压住上板不够，还需要下层的骨箱。
	m.position = Vector2(23,4) * 16
	await ticks(30)
	check(strip != null and strip.self_modulate.g > idle_blue.g, "回声台受压时灯条更亮")
	check(props.Plate[1].get_meta("down", false) and props.Gate[0].visible, "未推箱不能只靠上板开闸")
	# 即使在同一条走道，箱子也能隔开视线。绕到箱子另一边就会躲藏。
	p._respawn_at(Vector2(4,12) * 16)
	m.position = Vector2(7,12) * 16
	await ticks(18)
	check(not m.in_sight() and m.collision_layer == 16, "可推箱体也能遮挡")
	p._respawn_at(Vector2(6.5,12) * 16)
	await ticks(18)
	check(m.in_sight() and m.collision_layer == 0, "同侧无遮挡即消失")
	# 旧存档可能从祭坛一侧初次进入，回程杆不能让玩家困在闸门外。
	game.enter("A1_06", "from_west")
	game.enter("A1_05B", "from_east")
	await ticks(4)
	var back = game.room.by_kind.ToggleSwitch[1]
	Input.action_press("wr_left")
	for i in 37:
		await physics_frame
		if back.can_interact(p):
			break
	Input.action_release("wr_left")
	check(game.room.by_kind.Gate[0].visible, "走近回程拉杆不会自动开闸")
	check(back.interact_now(p), "从东口靠近回程拉杆后拨动")
	await ticks(25)
	check(not game.room.by_kind.Gate[0].visible, "从未解锁的东口可单向返回")
	# 回访时关掉遮板，从杆台借虾枪反冲上骨架。正常跳跃必须够不到。
	game.enter("A1_06", "from_west")
	game.enter("A1_05B", "from_west")
	p._respawn_at(Vector2(13,10) * 16)
	await ticks(10)
	p._jump_requested = true
	await ticks(55)
	check(not p.shrimp_unlocked and absf(p.position.y - 160) < 1, "第一幕本体跳不上骨架")
	p.shrimp_unlocked = true
	p._jump_requested = true
	await ticks(15)
	p._shot_aim = Vector2.DOWN
	await ticks(60)
	var pocket = game.room.by_kind.DarkPocket[0]
	check(absf(p.position.y - 96) < 1 and pocket.illumination < 0.01, "反冲上层后暗室尚未显露")
	await press("wr_left", 70)
	check(p.position.x >= 96 and p.position.x < 112, "脆岩封住暗室入口")
	p._shot_aim = Vector2.LEFT
	await ticks(35)
	await press("wr_left", 53)
	check(p.position.x < 48 and pocket.illumination > 0.96, "破岩入室逐渐点亮")
	# 移到出口上方，再向下打穿薄岩落回主路。
	Input.action_press("wr_right")
	for i in 18:
		await physics_frame
		if p.position.x >= 39:
			break
	Input.action_release("wr_right")
	await ticks(6)
	p._shot_aim = Vector2.DOWN
	await ticks(65)
	check(absf(p.position.y - 192) < 1 and pocket.illumination < 0.01, "下落回主路，暗室复暗")
	game.enter("A1_06", "from_west")
	game.enter("A1_05B", "from_west")
	check(game.room.grid.broken_cells.has_all([Vector2i(5,5), Vector2i(2,6)]), "切房后暗室和落口保持打通")
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "无孤儿节点")
	if failures == 0:
		print("ECHO_GALLERY_PASS")
	quit(0 if failures == 0 else 1)
