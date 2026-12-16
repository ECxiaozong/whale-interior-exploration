extends Node2D
## 《退潮以后》三段原创间奏。四小节一面，站在唱片下跳起可落针到该段。
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const RATE := Pulse.MIX_RATE
const SIDE := Pulse.BAR * 4
const TINT := [Color("#ff8399"), Color("#ffd06c"), Color("#87faff")]
const INK := Color("#130f28")
# 贝斯根音、三至四声部电钢、主旋律（八分音符位置与 MIDI 音高）。
const BARS := [
	[38,[53,60,64],[[0,69],[3,72],[4,69],[6.5,65]]],
	[36,[52,58,62],[[1,67],[2.5,70],[3,72],[6,67]]],
	[34,[53,57,62],[[0,69],[3,72],[4,74],[5.5,77],[7,74]]],
	[33,[52,55,61],[[0,76],[2,73],[3,69],[6,67],[7,64]]],
	[38,[53,57,60,64],[[0,65],[1,69],[3,72],[5,76],[6,74]]],
	[31,[53,57,59,64],[[1,71],[2,69],[4,67],[7,62]]],
	[36,[52,55,59,62],[[0,64],[2,67],[3,71],[5,74],[6,76]]],
	[41,[52,57,60,67],[[0,79],[3,76],[4,72],[7,69]]],
	[34,[53,57,60,62],[[0,69],[3,72],[4,77],[6,81]]],
	[36,[55,60,62,64],[[0,79],[2,76],[5,74],[6,72]]],
	[38,[53,57,60,65],[[0,74],[2,77],[3,81],[4,84],[6,81]]],
	[41,[53,57,60,67],[[0,79],[2,77]]]
]
static var record: AudioStreamWAV
static var rendering := -1
var discs: Array[Rect2] = []
var stylus := AudioStreamPlayer.new()
var section := 0
var last_jump := 0
var cursor := 0.0
@onready var room = get_parent()
@onready var audio = get_node("/root/AudioManager")

# 在工作线程一次性合成，鼓、键盘和贝斯直接按采样点对齐，不依赖画面帧率。
static func _key(pitch: int, bass: bool) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(2 * roundi(RATE * (0.53 if bass else 2.0)))
	var hz := 440.0 * pow(2.0, (pitch - 69) / 12.0)
	for j in range(0, data.size(), 2):
		var t := j / (2.0 * RATE)
		var a := TAU * hz * t
		var tone: float
		if bass:
			tone = (sin(a) + 0.38 * sin(2*a) + 0.18 * sin(3*a)) * exp(-5*t)
		else:
			tone = (sin(a + 0.55 * exp(-6*t) * sin(2.01*a)) + 0.35 * sin(a*1.003) + 0.14 * sin(3.99*a)) * exp(-2*t)
		var env := minf(1.0, t * (430.0 if bass else 130.0)) * minf(1.0, (data.size()-j) / (RATE*0.2))
		data.encode_s16(j, roundi(tone * env * 18500))
	return data

static func _lay(track: PackedFloat32Array, slot: float, sample: PackedByteArray, level: float, length := 8.0) -> void:
	var start := roundi(slot * Pulse.STEP * RATE)
	var count := mini(sample.size() >> 1, roundi(length * Pulse.STEP * RATE))
	for i in mini(count, track.size()-start):
		track[start+i] += sample.decode_s16(i*2) * level * minf(1.0, (count-i)/420.0)

static func _press() -> void:
	var track := PackedFloat32Array()
	track.resize(roundi(3 * SIDE * RATE))
	var keys := {}
	var kick := Pulse.make_hit(2).data
	var hat := Pulse._percussion(false)
	var clap := Pulse._percussion(true)
	for bar in BARS.size():
		var root: int = BARS[bar][0]
		var chord: Array = BARS[bar][1]
		var lead: Array = BARS[bar][2]
		var start := 8 * bar
		var funk := bar < 4
		var sky := bar >= 8
		var swing := 0.0 if funk or sky else 0.13
		for note in [root,root+12,root+7]:
			if not keys.has(-note):
				keys[-note] = _key(note, true)
		for pitch in chord + lead.map(func(n): return n[1]):
			if not keys.has(pitch):
				keys[pitch] = _key(pitch, false)
		# 月步的切分短音 → 黑胶的后摆碎拍 → 夏空下慢慢散开的分解和弦。
		if not sky:
			for i in 8:
				_lay(track, start+i+swing*(i%2), hat, 0.22 if i%2 else 0.09)
			for i in [2,6]:
				_lay(track, start+i+0.018, clap, 0.35)
			for i in ([0,2,4,6,7.5] if funk else [0,3.13,4.5]):
				_lay(track, start+i, kick, 0.62)
			for n in ([[0,0],[1.5,12],[3,7],[4,0],[5.5,12],[7,7]] if funk else [[0,0],[3.13,7],[5.13,12],[6,0]]):
				_lay(track, start+n[0], keys[-root-n[1]], 0.52, 0.78 if funk else 1.5)
		else:
			_lay(track, start, keys[-root], 0.31)
		for i in chord.size():
			var key: PackedByteArray = keys[chord[i]]
			if sky:
				_lay(track, start+i*0.5, key, 0.20)
				if bar < 11:
					_lay(track, start+6-i*0.5, key, 0.13)
			else:
				for offset in ([1,3.5,5,6.5] if funk else [0,3.13,6]):
					_lay(track, start+offset+i*0.021, key, 0.146, 0.43 if funk else 2.5)
		for n in lead:
			var at: float = start+n[0]+swing*(int(n[0])%2)
			_lay(track, at, keys[n[1]], 0.32 if not sky else 0.43, 0.85 if funk else 6.0)
			_lay(track, at+1.5, keys[n[1]], 0.052 if not sky else 0.11)
	var data := PackedByteArray()
	data.resize(track.size()*2)
	for i in track.size():
		var fade := minf(1.0, (track.size()-i) / (RATE*0.6))
		data.encode_s16(i*2, roundi(31000 * tanh(track[i]/29000.0) * fade))
	var clip := AudioStreamWAV.new()
	clip.mix_rate = RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.data = data
	clip.loop_end = track.size()
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	record = clip

func _ready() -> void:
	discs.sort_custom(func(a,b): return a.position.x < b.position.x)
	z_index = 1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	stylus.bus = &"Score"
	stylus.volume_db = -5
	add_child(stylus)
	last_jump = room.player.mimic_jump_seq
	if rendering == -1 and record == null:
		rendering = WorkerThreadPool.add_task(_press)

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(room.player) or room.exiting:
		return
	audio.set_listening(true, 0.0)
	var hero = room.player
	if hero.mimic_jump_seq != last_jump:
		last_jump = hero.mimic_jump_seq
		for i in 3:
			if discs[i].grow(1).has_point(hero.body_rect().get_center()):
				section = i
				if stylus.stream != null:
					stylus.play(i * SIDE)
				room.pixel_burst(room, discs[i].get_center(), TINT[i], -30)
	if rendering != -1:
		if not WorkerThreadPool.is_task_completed(rendering):
			return
		WorkerThreadPool.wait_for_task_completion(rendering)
		rendering = -1
	if stylus.stream == null:
		stylus.stream = record
		stylus.play(section * SIDE)
	cursor = stylus.get_playback_position()
	section = clampi(floori(cursor / SIDE), 0, 2)
	queue_redraw()

# 帽檐、向日葵和羽毛是三张唱片的中心贴纸。
const LABELS := [
	["0000000000000","0000000000000","0001110111000","0001222221000","0012222222100","0012222222100","0013333333100","0122222222210","1222222222221","0111111111110","0000000000000"],
	["0000100010000","0010110110100","0011122211100","0001222221000","0112233322110","0012233322100","0112233322110","0001222221000","0011122211100","0010110110100","0000100010000"],
	["0000000011110","0000000111310","0000011113100","0000111131100","0000011311000","0001113100000","0011131110000","0011311000000","0013100000000","0030000000000","0300000000000"]
]

func _disc(c: Vector2, radius: int, color: Color) -> void:
	for y in range(-radius, radius+1):
		var x := floori(sqrt(radius*radius-y*y))
		draw_rect(Rect2(c.x-x,c.y+y,2*x+1,1),color)

func _draw() -> void:
	var pulse := exp(-6.0 * fposmod(cursor, Pulse.STEP*2))
	for i in 3:
		var active := section == i
		var c := discs[i].get_center()
		var floor_y := discs[i].end.y
		var tint: Color = TINT[i] if active else TINT[i].darkened(0.4)
		var radius := 19 if i != 1 else 25
		if active:
			radius += roundi(2*pulse)
		_disc(c, radius, tint)
		_disc(c, radius-1, INK)
		for r in range(radius-3, 9, -3):
			_disc(c, r, tint.darkened(0.76))
			_disc(c, r-1, INK)
		for k in 2:
			for j in range(10, radius-1):
				var angle := k * PI + 0.55 + (cursor * TAU / Pulse.BAR if active else 0.0)
				var glint := c + Vector2.from_angle(angle) * j
				draw_rect(Rect2(glint.round(), Vector2(2,2)), tint.darkened(0.36))
		_disc(c, 9, tint.darkened(0.2))
		var palette := [Color.TRANSPARENT, Color("#fff7cb"), INK, tint]
		if i == 1:
			palette = [Color.TRANSPARENT, Color("#ffdc58"), Color("#f58b2d"), INK]
		elif i == 2:
			palette[3] = Color("#3983b4")
		for y in LABELS[i].size():
			for x in 13:
				var v := int(LABELS[i][y][x])
				if v:
					draw_rect(Rect2(c+Vector2(x-6,y-5),Vector2.ONE),palette[v])
		for x in range(-6, 7):
			var h := 1
			if active:
				h += roundi((0.5 + pulse) * (3 + 2*sin(cursor*9 + x*1.3)))
			draw_rect(Rect2(c.x + 3*x, floor_y-4-h, 2, h), tint)
		for j in range(-3, 4):
			draw_rect(Rect2(c.x+j, floor_y-18+absi(j)+(4 if i != 1 else 0),1,2),tint)
