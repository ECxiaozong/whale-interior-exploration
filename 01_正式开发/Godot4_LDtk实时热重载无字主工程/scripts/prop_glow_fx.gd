extends Sprite2D

var phase := 0.0

func _process(dt: float) -> void:
	phase = fmod(phase + dt * 2.2, TAU)
	modulate.a = 0.88 + 0.12 * sin(phase)
