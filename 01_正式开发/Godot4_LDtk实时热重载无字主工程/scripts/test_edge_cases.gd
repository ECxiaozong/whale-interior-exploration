extends SceneTree
## 正式大世界边界回归。父进程读到子进程真正退出，才能检查 ObjectDB 的末尾诊断。
const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const ROOMS := ["A1_01", "A1_02", "A1_03", "A1_04", "A1_05", "A2_01", "A3_01",
	"A4_01", "A4_02", "A4_03", "A4_04", "A4_05", "A5_01", "A6_01"]
const DT := 1.0 / 60.0
var game
var hero
var failures := 0
var findings := 0
var shots: Array[int] = []
var acid_hits := 0
var revivals := 0
var revival_feet := Vector2.INF
var frame_ms: Array[float] = []
var previous_usec := 0

func _initialize() -> void:
	if "--edge-worker" in OS.get_cmdline_user_args():
		run.call_deferred()
	else:
		supervise.call_deferred()

func supervise() -> void:
	var output := []
	var args := PackedStringArray(["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
		"--", "--edge-worker"])
	if "--strict-known" in OS.get_cmdline_user_args():
		args.append("--strict-known")
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var log_text := "\n".join(output)
	print(log_text.strip_edges())
	var diagnostic := RegEx.new()
	diagnostic.compile("(?im)^.*(?:\\b(?:WARNING|ERROR):|ObjectDB instances leaked|resources still in use|RID allocations.*remain).*$")
	var ok := code == 0 and "EDGE_WORKER_FINISHED" in log_text.split("\n") and diagnostic.search(log_text) == null
	if ok:
		if "EDGE_KNOWN " in log_text:
			print("EDGE_KNOWN_FINDINGS_PRESENT  修复验收请追加 -- --strict-known")
		print("EDGE_CASES_ALL_PASS")
	else:
		printerr("EDGE_CASES_FAILED worker_exit=", code, "；逐项现象见上方输出")
	quit(0 if ok else 1)

func check(ok: bool, context: String) -> bool:
	if not ok:
		failures += 1
		printerr("EDGE_FAIL ", context)
	return ok

# 只豁免报告中有数值指纹的已知现象；修复后提示自动消失，严格模式将其作为失败。
func finding(id: String, detail: String) -> void:
	findings += 1
	print("EDGE_KNOWN ", id, " ", detail)
	if "--strict-known" in OS.get_cmdline_user_args():
		check(false, id + " " + detail)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func finite_player() -> bool:
	return is_instance_valid(hero) and hero.position.is_finite() and hero.velocity.is_finite()

func run() -> void:
	create_timer(85.0, true, false, true).timeout.connect(func(): printerr("EDGE_TIMEOUT"); quit(1))
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	# 跳过读取个人槽；本套件只测内存复活，磁盘祭坛另有专项回归。
	if "save_enabled" in game:
		game.save_enabled = false
	else:
		game.save_path = "user://altar_%s.cfg" % game.source_path.sha256_text()
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	if not "save_enabled" in game:
		hero.altar_touched.disconnect(game._altar)
	hero.observed.connect(func(event: String, data: Dictionary):
		if event == "player_damage" and data.cause == "acid":
			acid_hits += 1)
	hero.respawned_at_altar.connect(func():
		revivals += 1
		revival_feet = hero.position)
	hero.shot_fired.connect(func(_aim, _target, _recoil): shots.append(Engine.get_physics_frames()))
	check(game.rooms.size() == ROOMS.size() and game.rooms.has_all(ROOMS),
		"正式房间集合有变 " + str(game.rooms.keys()))
	await scan_rooms()
	await stress_resets()
	for id in ["A1_01", "A5_01"]:
		if game.rooms.has(id):
			await water_cycles(id)
	if "save_enabled" in game and game.rooms.has("A1_01"):
		game.enter("A1_01")
		var altar: Area2D = game.room.by_kind.Altar[0]
		var marker: Marker2D = altar.get_node("Spawn")
		hero._respawn_at(marker.global_position)
		await ticks(3)
		check(game.checkpoint_room == "A1_01" and game.checkpoint_spawn == marker.global_position,
			"未激活口腔祭坛的内存复活点")
	for id in ["A2_01", "A4_03"]:
		if game.rooms.has(id):
			await acid_cycles(id)
	if game.rooms.has("A1_02"):
		await octopus_and_crate()
	if game.rooms.has_all(["A5_01", "A6_01"]):
		await chase()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.35, true, false, true).timeout
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("EDGE_TEARDOWN orphans=", orphans, " unexpected_or_strict_failures=", failures, " known_observations=", findings)
	check(orphans == 0, "场景销毁后孤儿数 %d" % orphans)
	print("EDGE_WORKER_FINISHED")
	quit(0 if failures == 0 else 1)

func scan_rooms() -> void:
	var ids: Array = game.rooms.keys()
	ids.sort()
	for id in ids:
		var old: WeakRef = weakref(game.room)
		game.enter(id)
		await ticks(2)
		check(old.get_ref() == null and game.current == id and game.room.level == game.rooms[id]
			and not game.room.spawns.is_empty() and hero.room_root == game.room and finite_player(),
			str(id) + " 房间实例、出生点或玩家绑定异常")
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		check(orphans == 0, "%s 换房后孤儿 %d" % [id, orphans])
		if id == "A6_01" and not game.room.by_kind.has("WhaleGhostTrigger"):
			print("EDGE_COVERAGE A6_01 无鲸魂触发器；跨房用例从运行时启动追逐")
		print("EDGE_ROOM ", id, " nodes=", game.room.find_children("*", "", true, false).size() + 1,
			" orphans=", orphans)

func sample_frame() -> void:
	var now := Time.get_ticks_usec()
	if previous_usec:
		frame_ms.append(float(now - previous_usec) / 1000.0)
	previous_usec = now

func stress_resets() -> void:
	process_frame.connect(sample_frame)
	for id in ROOMS:
		if not (id.begins_with("A1") or id.begins_with("A4")) or not game.rooms.has(id):
			continue
		game.enter(id)
		await ticks(2)
		var counts: Array[int] = []
		var totals: Array[int] = []
		for i in 10:
			var old: WeakRef = weakref(game.room)
			var crt: int = game.crt_index
			var zoom: int = game.zoom_index
			var mode: int = game.camera_override_index
			game.cycle_crt_mode()
			game.cycle_zoom()
			game.cycle_camera_mode()
			game._reset_requested()
			await physics_frame
			check(old.get_ref() == null and game.current == id and finite_player() and game.camera.position.is_finite(),
				"%s 重置 %d 未完成或坐标异常" % [id, i + 1])
			check(game.crt_index == (crt + 1) % game.CRT_PRESETS.size()
				and is_equal_approx(game.crt_mat.get_shader_parameter("intensity"), game.CRT_PRESETS[game.crt_index])
				and game.zoom_index == (zoom + 1) % game.ZOOM_PRESETS.size()
				and game.camera.zoom == Vector2.ONE * game.ZOOM_PRESETS[game.zoom_index]
				and game.camera_override_index == (mode + 1) % game.CAMERA_MODES.size(), id + " 模式切换丢失")
			counts.append(game.room.find_children("*", "", true, false).size() + 1)
			totals.append(get_node_count())
		check(counts.min() == counts.max() and totals.max() - totals.min() <= 3,
			"%s 重置节点漂移：房内 %s，整树 %s" % [id, counts, totals])
		print("EDGE_RESET ", id, " x10 room_nodes=", counts.min(), "..", counts.max(),
			" tree_nodes=", totals.min(), "..", totals.max())
	process_frame.disconnect(sample_frame)
	if check(frame_ms.size() >= 30, "帧间隔样本不足"):
		frame_ms.sort()
		var p95 := frame_ms[ceili(frame_ms.size() * 0.95) - 1]
		print("EDGE_TIMING frames=", frame_ms.size(), " p50_ms=", snappedf(frame_ms[frame_ms.size() >> 1], 0.01),
			" p95_ms=", snappedf(p95, 0.01), " max_ms=", frame_ms.max(),
			" mean_fps=", snappedf(1000.0 / frame_ms.reduce(func(a, b): return a + b, 0.0) * frame_ms.size(), 0.1))
		check(p95 < 50 and frame_ms.max() < 250, "无头切换出现持续慢帧或单帧长停顿")

func action(name_: String, pressed := true) -> void:
	var event := InputEventAction.new()
	event.action = name_
	event.pressed = pressed
	hero.handle_action(event)

func water_cycles(id: String) -> void:
	game.enter(id)
	await ticks(2)
	hero.puffer_unlocked = true
	var group := "mirror_water" if id == "A5_01" else "water"
	var zones: Array = game.room.grid.get_children().filter(func(n): return n.is_in_group(group))
	if not check(not zones.is_empty(), id + " 缺少 " + group):
		return
	var zone: Area2D = zones[0]
	var surface: float = hero._waterline(zone)
	var bottom := zone.position.y * 2 - surface
	hero._respawn_at(Vector2(zone.position.x, bottom - 1))
	await ticks(18)
	if not check(hero.is_on_floor(), id + " 未能落到池底"):
		return
	var feet_y: float = hero.position.y
	var wet: bool = hero._water_at_feet() == zone
	action("wr_inflate")
	await ticks(30)
	var lifted: bool = hero.position.y < bottom - 1
	print("EDGE_BOTTOM ", id, " feet_y=", feet_y, " water=", wet,
		" inflated=", hero.inflated, " y_after_30=", hero.position.y)
	check(hero.inflated and finite_player(), id + " 沉底变身失败或坐标异常")
	if not wet and feet_y > bottom and feet_y - bottom < 0.05 and not lifted and hero.is_on_floor():
		finding("P0-WATER", "%s 池底 %.0f，脚 %.5f，膨胀后 30 帧停底" % [id, bottom, feet_y])
	else:
		check(wet and lifted, id + " 沉底浮力不符合预期，也不匹配已知池底误差")
	action("wr_inflate")
	await physics_frame
	var cycles := 0
	var highest := bottom
	for i in 10:
		# 每次从池底上方 4 px 开始；与刚才真正落底的样本分别判定。
		hero.position = Vector2(zone.position.x, bottom - 4)
		hero.velocity = Vector2.ZERO
		if not check(not hero.inflated and hero._water_at_feet() == zone, id + " 池内对照点无水"):
			return
		action("wr_inflate")
		var rose := false
		for t in (30 if i == 9 else 5):
			await physics_frame
			if not check(finite_player() and is_finite(hero._float_depth) and hero.inflated
				and hero.position.y <= bottom + 0.2 and game.room.clear_at(hero.position, hero.body_rect().size),
				"%s 第%d轮膨胀穿底、穿墙或浮力异常 %s" % [id, i + 1, hero.position]):
				return
			rose = rose or hero.velocity.y < 0
			highest = minf(highest, hero.position.y)
		action("wr_inflate")
		await physics_frame
		check(rose and not hero.inflated, id + " 未上浮或未还原")
		for t in 120:
			if hero.is_on_floor():
				break
			await physics_frame
			if not check(finite_player() and hero.position.y <= bottom + 0.2, id + " 下沉时穿底或数值异常"):
				return
		if not check(hero.is_on_floor() and absf(hero.position.y - bottom) < 0.2, id + " 还原后未能自由落回池底"):
			return
		cycles += 1
	check(cycles == 10 and highest < surface - 1, id + " 水面突破或循环次数不足")
	print("EDGE_WATER ", id, " cycles=", cycles, " surface_y=", surface, " min_y=", highest, " floor_y=", bottom)

func acid_cycles(id: String) -> void:
	var before_hits := acid_hits
	var before_revivals := revivals
	for cycle in 2:
		game.enter(id)
		await ticks(60)
		var pools: Array = game.room.grid.acid_bounds
		if not check(not pools.is_empty(), id + " 缺少酸池"):
			return
		var pool: Rect2 = pools[0]
		var safe: Vector2 = hero.last_safe
		var lethal_hits := int(ceil(float(hero.health_limit) / 2.0))
		for hit in lethal_hits:
			var previous := acid_hits
			hero.position = pool.get_center()
			hero.velocity = Vector2.ZERO
			await ticks(2)
			var is_lethal := hit == lethal_hits - 1
			var hp: int = hero.health_limit if is_lethal else hero.health_limit - 2 * (hit + 1)
			check(acid_hits == previous + 1 and hero.half_hearts == hp,
				"%s 死亡轮%d 第%d次触酸：血量%d，扣血次数%d" % [id, cycle + 1, hit + 1, hero.half_hearts, acid_hits - previous])
			if not is_lethal:
				check(game.current == id and hero.position.distance_to(safe) < 2, "%s 触酸回滚点错误 %s 期望 %s" % [id, hero.position, safe])
			else:
				check(game.current == game.checkpoint_room and revival_feet == game.checkpoint_spawn
					and not game.death_pending and hero.is_physics_processing(), id + " 祭坛复活位置或状态错误")
			var grace_ticks := ceili(float(hero.cfg.health.invulnerability_seconds) / DT) + 6
			await ticks(grace_ticks)
			check(hero.half_hearts == hp and acid_hits == previous + 1 and finite_player(), id + " 无输入仍重复扣血")
	var expected_hits := 2 * int(ceil(float(hero.health_limit) / 2.0))
	check(acid_hits - before_hits == expected_hits and revivals - before_revivals == 2, id + " 连环回滚计数错误")
	print("EDGE_ACID ", id, " damage_events=", acid_hits - before_hits, " revivals=", revivals - before_revivals)

func shoot(direction: String, repeats := 1) -> void:
	Input.action_press(direction)
	for i in repeats:
		action("wr_shoot")
		action("wr_shoot", false)
	Input.action_release(direction)

func octopus_and_crate() -> void:
	game.enter("A1_02")
	await ticks(3)
	hero.shrimp_unlocked = true
	hero.octopus_unlocked = true
	Input.action_press("wr_cling")
	# 西侧台阶的立面、中央高龛的顶面。脚底为角色原点。
	for probe in [[Vector2(104.1, 198), Vector2.LEFT, "wr_left"], [Vector2(216, 80.1), Vector2.UP, "wr_up"]]:
		hero._respawn_at(probe[0])
		await ticks(2)
		check(hero.last_cling == probe[1], "未吸附实际表面 " + str(probe))
		var start: Vector2 = hero.position
		var n := shots.size()
		shoot(probe[2], 100)
		await physics_frame
		check(shots.size() == n + 1 and hero._surface_dir == Vector2.ZERO and hero._release_left > 0,
			"单帧百次输入或吸附开炮释放异常 " + str(probe[1]))
		for i in 16:
			shoot(probe[2])
			await physics_frame
		if check(shots.size() > n + 1, "冷却后未能再次开炮"):
			for j in range(n + 1, shots.size()):
				check(shots[j] - shots[j - 1] >= int(hero.cfg.shrimp.cooldown_frames), "射击间隔低于标定")
		check(finite_player() and (hero.position - start).dot(-Vector2(probe[1])) > 1, "反冲未脱离表面")
		print("EDGE_CLING normal=", probe[1], " shots=", shots.slice(n))
	Input.action_release("wr_cling")
	await crate_trial(false)
	await crate_trial(true)

func crate_trial(release_early: bool) -> void:
	game.enter("A1_02")
	await ticks(2)
	var crates: Array = game.room.by_kind.get("Crate", [])
	if not check(crates.size() == 1, "A1_02 骨箱缺失"):
		return
	var box: CharacterBody2D = crates[0]
	var half: Vector2 = Vector2(box.get_meta("size")) * 0.5
	# 同一块实心台阶的右沿 x=96。把正式骨箱挪近，令反冲行程必定撞墙。
	var gap := 26.0 if release_early else 22.0
	box.position = Vector2(96 + half.x + gap, 208 - half.y - 0.05)
	hero._respawn_at(Vector2(box.position.x + half.x + 8.2, 207.95))
	Input.action_press("wr_cling")
	await ticks(2)
	check(hero._grip == box, "未抓住骨箱")
	var start_x := box.position.x
	shoot("wr_right")
	await physics_frame
	check(hero._carry_box == box and box.position.x < start_x, "开炮未带箱同行")
	if release_early:
		Input.action_release("wr_cling")
	var closest := box.position.x - half.x
	for i in 20:
		await physics_frame
		closest = minf(closest, box.position.x - half.x)
		check(finite_player() and box.position.is_finite(), "骨箱数值异常")
		if release_early and i == 0:
			check(hero._carry_box == null, "松开章鱼后仍扛箱")
	if release_early:
		check(closest >= 95.9, "提前松手后箱体穿墙")
	else:
		check(closest <= 96.3, "骨箱未真正撞到阻挡面")
		var final_left := box.position.x - half.x
		print("EDGE_CRATE_SETTLED final_left_x=", final_left)
		if closest >= 94.0 and closest < 95.9 and final_left >= 95.8 and final_left < 96.3:
			finding("P0-CRATE", "墙沿 x=96，最深侵入 %.3f px，20 帧后箱左沿 %.3f" % [96 - closest, final_left])
		else:
			check(closest >= 95.9 and final_left >= 95.8, "骨箱穿墙幅度或持续时间超出已知范围")
	Input.action_release("wr_cling")
	check(hero._carry_box == null and box.get_collision_exceptions().is_empty()
		and hero.get_collision_exceptions().is_empty(), "碰壁/放手后扛箱或碰撞例外残留")
	print("EDGE_CRATE released_early=", release_early, " min_left_x=", closest)

func chase() -> void:
	# 正式世界仅有一间第六幕房。以调试跳房触发已有的追逐跨幕继承分支。
	game.enter("A5_01")
	game.room.spawn_ghost(123)
	var old: WeakRef = weakref(game.room.ghost)
	game._request_travel("A6_01", "")
	await ticks(2)
	if not check(old.get_ref() == null and game.current == "A6_01" and is_instance_valid(game.room.ghost),
		"追逐跨房未接续或旧鲸魂仍存活"):
		return
	var ghost = game.room.ghost
	check(ghost.speed_px == 123, "跨房追速丢失")
	# 隔离地图边界钳位，直接走真实鲸魂的固定步；头部判定使用真实玩家碰撞体。
	hero.set_physics_process(false)
	ghost.set_physics_process(false)
	var hp: int = hero.half_hearts
	var origin: Vector2 = ghost.position
	hero.position = Vector2(4_000_000, -4_000_000)
	ghost._physics_process(1.0)
	check(ghost.position.is_finite() and ghost.position.distance_to(origin) <= 9
		and hero.half_hearts == hp, "远距离追击越步、误伤或坐标异常")
	hero.position = ghost.head_rect().get_center() + Vector2.DOWN * 8
	ghost._physics_process(DT)
	check(ghost._grace_left > 0 and not ghost.touching_head and hero.half_hearts == hp,
		"远点瞬移进鲸头当帧受伤")
	for i in 42:
		hero.position = ghost.head_rect().get_center() + Vector2.DOWN * 8
		ghost._physics_process(DT)
		if ghost._grace_left > 0:
			check(hero.half_hearts == hp, "瞬移保护期提前扣血")
	check(hero.half_hearts == hp - 2 and ghost.position.is_finite(),
		"保护期后头部应只造成一次接触伤害，实际血差 %d" % (hp - hero.half_hearts))
	old = weakref(ghost)
	game._request_travel("A5_01", "")
	await ticks(2)
	check(old.get_ref() == null and game.current == "A5_01" and game.room.ghost == null and finite_player(),
		"离开追逐房仍残留鲸魂或位置异常")
	print("EDGE_CHASE transfer=A5_01>A6_01>A5_01 contact_damage=", hp - hero.half_hearts)
