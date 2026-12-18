extends Node2D
## 余音井的反向水滴。听完整句，在发出倒吸声的跳豆旁按顺序起跳，不限制答奏速度。
const Bean := preload("res://scripts/hopping_bean_fx.gd")
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const CHANNEL := "perm_undertow_duet"
const PATTERN := [0, 1, 0, 1, 1, 0, 1, 0]
const REVERSED := [1, 2, 5, 6]
const AQUA := Color("#64f8ea")
const AMBER := Color("#ffc86e")
const PINK := Color("#ff6586")
enum State { AWAY, LISTEN, ANSWER, RETRY, OPEN }
var state := State.AWAY
var beans: Array[Bean] = []
var pocket
var reply: Array[int] = []
var left := 0.0
var note := -1
var last_jump := 0
var hint_played := false
var cue := AudioStreamPlayer.new()
var home: Array[Vector2] = []
var tails := [0.0, 0.0]
var inward := [false, false]
static var drops: Array[AudioStreamWAV] = []
@onready var room = get_parent()
@onready var audio = get_node("/root/AudioManager")

func _ready() -> void:
	for prop in room.by_kind.get("DecorProp", []):
		if prop is Bean:
			beans.append(prop)
	if beans.size() != 2 or not room.by_kind.has("DarkPocket"):
		set_physics_process(false)
		return
	beans.sort_custom(func(a, b): return a.position.x < b.position.x)
	for b in beans:
		home.append(b.position)
	pocket = room.by_kind.DarkPocket[0]
	z_index = 5
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	cue.bus = &"Feedback"
	cue.volume_db = -4.0
	add_child(cue)
	if drops.is_empty():
		for hz in [440.0, 660.0]:
			drops.append(_drop(hz, false))
			drops.append(_drop(hz, true))

# 同一片水滴正放与反放，保持频谱和峰值一致。听音头方向，单声道也能解。
static func _drop(hz: float, reverse: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = Pulse.MIX_RATE
	var count := roundi(wav.mix_rate * 0.31)
	var pcm := PackedByteArray()
	pcm.resize(2 * count)
	for i in count:
		var t := float(i) / wav.mix_rate
		var phase := TAU * hz * (t - 0.014 * (1.0 - exp(-34.0 * t)))
		var env := minf(1.0, t * 360.0) * exp(-14.0 * t) * (1.0 - smoothstep(0.26, 0.31, t))
		var ring := sin(phase) + 0.23 * sin(phase * 2.71) + 0.15 * sin(phase * 4.2)
		pcm.encode_s16((count - i - 1 if reverse else i) * 2, roundi(21800.0 * ring * env))
	wav.data = pcm
	return wav

func _ping(side: int, reverse: bool) -> void:
	cue.stream = drops[2 * side + int(reverse)]
	cue.play()
	tails[side] = 0.33
	inward[side] = reverse
	beans[side].excite()

func _listen() -> void:
	state = State.LISTEN
	note = -1
	reply.clear()
	left = 0.52

func _reward() -> void:
	state = State.OPEN
	audio.set_listening(false)
	room._signal_gates(home[1], CHANNEL, AQUA)
	room._unlock_channel(CHANNEL)
	room.pixel_burst(room, (home[0]+home[1])*0.5, AQUA, -40.0)

func _answer(x: float) -> void:
	var side := 0 if absf(x - home[0].x) < absf(x - home[1].x) else 1
	if absf(x - home[side].x) > 13:
		return
	_ping(side, true)
	reply.append(side)
	left = 8.0
	if reply.size() < REVERSED.size():
		return
	for i in REVERSED.size():
		if reply[i] != PATTERN[REVERSED[i]]:
			state = State.RETRY
			left = 0.85
			return
	_reward()

func _physics_process(dt: float) -> void:
	if not is_instance_valid(room.player) or room.exiting:
		return
	var hero = room.player
	var jumped: bool = hero.mimic_jump_seq != last_jump
	last_jump = hero.mimic_jump_seq
	var inside: bool = pocket.room_rect().has_point(hero.body_rect().get_center())
	if not inside:
		if state != State.AWAY:
			state = State.AWAY
			cue.stop()
			audio.set_listening(false)
			queue_redraw()
		# 只在暗龛下的细井给一次线索，不打扰回程主井。
		if not hint_played and absf(hero.position.x - pocket.room_rect().position.x) < 18 and hero.is_on_floor():
			hint_played = true
			_ping(1, true)
		return
	if state == State.AWAY:
		if not hero.is_on_floor():
			return
		if room.channels.has(CHANNEL):
			state = State.OPEN
		else:
			audio.set_listening(true, 0.18)
			_listen()
	for i in 2:
		tails[i] = maxf(0, tails[i] - dt)
	left -= dt
	match state:
		State.LISTEN:
			if left <= 0:
				note += 1
				if note < PATTERN.size():
					_ping(PATTERN[note], note in REVERSED)
					left += Pulse.BAR / 4.0
				else:
					state = State.ANSWER
					left = 8.0
		State.ANSWER:
			if jumped:
				_answer(hero.position.x)
			elif left <= 0:
				_listen()
		State.RETRY:
			if left <= 0:
				_listen()
	queue_redraw()

func _draw() -> void:
	if state == State.AWAY:
		return
	var center := ((home[0]+home[1])*0.5).round() - Vector2(0, 32)
	if state == State.OPEN:
		for i in 3:
			var x: float = pocket.room_rect().end.x - 20 + i*5
			for j in range(-3, 4):
				draw_rect(Rect2(x-absi(j), center.y+15+j, 2, 1), AQUA)
		return
	for i in REVERSED.size():
		var lit: bool = note >= REVERSED[i] if state == State.LISTEN else i < reply.size()
		var p := center + Vector2(i*7-11, -8)
		var color := PINK if state == State.RETRY else (AQUA if state == State.ANSWER else AMBER)
		draw_rect(Rect2(p,Vector2(5,5)), color, lit)
	for i in 2:
		var p := home[i] - Vector2(0, 15)
		if tails[i] > 0:
			var progress: float = tails[i] / 0.33
			var radius := 2 + roundi(10.0 * (progress if inward[i] else 1.0-progress))
			for k in 8:
				draw_rect(Rect2(p + Vector2.from_angle(TAU*k/8)*radius, Vector2(2,2)), AMBER)
		elif state == State.ANSWER:
			var y := roundf(3.0 * cos(left * 9.0)) - 8
			for k in range(-3,4):
				draw_rect(Rect2(p + Vector2(k,y+absi(k)),Vector2(1,2)),AQUA)
