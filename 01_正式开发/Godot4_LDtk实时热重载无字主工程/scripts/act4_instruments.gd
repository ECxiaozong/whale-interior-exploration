extends RefCounted
## 四个乐师各有一副器身。司祭把骨槌、钟舌和体心编进同一套鼓组。
## 所有起音从第一个采样开始，播放速度仅改变时值，不升调。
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

static func note(score: String, index: int, rate := 1.0) -> AudioStreamWAV:
	var kind: String = COLORS[score][index]
	var key := Vector3i(TUNING.keys().find(kind),index,roundi(rate*96))
	if samples.has(key):
		return samples[key]
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var n := roundi(RATE*LENGTH[kind])
	var data := PackedByteArray()
	data.resize(n*2)
	var f: float = TUNING[kind][index]/rate
	var rng := RandomNumberGenerator.new()
	rng.seed = 434+index
	var prev := 0.0
	for i in n:
		var t := float(i+1)/RATE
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
				var box := TAU*t/rate
				v = sin(a)*exp(-36*t)+0.39*sin(a*3.93)*exp(-76*t)+0.30*knock
				v += 0.50*sin(220*box)*exp(-35*t)+0.33*sin(340*box)*exp(-54*t)
			"skin","heart":
				var deep := kind == "heart"
				var bend := 1.0-exp(-t*(85 if deep else 150))
				var phi := a+(9.0 if deep else 4.0)*bend/rate
				# 胸腔由 98 Hz 下滑至 52 Hz，瓣膜回弹比鼓皮略迟。
				var sub := TAU*(52*t+46*(1.0-exp(-32*t))/32)/rate
				var valve := sin(2.07*phi+0.6*sin(phi))*exp(-72*t)+0.4*knock
				v = 0.81*sin(phi)*exp(-t*(18 if deep else 23))
				v += (0.88 if deep else 0.44)*sin(sub)*exp(-t*(13 if deep else 22))
				v += 0.38*valve+0.18*sin(3.06*phi)*exp(-66*t)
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
