extends Node2D
## 深海荧光小精灵秘泉（纯像素绘制 + 原创竖琴泛音琶音 + 每次来访四只海灵，赐福后化为星尘）。

const FAIRY_COLORS := [
	[Color("#ff8fd0"), Color("#ffd6ef"), Color("#fff7fc")],
	[Color("#6ef5e8"), Color("#c4fff8"), Color("#f2fffe")],
	[Color("#ffd97d"), Color("#fff1c4"), Color("#fffdf2")],
	[Color("#c69cff"), Color("#ead9ff"), Color("#fbf7ff")],
]
static var _harp_stream: AudioStreamWAV = null
static var _heal_chimes: Array[AudioStreamWAV] = []

var _arp_voice := AudioStreamPlayer.new()
var _heal_voice := AudioStreamPlayer.new()
var _time := 0.0
var _arp_cooldown := 0.0
var _diver := -1
var _hero_inside := false
var _fairies: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var heal_count := 0
var consumed_count := 0

func _ready() -> void:
	z_index = 3
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	if _harp_stream == null:
		_harp_stream = _make_harp_arpeggio()
		for idx in 4:
			_heal_chimes.append(_make_heal_bell(idx))
	_arp_voice.stream = _harp_stream
	_arp_voice.bus = &"Feedback"
	_arp_voice.volume_db = -8.5
	add_child(_arp_voice)
	_heal_voice.bus = &"Feedback"
	_heal_voice.volume_db = -7.5
	add_child(_heal_voice)
	for i in FAIRY_COLORS.size():
		_fairies.append({"pos": _home(i), "consumed": false})

func remaining_fairies() -> int:
	var remaining := 0
	for fairy in _fairies:
		if not fairy.consumed:
			remaining += 1
	return remaining

func _home(i: int) -> Vector2:
	var angle := _time * 1.35 + i * 1.7
	return Vector2((i - 1.5) * 32.0 + 7.0 * sin(angle), 14.0 + 4.0 * cos(angle * 1.6 + i))

func _consume(i: int, hero: CharacterBody2D, heal: bool) -> void:
	var fairy := _fairies[i]
	fairy.consumed = true
	_burst_sparks(fairy.pos, FAIRY_COLORS[i][1], 16 if heal else 9)
	_heal_voice.stream = _heal_chimes[consumed_count]
	_heal_voice.volume_db = -7.5 if heal else -13.0
	_heal_voice.play()
	consumed_count += 1
	if heal:
		heal_count += 1
		var hp := int(hero.get("half_hearts"))
		hero.call("_change_health", mini(hp + 2, int(hero.get("health_limit"))), "fairy_fountain")

func _physics_process(dt: float) -> void:
	_time += dt
	_arp_cooldown = maxf(0.0, _arp_cooldown - dt)
	var hero := get_parent().get("player") as CharacterBody2D
	if not is_instance_valid(hero):
		return
	var body: Rect2 = hero.call("body_rect")
	var center := to_local(body.get_center())
	var near_aura := center.length() <= 108.0
	if near_aura and not _hero_inside and _arp_cooldown <= 0.0:
		_arp_voice.play()
		_arp_cooldown = 7.5
	_hero_inside = near_aura
	var hp := int(hero.get("half_hearts"))
	var limit := int(hero.get("health_limit"))
	# 10×7 格泉区底部一格是水面。离开泉区或先吃到橘子时，未抵达的海灵归巢。
	var in_pool := absf(center.x) < 80.0 and center.y >= 32.0 and center.y <= 56.0
	if hp <= 0 or hp >= limit or not in_pool:
		_diver = -1
	elif _diver < 0:
		for i in _fairies.size():
			var candidate := _fairies[i]
			if not candidate.consumed:
				_diver = i
				candidate.start = candidate.pos
				candidate.progress = 0.0
				break

	for i in _fairies.size():
		var f := _fairies[i]
		if f.consumed:
			continue
		if i == _diver:
			var t := minf(1.0, float(f.progress) + dt / 0.48)
			f.progress = t
			var angle := TAU * t + i * 1.7
			var spiral := Vector2(cos(angle), sin(angle)) * sin(PI * t) * 12.0
			f.pos = (f.start as Vector2).lerp(center, smoothstep(0.0, 1.0, t)) + spiral
			if t >= 1.0:
				_diver = -1
				_consume(i, hero, true)
				continue
		else:
			f.pos = (f.pos as Vector2).lerp(_home(i), minf(1.0, dt * 6.0))
			# 只在起跳上升时赠福，走下岸沿或满血站在水里不会碰掉海灵。
			if hp == limit and hp > 0 and hero.velocity.y < 0.0 and center.distance_to(f.pos) <= 16.0:
				_consume(i, hero, false)
				continue
		if fmod(_time * 15.0 + i * 2.3, 3.0) < dt * 15.0:
			_sparks.append({
				"pos": (f.pos as Vector2) + Vector2(0, 2),
				"vel": Vector2(sin(_time * 3.0 + i) * 5.0, 7.5),
				"col": FAIRY_COLORS[i][1],
				"life": 0.55,
			})

	for idx in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[idx]
		var slife: float = float(s.life) - dt
		s.life = slife
		if slife <= 0.0:
			_sparks.remove_at(idx)
		else:
			s.pos = (s.pos as Vector2) + (s.vel as Vector2) * dt
	queue_redraw()

func _burst_sparks(at: Vector2, col: Color, count: int) -> void:
	for k in count:
		var a := TAU * float(k) / float(count)
		_sparks.append({
			"pos": at,
			"vel": Vector2(cos(a), sin(a)) * (18.0 + (k % 3) * 7.0),
			"col": col,
			"life": 0.48,
		})

func _draw() -> void:
	# 泉底珍珠母莲座与水雾微光（100% 整数像素矩形绘制，严禁抗锯齿矢量圆）
	var pulse := 0.5 + 0.5 * sin(_time * 2.4)
	draw_rect(Rect2(-34, 40, 68, 2), Color(0.55, 0.90, 0.96, 0.16 + 0.08 * pulse))
	draw_rect(Rect2(-22, 38, 44, 2), Color(0.86, 0.96, 1.0, 0.22 + 0.10 * pulse))
	for m in 7:
		var mx := roundi((m - 3) * 14.0 + sin(_time * 1.4 + m * 1.1) * 4.0)
		var my := roundi(36.0 - fmod(_time * 9.0 + m * 6.5, 26.0))
		var ma := clampf(1.0 - absf(float(my - 23)) / 18.0, 0.0, 1.0) * 0.42
		draw_rect(Rect2(mx, my, 1, 1), Color(0.75, 0.98, 1.0, ma))

	for s in _sparks:
		var p := (s.pos as Vector2).round()
		var c := s.col as Color
		c.a = clampf(float(s.life) / 0.55, 0.0, 1.0) * 0.85
		draw_rect(Rect2(p, Vector2(1, 1)), c)
		if (s.vel as Vector2).length_squared() > 300.0 and sin(s.life * 32.0 + p.x) > 0.55:
			draw_rect(Rect2(p - Vector2(1, 0), Vector2(3, 1)), c)
			draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), c)

	for i in _fairies.size():
		var f: Dictionary = _fairies[i]
		if f.consumed:
			continue
		var p := (f.pos as Vector2).round()
		var cols: Array = FAIRY_COLORS[i]
		var outer: Color = cols[0]
		var mid: Color = cols[1]
		var core: Color = cols[2]
		var flap: bool = int(floor(_time * (18.0 if i == _diver else 12.0) + i * 1.7)) % 2 == 0
		# 柔和双层像素微晕
		draw_rect(Rect2(p.x - 5, p.y - 4, 10, 8), Color(outer.r, outer.g, outer.b, 0.14))
		draw_rect(Rect2(p.x - 3, p.y - 3, 6, 6), Color(outer.r, outer.g, outer.b, 0.28))
		# 四瓣透明像素蝶翼（上下两对随节拍开合）
		var wy := -3 if flap else -2
		var wing_col := Color(mid.r, mid.g, mid.b, 0.72)
		var tip_col := Color(core.r, core.g, core.b, 0.85)
		draw_rect(Rect2(p.x - 5, p.y + wy, 3, 2), wing_col)
		draw_rect(Rect2(p.x + 2, p.y + wy, 3, 2), wing_col)
		draw_rect(Rect2(p.x - 6 if flap else p.x - 5, p.y + wy - 1, 2, 1), tip_col)
		draw_rect(Rect2(p.x + 4 if flap else p.x + 3, p.y + wy - 1, 2, 1), tip_col)
		draw_rect(Rect2(p.x - 4, p.y + 1, 2, 2), Color(mid.r, mid.g, mid.b, 0.52))
		draw_rect(Rect2(p.x + 2, p.y + 1, 2, 2), Color(mid.r, mid.g, mid.b, 0.52))
		# 小精灵圆润光核
		draw_rect(Rect2(p.x - 2, p.y - 1, 4, 2), outer)
		draw_rect(Rect2(p.x - 1, p.y - 2, 2, 4), outer)
		draw_rect(Rect2(p.x - 1, p.y - 1, 2, 2), core)

static func _make_harp_arpeggio() -> AudioStreamWAV:
	# 原创深海秘泉竖琴泛音分解和弦（清泉仙境氛围，非原曲照搬）
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	var notes := [523.25, 659.25, 783.99, 987.77, 1174.66, 987.77, 783.99, 659.25,
		587.33, 739.99, 880.00, 1108.73, 1318.51, 1108.73, 880.00, 1046.50]
	var step_s := 0.135
	var tail_s := 0.55
	var total := roundi(clip.mix_rate * (notes.size() * step_s + tail_s))
	var pcm := PackedByteArray()
	pcm.resize(total * 2)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for n in notes.size():
		var start := roundi(n * step_s * clip.mix_rate)
		var dur := roundi(0.52 * clip.mix_rate)
		var freq: float = notes[n]
		for i in dur:
			var idx := start + i
			if idx >= total:
				break
			var t := float(i) / clip.mix_rate
			var env := smoothstep(0.0, 0.006, t) * exp(-t * 5.2)
			var sample := (sin(TAU * freq * t) + 0.34 * sin(TAU * freq * 2.0 * t) + 0.12 * sin(TAU * freq * 3.0 * t)) * env
			buf[idx] += sample * 0.42
	for idx in total:
		pcm.encode_s16(idx * 2, clampi(roundi(buf[idx] * 24000.0), -32000, 32000))
	clip.data = pcm
	return clip

static func _make_heal_bell(step: int) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	var bells: Array[float] = [783.99, 880.0, 987.77, 1174.66]
	var base: float = bells[step % 4]
	var count := roundi(clip.mix_rate * 0.24)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / clip.mix_rate
		var f := lerpf(base, base * 1.25, minf(1.0, t * 8.0))
		var env := smoothstep(0.0, 0.004, t) * exp(-t * 11.5)
		var tone := sin(TAU * f * t) + 0.38 * sin(TAU * f * 2.0 * t)
		pcm.encode_s16(i * 2, clampi(roundi(tone * env * 15000.0), -32000, 32000))
	clip.data = pcm
	return clip
