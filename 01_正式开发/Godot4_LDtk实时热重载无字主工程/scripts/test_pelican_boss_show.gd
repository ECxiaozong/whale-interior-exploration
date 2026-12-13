extends SceneTree
## 巨型大白鹈鹕首领《动物井》三层骨骼与五拍导演时间轴无头验收测试。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var game
var hero
var failures := PackedStringArray()

func _initialize() -> void:
	run.call_deferred()

func check(cond: bool, msg: String) -> bool:
	if not cond:
		failures.append(msg)
		push_error("PELICAN_SHOW_FAIL: " + msg)
	return cond

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame
		await process_frame

func run() -> void:
	var base_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	await ticks(3)
	hero = game.player
	hero.shrimp_unlocked = true
	game.enter("A2_13C", "from_A2_13B")
	await ticks(4)

	var bosses: Array = game.room.by_kind.get("PelicanBoss", [])
	if check(bosses.size() == 1, "A2_13C 应挂载唯一 PelicanBoss"):
		var boss = bosses[0]
		var rig = boss.rig
		check(rig != null and rig._body != null and rig._neck != null and rig._pouch != null and rig._upper != null and rig._lid != null, "鹈鹕须具备半浸水羽身 + 贝塞尔羽颈 + 铰链巨喙喉囊 + 独立瞳孔/眼睑")
		check(boss.pool_rect.size.x >= 240.0, "鹈鹕应精确识别 A2_13C 中央蓝眼泪深水池边界")
		check(boss._anchor.x < boss.pool_rect.position.x and boss._fish_x_range().x <= boss.pool_rect.position.x + 20.0, "鹈鹕须踞守左岸石台，并将全池空间留给鱼群与玩家")

		# 玩家立于池上浮台 -> 蓄力后扑咬吞入口囊再吐出并造成 1 整心伤害
		boss.state = "idle"
		boss.cooldown = 0.0
		var hp_start: int = hero.half_hearts
		hero._respawn_at(Vector2(boss.arena.position.x + 280.0, boss.arena.position.y + 160.0))
		await ticks(4)
		var saw_grab := false
		var saw_spit := false
		for _step in 110:
			await ticks(1)
			if boss.state == "eat_player" and not hero.visible:
				saw_grab = true
			if saw_grab and hero.visible and hero.is_physics_processing() and hero.half_hearts == hp_start - 2:
				saw_spit = true
				break
		check(saw_grab, "玩家暴露在近水面/台面时须被鹈鹕叼住并隐入鼓胀喉囊(eat_player)")
		check(saw_spit, "吞咽挣扎后须吐出玩家、恢复可见与物理并扣除 1 整心(2 半心)")
		hero._set_health(hero.health_limit)
		hero._invulnerable = 0.0
		hero._respawn_at(Vector2(boss.arena.position.x + 28.0, boss.water_y))
		boss.state = "idle"
		boss.cooldown = 9.0
		await ticks(4)
		var idle_head_x: float = boss._cur_head_joint.x

		# 震飞第 1 条银鱼：验证 蓄力后盘 -> 跨池鱼叉伸颈 -> 7帧 Hitstop + 推镜 + 爆闪 + 水浪 -> 仰头滚喉鼓包
		var fi: Dictionary = boss.fishes[2]
		fi.pos = Vector2(268.0, boss.water_y - 2.0)
		boss.launch_fish(fi)
		fi.vel = Vector2(-18.0, -185.0)
		await ticks(6)
		check(boss.state == "telegraph" and boss._cur_head_joint.x < idle_head_x - 4.0, "蓄力拍(Telegraph)头部须向后盘缩蓄势")

		var caught := false
		var peak_reach_x := idle_head_x
		for _step in 42:
			await ticks(1)
			peak_reach_x = maxf(peak_reach_x, boss._cur_head_joint.x)
			if boss.fed_count >= 1 and boss._hitstop_t > 0.04:
				caught = true
				break
		check(caught, "鱼叉出击(Lunge)应在空中精准截获跃鱼并触发 Hitstop 顿帧 state=%s fed=%d hitstop=%.3f sp=%s tgt=%s" % [boss.state, boss.fed_count, boss._hitstop_t, str(boss._scoop_point().round()), str(boss.lunge_target.round())])
		check(peak_reach_x > idle_head_x + 48.0 and absf(boss._cur_body_shift.x) <= 22.0, "跨池捕食须靠羽颈大幅伸展，躯干稳镇左岸 idle=%.1f peak=%.1f" % [idle_head_x, peak_reach_x])
		check(game._zoom_punch_boost > 0.20 and boss._flash_light.energy > 0.8, "命中瞬间须同步触发 Camera2D 推镜与点光源爆闪 zoom=%.2f flash=%.2f" % [game._zoom_punch_boost, boss._flash_light.energy])
		check(game.room.water_fx != null and game.room.water_fx.max_wave_displacement() > 0.25, "捕食拍击须激起蓝眼泪动态水面波浪")

		var saw_skyward_bulge := false
		for _step in 55:
			await ticks(1)
			if boss._cur_head_rot < -0.22 and rig.neck_bulge >= 0.0:
				saw_skyward_bulge = true
				break
		check(saw_skyward_bulge, "吞咽拍(Swallow)须仰头并沿羽颈向下滚动鱼肚鼓包")

		# 喂满 3 条鱼 -> 吐金徽章 + 拾取永久 +1 整心 + 闭眼安睡
		var hp_before: int = hero.health_limit
		for k in [0, 1]:
			var fk: Dictionary = boss.fishes[k]
			fk.pos = Vector2(248.0, boss.water_y - 12.0)
			boss.launch_fish(fk)
			boss.eat_fish(fk)
		boss._hitstop_t = 0.0
		await ticks(156)
		check(boss.state == "satisfied" and boss.badge_active and boss._badge_spat and boss._badge_arc_t == 0.0 and rig._lid.visible, "喂满 3 鱼后须吐出金徽章并闭眼缩颈安睡 state=%s fed=%d badge=%s lid=%s" % [boss.state, boss.fed_count, str(boss.badge_active), str(rig._lid.visible)])
		hero._respawn_at(boss.badge_pos + Vector2.DOWN * 6.0)
		await ticks(4)
		check(hero.health_limit == hp_before + 2, "拾取鹈鹕金徽章须永久 +1 最大整心(+2 半心)")

	game.free()
	root.get_node("AudioManager").stop_all()
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.20, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	var leaked := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - base_orphans
	check(leaked <= 0, "退出时存在孤儿节点泄露: %d" % int(leaked))
	if failures.is_empty():
		print("PELICAN_BOSS_SHOW_PASS")
		quit(0)
	else:
		quit(1)
