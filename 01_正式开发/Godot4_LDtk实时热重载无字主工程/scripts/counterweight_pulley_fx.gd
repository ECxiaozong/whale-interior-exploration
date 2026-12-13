extends Node2D
## 配重沉锚滑轮系统：重锚架在脆岩上，底边脆岩全碎后受重力沉降，
## 通过顶部双滑轮与铁链 1:1 拉升配套护栏托盘。锚顶可踩、托盘为单向踏台且带护栏防虾炮水平反冲、全程零压伤。

const SOLID_MASK := 1
const FALL_ACCEL := 540.0
const MAX_FALL_SPEED := 210.0
const MAX_TRAVEL_LIMIT := 512.0
const RAIL_INSET_PX := 4.0
const RAIL_HEIGHT_PX := 7.0
const WEIGH_SINK_SPEED := 95.0
const WEIGH_RETURN_SPEED := 115.0
const PARTIAL_DIP_PX := 7.0
const PixelFX := preload("res://scripts/pixel_fx.gd")

class AnchorNode extends AnimatableBody2D:
	var channel := "pulley1"
	var anchor_size := Vector2(16, 21)
	var max_travel_px := 128.0
	var pulley_y := 0.0
	var origin_pos := Vector2.ZERO
	var travel := 0.0

	func configure(ch: String, body_size: Vector2, max_travel: float, wheel_y: float) -> void:
		channel = ch
		anchor_size = body_size
		max_travel_px = clampf(max_travel, 1.0, MAX_TRAVEL_LIMIT)
		pulley_y = maxf(0.0, wheel_y)
		origin_pos = position
		travel = 0.0
		collision_layer = SOLID_MASK
		collision_mask = 0
		sync_to_physics = false
		z_index = 2
		set_meta("surface", "hard_rough")
		add_to_group("safe_floor")
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = anchor_size
		col.shape = rect
		add_child(col)

	func apply_travel(value: float) -> void:
		travel = clampf(value, 0.0, max_travel_px)
		position = Vector2(origin_pos.x, origin_pos.y + travel)

	func apply_signed_travel(value: float) -> void:
		travel = clampf(value, -max_travel_px, max_travel_px)
		position = Vector2(origin_pos.x, origin_pos.y + travel)

	func apply_lift(lift: float) -> void:
		apply_signed_travel(-maxf(0.0, lift))

	func reset_to_origin() -> void:
		apply_travel(0.0)


class TrayNode extends AnimatableBody2D:
	var channel := "pulley1"
	var tray_size := Vector2(48, 10)
	var guard_rails := true
	var required_weight := 0
	var origin_pos := Vector2.ZERO
	var travel := 0.0

	func configure(ch: String, body_size: Vector2, with_rails: bool, req_weight := 0) -> void:
		channel = ch
		tray_size = Vector2(maxf(24.0, body_size.x), maxf(8.0, body_size.y))
		guard_rails = with_rails
		required_weight = maxi(0, req_weight)
		origin_pos = position
		travel = 0.0
		collision_layer = SOLID_MASK
		collision_mask = 0
		sync_to_physics = false
		z_index = 2
		set_meta("surface", "hard_rough")
		add_to_group("safe_floor")
		var col := CollisionShape2D.new()
		var top := RectangleShape2D.new()
		top.size = Vector2(tray_size.x, minf(5.0, tray_size.y))
		col.shape = top
		col.position.y = -(tray_size.y - top.size.y) * 0.5
		col.one_way_collision = true
		col.one_way_collision_margin = 4.0
		add_child(col)
		queue_redraw()

	func apply_travel(value: float) -> void:
		travel = maxf(0.0, value)
		position = Vector2(origin_pos.x, origin_pos.y - travel)

	func apply_signed_travel(value: float) -> void:
		travel = value
		position = Vector2(origin_pos.x, origin_pos.y - travel)

	func apply_sink(sink: float) -> void:
		apply_signed_travel(-maxf(0.0, sink))

	func reset_to_origin() -> void:
		apply_travel(0.0)

	func _draw() -> void:
		var w := roundf(tray_size.x)
		var h := roundf(tray_size.y)
		var left := -floorf(w * 0.5)
		var top := -floorf(h * 0.5)
		# 深海锻铁机关底盘
		draw_rect(Rect2(left, top, w, h), Color("#142029"))
		draw_rect(Rect2(left + 1.0, top + 1.0, w - 2.0, h - 2.0), Color("#2c4150"))
		draw_rect(Rect2(left + 2.0, top + 2.0, w - 4.0, maxf(2.0, h - 5.0)), Color("#435f72"))
		# 顶部单向踏面青白高光 + 古铜防滑齿纹
		draw_rect(Rect2(left + 1.0, top, w - 2.0, 1.0), Color("#c6dad4"))
		for x in range(int(left) + 5, int(left + w) - 5, 6):
			draw_rect(Rect2(float(x), top + 1.0, 3.0, 2.0), Color("#b48f60"))
			draw_rect(Rect2(float(x) + 3.0, top + 1.0, 1.0, 2.0), Color("#1a2933"))
		# 底盘下沿铆钉与中央机械加强肋
		for x in range(int(left) + 4, int(left + w) - 3, 8):
			draw_rect(Rect2(float(x), top + h - 3.0, 2.0, 1.0), Color("#859faa"))
		var mid_x := roundf(left + w * 0.5)
		draw_rect(Rect2(mid_x - 3.0, top + h, 6.0, 2.0), Color("#142029"))
		draw_rect(Rect2(mid_x - 2.0, top + h, 4.0, 1.0), Color("#7d6448"))
		# 左右吊耳
		for side in [-1, 1]:
			var ear_x := left + 2.0 if side < 0 else left + w - 5.0
			draw_rect(Rect2(ear_x, top - 2.0, 3.0, 2.0), Color("#142029"))
			draw_rect(Rect2(ear_x + 1.0, top - 2.0, 1.0, 2.0), Color("#c9a574"))
		# 左右像素铁艺护栏（挡虾炮水平反冲）
		if guard_rails:
			for side in [-1, 1]:
				var post_x := left + 1.0 if side < 0 else left + w - 4.0
				var rail_top := top - RAIL_HEIGHT_PX
				# 外描边 + 铸铁主柱
				draw_rect(Rect2(post_x - 1.0, rail_top, 5.0, RAIL_HEIGHT_PX), Color("#142029"))
				draw_rect(Rect2(post_x, rail_top + 1.0, 3.0, RAIL_HEIGHT_PX - 1.0), Color("#3c5566"))
				# 顶部古铜圆头铆帽与中段加强挡片
				draw_rect(Rect2(post_x, rail_top, 3.0, 2.0), Color("#c8a272"))
				draw_rect(Rect2(post_x + 1.0, rail_top, 1.0, 1.0), Color("#efe0ba"))
				var inner_x := post_x + 3.0 if side < 0 else post_x - 2.0
				draw_rect(Rect2(inner_x, rail_top + 2.0, 2.0, 2.0), Color("#142029"))
				draw_rect(Rect2(inner_x, rail_top + 3.0, 2.0, 1.0), Color("#9d7b52"))


var _pairs: Array[Dictionary] = []
var _actors: Array[CharacterBody2D] = []
var _room_height := 288.0

func setup(anchors: Array, trays: Array, actor: CharacterBody2D = null, room_height := 288.0) -> void:
	_pairs.clear()
	_actors.clear()
	if actor != null:
		_actors.append(actor)
	_room_height = room_height
	z_index = -1
	var tray_by_channel := {}
	for t in trays:
		if t is TrayNode:
			if not tray_by_channel.has(t.channel):
				tray_by_channel[t.channel] = []
			tray_by_channel[t.channel].append(t)
	for a in anchors:
		if not (a is AnchorNode):
			continue
		var anchor_node := a as AnchorNode
		var matched: Array = tray_by_channel.get(anchor_node.channel, [])
		var tray: TrayNode = matched.pop_front() if not matched.is_empty() else null
		var wheel_y: float = anchor_node.pulley_y
		if wheel_y <= 0.0:
			var anchor_top: float = anchor_node.origin_pos.y - anchor_node.anchor_size.y * 0.5
			if tray != null and tray.required_weight > 0:
				var anchor_peak: float = anchor_top - anchor_node.max_travel_px
				var tray_top: float = tray.origin_pos.y - tray.tray_size.y * 0.5
				wheel_y = clampf(minf(anchor_peak, tray_top) - 20.0, 14.0, maxf(14.0, anchor_peak - 12.0))
			else:
				var tray_peak: float = (tray.origin_pos.y - anchor_node.max_travel_px - tray.tray_size.y * 0.5) if tray != null else anchor_top
				wheel_y = clampf(minf(anchor_top, tray_peak) - 20.0, 14.0, maxf(14.0, anchor_top - 12.0))
		_pairs.append({
			"anchor": anchor_node,
			"tray": tray,
			"wheel_y": wheel_y,
			"speed": 0.0,
			"falling": false,
			"guarded_actors": {},
			"last_weight": 0,
			"ever_dropped": false,
		})
	queue_redraw()

func add_actor(actor: CharacterBody2D) -> void:
	if actor != null and actor not in _actors:
		_actors.append(actor)

func set_anchor_travel(anchor: AnchorNode, value: float) -> void:
	for pair in _pairs:
		if pair.anchor == anchor:
			if pair.tray != null and (pair.tray as TrayNode).required_weight > 0:
				var lift := maxf(0.0, -value)
				anchor.apply_lift(lift)
				(pair.tray as TrayNode).apply_sink(lift)
			else:
				anchor.apply_travel(value)
				if pair.tray != null:
					(pair.tray as TrayNode).apply_travel(anchor.travel)
			pair.speed = 0.0
			pair.falling = false
			queue_redraw()
			return

func reset_all() -> void:
	for pair in _pairs:
		(pair.anchor as AnchorNode).reset_to_origin()
		if pair.tray != null:
			(pair.tray as TrayNode).reset_to_origin()
		pair.speed = 0.0
		pair.falling = false
		pair.guarded_actors.clear()
	queue_redraw()

func anchor_support_cells(tile_size := 16) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var seen := {}
	for pair in _pairs:
		var a: AnchorNode = pair.anchor
		var left_x := a.origin_pos.x - a.anchor_size.x * 0.5 + 1.0
		var right_x := a.origin_pos.x + a.anchor_size.x * 0.5 - 1.0
		var start_y := a.origin_pos.y + a.anchor_size.y * 0.5
		var end_y := start_y + a.max_travel_px + float(tile_size)
		var c0 := int(floor(left_x / float(tile_size)))
		var c1 := int(floor(right_x / float(tile_size)))
		var r0 := int(floor(start_y / float(tile_size)))
		var r1 := int(floor(end_y / float(tile_size)))
		for cy in range(r0, r1 + 1):
			for cx in range(c0, c1 + 1):
				var cell := Vector2i(cx, cy)
				if not seen.has(cell):
					seen[cell] = true
					cells.append(cell)
	return cells

func _physics_process(dt: float) -> void:
	var moved_any := false
	for pair in _pairs:
		var anchor: AnchorNode = pair.anchor
		var tray: TrayNode = pair.tray
		if not is_instance_valid(anchor):
			continue
		if tray != null and is_instance_valid(tray):
			_enforce_guard_rails(pair, tray)
			if tray.required_weight > 0:
				if _step_weighing_pair(pair, anchor, tray, dt):
					moved_any = true
				continue
		var remaining := anchor.max_travel_px - anchor.travel
		if remaining <= 0.05 or _anchor_supported(anchor, tray):
			if pair.falling and pair.speed > 45.0:
				_on_anchor_landed(anchor)
			pair.speed = 0.0
			pair.falling = false
			continue
		var next_speed := minf(float(pair.speed) + FALL_ACCEL * dt, MAX_FALL_SPEED)
		var step := minf(next_speed * dt, remaining)
		# 截断：锚底遇到下层障碍（下一层脆岩或实墙）
		step = minf(step, _cast_clear(anchor, anchor.anchor_size - Vector2(2.0, 0.5), Vector2.DOWN, step, anchor, tray))
		# 截断：托盘顶遇到天花板
		if tray != null and is_instance_valid(tray):
			step = minf(step, _cast_clear(tray, Vector2(tray.tray_size.x - 2.0, tray.tray_size.y), Vector2.UP, step, anchor, tray))
		# 找出当前站在托盘或锚顶的参与者，同时检查托盘载人顶天花板安全停住
		var tray_riders: Array[CharacterBody2D] = []
		var anchor_riders: Array[CharacterBody2D] = []
		for actor in _actors:
			if not is_instance_valid(actor):
				continue
			if tray != null and is_instance_valid(tray) and _is_standing_on(actor, tray.global_position, tray.tray_size):
				tray_riders.append(actor)
				var a_rect := _actor_rect(actor)
				step = minf(step, _cast_actor_up_clear(actor, a_rect, step, anchor, tray))
			elif _is_standing_on(actor, anchor.global_position, anchor.anchor_size):
				anchor_riders.append(actor)
			else:
				step = _avoid_crushing_under_anchor(actor, anchor, tray, step)
		if step <= 0.001:
			if pair.falling and pair.speed > 45.0:
				_on_anchor_landed(anchor)
			pair.speed = 0.0
			pair.falling = false
			continue
		pair.speed = next_speed
		pair.falling = true
		anchor.apply_travel(anchor.travel + step)
		if tray != null and is_instance_valid(tray):
			tray.apply_travel(anchor.travel)
		for rider in tray_riders:
			rider.global_position.y -= step
		for rider in anchor_riders:
			rider.global_position.y += step
		if tray != null and is_instance_valid(tray):
			_enforce_guard_rails(pair, tray)
		moved_any = true
	if moved_any:
		queue_redraw()

func _step_weighing_pair(pair: Dictionary, anchor: AnchorNode, tray: TrayNode, dt: float) -> bool:
	var tray_riders: Array[CharacterBody2D] = []
	var anchor_riders: Array[CharacterBody2D] = []
	for actor in _actors:
		if not is_instance_valid(actor) or not actor.visible:
			continue
		if _is_standing_on(actor, tray.global_position, tray.tray_size):
			# 箱底还搭在岸上时，不能随盘下沉再被岸沿顶回。
			if actor.is_in_group("bone_box"):
				var box := _actor_rect(actor)
				var edge := absf(box.get_center().x - tray.global_position.x) + box.size.x * 0.5
				if edge > tray.tray_size.x * 0.5 and box.size.x <= tray.tray_size.x:
					var support := actor.move_and_collide(Vector2.DOWN, true, 0.001)
					if support != null and support.get_collider() != tray:
						continue
			tray_riders.append(actor)
		elif _is_standing_on(actor, anchor.global_position, anchor.anchor_size):
			anchor_riders.append(actor)
	var weight := tray_riders.size()
	if anchor.travel > 0.5:
		pair.ever_dropped = true
	var cur := anchor.travel
	var ever_dropped := bool(pair.get("ever_dropped", false))
	# 1. 重量达到要求：托盘下沉、把锚拉起（若锚曾下落则拉回原位 0，否则从原位向上拉起 -max_travel_px）
	if weight >= tray.required_weight:
		var target := 0.0 if ever_dropped else -anchor.max_travel_px
		return _move_pair_travel(pair, anchor, tray, cur, target, WEIGH_SINK_SPEED, dt, tray_riders, anchor_riders, weight)
	# 2. 重量不足（0 <= weight < required_weight）：
	#    锚比托盘重：若锚底下方存在明显落差（如打碎脆岩），即使托盘上有 1 个箱子也照常重力下沉并托起托盘！
	var clear_below := _cast_clear(anchor, anchor.anchor_size - Vector2(2.0, 0.5), Vector2.DOWN, PARTIAL_DIP_PX + 6.0, anchor, tray)
	if (ever_dropped or clear_below > PARTIAL_DIP_PX + 3.0) and not _anchor_supported(anchor, tray) and cur < anchor.max_travel_px - 0.05:
		return _fall_anchor_step(pair, anchor, tray, dt, tray_riders, anchor_riders)
	#    否则若锚从未下落（稳坐底面），按重量做微沉提示或回位
	if not ever_dropped:
		var target := -minf(PARTIAL_DIP_PX, anchor.max_travel_px * 0.25) if weight > 0 else 0.0
		if absf(target - cur) > 0.05:
			var spd := WEIGH_SINK_SPEED if target < cur else WEIGH_RETURN_SPEED
			return _move_pair_travel(pair, anchor, tray, cur, target, spd, dt, tray_riders, anchor_riders, weight)
		pair.last_weight = weight
		return false
	# 3. 锚曾下沉过（双向模式）且当前已落地：有部分重量时微沉提示，否则停稳
	if weight > 0:
		var dip_target := maxf(0.0, anchor.max_travel_px - PARTIAL_DIP_PX)
		if cur > dip_target + 0.05:
			return _move_pair_travel(pair, anchor, tray, cur, dip_target, WEIGH_SINK_SPEED, dt, tray_riders, anchor_riders, weight)
		pair.last_weight = weight
		return false
	pair.speed = 0.0
	pair.falling = false
	pair.last_weight = weight
	return false

func _move_pair_travel(pair: Dictionary, anchor: AnchorNode, tray: TrayNode, cur: float, target: float, speed: float, dt: float, tray_riders: Array[CharacterBody2D], anchor_riders: Array[CharacterBody2D], weight: int) -> bool:
	var diff := target - cur
	if absf(diff) <= 0.05:
		pair.last_weight = weight
		return false
	pair.speed = 0.0
	pair.falling = false
	if diff < 0.0:
		# travel 减小：托盘下沉、锚上升
		var step := minf(speed * dt, -diff)
		step = minf(step, _cast_clear(tray, Vector2(tray.tray_size.x - 2.0, tray.tray_size.y), Vector2.DOWN, step, anchor, tray))
		step = minf(step, _cast_clear(anchor, anchor.anchor_size - Vector2(2.0, 0.5), Vector2.UP, step, anchor, tray))
		for rider in anchor_riders:
			step = minf(step, _cast_actor_up_clear(rider, _actor_rect(rider), step, anchor, tray))
		if step <= 0.001:
			return false
		var next_t := cur - step
		anchor.apply_signed_travel(next_t)
		tray.apply_signed_travel(next_t)
		for rider in tray_riders:
			rider.global_position.y += step
		for rider in anchor_riders:
			rider.global_position.y -= step
	else:
		# travel 增大：托盘上升、锚下沉
		var step := minf(speed * dt, diff)
		step = minf(step, _cast_clear(tray, Vector2(tray.tray_size.x - 2.0, tray.tray_size.y), Vector2.UP, step, anchor, tray))
		step = minf(step, _cast_clear(anchor, anchor.anchor_size - Vector2(2.0, 0.5), Vector2.DOWN, step, anchor, tray))
		for rider in tray_riders:
			step = minf(step, _cast_actor_up_clear(rider, _actor_rect(rider), step, anchor, tray))
		for actor in _actors:
			if is_instance_valid(actor) and actor.visible and actor not in anchor_riders:
				step = _avoid_crushing_under_anchor(actor, anchor, tray, step)
		if step <= 0.001:
			return false
		var next_t := cur + step
		anchor.apply_signed_travel(next_t)
		tray.apply_signed_travel(next_t)
		for rider in tray_riders:
			rider.global_position.y -= step
		for rider in anchor_riders:
			rider.global_position.y += step
	pair.last_weight = weight
	return true

func _fall_anchor_step(pair: Dictionary, anchor: AnchorNode, tray: TrayNode, dt: float, tray_riders: Array[CharacterBody2D], anchor_riders: Array[CharacterBody2D]) -> bool:
	var remaining := anchor.max_travel_px - anchor.travel
	if remaining <= 0.05 or _anchor_supported(anchor, tray):
		if pair.falling and pair.speed > 45.0:
			_on_anchor_landed(anchor)
		pair.speed = 0.0
		pair.falling = false
		return false
	var next_speed := minf(float(pair.speed) + FALL_ACCEL * dt, MAX_FALL_SPEED)
	var step := minf(next_speed * dt, remaining)
	step = minf(step, _cast_clear(anchor, anchor.anchor_size - Vector2(2.0, 0.5), Vector2.DOWN, step, anchor, tray))
	step = minf(step, _cast_clear(tray, Vector2(tray.tray_size.x - 2.0, tray.tray_size.y), Vector2.UP, step, anchor, tray))
	for rider in tray_riders:
		step = minf(step, _cast_actor_up_clear(rider, _actor_rect(rider), step, anchor, tray))
	for actor in _actors:
		if is_instance_valid(actor) and actor.visible and actor not in anchor_riders:
			step = _avoid_crushing_under_anchor(actor, anchor, tray, step)
	if step <= 0.001:
		if pair.falling and pair.speed > 45.0:
			_on_anchor_landed(anchor)
		pair.speed = 0.0
		pair.falling = false
		return false
	pair.speed = next_speed
	pair.falling = true
	pair.ever_dropped = true
	var next_t := anchor.travel + step
	anchor.apply_signed_travel(next_t)
	tray.apply_signed_travel(next_t)
	for rider in tray_riders:
		rider.global_position.y -= step
	for rider in anchor_riders:
		rider.global_position.y += step
	return true

func _actor_rect(actor: CharacterBody2D) -> Rect2:
	if actor.has_method("bounds"):
		return actor.bounds()
	var size := Vector2(10.0, 14.0)
	var offset := Vector2.ZERO
	for child in actor.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			size = (child.shape as RectangleShape2D).size
			offset = child.position
			break
	var center := actor.global_position + offset
	return Rect2(center - size * 0.5, size)

func _is_standing_on(actor: CharacterBody2D, body_pos: Vector2, body_size: Vector2) -> bool:
	if actor.velocity.y < -8.0:
		return false
	var rect := _actor_rect(actor)
	var feet_y := rect.end.y
	var top_y := body_pos.y - body_size.y * 0.5
	if absf(feet_y - top_y) > 3.5:
		return false
	var half_w := body_size.x * 0.5
	return rect.end.x > body_pos.x - half_w + 1.0 and rect.position.x < body_pos.x + half_w - 1.0

func _enforce_guard_rails(pair: Dictionary, tray: TrayNode) -> void:
	if not tray.guard_rails:
		pair.guarded_actors.clear()
		return
	var tray_top := tray.global_position.y - tray.tray_size.y * 0.5
	var inner_left := tray.global_position.x - tray.tray_size.x * 0.5 + RAIL_INSET_PX
	var inner_right := tray.global_position.x + tray.tray_size.x * 0.5 - RAIL_INSET_PX
	for actor in _actors:
		if not is_instance_valid(actor):
			continue
		var aid := actor.get_instance_id()
		var rect := _actor_rect(actor)
		var feet_y := rect.end.y
		var half_w := rect.size.x * 0.5
		var center_x := rect.get_center().x
		var min_x := inner_left + half_w
		var max_x := inner_right - half_w
		if min_x >= max_x:
			continue
		# 向上起跳时立即放行，允许轻松越过护栏
		var jumping_up := actor.velocity.y < -12.0
		var at_deck_height := feet_y >= tray_top - 4.5 and feet_y <= tray_top + 4.0
		if jumping_up or not at_deck_height:
			pair.guarded_actors.erase(aid)
			continue
		var inside_deck := center_x >= min_x - 2.0 and center_x <= max_x + 2.0
		if inside_deck:
			pair.guarded_actors[aid] = true
		if pair.guarded_actors.get(aid, false):
			if center_x < min_x:
				actor.global_position.x += min_x - center_x
				if actor.velocity.x < 0.0:
					actor.velocity.x = 0.0
			elif center_x > max_x:
				actor.global_position.x += max_x - center_x
				if actor.velocity.x > 0.0:
					actor.velocity.x = 0.0

func _exclude_rids(anchor: AnchorNode, tray: TrayNode) -> Array[RID]:
	var rids: Array[RID] = [anchor.get_rid()]
	if tray != null and is_instance_valid(tray):
		rids.append(tray.get_rid())
	for actor in _actors:
		if is_instance_valid(actor):
			rids.append(actor.get_rid())
	return rids

func _anchor_supported(anchor: AnchorNode, tray: TrayNode) -> bool:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(2.0, anchor.anchor_size.x - 2.0), 2.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, anchor.global_position + Vector2(0.0, anchor.anchor_size.y * 0.5 + 1.0))
	query.collision_mask = SOLID_MASK
	query.exclude = _exclude_rids(anchor, tray)
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _cast_clear(body: Node2D, box_size: Vector2, dir: Vector2, dist: float, anchor: AnchorNode, tray: TrayNode) -> float:
	if dist <= 0.0:
		return 0.0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(2.0, box_size.x), maxf(2.0, box_size.y))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, body.global_position)
	query.motion = dir * dist
	query.collision_mask = SOLID_MASK
	query.exclude = _exclude_rids(anchor, tray)
	var cast := get_world_2d().direct_space_state.cast_motion(query)
	if cast.is_empty():
		return dist
	return maxf(0.0, dist * cast[0] - 0.1) if cast[0] < 1.0 else dist

func _cast_actor_up_clear(actor: CharacterBody2D, rect: Rect2, dist: float, anchor: AnchorNode, tray: TrayNode) -> float:
	if dist <= 0.0:
		return 0.0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(2.0, rect.size.x - 1.0), maxf(2.0, rect.size.y - 1.0))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.motion = Vector2.UP * dist
	query.collision_mask = SOLID_MASK
	query.exclude = _exclude_rids(anchor, tray)
	var cast := get_world_2d().direct_space_state.cast_motion(query)
	if cast.is_empty():
		return dist
	return maxf(0.0, dist * cast[0] - 0.1) if cast[0] < 1.0 else dist

func _avoid_crushing_under_anchor(actor: CharacterBody2D, anchor: AnchorNode, tray: TrayNode, step: float) -> float:
	var a_rect := _actor_rect(actor)
	var next_anchor := Rect2(
		anchor.global_position - anchor.anchor_size * 0.5 + Vector2(0.0, step),
		anchor.anchor_size
	)
	if not next_anchor.intersects(a_rect):
		return step
	# 优先向较近一侧安全推开角色，避免压伤或穿模；若两侧都顶墙，则锚安全停在角色头顶上方
	var push_dir := -1.0 if a_rect.get_center().x < next_anchor.get_center().x else 1.0
	for dir in [push_dir, -push_dir]:
		var target_x := (next_anchor.position.x - a_rect.size.x * 0.5 - 1.0) if dir < 0.0 else (next_anchor.end.x + a_rect.size.x * 0.5 + 1.0)
		var shift := target_x - a_rect.get_center().x
		var probe := PhysicsShapeQueryParameters2D.new()
		var shape := RectangleShape2D.new()
		shape.size = a_rect.size - Vector2(1.0, 1.0)
		probe.shape = shape
		probe.transform = Transform2D(0.0, a_rect.get_center() + Vector2(shift, 0.0))
		probe.collision_mask = SOLID_MASK
		probe.exclude = _exclude_rids(anchor, tray)
		if get_world_2d().direct_space_state.intersect_shape(probe, 1).is_empty():
			actor.global_position.x += shift
			return step
	var gap := a_rect.position.y - (anchor.global_position.y + anchor.anchor_size.y * 0.5)
	return clampf(gap - 0.5, 0.0, step)

func _on_anchor_landed(anchor: AnchorNode) -> void:
	if get_tree() != null and get_tree().root.has_node("AudioManager"):
		get_node("/root/AudioManager").effect("hippo_land", -2.0)
	if anchor.get_parent() != null:
		PixelFX.play(self, &"rock_shatter", anchor.position + Vector2(0.0, anchor.anchor_size.y * 0.5))

func _draw() -> void:
	for pair in _pairs:
		var anchor: AnchorNode = pair.anchor
		var tray: TrayNode = pair.tray
		if not is_instance_valid(anchor):
			continue
		var wheel_y := roundf(float(pair.wheel_y))
		var ax := roundf(anchor.position.x)
		var anchor_top := roundf(anchor.position.y - anchor.anchor_size.y * 0.5)
		var phase := int(floor(anchor.travel * 0.5))
		# 锚端垂直像素铁链
		_draw_v_chain(ax, wheel_y, anchor_top, phase)
		_draw_pulley_wheel(Vector2(ax, wheel_y), anchor.travel)
		if tray != null and is_instance_valid(tray):
			var tx := roundf(tray.position.x)
			var tray_top := roundf(tray.position.y - tray.tray_size.y * 0.5)
			# 顶部水平横跨铁链
			_draw_h_chain(ax, tx, wheel_y - 3.0, phase if tx >= ax else -phase)
			# 托盘端垂直主链 + 倒 Y 双吊索连接左右吊耳
			var split_y := minf(tray_top - 6.0, maxf(wheel_y + 6.0, tray_top - 10.0))
			_draw_v_chain(tx, wheel_y, split_y, -phase)
			var half_w := roundf(tray.tray_size.x * 0.5) - 3.0
			_draw_sling(Vector2(tx, split_y), Vector2(tx - half_w, tray_top - 1.0))
			_draw_sling(Vector2(tx, split_y), Vector2(tx + half_w, tray_top - 1.0))
			_draw_pulley_wheel(Vector2(tx, wheel_y), -anchor.travel)

func _draw_v_chain(x: float, y0: float, y1: float, phase: int) -> void:
	var top_y := int(roundf(minf(y0, y1)))
	var bot_y := int(roundf(maxf(y0, y1)))
	for y in range(top_y, bot_y, 3):
		var link := posmod(y / 3 + phase, 2)
		var w := 3.0 if link == 0 else 1.0
		var ox := x - 1.0 if link == 0 else x
		draw_rect(Rect2(ox - 1.0, float(y), w + 2.0, 3.0), Color("#111b22"))
		draw_rect(Rect2(ox, float(y), w, 2.0), Color("#8c7456") if link == 0 else Color("#526775"))

func _draw_h_chain(x0: float, x1: float, y: float, phase: int) -> void:
	var lx := int(roundf(minf(x0, x1)))
	var rx := int(roundf(maxf(x0, x1)))
	for x in range(lx, rx, 3):
		var link := posmod(x / 3 + phase, 2)
		var h := 3.0 if link == 0 else 1.0
		var oy := y - 1.0 if link == 0 else y
		draw_rect(Rect2(float(x), oy - 1.0, 3.0, h + 2.0), Color("#111b22"))
		draw_rect(Rect2(float(x), oy, 2.0, h), Color("#8c7456") if link == 0 else Color("#526775"))

func _draw_sling(from_pt: Vector2, to_pt: Vector2) -> void:
	var steps := maxi(2, int(ceil(from_pt.distance_to(to_pt) / 2.0)))
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := from_pt.lerp(to_pt, t).round()
		draw_rect(Rect2(p.x - 1.0, p.y - 1.0, 3.0, 3.0), Color("#111b22"))
		draw_rect(Rect2(p.x, p.y, 1.0, 1.0), Color("#a9885d") if i % 2 == 0 else Color("#5a7180"))

func _draw_pulley_wheel(center: Vector2, travel_px: float) -> void:
	var cx := roundf(center.x)
	var cy := roundf(center.y)
	# 顶部固定挂架
	draw_rect(Rect2(cx - 2.0, cy - 8.0, 4.0, 5.0), Color("#142029"))
	draw_rect(Rect2(cx - 1.0, cy - 7.0, 2.0, 4.0), Color("#4c6473"))
	# 像素八角滑轮外圈
	draw_rect(Rect2(cx - 4.0, cy - 5.0, 8.0, 10.0), Color("#142029"))
	draw_rect(Rect2(cx - 5.0, cy - 4.0, 10.0, 8.0), Color("#142029"))
	draw_rect(Rect2(cx - 3.0, cy - 4.0, 6.0, 8.0), Color("#3b5261"))
	draw_rect(Rect2(cx - 4.0, cy - 3.0, 8.0, 6.0), Color("#3b5261"))
	# 随行程交替旋转的像素辐条（0=十字，1=斜叉）
	var rot := posmod(int(floor(travel_px / 4.0)), 2)
	var spoke_col := Color("#91a8b5")
	if rot == 0:
		draw_rect(Rect2(cx - 3.0, cy, 6.0, 1.0), spoke_col)
		draw_rect(Rect2(cx, cy - 3.0, 1.0, 6.0), spoke_col)
	else:
		for d in [-2.0, -1.0, 1.0, 2.0]:
			draw_rect(Rect2(cx + d, cy + d, 1.0, 1.0), spoke_col)
			draw_rect(Rect2(cx + d, cy - d, 1.0, 1.0), spoke_col)
	# 古铜轴心
	draw_rect(Rect2(cx - 1.0, cy - 1.0, 2.0, 2.0), Color("#cfa772"))
