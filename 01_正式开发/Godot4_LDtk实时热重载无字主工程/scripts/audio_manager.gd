extends Node

const MANIFEST := "res://assets/audio/audio_manifest.json"
var clips := {}
var streams := {}
var music: AudioStreamPlayer
var current_track := ""
signal effect_played(id: String)

func _ready() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	for clip in catalog.assets:
		clips[String(clip.path).get_file().get_basename()] = clip

func _stream(id: String) -> AudioStreamWAV:
	var path := MANIFEST.get_base_dir().path_join(String(clips[id].path))
	if not streams.has(id):
		streams[id] = load(path)
	return streams[id] as AudioStreamWAV

func effect(id: String, trim_db := 0.0) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = _stream(id)
	voice.volume_db = float(clips[id].recommended_gain_db) + trim_db
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
	effect_played.emit(id)

func change_music(id: String) -> void:
	id = id.get_file().get_basename()
	# Full LDtk uses act identifiers; the recording manifest uses track titles.
	var act_tracks := {"01_act1_mouth":"01_mouth_daylight","02_act2_stomach":"02_stomach_acid_drip",
		"03_act3_lung":"03_lung_wind_chime","04_act4_heart":"04_heart_pulse_chamber",
		"05_act5_brain":"05_brain_mirror_dream","06_act6_requiem":"06_requiem_whale_chase"}
	id = act_tracks.get(id,id)
	if not clips.has(id) or not clips[id].loop is Dictionary:
		stop_all()
		return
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
	streams.clear()
	current_track = ""


