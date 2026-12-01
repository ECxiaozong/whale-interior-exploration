extends Node

const CATALOG := "res://assets/audio/clips.json"
var clips: Dictionary
var current_track := ""
var music: AudioStreamPlayer

func _ready() -> void:
	clips = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))

func _voice(id: String) -> AudioStreamPlayer:
	var clip: Dictionary = clips[id]
	var voice := AudioStreamPlayer.new()
	voice.stream = load(CATALOG.get_base_dir().path_join(clip.file))
	voice.volume_db = clip.gain_db
	add_child(voice)
	return voice

func effect(id: String) -> void:
	var voice := _voice(id)
	voice.finished.connect(voice.queue_free)
	voice.play()

func change_music(id: String) -> void:
	if current_track == id:
		return
	if is_instance_valid(music):
		music.stop()
		music.queue_free()
	current_track = id
	music = _voice(id)
	var stream := music.stream as AudioStreamMP3
	stream.loop = true
	music.play()

func stop_all() -> void:
	for voice in get_children():
		voice.stop()
		voice.stream = null
		voice.free()
	music = null
	current_track = ""
