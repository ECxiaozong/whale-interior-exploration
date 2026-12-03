extends SceneTree
## 验收：Animal Well 多层洞腔生态造景系统（远景弯肋遗迹 + 微瀑布 + 物理分拢植披 + 钟乳凝水涟漪 + 受惊海蛾 + 洞口视差剪影 + 零泄露）。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("CAVERN_DECOR_FAIL ", msg)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(3)

	# 1. A1_01 挂载完整五层生态景深 + 洞口前景剪影不贴全黑外框 (0,0)
	var decor = game.room.cavern_decor
	check(decor != null, "A1_01 缺少 CavernDecor")
	if decor != null:
		check(decor.get_node_or_null("BackWallDepth") != null, "缺少远景弯肋拱券层")
		check(decor.get_node_or_null("EdgeFloraAndTrim") != null, "缺少近景物理植披层")
		check(decor.get_node_or_null("CavernEcology") != null, "缺少洞穴微生态与滴水层")
		check(decor.get_node_or_null("ForegroundFrame") != null, "缺少洞口前景视差剪影层")
		var canopy = decor.canopy_layer()
		check(canopy != null and canopy.cluster_count() >= 2, "A1_01 应生成至少 2 处真实洞腔开口前景剪影")
		if canopy != null and canopy.cluster_count() > 0:
			var c0: Dictionary = canopy._clusters[0]
			check(float(c0.x) > 8.0 and float(c0.y) > 8.0, "前景剪影必须锚定在真实洞腔开口而非 (0,0) 外框死角")

		# 2. 物理植披：虾炮冲击甩动垂挂藤蔓 + 小河马踩过海苔物理分拢
		var flora = decor.flora_layer()
		var kpos: Vector2 = flora.sample_kelp_pos()
		check(kpos != Vector2.ZERO, "A1_01 应生成垂挂分叶藤蔓")
		decor.on_shot(kpos + Vector2(-8.0, 0.0))
		await ticks(4)
		check(flora.max_kelp_deflection() > 0.8, "虾炮冲击后垂挂藤蔓应发生物理甩动，实际 %.2f" % flora.max_kelp_deflection())

		var tpos: Vector2 = flora.sample_tuft_pos()
		check(tpos != Vector2.ZERO, "A1_01 应生成地面荧光海苔簇")
		game.player._respawn_at(tpos + Vector2(-4.0, -2.0))
		game.player.velocity = Vector2(96.0, 0.0)
		await ticks(5)
		check(flora.max_tuft_lean() > 0.35, "主角踩过海苔簇应产生分拢倾角，实际 %.2f" % flora.max_tuft_lean())

		# 3. 钟乳凝水滴落耦合水面涟漪 + 受惊海蛾振翅起飞
		var eco = decor.ecology_layer()
		check(eco.drip_count() >= 1, "A1_01 应生成钟乳石凝水滴落点")
		if game.room.water_fx != null:
			check(eco.trigger_next_drip_impact(), "凝水滴落触发失败")
			await ticks(3)
			check(game.room.water_fx.max_wave_displacement() > 0.12,
				"钟乳凝水滴入水池应激起蓝眼泪涟漪，实际 %.3f" % game.room.water_fx.max_wave_displacement())
		if eco.moth_count() >= 1:
			var mpos: Vector2 = eco.sample_moth_pos()
			decor.on_shot(mpos + Vector2(12.0, -4.0))
			await ticks(4)
			check(eco.startled_count() >= 1, "海蛾在近处响动时应受惊振翅飞起")

	# 4. 六幕调色板全覆盖 + 连续重载 8 次子节点数恒定无堆积
	for rid in ["A2_01", "A3_01", "A4_01", "A5_01", "A6_01"]:
		game.enter(rid)
		await ticks(2)
		check(game.room.cavern_decor != null and game.room.cavern_decor.flora_layer() != null, rid + " 造景层挂载异常")
		if rid == "A5_01":
			check(game.room.cavern_decor.waterfall_count() == 0, "第五幕鲸脑镜面水房不应生成落水帘")

	game.enter("A1_01")
	await ticks(2)
	var base_children: int = game.room.get_child_count()
	for _r in 8:
		game.enter("A1_01")
		await ticks(1)
	check(game.room.get_child_count() == base_children, "重复进房 8 次后子节点数应恒定 (%d vs %d)" % [game.room.get_child_count(), base_children])

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点泄露")
	if failures == 0:
		print("CAVERN_DECOR_ALL_PASS")
	quit(0 if failures == 0 else 1)
