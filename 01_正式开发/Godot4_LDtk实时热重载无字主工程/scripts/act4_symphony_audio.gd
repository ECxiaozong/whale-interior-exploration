extends RefCounted
## 断奏的鲸心交响。所有起音按原曲读头的绝对拍位取整，尾音环写回第一小节。
const MAIN_STEM_IDS := ["bass", "perc", "harp", "lead"]
const STEM_IDS := ["bass", "perc", "harp", "lead", "solo"]
const STEM_CHANNELS := {
	"bass": "perm_stem_bass", "perc": "perm_stem_perc",
	"harp": "perm_stem_harp", "lead": "perm_stem_lead",
	"solo": "perm_stem_solo",
}
const RATE := 22050
const BPM := 96.0
const BEAT := 60.0 / BPM
const BAR := 4.0 * BEAT
const LOOP_SECONDS := 20.0
const SAMPLES := int(RATE * LOOP_SECONDS)
const PEAKS := {"bass": 0.52, "perc": 0.62, "harp": 0.38, "lead": 0.28, "solo": 0.36}
# 原声第一句：Cm Ab Eb Bb | Cm Fm Ab G。根音、三音、五音。
const CHORDS := [
	[48, 51, 55], [44, 48, 51], [51, 55, 58], [46, 50, 53],
	[48, 51, 55], [41, 44, 48], [44, 48, 51], [43, 47, 50],
]
# [起拍, MIDI, 连奏时值（拍）, 力度]。问句末留气口，答句将高点推到小调下属和弦。
const THEME := [
	[0.5, 67, 0.85, 0.78], [1.5, 72, 1.35, 0.92], [3.0, 75, 1.50, 1.00],
	[4.75, 74, 0.55, 0.75], [5.5, 72, 1.75, 0.88],
	[8.0, 70, 1.35, 0.86], [9.5, 67, 1.90, 0.80],
	[12.0, 65, 1.35, 0.76], [13.5, 67, 1.45, 0.83],
	[16.0, 67, 0.85, 0.80], [17.0, 72, 1.20, 0.92], [18.5, 75, 1.20, 0.95],
	[20.0, 77, 0.85, 0.92], [21.0, 79, 1.30, 1.04], [22.5, 77, 1.20, 0.93],
	[24.0, 75, 1.55, 0.98], [25.75, 74, 0.55, 0.78], [26.5, 72, 1.20, 0.87],
	[28.0, 71, 1.45, 0.83], [29.5, 74, 2.20, 0.94],
]
# 《白雪终演》原创独奏：[起拍，起音，目标音，推弦拍数，时值，力度，是否拨弦]。
# 击弦、勾弦紧接上一音，保留同一根弦的相位和振幅。
const SOLO := [
	# Cm → Ab：缓推全音，揉弦后沿小三度下行。
	[0.0, 77, 79, 1.25, 2.5, 0.98, true],
	[2.5, 77, 77, 0, 0.25, 0.81, false], [2.75, 75, 75, 0, 0.5, 0.76, false],
	[3.25, 70, 72, 0.32, 1.75, 0.91, true],
	[5.0, 75, 75, 0, 0.5, 0.82, false], [5.5, 72, 72, 0, 0.75, 0.74, false],
	[6.5, 68, 68, 0, 0.94, 0.72, true],
	# Eb → Bb：低音答句，弱拍起跃。
	[8.0, 67, 67, 0, 0.75, 0.79, true], [8.75, 70, 70, 0, 0.5, 0.77, false],
	[9.25, 75, 75, 0, 1.5, 0.90, true], [10.75, 74, 74, 0, 0.25, 0.76, false],
	[11.0, 70, 70, 0, 0.65, 0.72, false],
	[12.0, 72, 74, 0.46, 1.88, 0.89, true],
	[14.0, 77, 77, 0, 0.75, 0.84, true], [14.75, 75, 75, 0, 0.5, 0.76, false],
	[15.25, 74, 74, 0, 0.5, 0.71, false],
	# Cm → Fm：重现开头的推弦，向上抵达高音 C 再回落。
	[16.0, 77, 79, 0.48, 1.25, 0.96, true], [17.25, 82, 84, 0.7, 2.5, 1.0, true],
	[20.0, 80, 80, 0, 1.25, 0.90, true], [21.25, 79, 79, 0, 0.25, 0.77, false],
	[21.5, 77, 77, 0, 1.25, 0.80, false], [23.0, 72, 72, 0, 0.65, 0.73, true],
	# Ab → G：末句落在导音，留给下一轮低音解决。
	[24.0, 75, 75, 0, 1.5, 0.87, true], [25.5, 77, 77, 0, 0.25, 0.80, false],
	[25.75, 75, 75, 0, 0.5, 0.75, false], [26.25, 70, 72, 0.34, 1.32, 0.85, true],
	[28.0, 71, 71, 0, 0.75, 0.78, true], [28.75, 74, 74, 0, 1.5, 0.83, false],
	[30.25, 72, 72, 0, 0.5, 0.75, false], [30.75, 71, 71, 0, 0.91, 0.72, false],
]
# 湿声比例与每次反射的反馈系数。
const HALL := {
	"bass": Vector2(0.10, 0.32), "perc": Vector2(0.14, 0.46),
	"harp": Vector2(0.34, 0.76), "lead": Vector2(0.34, 0.72),
	"solo": Vector2(0.36, 0.68),
}
static var _cache := {}

static func unlocked_stems(channels: Dictionary) -> Dictionary:
	var found := {}
	for key in channels:
		var channel := str(key).rsplit(":", true, 1)[-1]
		for id in STEM_IDS:
			if channel == STEM_CHANNELS[id]:
				found[id] = true
	return found

static func build_stem(id: String) -> AudioStreamWAV:
	return build_take(id, 1.0)

# 与心腔的 108/120 重奏版一样，先补偿音高，再由播放器恢复速度。
static func build_take(id: String, rate: float) -> AudioStreamWAV:
	var key := Vector2i(STEM_IDS.find(id), roundi(BPM * rate))
	if _cache.has(key):
		return _cache[key]
	var mix := PackedFloat32Array()
	mix.resize(SAMPLES)
	match id:
		"bass": _bass(mix, rate)
		"perc": _percussion(mix, rate)
		"harp": _harp(mix, rate)
		"lead": _lead(mix, rate)
		"solo": _solo(mix, rate)
		_: return null
	var hall: Vector2 = HALL[id]
	_apply_cathedral_reverb(mix, hall.x, hall.y)
	var wav := _pack(mix, PEAKS[id])
	_cache[key] = wav
	return wav

static func _apply_cathedral_reverb(mix: PackedFloat32Array, wet: float, decay: float) -> void:
	# 四个互质延时的并联反馈梳。提前读入上一圈尾声，直至反馈残差低于一个 PCM 量化级。
	var tail := PackedFloat32Array()
	tail.resize(SAMPLES)
	var damping := 1.0 - exp(-TAU * 2800.0 / RATE)
	var repeats := ceili(log(0.000001) / log(decay)) + 1
	for delay: int in [953, 1151, 1327, 1559]:
		var line := PackedFloat32Array()
		line.resize(delay)
		var low := 0.0
		var slot := 0
		for i in range(-delay * repeats, SAMPLES):
			var dry := mix[(i + SAMPLES - delay) % SAMPLES]
			low += damping * (dry + decay * line[slot] - low)
			line[slot] = low
			slot = (slot + 1) % delay
			if i >= 0:
				tail[i] += low
	# 四路非相干反射按均方根归一，避免长尾随反馈增益过度膨胀。
	var scale := 0.5 * wet * sqrt(1.0 - decay * decay)
	for i in SAMPLES:
		mix[i] = (1.0 - wet) * mix[i] + scale * tail[i]

static func _pack(mix: PackedFloat32Array, ceiling: float) -> AudioStreamWAV:
	# 尾音已叠入下一轮。仅在接缝两侧平滑补偿半个采样差，保留延音，不切成静音。
	var half_step := (mix[0] - mix[SAMPLES - 1]) * 0.5
	for i in 32:
		var correction := half_step * (1.0 - smoothstep(0.0, 32.0, i))
		mix[i] -= correction
		mix[SAMPLES - 1 - i] += correction
	mix[SAMPLES - 1] = mix[0]
	var peak := 0.000001
	for sample in mix:
		peak = maxf(peak, absf(sample))
	var gain := 32767.0 * ceiling / peak
	var pcm := PackedByteArray()
	pcm.resize(SAMPLES * 2)
	for i in SAMPLES:
		pcm.encode_s16(i * 2, roundi(mix[i] * gain))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = SAMPLES
	wav.data = pcm
	return wav

static func _omega(midi: int, rate: float) -> float:
	return TAU * 440.0 * pow(2.0, (midi - 69) / 12.0) / rate

static func _bass(mix: PackedFloat32Array, rate: float) -> void:
	# 十六分格、音程、时长、力度。反拍八度与五度交替，短降七音引向下一拍。
	var groove := [[0, 0, 0.49, 1.0], [3, 7, 0.13, 0.55], [6, 12, 0.23, 0.84],
		[8, 7, 0.21, 0.66], [10, 0, 0.36, 0.91], [13, 10, 0.13, 0.54], [14, 12, 0.21, 0.66]]
	for bar in 8:
		var root: int = CHORDS[bar][0] - 12
		for hit in groove:
			if hit[0] == 3 and bar % 2 == 0:
				continue
			var interval: int = hit[1]
			if hit[0] == 14 and bar % 2 == 1:
				interval = 7
			var start := roundi((bar * BAR + hit[0] * BEAT / 4.0) * RATE)
			var omega := _omega(root + interval, rate)
			var length: float = hit[2]
			var velocity: float = hit[3]
			for i in roundi(length * RATE):
				var t := float(i) / RATE
				var p := omega * t
				var snap := exp(-13.0 * t)
				var tone := sin(p) + (0.18 + 0.22 * snap) * sin(2.0 * p) + 0.16 * snap * sin(3.0 * p)
				var env := smoothstep(0.0, 0.004, t) * (1.0 - smoothstep(length - 0.045, length, t))
				mix[start + i] += velocity * tone * env * exp(-3.7 * t)
		for beat in [0.0, 2.5]:
			var start := roundi((bar * BAR + beat * BEAT) * RATE)
			for i in roundi(0.36 * RATE):
				var t := float(i) / RATE
				var p := TAU * (50.0 * t + 1.45 * (1.0 - exp(-44.0 * t))) / rate
				var env := smoothstep(0.0, 0.002, t) * (1.0 - smoothstep(0.29, 0.36, t))
				var punch := sin(TAU * (57.0*t + 0.77*(1.0-exp(-35.0*t))) / rate)
				var kick := 0.74 * sin(p) * exp(-11.0*t) + 0.38 * punch * exp(-20.0*t)
				mix[start + i] += kick * env
				if t < 0.003:
					mix[start + i] += 0.095 * sin(TAU*1200.0*t/rate) * sin(PI*t/0.003)

# 稀疏加法合成两片限带噪声。各次敲击从不同偏移取材，避免整段重复同一个瞬态。
static func _metal(low: float, high: float, rate: float) -> PackedFloat32Array:
	var noise := PackedFloat32Array()
	noise.resize(roundi(0.42 * RATE))
	for k in 56:
		var hz := lerpf(low, high, (k + 0.5 + 0.46 * sin(k * 73.1)) / 56.0)
		var step := TAU * hz / (RATE * rate)
		for i in noise.size():
			noise[i] += 0.18 * sin(step * i + k * k * 1.71)
	return noise

static func _percussion(mix: PackedFloat32Array, rate: float) -> void:
	var crack := _metal(1600.0, 3400.0, rate)
	var silk := _metal(3400.0, 4450.0, rate)
	var accents := [0.42, 0.16, 0.61, 0.22, 0.34, 0.0, 0.55, 0.20]
	for bar in 8:
		var lift := bar % 4 == 3
		for slot in 16:
			var at := bar * BAR + slot * BEAT / 4.0
			var offset := (bar * 241 + slot * 151) % 1800
			if slot == 4 or slot == 12:
				var start := roundi((at + 0.008 * rate) * RATE)
				for i in roundi(0.17 * RATE):
					var t := float(i) / RATE
					var p := TAU * t / rate
					var body := 0.90 * sin(205.0 * p) + 0.40 * sin(414.0 * p) + 0.10 * sin(850.0 * p)
					var clap := exp(-44.0 * t)
					for delay in [0.009, 0.018]:
						if t > delay:
							clap += 0.36 * smoothstep(delay, delay + 0.001, t) * exp(-72.0 * (t - delay))
					var env := smoothstep(0.0, 0.001, t) * (1.0 - smoothstep(0.13, 0.17, t))
					mix[start + i] += env * (body * exp(-28.0 * t) + 0.59 * crack[offset + i] * clap)
			if slot == 7 or (slot == 11 and bar % 2 == 1) or (lift and slot == 15):
				var start := roundi(at * RATE)
				var rim := slot == 7
				for i in roundi(0.13 * RATE):
					var t := float(i) / RATE
					var env := smoothstep(0.0, 0.002, t) * (1.0 - smoothstep(0.095, 0.13, t))
					if rim:
						var tap := sin(TAU*315.0*t/rate) + 0.55 * crack[offset+i]
						mix[start+i] += 0.19 * tap * env * exp(-63.0*t)
					else:
						var tom := sin(TAU*(93.0*t+0.84*(1.0-exp(-49.0*t)))/rate)
						mix[start+i] += 0.32 * tom * env * exp(-27.0*t)
			var open := lift and slot == 14
			var hat_start := roundi((at + (0.006 * rate if slot % 4 == 2 else 0.0)) * RATE)
			var velocity: float = accents[slot % 8] * (1.0 + 0.10 * sin(bar * 2.4 + slot))
			var length := 0.32 if open else 0.09
			for i in roundi(length * RATE):
				var t := float(i) / RATE
				var env := smoothstep(0.0, 0.0015, t) * (1.0 - smoothstep(length * 0.72, length, t))
				var hat := velocity * exp((-10.0 if open else -53.0) * t)
				if lift and slot >= 12:
					hat += 0.14 * smoothstep(0.0, 0.024, t) * exp(-23.0 * t)
				mix[(hat_start + i) % SAMPLES] += 0.54 * env * hat * silk[offset + i]

static func _harp(mix: PackedFloat32Array, rate: float) -> void:
	var ripple := [0, 1, 2, 3, 4, 3, 2, 1]
	for bar in 8:
		var chord: Array = CHORDS[bar]
		for step in 8:
			var degree: int = ripple[step]
			var midi: int = chord[degree % 3] + (24 if degree >= 3 else 12)
			var start := roundi((bar * BAR + step * BEAT / 2.0) * RATE)
			var omega := _omega(midi, rate)
			var velocity := 0.75 + 0.13 * cos(step * PI / 2.0)
			for i in roundi(0.85 * RATE):
				var t := float(i) / RATE
				var p := omega * t
				# 三角波只保留前几个奇次泛音，亮部比琴弦更快衰减。
				var triangle := sin(p) - sin(3.0 * p) / 9.0 + sin(5.0 * p) / 25.0
				var shimmer := 0.24 * sin(2.002 * p) + 0.13 * sin(3.004 * p)
				var tone := 0.69 * sin(p) + 0.31 * triangle + shimmer * exp(-7.0 * t)
				var env := smoothstep(0.0, 0.005, t) * (1.0 - smoothstep(0.65, 0.85, t))
				mix[(start + i) % SAMPLES] += velocity * tone * env * exp(-4.6 * t)
		# 近同度双音与呼吸式泛音渐开；旧和弦越过小节线，给新和弦让位。
		for note in chord:
			var omega := _omega(note + 12, rate)
			var start := roundi(bar * BAR * RATE)
			for i in roundi((BAR + 0.45) * RATE):
				var t := float(i) / RATE
				var p := omega * t
				var breath := sin(PI * t / (BAR + 0.45))
				var tone := sin(p) + 0.67 * sin(1.0021 * p) + 0.29 * breath * sin(2.0 * p)
				var env := smoothstep(0.0, 0.53, t) * (1.0 - smoothstep(BAR - 0.19, BAR + 0.45, t))
				mix[(start + i) % SAMPLES] += 0.105 * tone * env * (0.68 + 0.32 * breath)

static func _principal(p: float) -> float:
	return sin(p) + 0.23 * sin(2*p) + 0.105 * sin(3*p) + 0.045 * sin(4*p)

static func _lead(mix: PackedFloat32Array, rate: float) -> void:
	var wind := _metal(380.0, 2350.0, rate)
	for note in THEME:
		var start := roundi(note[0] * BEAT * RATE)
		var omega := _omega(note[1], rate)
		var length: float = note[2] * BEAT
		var velocity: float = note[3]
		for i in roundi((length + 0.27) * RATE):
			var t := float(i) / RATE
			var p := omega * t
			# 16 尺低管稍慢起振，8 尺主音管微失谐合奏，4 尺只提亮顶端。
			var sub := (sin(0.5*p) + 0.16*sin(p)) * smoothstep(0.0, 0.085, t)
			var principal := _principal(p) + 0.48 * _principal(1.0022*p)
			var octave := sin(2*p) + 0.09*sin(4*p)
			var organ := 0.44 * sub + (principal + 0.24 * octave) * smoothstep(0.0, 0.048, t)
			if t < 0.024:
				var puff := smoothstep(0.0, 0.002, t) * (1.0 - smoothstep(0.016, 0.024, t))
				organ += 0.085 * wind[start % 7000 + i] * puff * exp(-95.0 * t)
			var release := 1.0 - smoothstep(length - 0.065, length + 0.27, t)
			mix[(start + i) % SAMPLES] += velocity * organ * release

static func _solo(mix: PackedFloat32Array, rate: float) -> void:
	var oversampled := PackedFloat32Array()
	oversampled.resize(SAMPLES * 2)
	var pick := _metal(1250.0, 4900.0, rate * 2.0)
	var phase := 0.0
	var last_step := 0.0
	var last_level := 0.0
	for n in SOLO.size():
		var note: Array = SOLO[n]
		# 直接量化拍点，连奏交界既不重叠也不漏采样。
		var start := roundi(note[0] * BEAT * RATE * 2)
		var end := roundi((note[0] + note[4]) * BEAT * RATE * 2)
		var step := _omega(note[1], rate) / (2 * RATE)
		var interval: float = note[2] - note[1]
		var bend: float = note[3] * BEAT
		var length: float = note[4] * BEAT
		var velocity: float = note[5]
		var picked: bool = note[6]
		var sustain: bool = n+1 < SOLO.size() and not SOLO[n+1][6]
		var from_step := last_step
		var from_level := last_level
		if picked:
			phase = 0.0
		for i in range(end - start):
			var t := float(i) / (2 * RATE)
			var pitch := interval * smoothstep(0.0, bend, t) if bend > 0.0 else 0.0
			var vib := smoothstep(0.05, 0.32, (t-bend)/rate)
			pitch += 0.14 * vib * sin(TAU * 4.9 * (t-bend) / rate)
			last_step = step * pow(2.0, pitch / 12.0)
			last_level = velocity * exp(-0.38 * t)
			if picked:
				last_level *= smoothstep(0.0, 0.0015, t)
			else:
				var glide := smoothstep(0.0, 0.018, t)
				last_step = lerpf(from_step, last_step, glide)
				last_level = lerpf(from_level, last_level, glide)
			if not sustain:
				last_level *= 1.0 - smoothstep(length - 0.075, length, t)
			phase += last_step
			var raw := sin(phase) + 0.32*sin(2*phase) + 0.16*sin(3*phase)
			if picked and t < 0.008:
				var scratch := 0.37 * pick[start % 7000 + i] + 0.29*sin(5*phase) + 0.16*sin(7*phase)
				raw += scratch * sin(PI * t / 0.008)
			raw *= last_level
			oversampled[start + i] = tanh(2.55 * raw + 0.14 * raw * raw)
	_cabinet(oversampled, rate)
	# 滤除直流偏置，延续上一圈的低频状态。
	var dc := 0.0
	var follow := 1.0 - exp(-TAU * 40.0 / (RATE * rate))
	for i in range(-2048, SAMPLES):
		var sample := oversampled[2 * i]
		dc += follow * (sample - dc)
		if i >= 0:
			oversampled[2 * i] = sample - dc
	# 只取干声作两次早期反射，三点平滑令回声比拨片更暗。
	var first := roundi(0.75 * BEAT * RATE)
	var second := roundi(1.5 * BEAT * RATE)
	for i in SAMPLES:
		var dry := oversampled[2 * i]
		var echo := 0.5 * dry + 0.25 * (oversampled[2 * i - 2] + oversampled[2 * ((i + 1) % SAMPLES)])
		mix[i] += dry
		mix[(i + first) % SAMPLES] += 0.15 * echo
		mix[(i + second) % SAMPLES] += 0.055 * echo

	_encore_pulse(mix, rate)

static func _encore_pulse(mix: PackedFloat32Array, rate: float) -> void:
	# 闷音根弦与落地嗵鼓共用八分拍，反拍轻击，让出旋律空间。
	for slot in 64:
		var start := roundi(slot * BEAT * 0.5 * RATE)
		var omega := _omega(CHORDS[slot >> 3][0] - 12, rate)
		var accent := 1.0 if slot % 2 == 0 else 0.68
		for i in roundi(0.26 * RATE):
			var t := float(i) / RATE
			var env := smoothstep(0.0, 0.003, t) * (1.0 - smoothstep(0.20, 0.26, t))
			var mute := (sin(omega*t) + 0.36*sin(2*omega*t)) * exp(-13.0*t)
			var tom := sin(TAU * (87.0*t + 0.82*(1.0-exp(-42.0*t))) / rate) * exp(-16.0*t)
			mix[start+i] += 0.22 * accent * env * (mute + 0.68*tom)

static func _cabinet(samples: PackedFloat32Array, rate: float) -> void:
	# 二阶带通并联干声，1.2 kHz 处提升约 3.5 dB，再以二阶巴特沃斯模拟扬声器高频滚降。
	var mid := tan(PI * 1200.0 / (2 * RATE * rate))
	var width := mid / 1.15
	var inv := 1.0 / (1.0 + width + mid*mid)
	var m0 := width * inv
	var m1 := 2.0 * (mid*mid - 1.0) * inv
	var m2 := (1.0 - width + mid*mid) * inv
	var band1 := 0.0
	var band2 := 0.0
	var k := tan(PI * 3600.0 / (2 * RATE * rate))
	var q := sqrt(0.5)
	var norm := 1.0 / (1.0 + k / q + k * k)
	var b := k * k * norm
	var a1 := 2.0 * (k * k - 1.0) * norm
	var a2 := (1.0 - k / q + k * k) * norm
	var z1 := 0.0
	var z2 := 0.0
	# 先读上一轮结尾，跨循环延续滤波器状态。
	for i in range(-384, samples.size()):
		var dry := samples[i]
		var body := m0 * dry + band1
		band1 = band2 - m1 * body
		band2 = -m0 * dry - m2 * body
		var x := b * (dry + 0.50 * body)
		var y := x + z1
		z1 = 2.0 * x - a1 * y + z2
		z2 = x - a2 * y
		if i >= 0:
			samples[i] = y
