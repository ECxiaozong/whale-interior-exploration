extends RefCounted
## 吸盘沿连续的实体表面行进。normal 指向墙内，tangent 是本帧的世界移动方向。
## 地板也参与转向，但仍由普通行走处理落地、跳跃和推箱。

var normal := Vector2.ZERO
var tangent := Vector2.ZERO
var _held := Vector2.ZERO
var _support := RID()
var on_edge := false

func reset() -> void:
	on_edge = false
	normal = Vector2.ZERO
	tangent = Vector2.ZERO
	_held = Vector2.ZERO
	_support = RID()

func _steer(input: Vector2) -> Vector2:
	if input == Vector2.ZERO:
		_held = Vector2.ZERO
		return Vector2.ZERO
	if input == _held:
		return tangent
	if input == -_held:
		_held = input
		return -tangent
	# 交替按键时先听当前面的切向键，允许先按新键再松旧键。
	var along := input.slide(normal)
	if along != Vector2.ZERO:
		_held = along
		return along
	_held = Vector2.ZERO
	return Vector2.ZERO

func _turn(next: Vector2) -> void:
	# 内角沿前进方向撞上新面，外角则从身后接到新面。
	tangent = -normal * tangent.dot(next)
	normal = next

func _outer_edge(body: CharacterBody2D, rect: Rect2) -> bool:
	# 腹部离开墙沿后，从侧面反查刚才吸住的同一块实体。只容纳一帧行程，
	# 不向前寻找下一堵墙，不能隔缝吸物或沿单向板翻面。
	var half := rect.size * 0.5
	var origin := rect.get_center() + normal * (half.dot(normal.abs()) + 2.0)
	var space := body.get_world_2d().direct_space_state
	for side in [normal.orthogonal(), -normal.orthogonal()]:
		var radius := half.dot(side.abs())
		var ray := PhysicsRayQueryParameters2D.create(origin, origin + side * (radius + 2.0),
			body.collision_mask, [body.get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.rid != _support or hit.normal != -side:
			continue
		if tangent == -side and origin.distance_to(hit.position) >= radius:
			_turn(side)
		return true
	return false

func follow(body: CharacterBody2D, rect: Rect2, faces: Dictionary, input: Vector2, preferred: Vector2, blocked: bool) -> void:
	on_edge = false
	var floor_dir := -body.up_direction
	if normal != Vector2.ZERO:
		tangent = _steer(input)
		if tangent != Vector2.ZERO and faces.has(tangent):
			_turn(tangent)
		elif not faces.has(normal):
			if not blocked and _support.is_valid() and _outer_edge(body, rect):
				on_edge = true
				return
			reset()
		elif tangent == Vector2.ZERO and input == -normal and preferred != normal and faces.has(preferred):
			# 已停在内角，直接按另一面的切向键即可换面。
			normal = preferred
			tangent = _steer(input)
	if normal == Vector2.ZERO:
		normal = preferred
		if faces.has(floor_dir) and body.is_on_floor() and input.y == 0:
			normal = floor_dir
		if normal == Vector2.ZERO:
			return
		tangent = _steer(input)
		if normal == floor_dir and faces.has(tangent):
			_turn(tangent)
	_support = faces[normal].rid if faces.has(normal) else RID()
