extends Node2D
## 枪虾空化泡爆裂与壁面反冲像素特效（纯 _draw 零贴图零泄露，0.22s 自动销毁）：区分空气脆爆、硬骨重击火光与柔肉闷吸。

enum Mode { AIR, HARD, SOFT }

var _mode := Mode.AIR
var _aim := Vector2.RIGHT
var _impact := Vector2.ZERO
var _has_impact := false
var _age := 0.0
var _duration := 0.20
var _sparks: Array[Dictionary] = []

static func spawn(parent: Node2D, muzzle: Vector2, impact_world: Vector2, aim: Vector2, mode: int) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var fx := new()
	fx.z_index = 9
	fx.position = parent.to_local(muzzle)
	fx._aim = aim.normalized() if aim.length() > 0.05 else Vector2.RIGHT
	fx._mode = mode
	fx._has_impact = mode != Mode.AIR
	fx._impact = parent.to_local(impact_world) - fx.position
	fx._duration = 0.22 if mode == Mode.HARD else (0.18 if mode == Mode.AIR else 0.15)
	fx._build_sparks()
	parent.add_child(fx)

func _build_sparks() -> void:
	var perp := Vector2(-_aim.y, _aim.x)
	if _mode == Mode.HARD:
		for i in 9:
			var ratio := (float(i) / 8.0) - 0.5
			var dir := (-_aim + perp * ratio * 1.65).normalized()
			var spd := 68.0 + float((i * 37) % 64)
			_sparks.append({
				"p": _impact, "v": dir * spd, "g": 180.0,
				"sz": 2.0 if i % 3 == 0 else 1.0,
				"hot": i % 2 == 0
			})
	elif _mode == Mode.AIR:
		for i in 7:
			var ratio := (float(i) / 6.0) - 0.5
			var dir := (_aim + perp * ratio * 1.15).normalized()
			var spd := 54.0 + float((i * 29) % 52)
			_sparks.append({
				"p": _aim * 4.0, "v": dir * spd, "g": -24.0,
				"sz": 2.0 if i % 2 == 0 else 1.0,
				"hot": i % 3 == 0
			})
	else:
		for i in 5:
			var ratio := (float(i) / 4.0) - 0.5
			var dir := (-_aim * 0.5 + perp * ratio * 1.4).normalized()
			_sparks.append({
				"p": _impact, "v": dir * 28.0, "g": 40.0,
				"sz": 2.0, "hot": false
			})

func _physics_process(dt: float) -> void:
	_age += dt
	if _age >= _duration:
		queue_free()
		return
	for s in _sparks:
		var v: Vector2 = s.v
		v.y += float(s.g) * dt
		v *= 0.88
		s.p = Vector2(s.p) + v * dt
		s.v = v
	queue_redraw()

func _draw() -> void:
	var u := clampf(_age / _duration, 0.0, 1.0)
	var fade := 1.0 - u
	var perp := Vector2(-_aim.y, _aim.x)

	if _mode == Mode.AIR:
		# 1. 空化泡极速扩张像素环 + 喷射气流线
		var r := lerpf(4.0, 19.0, 1.0 - pow(1.0 - u, 2.4))
		var ring_c := Color(0.45, 0.98, 1.0, fade * 0.90)
		var core_c := Color(1.0, 1.0, 1.0, maxf(0.0, 1.0 - u * 2.6))
		_draw_pixel_ring(_aim * 5.0, r, ring_c)
		if core_c.a > 0.05:
			draw_rect(Rect2(_aim * 3.0 - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), core_c)
		for lane in [-1, 0, 1]:
			var lpos := perp * float(lane) * 3.5 + _aim * lerpf(2.0, 14.0, u)
			var llen := maxf(2.0, 9.0 * (1.0 - u))
			draw_line(lpos, lpos + _aim * llen, Color(0.68, 1.0, 1.0, fade * 0.78), 1.0)
	elif _mode == Mode.HARD:
		# 2. 硬壁双层爆裂光环 + 撞击白炽核
		var r1 := lerpf(5.0, 24.0, 1.0 - pow(1.0 - u, 2.8))
		var r2 := lerpf(2.0, 13.0, u)
		_draw_pixel_ring(_impact, r1, Color(1.0, 0.90, 0.52, fade * 0.92))
		_draw_pixel_ring(_impact, r2, Color(0.42, 0.96, 1.0, fade * 0.80))
		if u < 0.35:
			var flash_r := 5.0 * (1.0 - u / 0.35)
			draw_rect(Rect2(_impact - Vector2(flash_r, flash_r), Vector2(flash_r * 2.0, flash_r * 2.0)), Color(1.0, 1.0, 1.0, 0.95))
	else:
		# 3. 柔肉闷吸缓冲暗粉波纹
		var rs := lerpf(3.0, 11.0, u)
		_draw_pixel_ring(_impact, rs, Color(0.88, 0.46, 0.62, fade * 0.65))

	for s in _sparks:
		var sp: Vector2 = s.p
		var sz := float(s.sz)
		var col := Color(1.0, 0.96, 0.76, fade) if bool(s.hot) else (Color(0.38, 0.95, 1.0, fade * 0.9) if _mode != Mode.SOFT else Color(0.85, 0.42, 0.58, fade * 0.7))
		draw_rect(Rect2(sp.round(), Vector2(sz, sz)), col)

func _draw_pixel_ring(center: Vector2, radius: float, col: Color) -> void:
	if col.a <= 0.02 or radius < 1.5:
		return
	var steps := 16
	for i in steps:
		var a := TAU * float(i) / float(steps)
		var pt := (center + Vector2(cos(a), sin(a)) * radius).round()
		draw_rect(Rect2(pt, Vector2(1.0, 1.0)), col)
