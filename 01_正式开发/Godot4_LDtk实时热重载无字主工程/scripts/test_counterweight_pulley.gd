extends SceneTree

const Pulley := preload("res://scripts/counterweight_pulley_fx.gd")
const Format := preload("res://scripts/world_room_format.gd")

var fixture := Node2D.new()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("COUNTERWEIGHT_FAIL ", msg)

func tick(count: int) -> void:
	for _i in count:
		await physics_frame

func make_solid(at: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	body.add_child(col)
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	fixture.add_child(body)
	return body

func make_actor(at: Vector2, size := Vector2(10, 14)) -> CharacterBody2D:
	var actor := CharacterBody2D.new()
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	col.position = Vector2(0.0, -size.y * 0.5)
	actor.add_child(col)
	actor.position = at
	actor.collision_layer = 16
	actor.collision_mask = 1
	fixture.add_child(actor)
	return actor

func run() -> void:
	root.add_child(fixture)

	# 场景 1：标准左锚右托盘 + 两块并排脆岩支撑 + 下一层限位
	var anchor := Pulley.AnchorNode.new()
	anchor.position = Vector2(80, 96)
	fixture.add_child(anchor)
	anchor.configure("ch1", Vector2(16, 20), 64.0, 32.0)

	var tray := Pulley.TrayNode.new()
	tray.position = Vector2(176, 160)
	fixture.add_child(tray)
	tray.configure("ch1", Vector2(48, 10), true)

	var rock_l := make_solid(Vector2(76, 114), Vector2(8, 16))
	var rock_r := make_solid(Vector2(84, 114), Vector2(8, 16))
	var lower_shelf := make_solid(Vector2(80, 146), Vector2(24, 16))

	var rider := make_actor(Vector2(176, 154))

	var rig := Pulley.new()
	fixture.add_child(rig)
	rig.setup([anchor], [tray], rider, 288.0)

	await tick(4)
	check(is_equal_approx(anchor.travel, 0.0) and is_equal_approx(tray.position.y, 160.0),
		"锚底下有脆岩支撑时应保持静止")

	# 打碎左侧脆岩，右侧仍有支撑，应仍保持静止
	rock_l.queue_free()
	await tick(6)
	check(is_equal_approx(anchor.travel, 0.0), "只打碎一半脆岩时锚仍应被剩余脆岩托住")

	# 角色先站稳在托盘上，模拟向左开虾炮带来的强烈向右水平反冲
	for _i in 6:
		rider.velocity = Vector2(0.0, 60.0)
		rider.move_and_slide()
		await physics_frame
	for _i in 12:
		rider.velocity = Vector2(260.0, 10.0)
		rider.move_and_slide()
		await physics_frame
	check(rider.position.x <= tray.position.x + 24.0 - 4.0 and rider.position.x >= tray.position.x - 24.0 + 4.0,
		"托盘护栏应挡住水平反冲，防止角色从托盘滑落")

	# 打碎最后一块脆岩，锚下沉到下层台阶停稳，托盘 1:1 抬升且载着角色同步上升
	rock_r.queue_free()
	await tick(45)
	check(anchor.travel > 25.0 and anchor.travel < 34.0, "锚应精准落到下层脆岩/台阶停稳（当前=%.2f）" % anchor.travel)
	check(absf((160.0 - tray.position.y) - anchor.travel) < 0.2, "托盘上升高度应与锚下沉距离严格 1:1")
	check(absf(rider.position.y - (tray.position.y - 5.0)) < 2.5, "站在托盘上的角色应随托盘平滑抬升")

	# 继续打碎下层台阶，锚应走完剩余行程并在 max_travel_px 停稳
	lower_shelf.queue_free()
	await tick(45)
	check(absf(anchor.travel - 64.0) < 0.2 and absf(tray.position.y - 96.0) < 0.2,
		"打碎第二层后应继续下沉直至最大行程上限")

	# 角色起跳应能轻松越过护栏离开托盘
	rider.velocity = Vector2(180.0, -180.0)
	for _i in 14:
		rider.velocity.y += 12.0
		rider.move_and_slide()
		await physics_frame
	check(rider.position.x > tray.position.x + 26.0, "正常起跳应能轻松越过托盘护栏离开")

	# 锚顶可踩验证
	var anchor_walker := make_actor(Vector2(anchor.position.x, anchor.position.y - 16.0))
	for _i in 20:
		anchor_walker.velocity = Vector2(0.0, 90.0)
		anchor_walker.move_and_slide()
		await physics_frame
	check(anchor_walker.is_on_floor() and absf(anchor_walker.position.y - (anchor.position.y - 10.0)) < 1.5,
		"配重锚顶面应可正常站立承重")

	# 场景 2：左右互换（锚在右、托盘在左）+ 托盘载人遇天花板安全停住（零压伤）
	var anchor2 := Pulley.AnchorNode.new()
	anchor2.position = Vector2(360, 80)
	fixture.add_child(anchor2)
	anchor2.configure("ch2", Vector2(16, 20), 96.0, 24.0)

	var tray2 := Pulley.TrayNode.new()
	tray2.position = Vector2(280, 140)
	fixture.add_child(tray2)
	tray2.configure("ch2", Vector2(48, 10), true)

	var ceiling := make_solid(Vector2(280, 96), Vector2(64, 16))
	var rider2 := make_actor(Vector2(280, 134))

	var rig2 := Pulley.new()
	fixture.add_child(rig2)
	rig2.setup([anchor2], [tray2], rider2, 288.0)

	await tick(45)
	check(anchor2.travel > 5.0 and anchor2.travel < 25.0, "托盘载人顶近天花板时应提前安全停住")
	check(rider2.position.y - 14.0 >= ceiling.position.y + 8.0 - 1.0, "角色头顶不应穿入天花板或被压扁")

	# 场景 3：锚下落遇下方角色，安全向侧方推开不压伤
	var anchor3 := Pulley.AnchorNode.new()
	anchor3.position = Vector2(460, 80)
	fixture.add_child(anchor3)
	anchor3.configure("ch3", Vector2(16, 20), 64.0, 24.0)
	var under_actor := make_actor(Vector2(462, 118))
	var rig3 := Pulley.new()
	fixture.add_child(rig3)
	rig3.setup([anchor3], [], under_actor, 288.0)
	await tick(40)
	check(absf(under_actor.position.x - 460.0) >= 12.0, "锚下落碰到下方角色时应安全向侧方推开")
	check(absf(anchor3.travel - 64.0) < 0.2, "推开角色后锚应正常落至行程终点")

	# 场景 4：重置功能验证
	rig.reset_all()
	check(is_equal_approx(anchor.travel, 0.0) and is_equal_approx(tray.position.y, 160.0),
		"存档点重置后锚与托盘应完整回到初始位置")

	# 场景 5：数据契约校验
	var valid_anchor := {"iid": "cw_a", "__identifier": "CounterweightAnchor", "px": [80, 96],
		"fieldInstances": [
			{"__identifier": "channel", "__value": "pulley1"},
			{"__identifier": "max_travel_px", "__value": 128.0},
			{"__identifier": "pulley_y", "__value": 0.0}
		]}
	check(Format.valid_entity(valid_anchor), "有效的配重锚数据应通过校验")
	valid_anchor.fieldInstances[1].__value = 600.0
	check(not Format.valid_entity(valid_anchor), "超上限的 max_travel_px 应被拦截")
	valid_anchor.fieldInstances[1].__value = 0.0
	check(not Format.valid_entity(valid_anchor), "非正数 max_travel_px 应被拦截")

	var valid_tray := {"iid": "cw_t", "__identifier": "CounterweightTray", "px": [176, 160],
		"fieldInstances": [
			{"__identifier": "channel", "__value": "pulley1"},
			{"__identifier": "guard_rails", "__value": true}
		]}
	check(Format.valid_entity(valid_tray), "有效的配重托盘数据应通过校验")
	valid_tray.fieldInstances[1].__value = "yes"
	check(not Format.valid_entity(valid_tray), "非布尔 guard_rails 应被拦截")

	fixture.queue_free()
	await create_timer(0.15).timeout
	if failures == 0:
		print("COUNTERWEIGHT_PULLEY_PASS")
	quit(1 if failures else 0)
