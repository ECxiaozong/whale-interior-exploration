extends Node
## 第一幕深海生态与《动物井》式暗线视觉三件套（纯无字、零可见文本节点）：
## 1. RollingUrchinNode（滚动扎人海胆）：贴地滚动、碰墙/骨箱反弹、可滚下台阶触发开关/压板、碰主角扎伤弹退。
## 2. DarkPocketNode（暗线黑幕区）：复刻《动物井》厚岩体暗部与多暗线，平时纯黑仅露零星萤火微点，走入平滑淡开揭示暗道。
## 3. SunbeamNode（丁达尔斜射海面光柱）：巨鲸口腔微张门牙处斜射入深海的柔和光柱与浮游微尘。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

class RollingUrchinNode extends CharacterBody2D:
	var speed := 42.0
	var dir := 1.0
	var fall_off_ledge := true
	var _spin := 0.0
	var _vy := 0.0

	func configure(spd := 42.0, init_dir := 1.0, fall_ledge := true) -> void:
		speed = clampf(absf(spd), 12.0, 120.0)
		dir = -1.0 if init_dir < 0.0 else 1.0
		fall_off_ledge = fall_ledge
		z_index = 2
		collision_layer = 0
		collision_mask = 1
		add_to_group("rolling_urchin")
		set_meta("size", Vector2(14, 14))
		var col := CollisionShape2D.new()
		var circ := CircleShape2D.new()
		circ.radius = 6.5
		col.shape = circ
		add_child(col)
		var glow := PointLight2D.new()
		glow.texture = Atmosphere.light_texture()
		glow.texture_scale = 0.52
		glow.color = Color("#ff6cb8")
		glow.energy = 0.42
		glow.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(glow)

	func tick_urchin(dt: float, player: Node2D) -> void:
		_vy = minf(260.0, _vy + 520.0 * dt)
		var v_hit := move_and_collide(Vector2(0.0, _vy * dt))
		var grounded := v_hit != null
		if grounded:
			_vy = 0.0
		if grounded and not fall_off_ledge:
			var probe := PhysicsRayQueryParameters2D.create(
				global_position + Vector2(dir * 9.0, 2.0),
				global_position + Vector2(dir * 9.0, 12.0), 1, [get_rid()])
			if get_world_2d().direct_space_state.intersect_ray(probe).is_empty():
				dir = -dir
		var h_hit := move_and_collide(Vector2(dir * speed * dt, 0.0))
		if h_hit != null:
			dir = -dir
		_spin = fmod(_spin + dir * speed * dt * 0.14, TAU)
		if is_instance_valid(player) and player.has_method("body_rect"):
			var p_rect: Rect2 = player.body_rect()
			if p_rect.intersects(Rect2(global_position - Vector2(6, 6), Vector2(12, 12))):
				var away := (p_rect.get_center() - global_position).normalized()
				if away.length() < 0.1:
					away = Vector2(dir, -0.6).normalized()
				if player.has_method("take_urchin_poke"):
					player.take_urchin_poke(away)
				dir = -dir
		queue_redraw()

	func _draw() -> void:
		# 8 根旋转像素海胆尖刺 + 亮洋红刺尖高光 + 深海紫核 + 暖琥珀双目（暗角一眼可见）
		for i in 8:
			var a := _spin + float(i) * (TAU / 8.0)
			var p1 := Vector2(cos(a), sin(a)) * 4.0
			var p2 := Vector2(cos(a), sin(a)) * 7.8
			draw_line(p1, p2, Color(0.96, 0.34, 0.66, 0.98), 1.6)
			draw_rect(Rect2(p2 - Vector2(0.8, 0.8), Vector2(1.6, 1.6)), Color(1.0, 0.78, 0.92, 0.98), true)
		draw_circle(Vector2.ZERO, 5.0, Color(0.11, 0.06, 0.20, 0.98))
		draw_circle(Vector2.ZERO, 3.8, Color(0.36, 0.14, 0.46, 0.98))
		draw_arc(Vector2.ZERO, 4.4, 0.0, TAU, 16, Color(0.98, 0.48, 0.78, 0.75), 1.0)
		draw_rect(Rect2(-2.2, -1.6, 1.6, 1.6), Color(1.0, 0.88, 0.52, 0.98), true)
		draw_rect(Rect2(1.0, -1.6, 1.6, 1.6), Color(1.0, 0.88, 0.52, 0.98), true)


class DarkPocketNode extends Node2D:
	var box_size := Vector2(96, 64)
	var rehide := true
	var open_side := ""
	var veil_alpha := 1.0
	var outside_alpha := 0.0
	var revealed_now := false
	var _outer_motes: Array[Vector2] = []

	func configure(sz: Vector2, auto_rehide := true, side := "") -> void:
		box_size = Vector2(maxf(16.0, sz.x), maxf(16.0, sz.y))
		rehide = auto_rehide
		open_side = side.to_lower()
		z_index = 8
		veil_alpha = 1.0
		outside_alpha = 0.0
		_outer_motes.clear()
		var seed_v := int(absf(position.x * 5.0 + position.y * 11.0)) + 29
		for i in 32:
			var hx := fmod(sin(float(seed_v + i * 23) * 12.9898) * 43758.5453, 1.0)
			var hy := fmod(sin(float(seed_v + i * 41) * 78.233) * 43758.5453, 1.0)
			# 均匀散布在全屏 560x320 视窗范围内，保证钻入暗室后满屏星点萤火
			_outer_motes.append(Vector2((absf(hx) - 0.5) * 560.0, (absf(hy) - 0.5) * 320.0))

	func _cover_rect() -> Rect2:
		# 向非入口侧外扩 16px 精准吞没暗室外围 1 格厚砖墙，不越界切进主厅空气
		var half := box_size * 0.5
		var pad_l := 0.0 if open_side == "left" else 16.0
		var pad_r := 0.0 if open_side == "right" else 16.0
		var pad_t := 0.0 if open_side == "top" else 16.0
		var pad_b := 0.0 if open_side == "bottom" else 16.0
		return Rect2(-half.x - pad_l, -half.y - pad_t, box_size.x + pad_l + pad_r, box_size.y + pad_t + pad_b)

	func _window_rect() -> Rect2:
		var half := box_size * 0.5
		return Rect2(-half.x - 16.0, -half.y - 16.0, box_size.x + 32.0, box_size.y + 32.0)

	func tick_pocket(dt: float, player: Node2D) -> void:
		var inside := false
		if is_instance_valid(player) and player.has_method("body_rect"):
			var zone := Rect2(global_position - box_size * 0.5, box_size).grow(-2.0)
			inside = zone.intersects(player.body_rect())
		if inside:
			revealed_now = true
		elif rehide:
			revealed_now = false
		var target_in := 0.0 if revealed_now else 1.0
		var target_out := 1.0 if revealed_now else 0.0
		var prev_in := veil_alpha
		var prev_out := outside_alpha
		veil_alpha = lerpf(veil_alpha, target_in, minf(1.0, dt * 10.0))
		outside_alpha = lerpf(outside_alpha, target_out, minf(1.0, dt * 10.0))
		if absf(veil_alpha - target_in) < 0.01:
			veil_alpha = target_in
		if absf(outside_alpha - target_out) < 0.01:
			outside_alpha = target_out
		if outside_alpha > 0.01 or absf(veil_alpha - prev_in) > 0.002 or absf(outside_alpha - prev_out) > 0.002:
			queue_redraw()

	func _draw() -> void:
		# 1) 未进入时：100% 真纯黑彻底吞没暗室与外圈砖墙框，正常视角完全看不出里面藏了空间
		if veil_alpha > 0.01:
			var cr := _cover_rect()
			draw_rect(cr, Color(0.008, 0.012, 0.022, veil_alpha), true)
		# 2) 进入暗室后：《动物井》式反向真纯黑幕 + 4 层柔边羽化光窗 + 满屏 32 颗暖黄萤火虫！
		if outside_alpha > 0.01:
			var wr := _window_rect()
			var blk := Color(0.004, 0.006, 0.012, outside_alpha)
			var big := 1400.0
			draw_rect(Rect2(-big, -big, big * 2.0, big + wr.position.y), blk, true)
			draw_rect(Rect2(-big, wr.end.y, big * 2.0, big), blk, true)
			draw_rect(Rect2(-big, wr.position.y, big + wr.position.x, wr.size.y), blk, true)
			draw_rect(Rect2(wr.end.x, wr.position.y, big, wr.size.y), blk, true)
			# 4 层内向柔边羽化，消除 90° 刀切贴纸感，像深渊里的一团柔和烛光秘境
			for step in 4:
				var inset := float(step) * 3.0
				var fa := outside_alpha * (0.76 - float(step) * 0.19)
				draw_rect(wr.grow(-inset), Color(0.004, 0.006, 0.012, fa), false, 3.2)
			# 漆黑主厅上空满屏缓缓漂浮的《动物井》暖黄萤火小十字 + 微弱暖金外晕
			var t := Time.get_ticks_msec() * 0.0018
			var room_ctr := Vector2(256.0, 144.0) - position
			for i in _outer_motes.size():
				var m := room_ctr + _outer_motes[i] + Vector2(sin(t + float(i) * 1.7) * 3.0, cos(t * 0.8 + float(i) * 2.1) * 2.5)
				if wr.grow(4.0).has_point(m):
					continue
				var blink := 0.55 + 0.45 * sin(t * 2.0 + float(i) * 2.3)
				var a := outside_alpha * blink
				draw_circle(Vector2(roundf(m.x), roundf(m.y)), 3.2, Color(1.0, 0.90, 0.45, a * 0.22))
				var c := Color(1.0, 0.97, 0.66, a * 0.96)
				draw_rect(Rect2(roundf(m.x) - 1, roundf(m.y), 3, 1), c, true)
				draw_rect(Rect2(roundf(m.x), roundf(m.y) - 1, 1, 3), c, true)


class SunbeamNode extends Node2D:
	var beam_width := 88.0
	var beam_height := 196.0
	var skew_x := 64.0
	var _mat: CanvasItemMaterial

	func configure(w := 88.0, h := 196.0, skew := 64.0) -> void:
		beam_width = maxf(24.0, w)
		beam_height = maxf(48.0, h)
		skew_x = skew
		# 置于实心岩壁(z=0)之后、深景之上，天然被洞顶与厚墙精准遮挡，绝不穿出到洞外黑虚空！
		z_index = -1
		_mat = CanvasItemMaterial.new()
		_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = _mat

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() * 0.0009
		var top_y := -beam_height * 0.5
		var bot_y := beam_height * 0.5
		# 3 道明显斜射的青金色海面丁达尔光束（外柔光层 + 内亮核层，营造巨鲸口腔透光大片感）
		var offsets: Array[float] = [-0.38, 0.0, 0.36]
		var widths: Array[float] = [0.28, 0.42, 0.26]
		for i in 3:
			var sway := sin(t + float(i) * 1.7) * 4.0
			var x0: float = offsets[i] * beam_width + sway
			var hw: float = widths[i] * beam_width * 0.5
			var pulse := 0.88 + 0.12 * sin(t * 1.3 + float(i))
			var outer_a := (0.20 if i == 1 else 0.14) * pulse
			var inner_a := (0.16 if i == 1 else 0.10) * pulse
			var c_top := Color(0.70, 0.98, 0.94, outer_a)
			var c_bot := Color(0.32, 0.78, 0.95, outer_a * 0.12)
			draw_polygon(PackedVector2Array([
				Vector2(x0 - hw * 1.25, top_y), Vector2(x0 + hw * 1.25, top_y),
				Vector2(x0 + hw * 1.45 + skew_x, bot_y), Vector2(x0 - hw * 1.05 + skew_x, bot_y),
			]), PackedColorArray([c_top, c_top, c_bot, c_bot]))
			var ci_top := Color(0.95, 1.0, 0.86, inner_a)
			var ci_bot := Color(0.54, 0.92, 0.98, inner_a * 0.08)
			draw_polygon(PackedVector2Array([
				Vector2(x0 - hw * 0.55, top_y), Vector2(x0 + hw * 0.55, top_y),
				Vector2(x0 + hw * 0.65 + skew_x, bot_y), Vector2(x0 - hw * 0.45 + skew_x, bot_y),
			]), PackedColorArray([ci_top, ci_top, ci_bot, ci_bot]))
		# 光束中缓慢浮沉的亮金浮尘粒子
		for j in 14:
			var p := fmod(t * 0.14 + float(j) * 0.079, 1.0)
			var px := (-0.42 + fmod(float(j) * 0.27, 0.84)) * beam_width + p * skew_x + sin(t * 1.6 + float(j)) * 3.0
			var py := lerpf(top_y + 6.0, bot_y - 6.0, p)
			var a := sin(p * PI) * 0.78
			draw_rect(Rect2(roundf(px), roundf(py), 1.5, 1.5), Color(0.96, 1.0, 0.84, a), true)
