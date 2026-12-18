extends AudioStreamPlayer
## 一次合成短促低频双拍与上滑的气泡音，走现有水下低通及音量总线。

func _init() -> void:
	bus = &"Submerged"
	max_polyphony = 3
	volume_db = -5.0

func prepare(is_pulse: bool) -> void:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var pcm := PackedByteArray()
	var frames := int(sample.mix_rate * 0.88)
	pcm.resize(frames * 2)
	for i in frames:
		var t := float(i) / sample.mix_rate
		var v := 0.0
		if is_pulse:
			v = _beat(t, 50.0) + 0.62 * _beat(t - 0.26, 43.0)
		else:
			for j in 6:
				var age := t - 0.074 * j - 0.009 * j * j
				if age > 0.0:
					v += 0.25 * sin(TAU * age * (290 + (j * 177 % 390) + age * 1700)) * exp(-age * 23)
		pcm.encode_s16(i * 2, clampi(roundi(v * 29500.0), -32767, 32767))
	sample.data = pcm
	stream = sample

func _beat(t: float, hz: float) -> float:
	if t <= 0.0:
		return 0.0
	var phi := TAU * (hz * t + 1.9 * (1.0 - exp(-t * 16.0)))
	return (sin(phi) + 0.23 * sin(2.0 * phi)) * exp(-t * 8.0) * smoothstep(0, 0.013, t)
