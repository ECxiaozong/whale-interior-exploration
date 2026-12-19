extends Node
## 过图出口柔光与按逻辑像素分段绘制的锁门。

const Art := preload("res://scripts/mechanism_art.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const GateMode := preload("res://scripts/gate_mode_fx.gd")
const GATE_SHEET := preload("res://assets/environment/props/extra_props_decor_sheet.png")
const BONE_GATE := Vector2(80, 64)
const SHY_GATE := Vector2(96, 64)
const MOMENTARY_GATE := Vector2(112, 64)
const CAP_HEIGHT := 8
const MIDDLE_HEIGHT := 16
# 能量门图集的双束占第 3–4、9–10 列，中轴在 7，门框中轴在 8。
const BEAM_OFFSET := 1

class DoorwayPortalFX extends Node2D:
	var box_size := Vector2(16, 48)
	var dir := Vector2.RIGHT
	var act5_mode := 0 # 0=默认深海青, 1=第五幕表界微金光, -1=第五幕里界微红光

	func configure(sz: Vector2, direction: Vector2, act5_realm := 0) -> void:
		box_size = sz
		dir = direction.normalized() if direction.length() > 0.1 else Vector2.RIGHT
		act5_mode = act5_realm
		z_index = 4 if act5_mode != 0 else 1
		if act5_mode != 0:
			var unshaded := CanvasItemMaterial.new()
			unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			unshaded.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			material = unshaded
			var light := PointLight2D.new()
			light.name = "ExitGuideLight"
			light.texture = Atmosphere.light_texture()
			light.color = Color("#ffe6a3") if act5_mode > 0 else Color("#e62e42")
			light.energy = 0.36 if act5_mode > 0 else 0.42
			light.texture_scale = 0.72
			add_child(light)

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var half := box_size * 0.5
		var t := Time.get_ticks_msec() * 0.0022
		var pulse := 0.85 + 0.15 * sin(t)
		if act5_mode != 0:
			_draw_act5_guidance(half, t, pulse)
			return
		var c_out := Color(0.56, 0.90, 0.96, 0.24 * pulse)
		var c_in := Color(0.28, 0.66, 0.82, 0.0)
		var tl := Vector2(-half.x, -half.y)
		var tr := Vector2(half.x, -half.y)
		var br := Vector2(half.x, half.y)
		var bl := Vector2(-half.x, half.y)
		# 柔和的外缘透光渐变（仅提示“洞外有空间”，绝不遮挡视野）
		var cols: PackedColorArray
		if absf(dir.x) >= absf(dir.y):
			cols = PackedColorArray([c_in, c_out, c_out, c_in]) if dir.x > 0.0 else PackedColorArray([c_out, c_in, c_in, c_out])
		else:
			cols = PackedColorArray([c_in, c_in, c_out, c_out]) if dir.y > 0.0 else PackedColorArray([c_out, c_out, c_in, c_in])
		draw_polygon(PackedVector2Array([tl, tr, br, bl]), cols)
		# 3 颗朝出口方向缓缓飘逝的微小浮尘，温柔引导前进方向
		for i in 3:
			var p := fmod(t * 0.28 + float(i) * 0.333, 1.0)
			var across := -0.34 + float(i) * 0.34
			var pos: Vector2
			if absf(dir.x) >= absf(dir.y):
				pos = Vector2(lerpf(-half.x * 0.7, half.x * 0.7, p if dir.x > 0.0 else 1.0 - p), across * box_size.y)
			else:
				pos = Vector2(across * box_size.x, lerpf(-half.y * 0.7, half.y * 0.7, p if dir.y > 0.0 else 1.0 - p))
			var a := sin(p * PI) * 0.65
			draw_rect(Rect2(roundf(pos.x), roundf(pos.y), 1.5, 1.5), Color(0.76, 0.96, 1.0, a), true)

	func _draw_act5_guidance(half: Vector2, t: float, pulse: float) -> void:
		# 零生硬几何光锥！只用柔和径向微光晕 + 灵动漂浮微颗粒营造自然吸引感
		var upper := act5_mode > 0
		var glow_col := Color(1.0, 0.86, 0.42) if upper else Color(1.0, 0.22, 0.30)
		var mote_hi := Color(1.0, 0.97, 0.82) if upper else Color(1.0, 0.56, 0.62)
		var inner_dir := -dir
		var horiz := absf(dir.x) >= absf(dir.y)
		var halo_tex := Atmosphere.light_texture()

		# 1. 贴在门洞边缘的柔和径向微光（完全高斯羽化，零直线硬边）
		var edge_center := Vector2(half.x if dir.x > 0.0 else -half.x, 0.0) if horiz else Vector2(0.0, half.y if dir.y > 0.0 else -half.y)
		var outer_r := Vector2(36.0, half.y + 18.0) if horiz else Vector2(half.x + 18.0, 36.0)
		var inner_r := Vector2(18.0, half.y + 6.0) if horiz else Vector2(half.x + 6.0, 18.0)
		var c_out := edge_center + inner_dir * 6.0
		draw_texture_rect(halo_tex, Rect2(c_out - outer_r, outer_r * 2.0), false, Color(glow_col, (0.30 if upper else 0.38) * pulse))
		draw_texture_rect(halo_tex, Rect2(edge_center - inner_r, inner_r * 2.0), false, Color(mote_hi, (0.24 if upper else 0.30) * pulse))

		# 2. 12 颗 1px/2px 灵动微颗粒，从门洞处轻柔飘散并带微弱波浪轨迹（营造吸引感）
		for i in 12:
			var fi := float(i)
			var speed := 0.22 + fmod(fi * 0.17, 0.14)
			var p := fmod(t * speed + fi * 0.193, 1.0)
			var across := -0.44 + fmod(fi * 0.317, 0.88)
			var sway := sin(t * 1.4 + fi * 1.7) * (2.5 + p * 3.5)
			var dist := p * 42.0
			var pos: Vector2
			if horiz:
				pos = Vector2(edge_center.x + inner_dir.x * dist, across * box_size.y + sway)
			else:
				pos = Vector2(across * box_size.x + sway, edge_center.y + inner_dir.y * dist)
			var fade := sin(p * PI)
			var alpha := fade * fade * (0.82 if upper else 0.90)
			var sz := 2.0 if (i % 3 == 0 and fade > 0.55) else 1.0
			var col := mote_hi if (i % 2 == 0) else glow_col
			draw_rect(Rect2(roundf(pos.x), roundf(pos.y), sz, sz), Color(col, alpha), true)


class GateArt extends Node2D:
	var box_size := Vector2(16, 48)
	var slot := BONE_GATE
	var sheet: Texture2D = GATE_SHEET
	var _glow: Node2D
	var _ribs: Texture2D
	var _phase := 0.0

	func configure(sz: Vector2, is_shy := false) -> void:
		_configure_slot(sz, SHY_GATE if is_shy else BONE_GATE)

	func _configure_slot(sz: Vector2, art_slot: Vector2) -> void:
		var horizontal := sz.x > sz.y
		box_size = Vector2(sz.y, sz.x) if horizontal else sz
		rotation = -PI * 0.5 if horizontal else 0.0
		slot = art_slot
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		z_index = 2

		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		if slot != SHY_GATE:
			# 保留环境光染色，同时给骨栅和能量束留一层最低可读亮度。
			var fill := Node2D.new()
			fill.material = unshaded
			fill.draw.connect(draw_art.bind(fill, Color(1.0, 1.0, 1.0, 0.28)))
			add_child(fill)
		_glow = Node2D.new()
		_glow.material = unshaded
		_glow.draw.connect(_draw_glow)
		add_child(_glow)

	func _process(delta: float) -> void:
		if _glow != null and is_visible_in_tree():
			_phase = fmod(_phase + delta, 16.0)
			_glow.queue_redraw()

	func _draw() -> void:
		draw_art(self, Color.WHITE)

	func draw_art(canvas: Node2D, tint: Color) -> void:
		if _ribs != null:
			canvas.draw_texture(_ribs, (-_ribs.get_size() * 0.5).round(), tint)
			return
		var width := box_size.x
		var length := roundi(box_size.y)
		if length <= 0 or width <= 0.0:
			return
		var top := -length * 0.5
		var cap := mini(CAP_HEIGHT, length / 2)
		var middle := length - cap * 2
		_strip(canvas, tint, width, top, cap, 0, cap)
		if slot == MOMENTARY_GATE:
			for offset in range(0, middle, MIDDLE_HEIGHT):
				var rows := mini(MIDDLE_HEIGHT, middle - offset)
				_strip(canvas, tint, width, top + cap + offset, rows, CAP_HEIGHT, rows)
		else:
			# 长门只延展接缝行，锁石和魔眼在门心各保留一个。
			var motif_height := mini(middle, MIDDLE_HEIGHT)
			var above := (middle - motif_height) / 2
			var below := middle - above - motif_height
			_strip(canvas, tint, width, top + cap, above, CAP_HEIGHT, 1)
			_strip(canvas, tint, width, top + cap + above, motif_height,
				CAP_HEIGHT + (MIDDLE_HEIGHT - motif_height) / 2, motif_height)
			_strip(canvas, tint, width, top + cap + above + motif_height,
				below, CAP_HEIGHT + MIDDLE_HEIGHT - 1, 1)
		_strip(canvas, tint, width, top + length - cap, cap, CAP_HEIGHT * 2 + MIDDLE_HEIGHT - cap, cap)

	func _draw_glow() -> void:
		var middle := roundi(box_size.y) - CAP_HEIGHT * 2
		if middle <= 0 or box_size.x <= 0.0:
			return
		var pulse := 0.5 + 0.5 * sin(_phase * TAU / 4.0)
		var px := box_size.x / 16.0
		match slot:
			MOMENTARY_GATE:
				var shine := Color("#fff1b0") if sheet != GATE_SHEET else Color("#a1ffe3")
				for beam in 2:
					var y := floorf(fposmod(_phase * middle / 8.0 + beam * middle * 0.5, middle))
					var x := 3 + BEAM_OFFSET + beam * 6
					_glow.draw_rect(Rect2((x - 8) * px, -middle * 0.5 + y, 2.0 * px, 1.0),
						Color(shine, 0.40 + pulse * 0.16))
			BONE_GATE:
				if _ribs != null:
					Art.lock_pearl(_glow, false, 2, 0.80 + pulse * 0.20)
				elif middle >= 6:
					_motif_glow(_glow, Rect2(5, 12, 5, 6), 0.51 + pulse * 0.13, middle)
			SHY_GATE:
				_draw_shy_glow(_glow, middle, pulse, 1.0)

	func draw_shy_foreground(canvas: Node2D) -> void:
		var opacity := modulate.a
		draw_art(canvas, Color(0.60, 0.49, 0.65, opacity))
		var pulse := 0.5 + 0.5 * sin(_phase * TAU / 4.0)
		_draw_shy_glow(canvas, roundi(box_size.y) - CAP_HEIGHT * 2, pulse, opacity)

	func _draw_shy_glow(canvas: Node2D, middle: int, pulse: float, opacity: float) -> void:
		if middle < 10:
			return
		var px := box_size.x / 16.0
		_motif_glow(canvas, Rect2(0, 11, 16, 8), (0.55 + pulse * 0.15) * opacity, middle)
		var shimmer := Color(0.94, 0.35, 0.76, (0.07 + pulse * 0.08) * opacity)
		canvas.draw_rect(Rect2(-2 * px, -5, 4 * px, 1), shimmer)
		canvas.draw_rect(Rect2(-2 * px, 4, 4 * px, 1), shimmer)

	func _motif_glow(canvas: Node2D, source: Rect2, alpha: float, middle: int) -> void:
		var px := box_size.x / 16.0
		var motif_height := mini(middle, MIDDLE_HEIGHT)
		var above := (middle - motif_height) / 2
		var source_y := CAP_HEIGHT + (MIDDLE_HEIGHT - motif_height) / 2
		var center_row := -middle * 0.5 + above + source.position.y - source_y
		canvas.draw_texture_rect_region(sheet,
			Rect2((source.position.x - 8.0) * px, center_row, source.size.x * px, source.size.y),
			Rect2(slot + source.position, source.size), Color(1.0, 1.0, 1.0, alpha))

	func _strip(canvas: Node2D, tint: Color, width: float, y: float, height: int, src_y: int, src_height: int) -> void:
		if height <= 0:
			return
		if slot != MOMENTARY_GATE:
			canvas.draw_texture_rect_region(sheet, Rect2(-width * 0.5, y, width, height),
				Rect2(slot + Vector2(0, src_y), Vector2(16, src_height)), tint)
			return
		# 两端各保留 5 行原宽门框。出光口从第 4 行开始，与光束一起取居中的 12 列。
		var bottom := src_y >= CAP_HEIGHT + MIDDLE_HEIGHT
		if src_y == 0 or bottom:
			var rows := mini(5, height)
			var offset := height - rows if bottom else 0
			canvas.draw_texture_rect_region(sheet, Rect2(-width * 0.5, y + offset, width, rows),
				Rect2(slot + Vector2(0, src_y + offset), Vector2(16, rows)), tint)
			height -= 3
			if not bottom:
				y += 3
				src_y += 3
		if height > 0:
			var px := width / 16.0
			canvas.draw_texture_rect_region(sheet, Rect2(-6 * px, y, 12 * px, height),
				Rect2(slot + Vector2(2 - BEAM_OFFSET, src_y), Vector2(12, height)), tint)


class GateSlideVisual extends Node2D:
	var target_gate: StaticBody2D
	var art_node: Node2D
	var _clip: Control
	var box_size := Vector2(16, 48)
	var open_t := 0.0
	var horizontal := false

	func setup(gate: StaticBody2D, art: Node2D, sz: Vector2) -> void:
		target_gate = gate
		art_node = art
		box_size = sz
		horizontal = sz.x > sz.y
		position = gate.position
		z_index = 2
		_clip = Control.new()
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.clip_contents = true
		_clip.position = -box_size * 0.5
		_clip.size = box_size
		add_child(_clip)
		_clip.add_child(art)
		preload("res://scripts/switch_link_fx.gd").bind_controls(get_parent(), gate, false)
		snap_state()

	func snap_state() -> void:
		if not is_instance_valid(target_gate):
			return
		open_t = 0.0 if target_gate.visible else 1.0
		_apply_anim()

	func _process(dt: float) -> void:
		if not is_instance_valid(target_gate) or not is_instance_valid(art_node):
			return
		var goal := 0.0 if target_gate.visible else 1.0
		if absf(open_t - goal) <= 0.005:
			if open_t != goal:
				open_t = goal
				_apply_anim()
			return
		var speed := 4.0 if goal > open_t else 6.8
		open_t = move_toward(open_t, goal, dt * speed)
		_apply_anim()

	func _apply_anim() -> void:
		if _clip == null:
			return
		var remain := clampf(1.0 - open_t, 0.0, 1.0)
		_clip.visible = remain > 0.02
		if not _clip.visible:
			return
		var eased := 1.0 - pow(1.0 - open_t, 2.0)
		art_node.scale = Vector2.ONE
		art_node.modulate.a = 1.0
		if horizontal:
			_clip.size = Vector2(maxf(1.0, roundf(box_size.x * remain)), box_size.y)
			art_node.position = Vector2(box_size.x * 0.5 - roundf(box_size.x * eased), box_size.y * 0.5)
		else:
			_clip.size = Vector2(box_size.x, maxf(1.0, roundf(box_size.y * remain)))
			art_node.position = Vector2(box_size.x * 0.5, box_size.y * 0.5 - roundf(box_size.y * eased))


class BoneGateFX extends GateArt:
	var signal_color := Color.TRANSPARENT
	var _pockets: Array[Node2D] = []
	var _badge_req := ""
	var _pillar_tex: ImageTexture

	func configure(sz: Vector2, is_momentary := false, badge := "", mode := GateMode.AUTO) -> void:
		_badge_req = badge
		_configure_slot(sz, MOMENTARY_GATE if is_momentary else BONE_GATE)
		sheet = GateMode.sheet_for(mode, GATE_SHEET, slot)
		if badge.is_empty() and mode not in [GateMode.SHORTCUT, GateMode.TIMED] and box_size.x >= 8 and box_size.y >= 18:
			_ribs = Art.gate(Vector2i(box_size.round()), is_momentary)

	func _draw() -> void:
		if _badge_req == "pelican":
			_draw_pelican_pillar(self, Color.WHITE)
		else:
			draw_art(self, Color.WHITE)
			if signal_color.a > 0:
				draw_rect(Rect2(-2, -box_size.y / 2 + 2, 4, box_size.y - 4), signal_color)
				draw_rect(Rect2(-1, -3, 2, 6), signal_color.lightened(0.65))

	func _draw_pelican_pillar(canvas: Node2D, tint: Color) -> void:
		if _pillar_tex == null:
			var w := 16
			var h := 48
			var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
			var out := Color("#070d19")
			var st_d := Color("#233749")
			var st_m := Color("#45657d")
			var st_l := Color("#749eb8")
			var crest := Color("#d89c32")
			var crest_h := Color("#ffe98a")
			for py in h:
				for px in w:
					var cap := py < 6 or py >= h - 6
					var c := out
					if px == 0 or px == w - 1 or py == 0 or py == h - 1:
						c = out
					elif cap:
						c = st_l if py in [2, h - 5] else (st_m if px < w - 3 else st_d)
					elif px <= 2 or px >= w - 3:
						c = st_l if px <= 2 else st_d
					elif px in [5, 10] and py % 4 == 0:
						c = st_d
					else:
						c = st_m
					img.set_pixel(px, py, c)
			for py in range(19, 29):
				for px in range(4, 12):
					var d := Vector2(float(px) - 7.5, float(py) - 23.5).length()
					if d <= 4.2:
						img.set_pixel(px, py, out if d > 3.2 else (crest_h if py <= 23 else crest))
			_pillar_tex = ImageTexture.create_from_image(img)
		canvas.draw_texture_rect(_pillar_tex, Rect2(-box_size.x * 0.5, -box_size.y * 0.5, box_size.x, box_size.y), false, tint)

	func bind_pocket(pocket: Node2D) -> void:
		_pockets.append(pocket)
		_sync_light()

	func _process(delta: float) -> void:
		super._process(delta)
		if not _pockets.is_empty():
			_sync_light()

	func _sync_light() -> void:
		var reveal := 0.0
		for pocket in _pockets:
			reveal = maxf(reveal, pocket.illumination)
		# 只调整自发光的补色与锁石，底图始终接受场景光照。
		for overlay in get_children():
			overlay.self_modulate.a = reveal
