extends Node2D
## 下水道风深海鹈鹕首领战（#17）：巨喙从左侧暗管探出噬人；用虾炮震飞池鱼喂饱 3 条即可和平过关得徽章，误炸海胆会引爆伤血。

signal badge_collected(badge_id: String)

const Art := preload("res://scripts/pelican_boss_art.gd")
const Atmos := preload("res://scripts/atmosphere_fx.gd")
var _pixel_fx := preload("res://scripts/pixel_fx.gd")

var arena := Rect2()
var water_y := 0.0
var channel := "pelican_badge"
var fish_needed := 3
var fed_count := 0
var player: Node2D
var room_root: Node2D

var state := "idle"
var state_t := 0.0
var cooldown := 0.9
var pipe_pos := Vector2.ZERO
var head_pos := Vector2.ZERO
var lunge_target := Vector2.ZERO
var fishes: Array[Dictionary] = []
var urchins: Array[Dictionary] = []
var badge_pos := Vector2.ZERO
var badge_active := false
var badge_taken := false
var _pipe_light: PointLight2D
var _tex_fish: ImageTexture
var _tex_urchin0: ImageTexture
var _tex_urchin1: ImageTexture
var _tex_pipe: ImageTexture
var _tex_peli0: ImageTexture
var _tex_peli1: ImageTexture
var _tex_badge: ImageTexture

func configure(center: Vector2, sz: Vector2, f: Dictionary, p: Node2D, r: Node2D, already_won := false) -> void:
	arena = Rect2(center - sz * 0.5, sz)
	channel = str(f.get("channel", "pelican_badge"))
	fish_needed = maxi(1, int(f.get("fish_needed", 3)))
	var wy := float(f.get("water_y", 0.0))
	water_y = wy if wy > 0.0 else (arena.end.y - 32.0)
	player = p
	room_root = r
	badge_taken = already_won
	pipe_pos = Vector2(arena.position.x + 12.0, clampf(water_y - 54.0, arena.position.y + 42.0, water_y - 32.0))
	head_pos = pipe_pos + Vector2(18.0, 0.0)
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tex_fish = Art.fish_tex()
	_tex_urchin0 = Art.urchin_tex(false)
	_tex_urchin1 = Art.urchin_tex(true)
	_tex_pipe = Art.pipe_tex()
	_tex_peli0 = Art.pelican_head_tex(false)
	_tex_peli1 = Art.pelican_head_tex(true)
	_tex_badge = Art.badge_tex()
	_pipe_light = PointLight2D.new()
	_pipe_light.texture = Atmos.light_texture()
	_pipe_light.texture_scale = 1.6
	_pipe_light.color = Color("#ff4666") if not already_won else Color("#4de0c8")
	_pipe_light.energy = 0.65
	_pipe_light.position = pipe_pos + Vector2(12.0, 0.0)
	add_child(_pipe_light)
	_spawn_pond_life()
	if already_won:
		fed_count = fish_needed
		state = "satisfied"
		head_pos = pipe_pos + Vector2(-18.0, 0.0)
	if is_instance_valid(player) and player.has_signal("shot_impact"):
		player.shot_impact.connect(_on_player_shot)

func _spawn_pond_life() -> void:
	var x0 := arena.position.x + 56.0
	var x1 := arena.end.x - 42.0
	for i in 3:
		var fx := lerpf(x0, x1, float(i + 1) / 4.0)
		fishes.append({"pos": Vector2(fx, water_y + 10.0), "vel": Vector2(24.0 if i % 2 == 0 else -24.0, 0.0), "state": "swim", "respawn": 0.0})
	for i in 2:
		var ux := lerpf(x0 + 28.0, x1 - 28.0, 0.28 + float(i) * 0.45)
		urchins.append({"home": Vector2(ux, water_y + 12.0), "pos": Vector2(ux, water_y + 12.0), "phase": float(i) * 2.1, "prime": -1.0, "respawn": 0.0})

func _on_player_shot(_target: Object, impact: Vector2) -> void:
	if not is_instance_valid(player):
		return
	var rect: Rect2 = player.call("body_rect")
	var blast: Vector2 = (rect.get_center() + impact) * 0.5
	for ur in urchins:
		if float(ur.respawn) > 0.0 or float(ur.prime) >= 0.0:
			continue
		if ur.pos.distance_to(impact) <= 34.0 or ur.pos.distance_to(blast) <= 32.0:
			ur.prime = 0.22
			player.sound("puffer_spike_poke")
	for fi in fishes:
		if fi.state != "swim":
			continue
		if fi.pos.distance_to(impact) <= 44.0 or fi.pos.distance_to(blast) <= 44.0 or fi.pos.distance_to(player.global_position) <= 46.0:
			launch_fish(fi)

func launch_fish(fi: Dictionary) -> void:
	fi.state = "airborne"
	fi.pos.y = water_y - 4.0
	var toward_pipe := clampf((pipe_pos.x + 56.0 - fi.pos.x) * 0.55, -52.0, 26.0)
	fi.vel = Vector2(toward_pipe, -215.0)
	if state == "idle":
		cooldown = 0.0
	elif state == "retract":
		state_t = minf(state_t, 0.12)
	if is_instance_valid(player):
		player.sound("puffer_water_breach")
	if is_instance_valid(room_root):
		_pixel_fx.play(room_root, &"water_breach_spray", Vector2(fi.pos.x, water_y))

func _process(dt: float) -> void:
	_step_pond(dt)
	_step_boss(dt)
	_step_badge(dt)
	queue_redraw()

func _step_pond(dt: float) -> void:
	var x0 := arena.position.x + 48.0
	var x1 := arena.end.x - 36.0
	for fi in fishes:
		if fi.state == "respawn":
			fi.respawn -= dt
			if fi.respawn <= 0.0:
				fi.state = "swim"
				fi.pos = Vector2(clampf(fi.pos.x, x0, x1), water_y + 10.0)
		elif fi.state == "swim":
			fi.pos.x += fi.vel.x * dt
			if fi.pos.x < x0 or fi.pos.x > x1:
				fi.vel.x = -fi.vel.x
				fi.pos.x = clampf(fi.pos.x, x0, x1)
			fi.pos.y = water_y + 10.0 + sin(float(Time.get_ticks_msec()) * 0.005 + fi.pos.x * 0.06) * 2.5
		elif fi.state == "airborne":
			fi.vel.y += 280.0 * dt
			fi.pos += fi.vel * dt
			if fi.pos.y >= water_y + 8.0 and fi.vel.y > 0.0:
				fi.state = "swim"
				fi.pos.y = water_y + 10.0
				fi.vel = Vector2(24.0 if randf() > 0.5 else -24.0, 0.0)
	for ur in urchins:
		if ur.respawn > 0.0:
			ur.respawn = maxf(0.0, ur.respawn - dt)
			continue
		ur.phase += dt * 2.2
		ur.pos = ur.home + Vector2(sin(ur.phase) * 14.0, cos(ur.phase * 1.4) * 2.5)
		if ur.prime >= 0.0:
			ur.prime -= dt
			if ur.prime <= 0.0:
				_detonate_urchin(ur)

func _detonate_urchin(ur: Dictionary) -> void:
	ur.prime = -1.0
	ur.respawn = 3.2
	if is_instance_valid(room_root):
		_pixel_fx.play(room_root, &"shrimp_hard_hitstop", ur.pos)
	if is_instance_valid(player):
		player.sound("shrimp_shoot_hard", 2.0)
		var p_rect: Rect2 = player.call("body_rect")
		if p_rect.get_center().distance_to(ur.pos) <= 38.0:
			var away: Vector2 = (p_rect.get_center() - ur.pos).normalized()
			player.velocity = away * 155.0 + Vector2(0.0, -90.0)
			player._hurt(2, "urchin_bomb", false)

func _step_boss(dt: float) -> void:
	if state == "satisfied":
		head_pos = head_pos.lerp(pipe_pos + Vector2(-24.0, 0.0), minf(1.0, dt * 4.0))
		return
	if not is_instance_valid(player):
		return
	var p_rect: Rect2 = player.call("body_rect")
	var p_center: Vector2 = p_rect.get_center()
	var player_in := arena.grow(-10.0).has_point(p_center)
	var airborne: Variant = _find_airborne_fish()
	if state == "idle":
		var idle_goal := pipe_pos + Vector2(22.0, clampf(p_center.y - pipe_pos.y, -14.0, 14.0) * 0.35)
		head_pos = head_pos.lerp(idle_goal, minf(1.0, dt * 5.0))
		cooldown -= dt
		if (player_in or airborne != null) and cooldown <= 0.0:
			state = "telegraph"
			state_t = 0.22 if airborne != null else 0.48
			lunge_target = airborne.pos if airborne != null else p_center
			if _pipe_light != null:
				_pipe_light.energy = 1.05
			player.sound("whale_ghost_roar", -4.0)
	elif state == "telegraph":
		head_pos = head_pos.lerp(pipe_pos + Vector2(10.0, 0.0), minf(1.0, dt * 8.0))
		state_t -= dt
		if airborne != null:
			lunge_target = airborne.pos
		if state_t <= 0.0:
			state = "lunge"
			state_t = 0.56
			lunge_target.x = clampf(lunge_target.x, pipe_pos.x + 48.0, arena.end.x - 30.0)
			lunge_target.y = clampf(lunge_target.y, arena.position.y + 32.0, water_y - 6.0)
	elif state == "lunge":
		var dest := lunge_target - Vector2(28.0, 0.0)
		head_pos = head_pos.move_toward(dest, 460.0 * dt)
		state_t -= dt
		var beak_rect := Rect2(head_pos + Vector2(-4.0, -14.0), Vector2(44.0, 28.0))
		for fi in fishes:
			if fi.state == "airborne" and beak_rect.grow(8.0).has_point(fi.pos):
				eat_fish(fi)
				return
		if player_in and player.body_rect().intersects(Rect2(head_pos + Vector2(2.0, -10.0), Vector2(34.0, 20.0))):
			player.velocity = Vector2(120.0, -90.0)
			player._hurt(2, "pelican", false)
			state = "retract"
			state_t = 0.72
		elif state_t <= 0.0 or head_pos.distance_to(dest) < 4.0:
			state = "retract"
			state_t = 0.65
	elif state == "retract":
		if _pipe_light != null:
			_pipe_light.energy = lerpf(_pipe_light.energy, 0.65, minf(1.0, dt * 5.0))
		head_pos = head_pos.lerp(pipe_pos + Vector2(18.0, 0.0), minf(1.0, dt * 6.5))
		state_t -= dt
		if state_t <= 0.0:
			state = "idle"
			cooldown = 0.75

func eat_fish(fi: Dictionary) -> void:
	fi.state = "respawn"
	fi.respawn = 1.6
	fed_count += 1
	if is_instance_valid(player):
		player.sound("hippo_eat_orange")
	if fed_count >= fish_needed:
		state = "satisfied"
		if _pipe_light != null:
			_pipe_light.color = Color("#4de0c8")
		if not badge_taken:
			badge_active = true
			badge_pos = Vector2(lerpf(pipe_pos.x, arena.end.x, 0.58), water_y - 22.0)
		if is_instance_valid(player):
			player.sound("altar_save_chime")
	else:
		state = "retract"
		state_t = 0.78

func _find_airborne_fish() -> Variant:
	for fi in fishes:
		if fi.state == "airborne":
			return fi
	return null

func set_already_won() -> void:
	fed_count = fish_needed
	state = "satisfied"
	badge_active = false
	badge_taken = true
	head_pos = pipe_pos + Vector2(-24.0, 0.0)
	if _pipe_light != null:
		_pipe_light.color = Color("#4de0c8")

func _step_badge(_dt: float) -> void:
	if not badge_active or badge_taken or not is_instance_valid(player):
		return
	var pick := Rect2(badge_pos - Vector2(10, 10), Vector2(20, 20))
	if player.body_rect().intersects(pick):
		badge_active = false
		badge_taken = true
		badge_collected.emit(channel)

func _draw() -> void:
	for fi in fishes:
		if fi.state != "respawn":
			draw_texture(_tex_fish, fi.pos - Vector2(7, 4), Color.WHITE)
	for ur in urchins:
		if ur.respawn <= 0.0:
			draw_texture(_tex_urchin1 if ur.prime >= 0.0 else _tex_urchin0, ur.pos - Vector2(7, 7))
	if state != "satisfied" or head_pos.x > pipe_pos.x - 16.0:
		var neck_start := pipe_pos + Vector2(4.0, 4.0)
		var neck_end := head_pos + Vector2(-8.0, 2.0)
		for s in 8:
			var p := neck_start.lerp(neck_end, float(s) / 7.0)
			draw_rect(Rect2(roundf(p.x - 5), roundf(p.y - 5), 11, 11), Color("#070d19"))
			draw_rect(Rect2(roundf(p.x - 4), roundf(p.y - 4), 9, 9), Color("#9fb6c4"))
		draw_texture(_tex_peli1 if state in ["telegraph", "lunge"] else _tex_peli0, head_pos - Vector2(14, 16))
		if state in ["telegraph", "lunge"]:
			# 探头蓄力/突袭时加猩红瞳孔闪光增强下水道压迫感
			draw_rect(Rect2(roundf(head_pos.x + 2.0), roundf(head_pos.y - 8.0), 3.0, 2.0), Color("#ff3b5c"))
	draw_texture(_tex_pipe, pipe_pos - Vector2(12, 34))
	for i in fish_needed:
		var pip := pipe_pos + Vector2(-4.0, -24.0 + float(i) * 7.0)
		draw_rect(Rect2(pip, Vector2(4, 4)), Color("#050912"))
		draw_rect(Rect2(pip + Vector2(1, 1), Vector2(2, 2)), Color("#64f4ff") if i < fed_count else Color("#24394d"))
	if badge_active and not badge_taken:
		var bob := roundf(sin(float(Time.get_ticks_msec()) * 0.006) * 2.0)
		draw_texture(_tex_badge, badge_pos - Vector2(7, 7 - bob))
