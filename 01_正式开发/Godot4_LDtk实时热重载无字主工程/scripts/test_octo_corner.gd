## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 正式世界管道外角与双向内角。用同入口直爬首次吸顶的帧作参照，避开绝对帧号和像素坐标断言。

func result_name() -> String:
	return "OCTO_CORNER"

func route_sections() -> Array[Callable]:
	return [pipe_corner, shrine_corner, crown_corner]

func approach_wall(wall: Vector2) -> void:
	Input.action_release(&"wr_cling")
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	if wall == Vector2.RIGHT:
		game.enter("A4_15", "from_A4_14")
		await ticks(24)
		await walk(7.53, 0, 12)
	else:
		game.enter("A4_08", "from_A4_06")
		await ticks(24)
		await walk(9)
		await walk(13.5, 0, 30, 350)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")

func first_ceiling(wall: Vector2) -> int:
	await approach_wall(wall)
	var climbed := false
	for frame in range(1, 180):
		await physics_frame
		climbed = climbed or hero.last_cling == wall
		if climbed and hero.last_cling == Vector2.UP:
			return frame
	check(false, "直爬未能从侧壁转顶")
	return -1

func turn_early(wall: Vector2, frames: int, overlap := false) -> void:
	await approach_wall(wall)
	await ticks(frames)
	check(hero.last_cling == wall, "换向前仍贴侧壁")
	var start_x: float = hero.position.x
	Input.action_press(&"wr_left" if wall == Vector2.RIGHT else &"wr_right")
	if overlap:
		await ticks(6)
	Input.action_release(&"wr_up")
	await ticks(20)
	check(hero.last_cling == Vector2.UP and (hero.position.x - start_x) * wall.x < -8,
		"转顶后能沿顶面离开墙角")

func pipe_corner() -> void:
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	game.enter("A4_04", "from_A4_03")
	await ticks(96)
	await earn_octopus()
	if failures:
		return
	await walk(16.55)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	# 持续按上，沿右壁上行，经过管顶内角贴左壁下行，再绕过管口外角。
	var faces: Array[Vector2] = []
	var rounded := false
	for frame in 240:
		await physics_frame
		if faces.is_empty() or hero.last_cling != faces.back():
			faces.append(hero.last_cling)
		if faces.size() == 4 and hero.last_cling == Vector2.UP and hero.position.y > 12*16:
			rounded = true
			if hero.position.x < 15.5*16:
				break
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	check(faces == [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.UP]
		and rounded and hero.position.x < 15.5*16, "沿管口外角连续转到岩檐下方")

func shrine_corner() -> void:
	var top := await first_ceiling(Vector2.RIGHT)
	if top < 0:
		return
	# ANTI_CHEESE: 提前三帧仍够不到顶，留在墙上可补按上继续爬。
	await approach_wall(Vector2.RIGHT)
	await ticks(top - 3)
	Input.action_release(&"wr_up")
	Input.action_press(&"wr_left")
	await ticks(20)
	check(hero.last_cling == Vector2.RIGHT, "过早横移不能隔空吸顶")
	Input.action_press(&"wr_up")
	await ticks(12)
	check(hero.last_cling == Vector2.UP, "补按上恢复攀爬")
	# 同一个能提前转顶的位置，向墙按不能上顶，停爬后也不保留容错。
	await approach_wall(Vector2.RIGHT)
	await ticks(top - 2)
	Input.action_release(&"wr_up")
	Input.action_press(&"wr_right")
	await ticks(4)
	check(hero.last_cling == Vector2.RIGHT, "朝墙按仍留在墙面")
	Input.action_release(&"wr_right")
	Input.action_press(&"wr_left")
	await ticks(4)
	check(hero.last_cling == Vector2.RIGHT, "停爬后横移不能借用之前的上爬输入")
	await turn_early(Vector2.RIGHT, top - 6, true)
	await turn_early(Vector2.RIGHT, top - 2)
	Input.action_release(&"wr_left")
	await ticks(6)
	Input.action_release(&"wr_cling")
	await physics_frame
	check(hero.last_cling == Vector2.ZERO, "松手立即离顶")
	await ticks(4)
	Input.action_press(&"wr_cling")
	await ticks(6)
	check(hero.last_cling == Vector2.UP, "松开五帧再按能吸回平顶")
	Input.action_release(&"wr_cling")
	await ticks(6)
	Input.action_press(&"wr_cling")
	await ticks(10)
	check(hero.last_cling == Vector2.ZERO, "松开六帧再按不能借转角容错吸回平顶")
	Input.action_release(&"wr_cling")

func crown_corner() -> void:
	var top := await first_ceiling(Vector2.LEFT)
	if top > 0:
		await turn_early(Vector2.LEFT, top - 2)
	Input.action_release(&"wr_right")
	Input.action_release(&"wr_cling")
