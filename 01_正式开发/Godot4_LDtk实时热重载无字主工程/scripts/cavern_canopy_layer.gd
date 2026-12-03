extends Node2D
## 最前景深渊黑剪影层（z=4）：锚定在真实洞腔开口外圈（而非全黑外岩四角），带轻微相机视差，避让一切机关与门洞。

var _clusters: Array[Dictionary] = []
var _pal: Dictionary = {}
var _base_center := Vector2.ZERO

func _is_air(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return false
	return raw[y * w + x] == 0

func configure(w: int, h: int, raw: PackedInt32Array, offset: Vector2, bounds: Vector2, pal: Dictionary, blocked_rects: Array[Rect2]) -> void:
	_pal = pal
	_clusters.clear()
	_base_center = bounds * 0.5
	position = Vector2.ZERO

	# 扫描真实可玩洞腔的四个外缘象限角（上左、上右、下左、下右），找实心外墙紧邻空气格的位置悬挂前景剪影
	var targets := [
		{"tx": 2.0, "ty": 2.0, "dx": 1.0, "dy": 1.0},
		{"tx": float(w - 3), "ty": 2.0, "dx": -1.0, "dy": 1.0},
		{"tx": 2.0, "ty": float(h - 3), "dx": 1.0, "dy": -1.0},
		{"tx": float(w - 3), "ty": float(h - 3), "dx": -1.0, "dy": -1.0},
	]
	for q in targets:
		var best_dist := 999999.0
		var best_cell := Vector2i(-1, -1)
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				if not _is_air(w, h, raw, x, y):
					continue
				var dx_i := int(q.dx)
				var dy_i := int(q.dy)
				var wall_y := y - dy_i
				var wall_x := x - dx_i
				# 必须同时贴紧顶/底实心壁与侧实心壁（真内凹角），并根据实墙连续格数自适应宽度与高度，绝不悬空探出 1 格阶梯
				if _is_air(w, h, raw, x, wall_y) or _is_air(w, h, raw, wall_x, y):
					continue
				if absf(float(x) - float(q.tx)) > float(w) * 0.52 or absf(float(y) - float(q.ty)) > float(h) * 0.52:
					continue
				var ax0 := offset.x + float(x) * 16.0 + (0.0 if dx_i > 0 else 16.0)
				var ay0 := offset.y + float(y) * 16.0 + (0.0 if dy_i > 0 else 16.0)
				var probe := Rect2(ax0 if dx_i > 0 else ax0 - 20.0, ay0 if dy_i > 0 else ay0 - 20.0, 20.0, 20.0)
				var unsafe := false
				for br in blocked_rects:
					if br.grow(10.0).intersects(probe):
						unsafe = true
						break
				if unsafe:
					continue
				var d := Vector2(float(x) - float(q.tx), float(y) - float(q.ty)).length_squared()
				if d < best_dist:
					best_dist = d
					best_cell = Vector2i(x, y)
		if best_cell.x >= 0:
			var bx := best_cell.x
			var by := best_cell.y
			var dx_i := int(q.dx)
			var dy_i := int(q.dy)
			var wide_wall := not _is_air(w, h, raw, bx + dx_i, by - dy_i)
			var tall_wall := not _is_air(w, h, raw, bx - dx_i, by + dy_i)
			var ax := offset.x + float(bx) * 16.0 + (0.0 if dx_i > 0 else 16.0)
			var ay := offset.y + float(by) * 16.0 + (0.0 if dy_i > 0 else 16.0)
			_clusters.append({
				"x": ax, "y": ay,
				"dx": float(q.dx), "dy": float(q.dy),
				"max_w": 20.0 if wide_wall else 14.0,
				"rows": 10 if tall_wall else 7,
				"wide": wide_wall,
				"phase": fmod(ax * 13.7 + ay * 41.3, TAU)
			})
	set_process(not _clusters.is_empty())
	queue_redraw()

func cluster_count() -> int:
	return _clusters.size()

func _process(_dt: float) -> void:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_2d()
		if cam != null:
			var delta := cam.get_screen_center_position() - _base_center
			position = (delta * -0.05).clamp(Vector2(-7.0, -5.0), Vector2(7.0, 5.0))
	queue_redraw()

func _draw() -> void:
	if _pal.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.001
	var fg: Color = _pal.fg
	fg.a = 0.86
	var feather: Color = _pal.back_wall
	feather.a = 0.52

	for c in _clusters:
		var cx: float = c.x
		var cy: float = c.y
		var dx: float = c.dx
		var dy: float = c.dy
		var rows: int = int(c.rows)
		var mw: float = float(c.max_w)
		# 1. 有机弧形前景暗骨肋角（自适应实墙格数，绝不悬空越过阶梯）
		for row in rows:
			var u := float(row) / maxf(1.0, float(rows - 1))
			var span := clampf(roundf(mw * (1.0 - u * u) + 1.5 * sin(u * 4.2 + float(c.phase))), 0.0, mw)
			if span <= 1.0:
				continue
			var rx := cx if dx > 0.0 else cx - span
			var ry := cy + float(row) * 2.0 if dy > 0.0 else cy - float(row + 1) * 2.0
			draw_rect(Rect2(rx, ry, span, 2.0), fg)
			var edge_x := rx + span - 1.0 if dx > 0.0 else rx
			draw_rect(Rect2(edge_x, ry, 1.0, 2.0), feather)

		# 2. 若为洞顶角，额外垂下前景深暗须蔓剪影（仅在实心顶壁下垂挂）
		if dy > 0.0:
			var strands := 2 if bool(c.wide) else 1
			for s in strands:
				var sx := cx + dx * float(4 + s * 6)
				var slen := 17 - s * 5
				for i in slen:
					var su := float(i) / float(slen)
					var sway := roundf(sin(t * 1.25 + float(c.phase) + float(s) - su * 1.8) * su * 2.0)
					draw_rect(Rect2(sx + sway, cy + float(i) * 2.0, 2.0 if su < 0.4 else 1.0, 2.0), fg)
