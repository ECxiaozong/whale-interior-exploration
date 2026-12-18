extends SceneTree

const PLAYER := preload("res://scenes/player.tscn")
const PlayerBody := preload("res://scripts/player.gd")
const TILE := 16.0
const SAMPLE_FRAMES := 30
var room: Node2D
var hero: PlayerBody
var failures := 0
var air_shots := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("PUFFER_GLIDE_OCTO_FAIL ", message)

func fixture(feet: Vector2) -> void:
	if room != null:
		room.free()
	room = Node2D.new()
	root.add_child(room)
	hero = PLAYER.instantiate()
	hero.position = feet * TILE
	hero.puffer_unlocked = true
	hero.octopus_unlocked = true
	room.add_child(hero)
	air_shots = 0
	hero.shot_fired.connect(record_shot)

func record_shot(aim: Vector2, target: Object, granted: bool) -> void:
	if aim == Vector2.LEFT and target == null and granted and hero.inflated and not hero.is_on_floor():
		air_shots += 1

func platform(rect: Rect2, surface := "hard_rough") -> StaticBody2D:
	var body := StaticBody2D.new()
	var hull := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size * TILE
	hull.shape = shape
	body.add_child(hull)
	body.position = rect.get_center() * TILE
	body.set_meta("surface", surface)
	room.add_child(body)
	return body

func tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	hero.handle_action(event)
	event.pressed = false
	hero.handle_action(event)

func ground() -> void:
	fixture(Vector2(-4, 0))
	platform(Rect2(-10, 0, 20, 2))
	for frame in 4:
		await physics_frame
	check(not hero.puffer_can_walk and hero.is_on_floor(), "地面默认禁走")
	Input.action_press("wr_right")
	await physics_frame
	var start := hero.position.x
	tap("wr_inflate")
	for frame in SAMPLE_FRAMES:
		await physics_frame
	var distance := absf(hero.position.x - start) / TILE
	check(hero.is_on_floor() and hero.inflated and distance < 0.5, "地面膨胀按右 30 帧")
	hero.puffer_can_walk = true
	start = hero.position.x
	for frame in SAMPLE_FRAMES:
		await physics_frame
	var debug_speed := (hero.position.x - start) / TILE * Engine.physics_ticks_per_second / SAMPLE_FRAMES
	check(is_equal_approx(debug_speed, float(hero.cfg.puffer.walk_speed)), "开发开关恢复自由移动")
	Input.action_release("wr_right")
	print("GROUND tiles=%.3f debug_tiles_per_sec=%.2f" % [distance, debug_speed])

func air_control(dir: int) -> void:
	fixture(Vector2.ZERO)
	platform(Rect2(-16, 0, 32, 2))
	await wait_frames(4)
	tap("wr_jump")
	await physics_frame
	tap("wr_inflate")
	var forward := &"wr_right" if dir > 0 else &"wr_left"
	var back := &"wr_left" if dir > 0 else &"wr_right"
	var start := hero.position.x
	Input.action_press(forward)
	await wait_frames(12)
	Input.action_release(forward)
	var press := (hero.position.x - start) * dir / TILE
	check(hero.inflated and not hero.is_on_floor() and press > 0.14 and press < 0.35, "原地跳鼓起，短按能细调")
	await wait_frames(15)
	var coast := (hero.position.x - start) * dir / TILE - press
	check(coast >= 0 and coast < 0.25 and is_zero_approx(hero.velocity.x), "松手后在四分之一格内停稳")
	Input.action_press(back)
	await wait_frames(30)
	Input.action_release(back)
	var reverse := press + coast - (hero.position.x - start) * dir / TILE
	check(reverse > 0.6 and reverse < 1.0 and hero.velocity.x * dir < 0, "慢落时能反向修正，不能当作全速跑")
	print("PUFFER_STEER dir=%d press=%.2f coast=%.2f reverse=%.2f" % [dir, press, coast, reverse])

func wind_control() -> void:
	fixture(Vector2.ZERO)
	var stream := Area2D.new()
	stream.collision_layer = 32
	stream.add_to_group("wind")
	stream.set_meta("wind_velocity", Vector2(8, 0))
	var hull := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(24, 24) * TILE
	hull.shape = shape
	stream.add_child(hull)
	room.add_child(stream)
	tap("wr_inflate")
	Input.action_press("wr_left")
	await wait_frames(20)
	check(hero.inflated and hero.in_wind and hero.velocity.x > 0 and hero.velocity.x < 8 * TILE, "逆按可减速但不能顶着横风前进")
	stream.set_meta("wind_velocity", Vector2(0, -8))
	var start := hero.position
	await wait_frames(15)
	Input.action_release("wr_left")
	check(hero.position.x < start.x - 4 and is_equal_approx(hero.velocity.y, -8 * TILE), "切到上升风后能横向微调，原横风不残留")

func brake() -> void:
	fixture(Vector2.ZERO)
	platform(Rect2(-16, 0, 32, 2))
	await wait_frames(4)
	Input.action_press("wr_right")
	await wait_frames(8)
	tap("wr_jump")
	await physics_frame
	Input.action_release("wr_right")
	tap("wr_inflate")
	Input.action_press("wr_left")
	await physics_frame
	check(hero.velocity.x > 0, "助跑后反按不能瞬间掉头")
	await wait_frames(30)
	Input.action_release("wr_left")
	check(hero.inflated and hero.velocity.x < 0, "半秒内能刹住并折返")

func glide(gap: float, drop: float, boost: bool, expect_landing := true, hold_forward := false) -> void:
	fixture(Vector2(-1.75, 0))
	platform(Rect2(-12, 0, 12, 2))
	var bank := platform(Rect2(gap, drop, 9, 2))
	for frame in 4:
		await physics_frame
	Input.action_press("wr_right")
	for frame in 12:
		await physics_frame
	var start := hero.position.x
	var shot_requested := false
	check(hero.is_on_floor() and hero.velocity.x > 0, "岸边助跑")
	tap("wr_jump")
	await physics_frame
	if not hold_forward:
		Input.action_release("wr_right")
	check(not hero.is_on_floor() and hero.velocity.y < 0, "本体起跳离地")
	tap("wr_inflate")
	await physics_frame
	check(hero.inflated and hero.velocity.x > 0.95 * float(hero.cfg.movement.walk_speed) * TILE, "鼓起后保留起跳惯性")
	for frame in 300:
		if boost and not shot_requested and hero.velocity.y >= 0:
			Input.action_press("wr_left")
			tap("wr_shoot")
			Input.action_release("wr_left")
			shot_requested = true
		await physics_frame
		if hero.is_on_floor() or hero.position.y > drop * TILE + 0.1:
			break
	Input.action_release("wr_right")
	var landed := false
	for index in hero.get_slide_collision_count():
		if hero.get_slide_collision(index).get_collider() == bank:
			landed = true
	var distance := (hero.position.x - start) / TILE
	check(hero.inflated, "保持膨胀直到落台高度")
	if expect_landing:
		check(hero.is_on_floor() and landed and distance >= gap, "滑翔落上 %.0f 格对岸" % gap)
	else:
		check(not landed and hero.position.y > drop * TILE and hero.body_rect().end.x < gap * TILE,
			"相同起点无炮应落在 K06 对岸前")
	check(air_shots == int(boost), "有效空枪数")
	print("GLIDE gap=%.0f drop=%.0f shots=%d held=%s tiles=%.2f" % [gap, drop, air_shots, hold_forward, distance])

func cling(normal: Vector2, direction: Vector2, action: StringName) -> void:
	fixture(Vector2.ZERO)
	if normal == Vector2.RIGHT:
		platform(Rect2(0.5, -12, 1, 24), "soft_rough")
	else:
		platform(Rect2(-12, -2, 24, 1), "soft_rough")
	Input.action_press("wr_cling")
	Input.action_press(action)
	for frame in 3:
		await physics_frame
	var start := hero.position
	var attached := true
	for frame in SAMPLE_FRAMES:
		await physics_frame
		attached = attached and hero.last_cling == normal
	Input.action_release(action)
	Input.action_release("wr_cling")
	var speed := (hero.position - start).dot(direction) / TILE * Engine.physics_ticks_per_second / SAMPLE_FRAMES
	check(attached and speed >= 4.0 and speed <= 4.8, "柔肉表面 %s 吸附移速 %.2f" % [normal, speed])
	print("OCTO normal=%s tiles_per_sec=%.2f" % [normal, speed])

func wait_frames(count: int) -> void:
	for frame in count:
		await physics_frame

func wall_toggle(dir: int, narrow: bool) -> void:
	fixture(Vector2(0, 0))
	platform(Rect2(-8, 0, 16, 2))
	var wall := platform(Rect2(2 if dir > 0 else -4, -5, 2, 5))
	wall.set_meta("cell", Vector2i(0, 0))
	wall.set_meta("bounds", Rect2(wall.position - Vector2(16, 40), Vector2(32, 80)))
	await wait_frames(4)
	tap("wr_inflate")
	await wait_frames(3)
	check(hero.inflated, "空地可切为河豚")
	tap("wr_inflate")
	var action := &"wr_right" if dir > 0 else &"wr_left"
	Input.action_press(action)
	await wait_frames(22)
	Input.action_release(action)
	check(not hero.inflated and hero.is_on_wall(), "收身后走到贴墙")
	if narrow:
		platform(Rect2(0 if dir > 0 else -1, -5, 1, 5))
		await wait_frames(2)
	var before := hero.position
	tap("wr_inflate")
	await wait_frames(3)
	if narrow:
		check(not hero.inflated and hero.position.distance_to(before) < 0.05, "一格净宽不能膨胀或挤过墙")
	else:
		check(hero.inflated and absf(hero.position.y - before.y) < 0.05
			and absf(hero.position.x - before.x) < 5.61
			and hero.position.x * dir + hero.body_rect().size.x * 0.5 <= 32.0, "贴墙向空侧膨胀，无穿墙")
		for i in 3:
			tap("wr_inflate")
			await wait_frames(2)
			check(not hero.inflated, "贴墙再次收身")
			tap("wr_inflate")
			await wait_frames(2)
			check(hero.inflated, "反复变身不锁死")

func pool_fixture(feet_x: float, fluid: int, raised: bool, roof: bool) -> void:
	fixture(Vector2(feet_x, 8))
	var grid := preload("res://scripts/room_grid.gd").new()
	room.add_child(grid)
	var ground := []
	var liquid := []
	for y in 12:
		for x in 24:
			var bank := x < 6 or x >= 18
			var solid := y >= 10 or (bank and y >= (7 if raised else 8)) or (roof and bank and y == 6)
			ground.append(1 if solid else 0)
			liquid.append(fluid if not bank and y >= 8 and y < 10 else 0)
	grid.configure({"__identifier":"Terrain", "__cWid":24, "intGridCsv":ground})
	grid.configure({"__identifier":"Fluids", "__cWid":24, "intGridCsv":liquid})
	tap("wr_inflate")

func fire_across(dir: int) -> void:
	var action := &"wr_left" if dir > 0 else &"wr_right"
	Input.action_press(action)
	tap("wr_shoot")
	Input.action_release(action)
	await wait_frames(18)

func cross_bank(dir: int, fluid: int, wait: int, raised := false, roof := false) -> void:
	var edge := 18.0 if dir > 0 else 6.0
	pool_fixture(edge - 0.76 * dir, fluid, raised, roof)
	await wait_frames(wait)
	var action := &"wr_right" if dir > 0 else &"wr_left"
	var start := hero.position.x
	Input.action_press(action)
	await wait_frames(60)
	Input.action_release(action)
	check(hero.inflated and absf(hero.position.x - start) < 0.001, "仅按移动键不能在液面横移或上岸")
	var wet := hero._water_at_feet() != null
	var expected: float = float(hero.cfg.shrimp.air_tiles) * hero.cfg.puffer.recoil_scale * TILE
	if wet:
		expected *= float(hero.cfg.water.recoil_scale)
	await fire_across(dir)
	var advance := (hero.position.x - start) * dir
	if raised or roof:
		check(advance < 0.25 and hero.inflated, "有高差或头顶空间不足时不能冲过岸沿")
	else:
		check(hero.inflated and hero.is_on_floor() and absf(advance - expected) < 0.1
			and absf(hero.position.y - 8 * TILE) < 0.05, "水平虾炮按原反冲距离登岸 dir=%d wet=%s 实际=%.3f 预期=%.3f" % [dir, wet, advance, expected])
	await wait_frames(36)

func last_frame_bank() -> void:
	for start in [12.0, 15.0]:
		pool_fixture(start, 1, false, false)
		await wait_frames(8)
		await fire_across(1)
		check(not hero.air_shot_ready, "首发耗尽空中反冲")
		var end := hero.position.x
		await fire_across(1)
		if start == 15.0:
			check(hero.is_on_floor() and hero.position.x > 18 * TILE, "上一炮刚贴到齐平岸角，下一炮可水平上岸")
		else:
			check(absf(hero.position.x - end) < 0.05, "池中不能额外获得空中反冲")
		await wait_frames(36)

func cling_after_shot() -> void:
	fixture(Vector2.ZERO)
	var wall := platform(Rect2(0.5, -12, 1, 24), "soft_rough")
	wall.set_meta("cell", Vector2i.ZERO)
	var shots := []
	hero.shot_fired.connect(func(aim, _target, recoil): shots.append([aim, recoil]))
	Input.action_press("wr_right")
	tap("wr_shoot")
	await wait_frames(2)
	Input.action_release("wr_right")
	Input.action_press("wr_cling")
	await wait_frames(12)
	check(hero.last_cling == Vector2.RIGHT and not hero.is_on_floor() and not hero.air_shot_ready,
		"空中射中柔肉侧壁无反冲，吸住后不补炮")
	tap("wr_shoot")
	await wait_frames(2)
	Input.action_release("wr_cling")
	Input.action_press("wr_left")
	await wait_frames(6)
	Input.action_release("wr_left")
	check(shots == [[Vector2.RIGHT, false]], "普通贴墙不能再次触发射击")
	for i in 2:
		tap("wr_inflate")
		await wait_frames(3)
		tap("wr_shoot")
		await wait_frames(3)
		check(hero.inflated == (i == 0) and not hero.air_shot_ready and shots.size() == 1, "空中膨胀收身不补炮")

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await ground()
	await brake()
	await wind_control()
	for dir in [-1, 1]:
		await air_control(dir)
		await wall_toggle(dir, false)
		await wall_toggle(dir, true)
		for fluid in [1, 2]:
			for wait in [8, 9]:
				await cross_bank(dir, fluid, wait)
	await cross_bank(1, 1, 8, true)
	await cross_bank(1, 1, 8, false, true)
	await last_frame_bank()
	await cling_after_shot()
	await glide(10, 0, false)
	await glide(16, 0, true)
	await glide(17, 4, false, false)
	# ANTI_CHEESE: 一直按向对岸也不能省掉这发虾炮。
	await glide(17, 4, false, false, true)
	await glide(17, 4, true)
	await cling(Vector2.RIGHT, Vector2.UP, "wr_up")
	await cling(Vector2.UP, Vector2.RIGHT, "wr_right")
	room.free()
	root.get_node("AudioManager").stop_all()
	# 固定帧率回放会快于音频混音线程，留出真实的回收时间。
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "销毁后孤儿节点回到基线")
	if failures == 0:
		print("PUFFER_GLIDE_OCTO_PASS")
	quit(0 if failures == 0 else 1)
