extends Node2D
## 心瓣歌者。胸口跟随《双生脉搏》的主、副搏，发声和张口共用同一声部。
const RATE := 22050
const BEAT := 60.0 / 96.0
# 与原声带 score.py 的第四轨同序。每格从低到高排列，双唱席隔拍应答。
const FORM := [0,1,2,3,0,4,1,5, 0,2,1,3,4,0,1,5, 1,3,0,2,4,1,3,5, 0,4,2,1,3,4,1,5]
const CHORDS := [[55,60,63],[56,60,63],[55,58,63],[53,58,62],[53,56,60],[55,59,62]]
const COLORS := [Color("#ff9877"), Color("#ffe597"), Color("#79eed9")]
const INK := Color("#340e30")
const BODY := [
	"020000000000020","032200000002230","002322111223200","000133333331000",
	"001332222233100","012233333332210","012333333333210","012333333333210",
	"001233333332100","000122222221000","001213333312100","012012222210210",
	"020001222100020","000000121000000","000000010000000"
]
static var notes := {}
var seats: Array[Vector2] = []
var parts: Array[AudioStreamPlayer] = []
var turned := false
var solo := false
var reaction := 0.0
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

static func singer(canvas: CanvasItem, center: Vector2, tint: Color, singing: bool, beat: float, back := false) -> void:
	var p := center.round() - Vector2(7, 7 + int(singing))
	var shades := [Color.TRANSPARENT, INK, tint.darkened(0.44), tint]
	for y in BODY.size():
		for x in 15:
			var v := int(BODY[y][x])
			if v:
				canvas.draw_rect(Rect2(p+Vector2(x,y), Vector2.ONE), shades[v])
	if back:
		for i in 3:
			canvas.draw_rect(Rect2(p+Vector2(4+i,5+i*2),Vector2(7-i*2,1)),tint.darkened(.27))
		return
	for side in [-1,1]:
		canvas.draw_rect(Rect2(p+Vector2(7+side*3,5), Vector2(1,2)), INK)
		if singing:
			canvas.draw_rect(Rect2(p+Vector2(7+side*8,3),Vector2(1,3)),Color("#fff4bf"))
	canvas.draw_rect(Rect2(p+Vector2(6,7), Vector2(3,3 if singing else 1)), INK)
	if singing:
		canvas.draw_rect(Rect2(p+Vector2(7,8),Vector2.ONE), Color("#fff6dc"))
	var bright := beat > 0.4
	canvas.draw_rect(Rect2(p+Vector2(6,11),Vector2(3,1)),Color.WHITE if bright else INK)
	canvas.draw_rect(Rect2(p+Vector2(7,10),Vector2(1,3)),Color.WHITE if bright else INK)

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
	if solo:
		for part in parts:
			if part.playing:
				part.stop()
		double_beat = 0
		queue_redraw()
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
		var pos := seats[i]
		var cheer := solo and reaction>0
		if cheer:
			pos.y -= roundf(5*sin(reaction*PI))
		if seats.size()==3 and i==2:
			if not solo:
				var pearl := pos+Vector2(10,-2-absf(sin(get_parent().elapsed*2.0))*8)
				draw_rect(Rect2(pearl.round()-Vector2(2,2),Vector2(4,4)),Color("#ffefaa"))
			pos.y += 2
		singer(self,pos,COLORS[i%3],parts[i].playing or cheer,double_beat,turned and i==2)
