extends Node
## 过图出口柔光与按逻辑像素分段绘制的锁门。

const GATE_SHEET := preload("res://assets/environment/props/extra_props_decor_sheet.png")
const BONE_GATE := Vector2(80, 64)
const SHY_GATE := Vector2(96, 64)
const MOMENTARY_GATE := Vector2(112, 64)
const CAP_HEIGHT := 8
const MIDDLE_HEIGHT := 16

class DoorwayPortalFX extends Node2D:
	var box_size := Vector2(16, 48)
	var dir := Vector2.RIGHT

	func configure(sz: Vector2, direction: Vector2) -> void:
		box_size = sz
		dir = direction.normalized() if direction.length() > 0.1 else Vector2.RIGHT
		z_index = 1

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var half := box_size * 0.5
		var t := Time.get_ticks_msec() * 0.0022
		var pulse := 0.85 + 0.15 * sin(t)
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


class GateArt extends Node2D:
	var box_size := Vector2(16, 48)
	var slot := BONE_GATE
	var _glow: Node2D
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
				for beam in 2:
					var y := floorf(fposmod(_phase * middle / 8.0 + beam * middle * 0.5, middle))
					var x := 3 + beam * 6
					_glow.draw_rect(Rect2((x - 8) * px, -middle * 0.5 + y, 2.0 * px, 1.0),
						Color(0.63, 1.0, 0.89, 0.40 + pulse * 0.16))
			BONE_GATE:
				if middle >= 6:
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
		canvas.draw_texture_rect_region(GATE_SHEET,
			Rect2((source.position.x - 8.0) * px, center_row, source.size.x * px, source.size.y),
			Rect2(slot + source.position, source.size), Color(1.0, 1.0, 1.0, alpha))

	func _strip(canvas: Node2D, tint: Color, width: float, y: float, height: int, src_y: int, src_height: int) -> void:
		if height > 0:
			canvas.draw_texture_rect_region(GATE_SHEET, Rect2(-width * 0.5, y, width, height),
				Rect2(slot + Vector2(0, src_y), Vector2(16, src_height)), tint)


class BoneGateFX extends GateArt:
	var _pockets: Array[Node2D] = []

	func configure(sz: Vector2, is_momentary := false) -> void:
		_configure_slot(sz, MOMENTARY_GATE if is_momentary else BONE_GATE)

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
