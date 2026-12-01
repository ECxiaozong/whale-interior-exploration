extends Node

const MANIFEST := "res://assets/audio/audio_manifest.json"
var clips := {}
var music: AudioStreamPlayer
var current_track := ""
signal effect_played(id: String)

func _ready() -> void:
	effect_played.connect(Callable(get_node("/root/AccessibilityManager"), "sound_cue"))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	for clip in catalog.assets:
		clips[String(clip.path).get_file().get_basename()] = clip

func _stream(id: String) -> AudioStreamWAV:
	var path := MANIFEST.get_base_dir().path_join(String(clips[id].path))
	return load(path) as AudioStreamWAV

func effect(id: String) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = _stream(id)
	voice.volume_db = float(clips[id].recommended_gain_db)
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
	effect_played.emit(id)

func change_music(id: String) -> void:
	if current_track == id:
		return
	if is_instance_valid(music):
		var outgoing := music
		# Discard the previous fade-in before starting its fade-out.
		var entering: Tween = outgoing.get_meta("fade_in")
		entering.kill()
		var fade_out := outgoing.create_tween()
		fade_out.tween_property(outgoing, "volume_db", -48.0, 0.55)
		fade_out.tween_callback(outgoing.queue_free)
	current_track = id
	music = AudioStreamPlayer.new()
	var stream := _stream(id)
	var loop_info: Dictionary = clips[id].loop
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = int(loop_info.start_frame)
	stream.loop_end = int(loop_info.end_frame_exclusive)
	music.stream = stream
	music.volume_db = -48.0
	add_child(music)
	music.play()
	var fade_in := music.create_tween()
	music.set_meta("fade_in", fade_in)
	fade_in.tween_property(music, "volume_db", float(clips[id].recommended_gain_db), 0.65)

func stop_all() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.free()
	music = null
	current_track = ""


