extends RefCounted
## 四个乐师各有一副器身。司祭把骨槌、钟舌和体心编进同一套鼓组。
## 所有起音从第一个采样开始，谱面变速不改变乐器的音高和衰减时间。
const RATE := 22050
const COLORS := {
	"call":["felt","felt","felt"],
	"echo":["bell","bell","bell"],
	"rest":["wood","wood","wood"],
	"trio":["skin","skin","heart"],
	"boss":["wood","bell","heart"]
}
const TUNING := {
	"felt":[261.626,392.0,196.0],
	"bell":[523.251,784.0,392.0],
	"wood":[523.251,784.0,392.0],
	"skin":[261.626,392.0,196.0],
	"heart":[98.0,146.832,98.0]
}
const LENGTH := {"felt":0.42,"bell":0.36,"wood":0.115,"skin":0.19,"heart":0.23}
static var samples := {}

const STICK_HZ := [1174.66, 1174.66, 1174.66, 1568.00]
const STICK_SECONDS := [0.055, 0.045, 0.055, 0.075]

enum Drum { KICK, SNARE, HAT, STICK, OPEN_HAT }

# 鼓组跟随乐句变速。音高与包络都按实听秒数计算，整组短于一格，尾音不会越过静拍线。
static func percussion(kind: Drum, rate := 1.0, count := 0) -> AudioStreamWAV:
	var key := Vector3i(16 + kind, count, roundi(rate * 96))
	if samples.has(key):
		return samples[key]
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var duration: float = [0.205, 0.115, 0.075, STICK_SECONDS[count], 0.175][kind]
	var sample_rate := RATE * rate
	var n := roundi(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(2 * n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 417 + kind
	var previous := 0.0
	var phase := 0.0
	# 双线性变换前预畸变两个截止频率，保留军鼓响弦的 2.8–4.8 kHz 短促脆响。
	var lo := tan(PI * 2800.0 / sample_rate)
	var hi := tan(PI * 4800.0 / sample_rate)
	var bp_norm := 1.0 / (1.0 + hi - lo + lo*hi)
	var bp_b := (hi - lo)*bp_norm
	var bp_a1 := 2.0*(lo*hi - 1.0)*bp_norm
	var bp_a2 := (1.0 - hi + lo + lo*hi)*bp_norm
	# 镲片在饱和后再低通，截止频率跟随实际播放倍率。
	var cutoff := tan(PI * 7200.0 / sample_rate)
	var norm := 1.0 / (1.0 + sqrt(2.0)*cutoff + cutoff*cutoff)
	var b0 := cutoff*cutoff*norm
	var a1 := 2.0*(cutoff*cutoff-1.0)*norm
	var a2 := (1.0-sqrt(2.0)*cutoff+cutoff*cutoff)*norm
	var z1 := 0.0
	var z2 := 0.0
	for i in n:
		var t := float(i + 1) / sample_rate
		var a := TAU * t
		var noise := rng.randf_range(-1.0, 1.0)
		var high := noise - previous
		var v := 0.0
		match kind:
			Drum.KICK:
				# 先落到 92 Hz，鼓身在 80–92 Hz 停留约 50 ms，尾部稳在 50 Hz。
				var hz := 145.0 - 53.0*smoothstep(0.0,0.010,t)
				hz -= 12.0*smoothstep(0.010,0.060,t) + 30.0*smoothstep(0.060,0.108,t)
				phase += TAU * hz / sample_rate
				v = (1.52*sin(phase) + 0.18*sin(phase*2.0)) * exp(-14.0*t)
				v += (0.20*high + 0.36*sin(a*1250.0)) * exp(-290.0*t)
			Drum.SNARE:
				v = (1.04*sin(a*196.0) + 0.52*sin(a*311.127)) * exp(-39.0*t)
				v += 0.42*high*exp(-64.0*t)
				if t < 0.018:
					var crack := bp_b*noise + z1
					z1 = -bp_a1*crack + z2
					z2 = -bp_b*noise - bp_a2*crack
					var clap := exp(-78.0*t) + 0.55*exp(-290.0*absf(t-0.008))
					v += 3.2*crack*clap*(1.0-smoothstep(0.014,0.018,t))
			Drum.HAT, Drum.OPEN_HAT:
				var decay := 23.0 if kind == Drum.OPEN_HAT else 61.0
				v = (1.2*high + 0.10*sin(a*7480.0)) * exp(-decay*t)
			Drum.STICK:
				phase = a * STICK_HZ[count]
				v = (sin(phase) + 0.24*sin(phase*2.0))*exp(-52.0*t) + 0.65*high*exp(-240.0*t)
		previous = noise
		var value := tanh(v)
		if kind == Drum.HAT or kind == Drum.OPEN_HAT:
			var filtered := b0*value + z1
			z1 = 2.0*b0*value - a1*filtered + z2
			z2 = b0*value - a2*filtered
			value = filtered
		var env := minf(1.0, t*4000.0) * (1.0-smoothstep(0.8, 1.0, t/duration))
		data.encode_s16(2*i, roundi(27000 * env * value))
	clip.data = data
	samples[key] = clip
	return clip

# 同心圆逐行填两段实像素，给鼓面和骨钟共用。
static func ring(canvas: CanvasItem, center: Vector2, radius: int, width: int, tint: Color) -> void:
	center = center.round()
	var inner := maxi(0, radius - width)
	for y in range(-radius, radius + 1):
		var outer_x := roundi(sqrt(radius*radius - y*y))
		var inner_x := roundi(sqrt(maxi(0, inner*inner - y*y)))
		if inner_x == 0:
			canvas.draw_rect(Rect2(center + Vector2(-outer_x,y),Vector2(2*outer_x+1,1)),tint)
		else:
			var span := Vector2(outer_x-inner_x,1)
			canvas.draw_rect(Rect2(center + Vector2(-outer_x,y),span),tint)
			canvas.draw_rect(Rect2(center + Vector2(inner_x+1,y),span),tint)

static func note(score: String, index: int, rate := 1.0) -> AudioStreamWAV:
	var kind: String = COLORS[score][index]
	var key := Vector3i(TUNING.keys().find(kind),index,roundi(rate*96))
	if samples.has(key):
		return samples[key]
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var sample_rate := RATE * rate
	var n := roundi(sample_rate * LENGTH[kind])
	var data := PackedByteArray()
	data.resize(n*2)
	var f: float = TUNING[kind][index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 434+index
	var prev := 0.0
	for i in n:
		var t := float(i+1)/sample_rate
		var a := t*TAU*f
		var noise := rng.randf_range(-1.0,1.0)
		var knock := (noise-prev)*exp(-340*t)
		prev = noise
		var v := 0.0
		match kind:
			"felt":
				var pair := (sin(a)+sin(a*1.003))*0.5
				var body := sin(a*0.5)*exp(-15*t)+0.55*sin(a*1.5)*exp(-22*t)
				v = pair*exp(-7.2*t)+0.26*sin(a*2.002)*exp(-14*t)+0.28*body
				v += 0.08*knock+0.17*sin(a*3.008)*exp(-55*t)
			"bell":
				var shimmer := 0.64*sin(a)+0.45*sin(a*1.005)
				v = shimmer*exp(-8*t)+0.29*sin(a*2.71)*exp(-19*t)
				v += 0.13*sin(a*4.16)*exp(-37*t)+0.07*sin(a*5.43)*exp(-62*t)
			"wood":
				var box := TAU*t
				v = sin(a)*exp(-36*t)+0.39*sin(a*3.93)*exp(-76*t)+0.30*knock
				v += 0.50*sin(207.652*box)*exp(-35*t)+0.33*sin(349.228*box)*exp(-54*t)
			"skin","heart":
				var deep := kind == "heart"
				var bend := 1.0-exp(-t*(85 if deep else 150))
				var phi := a+(9.0 if deep else 4.0)*bend
				# 胸腔由 98 Hz 下滑至 52 Hz，瓣膜回弹比鼓皮略迟。
				var sub := TAU*(52*t+46*(1.0-exp(-32*t))/32)
				var valve := sin(2.07*phi+0.6*sin(phi))*exp(-72*t)+0.4*knock
				v = 0.81*sin(phi)*exp(-t*(18 if deep else 23))
				v += (0.88 if deep else 0.44)*sin(sub)*exp(-t*(13 if deep else 22))
				v += 0.38*valve+0.18*sin(3.06*phi)*exp(-66*t)
				# 体心的短亮音按实听秒数计，司祭加速也保留完整的 80 ms。
				if (deep or index == 2) and t < 0.080:
					var ping := sin(TAU*1046.5*t) + 0.44*sin(TAU*1568.0*t)
					var envelope := minf(1.0, t/0.0015)*exp(-t/0.045)
					v += 0.50*ping*envelope*(1.0-smoothstep(0.068,0.080,t))
		var attack := 540.0 if kind == "felt" else 1650.0
		var env := minf(1,t*attack)*(1.0-smoothstep(0.76,1.0,float(i)/n))
		var gain := 0.68 if kind in ["bell","felt"] else 1.20
		data.encode_s16(i*2,roundi(26500*env*tanh(v*gain)))
	clip.data = data
	samples[key] = clip
	return clip

static func overtone_ping(score: String, index: int, rate := 1.0) -> AudioStreamWAV:
	var kind: String = COLORS[score][index]
	var key := Vector3i(-1-TUNING.keys().find(kind),index,roundi(rate*96))
	if samples.has(key):
		return samples[key]
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var n := roundi(RATE*0.15)
	var data := PackedByteArray()
	data.resize(n*2)
	var f: float = 2.0*TUNING[kind][index]/rate
	for i in n:
		var t := float(i+1)/RATE
		var a := TAU*f*t
		var tone := sin(a)+0.36*sin(2.003*a)+0.19*sin(3.01*a)*exp(-28*t)
		var env := minf(1.0,t*1200)*exp(-25*t)*(1.0-smoothstep(0.11,0.15,t))
		data.encode_s16(2*i,roundi(15500*env*tone))
	clip.data = data
	samples[key] = clip
	return clip

# 反馈声独立于谱面变速。错侧直接复用干木腔，早晚用相反的短滑音。
static func feedback(kind: String) -> AudioStreamWAV:
	if kind == "wrong_side":
		return note("rest", 2)
	if samples.has(kind):
		return samples[kind]
	var chime := kind in ["clear", "shimmer"]
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var duration := 0.82 if chime else 0.14
	var air := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 640
	if kind == "breath":
		duration = 0.48
	var n := roundi(RATE*duration)
	var data := PackedByteArray()
	data.resize(n*2)
	for i in n:
		var t := float(i)/RATE
		var v := 0.0
		if chime:
			for k in 3:
				var local := t - 0.035*k
				if local < 0:
					continue
				var a: float = TAU * [523.251,622.254,784.0][k] * local
				var env := minf(1.0,local/0.004)*exp(-5.6*local)
				if kind == "shimmer":
					env = smoothstep(0.0,0.16,local)*exp(-3.8*local)
				v += 0.38*env*(sin(a)+0.24*sin(2.002*a)*exp(-9.0*local))
		elif kind == "breath":
			air += 0.42*(rng.randf_range(-1.0,1.0)-air)
			v = 0.56*sin(TAU*1174.66*t)*exp(-64*t)
			v += 0.64*air*smoothstep(0.0,0.30,t)
		else:
			var rising := kind == "early"
			var start := 196.0 if rising else 392.0
			var bend := (196.0 if rising else -196.0)*(t-(1.0-exp(-40.0*t))/40.0)
			var phase := TAU*(start*t+bend)
			v = 1.55*(sin(phase)+0.18*sin(phase*2.0))*exp(-33.0*t)*minf(t*950.0,1.0)
		data.encode_s16(2*i,roundi(26000*tanh(v)*(1.0-smoothstep(0.80,1.0,t/duration))))
	clip.data = data
	samples[kind] = clip
	return clip
