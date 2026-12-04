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

	static var _urchin_frames: Array[ImageTexture] = []

	static func _get_urchin_tex(frame_idx: int) -> ImageTexture:
		if _urchin_frames.is_empty():
			var pal := {
				".": Color(0, 0, 0, 0),
				"o": Color("#090614"),
				"d": Color("#1d1036"),
				"m": Color("#3a1b5c"),
				"l": Color("#6e317a"),
				"t": Color("#c85288"),
				"h": Color("#f5a6c8"),
				"e": Color("#ffd870"),
			}
			var frames := [
				[
					".......h........",
					".......t........",
					"..h....m....h...",
					"...t..odo..t....",
					"....mooomom.....",
					"...oomlmlmoo....",
					"..oomdmmmdmoo...",
					"htomdeomdeomoth.",
					"..oomdmmmdmoo...",
					"...oomlmlmoo....",
					"....mooomom.....",
					"...t..odo..t....",
					"..h....m....h...",
					".......t........",
					".......h........",
					"................"
				],
				[
					"....h.....h.....",
					".....t...t......",
					"......m.m.......",
					".h....odo....h..",
					"..tm.ooomo.mt...",
					"....omlmlmo.....",
					"...omdmmmdmo....",
					"...mdeomdeom....",
					"...omdmmmdmo....",
					"....omlmlmo.....",
					"..tm.ooomo.mt...",
					".h....odo....h..",
					"......m.m.......",
					".....t...t......",
					"....h.....h.....",
					"................"
				]
			]
			for rows in frames:
				var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
				img.fill(Color(0, 0, 0, 0))
				for y in 16:
					var row: String = rows[y]
					for x in 16:
						var ch := row[x]
						if pal.has(ch):
							img.set_pixel(x, y, pal[ch])
				_urchin_frames.append(ImageTexture.create_from_image(img))
		return _urchin_frames[posmod(frame_idx, _urchin_frames.size())]

	func _draw() -> void:
		# 严格 16x16 2 帧手绘像素深渊海胆（告别廉价 draw_circle 荧光粉简笔画）
		var fidx := int(floorf(absf(_spin) * 2.5)) & 1
		draw_texture(_get_urchin_tex(fidx), Vector2(-8.0, -8.0))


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
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = unshaded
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
		# 非入口侧外扩 24px 彻底吞没暗室周围 1.5 格砖壳与抖动带，与外围真纯黑岩体 100% 无缝融合；入口侧外扩 6px 保留主厅侧假墙岩壳
		var half := box_size * 0.5
		var pad_l := 6.0 if open_side == "left" else 24.0
		var pad_r := 6.0 if open_side == "right" else 24.0
		var pad_t := 6.0 if open_side == "top" else 24.0
		var pad_b := 6.0 if open_side == "bottom" else 24.0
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
		if outside_alpha > 0.01 or veil_alpha > 0.01 or absf(veil_alpha - prev_in) > 0.002 or absf(outside_alpha - prev_out) > 0.002:
			queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() * 0.0018
		# 1) 未进入时：(0,0,0) 真纯黑与实心岩芯 100% 无缝融为一体，内部透出 2 颗暖金萤火微星暗示暗腔
		if veil_alpha > 0.01:
			var cr := _cover_rect()
			draw_rect(cr, Color(0.0, 0.0, 0.0, veil_alpha), true)
			for k in 2:
				var fx := lerpf(cr.position.x + 12.0, cr.end.x - 12.0, 0.32 + float(k) * 0.38) + sin(t + float(k) * 2.1) * 2.5
				var fy := lerpf(cr.position.y + 10.0, cr.end.y - 10.0, 0.42 + float(k) * 0.22) + cos(t * 0.8 + float(k)) * 2.0
				var blink := (0.55 + 0.45 * sin(t * 1.9 + float(k) * 2.7)) * veil_alpha
				draw_rect(Rect2(roundf(fx) - 1.0, roundf(fy), 3.0, 1.0), Color(1.0, 0.88, 0.52, 0.78 * blink), true)
				draw_rect(Rect2(roundf(fx), roundf(fy) - 1.0, 1.0, 3.0), Color(1.0, 0.96, 0.76, 0.92 * blink), true)
		# 2) 进入暗室后：《动物井》图2式反向真纯黑幕 + 柔边光窗 + 满屏暖黄萤火十字星！
		if outside_alpha > 0.01:
			var wr := _window_rect()
			var blk := Color(0.0, 0.0, 0.0, outside_alpha)
			var big := 1400.0
			draw_rect(Rect2(-big, -big, big * 2.0, big + wr.position.y), blk, true)
			draw_rect(Rect2(-big, wr.end.y, big * 2.0, big), blk, true)
			draw_rect(Rect2(-big, wr.position.y, big + wr.position.x, wr.size.y), blk, true)
			draw_rect(Rect2(wr.end.x, wr.position.y, big, wr.size.y), blk, true)
			for step in 4:
				var inset := float(step) * 3.0
				var fa := outside_alpha * (0.78 - float(step) * 0.19)
				draw_rect(wr.grow(-inset), Color(0.0, 0.0, 0.0, fa), false, 3.2)
			for i in _outer_motes.size():
				var m := _outer_motes[i] + Vector2(sin(t + float(i) * 1.7) * 3.0, cos(t * 0.8 + float(i) * 2.1) * 2.5)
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
		# 100% 像素对齐阶梯式深海天光束（告别高清抗锯齿矢量斜梯形，与像素砖壁严丝合缝）
		var t := Time.get_ticks_msec() * 0.0009
		var top_y := -beam_height * 0.5
		var bot_y := beam_height * 0.5
		var offsets: Array[float] = [-0.36, 0.0, 0.34]
		var widths: Array[float] = [0.24, 0.36, 0.22]
		var row_step := 2.0
		var rows := int(beam_height / row_step)
		for i in 3:
			var sway := roundf(sin(t + float(i) * 1.7) * 2.0)
			var x0 := offsets[i] * beam_width + sway
			var hw := widths[i] * beam_width * 0.5
			var pulse := 0.88 + 0.12 * sin(t * 1.3 + float(i))
			var base_a := (0.14 if i == 1 else 0.09) * pulse
			for r in rows:
				var u := float(r) / float(maxi(1, rows))
				var y := roundf(top_y + float(r) * row_step)
				var shift := roundf(u * skew_x)
				var cur_hw := roundf(hw * (0.85 + 0.35 * u))
				var fade := (1.0 - u * 0.82) * smoothstep(0.0, 0.08, u)
				if fade <= 0.04:
					continue
				# 柔和阶梯像素天光（零百叶窗黑条，保留细腻像素踏步感）
				var stripe := 1.0 if ((r + i) % 2 == 0) else 0.86
				var cx := roundf(x0 + shift)
				draw_rect(Rect2(cx - cur_hw, y, cur_hw * 2.0, row_step), Color(0.38, 0.86, 0.94, base_a * fade * stripe))
				var core_w := maxf(2.0, roundf(cur_hw * 0.45))
				draw_rect(Rect2(cx - core_w, y, core_w * 2.0, row_step), Color(0.88, 0.98, 0.84, base_a * 0.65 * fade * stripe))
		for j in 14:
			var p := fmod(t * 0.14 + float(j) * 0.079, 1.0)
			var px := roundf((-0.42 + fmod(float(j) * 0.27, 0.84)) * beam_width + p * skew_x + sin(t * 1.6 + float(j)) * 3.0)
			var py := roundf(lerpf(top_y + 6.0, bot_y - 6.0, p))
			var a := sin(p * PI) * 0.82
			draw_rect(Rect2(px, py, 1.0, 1.0), Color(0.96, 1.0, 0.84, a), true)
