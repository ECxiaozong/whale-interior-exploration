extends Node2D
## 送风开关的无声引导：停风开关空按时，一缕风从按下的位置游向送风开关，
## 到达后点亮暖色光柱、扩散环、绕旋风纹与上升光点，直到玩家操作送风开关或超时。

const GOLD := Color("#ffd158")
const CREAM := Color("#fff3c4")
const CYAN := Color("#78faff")
const ARRIVE := 1.05
const RING_PERIOD := 1.25
const SHAFT_HEIGHT := 42

var active := false
var age := 0.0
var duration := 8.0
var from_offset := Vector2.ZERO

func _ready() -> void:
	var paint := CanvasItemMaterial.new()
	paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = paint
	visible = false
	set_process(false)

func trigger(from_world: Vector2, seconds := 8.0) -> void:
	from_offset = to_local(from_world)
	duration = maxf(seconds, ARRIVE + 0.8)
	age = 0.0
	active = true
	visible = true
	set_process(true)
	queue_redraw()

func dismiss() -> void:
	if not active and not visible:
		return
	active = false
	visible = false
	set_process(false)

## 供宿主开关调节点光强度：0 表示未激活，峰值约 1。
func glow() -> float:
	if not active:
		return 0.0
	return _beacon_env() * (0.82 + 0.18 * sin(age * 4.2))

func _process(dt: float) -> void:
	if not active:
		return
	age += dt
	if age >= duration:
		dismiss()
		return
	queue_redraw()

func _beacon_env() -> float:
	var arrive: float = smoothstep(ARRIVE * 0.8, ARRIVE + 0.25, age)
	var leave: float = 1.0 - smoothstep(duration - 0.85, duration, age)
	return arrive * leave

func _control_point() -> Vector2:
	var span := -from_offset
	var perp := Vector2(-span.y, span.x).normalized()
	if perp == Vector2.ZERO:
		perp = Vector2.UP
	return from_offset * 0.5 + perp * minf(32.0, from_offset.length() * 0.32)

static func _bezier(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

func _draw() -> void:
	if not active:
		return
	var env := _beacon_env()
	if age <= ARRIVE + 0.35:
		_draw_trail()
	if env <= 0.005:
		return
	_draw_shaft(env)
	var phase0 := fposmod(age - ARRIVE, RING_PERIOD) / RING_PERIOD
	for k in 2:
		var ph: float = fposmod(phase0 + float(k) * 0.5, 1.0)
		var radius: float = 11.0 + ph * 24.0
		var tint := GOLD.lerp(CYAN, 0.22 if k == 0 else 0.62)
		_pixel_ring(Vector2(0, -1), radius, Color(tint, env * (1.0 - ph) * (0.78 if k == 0 else 0.52)))
	var burst: float = (age - ARRIVE) / 0.42
	if burst >= 0.0 and burst < 1.0:
		_pixel_ring(Vector2.ZERO, 5.0 + 24.0 * burst, Color(CREAM, (1.0 - burst) * 0.9))
		_sparkle(Vector2.ZERO, 4.0, Color(CREAM, 1.0 - burst))
	_draw_wisps(env)
	_draw_brackets(env)
	_draw_motes(env)

func _draw_trail() -> void:
	var head_u := clampf(age / ARRIVE, 0.0, 1.0)
	var fade := 1.0 - clampf((age - ARRIVE) / 0.35, 0.0, 1.0)
	var a := from_offset
	var b := _control_point()
	var head := Vector2.ZERO
	for k in 22:
		var u: float = head_u - float(k) * 0.028
		if u < 0.0:
			break
		var p := _bezier(a, b, Vector2.ZERO, u)
		if k == 0:
			head = p
		var tint := GOLD if k % 4 != 2 else CYAN
		var col := Color(tint, fade * (1.0 - float(k) / 22.0) * 0.92)
		var sz: float = 3.0 if k < 3 else 2.0
		draw_rect(Rect2((p - Vector2(sz, sz) * 0.5).round(), Vector2(sz, sz)), col)
		if k < 2 or k % 6 == 0:
			_sparkle(p, 1.0 if k > 1 else 2.0, Color(CREAM, fade * (0.9 - float(k) / 34.0)))
	if age < ARRIVE:
		_sparkle(head, 2.0, Color(CREAM, 1.0))

func _draw_shaft(env: float) -> void:
	for j in SHAFT_HEIGHT:
		var t := float(j) / float(SHAFT_HEIGHT - 1)
		var y := -10.0 - float(j)
		var half_w: float = lerpf(9.0, 3.0, t) + sin(age * 2.4 + t * 7.0) * 0.9
		var flicker: float = 0.78 + 0.22 * sin(age * 3.4 - t * 6.0)
		var alpha: float = env * pow(1.0 - t, 1.45) * 0.32 * flicker
		if alpha <= 0.004:
			continue
		var x0 := roundf(-half_w)
		var x1 := roundf(half_w)
		draw_rect(Rect2(x0, y, x1 - x0 + 1.0, 1.0), Color(GOLD, alpha * 0.82))
		if half_w > 3.0:
			var inner := roundf(half_w * 0.42)
			draw_rect(Rect2(-inner, y, inner * 2.0 + 1.0, 1.0), Color(CREAM, alpha * 0.92))
	# 两缕上升的风丝穿行在光柱里，让光更像流动的气流而不是静止的光锥。
	for r in 2:
		var tint := CYAN if r == 0 else GOLD
		for j in 26:
			var t := float(j) / 25.0
			var y := -12.0 - float(j) * 1.5
			var sway_x: float = sin(age * (2.4 + float(r) * 0.5) + t * 7.5 + float(r) * 2.6) * lerpf(8.0, 2.2, t)
			var a: float = env * (1.0 - t) * 0.62
			draw_rect(Rect2(Vector2(roundf(sway_x), roundf(y)), Vector2(2, 2)), Color(tint, a))

func _draw_wisps(env: float) -> void:
	for w in 2:
		var spin: float = 1.0 if w == 0 else -1.0
		var radius: float = 14.0 + float(w) * 3.0
		var base: float = age * (1.15 + float(w) * 0.3) * spin + float(w) * 2.2
		var tint := GOLD if w == 0 else CYAN
		for k in 7:
			var ang: float = base - spin * float(k) * 0.115
			var p := Vector2(cos(ang) * radius, sin(ang) * radius * 0.7 - 1.0)
			var col := Color(tint, env * (1.0 - float(k) / 7.0) * 0.85)
			draw_rect(Rect2((p - Vector2.ONE).round(), Vector2(2, 2)), col)

func _draw_brackets(env: float) -> void:
	var reach: float = 13.0 + roundf(sin(age * 4.4) * 1.2)
	var length := 4.0
	var alpha: float = env * (0.62 + 0.3 * sin(age * 4.4 + 0.6))
	var tint := Color(CREAM, alpha)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var cx: float = float(sx) * reach
			var cy: float = float(sy) * reach - 1.0
			draw_rect(Rect2(cx - (length if sx > 0 else 0.0), cy, length, 1.0), tint)
			draw_rect(Rect2(cx, cy - (length if sy > 0 else 0.0), 1.0, length), tint)

func _draw_motes(env: float) -> void:
	for i in 9:
		var seed := float(i) * 37.13
		var speed := 11.0 + fmod(seed, 7.0)
		var rise := fposmod(age * speed + fmod(seed * 1.7, 34.0), 34.0)
		var prog := rise / 34.0
		var sway: float = fmod(seed * 3.1, 23.0) - 11.0 + sin(age * 1.9 + float(i) * 1.3) * 3.0
		var p := Vector2(roundf(sway), roundf(-8.0 - rise))
		var alpha: float = sin(PI * prog) * env * 0.9
		if alpha <= 0.04:
			continue
		var tint: Color = [CREAM, GOLD, CYAN][i % 3]
		tint.a = alpha
		if i % 3 == 0:
			_sparkle(p, 2.0, tint)
		else:
			draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), tint)

func _sparkle(pos: Vector2, size: float, col: Color) -> void:
	var p := pos.round()
	if size >= 3.0:
		draw_rect(Rect2(p - Vector2(2, 0), Vector2(5, 1)), col)
		draw_rect(Rect2(p - Vector2(0, 2), Vector2(1, 5)), col)
		draw_rect(Rect2(p - Vector2(1, 0), Vector2(3, 1)), Color(CREAM, col.a))
		draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), Color(CREAM, col.a))
	elif size >= 2.0:
		draw_rect(Rect2(p - Vector2(1, 0), Vector2(3, 1)), col)
		draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), col)
		draw_rect(Rect2(p, Vector2.ONE), Color(CREAM, col.a))
	else:
		draw_rect(Rect2(p, Vector2(2, 2)), col)

func _pixel_ring(center: Vector2, radius: float, col: Color) -> void:
	if radius <= 0.5 or col.a <= 0.01:
		return
	var steps: int = maxi(18, int(radius * TAU / 2.2))
	for i in steps:
		var ang: float = TAU * float(i) / float(steps)
		var p := center + Vector2(cos(ang), sin(ang)) * radius
		var q := Vector2(floorf(p.x * 0.5) * 2.0, floorf(p.y * 0.5) * 2.0)
		var tint := col
		if i % 5 == 0:
			tint = Color(CREAM, minf(1.0, col.a * 1.25))
		draw_rect(Rect2(q, Vector2(2, 2)), tint)
