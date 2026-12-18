extends AudioStreamPlayer
## 合成深海低音大提琴半音单拍（E1/F1 二连动机）与水下气泡音，走 Submerged 低通总线。

func _init() -> void:
	bus = &"Submerged"
	max_polyphony = 4
	volume_db = -5.0

func prepare(is_pulse: bool) -> void:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var pcm := PackedByteArray()
	var dur := 0.44 if is_pulse else 0.88
	var frames := int(sample.mix_rate * dur)
	pcm.resize(frames * 2)
	for i in frames:
		var t := float(i) / sample.mix_rate
		var v := 0.0
		if is_pulse:
			v = _bowed_bass(t, 41.203)
		else:
			for j in 6:
				var age := t - 0.074 * j - 0.009 * j * j
				if age > 0.0:
					v += 0.25 * sin(TAU * age * (290 + (j * 177 % 390) + age * 1700)) * exp(-age * 23)
		pcm.encode_s16(i * 2, clampi(roundi(v * 29500.0), -32767, 32767))
	sample.data = pcm
	stream = sample

func play_note(semitone := 0, gain_db := 0.0) -> void:
	pitch_scale = pow(2.0, float(semitone) / 12.0)
	volume_db = -4.5 + gain_db
	play()

func _bowed_bass(t: float, hz: float) -> float:
	if t <= 0.0:
		return 0.0
	var phi := TAU * (hz * t + 0.55 * (1.0 - exp(-t * 18.0)))
	var tone := 0.62 * sin(phi) + 0.34 * sin(2.0 * phi) + 0.15 * sin(3.0 * phi) + 0.06 * sin(4.0 * phi)
	var env := smoothstep(0.0, 0.022, t) * exp(-t * 6.8)
	return tone * env
