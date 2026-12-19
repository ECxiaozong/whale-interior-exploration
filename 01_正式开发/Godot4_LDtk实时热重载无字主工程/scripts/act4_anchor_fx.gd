extends Node2D
## 独立于碰撞体，拔锚后仍在原位置播放断链与飞锚。
const Keys := preload("res://scripts/pixel_keycap_fx.gd")
const INK := Color("#181529")
const STEEL := Color("#65778b")
const BRASS := Color("#b46a39")
const GOLD := Color("#ffbf54")
const HOT := Color("#fff4b5")
const CORAL := Color("#ff7751")
const MINT := Color("#78ffe5")
const RING := Vector2(0, -9)
const PLUG_TIP := Vector2(0, -6)
const FLIGHT := 0.60
const SHATTER := 0.55
const LINKS := 14
const SPARK_PERIOD := 0.35
const CLANG := 0.22
const IRON := [
	"..........########..........",
	".........#gggggggg#.........",
	".........#ghgggggg#.........",
	"........#hgg####ggg#........",
	"........#gg#....#gg#........",
	"........#gb#....#bg#........",
	".........#gg####gg#.........",
	"..........#bbggbb#..........",
	"......################......",
	".....#hggghhhhgggggggg#.....",
	".....#gobbbbbbbbbbbbog#.....",
	"......#SSS#ghssgg#SSS#......",
	".......####ghssgg####.......",
	"..........#ghssgg#..........",
	"##........#ghssgg#........##",
	"#h##......#ghssgg#......##g#",
	"#hgg##....#ghssgg#....##ggg#",
	"#gghgg#...#ghssgg#...#ggggg#",
	"#gbobb##..#ghssgg#..##bbogb#",
	".#bgg###..#ghssgg#..###ggb#.",
	"..#bggg###ghhssggg###gggb#..",
	"...#bbggggghhssgggggggbb#...",
	"....##bbbbgggssgggbbbb##....",
	"......##SSbbbbbbbbSS##......",
	"........###SSSSSS###........",
	"...........######...........",
]

@onready var room = get_parent()
var anchor: StaticBody2D
var gate: StaticBody2D
var plug := false
var socket := Vector2.ZERO
var center := Vector2.ZERO
var held := false
var grip_time := 0.0
var strain_time := 0.0
var creak_left := 0.0
var clang_left := 0.0
var impact := Vector2.ZERO
var age := -1.0
var impulse := Vector2.ZERO
var pulley := Vector2.INF
var chain_sag := 0.0
var chain_length := 0.0
var split := 0.0
var chain_origin := Vector2.ZERO
var chain_end := Vector2.ZERO
var fragments := PackedVector2Array()
var voice: AudioStreamPlayer
var creak: AudioStreamWAV
var clang: AudioStreamWAV

func _ready() -> void:
	position = anchor.position.round()
	z_index = 5
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	var channel := str(anchor.get_meta("fields").get("channel", ""))
	if not channel.is_empty():
		for candidate in room.by_kind.get("Gate", []):
			if str(candidate.get_meta("fields").get("channel", "")) == channel:
				gate = candidate
				break
	plug = anchor.is_in_group("loose_plug")
	if plug:
		# 不隐藏原图，拔出后仍要显示下沉状态。
		if gate != null:
			_route_chain(PLUG_TIP)
		return
	anchor.get_node("Art").hide()
	var size: Vector2 = anchor.get_meta("size")
	socket = (anchor.position + Vector2.DOWN * size.y * 0.5).round() - position
	center = socket + Vector2.UP * 12
	if gate != null:
		_route_chain(center + RING)
	voice = AudioStreamPlayer.new()
	voice.bus = &"Feedback"
	voice.volume_db = -6.0
	add_child(voice)
	creak = _metal(false)
	clang = _metal(true)
	room.player.heavy_released.connect(_release)
	room.player.shot_impact.connect(_on_shot)

func _exit_tree() -> void:
	if is_instance_valid(voice):
		voice.stop()

# 低频滑音叠加粗糙的摩擦声与非整数倍金属泛音。单射只留下敲击声。
static func _metal(strike: bool) -> AudioStreamWAV:
	const RATE := 22050
	var count := roundi(RATE * CLANG)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	for i in count:
		var t := float(i) / RATE
		var phase := TAU * (91.0 * t + 140.0 * t * t) + 0.7 * sin(113.0 * t)
		var scrape := sin(phase) + 0.55 * sin(phase * 2.87) + rng.randf_range(-0.46, 0.46)
		var ping := sin(TAU * 741.0 * t) + 0.55 * sin(TAU * 1683.0 * t)
		var sample := ping * exp(-18.0 * t) * (0.48 if strike else 0.20)
		if not strike:
			sample += 0.26 * scrape * sin(PI * t / CLANG)
		var envelope := smoothstep(0.0, 0.003, t) * (1.0 - smoothstep(0.19, CLANG, t))
		samples.encode_s16(i * 2, roundi(sample * envelope * 32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = samples
	return clip

func _on_shot(target: Object, contact: Vector2) -> void:
	if target != anchor or age >= 0.0 or room.player._grip == anchor:
		return
	impact = to_local(contact)
	clang_left = CLANG
	voice.stream = clang
	voice.play()
	queue_redraw()

func _release(target: PhysicsBody2D, recoil: Vector2) -> void:
	if target != anchor or age >= 0.0:
		return
	voice.stop()
	age = 0.0
	impulse = recoil * 48.0
	var game := get_tree().current_scene
	if game and game.has_method("shake_camera"):
		game.shake_camera(3.4, 0.16)
	room.pixel_burst(self, socket, GOLD, 86.0)
	var ring := center + RING
	if is_instance_valid(gate):
		room.pixel_burst(self, chain_end, MINT, 86.0)
	# 终局锚没有配套闸门，碎片从环扣迸出。
	for i in LINKS:
		fragments.append(_chain_point(ring, (i + 0.5) / LINKS) if chain_sag != 0.0 else ring)
	show()
	queue_redraw()

func _physics_process(dt: float) -> void:
	if age >= 0.0:
		age += dt
		if age >= FLIGHT:
			queue_free()
		else:
			queue_redraw()
		return
	visible = anchor.visible and anchor.collision_layer != 0 and is_instance_valid(room.player)
	if not visible:
		if held and not plug:
			voice.stop()
		held = false
		return
	var gripping: bool = room.player._grip == anchor
	grip_time = grip_time + dt if gripping else 0.0
	if not plug:
		clang_left = maxf(0.0, clang_left - dt)
		if gripping:
			if not held:
				strain_time = 0.0
				creak_left = 0.0
				clang_left = 0.0
			if (grip_time >= 0.25 or Input.is_action_pressed("wr_left") or Input.is_action_pressed("wr_right")
					or Input.is_action_pressed("wr_up") or Input.is_action_pressed("wr_down")):
				strain_time += dt
			creak_left -= dt
			if creak_left <= 0.0:
				voice.stream = creak
				voice.play()
				creak_left += 0.48
		elif held and clang_left <= 0.0:
			voice.stop()
	held = gripping
	queue_redraw()

static func _curve(a: Vector2, b: Vector2, t: float, sag: float) -> Vector2:
	var drop := sag * (cosh(1.0) - cosh(2.0 * t - 1.0)) / (cosh(1.0) - 1.0)
	return a.lerp(b, t) + Vector2.DOWN * drop

func _clear(bounds: Rect2) -> bool:
	bounds.position += position
	for solid: Rect2 in room.grid.solids:
		if solid.intersects(bounds):
			return false
	return true

# 检查相邻采样点的整个包围盒，留足链环描边与取整余量。仅在挂载时寻路。
func _span_clear(a: Vector2, b: Vector2, sag: float, margin := 3.5) -> bool:
	var steps := maxi(1, ceili((a.distance_to(b) + 2.0 * absf(sag)) / 6.0))
	var prev := a
	for i in range(1, steps + 1):
		var p := _curve(a, b, float(i) / steps, sag)
		if p.distance_to(chain_origin) > 12.0 and prev.distance_to(chain_end) > 12.0:
			if not _clear(Rect2(prev, p - prev).abs().grow(margin)):
				return false
		prev = p
	return true

func _route_chain(ring: Vector2) -> void:
	chain_origin = ring
	chain_end = (gate.position - position).round()
	var sag := clampf(ring.distance_to(chain_end) * 0.14, 10.0, 32.0)
	if _span_clear(ring, chain_end, sag) and _span_clear(ring, chain_end, 2.0, 5.0):
		chain_sag = sag
		chain_length = ring.distance_to(chain_end)
		return
	# 从中点向两侧搜索，等距时优先上方。窄弯处让首段向上拱起绕过岩角。
	var mid := (position + (ring + chain_end) * 0.5).round() - position
	var bounds := Rect2(-position, Vector2(room.level.pxWid, room.level.pxHei)).grow(-7)
	var heights := [-16, -8, 0, 8, 16]
	for offset in range(24, 97, 8):
		heights.append_array([-offset, offset])
	for dy: int in heights:
		for col in range(1 + 2 * ceili(absf(ring.x - chain_end.x) / 32.0)):
			var dx := ceili(col * 0.5) * (-16 if col % 2 else 16)
			var pivot := mid + Vector2(dx, dy)
			if not bounds.has_point(pivot) or minf(pivot.distance_to(ring), pivot.distance_to(chain_end)) <= 16:
				continue
			if not _clear(Rect2(pivot, Vector2.ZERO).grow(6)) or not _span_clear(pivot, chain_end, 3.0):
				continue
			for bow: float in [4.0, -8.0, -16.0, -24.0, -32.0]:
				if _span_clear(ring, pivot, bow):
					pulley = pivot
					chain_sag = bow
					# 陡弧加密链环，避免急转处断线。
					var first := ring.distance_to(pivot) + 2.0 * absf(bow)
					chain_length = first + pivot.distance_to(chain_end)
					split = first / chain_length
					return

func _chain_point(ring: Vector2, t: float) -> Vector2:
	var p: Vector2
	if pulley.is_finite():
		if t < split:
			p = _curve(chain_origin, pulley, t / split, chain_sag)
		else:
			p = _curve(pulley, chain_end, (t - split) / (1.0 - split), 3.0)
	else:
		p = _curve(chain_origin, chain_end, t, 2.0 if held else chain_sag)
		if held:
			var normal := (chain_end - chain_origin).orthogonal().normalized()
			p += normal * sin(PI * t) * sin(room.elapsed * 92.0 + t * 24.0) * 1.5
	# 锚身抖动局限于环扣附近，不让受力链条抄近路切进墙角。
	p += (ring - chain_origin) * maxf(0.0, 1.0 - p.distance_to(chain_origin) / 12.0)
	return p.round()

func _link(p: Vector2, vertical: bool, tint: Color) -> void:
	var extent := Vector2(2, 3) if vertical else Vector2(3, 2)
	var rect := Rect2(p.round() - Vector2.ONE, extent)
	draw_rect(rect.grow(1), Color(INK, tint.a))
	draw_rect(rect, tint)
	draw_rect(Rect2(rect.position, Vector2.ONE), Color(HOT, tint.a * 0.75))

func _draw_chain(ring: Vector2) -> void:
	if not is_instance_valid(gate) or not gate.visible:
		return
	if chain_sag == 0.0:
		return
	var count := maxi(2, ceili(chain_length / (2.0 if plug else 3.0)))
	for i in count:
		var t := float(i) / count
		var p := _chain_point(ring, t)
		var even := i % 2 == 0
		if plug:
			var pulse := 0.5 + 0.5 * cos(t * 19.0 - room.elapsed * 5.0)
			var tint := MINT.lerp(CORAL, pulse * 0.75)
			draw_rect(Rect2(p - Vector2.ONE, Vector2(4, 4)), Color(tint, 0.16))
			draw_rect(Rect2(p, Vector2(2, 2)), HOT if held and even else tint)
		else:
			var metal := STEEL if even else GOLD
			_link(p, even, (CORAL if even else HOT) if held else metal)
	# 门锁铆钉与环扣同色。
	_bolt(chain_end, MINT if plug else GOLD)
	if pulley.is_finite():
		for side: Vector2 in [Vector2(5, 3), Vector2(4, 4), Vector2(3, 5)]:
			draw_rect(Rect2(pulley - side, side * 2 + Vector2.ONE), INK)
		draw_rect(Rect2(pulley - Vector2(4, 2), Vector2(9, 5)), BRASS)
		draw_rect(Rect2(pulley - Vector2(2, 4), Vector2(5, 9)), GOLD)
		draw_rect(Rect2(pulley - Vector2(3, 3), Vector2(7, 7)), GOLD)
		draw_rect(Rect2(pulley - Vector2(2, 2), Vector2(5, 5)), BRASS)
		draw_rect(Rect2(pulley - Vector2.ONE, Vector2(3, 3)), INK)
		draw_rect(Rect2(pulley, Vector2.ONE), HOT)
		draw_rect(Rect2(pulley - Vector2(2, 3), Vector2(3, 1)), HOT)

func _bolt(p: Vector2, tint: Color) -> void:
	draw_rect(Rect2(p - Vector2(3, 2), Vector2(7, 5)), INK)
	draw_rect(Rect2(p - Vector2(2, 3), Vector2(5, 7)), INK)
	draw_rect(Rect2(p - Vector2(2, 1), Vector2(5, 3)), tint)
	draw_rect(Rect2(p - Vector2(1, 2), Vector2(3, 5)), tint)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), HOT)

# 逆向采样手绘锚，旋转时也只落在整像素上。同色横行合并绘制。
func _draw_iron(at: Vector2, angle: float, alpha: float, flash: float) -> void:
	var palette := {"#": INK, "S": Color("#414158"), "s": STEEL, "b": BRASS,
		"g": GOLD.lerp(HOT, flash), "h": HOT, "o": Color("#fffef0")}
	var axis := Vector2.from_angle(-angle)
	var down := Vector2(-axis.y, axis.x)
	var w := 14 if angle == 0.0 else 20
	var h := 13 if angle == 0.0 else 20
	for y in range(-h, h):
		var uv := Vector2(14, 13) + axis * (0.5 - w) + down * (y + 0.5)
		var prev := "."
		var left := -w
		for x in range(-w, w + 1):
			var pixel := "."
			if x < w and uv.x >= 0 and uv.x < 28 and uv.y >= 0 and uv.y < 26:
				pixel = IRON[int(uv.y)][int(uv.x)]
			if pixel != prev:
				if prev != ".":
					draw_rect(Rect2(at + Vector2(left, y), Vector2(x - left, 1)), Color(palette[prev], alpha))
				left = x
				prev = pixel
			uv += axis

func _draw_socket() -> void:
	for side: int in [-1, 1]:
		var foot := socket + Vector2(side * 8, -1)
		draw_rect(Rect2(foot - Vector2(5, 1), Vector2(10, 4)), INK)
		draw_rect(Rect2(foot - Vector2(4, 0), Vector2(8, 2)), STEEL)
		var claw := foot + Vector2(side * 3, -4)
		draw_rect(Rect2(claw - Vector2.ONE, Vector2(4, 6)), INK)
		draw_rect(Rect2(claw, Vector2(2, 4)), BRASS)
		draw_rect(Rect2(claw, Vector2(2, 1)), GOLD)

func _sparks(origin: Vector2, t: float, strike: bool) -> void:
	var count := 16 if strike else 8
	for i in count:
		var side := 1 if i % 2 == 0 else -1
		var x := side * ((0 if strike else 8) + t * (9 + (i * 13) % 17))
		var y := 23.0 * t * t - t * (26 + (i * 7) % 20)
		var p := (origin + Vector2(x, y)).round()
		var fade := 1.0 - smoothstep(0.64, 1.0, t)
		var tail := p + Vector2(-side, 1 if t < 0.52 else 0)
		draw_rect(Rect2(tail, Vector2.ONE), Color(CORAL, 0.85 * fade))
		draw_rect(Rect2(p, Vector2(2 if t < 0.45 else 1, 1)), Color(HOT.lerp(GOLD, t), fade))

func _draw_flight() -> void:
	if age < SHATTER:
		var fade := 1.0 - smoothstep(0.28, SHATTER, age)
		for i in fragments.size():
			var side := 1 if i % 2 == 0 else -1
			var v := Vector2(side * (35 + (i * 31) % 78), -60 - (i * 47) % 94)
			var p := fragments[i] + v * age + Vector2.DOWN * (290.0 * age * age)
			var vertical := (i + int(age * (12 + i))) % 2 == 0
			_link(p, vertical, Color(GOLD if i % 3 != 0 else MINT, fade))
	var t := age / FLIGHT
	var offset := impulse * t + Vector2.UP * (196.0 * t * (1.0 - t))
	var spin := (1.0 if impulse.x >= 0 else -1.0) * TAU * 1.5 * t
	_draw_iron((center + offset).round(), spin, 1.0 - smoothstep(0.66, 1.0, t), 1.0 - t)

func _draw_plug(tip: Vector2) -> void:
	var pulse := 0.5 + 0.5 * sin(room.elapsed * 5.0)
	var ivory := Color("#fff2c9")
	for r in [13, 11, 9]:
		draw_rect(Rect2(tip - Vector2.ONE * r, Vector2.ONE * (2 * r)), Color(MINT, 0.06 + 0.06 * pulse))
	# 双肩骨栓，中心留出深色环孔。
	for side: int in [-1, 1]:
		var x := -9 if side < 0 else 5
		draw_rect(Rect2(x, tip.y + 2, 4, 7), INK)
		draw_rect(Rect2(x + 1, tip.y + 3, 2, 5), ivory)
		draw_rect(Rect2(x, tip.y + 5, 4, 1), Color("#bc915c"))
	draw_rect(Rect2(tip + Vector2(-6, 3), Vector2(12, 6)), ivory)
	draw_rect(Rect2(tip + Vector2(-3, 6), Vector2(6, 2)), Color("#aa7952"))
	draw_rect(Rect2(tip + Vector2(-1, 5), Vector2(2, 4)), MINT)
	var hub := tip + Vector2.UP * 2
	for i in 7:
		var w: int = [4, 6, 7, 7, 7, 6, 4][i]
		draw_rect(Rect2(hub.x - w, hub.y - 7 + i * 2, w * 2, 2), INK)
		draw_rect(Rect2(hub.x - w + 1, hub.y - 6 + i * 2, w * 2 - 2, 1), MINT)
	draw_rect(Rect2(hub - Vector2(4, 5), Vector2(8, 10)), MINT)
	draw_rect(Rect2(hub - Vector2(5, 4), Vector2(10, 8)), MINT)
	draw_rect(Rect2(hub - Vector2(3, 3), Vector2(6, 6)), INK)
	draw_rect(Rect2(hub - Vector2(3, 5), Vector2(5, 1)), ivory)
	draw_rect(Rect2(hub - Vector2(6, 2), Vector2(1, 3)), ivory)

func _draw_grip(ring: Vector2) -> void:
	var hero: Vector2 = to_local(room.player.body_rect().get_center()).round()
	if not held:
		if room.player.octopus_unlocked and hero.length() < 49.0:
			Keys.draw_keycap(self, Vector2(-16, -40), "SHIFT_FULL", 1, Color("#e1adff"), Input.is_action_pressed("wr_cling"))
		return
	var steps := maxi(1, ceili(hero.distance_to(ring)))
	for i in steps:
		var p := hero.lerp(ring, float(i) / steps).round()
		draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), Color(MINT, 0.32))
		draw_rect(Rect2(p, Vector2.ONE), HOT if i % 5 == 0 else MINT)
	var cue := Vector2(roundf(hero.x * 0.5), minf(-40, hero.y - 26))
	var beat := fposmod(grip_time, 0.72) / 0.72
	var pull: Vector2 = -room.player._grip_direction
	if pull.is_zero_approx():
		pull.x = signf(room.player.global_position.x - anchor.global_position.x)
	var arrow := "DOWN"
	if pull.x < -0.5:
		arrow = "LEFT"
	elif pull.x > 0.5:
		arrow = "RIGHT"
	elif pull.y < -0.5:
		arrow = "UP"
	if plug:
		Keys.draw_glyph(self, (cue + pull * beat * 5.0).round(), arrow, 2, MINT)
		return
	var press := beat < 0.26
	var glow := GOLD.lerp(HOT, 0.5 + 0.5 * cos(TAU * beat))
	Keys.draw_keycap(self, cue + Vector2(-31, 0), "SHIFT_FULL", 1, MINT, true)
	Keys.draw_glyph(self, cue + Vector2(3, 3), "+", 1, HOT)
	Keys.draw_keycap(self, cue + Vector2(9, 0), "J", 1, glow, press)
	var kick := cue + Vector2(-43 if arrow == "LEFT" else 23, 3)
	kick += (pull * 5.0 * minf(beat * 3.0, 1.0)).round()
	Keys.draw_glyph(self, kick, arrow, 1, glow)
	if press:
		for side: int in [-1, 1]:
			var spark := kick + Vector2(2, 2) + pull.orthogonal() * side * 4 - pull * 4
			draw_rect(Rect2(spark.round(), Vector2(2, 1)), CORAL)
			draw_rect(Rect2((spark - pull).round(), Vector2.ONE), HOT)

func _draw() -> void:
	if age >= 0.0:
		_draw_flight()
		return
	if not anchor.visible or anchor.collision_layer == 0 or not is_instance_valid(room.player):
		return
	if plug:
		_draw_chain(PLUG_TIP)
		_draw_plug(PLUG_TIP)
		_draw_grip(PLUG_TIP)
		return
	var at := center
	var strain := held and strain_time > 0.0
	var phase := fposmod(strain_time, SPARK_PERIOD) / SPARK_PERIOD
	if strain:
		at.x += roundf(2.0 * sin(strain_time * 122.0))
		at.y -= roundf(3.0 * smoothstep(0.05, 0.78, phase) * (1.0 - smoothstep(0.78, 0.94, phase)))
	elif clang_left > 0:
		at.x += roundf(2.0 * sin(clang_left * 146.0) * clang_left / CLANG)
	var ring := at + RING
	var glint := 0.5 + 0.5 * sin(room.elapsed * 3.6)
	_draw_chain(ring)
	draw_rect(Rect2(ring - Vector2(7, 6), Vector2(14, 12)), Color(GOLD, 0.06 + glint * 0.10))
	_draw_iron(at, 0.0, 1.0, 1.0 if held or clang_left > 0 else 0.28 * glint)
	_draw_socket()
	if glint > 0.72 or held:
		var star := ring + Vector2(-3, -3)
		draw_rect(Rect2(star - Vector2(2, 0), Vector2(5, 1)), HOT)
		draw_rect(Rect2(star - Vector2(0, 2), Vector2(1, 5)), HOT)
	if strain:
		_sparks(socket, phase, false)
	if clang_left > 0.0:
		_sparks(impact, 1.0 - clang_left / CLANG, true)
	_draw_grip(ring)
