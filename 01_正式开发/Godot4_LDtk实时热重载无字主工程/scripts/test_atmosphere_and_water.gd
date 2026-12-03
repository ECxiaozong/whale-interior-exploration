extends SceneTree
## 验收：Animal Well 深海环境压暗 + ≤16 点光源 + 1px 竖纹光柱/微尘/薄雾 + 实时物理交互波浪水。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("ATMOS_WATER_FAIL ", msg)

func ticks(n: int) -> void:
	for i in n:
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

	# 1. A1_01 常规房：真暗场环境光 + ≤16 盏点光源 + 光柱/微尘/薄雾 + 交互清水池
	var atm = game.room.atmosphere
	check(atm != null, "A1_01 缺少 AtmosphereFX")
	if atm != null:
		var amb := atm.get_node_or_null("AmbientModulate") as CanvasModulate
		check(amb != null and amb.color.get_luminance() < 0.72 and amb.color.get_luminance() > 0.30,
			"常规房环境光应在幽深区 (0.30..0.72)，实际 %.2f" % (amb.color.get_luminance() if amb != null else -1.0))
		check(atm._light_count >= 2 and atm._light_count <= atm.MAX_LIGHTS,
			"点光源数量应在 2..16，实际 %d" % atm._light_count)
		check(atm.get_node_or_null("BioluminescentMotes") != null, "缺少深海微光尘埃")
		check(atm.get_node_or_null("AtmosphericMist") != null, "缺少双噪声空气薄雾")
		check(atm._shafts.size() >= 1, "A1_01 应生成 1px 竖条纹光柱")
		atm.pulse_muzzle(game.player.position)
		check(atm._muzzle_light.enabled and atm._muzzle_light.energy > 1.0, "开火枪口补光未亮起")
		for _f in 14:
			atm._process(0.02)
		check(not atm._muzzle_light.enabled, "枪口补光应在 0.15s 后熄灭")

	# 2. A1_01 实时物理交互流体水：入水激浪 + 虾炮扰动波峰
	var water = game.room.water_fx
	check(water != null and water.pool_count() >= 1, "A1_01 缺少 InteractiveWater 清水池")
	if water != null:
		var pool_rect: Rect2 = game.room.grid.water_pools[0].rect
		game.player._respawn_at(Vector2(pool_rect.get_center().x, pool_rect.position.y - 12.0))
		game.player.velocity = Vector2(0.0, 180.0)
		await ticks(8)
		var wave_after_splash: float = water.max_wave_displacement()
		check(wave_after_splash > 0.45, "主角落水应激起可见波浪，实际 %.3f px" % wave_after_splash)
		water.disturb_at(pool_rect.get_center(), 3.2, 24.0, 1.0)
		await ticks(3)
		check(water.max_wave_displacement() > 1.0, "虾炮近水冲击应激起强波峰")

	# 3. 胃袋酸池（A2_01）与鲸脑镜面水（A5_01）均挂载交互流体水与对应环境光
	for rid in ["A2_01", "A4_01", "A5_01"]:
		game.enter(rid)
		await ticks(2)
		check(game.room.atmosphere != null and game.room.atmosphere._light_count <= 16, rid + " 光照系统异常")
		if rid in ["A2_01", "A5_01"]:
			check(game.room.water_fx != null and game.room.water_fx.pool_count() >= 1, rid + " 应挂载交互流体水")

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点")
	if failures == 0:
		print("ATMOS_WATER_ALL_PASS")
	quit(0 if failures == 0 else 1)
