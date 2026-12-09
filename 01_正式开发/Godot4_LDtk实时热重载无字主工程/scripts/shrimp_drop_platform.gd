extends AnimatableBody2D
## Suspended single-use ledge. While falling it is scenery, not a crusher;
## after settling its top becomes a one-way, load-bearing surface.

const MAX_DROP_PX := 384.0
const FALL_ACCEL := 720.0
const MAX_FALL_SPEED := 340.0
const SOLID_MASK := 1
const ACTOR_OR_SOLID_MASK := 17

var _size := Vector2(48, 8)
var _distance := 64.0
var _origin := Vector2.ZERO
var _landing := Vector2.ZERO
var _clearance_shape := RectangleShape2D.new()
var _speed := 0.0
var _released := false
var _restore := false
var _target_ready := false
var _landed := false

func configure(slab_size: Vector2, drop_px: float) -> void:
	_size = slab_size
	_distance = clampf(drop_px, 1.0, MAX_DROP_PX)
	_origin = position
	_landing = position
	collision_layer = 0
	collision_mask = 0
	sync_to_physics = false
	set_meta("surface", "hard_rough")
	var col := CollisionShape2D.new()
	var top := RectangleShape2D.new()
	top.size = Vector2(_size.x, minf(4.0, _size.y))
	col.shape = top
	col.position.y = -(_size.y - top.size.y) * 0.5
	col.one_way_collision = true
	add_child(col)
	_clearance_shape.size = (_size - Vector2.ONE).max(Vector2.ONE)
	set_physics_process(false)
	queue_redraw()

func has_released() -> bool:
	return _released

func is_landed() -> bool:
	return _landed

func trigger() -> void:
	if _released:
		return
	_released = true
	set_physics_process(true)
	queue_redraw()

func restore_released() -> void:
	if _released:
		return
	_restore = true
	trigger()

func _physics_process(dt: float) -> void:
	if not _target_ready:
		# A badly authored descent still must not phase into thick terrain.
		var query := _shape_query(SOLID_MASK)
		query.motion = Vector2.DOWN * _distance
		var cast := get_world_2d().direct_space_state.cast_motion(query)
		var distance := _distance * cast[0] if not cast.is_empty() else _distance
		_landing = _origin + Vector2.DOWN * distance
		_target_ready = true
	if _restore:
		position = _landing
		_restore = false
	else:
		_speed = minf(_speed + FALL_ACCEL * dt, MAX_FALL_SPEED)
		position.y = move_toward(position.y, _landing.y, _speed * dt)
	if not is_equal_approx(position.y, _landing.y):
		return
	# A shot while standing in the landing space cannot crush or clip the player.
	var overlap := _shape_query(ACTOR_OR_SOLID_MASK)
	if not get_world_2d().direct_space_state.intersect_shape(overlap, 1).is_empty():
		return
	_landed = true
	collision_layer = SOLID_MASK
	add_to_group("safe_floor")
	set_physics_process(false)
	queue_redraw()

func _shape_query(mask: int) -> PhysicsShapeQueryParameters2D:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _clearance_shape
	query.transform = global_transform
	query.collision_mask = mask
	query.exclude = [get_rid()]
	return query

func _draw() -> void:
	var slab := Rect2(-_size * 0.5, _size)
	if not _released:
		for side in [-1, 1]:
			var x := roundf(_size.x * 0.32 * side)
			draw_rect(Rect2(x - 1.0, slab.position.y - 10.0, 3.0, 11.0), Color("#182833"))
			for y in 4:
				draw_rect(Rect2(x, slab.position.y - 9.0 + y * 2.0, 1.0 + y % 2, 1.0), Color("#a58968"))
	draw_rect(slab, Color("#263844"))
	draw_rect(Rect2(slab.position + Vector2.ONE, Vector2(maxf(0.0, _size.x - 2.0), maxf(0.0, _size.y - 2.0))), Color("#567183"))
	draw_rect(Rect2(slab.position, Vector2(_size.x, 1.0)), Color("#c7d4c5") if _landed else Color("#8ba9ab"))
	for x in range(6, floori(_size.x) - 3, 8):
		draw_rect(Rect2(slab.position + Vector2(x, 3.0), Vector2(2.0, 1.0)), Color("#354b58"))
