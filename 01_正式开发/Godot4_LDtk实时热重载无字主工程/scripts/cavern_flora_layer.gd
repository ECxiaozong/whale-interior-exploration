extends Node2D
## 近景物理植披与有机岩缘层（z=1）：90°内角骨托、成簇钟乳骨齿、物理摆动分叶海草藤蔓、踩踏分拢荧光苔簇/伞菌与壁面藤壶（平涂2~3阶+1px深描边，零棋盘抖动）。

var _corners: Array[Dictionary] = []
var _stalactites: Array[Dictionary] = []
var _kelps: Array[Dictionary] = []
var _tufts: Array[Dictionary] = []
var _barnacles: Array[Dictionary] = []
var _drip_tips: Array[Vector2] = []
var _pal: Dictionary = {}
var preview_time := -1.0
var _hero: Node2D

func _cell(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> int:
	if x < 0 or x >= w or y < 0 or y >= h:
		return 1
	return raw[y * w + x]

func _hits_rect(pt: Vector2, rects: Array[Rect2], pad: float) -> bool:
	for r in rects:
		if r.grow(pad).has_point(pt):
			return true
	return false

func configure(
	w: int, h: int, raw: PackedInt32Array, offset: Vector2,
	pal: Dictionary, hero: Node2D,
	blocked_rects: Array[Rect2], water_rects: Array[Rect2],
	dark_pockets: Array = [],
	tendril_rects: Array[Rect2] = []
) -> void:
	_pal = pal
	_hero = hero
	_corners.clear()
	_stalactites.clear()
	_kelps.clear()
	_tufts.clear()
	_barnacles.clear()
	_drip_tips.clear()

	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if raw[y * w + x] != 0:
				continue
			var hv := absi(x * 73856093 ^ y * 19349663 ^ (w * 83492791))
			var up := _cell(w, h, raw, x, y - 1)
			var down := _cell(w, h, raw, x, y + 1)
			var left := _cell(w, h, raw, x - 1, y)
			var right := _cell(w, h, raw, x + 1, y)
			var wx := offset.x + float(x) * 16.0
			var wy := offset.y + float(y) * 16.0
			var center := Vector2(wx + 8.0, wy + 8.0)

			# 1. 有机内角骨托（仅用于 1硬骨/3柔肉/4黏液，绝不遮盖 2脆岩/5骨台/6门牙/7光滑硬壁）
			var su := up in [1, 3, 4]
			var sd := down in [1, 3, 4]
			var sl := left in [1, 3, 4]
			var sr := right in [1, 3, 4]
			if su and sl:
				_corners.append({"x": wx, "y": wy, "dx": 1, "dy": 1})
			if su and sr:
				_corners.append({"x": wx + 16.0, "y": wy, "dx": -1, "dy": 1})
			if sd and sl:
				_corners.append({"x": wx, "y": wy + 16.0, "dx": 1, "dy": -1})
			if sd and sr:
				_corners.append({"x": wx + 16.0, "y": wy + 16.0, "dx": -1, "dy": -1})

			var blocked := _hits_rect(center, blocked_rects, 10.0)
			var submerged := _hits_rect(center, water_rects, 2.0)
			if blocked:
				continue

			# 2. 洞顶不对称钟乳骨齿簇 & 物理分叶垂挂藤蔓（带 Animal Well 空间哈希相位）
			if (up == 1 or up == 3) and down == 0 and not submerged:
				var m := hv % 11
				if up == 1 and m < 3:
					var sx := wx + 4.0 + float(hv % 7)
					var slen := 6.0 + float((hv >> 3) % 7)
					var sw := 4.0 + float((hv >> 6) % 2)
					_stalactites.append({"x": sx, "y": wy, "len": slen, "w": sw})
					_drip_tips.append(Vector2(sx, wy + slen))
					if (hv >> 8) % 2 == 0:
						var side := 3.0 if (hv % 2 == 0) else -3.0
						_stalactites.append({"x": clampf(sx + side, wx + 2.0, wx + 14.0), "y": wy, "len": maxf(3.0, slen * 0.52), "w": 2.0})
				elif (m in [3, 4, 5, 6]) and _cell(w, h, raw, x, y + 2) == 0:
					var deep_air := _cell(w, h, raw, x, y + 3) == 0
					var max_extra := 28 if deep_air else 14
					var kx := wx + 3.0 + float(hv % 10)
					var klen := 18.0 + float((hv >> 4) % max_extra)
					_add_kelp(kx, wy, klen, (hv % 3) == 0, hv & 7)
					if (hv >> 7) % 2 == 0:
						var kx2 := clampf(kx + (4.0 if (hv % 2 == 0) else -4.0), wx + 2.0, wx + 14.0)
						_add_kelp(kx2, wy, maxf(12.0, klen * 0.66), (hv % 5) == 0, (hv >> 2) & 7)

			# 3. 干燥硬骨地面：丰茂《动物井》式翡翠青荧光蕨草、平涂双伞菌簇、珊瑚碎芽
			if down == 1 and up == 0 and not submerged:
				var mf := hv % 10
				if mf < 7:
					_tufts.append({
						"x": wx + 3.0 + float(hv % 10), "y": wy + 16.0,
						"kind": 0 if mf < 5 else (1 if mf == 5 else 2),
						"h": 6.0 + float((hv >> 4) % 5),
						"lean": 0.0, "lean_vel": 0.0, "squash": 0.0,
						"glow": 0.0, "phase": float(hv % 628) * 0.01
					})

			# 4. 竖直硬骨壁面：稀疏附着藤壶/钙化珊瑚（打断笔直砖墙边缘）
			if (left == 1 or right == 1) and up == 0 and down == 0 and not submerged and (hv % 12 == 0):
				var on_left := left == 1
				_barnacles.append({
					"x": wx if on_left else wx + 16.0,
					"y": wy + 4.0 + float((hv >> 3) % 8),
					"dir": 1.0 if on_left else -1.0
				})
	# 5. 暗室侧向入口遮光茎须帘（类似《动物井》用垂挂暗茎须柔化暗口边缘，走入时物理分拢）
	for dp in dark_pockets:
		if not is_instance_valid(dp) or not ("box_size" in dp):
			continue
		var side := str(dp.open_side) if ("open_side" in dp) else ""
		if side != "left" and side != "right":
			continue
		var r := Rect2((dp as Node2D).position - dp.box_size * 0.5, dp.box_size)
		var mouth_x := r.position.x if side == "left" else r.end.x
		var gx := clampi(int(floor((mouth_x - offset.x) / 16.0)) + (0 if side == "left" else -1), 1, w - 2)
		var gy := clampi(int(floor((r.position.y - offset.y) / 16.0)), 1, h - 2)
		# 若暗区框略微压进实心岩壁，自动向内最多扫描 2 格找真正紧贴岩檐的空气洞口
		var found_mouth := false
		var step_x := 1 if side == "left" else -1
		for dx_i in 3:
			var cx := clampi(gx + dx_i * step_x, 1, w - 2)
			for dy_i in 3:
				var cy := clampi(gy + dy_i, 1, h - 2)
				if _cell(w, h, raw, cx, cy) == 0 and _cell(w, h, raw, cx, cy - 1) in [1, 3, 4, 8]:
					gx = cx
					gy = cy
					mouth_x = offset.x + float(cx) * 16.0 + (2.0 if side == "left" else 14.0)
					found_mouth = true
					break
			if found_mouth:
				break
		if found_mouth:
			var open_h := 16.0
			var cy := gy + 1
			while cy < h - 1 and _cell(w, h, raw, gx, cy) == 0 and open_h < minf(r.size.y, 44.0):
				open_h += 16.0
				cy += 1
			var top_y := offset.y + float(gy) * 16.0
			for i in 5:
				var dx := -4.0 + float(i) * 2.5 if side == "right" else -2.0 + float(i) * 2.5
				var klen := open_h * (0.76 + 0.10 * float((i * 3) % 3))
				_add_kelp(mouth_x + dx, top_y, klen, false, (i * 5 + gx) & 7, true)
	# 6. Tiled 手动摆放的独立「遮光茎须帘」(DecorProp sprite="tendril_veil")，拉多宽多高就挂多宽多长
	for tr in tendril_rects:
		var count := maxi(3, int(round(tr.size.x / 3.0)))
		for i in count:
			var frac := (float(i) + 0.5) / float(count)
			var kx := tr.position.x + tr.size.x * frac
			var klen := tr.size.y * (0.82 + 0.14 * float((i * 5) % 3) * 0.5)
			_add_kelp(kx, tr.position.y, klen, false, (i * 7 + int(kx)) & 7, true)
	queue_redraw()

func _add_kelp(kx: float, ky: float, klen: float, has_bud: bool, leaf_seed: int, veil := false) -> void:
	_kelps.append({
		"x": kx, "y": ky, "len": klen,
		"phase": fmod(kx * 17.5 + ky * 105.6, TAU),
		"bend": 0.0, "bend_vel": 0.0, "glow": 0.0,
		"bud": has_bud, "leaf": leaf_seed, "veil": veil
	})

func drip_anchors() -> Array[Vector2]:
	return _drip_tips

func max_kelp_deflection() -> float:
	var m := 0.0
	for k in _kelps:
		m = maxf(m, absf(float(k.bend)))
	return m

func max_tuft_lean() -> float:
	var m := 0.0
	for tuft in _tufts:
		m = maxf(m, absf(float(tuft.lean)))
	return m

func sample_kelp_pos() -> Vector2:
	return Vector2(float(_kelps[0].x), float(_kelps[0].y) + float(_kelps[0].len) * 0.5) if not _kelps.is_empty() else Vector2.ZERO

func sample_tuft_pos() -> Vector2:
	return Vector2(float(_tufts[0].x), float(_tufts[0].y) - 8.0) if not _tufts.is_empty() else Vector2.ZERO

func disturb(world_pos: Vector2, strength: float, radius_px: float) -> void:
	var r := maxf(1.0, radius_px)
	for k in _kelps:
		var mid := Vector2(float(k.x), float(k.y) + float(k.len) * 0.5)
		var dist := mid.distance_to(world_pos)
		if dist < r:
			var dir := 1.0 if mid.x >= world_pos.x else -1.0
			var f := 1.0 - dist / r
			k.bend_vel = clampf(float(k.bend_vel) + dir * strength * f, -64.0, 64.0)
			k.glow = minf(1.0, float(k.glow) + 0.9 * f)
	for tuft in _tufts:
		var tp := Vector2(float(tuft.x), float(tuft.y) - 3.0)
		var td := tp.distance_to(world_pos)
		if td < r * 0.85:
			var tdir := 1.0 if tp.x >= world_pos.x else -1.0
			var tf := 1.0 - td / (r * 0.85)
			tuft.lean_vel = clampf(float(tuft.lean_vel) + tdir * strength * 0.55 * tf, -38.0, 38.0)
			tuft.glow = minf(1.0, float(tuft.glow) + 0.95 * tf)
			tuft.squash = maxf(float(tuft.squash), 1.4 * tf)

func _physics_process(dt: float) -> void:
	var hx := -9999.0
	var hy := -9999.0
	var hvx := 0.0
	if is_instance_valid(_hero):
		hx = _hero.position.x
		hy = _hero.position.y
		if _hero is CharacterBody2D:
			hvx = (_hero as CharacterBody2D).velocity.x

	for k in _kelps:
		var mid := Vector2(float(k.x) + float(k.bend) * 0.5, float(k.y) + float(k.len) * 0.5)
		if mid.distance_to(Vector2(hx, hy)) < 24.0:
			var push := hvx * 0.22 if absf(hvx) > 8.0 else (18.0 if mid.x >= hx else -18.0)
			k.bend_vel = clampf(float(k.bend_vel) + push * dt * 16.0, -54.0, 54.0)
			k.glow = minf(1.0, float(k.glow) + dt * 5.0)
		var b := float(k.bend)
		var bv := float(k.bend_vel) + (-24.0 * float(k.bend) - 3.8 * float(k.bend_vel)) * dt
		k.bend = clampf(b + bv * dt, -12.0, 12.0)
		k.bend_vel = bv
		k.glow = maxf(0.0, float(k.glow) - dt * 1.35)

	var feet := Vector2(hx, hy + 10.0)
	for tuft in _tufts:
		var tp := Vector2(float(tuft.x), float(tuft.y))
		if tp.distance_to(feet) < 20.0 or tp.distance_to(Vector2(hx, hy)) < 20.0:
			var dir := 1.0 if tp.x >= hx else -1.0
			tuft.lean_vel = clampf(float(tuft.lean_vel) + (dir * 26.0 + hvx * 0.12) * dt * 14.0, -36.0, 36.0)
			tuft.glow = 1.0
			tuft.squash = 1.5
		var ln := float(tuft.lean)
		var lv := float(tuft.lean_vel) + (-28.0 * float(tuft.lean) - 4.4 * float(tuft.lean_vel)) * dt
		tuft.lean = clampf(ln + lv * dt, -4.5, 4.5)
		tuft.lean_vel = lv
		tuft.squash = maxf(0.0, float(tuft.squash) - dt * 4.5)
		tuft.glow = maxf(0.0, float(tuft.glow) - dt * 1.05)
	queue_redraw()

func _draw() -> void:
	if _pal.is_empty():
		return
	var t := preview_time if preview_time >= 0.0 else Time.get_ticks_msec() * 0.001
	var outline := Color(0.02, 0.03, 0.05, 0.72)

	# 1. 有机内转角弧形骨肋托
	for c in _corners:
		var steps := [5, 4, 3, 2, 1]
		for row in steps.size():
			var w_px: float = steps[row]
			var rx: float = float(c.x) if int(c.dx) > 0 else float(c.x) - w_px
			var ry: float = float(c.y) + float(row) if int(c.dy) > 0 else float(c.y) - float(row + 1)
			draw_rect(Rect2(rx, ry, w_px, 1.0), _pal.stal)
		var hx: float = float(c.x) + (1.0 if int(c.dx) > 0 else -2.0)
		var hy: float = float(c.y) + (1.0 if int(c.dy) > 0 else -2.0)
		draw_rect(Rect2(hx, hy, 1.0, 1.0), _pal.stal_hi)

	# 2. 洞顶不对称骨齿簇（1px 暗描边 + 双阶平涂）
	for s in _stalactites:
		var total := int(s.len)
		for i in total:
			var u := float(i) / maxf(1.0, float(total))
			var cw := maxf(1.0, roundf(float(s.w) * (1.0 - u * 0.85)))
			var rx := roundf(float(s.x) - cw * 0.5)
			var ry := float(s.y) + float(i)
			draw_rect(Rect2(rx - 1.0, ry, cw + 2.0, 1.0), outline)
			draw_rect(Rect2(rx, ry, cw, 1.0), _pal.stal)
			if i < total - 1:
				draw_rect(Rect2(rx, ry, 1.0, 1.0), _pal.stal_hi)

	# 3. 竖直壁面附着藤壶/珊瑚芽
	for b in _barnacles:
		var bx: float = float(b.x)
		var by: float = float(b.y)
		var d: float = float(b.dir)
		var rx := bx if d > 0.0 else bx - 4.0
		draw_rect(Rect2(rx, by - 3.0, 4.0, 6.0), outline)
		draw_rect(Rect2(bx if d > 0.0 else bx - 3.0, by - 2.0, 3.0, 4.0), _pal.stal)
		draw_rect(Rect2(bx + (2.0 if d > 0.0 else -3.0), by - 1.0, 1.0, 2.0), _pal.coral)

	# 4. 物理交互分叶垂挂藤蔓 + 末梢荧光孢子苞
	for k in _kelps:
		var segs := maxi(3, int(float(k.len) / 2.0))
		var pb := float(k.bend)
		var kg := float(k.glow)
		var tip_pos := Vector2(float(k.x), float(k.y))
		var is_veil := bool(k.get("veil", false))
		var veil_dark := Color(0.024, 0.042, 0.095, 0.94)
		for i in segs:
			var u := float(i) / maxf(1.0, float(segs))
			var sway := roundf(sin(t * 1.55 + float(k.phase) - u * 2.2) * ((0.6 if is_veil else 1.1) + u * (1.5 if is_veil else 2.8)) + pb * u * u)
			var sx := float(k.x) + sway
			var sy := float(k.y) + float(i) * 2.0
			var col: Color = veil_dark.lerp(_pal.kelp, 0.72 + kg * 0.28).lerp(_pal.kelp_tip, u * 0.35) if is_veil else _pal.kelp.lerp(_pal.kelp_tip, u * 0.78).lerp(_pal.moss_glow, kg * u * 0.65)
			if is_veil:
				draw_rect(Rect2(sx - 1.0, sy, 4.0 if u < 0.65 else 3.0, 2.0), veil_dark)
			draw_rect(Rect2(sx, sy, 2.0 if (is_veil or u < 0.45) else 1.0, 2.0), col)
			if i > 1 and i < segs - 1 and ((i + int(k.leaf)) % 3 == 0):
				var lside := 1.0 if ((i + int(k.leaf)) % 2 == 0) else -1.0
				draw_rect(Rect2(sx + (1.0 if lside > 0.0 else -2.0), sy, 2.0, 1.0), col)
			tip_pos = Vector2(sx, sy + 2.0)
		if bool(k.bud):
			var pulse := 0.55 + 0.35 * sin(t * 2.4 + float(k.phase))
			var glow_c: Color = _pal.moss_glow
			glow_c.a = clampf(0.22 * pulse + kg * 0.35, 0.0, 0.75)
			draw_rect(Rect2(tip_pos.x - 2.0, tip_pos.y - 1.0, 5.0, 5.0), glow_c)
			draw_rect(Rect2(tip_pos.x - 1.0, tip_pos.y, 3.0, 3.0), _pal.moss_glow)

	# 5. 地面踩踏分拢荧光苔簇 / 平涂双伞菌 / 分叉珊瑚贝壳
	for tuft in _tufts:
		var pulse := 0.25 + 0.15 * sin(t * 2.2 + float(tuft.phase))
		var g := maxf(pulse * 0.45, float(tuft.glow))
		var x := float(tuft.x)
		var y := float(tuft.y)
		var ln := roundf(float(tuft.lean))
		var sq := roundf(float(tuft.squash))
		match int(tuft.kind):
			0: # 《动物井》式舒展弧形 5 叶荧光蕨草（暗茎 + 翡翠青叶 + 荧光青梢，踩踏分拢）
				var mid_c: Color = _pal.kelp_tip.lerp(_pal.moss_glow, 0.35 + g * 0.55)
				var tip_c: Color = _pal.moss_glow.lerp(Color("#d8fff6"), g * 0.5)
				var h0 := maxf(3.0, float(tuft.h) - sq * 0.6)
				for b_idx in [-2, -1, 0, 1, 2]:
					var bx := roundf(x + float(b_idx) * 2.0)
					var bh := maxf(3.0, roundf(h0 - absf(float(b_idx)) * 1.1))
					var splay := float(b_idx) * (1.2 if bh >= 6.0 else 0.6)
					var tip_shift := roundf(ln * (1.0 if b_idx == 0 else 0.75) + splay)
					draw_rect(Rect2(bx, y - roundf(bh * 0.45), 1.0, roundf(bh * 0.45)), _pal.moss)
					draw_rect(Rect2(bx + roundf(tip_shift * 0.5), y - roundf(bh * 0.8), 1.0, roundf(bh * 0.4)), mid_c)
					draw_rect(Rect2(bx + tip_shift, y - bh, 1.0, 2.0), tip_c)
			1: # Animal Well 风平涂双伞菌簇（1px 暗轮廓 + 平涂伞盖，踩过轻压弹）
				var cap_y := y - 5.0 + sq
				draw_rect(Rect2(x - 1.0, y - 3.0 + sq * 0.5, 2.0, 3.0 - sq * 0.5), _pal.stal_hi)
				draw_rect(Rect2(x - 4.0, cap_y - 1.0, 8.0, 3.0), outline)
				draw_rect(Rect2(x - 3.0, cap_y, 6.0, 2.0), _pal.coral.lerp(_pal.moss_glow, g * 0.55))
				draw_rect(Rect2(x - 2.0, cap_y - 1.0, 4.0, 1.0), _pal.moss_glow)
				draw_rect(Rect2(x + 3.0, y - 2.0, 1.0, 2.0), _pal.stal)
				draw_rect(Rect2(x + 2.0, y - 3.0 + sq * 0.5, 3.0, 1.0), _pal.coral)
			_: # 分叉深海珊瑚枝与钙化小贝壳
				draw_rect(Rect2(x - 1.0, y - 5.0, 3.0, 5.0), outline)
				draw_rect(Rect2(x, y - 4.0, 1.0, 4.0), _pal.coral)
				draw_rect(Rect2(x - 1.0, y - 4.0, 1.0, 2.0), _pal.coral)
				draw_rect(Rect2(x + 1.0, y - 5.0, 1.0, 2.0), _pal.moss_glow.lerp(_pal.coral, 0.6))
