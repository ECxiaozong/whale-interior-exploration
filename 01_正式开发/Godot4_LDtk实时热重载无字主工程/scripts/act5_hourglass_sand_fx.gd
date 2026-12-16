extends Node2D
## 第五幕水晶记忆沙漏（A5_23）：
## 1) 高级水晶玻璃材质外壁：光滑双曲吹制玻璃轮廓 + 高光折射带 + 金属卡箍 + 上界珍珠海蓝/下界深渊绯晶；
## 2) 奔涌双界流沙：贴合玻璃内壁的凹面沙池 + 24px 满颈三层错速流沙（上向下 ↓ / 下向上 ↑）；
## 3) 自由陷沙跨镜互动：触沙缓慢随流越过 mirror_y 自动翻面，任意时刻可按跳跃脱出或在沙池内左右游出，绝不卡死。

const UPPER_SAND: Array[Color] = [
	Color("#fff6d6"),
	Color("#f0d48c"),
	Color("#d4a454"),
	Color("#9b6d32"),
]
const LOWER_SAND: Array[Color] = [
	Color("#ffd8ca"),
	Color("#f08d7e"),
	Color("#c8495b"),
	Color("#7d1f36"),
]
const BAYER2 := [[0, 2], [3, 1]]
const SINK_SPEED := 56.0
const STEER_SPEED := 110.0
const JUMP_OUT_SPEED := 225.0
const UPPER_POOL_TOP := 168
const UPPER_POOL_BOT := 288
const LOWER_POOL_TOP := 288
const LOWER_POOL_BOT := 408
const GLASS_TOP_Y := 144
const GLASS_BOT_Y := 432

class ForegroundGlass extends Node2D:
	var owner_fx: Node2D
	func _draw() -> void:
		if owner_fx != null:
			owner_fx.draw_foreground_glass(self)

var _room: Node2D
var _player: CharacterBody2D
var _axis_y := 288.0
var _center_x := 256.0
var _time := 0.0
var _fg: ForegroundGlass

# 陷沙跨镜状态：0=未陷沙，+1=上->下，-1=下->上
var _transport_dir := 0
var _flipped_this_trip := false
var _exit_lock_side := 0
var _reenter_cooldown := 0.0

static func mount(room: Node2D, grid: Node2D, hero: CharacterBody2D, mirror_y: float) -> Node2D:
	var fx := new()
	fx.name = "Act5HourglassSandFX"
	fx.setup(room, grid, hero, mirror_y)
	room.add_child(fx)
	return fx

func setup(room: Node2D, _grid: Node2D, hero: CharacterBody2D, mirror_y: float) -> void:
	_room = room
	_player = hero
	_axis_y = mirror_y
	_center_x = 256.0
	z_index = -1
	texture_filter = TEXTURE_FILTER_NEAREST
	process_physics_priority = 5
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	_fg = ForegroundGlass.new()
	_fg.name = "HourglassCrystalOverlay"
	_fg.owner_fx = self
	_fg.z_index = 20
	_fg.texture_filter = TEXTURE_FILTER_NEAREST
	_fg.material = unlit
	add_child(_fg)
	queue_redraw()

func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.set_meta("hourglass_sand_immersed", false)

# 优雅吹制水晶沙漏的平滑半宽曲线（细颈紧致，上下留足与石壁的呼吸空余）
func _glass_half_w(py: float) -> int:
	var d := absf(py - _axis_y)
	if d <= 6.0:
		return 16 # 短促紧致的 2 格镜轴细颈
	if d <= 108.0:
		var t := (d - 6.0) / 102.0
		var s := pow(t, 0.82) * (1.28 - 0.28 * t)
		s = clampf(s, 0.0, 1.0)
		return int(roundf(16.0 + s * 88.0)) & ~1
	var u := clampf((d - 108.0) / 36.0, 0.0, 1.0)
	var cap_w := lerpf(104.0, 96.0, u * u)
	return int(roundf(cap_w)) & ~1

func _in_upper_sand(pt: Vector2) -> bool:
	if pt.y >= float(UPPER_POOL_TOP) and pt.y <= float(UPPER_POOL_BOT):
		var hw := float(_glass_half_w(pt.y) - 6)
		return absf(pt.x - _center_x) <= hw
	return absf(pt.x - _center_x) <= 15.0 and pt.y > float(UPPER_POOL_BOT) and pt.y <= _axis_y - 2.0

func _in_lower_sand(pt: Vector2) -> bool:
	if pt.y >= float(LOWER_POOL_TOP) and pt.y <= float(LOWER_POOL_BOT):
		var hw := float(_glass_half_w(pt.y) - 6)
		return absf(pt.x - _center_x) <= hw
	return absf(pt.x - _center_x) <= 15.0 and pt.y >= _axis_y + 2.0 and pt.y < float(LOWER_POOL_TOP)

func _read_move_x() -> float:
	var r := 1.0 if (Input.is_action_pressed("wr_right") or Input.is_action_pressed("ui_right")) else 0.0
	var l := 1.0 if (Input.is_action_pressed("wr_left") or Input.is_action_pressed("ui_left")) else 0.0
	return r - l

func _wants_jump_out() -> bool:
	return (Input.is_action_just_pressed("wr_jump")
		or Input.is_action_just_pressed("ui_accept")
		or bool(_player.get("_jump_requested")))

func _physics_process(dt: float) -> void:
	if _room == null or _room.exiting or not is_instance_valid(_player):
		return
	_reenter_cooldown = maxf(0.0, _reenter_cooldown - dt)
	var center: Vector2 = _player.body_rect().get_center()

	# 浮出保护：离开刚浮出的那一侧沙池后才允许再次吸入
	if _exit_lock_side == 1 and not _in_upper_sand(center):
		_exit_lock_side = 0
	elif _exit_lock_side == -1 and not _in_lower_sand(center):
		_exit_lock_side = 0

	if _transport_dir == 0:
		_player.set_meta("hourglass_sand_immersed", false)
		if _reenter_cooldown <= 0.0:
			if _player.gravity_sign > 0.0 and _exit_lock_side != 1 and _in_upper_sand(center):
				_start_transport(1)
			elif _player.gravity_sign < 0.0 and _exit_lock_side != -1 and _in_lower_sand(center):
				_start_transport(-1)
		return

	# === 允许玩家随时按跳跃脱出流沙，绝不卡死！ ===
	if _wants_jump_out():
		_jump_out_of_sand()
		return

	# === 陷沙缓慢流动穿越中 ===
	_player.set_meta("hourglass_sand_immersed", true)
	var dir_f := float(_transport_dir)
	var move_x := _read_move_x()
	var in_neck := absf(center.y - _axis_y) <= 44.0

	var next_x := _player.position.x
	if in_neck:
		# 在狭窄玻璃细颈内自动居中，允许极微幅左右微调
		next_x = move_toward(next_x, _center_x + move_x * 3.0, 140.0 * dt)
	else:
		# 在宽沙池内允许玩家自由左右游出，不按方向时轻柔向中心漏斗汇聚
		if absf(move_x) > 0.1:
			next_x += move_x * STEER_SPEED * dt
		else:
			next_x = move_toward(next_x, _center_x, 52.0 * dt)

	var next_y := _player.position.y + dir_f * SINK_SPEED * dt
	_player.position = Vector2(next_x, next_y)
	_player.velocity = Vector2(move_x * STEER_SPEED * 0.4, dir_f * SINK_SPEED * 0.25)
	_player.coyote = 0.18 # 陷沙时保持可跳土狼窗

	var new_center: Vector2 = _player.body_rect().get_center()

	# 如果玩家在宽沙池里主动左右游出了流沙区，立即干净释放控制权
	if not in_neck and not _in_upper_sand(new_center) and not _in_lower_sand(new_center):
		_release_cleanly(1 if new_center.y < _axis_y else -1, 0.35)
		return

	# 越过 mirror_y 血红镜轴时无缝翻转重力与明暗
	if not _flipped_this_trip and ((_transport_dir > 0 and new_center.y >= _axis_y) or (_transport_dir < 0 and new_center.y <= _axis_y)):
		_flipped_this_trip = true
		var new_sign := -1.0 if _transport_dir > 0 else 1.0
		if _room.brain_mirror != null:
			var old_cy := new_center.y
			_room.brain_mirror.apply_side(new_sign)
			var after_cy: float = _player.body_rect().get_center().y
			_player.position.y += old_cy - after_cy
			_player.sound("mirror_turn")
		new_center = _player.body_rect().get_center()

	# 抵达另一侧沙池出口时柔和浮出
	if _transport_dir > 0 and new_center.y >= float(LOWER_POOL_BOT):
		_finish_transport(-1)
	elif _transport_dir < 0 and new_center.y <= float(UPPER_POOL_TOP):
		_finish_transport(1)

func _start_transport(dir_y: int) -> void:
	_transport_dir = dir_y
	_flipped_this_trip = false
	_player.set_meta("hourglass_sand_immersed", true)
	_player.velocity = Vector2(0.0, float(dir_y) * SINK_SPEED * 0.25)
	_player.sound("shrimp_shoot_soft_muffled", -6.0)

func _jump_out_of_sand() -> void:
	var sign_y: float = _player.gravity_sign
	var move_x := _read_move_x()
	_transport_dir = 0
	_flipped_this_trip = false
	_exit_lock_side = 1 if sign_y > 0.0 else -1
	_reenter_cooldown = 0.45
	_player.set_meta("hourglass_sand_immersed", false)
	_player.set("_jump_requested", false)
	_player.velocity = Vector2(move_x * 135.0, -JUMP_OUT_SPEED * sign_y)
	_player.coyote = 0.0
	_player.sound("jump")

func _release_cleanly(side: int, cd: float) -> void:
	_transport_dir = 0
	_flipped_this_trip = false
	_exit_lock_side = side
	_reenter_cooldown = cd
	_player.set_meta("hourglass_sand_immersed", false)

func _finish_transport(arrived_side: int) -> void:
	_transport_dir = 0
	_flipped_this_trip = false
	_exit_lock_side = arrived_side
	_reenter_cooldown = 0.65
	_player.set_meta("hourglass_sand_immersed", false)
	# 给一个干脆的浮出初速 + 可立即二段/跳跃的土狼时间
	_player.velocity = Vector2(_read_move_x() * 90.0, -115.0 if arrived_side > 0 else 115.0)
	_player.coyote = 0.25

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _fg != null:
		_fg.queue_redraw()

func _hash2(ix: int, iy: int) -> int:
	var n := (ix * 374761393 + iy * 668265263) ^ 0x5bf03635
	n = ((n >> 13) ^ n) * 1274126177
	return (n >> 16) ^ n

func _draw() -> void:
	# 1) 玻璃腔体底层半透明折射底色
	_draw_glass_back_tint(GLASS_TOP_Y, int(_axis_y), true)
	_draw_glass_back_tint(int(_axis_y), GLASS_BOT_Y, false)
	# 2) 上下漏斗全部盛满流沙（直抵镜轴细颈）+ 中央高速明亮流沙芯（上向下 ↓ / 下向上 ↑）
	_draw_curved_sand_pool(UPPER_POOL_TOP, int(_axis_y), UPPER_SAND, true)
	_draw_curved_sand_pool(int(_axis_y), LOWER_POOL_BOT, LOWER_SAND, false)
	_draw_sand_stream(UPPER_POOL_TOP + 22, int(_axis_y), 1, UPPER_SAND)
	_draw_sand_stream(int(_axis_y), LOWER_POOL_BOT - 22, -1, LOWER_SAND)
	_draw_axis_confluence()

func _draw_glass_back_tint(y0: int, y1: int, is_upper: bool) -> void:
	var tint := Color(0.58, 0.88, 0.98, 0.11) if is_upper else Color(0.88, 0.30, 0.50, 0.13)
	var cx := int(_center_x)
	for py in range(y0, y1, 2):
		var hw := _glass_half_w(float(py)) - 4
		if hw > 4:
			draw_rect(Rect2(cx - hw, py, hw * 2, 2), tint)

func _draw_curved_sand_pool(y_min: int, y_max: int, pal: Array[Color], is_upper: bool) -> void:
	var span := maxf(1.0, float(y_max - y_min))
	var flow_step := int(floorf(_time * 16.0))
	var cx := int(_center_x)
	for py in range(y_min, y_max, 2):
		var inner_hw := _glass_half_w(float(py)) - 2
		if inner_hw < 4:
			continue
		var x0 := cx - inner_hw
		var x1 := cx + inner_hw
		for px in range(x0, x1, 2):
			var dx := absf(float(px + 1) - _center_x)
			var funnel_dip := int(roundf(maxf(0.0, 12.0 - dx * 0.16)))
			if is_upper:
				if py < y_min + funnel_dip:
					continue
			else:
				if py > y_max - 2 - funnel_dip:
					continue
			var depth := (float(py - (y_min + funnel_dip)) / span) if is_upper else (float((y_max - 2 - funnel_dip) - py) / span)
			depth = clampf(depth, 0.0, 1.0)
			var edge_dist := minf(float(px - x0), float(x1 - 2 - px))
			var shade := depth * 2.1 + (0.65 if edge_dist < 4.0 else 0.0)
			var bayer: float = float(BAYER2[(py >> 1) & 1][(px >> 1) & 1]) * 0.25
			var idx := clampi(int(floorf(shade + bayer)), 1, 3)
			var is_crest := (is_upper and py <= y_min + funnel_dip + 2) or (not is_upper and py >= y_max - 4 - funnel_dip)
			if is_crest:
				idx = 0 if (((px >> 1) + flow_step) % 3 != 0) else 1
			else:
				var inward := int(floorf(dx * 0.5)) + flow_step
				var drift_y := (py >> 1) - flow_step if is_upper else (py >> 1) + flow_step
				var h := _hash2(px >> 1, drift_y)
				if (h & 15) == 0 or ((inward + (py >> 1)) % 7 == 0 and (h & 3) == 0):
					idx = 0
				elif (h & 7) == 1:
					idx = maxi(1, idx - 1)
			draw_rect(Rect2(px, py, 2, 2), pal[idx])

func _draw_sand_stream(y_top: int, y_bottom: int, dir_y: int, pal: Array[Color]) -> void:
	var cx := int(_center_x)
	var slow_scroll := int(floorf(_time * 28.0)) * dir_y
	var mid_scroll := int(floorf(_time * 54.0)) * dir_y
	var fast_scroll := int(floorf(_time * 88.0)) * dir_y
	for py in range(y_top, y_bottom, 2):
		var dist_to_axis := absf(float(py) - _axis_y)
		var half_w := 12 if dist_to_axis > 22.0 else 10
		for ox in range(-half_w, half_w, 2):
			var px := cx + ox
			var col_idx := px >> 1
			var abs_ox := absi(ox)
			var sample_y := (py >> 1) - ((fast_scroll if abs_ox <= 3 else (mid_scroll if abs_ox <= 7 else slow_scroll)) >> 1)
			var h := _hash2(col_idx, sample_y)
			var streak := _hash2(col_idx, sample_y >> 1)
			var color_idx := 2
			if abs_ox <= 3:
				color_idx = 0 if ((h & 3) == 0 or (streak & 3) == 0) else 1
			elif abs_ox <= 7:
				color_idx = 0 if (h & 7) == 0 else (1 if (streak & 3) != 0 else 2)
			elif abs_ox <= 9:
				color_idx = 1 if (h & 3) == 0 else (2 if (streak & 3) != 0 else 3)
			else:
				if (h & 3) == 0:
					continue
				color_idx = 2 if (h & 1) == 0 else 3
			draw_rect(Rect2(px, py, 2, 2), pal[color_idx])
		var spark_h := _hash2((py >> 1) - (fast_scroll >> 1), 131 if dir_y > 0 else 257)
		if (spark_h & 3) == 0:
			var side_sign := -1 if ((spark_h >> 2) & 1) == 0 else 1
			var ox := side_sign * (10 + ((spark_h >> 3) & 1) * 2)
			draw_rect(Rect2(cx + ox, py, 2, 2), pal[0 if (spark_h & 16) == 0 else 1])

func _draw_axis_confluence() -> void:
	var cx := int(_center_x)
	var ay := int(_axis_y)
	var phase := int(floorf(_time * 22.0))
	draw_rect(Rect2(cx - 12, ay - 2, 24, 2), UPPER_SAND[0])
	draw_rect(Rect2(cx - 12, ay, 24, 2), LOWER_SAND[0])
	for i in range(8):
		var h := _hash2(i * 17 + phase, 19)
		var ox := ((h % 13) - 6) * 2
		draw_rect(Rect2(cx + ox, ay - 4, 2, 2), UPPER_SAND[0 if (i & 1) == 0 else 1])
		draw_rect(Rect2(cx - ox, ay + 2, 2, 2), LOWER_SAND[0 if (i & 1) == 0 else 1])

func draw_foreground_glass(canvas: Node2D) -> void:
	# 前景高级吹制水晶玻璃外壳（平滑弧边、双色棱线高光、斜向玻璃反光、古铜镶边环）
	var cx := int(_center_x)
	for py in range(GLASS_TOP_Y, GLASS_BOT_Y, 2):
		var is_upper := py < int(_axis_y)
		var hw := _glass_half_w(float(py))
		var outer_dark := Color("#163147") if is_upper else Color("#360b1c")
		var mid_rim := Color("#6bc5e6") if is_upper else Color("#d9577f")
		var inner_glint := Color("#ebfcff", 0.92) if is_upper else Color("#ffd9e8", 0.90)
		var spec_band := Color(0.92, 0.99, 1.0, 0.34) if is_upper else Color(1.0, 0.84, 0.91, 0.30)
		var diag_glint := Color(0.95, 1.0, 1.0, 0.22) if is_upper else Color(1.0, 0.86, 0.92, 0.18)

		# 左右对称 6px 厚水晶玻璃弧壁（2px 深轮廓 + 2px 琉璃中棱 + 2px 亮晶内缘）
		canvas.draw_rect(Rect2(cx - hw - 2, py, 2, 2), outer_dark)
		canvas.draw_rect(Rect2(cx - hw, py, 2, 2), mid_rim)
		canvas.draw_rect(Rect2(cx - hw + 2, py, 2, 2), inner_glint)

		canvas.draw_rect(Rect2(cx + hw, py, 2, 2), outer_dark)
		canvas.draw_rect(Rect2(cx + hw - 2, py, 2, 2), mid_rim)
		canvas.draw_rect(Rect2(cx + hw - 4, py, 2, 2), inner_glint)

		# 左侧弯曲高光弧带（吹制圆玻璃的立体反光！）
		if hw >= 28:
			var spec_x := cx - hw + 8
			canvas.draw_rect(Rect2(spec_x, py, 4, 2), spec_band)
			canvas.draw_rect(Rect2(spec_x + 6, py, 2, 2), diag_glint)
			# 右侧弱反光弧线
			canvas.draw_rect(Rect2(cx + hw - 10, py, 2, 2), diag_glint)

		# 细腻斜向玻璃反光丝（每 28px 一道极克制的像素反光）
		var diag_pos := ((py + int(floorf(_time * 4.0))) % 36)
		if diag_pos < 2 and hw >= 36:
			var gx := cx - hw + 18 + (py % 24)
			if gx + 12 < cx + hw - 14:
				canvas.draw_rect(Rect2(gx, py, 10, 2), diag_glint)

	# 顶部 / 镜腰 / 底部三道古铜金镶边金属卡箍，质感直接拉满
	_draw_brass_collar(canvas, GLASS_TOP_Y, _glass_half_w(float(GLASS_TOP_Y)) + 4, true)
	_draw_brass_collar(canvas, int(_axis_y) - 4, 20, true)
	_draw_brass_collar(canvas, int(_axis_y) + 2, 20, false)
	_draw_brass_collar(canvas, GLASS_BOT_Y - 4, _glass_half_w(float(GLASS_BOT_Y)) + 4, false)

	# 玩家陷在流沙中时叠加身前像素流沙颗粒
	if _transport_dir != 0 and is_instance_valid(_player):
		var rect: Rect2 = _player.body_rect()
		var pal := UPPER_SAND if rect.get_center().y < _axis_y else LOWER_SAND
		var step := int(floorf(_time * 48.0)) * _transport_dir
		var x0 := int(floorf(rect.position.x)) - 2
		var x1 := int(ceilf(rect.end.x)) + 2
		var y0 := int(floorf(rect.position.y))
		var y1 := int(ceilf(rect.end.y))
		for py in range(y0, y1, 2):
			for px in range(x0, x1, 2):
				var h := _hash2(px >> 1, (py >> 1) - (step >> 1))
				if (h & 7) == 0:
					canvas.draw_rect(Rect2(px, py, 2, 2), Color(pal[0 if (h & 16) == 0 else 1], 0.85))

func _draw_brass_collar(canvas: Node2D, y: int, hw: int, is_upper: bool) -> void:
	var cx := int(_center_x)
	var hi := Color("#f5dc99") if is_upper else Color("#e38b99")
	var mid := Color("#c4964d") if is_upper else Color("#9e3c53")
	var dark := Color("#5e3e1b") if is_upper else Color("#3d101f")
	canvas.draw_rect(Rect2(cx - hw, y, hw * 2, 2), hi)
	canvas.draw_rect(Rect2(cx - hw, y + 2, hw * 2, 2), mid)
	canvas.draw_rect(Rect2(cx - hw - 2, y, 2, 4), dark)
	canvas.draw_rect(Rect2(cx + hw, y, 2, 4), dark)
