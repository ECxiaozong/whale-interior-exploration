extends Node2D
## 心瓣歌者。珠光跟随《双生脉搏》的主、副搏，发声时展开声弧。
const RATE := 22050
const BEAT := 60.0 / 96.0
# 与原声带 score.py 的第四轨同序。每格从低到高排列，双唱席隔拍应答。
const FORM := [0,1,2,3,0,4,1,5, 0,2,1,3,4,0,1,5, 1,3,0,2,4,1,3,5, 0,4,2,1,3,4,1,5]
const CHORDS := [[55,60,63],[56,60,63],[55,58,63],[53,58,62],[53,56,60],[55,59,62]]
const COLORS := [Color("#ff9877"), Color("#ffe597"), Color("#79eed9")]
const INK := Color("#0d1429")
const MANTLE := {
	"#": INK, ":": Color("#1e2d4f"), "+": Color("#3a5582"),
	"*": Color("#9ab8d8"), "~": Color("#090e1c")
}
const BODY := [
	".......###.......",
	"......#*+:#......",
	".....#**++:#.....",
	"....#*+:::+:#....",
	"...#*+:***:+:#...",
	"...#+:*~~~*:+#...",
	"..#*:*~~~~~*:+#..",
	"..#+:+~~~~~+::#..",
	"..#+:~~~~~~~::#..",
	"..#::~~~~~~~::#..",
	"..#+:~~~~~~~:+#..",
	".#*++:~~~~~:+++#.",
	".#+:++:~~~:++::#.",
	"#*:+:*++:++*:+::#",
	"#+:+::+***+::+::#",
	"#:+:#:+:*:+:#:+:#",
	".#+:#:+:::+:#:+#.",
	".#:#.+:+:+:+.#:#.",
	".##..#:*:+:#..##.",
	".....#+:#:+#.....",
	"......#...#......"
]
static var notes := {}
var seats: Array[Vector2] = []
var parts: Array[AudioStreamPlayer] = []
var last := -1
var double_beat := 0.0
@onready var audio = get_node("/root/AudioManager")

# 无人声采样。两个轻微失谐的音源，加圆唇元音的低次泛音与缓慢颤音。
static func vowel(midi: int, short := false, playback_rate := 1.0) -> AudioStreamWAV:
	var key := Vector2i(-midi if short else midi, roundi(playback_rate*96))
	if notes.has(key):
		return notes[key]
	var hz := 440.0 * pow(2.0, (midi-69)/12.0) / playback_rate
	var length := 0.24 if short else 1.04
	var samples := PackedByteArray()
	samples.resize(roundi(RATE*length)*2)
	for i in range(0, samples.size(), 2):
		var t := i / (2.0*RATE)
		var a := TAU*hz*t + 0.13*sin(TAU*4.8*t)
		var b := a*1.0017 + 0.06*sin(TAU*5.3*t)
		var tone := sin(a) + 0.57*sin(b) + 0.37*sin(2*a) + 0.16*sin(3*b) + 0.06*sin(4*a)
		var u := t/length
		var env := smoothstep(0.0,0.105,u) * (1.0-smoothstep(0.30,1.0,u))
		samples.encode_s16(i,roundi(tone*env*13000))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = samples
	notes[key] = wav
	return wav

static func singer(canvas: CanvasItem, center: Vector2, tint: Color, singing: bool, beat: float) -> void:
	var pulse := clampf(beat, 0.0, 1.0)
	var p := center.round() - Vector2(0, roundi(pulse))
	var pearl := tint.lerp(Color("#ded8df"), 0.30)
	var shine := pearl.lerp(Color("#fff9df"), 0.52 + pulse*0.45)
	# 月白镶边只染上少许珠光。下摆在上浮时向两侧展开。
	for y in BODY.size():
		var row: String = BODY[y]
		var x := 0
		while x < row.length():
			var start := x
			var thread: String = row[x]
			x += 1
			while x < row.length() and row[x] == thread:
				x += 1
			if thread == ".":
				continue
			var color: Color = MANTLE[thread]
			if thread == "*":
				color = color.lerp(pearl, 0.18 + pulse*0.32)
			var drift := signi(start-8) if y >= 18 and pulse > 0.48 else 0
			canvas.draw_rect(Rect2(p+Vector2(start-8+drift,y-10),Vector2(x-start,1)),color)
	# 兜帽下的悬珠，发声时上下两端拉长，切面仍朝向左上。
	var core := p + Vector2.UP
	var height := 3 + roundi(pulse) if singing else 2
	var radius := 3 if singing else 2
	for y in range(-height,height+1):
		var w := roundi(radius*(1.0-absf(y)/height))
		canvas.draw_rect(Rect2(core+Vector2(-w,y),Vector2(w*2+1,1)),pearl.darkened(0.40))
		canvas.draw_rect(Rect2(core+Vector2(-w,y),Vector2(w+1,1)),shine if y <= 0 else pearl)
		if w > 0:
			canvas.draw_rect(Rect2(core+Vector2(0,y),Vector2(w,1)),pearl if y < 0 else shine)
	canvas.draw_rect(Rect2(core-Vector2.ONE,Vector2.ONE),Color.WHITE)
	canvas.draw_rect(Rect2(p+Vector2(-1,4),Vector2(3,1)),pearl)
	canvas.draw_rect(Rect2(p+Vector2(0,4),Vector2(1,2)),shine)
	if singing:
		for side in [-1,1]:
			for y in range(-5,6):
				var arc := 10 + roundi(2*pulse) - roundi(y*y*0.12)
				var light := Color("#94e9de").lerp(Color("#ffe398"),absf(y)*0.20)
				canvas.draw_rect(Rect2(core+Vector2(side*arc,y),Vector2.ONE),light)
				if absi(y) < 3:
					canvas.draw_rect(Rect2(core+Vector2(side*(arc+2),y),Vector2.ONE),Color(shine,0.35+0.5*pulse))

func _ready() -> void:
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	z_index = 1
	seats.sort_custom(func(a,b): return a.x < b.x)
	for i in seats.size():
		var part := AudioStreamPlayer.new()
		part.bus = &"Score"
		add_child(part)
		parts.append(part)

func _physics_process(_dt: float) -> void:
	var room = get_parent()
	if room.exiting or not is_instance_valid(room.player):
		return
	var now: float = audio.beat_clock()
	if now < 0 or DisplayServer.get_name() == "headless":
		now = room.elapsed
	var beats := now/BEAT
	var beat := floori(beats)
	var phase := beats-beat
	double_beat = maxf(exp(-10*phase), 0.75*exp(-12*fposmod(phase-0.26,1.0)))
	for i in parts.size():
		var dist := seats[i].distance_to(room.player.position)
		parts[i].volume_db = -14.0 - clampf((dist-48)/14.0,0,22)
		var onset := i if parts.size() != 2 else i*2
		var period := 8 if parts.size() == 3 else 4
		if beat != last and phase < 0.12 and beat % period == onset:
			var chord: Array = CHORDS[FORM[(beat >> 2) % FORM.size()]]
			parts[i].stream = vowel(chord[i%3])
			parts[i].play()
			if parts.size() == 3 and i == 2:
				# 第三声进入时，低声部与中声部同唱最后一个和弦。
				for j in 2:
					parts[j].stream = vowel(chord[j])
					parts[j].play()
	last = beat
	queue_redraw()

func _draw() -> void:
	for i in seats.size():
		singer(self,seats[i],COLORS[i%3],parts[i].playing,double_beat)
