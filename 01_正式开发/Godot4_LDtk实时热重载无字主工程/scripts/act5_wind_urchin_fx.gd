extends Node2D
## 第五幕 A5_04 专用风道海胆控制器（Act5WindUrchin / 海胆（05适用））。
## 状态1（挡风板关闭，即放行状态）：在右风口以固定间隔随机选上下风道生成，随风左移至左端边界消失。
## 状态2（挡风板开启拦截右腔）：右腔内海胆转为顺时针绕圈，且右腔数量上限为 max_loop_count（默认 5）。

const Act1Eco := preload("res://scripts/act1_ecology_fx.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

class WindUrchin extends Node2D:
	var mode := "left"
	var lane_y := 88.0
	var speed := 46.0
	var _spin := 0.0

	func _ready() -> void:
		z_index = 2
		var glow := PointLight2D.new()
		glow.texture = Atmosphere.light_texture()
		glow.texture_scale = 0.52
		glow.color = Color("#ff6cb8")
		glow.energy = 0.36
		glow.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(glow)

	func _draw() -> void:
		var fidx := int(floorf(absf(_spin))) % 2
		draw_texture(Act1Eco.RollingUrchinNode._get_urchin_tex(fidx), Vector2(-8.0, -8.0))

class Act5WindUrchinController extends Node2D:
	var channel := "wind_gate"
	var baffle_phase := 1
	var spawn_interval := 6.0
	var speed := 46.0
	var despawn_x := 80.0
	var lane_top_y := 88.0
	var lane_bottom_y := 104.0
	var loop_rect := Rect2(400.0, 48.0, 80.0, 64.0)
	var max_loop_count := 5
	var spawn_origin := Vector2(472.0, 96.0)
	var spawn_timer := 0.0
	var urchins: Array[WindUrchin] = []
	var rng := RandomNumberGenerator.new()
	var _room: Node2D

	func configure(owner_room: Node2D, fields: Dictionary) -> void:
		_room = owner_room
		spawn_origin = position
		position = Vector2.ZERO
		channel = str(fields.get("channel", "wind_gate"))
		baffle_phase = int(fields.get("baffle_phase", 1))
		spawn_interval = maxf(0.5, float(fields.get("spawn_interval", 6.0)))
		speed = clampf(absf(float(fields.get("speed", 46.0))), 12.0, 140.0)
		despawn_x = float(fields.get("despawn_x", 80.0))
		lane_top_y = float(fields.get("lane_top_y", 88.0))
		lane_bottom_y = float(fields.get("lane_bottom_y", 104.0))
		max_loop_count = maxi(1, int(fields.get("max_loop_count", 5)))
		var raw_loop := str(fields.get("loop_rect", "400,48,80,64")).split(",", false)
		if raw_loop.size() == 4:
			loop_rect = Rect2(float(raw_loop[0]), float(raw_loop[1]), maxf(24.0, float(raw_loop[2])), maxf(24.0, float(raw_loop[3])))
		rng.randomize()
		spawn_timer = spawn_interval
		spawn_now()

	func is_baffle_closed() -> bool:
		if _room == null:
			return false
		for sw in _room.by_kind.get("ToggleSwitch", []):
			if is_instance_valid(sw) and str(sw.get_meta("fields").get("channel", "")) == channel:
				return int(sw.get("phase")) == baffle_phase
		for blk in _room.by_kind.get("ToggleBlock", []):
			if not is_instance_valid(blk):
				continue
			var bf: Dictionary = blk.get_meta("fields")
			if str(bf.get("channel", "")) == channel and int(bf.get("phase", 0)) == baffle_phase:
				return bool(blk.get("is_solid"))
		return false

	func loop_urchin_count() -> int:
		var count := 0
		for u in urchins:
			if is_instance_valid(u) and (u.mode == "loop" or u.position.x >= loop_rect.position.x):
				count += 1
		return count

	func spawn_now(force_lane := -1) -> WindUrchin:
		var closed := is_baffle_closed()
		if closed and loop_urchin_count() >= max_loop_count:
			return null
		var lane := force_lane if force_lane in [0, 1] else rng.randi_range(0, 1)
		var y := lane_top_y if lane == 0 else lane_bottom_y
		var spawn_x := clampf(spawn_origin.x, loop_rect.position.x + 8.0, loop_rect.end.x - 8.0)
		var u := WindUrchin.new()
		u.mode = "loop" if closed else "left"
		u.lane_y = y
		u.speed = speed
		u.position = Vector2(spawn_x, clampf(y, loop_rect.position.y + 8.0, loop_rect.end.y - 8.0))
		add_child(u)
		urchins.append(u)
		return u

	func _step_clockwise(pos: Vector2, dist: float, left_x: float, right_x: float, top_y: float, bot_y: float) -> Vector2:
		if pos.x > left_x + 0.5 and pos.x < right_x - 0.5 and pos.y > top_y + 0.5 and pos.y < bot_y - 0.5:
			return Vector2(maxf(left_x, pos.x - dist), pos.y)
		var p := Vector2(clampf(pos.x, left_x, right_x), clampf(pos.y, top_y, bot_y))
		var left := dist
		for _seg in 4:
			if left <= 0.001:
				break
			if p.y <= top_y + 0.5 and p.x < right_x - 0.5:
				var dx := minf(left, right_x - p.x)
				p = Vector2(p.x + dx, top_y)
				left -= dx
			elif p.x >= right_x - 0.5 and p.y < bot_y - 0.5:
				var dy := minf(left, bot_y - p.y)
				p = Vector2(right_x, p.y + dy)
				left -= dy
			elif p.y >= bot_y - 0.5 and p.x > left_x + 0.5:
				var dx := minf(left, p.x - left_x)
				p = Vector2(p.x - dx, bot_y)
				left -= dx
			else:
				var dy := minf(left, p.y - top_y)
				p = Vector2(left_x, p.y - dy)
				left -= dy
		return p

	func tick_controller(dt: float, player: Node2D) -> void:
		var closed := is_baffle_closed()
		spawn_timer -= dt
		while spawn_timer <= 0.0:
			spawn_timer += spawn_interval
			spawn_now()
		var left_x := loop_rect.position.x + 8.0
		var right_x := loop_rect.end.x - 8.0
		var top_y := loop_rect.position.y + 8.0
		var bot_y := loop_rect.end.y - 8.0
		for i in range(urchins.size() - 1, -1, -1):
			var u := urchins[i]
			if not is_instance_valid(u):
				urchins.remove_at(i)
				continue
			if closed and u.mode == "left" and u.position.x >= loop_rect.position.x:
				u.mode = "loop"
			elif not closed and u.mode == "loop" and u.position.y >= minf(lane_top_y, lane_bottom_y) - 8.0:
				u.mode = "left"
				u.lane_y = lane_top_y if absf(u.position.y - lane_top_y) <= absf(u.position.y - lane_bottom_y) else lane_bottom_y
			if u.mode == "left":
				u.position.x -= u.speed * dt
				u.position.y = move_toward(u.position.y, u.lane_y, u.speed * dt)
				u._spin -= u.speed * dt * 0.14
				if u.position.x <= despawn_x:
					urchins.remove_at(i)
					u.queue_free()
					continue
			else:
				u.position = _step_clockwise(u.position, u.speed * dt, left_x, right_x, top_y, bot_y)
				u._spin += u.speed * dt * 0.14
			if is_instance_valid(player) and player.has_method("body_rect"):
				var p_rect: Rect2 = player.body_rect()
				if p_rect.intersects(Rect2(u.global_position - Vector2(6.0, 6.0), Vector2(12.0, 12.0))):
					var away := (p_rect.get_center() - u.global_position).normalized()
					if away.length() < 0.1:
						away = Vector2(-1.0, -0.5).normalized()
					if player.has_method("take_urchin_poke"):
						player.take_urchin_poke(away)
			u.queue_redraw()
