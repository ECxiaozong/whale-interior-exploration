extends "res://scripts/test_puffer_glide_and_octo.gd"
## 使用真实碰撞体和按键，分别绕实体的外沿和房间的内沿。起点以外不改坐标。

func solid(rect: Rect2, surface := "soft_rough") -> void:
	var body := platform(rect, surface)
	body.set_meta("cell", Vector2i(rect.position))
	body.set_meta("bounds", Rect2(rect.position * TILE, rect.size * TILE))

func release() -> void:
	for action in [&"wr_cling", &"wr_up", &"wr_down", &"wr_left", &"wr_right"]:
		Input.action_release(action)

func circuit(outside: bool, inverted: bool) -> void:
	fixture(Vector2(-0.4, 0))
	if inverted:
		hero.set_gravity_sign(-1.0)
	var block := Rect2(0, -2, 4, 4)
	if outside:
		solid(block)
	else:
		solid(Rect2(0, -4, 1, 8))
		solid(Rect2(-7, -4, 7, 1))
		solid(Rect2(-7, 3, 7, 1))
		solid(Rect2(-7, -3, 1, 6))
	Input.action_press("wr_cling")
	Input.action_press("wr_up")
	var path: Array[Vector2] = []
	var stopped := 0
	var worst := 0
	var detached := 0
	var through := false
	for frame in 350:
		var start := hero.position
		await physics_frame
		if frame < 2:
			continue
		var face := hero.last_cling
		if face == Vector2.ZERO and hero.is_on_floor():
			face = -hero.up_direction
		if face == Vector2.ZERO:
			detached += 1
		if path.is_empty() or path.back() != face:
			path.append(face)
		stopped = stopped + 1 if start.distance_to(hero.position) < 0.3 else 0
		worst = maxi(worst, stopped)
		if outside:
			through = through or hero.body_rect().grow(-0.1).intersects(Rect2(block.position * TILE, block.size * TILE))
		if path.size() >= 5 and face == Vector2.RIGHT and absf(hero._center().y) < 5.0:
			break
	release()
	var second := Vector2.DOWN if outside else Vector2.UP
	var tag := "外沿" if outside else "内沿"
	print(tag, " inverted=", inverted, " faces=", path, " stopped=", worst, " detached=", detached)
	check(path == [Vector2.RIGHT, second, Vector2.LEFT, -second, Vector2.RIGHT], tag + "按住上完整绕行")
	check(not through and detached == 0 and worst < 2, tag + "不穿墙、不掉落、不停顿")

func controls() -> void:
	fixture(Vector2(-0.4, 0))
	solid(Rect2(0, -4, 1, 6))
	solid(Rect2(-6, -4, 6, 1))
	Input.action_press("wr_cling")
	Input.action_press("wr_up")
	await wait_frames(50)
	check(hero.last_cling == Vector2.UP and hero.position.x < -16, "按上自动转顶")
	Input.action_release("wr_up")
	Input.action_press("wr_left")
	var start := hero.position
	await wait_frames(8)
	check(hero.position.x < start.x - 8, "转顶后可换成左键")
	Input.action_release("wr_left")
	start = hero.position
	await wait_frames(20)
	check(hero.position.distance_to(start) < 0.1 and hero.last_cling == Vector2.UP, "松方向原地悬停")
	Input.action_press("wr_right")
	await wait_frames(40)
	check(hero.last_cling == Vector2.RIGHT and hero.position.y > start.y + 8, "反向沿内角下墙")
	release()
	await wait_frames(1)
	check(hero.last_cling == Vector2.ZERO, "松吸附立即脱离")

func barrier(surface: String) -> void:
	fixture(Vector2(-0.4, 0))
	solid(Rect2(0, -2, 1, 4))
	solid(Rect2(0, -3, 1, 1), surface)
	solid(Rect2(0, -8, 1, 5))
	Input.action_press("wr_cling")
	Input.action_press("wr_up")
	var highest := 0.0
	var slipped := false
	for frame in 90:
		await physics_frame
		highest = minf(highest, hero._center().y)
		slipped = slipped or (hero.last_cling == Vector2.ZERO and hero.slip_contact)
	# ANTI_CHEESE: 不能用上一块粗墙的外沿容错跨过一整格光滑面。
	check(slipped and highest > -3 * TILE, "不能绕过" + surface)
	release()

func run() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await controls()
	await barrier("hard_smooth")
	await barrier("soft_smooth")
	for outside in [true, false]:
		for inverted in [false, true]:
			await circuit(outside, inverted)
	room.free()
	root.get_node("AudioManager").stop_all()
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == before, "销毁后孤儿节点回到基线")
	if not failures:
		print("OCTO_CONTOUR_PASS")
	quit(1 if failures else 0)
