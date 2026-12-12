extends Node2D
## 第二幕胃腔荧光小飞虫群（GlowSwarm，纯无字像素风）：
## 领地外安安静静栖息；玩家进入领地矩形后追击；虾炮仅能短暂震散停顿，不致死、不消仇恨，必须走出领地才能脱离。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

enum State { IDLE, CHASE, STUNNED, RETURN }

const ALERT_LEAD_SECONDS := 0.55
const STUN_IMMUNE_SECONDS := 0.60
const HIT_SCATTER_SECONDS := 1.20
const BOUNDARY_MARGIN_PX := 8.0
const GATHER_SPEED_PX := 86.0
const DISPERSE_SPEED_PX := 36.0

var territory_size := Vector2(112.0, 64.0)
var swarm_count := 14
var chase_speed := 78.0
var stun_seconds := 1.0
var return_delay := 0.5
var home_local := Vector2.ZERO

var state: int = State.IDLE
var swarm_center := Vector2.ZERO

var _elapsed := 0.0
var _alert_timer := 0.0
var _stun_timer := 0.0
var _stun_immune_timer := 0.0
var _return_hover_timer := 0.0
var _hit_scatter_timer := 0.0
var _aggro_blend := 0.0
var _bugs: Array[Dictionary] = []
var _spores: Array[Dictionary] = []
var _light: PointLight2D = null


func configure(zone_size: Vector2, props: Dictionary = {}) -> void:
	territory_size = zone_size.max(Vector2(32.0, 32.0))
	swarm_count = clampi(int(props.get("swarm_count", 14)), 3, 32)
	chase_speed = clampf(float(props.get("chase_speed", 78.0)), 24.0, 180.0)
	stun_seconds = clampf(float(props.get("stun_seconds", 1.0)), 0.25, 4.0)
	return_delay = clampf(float(props.get("return_delay", 0.5)), 0.0, 3.0)
	var hx := float(props.get("home_x", 0.0))
	var hy := float(props.get("home_y", 0.0))
	var half := territory_size * 0.5 - Vector2(8.0, 8.0)
	home_local = Vector2(clampf(hx, -half.x, half.x), clampf(hy, -half.y, half.y))
	swarm_center = home_local
	state = State.IDLE
	z_index = 4
	add_to_group("glow_swarm")
	_build_bugs()
	_build_spores()
	if _light == null:
		_light = PointLight2D.new()
		_light.texture = Atmosphere.light_texture()
		_light.blend_mode = Light2D.BLEND_MODE_ADD
		_light.texture_scale = 0.62
		_light.color = Color("#ffd56b")
		_light.energy = 0.42
		add_child(_light)
	_light.position = swarm_center


func _build_bugs() -> void:
	_bugs.clear()
	var span_x := maxf(12.0, territory_size.x * 0.42)
	var span_y := maxf(10.0, territory_size.y * 0.40)
	for i in swarm_count:
		var ang := float(i) * TAU / float(maxi(1, swarm_count))
		# 低差异分散锚点，使初始形态自然铺满整个领地矩形，不扎堆
		var ux := fposmod(float(i) * 0.6180339 + 0.17, 1.0)
		var uy := fposmod(float(i) * 0.3819660 + 0.31, 1.0)
		var anchor := Vector2((ux * 2.0 - 1.0) * span_x, (uy * 2.0 - 1.0) * span_y)
		_bugs.append({
			"phase": ang + float(i % 3) * 0.47,
			"rx": 4.0 + float(i % 4) * 1.8,
			"ry": 3.0 + float((i + 1) % 3) * 1.8,
			"idle_anchor": anchor,
			"idle_rx": 6.0 + float(i % 4) * 2.4,
			"idle_ry": 4.5 + float((i + 2) % 3) * 2.2,
			"freq": 2.2 + float(i % 5) * 0.42,
			"speed_scale": 0.78 + float(i % 5) * 0.11,
			"scatter": Vector2.ZERO,
			"scatter_vel": Vector2.ZERO,
			"scatter_dir": Vector2(cos(ang), sin(ang)),
			"pos": anchor,
			"prev_pos": anchor,
		})


func _build_spores() -> void:
	_spores.clear()
	var count := clampi(int((territory_size.x * territory_size.y) / 900.0), 8, 28)
	for i in count:
		var sx := fposmod(sin(float(i) * 12.9898 + 1.3) * 43758.5453, 1.0)
		var sy := fposmod(sin(float(i) * 78.233 + 2.7) * 24634.6345, 1.0)
		_spores.append({
			"base": Vector2((sx - 0.5) * (territory_size.x - 6.0), (sy - 0.5) * (territory_size.y - 6.0)),
			"phase": float(i) * 0.83,
			"speed": 0.7 + fposmod(float(i) * 0.37, 0.9),
		})


func territory_local_rect() -> Rect2:
	return Rect2(-territory_size * 0.5, territory_size)


func swarm_world_pos() -> Vector2:
	return global_position + swarm_center


func on_shrimp_shot(shot_world_pos: Vector2, hero_world_pos: Vector2) -> bool:
	if state == State.STUNNED or _stun_immune_timer > 0.0:
		return false
	var center_w := swarm_world_pos()
	var hit := center_w.distance_to(shot_world_pos) <= 48.0 or center_w.distance_to(hero_world_pos) <= 44.0
	if not hit:
		var closest := Geometry2D.get_closest_point_to_segment(center_w, hero_world_pos, shot_world_pos)
		hit = center_w.distance_to(closest) <= 28.0
	if not hit:
		return false
	state = State.STUNNED
	_stun_timer = stun_seconds
	_alert_timer = 0.0
	var blast_origin := shot_world_pos - global_position
	for i in _bugs.size():
		var bug: Dictionary = _bugs[i]
		var away: Vector2 = (bug.pos - blast_origin)
		if away.length() < 1.0:
			away = bug.scatter_dir
		bug.scatter_vel = away.normalized() * (56.0 + float(i % 4) * 14.0)
	return true


func tick_swarm(dt: float, player: Node2D) -> void:
	_elapsed += dt
	_stun_immune_timer = maxf(0.0, _stun_immune_timer - dt)
	_hit_scatter_timer = maxf(0.0, _hit_scatter_timer - dt)

	var player_inside := false
	var player_local_rect := Rect2()
	var player_center := Vector2.ZERO
	var player_in_water := false
	if is_instance_valid(player) and player.has_method("body_rect"):
		var world_rect: Rect2 = player.body_rect()
		player_local_rect = Rect2(world_rect.position - global_position, world_rect.size)
		player_center = player_local_rect.get_center()
		player_inside = territory_local_rect().intersects(player_local_rect)
		player_in_water = player.has_method("_water_at_feet") and player._water_at_feet() != null

	match state:
		State.STUNNED:
			_stun_timer = maxf(0.0, _stun_timer - dt)
			if _stun_timer <= 0.0:
				_stun_immune_timer = STUN_IMMUNE_SECONDS
				if player_inside:
					state = State.CHASE
					_alert_timer = 0.0
				else:
					state = State.RETURN
					_return_hover_timer = 0.0
		State.IDLE:
			var idle_target := home_local + Vector2(sin(_elapsed * 1.1) * 4.0, cos(_elapsed * 1.5) * 2.5)
			swarm_center = swarm_center.move_toward(idle_target, chase_speed * 0.45 * dt)
			if player_inside:
				state = State.CHASE
				_alert_timer = ALERT_LEAD_SECONDS
		State.CHASE:
			if not player_inside:
				state = State.RETURN
				_return_hover_timer = return_delay
			elif _alert_timer > 0.0:
				_alert_timer = maxf(0.0, _alert_timer - dt)
			else:
				var target := player_center + (Vector2(0.0, -20.0) if player_in_water else Vector2.ZERO)
				var bound := territory_local_rect().grow(BOUNDARY_MARGIN_PX)
				target = Vector2(
					clampf(target.x, bound.position.x, bound.end.x),
					clampf(target.y, bound.position.y, bound.end.y)
				)
				var move_spd := chase_speed * (0.35 if _hit_scatter_timer > 0.0 else 1.0)
				swarm_center = swarm_center.move_toward(target, move_spd * dt)
				if _hit_scatter_timer <= 0.0 and not player_in_water:
					var hit_box := Rect2(swarm_center - Vector2(8.0, 8.0), Vector2(16.0, 16.0))
					if player_local_rect.intersects(hit_box):
						var away := (player_center - swarm_center).normalized()
						if away.length() < 0.1:
							away = Vector2(0.0, -1.0)
						if player.has_method("take_urchin_poke"):
							player.take_urchin_poke(away)
						_hit_scatter_timer = HIT_SCATTER_SECONDS
						for i in _bugs.size():
							var bug: Dictionary = _bugs[i]
							bug.scatter_vel = (bug.scatter_dir as Vector2) * (42.0 + float(i % 3) * 10.0)
		State.RETURN:
			if player_inside:
				state = State.CHASE
				_alert_timer = ALERT_LEAD_SECONDS * 0.5
			elif _return_hover_timer > 0.0:
				_return_hover_timer = maxf(0.0, _return_hover_timer - dt)
			else:
				swarm_center = swarm_center.move_toward(home_local, chase_speed * 0.72 * dt)
				if swarm_center.distance_to(home_local) <= 2.0:
					swarm_center = home_local
					state = State.IDLE

	_update_bugs(dt)
	_update_light()
	queue_redraw()


func _update_bugs(dt: float) -> void:
	var target_aggro := 1.0 if state == State.CHASE else 0.0
	_aggro_blend = move_toward(_aggro_blend, target_aggro, dt * (1.8 if state == State.CHASE else 0.9))
	var tight := 0.75 if (state == State.CHASE and _alert_timer > 0.0) else 0.90
	var freq_mult := lerpf(0.65, 2.35, _aggro_blend)
	if state == State.STUNNED:
		freq_mult = 0.45
	for i in _bugs.size():
		var bug: Dictionary = _bugs[i]
		bug.prev_pos = bug.pos
		var t := _elapsed * float(bug.freq) * freq_mult + float(bug.phase)
		var spd_scale := float(bug.speed_scale)
		var cur_pos: Vector2 = bug.pos
		if state == State.STUNNED:
			# 被虾炮震开：先带初速度向外飘散，再逐渐减速悬停抖动，清晰展现散开过程
			var vel: Vector2 = bug.scatter_vel
			cur_pos += vel * dt
			bug.scatter_vel = vel * exp(-3.4 * dt)
			var jitter := Vector2(sin(_elapsed * 22.0 + float(i)), cos(_elapsed * 19.0 + float(i) * 1.7)) * 0.7
			bug.pos = cur_pos + jitter * dt * 14.0
		elif state == State.IDLE or (state == State.RETURN and _return_hover_timer <= 0.0):
			# 明显可见的缓慢飘散回位趋势（恒速平滑，每只略有快慢差）
			bug.scatter_vel = Vector2.ZERO
			var anchor: Vector2 = bug.idle_anchor
			var wander := Vector2(cos(t) * float(bug.idle_rx), sin(t * 1.25) * float(bug.idle_ry))
			var desired := anchor + wander
			var max_step := DISPERSE_SPEED_PX * spd_scale * dt
			bug.pos = cur_pos.move_toward(desired, max_step)
		else:
			# 聚集与追击：每只飞虫以有层次的速度从四周汇向虫群中心，留出清晰的汇聚轨迹
			var vel: Vector2 = bug.scatter_vel
			if vel.length() > 1.0:
				cur_pos += vel * dt
				bug.scatter_vel = vel * exp(-4.5 * dt)
			else:
				bug.scatter_vel = Vector2.ZERO
			var orbit := Vector2(cos(t) * float(bug.rx) * tight, sin(t * 1.4) * float(bug.ry) * tight)
			var desired := swarm_center + orbit
			var gather_spd := maxf(GATHER_SPEED_PX, chase_speed * 1.25) * spd_scale
			if state == State.CHASE and _alert_timer > 0.0:
				gather_spd = GATHER_SPEED_PX * spd_scale
			bug.pos = cur_pos.move_toward(desired, gather_spd * dt)


func _update_light() -> void:
	if _light == null:
		return
	_light.position = swarm_center
	match state:
		State.IDLE, State.RETURN:
			_light.color = Color("#ffd56b")
			_light.energy = 0.38 + 0.08 * sin(_elapsed * 2.4)
			_light.texture_scale = 0.62
		State.CHASE:
			_light.color = Color("#ff5b36")
			_light.energy = 0.62 + 0.14 * sin(_elapsed * 12.0)
			_light.texture_scale = 0.78
		State.STUNNED:
			var flicker := 0.25 if int(_elapsed * 18.0) % 2 == 0 else 0.08
			_light.color = Color("#9be8d8")
			_light.energy = flicker
			_light.texture_scale = 0.46


func _draw() -> void:
	# 1. 领地内淡淡的荧光孢子微粒（无硬框，自然提示领地边界）
	var spore_col := Color(1.0, 0.48, 0.30, 0.36) if state == State.CHASE else Color(0.95, 0.88, 0.48, 0.24)
	for sp in _spores:
		var base: Vector2 = sp.base
		var ph := float(sp.phase)
		var spd := float(sp.speed)
		var px := roundf(base.x + sin(_elapsed * spd + ph) * 2.5)
		var py := roundf(base.y + cos(_elapsed * spd * 0.85 + ph) * 2.0)
		var a := spore_col.a * (0.55 + 0.45 * sin(_elapsed * 2.1 + ph))
		draw_rect(Rect2(px, py, 1.0, 1.0), Color(spore_col.r, spore_col.g, spore_col.b, a))

	# 2. 荧光小飞虫群（纯像素绘制，零抗锯齿矢量）
	var core_col := Color("#ffe57a").lerp(Color("#ff6238"), _aggro_blend)
	var wing_col := Color(0.96, 1.0, 0.86, 0.68).lerp(Color(1.0, 0.86, 0.58, 0.84), _aggro_blend)
	var halo_col := Color(1.0, 0.84, 0.38, 0.22).lerp(Color(1.0, 0.34, 0.18, 0.30), _aggro_blend)
	if state == State.STUNNED:
		var dim := 0.35 if int(_elapsed * 18.0) % 2 == 0 else 0.72
		core_col = Color(0.68, 0.94, 0.86, dim)
		wing_col = Color(0.75, 0.96, 0.92, dim * 0.5)
		halo_col = Color(0.50, 0.88, 0.82, dim * 0.16)

	var flap_speed := lerpf(16.0, 32.0, _aggro_blend)
	if state == State.STUNNED:
		flap_speed = 10.0
	for i in _bugs.size():
		var bug: Dictionary = _bugs[i]
		var bx := roundf((bug.pos as Vector2).x)
		var by := roundf((bug.pos as Vector2).y)
		var prev: Vector2 = bug.prev_pos
		if (bug.pos as Vector2).distance_to(prev) > 0.6:
			draw_rect(Rect2(roundf(prev.x), roundf(prev.y), 1.0, 1.0), Color(core_col.r, core_col.g, core_col.b, 0.36))
		# 像素柔光底座
		draw_rect(Rect2(bx - 1.0, by - 1.0, 4.0, 4.0), halo_col)
		# 2x2 发光虫体
		draw_rect(Rect2(bx, by, 2.0, 2.0), core_col)
		draw_rect(Rect2(bx, by, 1.0, 1.0), Color(1.0, 1.0, 0.92, core_col.a))
		# 高频振翅像素翼
		var wing_up := int(_elapsed * flap_speed + float(i) * 1.7) % 2 == 0
		var wy := by - 1.0 if wing_up else by + 1.0
		draw_rect(Rect2(bx - 1.0, wy, 1.0, 1.0), wing_col)
		draw_rect(Rect2(bx + 2.0, wy, 1.0, 1.0), wing_col)
