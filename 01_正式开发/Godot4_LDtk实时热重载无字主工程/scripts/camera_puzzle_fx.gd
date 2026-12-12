extends Node
## K18 摄像机谜题三件套：GazeEye（移镜凝视深渊眼）、ShyGate（离屏害羞门）、EchoMimic（屏外镜像替身生物）。

const EYE_SOCKET := preload("res://assets/environment/parallax/act5_brain/abyss_eye_socket.png")
const EYE_PUPIL := preload("res://assets/environment/parallax/act5_brain/abyss_eye_pupil.png")
const HIPPO_SHEET := preload("res://assets/sprites/hippo_base_sheet.png")
const DoorGateFX := preload("res://scripts/door_gate_fx.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

class GazeEyeNode extends Node2D:
	signal gaze_activated(channel: String)
	const WHALE_EYE := preload("res://scripts/act1_whale_eye.gdshader")
	var _whale_material: ShaderMaterial
	var _gaze := Vector2.ZERO
	var _age := 0.0
	var channel := ""
	var gaze_seconds := 0.50
	var charge := 0.0
	var activated := false
	var _socket: Sprite2D
	var _pupil: Sprite2D
	var _light: PointLight2D

	func configure(ch: String, hold_s := 0.50) -> void:
		channel = ch
		gaze_seconds = maxf(0.15, hold_s)
		z_index = 2
		_socket = Sprite2D.new()
		_socket.texture = EYE_SOCKET
		_socket.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_socket.scale = Vector2(0.45, 0.45)
		add_child(_socket)
		_pupil = Sprite2D.new()
		_pupil.texture = EYE_PUPIL
		_pupil.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_pupil.scale = Vector2(0.45, 0.45)
		add_child(_pupil)
		_light = PointLight2D.new()
		_light.texture = Atmosphere.light_texture()
		_light.texture_scale = 0.85
		_light.color = Color("#5ae8ff")
		_light.energy = 0.35
		_light.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(_light)

	var _alternate_art := false

	func use_alternate_art(art: Node2D) -> void:
		_alternate_art = true
		_socket.hide()
		_pupil.hide()
		add_child(art)

	func use_whale_eye() -> void:
		var mount := Node2D.new()
		var surface := ColorRect.new()
		surface.size = Vector2(48, 32)
		surface.position = -surface.size * 0.5
		surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_whale_material = ShaderMaterial.new()
		_whale_material.shader = WHALE_EYE
		surface.material = _whale_material
		mount.add_child(surface)
		use_alternate_art(mount)

	func tick_gaze(cam_rect: Rect2, cam_panned: bool, dt: float, look_target: Vector2 = Vector2.INF, single_screen_gaze := false) -> void:
		if _whale_material != null:
			# 岩壁鲸眼只追视玩家。使用游戏时钟，暂停时眼睑和瞳孔一起停下。
			_age += dt
			var focus := look_target if look_target.is_finite() else cam_rect.get_center()
			var direction := (focus - global_position) / Vector2(130, 135)
			_gaze = _gaze.lerp(direction.limit_length(), 1.0 - exp(-7.33 * dt))
			var blink := maxf(0.0, 1.0 - absf(fposmod(_age, 5.3) - 2.65) / 0.117)
			_whale_material.set_shader_parameter("gaze", _gaze)
			_whale_material.set_shader_parameter("blink", blink)
			_whale_material.set_shader_parameter("phase", _age)
			return
		var target := look_target if (single_screen_gaze and look_target.is_finite()) else cam_rect.get_center()
		var delta := target - global_position
		var offset := delta.normalized() * minf(3.0, delta.length() * 0.03) if delta.length() > 1.0 else Vector2.ZERO
		if _pupil != null:
			_pupil.position = offset
		# 通道为空时仅作为活眼氛围（如巨鲸雕塑之眼随主角转动），不蓄力不锁门
		if channel.is_empty():
			return
		var in_cam := cam_rect.grow(-20.0).has_point(global_position)
		var focused := in_cam and delta.length() < 120.0 and (cam_panned or (not _alternate_art and charge > 0.0))
		if not activated:
			if focused:
				charge = minf(1.0, charge + dt / gaze_seconds)
				if charge >= 1.0:
					activated = true
					gaze_activated.emit(channel)
			else:
				charge = maxf(0.0, charge - dt * 1.4)
		var glow := 1.0 if activated else charge
		if _pupil != null:
			_pupil.modulate = Color(0.75, 0.82, 1.0).lerp(Color(0.38, 1.0, 1.0), glow)
		if _light != null:
			_light.energy = 0.30 + glow * 0.85
		queue_redraw()

	func _draw() -> void:
		var g := 1.0 if activated else charge
		if g > 0.05 and not _alternate_art:
			draw_arc(Vector2.ZERO, 13.0, -PI * 0.5, -PI * 0.5 + TAU * g, 20, Color(0.32, 0.96, 1.0, 0.85), 1.5)

class ShyGateNode extends StaticBody2D:
	var box_size := Vector2(16, 48)
	var is_open := false
	var _shape: CollisionShape2D
	var _art: DoorGateFX.GateArt
	var _fade: Tween
	var _open_amount := 0.0

	func configure(sz: Vector2) -> void:
		box_size = sz
		collision_layer = 1
		collision_mask = 0
		z_index = 2
		_shape = CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = sz
		_shape.shape = rect
		add_child(_shape)
		_art = DoorGateFX.GateArt.new()
		_art.configure(sz, true)
		_art.z_index = 0
		add_child(_art)

	func tick_visibility(cam_rect: Rect2, player: Node2D) -> void:
		# 只要还在镜头画面内就紧闭；移开镜头把门推出视野外，它才悄悄开启！
		var seen := cam_rect.grow(4.0).has_point(global_position)
		var should_open := not seen
		if should_open != is_open:
			is_open = should_open
			collision_layer = 0 if is_open else 1
			if _fade != null:
				_fade.kill()
			if is_open:
				_fade = create_tween()
				_fade.tween_method(_set_open_amount, _open_amount, 1.0, 0.18)
				if is_instance_valid(player) and player.has_method("sound"):
					player.sound("gate_open")
			else:
				_set_open_amount(0.0)

	func _set_open_amount(amount: float) -> void:
		_open_amount = amount
		_art.modulate.a = 1.0 - amount
		_art.visible = amount < 1.0
		queue_redraw()

	func draw_mirror_foreground(canvas: Node2D, center: Vector2, pixel_scale: Vector2) -> void:
		var projection := Transform2D(0.0, pixel_scale, 0.0, center)
		canvas.draw_set_transform_matrix(projection * _art.transform)
		if _art.visible:
			_art.draw_shy_foreground(canvas)
		canvas.draw_set_transform_matrix(projection)
		_draw_frame(canvas)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

	func _draw() -> void:
		_draw_frame(self)

	func _draw_frame(canvas: Node2D) -> void:
		if _open_amount <= 0.0:
			return
		var origin := -box_size * 0.5
		var color := Color(0.83, 0.48, 0.78, 0.23 * _open_amount)
		for y in range(0, roundi(box_size.y), 4):
			var height := minf(2.0, box_size.y - y)
			canvas.draw_rect(Rect2(origin + Vector2(0, y), Vector2(1, height)), color)
			canvas.draw_rect(Rect2(origin + Vector2(box_size.x - 1, y), Vector2(1, height)), color)
		for x in range(1, roundi(box_size.x) - 1, 4):
			var width := minf(2.0, box_size.x - 1 - x)
			canvas.draw_rect(Rect2(origin + Vector2(x, 0), Vector2(width, 1)), color)
			canvas.draw_rect(Rect2(origin + Vector2(x, box_size.y - 1), Vector2(width, 1)), color)

class EchoMimicNode extends CharacterBody2D:
	const ECHO_CYAN := Color("#46f0ff")
	const SHY_PINK := Color("#ff52a8")
	const SCATTER_SECONDS := 0.45
	const GAZE_SECONDS := 0.35
	const REVEAL_SECONDS := 0.55
	const EYE_OFFSET := Vector2(0, -9)
	const EYE_PIXELS := ["..###..", ".#+++#.", "#+++++#", ".#+++#.", "..###.."]
	const BLOCK_SPARK := ["..#..", ".#.#.", "#.+.#", ".#.#.", "..#.."]

	var invert_x := false
	var shy := false
	var shy_occlusion := false
	var preview_time := -1.0
	var _shy_alpha := 1.0
	var _player: Node2D
	var _room: Node2D
	var _sprite: Sprite2D
	var _light: PointLight2D
	var _last_jump_seq := 0
	var _last_shot_seq := 0
	var _pulse := 0.0
	var _facing := 1
	var _sight_blocked := false
	var _last_block_pos := Vector2.INF
	var _block_flash_pos := Vector2.INF
	var _scatter_origin := Vector2.ZERO
	var _gaze_origin := Vector2.ZERO
	var _scatter_remaining := 0.0
	var _gaze_remaining := 0.0
	var _reveal_remaining := 0.0

	func configure(hero: Node2D, owner_room: Node2D, mirror_x := false, is_shy := false, allow_cover := false) -> void:
		_player = hero
		_room = owner_room
		invert_x = mirror_x
		shy = is_shy
		shy_occlusion = allow_cover
		_shy_alpha = 0.0 if shy else 1.0
		add_to_group("echo_mimic")
		collision_layer = 0 if shy else 16
		collision_mask = 1
		z_index = 2
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(12, 14)
		col.shape = shape
		col.position = Vector2(0, -7)
		add_child(col)
		_sprite = Sprite2D.new()
		_sprite.texture = HIPPO_SHEET
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(0, 0, 32, 32)
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.scale = Vector2(0.5, 0.5)
		_sprite.position = Vector2(0, -8)
		_sprite.modulate = Color(0.45, 0.96, 1.0, 0.90 * _shy_alpha)
		add_child(_sprite)
		_light = PointLight2D.new()
		_light.texture = Atmosphere.light_texture()
		_light.texture_scale = 2.25 if shy else 0.75
		_light.color = ECHO_CYAN
		_light.energy = 0.0 if shy else 0.52
		_light.blend_mode = Light2D.BLEND_MODE_ADD
		_light.position = Vector2(0, -8)
		add_child(_light)
		if is_instance_valid(_player):
			_last_jump_seq = int(_player.mimic_jump_seq)
			_last_shot_seq = int(_player.mimic_shot_seq)

	# 普通房整体判定。屏切地图以设计时的 32×18 格为一区，与移镜和缩放无关。
	func _shares_region() -> bool:
		if str(_room.settings.get("camera_mode", "auto")).to_lower() != "snap":
			return true
		const REGION := Vector2(32 * 16, 18 * 16)
		var feet := _room.to_local(_player.global_position) + Vector2.UP
		var origin := (feet.max(Vector2.ZERO) / REGION).floor() * REGION
		# 替身跨界时连同半个身位一起收起，避免在屏边露出半截。
		var body := Rect2(position - Vector2(8, 16), Vector2(16, 16))
		return Rect2(origin, REGION).intersects(body)

	func _hero_eye() -> Vector2:
		return _player.body_rect().get_center() + Vector2.UP * 2

	func in_sight() -> bool:
		_sight_blocked = false
		if shy and not shy_occlusion:
			return _shares_region()
		# 遮挡谜题按眼睛间射线判定。实墙、箱子和实体方块挡视线。
		# 移镜只移动观察者。跨屏近距离也需检查实墙遮挡。
		var main_scene := get_tree().current_scene
		if main_scene != null and main_scene.has_method("camera_world_rect"):
			var normal_view: Rect2 = main_scene.camera_world_rect(true)
			if not normal_view.grow(6.0).has_point(global_position) and global_position.distance_to(_player.global_position) >= 220.0:
				return false
		var ignored: Array[RID] = [get_rid(), (_player as PhysicsBody2D).get_rid()]
		var ray := PhysicsRayQueryParameters2D.create(global_position + EYE_OFFSET, _hero_eye(), 1, ignored)
		ray.hit_from_inside = true
		var space := get_world_2d().direct_space_state
		var hit := space.intersect_ray(ray)
		while not hit.is_empty() and hit.collider.is_in_group("one_way"):
			ignored.append(hit.rid)
			ray.exclude = ignored
			hit = space.intersect_ray(ray)
		_sight_blocked = not hit.is_empty()
		if _sight_blocked:
			_last_block_pos = hit.position
		return not _sight_blocked

	func _conceal(dt: float) -> void:
		if collision_layer != 0:
			_reveal_remaining = 0.0
			_scatter_origin = global_position + EYE_OFFSET
			_scatter_remaining = SCATTER_SECONDS
			if shy_occlusion:
				_gaze_origin = _hero_eye()
				_gaze_remaining = GAZE_SECONDS
		_shy_alpha = move_toward(_shy_alpha, 0.0, dt * 6.0) if shy_occlusion else 0.0
		_sprite.modulate.a = 0.90 * _shy_alpha
		_light.energy = 0.95 * _shy_alpha
		collision_layer = 0
		_last_jump_seq = int(_player.mimic_jump_seq)
		_last_shot_seq = int(_player.mimic_shot_seq)
		_pulse = 0.0
		velocity.x = 0.0
		queue_redraw()

	func _physics_process(dt: float) -> void:
		if not is_instance_valid(_player):
			return
		_scatter_remaining = maxf(0.0, _scatter_remaining - dt)
		_gaze_remaining = maxf(0.0, _gaze_remaining - dt)
		_reveal_remaining = maxf(0.0, _reveal_remaining - dt)
		if shy and in_sight():
			_conceal(dt)
			return
		if shy and shy_occlusion and collision_layer == 0 and _sight_blocked:
			_start_cover_reveal()
		_shy_alpha = move_toward(_shy_alpha, 1.0, dt * 6.0)
		collision_layer = 16
		_sprite.modulate.a = 0.90 * _shy_alpha
		var mx: int = int(_player.mimic_move_x)
		if invert_x:
			mx = -mx
		var walk_spd := 4.8 * 16.0
		if _player.cfg is Dictionary and _player.cfg.has("movement"):
			walk_spd = float(_player.cfg.movement.walk_speed) * float(_player.tile)
		velocity.x = float(mx) * walk_spd
		if mx != 0:
			_facing = mx
			_sprite.flip_h = _facing < 0
		# 实时模仿主角跳跃
		var jseq: int = int(_player.mimic_jump_seq)
		if jseq != _last_jump_seq:
			_last_jump_seq = jseq
			if is_on_floor():
				var jspd := 13.8 * 16.0
				if _player.cfg is Dictionary and _player.cfg.has("movement"):
					jspd = float(_player.cfg.movement.jump_speed) * float(_player.tile)
				velocity.y = -jspd
				_pulse = 1.0
		# 实时模仿主角虾炮共鸣（可在另一个房间点亮紫烛或震动水池！）
		var sseq: int = int(_player.mimic_shot_seq)
		if sseq != _last_shot_seq:
			_last_shot_seq = sseq
			var sdir: Vector2 = _player.mimic_shot_dir
			if invert_x:
				sdir.x = -sdir.x
			_pulse = 1.0
			if is_instance_valid(_room) and _room.has_method("on_shot"):
				_room.on_shot(null, global_position + Vector2(0, -7) + sdir * 20.0)
		var grav := 40.0 * 16.0
		var max_fall := 16.0 * 16.0
		if _player.cfg is Dictionary and _player.cfg.has("movement"):
			grav = float(_player.cfg.movement.gravity) * float(_player.tile)
			max_fall = float(_player.cfg.movement.fall_speed) * float(_player.tile)
		velocity.y = minf(max_fall, velocity.y + grav * dt)
		move_and_slide()
		# 替身不会随出口切房，脚底不能走出左右边界；跌穿底部出口则回到起点。
		if is_instance_valid(_room) and _room.level.has("pxWid"):
			position.x = clampf(position.x, 6.0, float(_room.level.pxWid) - 6.0)
			if position.y > float(_room.level.pxHei) + 14.0:
				position = get_meta("origin")
				velocity = Vector2.ZERO
		# 替身自己在这一帧跨界，也须在绘制和下一次压板结算前隐藏。
		if shy and not shy_occlusion and _shares_region():
			_conceal(dt)
			return
		_pulse = maxf(0.0, _pulse - dt * 3.0)
		if _light != null:
			var base_e := 0.95 if shy else 0.48
			var reveal_glow := 0.30 * (_reveal_remaining / REVEAL_SECONDS)
			_light.energy = (base_e + _pulse * 0.55 + reveal_glow) * _shy_alpha
		queue_redraw()

	func _start_cover_reveal() -> void:
		_scatter_remaining = 0.0
		_gaze_remaining = 0.0
		_reveal_remaining = REVEAL_SECONDS
		_block_flash_pos = Vector2.INF
		var main_scene := get_tree().current_scene
		if main_scene != null and main_scene.has_method("camera_world_rect"):
			var view: Rect2 = main_scene.camera_world_rect()
			if view.grow(8.0).has_point(_last_block_pos):
				# 保留现身当帧的交点，避免之后的射线更新拖动星光。
				_block_flash_pos = _last_block_pos

	func _draw() -> void:
		var t := preview_time if preview_time >= 0.0 else Time.get_ticks_msec() * 0.001
		var reveal := _reveal_remaining / REVEAL_SECONDS
		if _shy_alpha >= 0.05:
			var radius := 8.0 + sin(t * 4.0) * 1.2 + _pulse * 7.0 + reveal * 3.0
			var ring := Color(ECHO_CYAN, (0.35 + _pulse * 0.45 + reveal * 0.18) * _shy_alpha)
			for i in 20:
				var offset := Vector2.from_angle(TAU * i / 20.0) * radius
				_draw_pixel(Vector2(0, -7) + offset, ring)
		if shy and shy_occlusion and collision_layer == 0 and is_instance_valid(_player):
			_draw_hidden_hint(t)
		if _scatter_remaining > 0.0:
			_draw_transition_particles(to_local(_scatter_origin), _scatter_remaining / SCATTER_SECONDS, false)
		if _gaze_remaining > 0.0:
			_draw_gaze_hint()
		if reveal > 0.0:
			_draw_transition_particles(EYE_OFFSET, reveal, true)
			if _block_flash_pos.is_finite():
				_draw_block_flash(to_local(_block_flash_pos), reveal)

	func _draw_pixel(at: Vector2, color: Color, size := 1.0) -> void:
		draw_rect(Rect2(at.round(), Vector2.ONE * size), color)

	func _draw_hidden_hint(t: float) -> void:
		var breath := 0.5 + 0.5 * sin(t * 2.8)
		var trace := Color(ECHO_CYAN, lerpf(0.19, 0.34, breath))
		for x in range(-6, 7, 4):
			_draw_pixel(Vector2(x, -15), trace)
			_draw_pixel(Vector2(x, -1), trace)
		for side in [-1, 1]:
			for y in [-12, -8, -4]:
				_draw_pixel(Vector2(side * 8, y), trace)
			_draw_pixel(Vector2(side * 7, -14), trace)
			_draw_pixel(Vector2(side * 7, -2), trace)
		var eye_origin := Vector2(-3, -22)
		var eye_center := eye_origin + Vector2(3, 2)
		var look := (to_local(_hero_eye()) - eye_center).normalized().round()
		var rim := Color(ECHO_CYAN, lerpf(0.65, 0.84, breath))
		var eye_fill := Color("#133749")
		for y in 5:
			for x in 7:
				var pixel: String = EYE_PIXELS[y][x]
				if pixel != ".":
					_draw_pixel(eye_origin + Vector2(x, y), rim if pixel == "#" else eye_fill)
		_draw_pixel(eye_center + look, SHY_PINK)

	func _draw_transition_particles(center: Vector2, remaining: float, gathering: bool) -> void:
		var travel := remaining if gathering else 1.0 - remaining * remaining
		var opacity := sin(PI * remaining) * 0.85 if gathering else remaining * 0.90
		for i in 8:
			var dir := Vector2.from_angle(TAU * (i + 0.25) / 8.0)
			var radius := 3.0 + travel * (8.0 + float(i % 3) * 3.0)
			var color := ECHO_CYAN if gathering or i % 2 == 0 else SHY_PINK
			_draw_pixel(center + dir * radius, Color(color, opacity), 2.0 if i % 4 == 0 else 1.0)

	func _draw_gaze_hint() -> void:
		var from := to_local(_gaze_origin)
		var toward := to_local(_scatter_origin) - from
		var length := toward.length()
		var step := toward.normalized() * 5.0
		var fade := _gaze_remaining / GAZE_SECONDS
		var color := Color(SHY_PINK, 0.65 * fade * fade)
		for i in range(1, floori((length - 3.0) / 5.0) + 1):
			_draw_pixel(from + step * i, color)

	func _draw_block_flash(center: Vector2, fade: float) -> void:
		for y in 5:
			for x in 5:
				var pixel: String = BLOCK_SPARK[y][x]
				if pixel != ".":
					var alpha := fade if pixel == "+" else fade * 0.78
					_draw_pixel(center + Vector2(x - 2, y - 2), Color(ECHO_CYAN, alpha))
