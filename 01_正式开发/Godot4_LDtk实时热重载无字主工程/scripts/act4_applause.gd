extends Node2D
## 在三心祭室原来的两席合掌。动画与掌声共用八分音符间距。
const Choir := preload("res://scripts/act4_choir.gd")
const RATE := 22050
const DURATION := 2.0
const CLAPS := 6
const GOLD := Color("#ffe39b")
const COOL := Color("#7bffe5")
const INK := Color("#441337")
var step: float
var elapsed := 0.0
var voice := AudioStreamPlayer.new()

static func accepts(fields: Dictionary) -> bool:
	return fields.score == "trio" and fields.channel == "perm_trio"

func _init(interval: float) -> void:
	step = interval
	use_parent_material = true
	voice.bus = &"Feedback"
	voice.stream = _make_claps()
	add_child(voice)
	stop()

func celebrate() -> void:
	elapsed = 0.0
	show()
	queue_redraw()
	set_physics_process(true)
	voice.play()

func stop() -> void:
	hide()
	set_physics_process(false)
	voice.stop()

func _physics_process(dt: float) -> void:
	elapsed += dt
	if elapsed >= DURATION:
		stop()
	else:
		queue_redraw()

func _draw() -> void:
	var beat := clampi(roundi(elapsed / step), 1, CLAPS)
	var offset := elapsed - beat * step
	var closed := absf(offset) < 0.046
	var spread := roundi(6 * smoothstep(0.035, 0.125, absf(offset)))
	for seat in [-1, 1]:
		var p := Vector2(22 * seat, -int(closed))
		Choir.singer(self, p, COOL, false, 0.0)
		for side in [-1, 1]:
			# 弯起的眼睛和两片合拢的鳍。
			draw_rect(Rect2(p + Vector2(side*3-1,-2), Vector2(3,2)), COOL)
			draw_rect(Rect2(p + Vector2(side*3-1,-2), Vector2(3,1)), INK)
			draw_rect(Rect2(p + Vector2(side*4,-1), Vector2.ONE), INK)
			var palm := p + Vector2(side * (2+spread), 4 + int(not closed))
			draw_rect(Rect2(palm - Vector2(2,3), Vector2(5,7)), INK)
			draw_rect(Rect2(palm - Vector2(1,2), Vector2(3,5)), GOLD)
			draw_rect(Rect2(palm - Vector2(side,2), Vector2(1,3)), Color.WHITE)
			if offset >= 0 and offset < 0.10:
				var ray := p + Vector2(side*8, -6-floorf(offset*40))
				for i in 3:
					draw_rect(Rect2(ray+Vector2(side*i,-i), Vector2.ONE), GOLD)

func _make_claps() -> AudioStreamWAV:
	# 两席略错开几毫秒。每一掌包含指尖、掌心和很短的洞腔反射。
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	var samples := PackedFloat32Array()
	samples.resize(roundi(DURATION * RATE))
	for i in CLAPS:
		for seat in 2:
			var start := roundi(((i+1)*step + seat*rng.randf_range(0.009,0.021))*RATE)
			var pitch := rng.randf_range(830.0,1090.0) + seat*260.0
			var gain := rng.randf_range(0.72,0.94)
			var low := 0.0
			var high := 0.0
			for j in mini(roundi(RATE * 0.18), samples.size()-start-1040):
				var t := float(j) / RATE
				var noise := rng.randf_range(-1.0,1.0)
				high += 0.81 * (noise-high)
				low += 0.19 * (high-low)
				var env := exp(-t*95) + 0.64*exp(-absf(t-0.006)*270) + 0.25*exp(-t*27)
				var hit := gain*((high-low)*env + 0.16*sin(TAU*pitch*t)*exp(-t*158))
				samples[start+j] += hit
				samples[start+j+1040] += hit*0.17
	var data := PackedByteArray()
	data.resize(samples.size()*2)
	for i in samples.size():
		data.encode_s16(i*2, roundi(clampf(samples[i], -1, 1)*26000))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = data
	return wav
