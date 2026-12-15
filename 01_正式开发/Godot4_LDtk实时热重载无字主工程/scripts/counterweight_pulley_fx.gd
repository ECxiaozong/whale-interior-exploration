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
const PARTIAL_DIP_PX := 5.0
const LIGHT_LEAVE_RESET_SEC := 0.25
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
			"dip_phase": 0,
			"tray_riding_ids": {},
			"light_feedback_ids": {},
			"light_absent_time": {},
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
		pair.last_weight = 0
		pair.ever_dropped = false
		pair.dip_phase = 0
		pair.tray_riding_ids.clear()
		pair.light_feedback_ids.clear()
		pair.light_absent_time.clear()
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

func _collect_tray_riders(pair: Dictionary, tray: TrayNode) -> Array[CharacterBody2D]:
	var riders: Array[CharacterBody2D] = []
	var riding_map: Dictionary = pair.get("tray_riding_ids", {})
	var next_map := {}
	# 第一层：直接站在托盘顶面上的角色或箱子
	for actor in _actors:
		if not is_instance_valid(actor) or not actor.visible:
			continue
		var aid := actor.get_instance_id()
		var tol := 6.5 if riding_map.get(aid, false) else 3.5
		if not _is_standing_on(actor, tray.global_position, tray.tray_size, tol):
			continue
		# 箱底明显搭在岸上且由岸边支撑时，暂不计入托盘重量
		if actor.is_in_group("bone_box"):
			var box := _actor_rect(actor)
			var edge := absf(box.get_center().x - tray.global_position.x) + box.size.x * 0.5
			if edge > tray.tray_size.x * 0.5 + 2.0 and box.size.x <= tray.tray_size.x:
				var support := actor.move_and_collide(Vector2.DOWN, true, 0.001)
				if support != null and support.get_collider() != tray:
					continue
		riders.append(actor)
		next_map[aid] = true
	# 第二层及以上：叠站在盘上箱子/角色顶部的角色或箱子（如主角站在盘上箱子顶）
	var added := true
	while added:
		added = false
		for actor in _actors:
			if not is_instance_valid(actor) or not actor.visible:
				continue
			var aid := actor.get_instance_id()
			if next_map.has(aid) or actor.velocity.y < -8.0:
				continue
			var rect := _actor_rect(actor)
			var feet_y := rect.end.y
			var tol := 7.0 if riding_map.get(aid, false) else 4.5
			for base in riders:
				var base_rect := _actor_rect(base)
				if absf(feet_y - base_rect.position.y) <= tol \
						and rect.end.x > base_rect.position.x + 1.0 \
						and rect.position.x < base_rect.end.x - 1.0:
					riders.append(actor)
					next_map[aid] = true
					added = true
					break
	pair.tray_riding_ids = next_map
	return riders

func _step_weighing_pair(pair: Dictionary, anchor: AnchorNode, tray: TrayNode, dt: float) -> bool:
	var tray_riders := _collect_tray_riders(pair, tray)
	var anchor_riders: Array[CharacterBody2D] = []
	for actor in _actors:
		if not is_instance_valid(actor) or not actor.visible or actor in tray_riders:
			continue
		if _is_standing_on(actor, anchor.global_position, anchor.anchor_size):
			anchor_riders.append(actor)
	var weight := tray_riders.size()
	if anchor.travel > 0.5:
		pair.ever_dropped = true
	var cur := anchor.travel
	var ever_dropped := bool(pair.get("ever_dropped", false))
	var has_new_light_rider := _update_light_feedback(pair, tray, tray_riders, weight, dt)
	# 1. 重量达到要求（如 1箱+主角 / 2箱 / 2箱+主角）：托盘下坠到底、把锚拉高并保持
	if weight >= tray.required_weight:
		pair.dip_phase = 0
		var target := 0.0 if ever_dropped else -anchor.max_travel_px
		return _move_pair_travel(pair, anchor, tray, cur, target, WEIGH_SINK_SPEED, dt, tray_riders, anchor_riders, weight)
	# 2. 重量不足（0 <= weight < required_weight）：
	#    双向模式：仅当锚已在原位或下方（cur >= -0.05）且下方存在明显落差（如打碎脆岩）时，才重力下沉并托起托盘
	if cur >= -0.05:
		var clear_below := _cast_clear(anchor, Vector2(anchor.anchor_size.x - 4.0, anchor.anchor_size.y - 0.5), Vector2.DOWN, PARTIAL_DIP_PX + 6.0, anchor, tray)
		if (ever_dropped or clear_below > PARTIAL_DIP_PX + 3.0) and not _anchor_supported(anchor, tray) and cur < anchor.max_travel_px - 0.05:
			pair.dip_phase = 0
			return _fall_anchor_step(pair, anchor, tray, dt, tray_riders, anchor_riders)
	#    常规称重模式（锚坐底面）：
	if not ever_dropped:
		var dip_target := -minf(PARTIAL_DIP_PX, anchor.max_travel_px * 0.25)
		# 若刚才曾被压到较深位置（如 1箱+主角 离开后），直接平滑归位到 0
		if cur < dip_target - 0.5:
			pair.dip_phase = 0
			return _move_pair_travel(pair, anchor, tray, cur, 0.0, WEIGH_RETURN_SPEED, dt, tray_riders, anchor_riders, weight)
		# 仅当新物体首次放上托盘且重量不足时，触发 1 次轻微下沉再自动复原，之后稳停不再重复弹动
		if has_new_light_rider and weight > 0 and int(pair.get("dip_phase", 0)) == 0:
			pair.dip_phase = 1
		var dip_phase := int(pair.get("dip_phase", 0))
		if dip_phase == 1:
			if weight == 0:
				pair.dip_phase = 2
			elif cur > dip_target + 0.4:
				var moved := _move_pair_travel(pair, anchor, tray, cur, dip_target, WEIGH_SINK_SPEED, dt, tray_riders, anchor_riders, weight)
				if not moved or anchor.travel <= dip_target + 0.4:
					pair.dip_phase = 2
				return moved
			else:
				pair.dip_phase = 2
		if absf(cur) > 0.05:
			var moved := _move_pair_travel(pair, anchor, tray, cur, 0.0, WEIGH_RETURN_SPEED, dt, tray_riders, anchor_riders, weight)
			if absf(anchor.travel) <= 0.05 or not moved:
				pair.dip_phase = 0
			return moved
		pair.dip_phase = 0
		pair.last_weight = weight
		return false
	# 3. 锚曾下沉过（双向模式）且当前已落地：新放重量时微沉一下再复原
	if has_new_light_rider and weight > 0 and int(pair.get("dip_phase", 0)) == 0:
		pair.dip_phase = 1
	var dip_base := maxf(0.0, anchor.max_travel_px - PARTIAL_DIP_PX)
	if int(pair.get("dip_phase", 0)) == 1:
		if weight == 0:
			pair.dip_phase = 2
		elif cur > dip_base + 0.4:
			var moved := _move_pair_travel(pair, anchor, tray, cur, dip_base, WEIGH_SINK_SPEED, dt, tray_riders, anchor_riders, weight)
			if not moved or anchor.travel <= dip_base + 0.4:
				pair.dip_phase = 2
			return moved
		else:
			pair.dip_phase = 2
	if cur < anchor.max_travel_px - 0.05:
		var moved := _move_pair_travel(pair, anchor, tray, cur, anchor.max_travel_px, WEIGH_RETURN_SPEED, dt, tray_riders, anchor_riders, weight)
		if anchor.travel >= anchor.max_travel_px - 0.05 or not moved:
			pair.dip_phase = 0
		return moved
	pair.dip_phase = 0
	pair.speed = 0.0
	pair.falling = false
	pair.last_weight = weight
	return false

func _update_light_feedback(pair: Dictionary, tray: TrayNode, tray_riders: Array[CharacterBody2D], weight: int, dt: float) -> bool:
	var seen: Dictionary = pair.get("light_feedback_ids", {})
	var absent: Dictionary = pair.get("light_absent_time", {})
	var current_ids := {}
	for rider in tray_riders:
		if is_instance_valid(rider):
			current_ids[rider.get_instance_id()] = true
	var has_new := false
	for aid in current_ids.keys():
		absent.erase(aid)
		if not seen.has(aid):
			has_new = true
			seen[aid] = true
	var tray_top := tray.global_position.y - tray.tray_size.y * 0.5
	var half_w := tray.tray_size.x * 0.5
	var to_remove: Array = []
	for aid in seen.keys():
		if current_ids.has(aid):
			continue
		var obj := instance_from_id(int(aid))
		if obj == null or not is_instance_valid(obj) or not (obj is CharacterBody2D):
			to_remove.append(aid)
			continue
		var actor := obj as CharacterBody2D
		var rect := _actor_rect(actor)
		var near_deck := absf(rect.end.y - tray_top) <= 12.0 \
			and rect.end.x > tray.global_position.x - half_w - 4.0 \
			and rect.position.x < tray.global_position.x + half_w + 4.0
		if near_deck:
			absent[aid] = 0.0
		else:
			var t := float(absent.get(aid, 0.0)) + dt
			absent[aid] = t
			if t >= LIGHT_LEAVE_RESET_SEC:
				to_remove.append(aid)
	for aid in to_remove:
		seen.erase(aid)
		absent.erase(aid)
	pair.light_feedback_ids = seen
	pair.light_absent_time = absent
	return has_new and weight < tray.required_weight

func _move_pair_travel(pair: Dictionary, anchor: AnchorNode, tray: TrayNode, cur: float, target: float, speed: float, dt: float, tray_riders: Array[CharacterBody2D], anchor_riders: Array[CharacterBody2D], weight: int) -> bool:
	var diff := target - cur
	if absf(diff) <= 0.05:
		pair.last_weight = weight
		return false
	pair.speed = 0.0
	pair.falling = false
	if diff < 0.0:
		# travel 减小：托盘下沉、锚上升（水平内缩防贴墙擦边卡死，且托盘下沉忽略单向台）
		var step := minf(speed * dt, -diff)
		step = minf(step, _cast_clear(tray, Vector2(maxf(4.0, tray.tray_size.x - 6.0), maxf(2.0, tray.tray_size.y - 2.0)), Vector2.DOWN, step, anchor, tray, true))
		step = minf(step, _cast_clear(anchor, Vector2(maxf(4.0, anchor.anchor_size.x - 4.0), anchor.anchor_size.y - 0.5), Vector2.UP, step, anchor, tray, true))
		for rider in anchor_riders:
			step = minf(step, _cast_actor_up_clear(rider, _actor_rect(rider), step, anchor, tray))
		if step <= 0.001:
			pair.last_weight = weight
			return false
		var next_t := cur - step
		anchor.apply_signed_travel(next_t)
		tray.apply_signed_travel(next_t)
		for rider in tray_riders:
			if rider.velocity.y >= -8.0:
				rider.global_position.y += step
		for rider in anchor_riders:
			rider.global_position.y -= step
	else:
		# travel 增大：托盘上升、锚下沉
		var step := minf(speed * dt, diff)
		step = minf(step, _cast_clear(tray, Vector2(maxf(4.0, tray.tray_size.x - 6.0), maxf(2.0, tray.tray_size.y - 2.0)), Vector2.UP, step, anchor, tray, true))
		step = minf(step, _cast_clear(anchor, Vector2(maxf(4.0, anchor.anchor_size.x - 4.0), anchor.anchor_size.y - 0.5), Vector2.DOWN, step, anchor, tray, false))
		for rider in tray_riders:
			step = minf(step, _cast_actor_up_clear(rider, _actor_rect(rider), step, anchor, tray))
		for actor in _actors:
			if is_instance_valid(actor) and actor.visible and actor not in anchor_riders:
				step = _avoid_crushing_under_anchor(actor, anchor, tray, step)
		if step <= 0.001:
			pair.last_weight = weight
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
	var next_t := anchor.travel + step
	if next_t > 0.5:
		pair.ever_dropped = true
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

func _is_standing_on(actor: CharacterBody2D, body_pos: Vector2, body_size: Vector2, tolerance := 3.5) -> bool:
	if actor.velocity.y < -8.0:
		return false
	var rect := _actor_rect(actor)
	var feet_y := rect.end.y
	var top_y := body_pos.y - body_size.y * 0.5
	if absf(feet_y - top_y) > tolerance:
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

func _is_one_way_collider(collider: Object) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	if node.is_in_group("one_way"):
		return true
	var has_shape := false
	for child in node.get_children():
		if child is CollisionShape2D:
			has_shape = true
			if not (child as CollisionShape2D).one_way_collision:
				return false
	return has_shape

func _cast_clear(body: Node2D, box_size: Vector2, dir: Vector2, dist: float, anchor: AnchorNode, tray: TrayNode, ignore_one_way := false) -> float:
	if dist <= 0.0:
		return 0.0
	# 沿运动反方向内缩背面边距，防止紧贴底座/顶面时起飞被脚下地板误判重叠卡死
	var back_trim := minf(4.0, (box_size.y if absf(dir.y) > 0.5 else box_size.x) * 0.4)
	var trimmed_size := Vector2(
		maxf(2.0, box_size.x - (back_trim if absf(dir.x) > 0.5 else 0.0)),
		maxf(2.0, box_size.y - (back_trim if absf(dir.y) > 0.5 else 0.0))
	)
	var start_pos := body.global_position + dir * (back_trim * 0.5)
	var shape := RectangleShape2D.new()
	shape.size = trimmed_size
	var exclude := _exclude_rids(anchor, tray)
	var space := get_world_2d().direct_space_state
	for _attempt in range(5):
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = shape
		query.transform = Transform2D(0.0, start_pos)
		query.motion = dir * dist
		query.collision_mask = SOLID_MASK
		query.exclude = exclude
		var cast := space.cast_motion(query)
		if cast.is_empty() or cast[0] >= 1.0:
			return dist
		if ignore_one_way:
			var rest_query := PhysicsShapeQueryParameters2D.new()
			rest_query.shape = shape
			rest_query.transform = Transform2D(0.0, start_pos + dir * (dist * cast[1]))
			rest_query.collision_mask = SOLID_MASK
			rest_query.exclude = exclude
			var hit := space.get_rest_info(rest_query)
			if not hit.is_empty():
				var cid := int(hit.get("collider_id", 0))
				var col_obj := instance_from_id(cid) if cid != 0 else null
				if _is_one_way_collider(col_obj):
					exclude.append(hit.get("rid"))
					continue
		return maxf(0.0, dist * cast[0] - 0.1)
	return dist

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
