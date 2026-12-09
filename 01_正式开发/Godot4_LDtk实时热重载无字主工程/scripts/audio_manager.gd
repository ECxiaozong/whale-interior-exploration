extends Node

signal effect_played(id: String)

const MANIFEST := "res://assets/audio/audio_manifest.json"
const MAX_VOICES := 12
const COOLDOWN_MS := 48
const FADE_SECONDS := 0.48
const SILENCE_DB := -80.0
const ACTION_GROUPS := {
	"hippo_step_bone": "step", "hippo_step_flesh": "step",
	"hippo_jump": "jump", "hippo_land": "land", "hippo_push_box": "push",
	"shrimp_shoot_air": "shot", "shrimp_shoot_hard": "shot",
	"shrimp_shoot_soft_muffled": "shot", "shrimp_shoot_water": "shot",
	"puffer_water_breach": "splash", "octo_suction_climb": "climb",
}
const ACT_TRACKS := {
	"act1_mouth": "01_mouth_daylight", "act2_stomach": "02_stomach_acid_drip",
	"act3_lung": "03_lung_wind_chime", "act4_heart": "04_heart_pulse_chamber",
	"act5_brain": "05_brain_mirror_dream", "act6_escape": "06_requiem_whale_chase",
	"act6_requiem": "06_requiem_whale_chase",
}

var clips := {}
var streams := {}
var music: AudioStreamPlayer
var current_track := ""
var _voices: Array[AudioStreamPlayer] = []
var _last_played := {}
var _music_players := {}
var _pitch_rng := RandomNumberGenerator.new()
var bgm_volume := 1.0
var sfx_volume := 1.0

const SFX_BUS := &"SFX"
const CUE_SOFT_TRIM_DB := {
	"hippo_step_bone": -3.5, "hippo_step_flesh": -3.5,
	"hippo_land": -2.0, "hippo_jump": -1.5,
	"shrimp_shoot_air": -1.5, "shrimp_shoot_hard": -1.5,
	"shrimp_shoot_soft_muffled": -2.0, "shrimp_shoot_water": -2.0,
	"puffer_water_breach": -3.0, "plate_press": -2.0,
}

func _ready() -> void:
	_ensure_sfx_bus()
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	for clip in catalog.assets:
		clips[String(clip.path).get_file().get_basename()] = clip
	set_process(false)

func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index(SFX_BUS) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, SFX_BUS)
	_apply_sfx_bus_gain()
	var lpf := AudioEffectLowPassFilter.new()
	lpf.cutoff_hz = 1550.0
	lpf.resonance = 0.22
	AudioServer.add_bus_effect(idx, lpf)
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.36
	rev.damping = 0.76
	rev.wet = 0.14
	rev.dry = 0.90
	AudioServer.add_bus_effect(idx, rev)

func _apply_sfx_bus_gain() -> void:
	var idx := AudioServer.get_bus_index(SFX_BUS)
	if idx == -1:
		return
	var db := SILENCE_DB if sfx_volume <= 0.01 else (-11.5 + linear_to_db(sfx_volume))
	AudioServer.set_bus_volume_db(idx, db)

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_sfx_bus_gain()

func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	for id: String in _music_players.keys():
		if id == current_track:
			var voice: AudioStreamPlayer = _music_players[id]
			var base_gain := db_to_linear(float(clips[id].recommended_gain_db)) * bgm_volume
			voice.volume_db = SILENCE_DB if base_gain <= 0.0001 else linear_to_db(base_gain)

func _stream(id: String) -> AudioStreamWAV:
	var path := MANIFEST.get_base_dir().path_join(String(clips[id].path))
	if not streams.has(id):
		streams[id] = load(path)
	return streams[id] as AudioStreamWAV

func effect(id: String, trim_db := 0.0) -> void:
	if not clips.has(id):
		return
	var group: String = ACTION_GROUPS.get(id, "")
	var now := Time.get_ticks_msec()
	if not group.is_empty() and now - int(_last_played.get(group, -COOLDOWN_MS)) < COOLDOWN_MS:
		return
	var voice := _available_voice()
	if voice == null:
		return
	voice.stream = _stream(id)
	voice.volume_db = float(clips[id].recommended_gain_db) + trim_db
	voice.pitch_scale = 1.0
	if not group.is_empty():
		voice.pitch_scale = _pitch_rng.randf_range(0.94, 1.07)
		_last_played[group] = Time.get_ticks_msec()
	voice.play()
	effect_played.emit(id)

func _available_voice() -> AudioStreamPlayer:
	for voice in _voices:
		if not voice.playing:
			return voice
	if _voices.size() >= MAX_VOICES:
		return null
	var voice := AudioStreamPlayer.new()
	voice.bus = SFX_BUS
	add_child(voice)
	_voices.append(voice)
	return voice

func change_music(id: String) -> void:
	id = id.get_file().get_basename()
	# LDtk prefixes act names with a number; Tiled uses the unnumbered names.
	var act := id.substr(3) if id.substr(2).begins_with("_act") else id
	id = ACT_TRACKS.get(act, id)
	if not clips.has(id) or not clips[id].loop is Dictionary:
		stop_all()
		return
	if current_track == id:
		return
	current_track = id
	music = _music_players.get(id)
	if music == null:
		var stream := _stream(id)
		var loop_info: Dictionary = clips[id].loop
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = int(loop_info.start_frame)
		stream.loop_end = int(loop_info.end_frame_exclusive)
		music = AudioStreamPlayer.new()
		music.stream = stream
		music.volume_db = SILENCE_DB
		add_child(music)
		_music_players[id] = music
		music.play()
	set_process(true)

func _process(dt: float) -> void:
	# Fade in linear gain. Reversing a transition reuses its still-playing track.
	var fading := false
	for id: String in _music_players.keys():
		var voice: AudioStreamPlayer = _music_players[id]
		var gain := db_to_linear(float(clips[id].recommended_gain_db)) * bgm_volume
		var target := gain if id == current_track else 0.0
		var next := move_toward(db_to_linear(voice.volume_db), target, gain * dt / FADE_SECONDS)
		if next <= db_to_linear(SILENCE_DB) and target == 0.0:
			_music_players.erase(id)
			voice.stop()
			voice.free()
		else:
			voice.volume_db = linear_to_db(next)
			fading = fading or not is_equal_approx(next, target)
	set_process(fading)

func stop_all() -> void:
	set_process(false)
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.free()
	_voices.clear()
	_last_played.clear()
	_music_players.clear()
	music = null
	streams.clear()
	current_track = ""

func _exit_tree() -> void:
	stop_all()
