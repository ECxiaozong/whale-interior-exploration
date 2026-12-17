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
		var t := float(i)/RATE
		var a := t*TAU*f
		var noise := rng.randf_range(-1.0,1.0)
		var knock := (noise-prev)*exp(-340*t)
		prev = noise
		var v := 0.0
		match kind:
			"felt":
				var string := (sin(a)+sin(a*1.003))/2
				v = string*exp(-7.2*t)+0.30*sin(a*2.002)*exp(-14*t)+0.16*sin(a*3.008)*exp(-29*t)
				v += (0.15*knock+0.23*sin(5.04*a)*exp(-96*t))
			"bell":
				v = sin(a)*exp(-9*t)+0.36*sin(a*2.76)*exp(-20*t)+0.22*sin(a*5.40)*exp(-49*t)
				v += 0.16*sin(1.008*a)*exp(-8*t)
			"wood":
				v = sin(a)*exp(-36*t)+0.53*sin(a*3.93)*exp(-76*t)+0.44*knock
				v += 0.18*sin(a*1.52)*exp(-83*t)
			"skin","heart":
				var deep := kind=="heart"
				var bend := 1.0-exp(-t*(85 if deep else 150))
				var phi := a+(12.0 if deep else 4.0)*bend/rate
				v = sin(phi)*exp(-t*(18 if deep else 23))
				v += 0.38*sin(phi*(2.0 if deep else 1.59))*exp(-39*t)+0.32*knock
				v += 0.24*sin(3.06*phi)*exp(-66*t)
		var env := minf(1,t*1650)*(1.0-smoothstep(0.76,1.0,float(i)/n))
		var gain := 0.68 if kind in ["bell","felt"] else 1.20
		data.encode_s16(i*2,roundi(26500*env*tanh(v*gain)))
	clip.data = data
	samples[key] = clip
	return clip
