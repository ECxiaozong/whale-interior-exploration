extends SceneTree

const Drop := preload("res://scripts/shrimp_drop_platform.gd")
const Format := preload("res://scripts/world_room_format.gd")

var fixture := Node2D.new()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("SHRIMP_DROP_FAIL ", msg)

func tick(count: int) -> void:
	for _i in count:
		await physics_frame

func add_drop(at: Vector2, distance := 64.0) -> Drop:
	var p := Drop.new()
	p.position = at
	fixture.add_child(p)
	p.configure(Vector2(48, 8), distance)
	return p

func make_body(body: PhysicsBody2D, at: Vector2, size: Vector2, layer: int) -> PhysicsBody2D:
	var hitbox := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	hitbox.shape = rect
	body.add_child(hitbox)
	body.position = at
	body.collision_layer = layer
	body.collision_mask = 1
	fixture.add_child(body)
	return body

func ray(from_y: float, to_y: float, x := 0.0) -> Object:
	var query := PhysicsRayQueryParameters2D.create(Vector2(x, from_y), Vector2(x, to_y), 1)
	return fixture.get_world_2d().direct_space_state.intersect_ray(query).get("collider")

func run() -> void:
	root.add_child(fixture)
	var p := add_drop(Vector2(64, 40))
	var restored := add_drop(Vector2(160, 40))
	var blocked := add_drop(Vector2(256, 40), 128.0)
	var occupied := add_drop(Vector2(364, 40))
	var terrain := make_body(StaticBody2D.new(), Vector2(256, 104), Vector2(64, 16), 1)
	var player := make_body(CharacterBody2D.new(), Vector2(364, 104), Vector2(10, 14), 16)
	await tick(4)
	check(not p.has_released() and is_equal_approx(p.position.y, 40.0) and ray(25, 50, 64) == null,
		"未射击时吊台不移动，不是隐藏踏脚台")
	p.trigger()
	restored.restore_released()
	blocked.trigger()
	occupied.trigger()
	await tick(7)
	check(p.position.y > 40.0 and p.position.y < 104.0 and not p.is_landed(),
		"先看见下落，不是一帧瞬移或隐形碰撞")
	check(restored.is_landed() and is_equal_approx(restored.position.y, 104.0),
		"返回房间时已经释放的平台应直接恢复在落点")
	await tick(50)
	check(p.is_landed() and ray(85, 110, 64) == p and is_equal_approx(p.position.y, 104.0),
		"落点有真实碰撞，可站立")
	check(blocked.position.y < terrain.position.y - 8.0 and blocked.is_landed(),
		"遇到地形即停，不穿墙")
	check(not occupied.is_landed() and occupied.collision_layer == 0,
		"落点被小河马占据时不夹住、不掉血")
	player.queue_free()
	await tick(4)
	check(occupied.is_landed() and ray(85, 110, 364) == occupied,
		"角色离开后立即可站，不会永久卡死")
	p.trigger()
	await tick(4)
	check(is_equal_approx(p.position.y, 104.0), "二次开枪不可再掉一次")
	var actor := make_body(CharacterBody2D.new(), Vector2(64, 78), Vector2(10, 14), 16) as CharacterBody2D
	for _i in 30:
		await physics_frame
		actor.velocity = Vector2(0.0, 85.0)
		actor.move_and_slide()
	check(actor.is_on_floor() and absf(actor.position.y - 93.0) < 1.0,
		"角色由上方落下，由吊台顶部承重")

	var data := {"iid":"1", "__identifier":"ShrimpDropPlatform", "px":[0,0],
		"fieldInstances":[{"__identifier":"channel", "__value":"pod"},
			{"__identifier":"drop_px", "__value":64}]}
	check(Format.valid_entity(data), "有效的吊台字段应正常加载")
	data.fieldInstances[1].__value = 385
	check(not Format.valid_entity(data), "阻止超出吊台行程范围的 Tiled 数据")
	data.fieldInstances[1].__value = 0
	check(not Format.valid_entity(data), "阻止没有落差的 Tiled 数据")
	var switch := {"iid":"2", "__identifier":"ToggleSwitch", "px":[0,0],
		"fieldInstances":[{"__identifier":"channel", "__value":"pod"},
			{"__identifier":"shot_only", "__value":true}]}
	check(Format.valid_entity(switch), "可载入仅射击开关")
	switch.fieldInstances.append({"__identifier":"lever_mode", "__value":"unlock"})
	check(not Format.valid_entity(switch), "实体拉杆不可以混用仅射击触发")
	switch.fieldInstances.pop_back()
	switch.fieldInstances[1].__value = "true"
	check(not Format.valid_entity(switch), "shot_only 不是字符串属性")
	if failures == 0:
		print("SHRIMP_DROP_PLATFORM_PASS")
	quit(1 if failures else 0)
