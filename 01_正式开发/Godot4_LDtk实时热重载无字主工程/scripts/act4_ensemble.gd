extends AudioStreamPlayer
## 每条声部都是十六拍。共用起点，揭开声部只改变增益，保留整段节奏相位。
const SUITES := [
	[preload("res://assets/audio/heart/heels.ogg"),preload("res://assets/audio/heart/walk.ogg"),
		preload("res://assets/audio/heart/brass.ogg")],
	[preload("res://assets/audio/heart/dew.ogg"),preload("res://assets/audio/heart/roots.ogg"),
		preload("res://assets/audio/heart/petals.ogg"),preload("res://assets/audio/heart/pollen.ogg")],
	[preload("res://assets/audio/heart/surf.ogg"),preload("res://assets/audio/heart/piano.ogg"),
		preload("res://assets/audio/heart/wind.ogg")]
]
var voices: Array[AudioStreamPlayer] = []
var levels: Array[float] = []

func _ready() -> void:
	bus = &"Score"
	for i in 3:
		var part := AudioStreamPlayer.new()
		part.bus = bus
		add_child(part)
		voices.append(part)
		levels.append(0.0)

func stop_parts() -> void:
	for part in voices:
		part.stop()
		part.stream = null

func start(side: int, repeat: bool) -> void:
	stop_parts()
	volume_db = -6
	for i in SUITES[side].size():
		var part: AudioStreamPlayer = self if i == 0 else voices[i-1]
		part.stream = SUITES[side][i].duplicate()
		part.stream.loop = repeat
		if i > 0:
			levels[i-1] = 0.0 if repeat else 1.0
			part.volume_db = -80 if repeat else volume_db
	play()
	for part in voices:
		if part.stream:
			part.play()

func balance(targets: Array, dt: float) -> void:
	for i in targets.size():
		levels[i] = move_toward(levels[i],targets[i],dt*4.0)
		voices[i].volume_db = volume_db + linear_to_db(maxf(0.0001,levels[i]))
