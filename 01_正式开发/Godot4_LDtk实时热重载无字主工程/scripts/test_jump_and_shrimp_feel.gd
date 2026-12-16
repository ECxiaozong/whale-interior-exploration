extends SceneTree
## 验收：跳跃与枪虾爆发手感优化（快落重力、轻点空格可变短跳、空化前段爆冲衰减、半空横炮滞空窗、空气顿帧+镜头后坐力、虾炮预输入缓冲）。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const WIDTH := 20
const FLOOR_ROW := 15

var game
var hero
var tile := 16.0
var failures := 0
var shot_count := 0

func _on_shot(_aim: Vector2, _hit: Object, _granted: bool) -> void:
	shot_count += 1

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("FEEL_FAIL ", msg)

func step(n: int) -> void:
	for _i in n:
		await physics_frame

func key_jump(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.keycode = KEY_SPACE
	ev.pressed = pressed
	hero.handle_action(ev)

func act(action_name: StringName, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	hero.handle_action(ev)

func setup_arena() -> void:
	var cells := PackedInt32Array()
	cells.resize(WIDTH * (FLOOR_ROW + 1))
	for x in WIDTH:
		cells[FLOOR_ROW * WIDTH + x] = 1
	game.rooms["FeelArena"] = {
		"identifier": "FeelArena",
		"pxWid": WIDTH * int(tile), "pxHei": (FLOOR_ROW + 1) * int(tile),
		"fieldInstances": game.rooms.A1_01.fieldInstances,
		"layerInstances": [{"__identifier": "Terrain", "__cWid": WIDTH, "intGridCsv": cells}]
	}
	game.enter("FeelArena")
	hero._respawn_at(Vector2(WIDTH * 0.5, FLOOR_ROW) * tile)
	await step(4)

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(FORMAL).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	tile = float(hero.cfg.tile_px)
	hero.shrimp_unlocked = true
	hero.shot_fired.connect(_on_shot)
	await step(2)

	# 1. 不对称快落重力：下落帧数显著少于上升帧数，告别月球慢飘，峰值严格稳在 3.0 格
	await setup_arena()
	var y0: float = hero.position.y
	var full_peak := 0.0
	var up_frames := 0
	var down_frames := 0
	key_jump(true)
	for f in 90:
		await step(1)
		full_peak = maxf(full_peak, (y0 - hero.position.y) / tile)
		if hero.is_on_floor() and f > 2:
			break
		if hero.velocity.y < 0.0:
			up_frames += 1
		else:
			down_frames += 1
	key_jump(false)
	check(full_peak >= 2.95 and full_peak <= 3.12, "长按跳跃高度应稳在 ~3.0 格，实际 %.2f" % full_peak)
	check(down_frames > 0 and down_frames <= up_frames - 3,
		"下落应比上升更快更扎实（up=%d, down=%d）" % [up_frames, down_frames])

	# 2. 轻点物理跳跃键可变短跳（Jump Cut）
	await setup_arena()
	var short_peak := 0.0
	key_jump(true)
	await step(3)
	key_jump(false)
	for f in 70:
		await step(1)
		short_peak = maxf(short_peak, (y0 - hero.position.y) / tile)
		if hero.is_on_floor():
			break
	check(short_peak >= 1.05 and short_peak < full_peak * 0.72,
		"轻点空格应打出利落小跳，实际 short=%.2f vs full=%.2f" % [short_peak, full_peak])

	# 3. 枪虾空化爆冲：前 3 个运动帧迸发 >58% 冲程 + 空气顿帧 + 镜头方向后坐力 + 半空滞空托举
	await setup_arena()
	hero.position = Vector2(WIDTH * 0.5, FLOOR_ROW - 5.0) * tile
	hero.velocity = Vector2(0.0, 220.0)
	hero.air_shot_ready = true
	var sx0: float = hero.position.x
	var sy0: float = hero.position.y
	Input.action_press("wr_left")
	act(&"wr_shoot", true)
	act(&"wr_shoot", false)
	Input.action_release("wr_left")
	await step(1)
	check(hero.velocity.y < 32.0, "半空平射应立即刹住急坠速度，实际 vy=%.1f" % hero.velocity.y)
	check(game.kick_offset.length() > 1.5, "开虾炮应触发方向性镜头后坐力")
	var air_hs := int(hero.cfg.shrimp.air_hitstop_frames)
	check(air_hs >= 2, "空气虾炮应具备 >=2 帧空化顿帧")
	await step(air_hs + 2)
	var early_dx: float = hero.position.x - sx0
	await step(10)
	var total_dx: float = hero.position.x - sx0
	var drop_dy: float = hero.position.y - sy0
	check(absf(total_dx - 3.0 * tile) < 0.2, "空气横向反冲总位移应精确等于 3 格 (48px)，实际 %.2f" % total_dx)
	check(early_dx / maxf(1.0, total_dx) > 0.58,
		"前 3 运动帧应爆发 >58%% 位移（告别匀速滑冰），实际占比 %.2f" % (early_dx / maxf(1.0, total_dx)))
	check(drop_dy < 14.0, "半空平射滞空窗应托住角色不塌腰猛坠，实际下沉 %.1f px" % drop_dy)

	# 4. 虾炮预输入缓冲：冷却剩 2 帧时提前按键不被吞，冷却归零帧自动炸出
	await setup_arena()
	shot_count = 0
	hero._cooldown = 2
	Input.action_press("wr_down")
	act(&"wr_shoot", true)
	act(&"wr_shoot", false)
	await step(4)
	Input.action_release("wr_down")
	check(shot_count == 1, "冷却尾声提前 2 帧按开炮应由输入缓冲自动触发，实际触发 %d 次" % shot_count)

	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后存在孤儿节点泄露")
	if failures == 0:
		print("JUMP_SHRIMP_FEEL_PASS up=%d down=%d short=%.2f early_burst=%.0f%%" % [
			up_frames, down_frames, short_peak, (early_dx / maxf(1.0, total_dx)) * 100.0
		])
	quit(0 if failures == 0 else 1)
