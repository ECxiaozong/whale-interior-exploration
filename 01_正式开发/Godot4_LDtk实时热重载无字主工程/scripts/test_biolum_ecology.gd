extends SceneTree
## 验收：蓝眼泪夜光藻清水扰动发光 + 发光电水母巡游/移动点光/无视河豚电伤 + 垂吊鮟鱇灯受击摆动。

const MAIN := preload("res://scenes/main.tscn")
const SHOWCASE := "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("BIOLUM_ECOLOGY_FAIL ", msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(SHOWCASE).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	await ticks(2)

	check(game.rooms.has("M13"), "机制展厅应包含 M13 深海生态房")
	if game.rooms.has("M13"):
		game.enter("M13")
		await ticks(3)
		var room = game.room
		var hero = game.player
		var jellies: Array = room.by_kind.get("ElectricJelly", [])
		var lures: Array = room.by_kind.get("AnglerLure", [])
		check(jellies.size() == 2, "M13 应有 2 只发光电水母，实际 %d" % jellies.size())
		check(lures.size() == 2, "M13 应有 2 盏垂吊鮟鱇灯，实际 %d" % lures.size())
		check(room.water_fx != null and room.water_fx.pool_count() >= 1, "M13 缺少蓝眼泪清水池")

		# 1. 蓝眼泪扰动爆发荧光并点亮 BlueTearsLight
		if room.water_fx != null:
			var pool_rect: Rect2 = room.grid.water_pools[0].rect
			room.water_fx.disturb_at(pool_rect.get_center(), 3.0, 24.0, 1.0)
			await ticks(3)
			check(room.water_fx.max_biolum_glow() > 0.5, "蓝眼泪扰动后荧光强度应 > 0.5")
			var tear_lt := room.water_fx.get_node_or_null("BlueTearsLight") as PointLight2D
			check(tear_lt != null and tear_lt.enabled and tear_lt.energy > 0.25, "蓝眼泪扰动应点亮局部水光")

		# 2. 发光电水母巡游移动 + 河豚膨胀状态下触碰依然扣 1 整心（2 半心）
		if not jellies.is_empty():
			var jelly: Area2D = jellies[0]
			var p0 := jelly.position
			await ticks(18)
			check(jelly.position.distance_to(p0) > 1.5, "发光电水母应持续游动")
			hero.puffer_unlocked = true
			hero._set_size(true)
			hero._set_health(hero.health_limit)
			hero._invulnerable = 0.0
			var before_hp: int = hero.half_hearts
			hero.position = jelly.position + Vector2.DOWN * 8.0
			hero.velocity = Vector2.ZERO
			await ticks(3)
			check(hero.half_hearts == before_hp - 2, "河豚膨胀触碰电水母也应扣 1 整心(2半心)，实际扣 %d" % (before_hp - hero.half_hearts))

		# 3. 垂吊鮟鱇灯受虾炮冲击摆动，且挂接了移动点光源
		if not lures.is_empty():
			var lure = lures[0]
			var tip_before: Vector2 = lure.bulb_world_pos()
			room.on_shot(null, tip_before + Vector2(-18.0, 0.0))
			await ticks(6)
			check(absf(lure.angle) > 0.04 and lure.bulb_world_pos().distance_to(tip_before) > 0.8,
				"垂吊鮟鱇灯受近处虾炮冲击应产生真实摆动")
		check(room.atmosphere != null and room.atmosphere._light_count <= 16, "M13 点光源总数不应超过 16")

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点")
	if failures == 0:
		print("BIOLUM_ECOLOGY_PASS")
	quit(0 if failures == 0 else 1)
