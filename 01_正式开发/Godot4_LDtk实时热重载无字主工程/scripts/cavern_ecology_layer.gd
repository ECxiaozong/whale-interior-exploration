extends Node2D
## 洞穴微生态与水面耦合层（z=2）：钟乳石凝水滴落激起蓝眼泪涟漪、微瀑布落水扰动、受惊飞起荧光海蛾与清池微光磷虾。

var _drips: Array[Dictionary] = []
var _moths: Array[Dictionary] = []
var _minnows: Array[Dictionary] = []
var _waterfall_plunges: Array[Vector2] = []
var _wf_cd := 0.15
var _pal: Dictionary = {}
var _hero: Node2D
var _water_fx: Node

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
	pal: Dictionary, hero: Node2D, water_fx: Node,
	pools: Array, drip_tips: Array[Vector2],
	waterfall_plunges: Array[Vector2], blocked_rects: Array[Rect2]
) -> void:
	_pal = pal
	_hero = hero
	_water_fx = water_fx
	_waterfall_plunges = waterfall_plunges.duplicate()
	_drips.clear()
	_moths.clear()
	_minnows.clear()

	var water_rects: Array[Rect2] = []
	for p in pools:
		water_rects.append(p.rect)

	# 1. 组装凝水滴落点（优先对齐水池正上方，确保水滴落水能激起真实蓝眼泪涟漪）
	var candidates: Array[Vector2] = []
	for p in pools:
		if int(p.kind) != 1 and int(p.kind) != 2:
			continue
		var r: Rect2 = p.rect
		for tip in drip_tips:
			if tip.x >= r.position.x + 6.0 and tip.x <= r.end.x - 6.0 and tip.y < r.position.y - 16.0:
				candidates.append(tip)
		if candidates.is_empty():
			var mid_col := clampi(int(floorf((r.get_center().x - offset.x) / 16.0)), 1, w - 2)
			var srow := clampi(int(floorf((r.position.y - offset.y) / 16.0)) - 1, 1, h - 2)
			while srow > 1 and raw[srow * w + mid_col] == 0:
				srow -= 1
			if raw[srow * w + mid_col] != 0 and raw[(srow + 1) * w + mid_col] == 0:
				candidates.append(Vector2(offset.x + float(mid_col) * 16.0 + 8.0, offset.y + float(srow + 1) * 16.0 + 2.0))
	for i in range(0, drip_tips.size(), maxi(1, drip_tips.size() / 4)):
		if candidates.size() >= 5:
			break
		if not candidates.has(drip_tips[i]):
			candidates.append(drip_tips[i])

	for tip in candidates:
		if _drips.size() >= 4:
			break
		var cx := clampi(int(floorf((tip.x - offset.x) / 16.0)), 1, w - 2)
		var cy := clampi(int(floorf((tip.y - offset.y) / 16.0)), 1, h - 2)
		var fy := offset.y + float(h - 1) * 16.0
		for ry in range(cy, h):
			if _cell(w, h, raw, cx, ry) != 0:
				fy = offset.y + float(ry) * 16.0
				break
		var hits_pool := false
		for p in pools:
			var pr: Rect2 = p.rect
			if tip.x >= pr.position.x + 4.0 and tip.x <= pr.end.x - 4.0 and pr.position.y > tip.y + 14.0 and pr.position.y <= fy + 4.0:
				fy = pr.position.y + 1.0
				hits_pool = true
				break
		if fy - tip.y >= 20.0:
			var idx := _drips.size()
			_drips.append({
				"x": tip.x, "top_y": tip.y, "y": tip.y, "vy": 0.0,
				"target_y": fy, "hits_pool": hits_pool,
				"state": 0, "timer": 0.65 + float(idx) * 0.85,
				"period": 2.3 + float(idx % 3) * 0.7
			})

	# 2. 栖息受惊荧光海蛾（远离机关与初始落点，靠近或开炮时振翅飞向洞顶盘旋，安全后滑翔归巢）
	var hero_pos := hero.position if is_instance_valid(hero) else Vector2(-9999.0, -9999.0)
	var perch_cells: Array[Vector2] = []
	for y in range(2, h - 2):
		for x in range(2, w - 2):
			if raw[y * w + x] != 0 or _cell(w, h, raw, x, y + 1) != 1:
				continue
			if _cell(w, h, raw, x, y - 1) != 0 or _cell(w, h, raw, x, y - 2) != 0:
				continue
			var pt := Vector2(offset.x + float(x) * 16.0 + 8.0, offset.y + float(y) * 16.0 + 16.0)
			if pt.distance_to(hero_pos) < 36.0 or _hits_rect(pt, blocked_rects, 14.0) or _hits_rect(pt, water_rects, 4.0):
				continue
			perch_cells.append(pt)
	var step_m := maxi(1, perch_cells.size() / 3)
	for i in range(0, perch_cells.size(), step_m):
		if _moths.size() >= 3:
			break
		var home := perch_cells[i]
		var too_close := false
		for m in _moths:
			if Vector2(m.home).distance_to(home) < 48.0:
				too_close = true
				break
		if too_close:
			continue
		var col := clampi(int(floorf((home.x - offset.x) / 16.0)), 1, w - 2)
		var r0 := clampi(int(floorf((home.y - offset.y) / 16.0)) - 1, 1, h - 2)
		var ceil_row := r0
		while ceil_row > 1 and _cell(w, h, raw, col, ceil_row - 1) == 0 and (r0 - ceil_row) < 5:
			ceil_row -= 1
		var hover_y := minf(home.y - 22.0, offset.y + float(ceil_row) * 16.0 + 10.0)
		var hside := 10.0 if (i % 2 == 0) else -10.0
		_moths.append({
			"home": home, "pos": home,
			"hover": Vector2(home.x + hside, hover_y),
			"state": 0, "timer": 0.0,
			"phase": fmod(home.x * 19.3 + home.y * 71.7, TAU)
		})

	# 3. 清水池半透明荧光磷虾（仅在足够宽的清水池内巡游，入水时惊散）
	for p in pools:
		if int(p.kind) != 1:
			continue
		var r: Rect2 = p.rect
		if r.size.x < 40.0 or r.size.y < 20.0:
			continue
		for k in 2:
			var bounds := r.grow(-6.0)
			var px := lerpf(bounds.position.x + 4.0, bounds.end.x - 4.0, 0.3 + 0.4 * float(k))
			var py := lerpf(bounds.position.y + 6.0, bounds.end.y - 4.0, 0.45 + 0.25 * float(k))
			_minnows.append({
				"bounds": bounds, "pos": Vector2(px, py),
				"dir": 1.0 if k == 0 else -1.0,
				"scared": 0.0, "phase": float(k) * 2.1 + r.position.x * 0.05
			})
	queue_redraw()

func drip_count() -> int:
	return _drips.size()

func critter_count() -> int:
	return _moths.size() + _minnows.size()

func moth_count() -> int:
	return _moths.size()

func startled_count() -> int:
	var n := 0
	for m in _moths:
		if int(m.state) != 0:
			n += 1
	return n

func sample_moth_pos() -> Vector2:
	return Vector2(_moths[0].home) if not _moths.is_empty() else Vector2.ZERO

func disturb(world_pos: Vector2, radius_px: float) -> void:
	for m in _moths:
		if Vector2(m.pos).distance_to(world_pos) <= radius_px:
			m.state = 1
			m.timer = 2.2
	for f in _minnows:
		if Vector2(f.pos).distance_to(world_pos) <= radius_px:
			f.scared = 1.2
			f.dir = 1.0 if float(f.pos.x) >= world_pos.x else -1.0

func trigger_next_drip_impact() -> bool:
	if _drips.is_empty():
		return false
	var chosen := 0
	for i in _drips.size():
		if bool(_drips[i].hits_pool):
			chosen = i
			break
	var d := _drips[chosen]
	d.y = float(d.target_y)
	_on_drip_impact(d)
	return true

func _on_drip_impact(d: Dictionary) -> void:
	d.state = 2
	d.timer = 0.22
	if bool(d.hits_pool) and is_instance_valid(_water_fx) and _water_fx.has_method("disturb_at"):
		_water_fx.disturb_at(Vector2(float(d.x), float(d.target_y)), 1.65, 13.0, 0.42)

func _physics_process(dt: float) -> void:
	var hero_pos := _hero.position if is_instance_valid(_hero) else Vector2(-9999.0, -9999.0)

	# 1. 微瀑布落水点轻柔持续搅动水面
	if not _waterfall_plunges.is_empty() and is_instance_valid(_water_fx) and _water_fx.has_method("disturb_at"):
		_wf_cd -= dt
		if _wf_cd <= 0.0:
			_wf_cd = 0.32
			for pl in _waterfall_plunges:
				_water_fx.disturb_at(pl, 0.52, 10.0, 0.20)

	# 2. 钟乳石凝水生长 -> 重力加速下落 -> 击水涟漪/碎地水花
	for d in _drips:
		var st := int(d.state)
		if st == 0:
			d.timer = float(d.timer) - dt
			if float(d.timer) <= 0.0:
				d.state = 1
				d.y = float(d.top_y)
				d.vy = 18.0
		elif st == 1:
			var vy := minf(260.0, float(d.vy) + 250.0 * dt)
			var ny := float(d.y) + vy * dt
			d.vy = vy
			if ny >= float(d.target_y):
				d.y = float(d.target_y)
				_on_drip_impact(d)
			else:
				d.y = ny
		else:
			d.timer = float(d.timer) - dt
			if float(d.timer) <= 0.0:
				d.state = 0
				d.timer = float(d.period)
				d.y = float(d.top_y)

	# 3. 受惊荧光海蛾状态机
	var t := Time.get_ticks_msec() * 0.001
	for m in _moths:
		var mp: Vector2 = m.pos
		var home: Vector2 = m.home
		var st := int(m.state)
		if st == 0:
			if mp.distance_to(hero_pos) < 44.0:
				m.state = 1
				m.timer = 2.0
		elif st == 1:
			var target: Vector2 = Vector2(m.hover) + Vector2(sin(t * 5.2 + float(m.phase)) * 6.0, cos(t * 3.8 + float(m.phase)) * 3.0)
			m.pos = mp.move_toward(target, 92.0 * dt)
			m.timer = float(m.timer) - dt
			if float(m.timer) <= 0.0 and home.distance_to(hero_pos) > 56.0:
				m.state = 2
		else:
			if home.distance_to(hero_pos) < 42.0:
				m.state = 1
				m.timer = 1.8
			else:
				m.pos = mp.move_toward(home, 54.0 * dt)
				if Vector2(m.pos).distance_to(home) <= 1.0:
					m.pos = home
					m.state = 0

	# 4. 清水池磷虾游动与惊散
	for f in _minnows:
		var fp: Vector2 = f.pos
		var b: Rect2 = f.bounds
		if fp.distance_to(hero_pos) < 30.0:
			f.scared = 1.0
			f.dir = 1.0 if fp.x >= hero_pos.x else -1.0
		var sc := maxf(0.0, float(f.scared) - dt)
		f.scared = sc
		var spd := (48.0 if sc > 0.0 else (12.0 + 7.0 * absf(sin(t * 1.9 + float(f.phase))))) * float(f.dir)
		fp.x += spd * dt
		fp.y += sin(t * 2.7 + float(f.phase)) * 5.0 * dt
		if fp.x <= b.position.x:
			fp.x = b.position.x
			f.dir = 1.0
		elif fp.x >= b.end.x:
			fp.x = b.end.x
			f.dir = -1.0
		fp.y = clampf(fp.y, b.position.y, b.end.y)
		f.pos = fp
	queue_redraw()

func _draw() -> void:
	if _pal.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.001
	var drop_c: Color = _pal.moss_glow.lerp(Color.WHITE, 0.35)
	drop_c.a = 0.85

	for d in _drips:
		var st := int(d.state)
		var dx := roundf(float(d.x))
		if st == 0 and float(d.timer) < 0.55:
			draw_rect(Rect2(dx, roundf(float(d.top_y)), 1.0, 2.0 if float(d.timer) < 0.25 else 1.0), drop_c)
		elif st == 1:
			var dy := roundf(float(d.y))
			draw_rect(Rect2(dx, dy - 2.0, 1.0, 3.0), drop_c)
		elif st == 2:
			var u := 1.0 - clampf(float(d.timer) / 0.22, 0.0, 1.0)
			var spread := roundf(2.0 + u * 5.0)
			var sy := roundf(float(d.target_y) - 1.0 - sin(u * PI) * 2.5)
			var sc := drop_c
			sc.a = 0.85 * (1.0 - u)
			draw_rect(Rect2(dx - spread, sy, 1.0, 1.0), sc)
			draw_rect(Rect2(dx + spread, sy, 1.0, 1.0), sc)

	for m in _moths:
		var mp: Vector2 = m.pos
		var mx := roundf(mp.x)
		var my := roundf(mp.y)
		var flying := int(m.state) != 0
		var flap := sin(t * (26.0 if flying else 2.2) + float(m.phase))
		var body_c: Color = _pal.moss_glow
		var wing_c: Color = _pal.kelp_tip.lerp(_pal.moss_glow, 0.55)
		wing_c.a = 0.88
		if flying:
			var wy := -2.0 if flap > 0.0 else 1.0
			draw_rect(Rect2(mx - 3.0, my + wy, 2.0, 2.0), wing_c)
			draw_rect(Rect2(mx + 2.0, my + wy, 2.0, 2.0), wing_c)
			draw_rect(Rect2(mx, my, 1.0, 2.0), body_c)
		else:
			var open_w := 1.0 if flap > 0.65 else 0.0
			draw_rect(Rect2(mx - 1.0 - open_w, my - 3.0, 3.0 + open_w * 2.0, 2.0), wing_c)
			draw_rect(Rect2(mx, my - 2.0, 1.0, 2.0), body_c)

	for f in _minnows:
		var fp: Vector2 = f.pos
		var fx := roundf(fp.x)
		var fy := roundf(fp.y)
		var dir := float(f.dir)
		var fc: Color = _pal.moss_glow
		fc.a = 0.52
		var tail_c: Color = _pal.kelp_tip
		tail_c.a = 0.36
		draw_rect(Rect2(fx - (1.0 if dir > 0.0 else 2.0), fy, 3.0, 1.0), fc)
		draw_rect(Rect2(fx - (2.0 if dir > 0.0 else -2.0), fy, 1.0, 1.0), tail_c)
