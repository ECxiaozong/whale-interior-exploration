extends Node2D
## 每房一组乐器。所有触碰在同一物理帧采样，然后一起判定和弦。
const BEAT := 60.0 / 96.0
const GOLD := Color("#ffe597")
const MINT := Color("#7bffe5")
const CORAL := Color("#ff8b78")
const PEARL := Color("#fff8d4")
const BRASS := Color("#8f6a3b")
const REED := Color("#3e3546")
const INK := Color("#0a1020")
const VOICE_COLORS := {"pedal": GOLD, "harp": MINT, "chime": PEARL}
const Rims := preload("res://scripts/act4_instruments.gd")
const KINDS := ["Act4ChordNode", "Act4EchoRelay", "Act4OrganValve"]

# 只缓存采样，不缓存节点。音头和尾音均收至零，多音按声部数预留余量。
class Voices extends Node:
	const RATE := 22050
	static var clips := {}
	var pool: Array[AudioStreamPlayer] = []

	static func synth(tone: String, notes: Array, stagger: float) -> AudioStreamWAV:
		var key := str(tone, notes, stagger)
		if clips.has(key):
			return clips[key]
		var length := 1.25 if tone == "organ" else 0.95
		if tone in ["tick", "drum", "clap"]:
			length = 0.13 if tone == "tick" else 0.42
		var count := roundi(length * RATE)
		var mix := PackedFloat32Array()
		mix.resize(count + roundi((notes.size() - 1) * stagger * RATE))
		for n in notes.size():
			var omega := TAU * 440.0 * pow(2.0, (int(notes[n]) - 69) / 12.0)
			var offset := roundi(n * stagger * RATE)
			for i in count:
				var t := float(i) / RATE
				var p := omega * t
				var env := smoothstep(0.0, 0.004, t) * (1.0 - smoothstep(length * 0.74, length, t))
				var wave := sin(p)
				match tone:
					"organ":
						wave = (wave + 0.28 * sin(2*p) + 0.18 * sin(3*p)) * exp(-1.75*t)
					"harp":
						wave = (wave + 0.4 * sin(2.003*p) * exp(-7*t)) * exp(-4.8*t)
					"gong", "chime":
						var ratio := 1.47 if tone == "gong" else 2.76
						wave = (wave + 0.36 * sin(ratio*p) + 0.15 * sin(4.08*p)) * exp(-3.4*t)
					"drum", "tick":
						wave = sin(p + 6.0 * (1.0 - exp(-70*t))) * exp(-4.5*t/length)
					"clap":
						var snap := sin(6*p + 3*sin(9.7*p)) * exp(-32*t)
						wave = wave * exp(-8*t) + 0.5 * snap
				mix[offset + i] += wave * env
		var pcm := PackedByteArray()
		pcm.resize(mix.size() * 2)
		var gain := 18000.0 / notes.size()
		for i in mix.size():
			pcm.encode_s16(2*i, roundi(mix[i] * gain))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.data = pcm
		clips[key] = wav
		return wav

	func _exit_tree() -> void:
		for voice in pool:
			voice.stop()

	func sound(tone: String, notes: Array, db := -9.0, stagger := 0.0) -> void:
		var voice: AudioStreamPlayer
		for candidate in pool:
			if not candidate.playing:
				voice = candidate
				break
		if voice == null:
			if pool.size() >= 6:
				voice = pool.pop_front()
			else:
				voice = AudioStreamPlayer.new()
				voice.bus = &"Feedback"
				add_child(voice)
			pool.append(voice)
		voice.stream = synth(tone, notes, stagger)
		voice.volume_db = db
		voice.play()

class Device extends Node2D:
	@onready var fields: Dictionary = get_meta("fields")
	@onready var channel: String = fields.channel
	@onready var role: String = fields.get("role", "valve")
	var active_left := 0.0
	var held := false
	var opened := false
	var touching := false
	var puffed := false
	var flash := 0.0
	var ripple := 0.0
	var bloom := 0.0
	var guide := 0.0
	var tether := 0

	func active() -> bool:
		return held or opened or active_left > 0.0

class Wave:
	var gong: Device
	var receiver: Device
	var elapsed_beats := 0.0
	var flight_beats: float
	var charged := false

	func difference(bell: Device) -> float:
		return elapsed_beats - float(bell.fields.get("sync_beat", gong.fields.get("sync_beat", 1.0)))

	func in_window(bell: Device) -> bool:
		return absf(difference(bell)) <= float(bell.fields.get("window_beats", gong.fields.get("window_beats", 0.45)))

	func point(lag := 0.0) -> Vector2:
		return gong.position.lerp(receiver.position, clampf((elapsed_beats - lag) / flight_beats, 0.0, 1.0))

@onready var room = get_parent()
@onready var voices := Voices.new()
var devices: Array[Device] = []
var chords := {}
var gate_bounds := {}
var valves := {}
var relays := {}
var waves := {}
var clock := 0.0

func _ready() -> void:
	name = "Act4MultiInstrumentFX"
	z_index = 1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	add_child(voices)
	for kind in KINDS:
		for device: Device in room.by_kind.get(kind, []):
			devices.append(device)
			if device.role in ["chime", "sync_bell"]:
				var ceiling := 0.0
				for wall: Rect2 in room.grid.solids:
					if wall.position.x <= device.position.x and device.position.x < wall.end.x and wall.end.y <= device.position.y - 12:
						ceiling = maxf(ceiling, wall.end.y)
				device.tether = roundi(device.position.y - ceiling)
			match kind:
				"Act4ChordNode": chords.get_or_add(device.channel, []).append(device)
				"Act4OrganValve": valves.get_or_add(device.channel, []).append(device)
				"Act4EchoRelay": relays.get_or_add(device.channel, []).append(device)

	for gate in room.by_kind.get("Gate", []):
		var channel: String = gate.get_meta("fields").get("channel", "")
		if chords.has(channel) or valves.has(channel) or relays.has(channel):
			var size: Vector2 = gate.get_meta("size")
			gate_bounds[channel] = Rect2(gate.position - size*0.5, size)

func _peer(channel: String, role: String) -> Device:
	for d: Device in relays[channel]:
		if d.role == role:
			return d
	return null

func _pressed(p: Vector2, hull: Rect2) -> bool:
	var sensor := Rect2(p + Vector2(-18, -16), Vector2(36, 18))
	if room.player.is_on_floor() and sensor.has_point(Vector2(hull.get_center().x, hull.end.y)):
		return true
	for box in room.by_kind.get("Crate", []):
		var size: Vector2 = box.get_meta("size")
		if box.visible and sensor.intersects(Rect2(box.position - size*0.5, size)):
			return true
	return false

func _touch(d: Device, hull: Rect2) -> void:
	var hero = room.player
	match d.role:
		"pedal":
			d.held = _pressed(d.position, hull)
			if not d.held:
				d.active_left = 0.0
			elif d.active_left <= 0.0:
				voices.sound("organ", [48])
				d.flash = 0.35
				d.active_left = 2.0 * BEAT
		"harp":
			var inside := Rect2(d.position + Vector2(-18, -44), Vector2(36, 46)).intersects(hull)
			var eligible: bool = inside and (not d.fields.get("puffer_only", false) or hero.inflated)
			if eligible and (not d.touching or (hero.inflated and not d.puffed)):
				d.active_left = d.fields.get("hold_seconds", 6.0)
				d.flash = 0.5
				if hero.inflated:
					d.ripple = 0.55
				voices.sound("harp", [63, 67], -7.0, 0.085)
			d.touching = eligible
			d.puffed = hero.inflated
		"valve":
			if not d.opened and hull.get_center().distance_to(d.position) <= 16.0 and (hero._hat or hero._surface_dir != Vector2.ZERO):
				d.opened = true
				d.flash = 0.6
				voices.sound("organ", [[60, 63, 67, 72][int(d.fields.valve_index)]])

func _resolve(group: Array, channel: String, pipes: bool) -> void:
	for d: Device in group:
		if not d.active():
			return
	voices.sound("organ", [60, 63, 67, 72] if pipes else [48, 55, 63, 67, 72], -4.0)
	_complete(group, channel)

func _complete(group: Array, channel: String) -> void:
	for d: Device in group:
		d.bloom = 0.65
	var game := get_tree().current_scene
	if game and game.has_method("shake_camera"):
		game.shake_camera(1.35, 0.08)
	room.unlock_channel(channel)

# 只使用虾炮真实命中点之前的线段。相邻钟和锣不会被同一发重复触发。
func strike(origin: Vector2, impact: Vector2) -> void:
	var target: Device
	var best := INF
	for d in devices:
		if room.channels.has(d.channel) or d.role not in ["chime", "gong", "sync_bell"]:
			continue
		var distance := INF
		if d.role == "chime":
			distance = room._shot_target_distance(origin, impact, d.position, 12.0)
		if d.position.distance_to(impact) <= 26.0:
			distance = minf(distance, origin.distance_squared_to(d.position))
		if distance < best:
			target = d
			best = distance
	if target == null:
		return
	var ch := target.channel
	match target.role:
		"chime":
			target.active_left = target.fields.get("hold_seconds", 6.0)
			target.flash = 0.6
			voices.sound("chime", [67, 79])
		"gong":
			var receiver := _peer(ch, "receiver")
			if receiver == null or waves.has(ch):
				return
			var wave := Wave.new()
			wave.gong = target
			wave.receiver = receiver
			wave.flight_beats = target.fields.get("flight_beats", 2.0)
			waves[ch] = wave
			target.flash = 0.5
			voices.sound("gong", [60])
		"sync_bell":
			_sync(target, waves.get(ch))

func _sync(bell: Device, wave: Wave) -> void:
	if wave != null and wave.charged:
		return
	if wave != null and wave.in_window(bell):
		wave.charged = true
		bell.flash = 0.48
		voices.sound("clap", [67, 70], -6.0)
	else:
		bell.flash = 0.16
		voices.sound("tick", [60], -15.0)

func _advance(ch: String, wave: Wave, dt: float, hull: Rect2) -> void:
	wave.elapsed_beats = minf(wave.flight_beats, wave.elapsed_beats + dt / BEAT)
	var needs_sync := false
	for d: Device in relays[ch]:
		if d.role != "sync_bell":
			continue
		needs_sync = true
		var contact := Rect2(d.position - Vector2(12, 12), Vector2(24, 24)).intersects(hull)
		if contact and (not d.touching or wave.in_window(d)):
			_sync(d, wave)
		d.touching = contact
	if wave.elapsed_beats < wave.flight_beats:
		return
	waves.erase(ch)
	if wave.charged or not needs_sync:
		voices.sound("organ", [60, 63, 67, 72], -4.0, 0.055)
		_complete(relays[ch], ch)
	else:
		voices.sound("drum", [48], -12.0)
		wave.receiver.guide = 0.85

func tick(dt: float, hull: Rect2) -> void:
	clock += dt
	for d in devices:
		d.flash = maxf(0.0, d.flash - dt)
		d.ripple = maxf(0.0, d.ripple - dt)
		d.bloom = maxf(0.0, d.bloom - dt)
		d.guide = maxf(0.0, d.guide - dt)
		if room.channels.has(d.channel):
			continue
		d.active_left = maxf(0.0, d.active_left - dt)
		_touch(d, hull)
	for ch in chords:
		if not room.channels.has(ch):
			_resolve(chords[ch], ch, false)
	for ch in valves:
		if not room.channels.has(ch):
			_resolve(valves[ch], ch, true)
	for ch in waves.keys():
		if room.channels.has(ch):
			waves.erase(ch)
		else:
			_advance(ch, waves[ch], dt, hull)
	queue_redraw()

func _r(p: Vector2, x: float, y: float, w: int, h: int, color: Color) -> void:
	if w > 0 and h > 0:
		draw_rect(Rect2((p + Vector2(x, y)).round(), Vector2(w, h)), color)

func _frame(p: Vector2, radius: int, color: Color) -> void:
	for s in [-1, 1]:
		_r(p, 3-radius, s*radius, radius*2-5, 1, color)
		_r(p, s*radius, 3-radius, 1, radius*2-5, color)
		for t: int in [-1,1]:
			for i in 3:
				_r(p, s*(radius-i), t*(radius-2+i), 1, 1, color)

const BRONZE := Color("#52381c")
const METAL := Color("#b58038")
const GILT := Color("#f4ca72")
const IVORY := Color("#fff6d6")
const BONE := Color("#b5a591")
const SOCKET := Color("#0c1324")

# 两把潮汐琴共用鳍冠与曲柱。弦长随琴身变化，拨弦相位来自各自的节拍。
const FIN := [
	".##...........#",
	".#@##.......##*#",
	"..#@@###..##@*+#",
	"..#@***###@@*+#",
	"...#*++*@**+-#",
	"....##+**+-##",
	"...##@*++-#",
	"..#@*+-#*-#",
	"..#*+##.+-#",
	"..#+-#..##",
	"...##",
]
const FIN_COLORS := {"#": INK, "-": BRONZE, "+": METAL, "*": GILT, "@": IVORY}

static func _fin(canvas: CanvasItem, p: Vector2) -> void:
	for row in FIN.size():
		var strip: String = FIN[row]
		for col in strip.length():
			if strip[col] != ".":
				canvas.draw_rect(Rect2(p + Vector2(col, row), Vector2.ONE), FIN_COLORS[strip[col]])

static func _tide_harp(canvas: CanvasItem, origin: Vector2, height: int, lit: bool, phase: float, flash: float, solo: bool) -> void:
	var p := origin.round()
	var neck := 8-height
	var gold := GOLD if lit else GILT
	var sea := MINT if lit else Color("#55b5b9")
	for i in 5:
		var x := i*4-8
		var top := neck + roundi(7*smoothstep(-11, 11, x)) + 2
		var t := fposmod(phase*2-i, 5.0)
		var bend := flash*3*sin(phase*33+i)
		if solo:
			bend = 2*exp(-3*t)*sin(29*t) if lit else 0.0
		for y in range(top, -4):
			var fraction := float(y-top)/(-4-top)
			var dx := roundi(bend*sin(PI*fraction))
			var gleam := absf(fraction-fposmod(phase*0.36+i*0.19, 1.0))
			var silk := sea.lerp(Color("#266681"), absf(fraction-0.48)*1.08)
			if gleam < 0.08 or (solo and lit and t < 0.5):
				silk = IVORY if gleam < 0.025 else MINT
			canvas.draw_rect(Rect2(p+Vector2(x+dx, y), Vector2.ONE), silk)
	# 向内卷曲的骨柱与右侧渐宽的共鸣箱。
	for side: int in [-1, 1]:
		var start := neck + (0 if side < 0 else 7)
		for y in range(start, -3):
			var t := float(y-start)/(-4-start)
			var curve := roundi(1.35*sin(TAU*t)) if side < 0 else roundi(1.5*sin(PI*t))
			var x := side*(13+curve)
			var w := 3 if side < 0 or t > 0.6 else 2
			canvas.draw_rect(Rect2(p+Vector2(x-w,y), Vector2(2*w+1,1)), INK)
			canvas.draw_rect(Rect2(p+Vector2(x-w+1,y), Vector2(2*w-1,1)), BRONZE)
			canvas.draw_rect(Rect2(p+Vector2(x-w+1,y), Vector2(w,1)), BONE if side < 0 else METAL)
			canvas.draw_rect(Rect2(p+Vector2(x-w+1,y), Vector2.ONE), IVORY if side < 0 else gold)
			if w == 3:
				canvas.draw_rect(Rect2(p+Vector2(x+1,y), Vector2.ONE), gold)
		for y in [-8, -6]:
			canvas.draw_rect(Rect2(p+Vector2(side*13-3,y), Vector2(7,1)), METAL)
			canvas.draw_rect(Rect2(p+Vector2(side*13-2,y), Vector2(3,1)), gold)
	for x in range(-15, 16):
		var y := neck + roundi(7*smoothstep(-11, 11, x))
		canvas.draw_rect(Rect2(p+Vector2(x,y-2),Vector2(1,7)), INK)
		canvas.draw_rect(Rect2(p+Vector2(x,y-1),Vector2(1,5)), BRONZE)
		canvas.draw_rect(Rect2(p+Vector2(x,y-1),Vector2(1,2)), BONE)
		canvas.draw_rect(Rect2(p+Vector2(x,y-1),Vector2.ONE), IVORY)
		if absi(x) <= 8 and x%4 == 0:
			canvas.draw_rect(Rect2(p+Vector2(x-1,y+1),Vector2(2,2)), gold)
			canvas.draw_rect(Rect2(p+Vector2(x-1,y+1),Vector2.ONE), IVORY)
	_fin(canvas, p+Vector2(-17, -height))
	canvas.draw_rect(Rect2(p+Vector2(10,neck+6), Vector2(5,5)), METAL)
	canvas.draw_rect(Rect2(p+Vector2(11,neck+7), Vector2(3,3)), INK)
	canvas.draw_rect(Rect2(p+Vector2(12,neck+8), Vector2.ONE), MINT)
	canvas.draw_rect(Rect2(p+Vector2(-16,-5), Vector2(33,5)), INK)
	canvas.draw_rect(Rect2(p+Vector2(-15,-4), Vector2(31,3)), BRONZE)
	canvas.draw_rect(Rect2(p+Vector2(-15,-4), Vector2(31,1)), gold)
	for x in range(-12, 13, 4):
		canvas.draw_rect(Rect2(p+Vector2(x-1,-3), Vector2(3,1)), METAL)
		canvas.draw_rect(Rect2(p+Vector2(x,-2), Vector2.ONE), sea)

func _pedal(p: Vector2, lit: bool, flash: float) -> void:
	var top := -6 if lit else -10
	if lit:
		for i in 3:
			_r(p, -20+i*3, top-3-i*3, 41-i*6, 9+i*3, Color(GOLD, 0.06+flash*0.19))
	_r(p, -18, -5, 36, 8, INK)
	_r(p, -17, -4, 34, 6, Color("#4e3722"))
	_r(p, -16, -3, 32, 4, METAL)
	_r(p, -15, top-1, 30, 2-top, INK)
	_r(p, -14, top, 28, -top, Color("#0c1222"))
	_r(p, -15, 1, 30, 1, GOLD if lit else BRASS)
	for side: int in [-1, 1]:
		_r(p, side*16-2, top+2, 4, -top, INK)
		_r(p, side*16-1, top+3, 2, -top-2, METAL)
		_r(p, side*16-1, top+3, 2, 1, IVORY)
		_r(p, side*16-1, -1, 2, 2, BRONZE)
		_r(p, side*16-1, -1, 1, 1, GOLD)
	for x in range(-12, 13, 4):
		var y := top+1+int(x%8 != 0)
		_r(p, x-1, y, 3, -y, METAL)
		_r(p, x-1, y, 2, -y-1, GOLD if lit else BONE)
		_r(p, x-1, y, 1, -y-2, IVORY)
		_r(p, x-1, y, 3, 1, Color.WHITE if lit else PEARL)
	if lit:
		for i in range(-2, 3):
			var height := 32 - absi(i)*7 + roundi(35*flash)
			_r(p, i*5-2, top-height, 4, height, Color(GOLD, 0.10 + flash*0.3))
			_r(p, i*5, top-fposmod(clock*18+i*13, height), 1, 3, GOLD)

func _harp(d: Device, lit: bool, left: float) -> void:
	var p := d.position
	_tide_harp(self, p, 44, lit, clock, d.flash, false)
	if d.fields.get("puffer_only", false):
		Rims.ring(self, p+Vector2(0,-21), 6, 1, PEARL)
		_r(p, -3, -24, 2, 2, PEARL)
	if d.ripple > 0:
		Rims.ring(self, p+Vector2(0,-21), roundi(30-40*d.ripple), 2, Color(MINT, d.ripple*1.8))
	for s in [-1, 1]:
		var h := ceili(40 * left)
		_r(p, s*17, -3-h, 1, h, MINT)
		if h > 0:
			_r(p, s*17-1, -4-h, 3, 2, PEARL)

func _bell(d: Device, lit: bool, left: float) -> void:
	var p := d.position
	# 侧视窄环穿过正面宽环，每节封口都留一格暗孔。
	_r(p, 0, -d.tether, 1, d.tether-10, BRONZE)
	for y in range(12, d.tether-5, 7):
		_r(p, -1, -y-3, 3, 5, INK)
		_r(p, -1, -y-3, 2, 4, METAL)
		_r(p, -1, -y-2, 1, 2, GILT)
		_r(p, -2, -y-6, 5, 4, INK)
		_r(p, -1, -y-6, 3, 4, METAL)
		_r(p, 0, -y-5, 1, 2, INK)
		_r(p, -1, -y-6, 1, 2, IVORY if lit else GILT)
	var sync := d.role == "sync_bell"
	var wave: Wave = waves.get(d.channel)
	var tint := CORAL if sync else PEARL
	if sync and d.flash > 0.0 and (wave == null or not wave.charged):
		tint = Color("#ffb04e")
	if sync and wave != null:
		var r := 13 + roundi(minf(15.0, absf(wave.difference(d))*15.0))
		var in_time := wave.in_window(d) or wave.charged
		_frame(p, r, MINT if in_time else GOLD)
		if in_time:
			_frame(p, r+2, Color(MINT, 0.45))
			lit = true
	elif not sync and left > 0:
		Rims.ring(self, p, 12 + ceili(left*8), 1, GOLD)
	_r(p, -5, -11, 11, 3, INK)
	_r(p, -4, -10, 9, 1, METAL)
	for x in [-4, 0, 4]:
		_r(p, x-1, -12, 3, 4, BRONZE)
		_r(p, x-1, -12, 2, 3, GILT)
		_r(p, x-1, -12, 1, 1, IVORY)
	var swing := sin(d.flash*33)*d.flash*6
	var shine := IVORY if lit else GILT
	const WIDTHS := [4,6,7,8,8,8,8,8,8,8,9,9,10,11,12,12,11]
	for i in WIDTHS.size():
		var w: int = WIDTHS[i]
		var x := roundi(swing*i/16.0)
		var y := i-9
		_r(p, x-w, y, 2*w+1, 1, INK)
		_r(p, x-w+1, y, 2*w-1, 1, BRONZE)
		_r(p, x-w+2, y, w+2, 1, METAL)
		if w >= 7:
			_r(p, x+3, y, 1, 1, GILT if lit else METAL)
		_r(p, x-w+3, y, 3, 1, GILT)
		_r(p, x-w+3, y, 1, 1, IVORY)
		_r(p, x+w-2, y, 1, 1, METAL)
		if i in [4, 11, 14]:
			_r(p, x-w+1, y, 2*w-1, 1, shine)
			_r(p, x-w+3, y, 4, 1, IVORY)
		elif i in [5, 12, 15]:
			_r(p, x-w+1, y, 2*w-1, 1, BRONZE)
	_r(p, swing*0.5, -2, 1, 3, GILT)
	_r(p, swing*0.5-1, -1, 3, 1, GILT)
	_r(p, swing*0.5, -1, 1, 1, MINT if lit else BRONZE)
	_r(p, swing-9, 7, 19, 1, INK)
	_r(p, swing-6, 7, 13, 1, tint if lit else METAL)
	_r(p, -swing, 7, 1, 3, GILT)
	_crystal(p+Vector2(-swing,10), MINT if lit else tint, 2)
	if not sync:
		for side: int in [-1,1]:
			var drop := p+Vector2(side*9+swing, 12+side)
			_r(drop, 0, -5-side, 1, 5+side, METAL)
			_crystal(drop, PEARL if lit else MINT, 1)

func _crystal(p: Vector2, tint: Color, radius: int) -> void:
	for y in range(-radius-1, radius+2):
		var w := radius-absi(y)
		_r(p, -w-1, y, w*2+3, 1, INK)
		if w >= 0:
			_r(p, -w, y, w*2+1, 1, tint.darkened(0.43))
			_r(p, -w, y, w+1, 1, tint)
			_r(p, 0, y, w, 1, tint.lerp(IVORY, 0.54) if y >= 0 else tint)
	_r(p, 0, -1, 1, 1, Color.WHITE)

func _track(p: Vector2, length: int, lit: bool) -> void:
	_r(p, 0, -3, length, 5, Color("#273e66"))
	_r(p, 0, -2, length, 4, INK)
	for x in range(0, length, 8):
		var w := mini(7, length-x)
		_r(p, x, -2, w, 3, BRONZE)
		_r(p, x, -2, w, 1, GILT if lit else METAL)
		_r(p, x+1, -2, mini(2,w-1), 1, IVORY if lit else GILT)
		_r(p, x+1, -1, w-2, 1, MINT if lit else Color("#44737b"))

func _rail(channel: String) -> void:
	var gong := _peer(channel, "gong")
	var bell := _peer(channel, "sync_bell")
	var receiver := _peer(channel, "receiver")
	if not gong or not receiver:
		return
	var y := float(gong.get_meta("size").y)*0.5 - 1
	var span := roundi(receiver.position.x-gong.position.x)
	_track(gong.position+Vector2(0,y), span, room.channels.has(channel))
	if gate_bounds.has(channel):
		_conduit(receiver, gate_bounds[channel])
	if bell:
		for s: int in [-1,1]:
			_r(bell.position, 5*s-1, y-3, 3, 4, INK)
			_r(bell.position, 5*s, y-2, 1, 3, GILT)
			_r(bell.position, 4*s, y-3, 1, 1, MINT)

func _gem(p: Vector2, tint: Color, lit: bool) -> void:
	if lit:
		Rims.ring(self, p, 5, 5, Color(tint, 0.16))
	for y in range(-4, 5):
		var w := 4-absi(y)
		_r(p, -w, y, w*2+1, 1, METAL if y > 0 else GILT)
		_r(p, -w, y, 1, 1, IVORY if lit else METAL)
	_crystal(p, tint if lit else SOCKET.lerp(tint, 0.32), 2)
	if not lit:
		_r(p, 0, -1, 1, 1, tint)
	else:
		_r(p, 0, -2, 1, 3, Color.WHITE)

func _conduit(receiver: Device, gate: Rect2) -> void:
	var lit: bool = room.channels.has(receiver.channel)
	var floor_pos := receiver.position + Vector2(0, receiver.get_meta("size").y*0.5-1)
	var side := 1 if gate.get_center().x > floor_pos.x else -1
	var terminal := gate.get_center() - Vector2(side*(gate.size.x*0.5+5), 0)
	var horizontal := Vector2(minf(terminal.x, floor_pos.x), floor_pos.y)
	var vertical := Vector2(terminal.x, minf(terminal.y, floor_pos.y))
	var width := roundi(absf(terminal.x - floor_pos.x))
	var height := roundi(absf(terminal.y - floor_pos.y))
	var gold := GOLD if lit else Color("#a78350")
	var aqua := MINT if lit else Color("#49888d")
	_track(horizontal, width+1, lit)
	_r(vertical, -2, 0, 5, height+1, INK)
	for y in range(0, height, 7):
		_r(vertical, -1, y, 3, mini(6,height-y), BRONZE)
		_r(vertical, -1, y, 1, mini(6,height-y), gold)
		_r(vertical, 0, y, 1, mini(4,height-y), aqua)
	_r(terminal, mini(0, 5*side), 0, 6, 1, gold)
	for x in range(-5, 6):
		var top := -9 + absi(x) + maxi(0, absi(x)-3)
		_r(terminal, x, top, 1, 7-top, INK)
		_r(terminal, x, top+1, 1, 5-top, BRONZE)
		_r(terminal, x, top+1, 1, 1, IVORY if x <= 0 else GILT)
	_r(terminal, -4, 5, 9, 1, METAL)
	_gem(terminal, MINT, lit)

func _plaque(p: Vector2, half: int) -> void:
	# 尖拱中轴、象牙内嵌线与两侧柱帽。凹面留给珠座与时值。
	for x in range(-half, half+1):
		var k := absi(x)
		var top := -15+roundi(6.0*k/half)+maxi(0,k-half+4)
		var foot := 15-maxi(0,k-half+3)
		_r(p, x, top, 1, foot-top+1, INK)
		_r(p, x, top+1, 1, foot-top-1, BRONZE)
		_r(p, x, top+1, 1, 1, GILT if x <= 0 else METAL)
		_r(p, x, top+3, 1, 1, IVORY if k%6 else METAL)
		_r(p, x, top+4, 1, 8-top, SOCKET)
		_r(p, x, foot-2, 1, 1, METAL)
	_crystal(p+Vector2(0,-14), GILT, 2)
	for side: int in [-1,1]:
		var x := side*(half-1)
		_r(p, x-1, -6, 3, 19, INK)
		_r(p, x-1, -5, 2, 17, METAL)
		_r(p, x-1, -3, 1, 12, GILT)
		for y in [-6, 10]:
			_r(p, x-2, y, 5, 3, BRONZE)
			_r(p, x-1, y, 3, 2, METAL)
			_r(p, x-1, y, 2, 1, IVORY)
		for i in 3:
			_r(p, side*(3+i*2)-1, -10+i, 3, 1, BRASS)
		_r(p, side*8, -8, 1, 2, GILT)

func _crest(channel: String) -> void:
	var gate: Rect2 = gate_bounds[channel]
	var solved: bool = room.channels.has(channel)
	var pipes := valves.has(channel)
	var group: Array = valves[channel] if pipes else chords[channel]
	var side := 1 if group[0].position.x > gate.get_center().x else -1
	var half := 20 if pipes else 15
	var p := gate.get_center() + Vector2(side*(gate.size.x*0.5+half+3), -8 if pipes else -6)
	_r(p, -half-3 if side > 0 else half, 0, 4, 1, GOLD)
	_plaque(p, half)
	if pipes:
		for d: Device in group:
			var index := int(d.fields.valve_index)
			var lit := solved or d.opened
			var x := index*9 - 14
			var y := 4 - index*2
			_r(p, x-3, y+3, 7, 9-y, INK)
			_r(p, x-2, y+3, 5, 8-y, BRONZE)
			_r(p, x-1, y+3, 3, 8-y, MINT if lit else METAL)
			_r(p, x-1, y+4, 1, 7-y, IVORY if lit else GILT)
			_r(p, x-2, y+4, 5, 1, GILT)
			_r(p, x, y+5, 2, 1, INK)
			_r(p, x-2, 10, 5, 1, PEARL if lit else BRASS)
			_gem(p + Vector2(x, y), GOLD, lit)
		return
	for d: Device in chords[channel]:
		var x := -9 if d.role == "pedal" else (0 if d.role == "harp" else 9)
		var color: Color = VOICE_COLORS[d.role]
		var lit := solved or d.active()
		var level := 1.0 if solved else clampf(d.active_left / float(d.fields.get("hold_seconds", 6.0)), 0, 1)
		if d.role == "pedal" and not solved:
			level = clampf(d.active_left / (2.0*BEAT), 0, 1)
		_gem(p + Vector2(x, 0), color, lit)
		_r(p, x-1, 5, 3, 6, REED)
		_r(p, x, 5, 1, 6, INK)
		var height := ceili(6*level)
		if height > 0:
			_r(p, x-1, 11-height, 3, height, Color(color, 0.32))
			_r(p, x, 11-height, 1, height, color)
			_r(p, x-1, 11-height, 3, 1, IVORY)

func _pedestal(p: Vector2) -> void:
	_r(p, -15, 11, 31, 3, INK)
	_r(p, -13, 9, 27, 5, INK)
	_r(p, -12, 10, 25, 3, BRONZE)
	_r(p, -11, 10, 23, 1, GILT)
	_r(p, -14, 12, 29, 1, Color("#405270"))
	for x in [-11, -7, 7, 11]:
		_r(p, x, 11, 1, 1, IVORY)

func _gong(p: Vector2, bright: bool) -> void:
	# 鲸肋向外翻成檐角，双绳从拱肩穿过锣缘。
	for side: int in [-1, 1]:
		var x := side*13
		_r(p, x-2, -10, 5, 22, INK)
		_r(p, x-1, -10, 3, 21, BRONZE)
		_r(p, x-1, -9, 2, 19, METAL)
		_r(p, x-1, -7, 1, 15, IVORY)
		_r(p, side*5, -15, 1, 9, METAL)
		for i in 17:
			var y := -21+roundi(i*0.6) + maxi(0,i-9) - 3*maxi(0,i-13)
			_r(p, side*i, y, 1, 6, INK)
			_r(p, side*i, y+1, 1, 4, BRONZE)
			_r(p, side*i, y+1, 1, 2, BONE)
			_r(p, side*i, y+1, 1, 1, IVORY)
			_r(p, side*i, y+4, 1, 1, METAL)
		_crystal(p+Vector2(x,-9), GILT, 1)
	_crystal(p+Vector2(0,-19), GILT, 2)
	# 交替翻转向光面，压出锣缘和凸心。
	for radius: int in [10,9,8,6,4,3]:
		var face := radius in [9,6,3]
		for y in range(-radius, radius+1):
			var w := roundi(sqrt(radius*radius-y*y))
			var sheen := clampi(roundi(w-y*0.64), 0, w*2+1)
			_r(p, -w, y, w*2+1, 1, BRONZE if face else INK)
			_r(p, -w, y, sheen, 1, METAL if face else BRONZE)
			if face:
				_r(p, -w, y, mini(sheen, 2), 1, GILT)
				if y < 0 and y > -radius+1:
					_r(p, -w, y, 1, 1, IVORY)
	_r(p, -1, -2, 3, 3, MINT if bright else GOLD)
	_r(p, -1, -2, 2, 1, IVORY)
	for i in 11:
		var h := 2 + roundi(6*pow(i/10.0, 2))
		_r(p, 10+i, -h-1, 1, 2*h+3, INK)
		_r(p, 10+i, -h, 1, 2*h+1, BRONZE)
		_r(p, 10+i, -h, 1, h+2, METAL)
		_r(p, 10+i, -h, 1, 2, GILT)
		_r(p, 10+i, -h, 1, 1, IVORY)
	_r(p, 19, -9, 4, 19, INK)
	_r(p, 19, -9, 1, 19, GILT)
	_r(p, 20, -8, 1, 16, IVORY)
	_r(p, 21, -6, 1, 13, BRONZE)
	_r(p, 22, -7, 1, 15, METAL)
	for i in 2:
		var alpha := 0.73+0.21*sin(clock*4-i)
		for j in range(-5, 6):
			var x := 30+6*i-absi(j)
			_r(p, x-1, j, 4, 1, Color(MINT, 0.14))
			_r(p, x, j, 2, 1, Color(MINT if i else GOLD, alpha))

func _receiver(p: Vector2, lit: bool) -> void:
	_r(p, 5, -3, 8, 14, INK)
	_r(p, 6, -3, 6, 13, BRONZE)
	_r(p, 8, 0, 2, 10, METAL)
	_r(p, 8, 1, 1, 7, GILT)
	for j in range(-13, 12):
		var x := 5-roundi(16*pow(j/13.0, 2))
		_r(p, x-3, j, 10, 1, INK)
		_r(p, x-2, j, 8, 1, BRONZE)
		_r(p, x-2, j, 2, 1, MINT if lit else GILT)
		_r(p, x+1, j, 3, 1, BONE)
		_r(p, x+1, j, 1, 1, IVORY)
		_r(p, x+4, j, 1, 1, METAL)
	_r(p, -7, -2, 14, 5, INK)
	_r(p, -7, -1, 14, 3, METAL)
	_r(p, -7, -1, 14, 1, IVORY)
	_r(p, -7, -4, 3, 9, GILT)
	for s: int in [-1,1]:
		_r(p, -14, s*3-2, 9, 5, INK)
		_r(p, -14, s*3-1, 9, 3, METAL)
		_r(p, -13, s*3-1, 8, 2, MINT)
		_r(p, -13, s*3-1, 3, 1, IVORY)
	_crystal(p+Vector2(-1,0), MINT if lit else GOLD, 2)

func _drum(d: Device, lit: bool) -> void:
	var p := d.position
	_pedestal(p)
	if d.role == "gong":
		_gong(p, lit or d.flash > 0)
	else:
		_receiver(p, lit)
	if d.flash > 0:
		Rims.ring(self, p, roundi(23-d.flash*20), 1, Color(GOLD, d.flash*1.8))
	if d.guide > 0:
		var bell := _peer(d.channel, "sync_bell")
		if bell:
			var steps := maxi(1, ceili(p.distance_to(bell.position)/6))
			for i in steps:
				var t := (i + fposmod(clock*7, 1.0))/steps
				_r(p.lerp(bell.position, t), 0, 0, 2, 2, Color(CORAL, d.guide))

func _valve(d: Device, lit: bool) -> void:
	var p := d.position
	var count := int(d.fields.valve_index) + 1
	_r(p, -6, -12, 13, 25, INK)
	_r(p, -5, -11, 11, 23, BRONZE)
	_r(p, -4, -11, 6, 23, METAL)
	_r(p, -3, -11, 2, 23, GILT)
	_r(p, -3, -11, 1, 23, IVORY)
	_r(p, 4, -11, 1, 23, METAL)
	_r(p, -8, -7, 17, 15, INK)
	_r(p, -7, -6, 15, 12, Color("#11213a"))
	for y in [-10, 6]:
		_r(p, -9, y, 19, 5, INK)
		_r(p, -8, y+1, 17, 3, BRONZE)
		_r(p, -6, y+3, 13, 1, BRASS)
		_r(p, -7, y+1, 15, 2, METAL)
		_r(p, -7, y+1, 15, 1, MINT if lit else GILT)
		_r(p, -5, y+1, 4, 1, IVORY)
		for x in [-7,7]:
			_r(p, x, y+2, 1, 1, IVORY)
			_r(p, x, y+3, 1, 1, INK)
	for i in count:
		# 三格簧面、一道墨缝，四簧正好占十五列。
		var x := 4*i-2*(count-1)
		var h := 5 + roundi(i*1.5)
		_r(p, x-2, -5, 1, 11, INK)
		_r(p, x-1, 5-h, 3, h, Color("#266681") if lit else METAL)
		_r(p, x-1, 5-h, 2, h-1, MINT if lit else GILT)
		_r(p, x-1, 5-h, 1, h-2, IVORY)
		_r(p, x, 4-h, 1, 1, IVORY)
	for i in 4:
		var t := fposmod(clock*0.65+i*0.25+count*0.17, 1.0)
		var x := (i-1.5)*2.5 + sin(clock*2+i+p.x*0.07)
		var alpha := sin(PI*t)*(1.0 if lit else 0.65)
		var mote := GOLD if i%2 else MINT
		_r(p, x-1, -15-t*16, 3, 4, Color(mote, 0.11*alpha))
		_r(p, x, -14-t*16, 1, 2, Color(mote, alpha))

func _draw_wave(wave: Wave) -> void:
	var p := wave.point()
	for i in range(5, -1, -1):
		var tail := wave.point(i*0.055)
		var color := Color(CORAL if wave.charged else GOLD, 1.0-i*0.16)
		for y in range(-6, 6):
			var w := 6 - absi(y) + int(y < 0)
			_r(tail, -w, y, 2*w, 1, color)
	_r(p, -2, -2, 4, 4, PEARL)
	if wave.charged:
		Rims.ring(self, p, 8, 1, GOLD)
		Rims.ring(self, p, 11, 1, MINT)

func _draw() -> void:
	for channel in relays:
		_rail(channel)
	for channel in gate_bounds:
		if chords.has(channel) or valves.has(channel):
			_crest(channel)
	for d in devices:
		var solved: bool = room.channels.has(d.channel)
		var lit := solved or d.active()
		var left := 1.0 if solved else clampf(d.active_left / float(d.fields.get("hold_seconds", 6.0)), 0, 1)
		var p := d.position
		if lit and d.role != "valve":
			Rims.ring(self, p, 13, 13, Color(GOLD, 0.09))
		match d.role:
			"pedal": _pedal(p, lit, d.flash)
			"harp": _harp(d, lit, left)
			"chime", "sync_bell": _bell(d, lit, left)
			"gong", "receiver": _drum(d, lit)
			"valve": _valve(d, lit)
		if d.bloom > 0:
			var t := 1.0 - d.bloom / 0.65
			Rims.ring(self, p, roundi(6+26*t), 1, Color(MINT, 1.0-t))
			for i in 12:
				var spark := p + Vector2.from_angle(TAU*i/12.0) * (9+35*t) + Vector2.UP * t*10
				_r(spark, 0, 0, 2, 2, Color(GOLD if i%2 else MINT, 1.0-t))
	for wave: Wave in waves.values():
		_draw_wave(wave)
