extends Node

signal effect_played(id: String)

const MANIFEST := "res://assets/audio/audio_manifest.json"
# 两个重奏版都以原曲的 80 秒为读头坐标。速度还原后，拍长变而音高不变。
const HEART_TAKES := {
	108: preload("res://assets/audio/heart/pulse_108.ogg"),
	120: preload("res://assets/audio/heart/pulse_120.ogg"),
}
const MAX_VOICES := 12
const COOLDOWN_MS := 48
const FADE_SECONDS := 0.48
const SILENCE_DB := -80.0
const ACTION_GROUPS := {
	"hippo_step_bone": "step", "hippo_step_flesh": "step",
	"hippo_jump": "jump", "hippo_land": "land", "hippo_push_box": "push",
	"shrimp_shoot_air": "shot", "shrimp_shoot_hard": "shot",
	"shrimp_shoot_soft_muffled": "shot", "shrimp_shoot_water": "shot",
	"plate_timer_tick": "tick", "puffer_water_breach": "splash", "octo_suction_climb": "climb",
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
const MUSIC_BUS := &"Score"
const ACTION_BUS := &"Motion"
const WATER_BUS := &"Submerged"
const FEEDBACK_BUS := &"Feedback"
const HEART_CHAMBER_BUS := &"HeartChamber"
const URGENT := ["hippo_hurt", "hippo_death", "electric_shock", "bill_inhale",
	"jelly_contact_zap", "jelly_charge", "jelly_arc", "jelly_fracture", "boss_release", "gate_open", "teeth_snap", "plate_press"]
var _alternate := false
var _output_latency := 0.0
var _room_track := ""
var _listening := false
var _backing_gain := 0.56
var _encounter: WeakRef

func _ready() -> void:
	_setup_buses()
	_output_latency = AudioServer.get_output_latency()
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	for clip in catalog.assets:
		clips[String(clip.path).get_file().get_basename()] = clip
	# 心腔在游戏内使用独立混音电平，保留原声带清单与循环帧。
	clips[ACT_TRACKS.act4_heart].recommended_gain_db = -2.8
	clips["jelly_contact_zap"] = {"path": "generated/jelly_contact_zap", "loop": null, "recommended_gain_db": -4.0}
	set_process(false)

# 两次快速放电后留下短促的水晶余音，包络两端归零。首次触发时合成并缓存。
func _contact_zap() -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 24000
	var pcm := PackedByteArray()
	pcm.resize(2 * int(sample.mix_rate * 0.18))
	for i in pcm.size() / 2:
		var t := float(i) / sample.mix_rate
		var v := 0.25 * sin(TAU * 880 * t) * exp(-18 * t)
		for delay in [0.0, 0.042]:
			var u: float = t - delay
			if u > 0:
				var phase := TAU * (1520 - 5300 * u) * u
				v += 0.54 * sin(phase + 1.4 * sin(TAU * 460 * u)) * exp(-65 * u)
		v *= smoothstep(0, 0.002, t) * (1.0 - smoothstep(0.14, 0.18, t))
		pcm.encode_s16(i * 2, roundi(32767 * clampf(v, -1, 1)))
	sample.data = pcm
	return sample

func _bus(id: StringName, send: StringName) -> int:
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, id)
	AudioServer.set_bus_send(idx, send)
	return idx

func _setup_buses() -> void:
	if AudioServer.get_bus_index(MUSIC_BUS) != -1:
		return
	_bus(MUSIC_BUS, &"Master")
	_bus(SFX_BUS, &"Master")
	_bus(FEEDBACK_BUS, SFX_BUS)
	var chamber := _bus(HEART_CHAMBER_BUS, FEEDBACK_BUS)
	var heart := AudioEffectReverb.new()
	heart.room_size = 0.36
	heart.damping = 0.62
	heart.spread = 0.75
	heart.hipass = 0.08
	heart.wet = 0.18
	heart.dry = 0.96
	AudioServer.add_bus_effect(chamber, heart)
	var motion := _bus(ACTION_BUS, SFX_BUS)
	var wet := _bus(WATER_BUS, ACTION_BUS)
	var lpf := AudioEffectLowPassFilter.new()
	lpf.cutoff_hz = 2150
	lpf.resonance = 0.18
	AudioServer.add_bus_effect(wet, lpf)
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.43
	rev.damping = 0.68
	rev.wet = 0.035
	rev.dry = 1.0
	AudioServer.add_bus_effect(motion, rev)
	set_sfx_volume(sfx_volume)

func _level(bus: StringName, v: float, trim: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(idx, v <= 0.0)
	AudioServer.set_bus_volume_db(idx, trim + linear_to_db(maxf(v, 0.0001)))

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_level(SFX_BUS, sfx_volume, -6.5)

# The music faders always run, including while the user's bus is muted.
func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	_level(MUSIC_BUS, bgm_volume, 0.0)

func enter_room(track: String, daylight: bool, rate := 1.0) -> void:
	# Don't carry a charging attack into the next room or the next attempt.
	for voice in _voices:
		if voice.playing and voice.get_meta("encounter", false):
			voice.stop()
	set_listening(false)
	_room_track = "07_sky_garden" if daylight else track
	_encounter = null
	change_music(_room_track)
	if current_track == ACT_TRACKS.act4_heart and not is_equal_approx(music.pitch_scale, rate):
		var cursor := music.get_playback_position()
		var take: AudioStreamOggVorbis = HEART_TAKES.get(roundi(96.0 * rate))
		if take:
			take.loop = true
			music.stream = take
		else:
			music.stream = _stream(current_track)
		music.pitch_scale = rate
		music.play(cursor)

func start_encounter(owner_node: Node, track: String) -> void:
	_encounter = weakref(owner_node)
	change_music(track)

func end_encounter(owner_node: Node) -> void:
	if _encounter != null and _encounter.get_ref() == owner_node:
		_encounter = null
		if not _room_track.is_empty():
			change_music(_room_track)

# 听答或来电时压低房间伴奏。音量滑杆、背景音乐游标和跨房淡入淡出保持独立。
func set_listening(active: bool, backing_gain := 0.56) -> void:
	if active != _listening or backing_gain != _backing_gain:
		_backing_gain = backing_gain
		_listening = active
		set_process(true)

func beat_clock() -> float:
	if not is_instance_valid(music) or not music.playing:
		return -1.0
	return maxf(0.0, music.get_playback_position() + (AudioServer.get_time_since_last_mix() - _output_latency) * music.pitch_scale)

func _stream(id: String) -> AudioStreamWAV:
	if not streams.has(id):
		streams[id] = _contact_zap() if id == "jelly_contact_zap" else load(MANIFEST.get_base_dir().path_join(String(clips[id].path)))
	return streams[id] as AudioStreamWAV

func effect(id: String, trim_db := 0.0, submerged := false) -> void:
	if not clips.has(id) or clips[id].loop != null:
		return
	var group: String = ACTION_GROUPS.get(id, "")
	var now := Time.get_ticks_msec()
	if not group.is_empty() and now - int(_last_played.get(group, -COOLDOWN_MS)) < COOLDOWN_MS:
		return
	var urgent := id in URGENT
	var voice := _available_voice(urgent)
	if voice == null:
		return
	var sample := id
	if group == "step":
		_alternate = not _alternate
		if not _alternate:
			sample += "_alt"
	var motion := (not group.is_empty() and group != "tick") or id.begins_with("octo_") or id.begins_with("puffer_")
	voice.bus = (WATER_BUS if submerged else ACTION_BUS) if motion else FEEDBACK_BUS
	voice.set_meta("urgent", urgent)
	voice.set_meta("encounter", id.begins_with("jelly_") or id.begins_with("bill_"))
	voice.stream = _stream(sample)
	voice.volume_db = float(clips[id].recommended_gain_db) + trim_db
	voice.pitch_scale = 1.0
	if not group.is_empty():
		# 只给反复动作做小幅变化，虾炮和机关计时器保留固定音头。
		if group not in ["shot", "tick"]:
			voice.pitch_scale = _pitch_rng.randf_range(0.976, 1.024)
		if _listening and group in ["step", "jump", "land", "climb", "box"]:
			voice.volume_db -= 5.0
		_last_played[group] = Time.get_ticks_msec()
	voice.play()
	effect_played.emit(id)

func _available_voice(urgent: bool) -> AudioStreamPlayer:
	for voice in _voices:
		if not voice.playing:
			return voice
	if _voices.size() >= MAX_VOICES:
		if urgent:
			for voice in _voices:
				if not voice.get_meta("urgent", false):
					voice.stop()
					return voice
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
		music.bus = MUSIC_BUS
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
		var gain := db_to_linear(float(clips[id].recommended_gain_db))
		var target := gain if id == current_track else 0.0
		if _listening and id in [ACT_TRACKS.act4_heart, ACT_TRACKS.act5_brain]:
			target *= _backing_gain
		# 回放和静拍进入时快速收掉上一个调性的伴奏。
		var fade := 0.075 if _listening and target == 0.0 else FADE_SECONDS
		var next := move_toward(db_to_linear(voice.volume_db), target, gain * dt / fade)
		# 静拍仍靠当前曲目的读头判定。只回收已经换走的曲目。
		if next <= db_to_linear(SILENCE_DB) and id != current_track:
			_music_players.erase(id)
			streams.erase(id)
			voice.stop()
			voice.free()
		else:
			voice.volume_db = linear_to_db(next)
			fading = fading or not is_equal_approx(next, target)
	set_process(fading)

func stop_all() -> void:
	_listening = false
	set_process(false)
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.free()
	_alternate = false
	_room_track = ""
	_encounter = null
	_voices.clear()
	_last_played.clear()
	_music_players.clear()
	music = null
	streams.clear()
	current_track = ""

func _exit_tree() -> void:
	stop_all()
