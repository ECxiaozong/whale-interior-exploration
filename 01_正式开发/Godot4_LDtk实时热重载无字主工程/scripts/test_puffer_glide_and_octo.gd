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

func glide(gap: float, drop: float, boost: bool, expect_landing := true) -> void:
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
	Input.action_release("wr_right")
	check(not hero.is_on_floor() and hero.velocity.y < 0, "本体起跳离地")
	tap("wr_inflate")
	await physics_frame
	check(hero.inflated and hero.velocity.x > 0.95 * float(hero.cfg.movement.walk_speed) * TILE, "松开方向键后保留起跳惯性")
	for frame in 300:
		if boost and not shot_requested and hero.velocity.y >= 0:
			Input.action_press("wr_left")
			tap("wr_shoot")
			Input.action_release("wr_left")
			shot_requested = true
		await physics_frame
		if hero.is_on_floor() or hero.position.y > drop * TILE + 0.1:
			break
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
	print("GLIDE gap=%.0f drop=%.0f shots=%d tiles=%.2f" % [gap, drop, air_shots, distance])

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

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await ground()
	await glide(10, 0, false)
	await glide(16, 0, true)
	await glide(17, 4, false, false)
	await glide(17, 4, true)
	await cling(Vector2.RIGHT, Vector2.UP, "wr_up")
	await cling(Vector2.UP, Vector2.RIGHT, "wr_right")
	room.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "销毁后孤儿节点回到基线")
	if failures == 0:
		print("PUFFER_GLIDE_OCTO_PASS")
	quit(0 if failures == 0 else 1)
