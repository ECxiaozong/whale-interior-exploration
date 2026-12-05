extends Node
## 第一幕深海生态与《动物井》式暗线视觉三件套（纯无字、零可见文本节点）：
## 1. RollingUrchinNode（滚动扎人海胆）：贴地滚动、碰墙/骨箱反弹、可滚下台阶触发开关/压板、碰主角扎伤弹退。
## 2. DarkPocketNode（暗线黑幕区）：复刻《动物井》厚岩体暗部与多暗线，按入口方向从主厅过渡到洞内局部光照。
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
	## 身体中心穿过入口时，暗室灯与主厅补光按进入深度交叉渐变。
	var box_size := Vector2(96, 64)
	var rehide := true
	var open_side := ""
	var reveal_strength := 1.0
	var focus := 0.0
	var illumination := 0.0
	var discovered := false
	var light: PointLight2D

	func configure(sz: Vector2, auto_rehide := true, side := "") -> void:
		box_size = sz.max(Vector2(16, 16))
		rehide = auto_rehide
		open_side = side.to_lower()

	func room_rect() -> Rect2:
		return Rect2(position - box_size * 0.5, box_size)

	func entry_weight(center: Vector2) -> float:
		var p := to_local(center) + box_size * 0.5
		var depth: float
		match open_side:
			"left", "right":
				depth = p.x if open_side == "left" else box_size.x - p.x
				if p.y < 0 or p.y > box_size.y or depth > box_size.x:
					return 0.0
				return smoothstep(-6.0, minf(24.0, box_size.x * 0.5), depth)
			"top", "bottom":
				depth = p.y if open_side == "top" else box_size.y - p.y
				if p.x < 0 or p.x > box_size.x or depth > box_size.y:
					return 0.0
				return smoothstep(-6.0, minf(24.0, box_size.y * 0.5), depth)
		var inset := minf(minf(p.x, box_size.x - p.x), minf(p.y, box_size.y - p.y))
		return smoothstep(0.0, minf(12.0, minf(box_size.x, box_size.y) * 0.4), inset)

	func tick_pocket(dt: float, player: Node2D) -> void:
		var weight := entry_weight(player.body_rect().get_center())
		if weight >= 0.99:
			discovered = true
		var blend := 1.0 - exp(-10.0 * dt)
		focus = lerpf(focus, weight, blend)
		illumination = lerpf(illumination, 1.0 if discovered and not rehide else weight, blend)
		if light != null:
			light.energy = illumination * reveal_strength * 1.15
			light.enabled = illumination * reveal_strength > 0.005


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
