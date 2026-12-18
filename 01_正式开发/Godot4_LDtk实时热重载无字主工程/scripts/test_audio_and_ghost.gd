extends SceneTree

const Ghost := preload("res://scripts/whale_ghost.gd")
const DT := 1.0 / 60.0

class TestRoom extends Node2D:
	@warning_ignore("unused_signal")
	signal observed(event: String, data: Dictionary)

class TestPlayer extends Node:
	var position := Vector2.ZERO
	var _invulnerable := 0.0
	var hits := 0

	func body_rect() -> Rect2:
		return Rect2(position - Vector2(6, 16), Vector2(12, 16))

	func sound(_cue: String) -> void:
		pass

	func take_whale_hit() -> void:
		hits += 1

var failures := 0
var played: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL — ", message)

func _run() -> void:
	create_timer(15.0).timeout.connect(func(): printerr("Audio/ghost test timed out"); quit(1))
	var audio := root.get_node("AudioManager")
	audio.effect_played.connect(func(id: String): played.append(id))
	await _test_effects(audio)
	await _test_music(audio)
	_test_mix(audio)
	_test_heart_tempo(audio)
	_test_audio_exit()
	_test_ghost(1)
	_test_ghost(-1)
	# Give the audio mixer time to release its final playback references.
	await create_timer(0.15).timeout
	if failures == 0:
		print("AUDIO_AND_GHOST_PASS")
	quit(0 if failures == 0 else 1)

func _test_effects(audio: Node) -> void:
	audio.effect("hippo_step_bone", -3.0)
	var step: AudioStreamPlayer = audio.get_child(0)
	check(is_equal_approx(step.volume_db, -17), "step respects trim and manifest gain")
	audio.effect("hippo_step_flesh")
	audio.effect("hippo_step_bone")
	audio.effect("shrimp_shoot_hard")
	audio.effect("shrimp_shoot_soft_muffled")
	audio.effect("puffer_water_breach")
	audio.effect("puffer_water_breach")
	audio.effect("hippo_push_box")
	audio.effect("hippo_push_box")
	check(played == ["hippo_step_bone", "shrimp_shoot_hard", "puffer_water_breach", "hippo_push_box"],
		"same-frame variants deduplicate independently per action")
	for voice: AudioStreamPlayer in audio.get_children():
		check(voice.pitch_scale >= 0.94 and voice.pitch_scale <= 1.07, "organic pitch range")
	var until := Time.get_ticks_msec() + 65
	while Time.get_ticks_msec() < until:
		await process_frame
	audio.effect("hippo_step_flesh")
	check(played.size() == 5 and played.back() == "hippo_step_flesh", "cooldown reopens")
	# Exercise repeated jumps, including the very first frame after stop_all.
	var pitches := {}
	for i in 8:
		audio.stop_all()
		audio.effect("hippo_jump")
		var voice: AudioStreamPlayer = audio.get_child(0)
		check(voice.pitch_scale >= 0.94 and voice.pitch_scale <= 1.07, "jump pitch range")
		pitches[voice.pitch_scale] = true
	check(pitches.size() > 1, "repeated action pitches vary")
	var reused: AudioStreamPlayer = audio.get_child(0)
	await create_timer(0.4).timeout
	for cue in ["altar_save_chime", "shrimp_ignite_candle", "hippo_eat_orange"]:
		audio.effect(cue)
		var voice: AudioStreamPlayer = audio.get_child(audio.get_child_count() - 1)
		check(is_equal_approx(voice.pitch_scale, 1.0), "melodic pitch for " + cue)
	check(reused == audio.get_child(0) and audio.get_child_count() == 3,
		"finished action voice reused for an unpitched chime")
	for i in 100:
		audio.effect("altar_save_chime")
	check(audio.get_child_count() == 12, "burst stays within voice budget")
	audio.stop_all()

func _test_music(audio: Node) -> void:
	audio.change_music("01_act1_mouth")
	var first: AudioStreamPlayer = audio.music
	check(first != null and first.playing, "LDtk alias starts music")
	if first == null:
		return
	audio.change_music("act1_mouth")
	check(audio.music == first, "same Tiled act preserves playback")
	await create_timer(0.60).timeout
	check(is_equal_approx(first.volume_db, -6), "first track reaches catalog gain")
	audio.change_music("act6_escape")
	var second: AudioStreamPlayer = audio.music
	check(second != null and second != first, "act six resolves to another recording")
	if second == null or second == first:
		return
	check(first.playing and second.playing and second.volume_db < -60, "crossfade starts quietly")
	# Sample the transition at a precise offset, independently of frame scheduling.
	audio._process(0.12)
	var a := first.volume_db
	var b := second.volume_db
	check(a < -6 and a > -60 and b < -6 and b > -60, "both tracks audible mid-fade")
	audio.change_music("01_mouth_daylight.wav")
	check(audio.music == first and is_equal_approx(first.volume_db, a), "reversal preserves gain and voice")
	audio._process(0.06)
	check(first.volume_db > a and second.volume_db < b, "reversal changes both fade directions")
	audio.change_music("act6_escape")
	await create_timer(0.60).timeout
	check(not is_instance_valid(first) and audio.get_child_count() == 1, "old music voice released")
	check(is_equal_approx(second.volume_db, -6), "incoming track reaches catalog gain")
	for i in 24:
		audio.change_music("act3_lung" if i % 2 == 0 else "act6_escape")
	check(audio.get_child_count() == 2, "rapid switches reuse fading tracks")
	audio.effect("hippo_land")
	var refs: Array = audio.get_children().map(func(child): return weakref(child))
	audio.stop_all()
	audio.stop_all()
	check(audio.get_child_count() == 0 and audio.music == null and audio.current_track == ""
		and audio.streams.is_empty(), "stop_all clears voices, streams and track immediately")
	for ref: WeakRef in refs:
		check(ref.get_ref() == null, "stopped player freed")
	await process_frame
	check(audio.get_child_count() == 0, "a cancelled fade cannot restart playback")

func _test_mix(audio: Node) -> void:
	audio.enter_room("act1_mouth", false)
	audio._process(0.6)
	audio.set_bgm_volume(0)
	audio.enter_room("act2_stomach", false)
	audio._process(0.6)
	var bus := AudioServer.get_bus_index(&"Score")
	check(AudioServer.is_bus_mute(bus) and audio._music_players.size() == 1, "muted transition completes")
	audio.set_bgm_volume(1)
	audio.enter_room("act2_stomach", false)
	check(is_instance_valid(audio.music) and audio.music.playing and not AudioServer.is_bus_mute(bus), "unmute restores playback")
	audio.enter_room("act6_escape", true)
	check(audio.current_track == "07_sky_garden", "whale back has its own music")
	audio.start_encounter(audio, "09_jelly")
	audio.effect("jelly_charge")
	audio.enter_room("act6_escape", false)
	check(not audio._voices[0].playing, "charging does not follow room exit")
	audio.end_encounter(audio)
	check(audio.current_track == "06_requiem_whale_chase", "stale encounter cannot change next room")
	audio.stop_all()
	audio.effect("hippo_jump", 0.0, true)
	audio.effect("plate_press", 0.0, true)
	check(audio.get_child(0).bus == &"Submerged" and audio.get_child(1).bus == &"Feedback", "mechanism feedback stays clear")
	for i in 14:
		audio.effect("altar_save_chime")
	audio.effect("jelly_charge")
	check(played.back() == "jelly_charge" and audio.get_child_count() == 12, "warning displaces low priority playback")
	audio.stop_all()

func _test_heart_tempo(audio: Node) -> void:
	audio.enter_room("act4_heart", false)
	var original: AudioStream = audio.music.stream
	for bpm in [108, 120, 96]:
		var ratio: float = bpm / 96.0
		audio.enter_room("act4_heart", false, ratio)
		var take: AudioStream = audio.music.stream
		check(audio.music.playing and is_equal_approx(audio.music.pitch_scale, ratio), "tempo playback")
		check(absf(take.get_length() - 80.0) < 0.001, "shared score timeline")
		if bpm == 96:
			check(take == original, "restore exploration take")
		else:
			check(take is AudioStreamOggVorbis and take.loop and take.resource_path.ends_with("pulse_%d.ogg" % bpm),
				"pre-rendered tempo take")
		audio.enter_room("act4_heart", false, ratio)
		check(audio.music.stream == take, "same tempo reuses take")
	audio.set_listening(true, 0.0)
	audio.effect("shrimp_shoot_air")
	audio.effect("plate_timer_tick")
	for voice in audio._voices:
		check(is_equal_approx(voice.pitch_scale, 1.0), "fixed rhythmic attack")
	audio.stop_all()

func _test_audio_exit() -> void:
	var manager := preload("res://scripts/audio_manager.gd").new()
	root.add_child(manager)
	manager.change_music("act1_mouth")
	manager.change_music("act2_stomach")
	manager.effect("hippo_push_box")
	var refs: Array = manager.get_children().map(func(child): return weakref(child))
	root.remove_child(manager)
	check(manager.get_child_count() == 0, "tree exit clears active playback during a fade")
	for ref: WeakRef in refs:
		check(ref.get_ref() == null, "manager releases every audio player on exit")
	manager.free()

func _test_ghost(direction: int) -> void:
	var room := TestRoom.new()
	root.add_child(room)
	var player := TestPlayer.new()
	room.add_child(player)
	var ghost := Ghost.new()
	ghost.player = player
	ghost.chase_sign = direction
	room.add_child(ghost)
	ghost.set_physics_process(false)
	player._invulnerable = 1.0
	player.position = Vector2(1e30 * direction, -1e30)
	var prev_step := 0.0
	for i in 240:
		var before := ghost.position
		ghost._physics_process(DT)
		var motion := ghost.position - before
		var step := motion.x * direction
		check(ghost.position.is_finite() and step > 0 and step <= 240.0 * DT + 0.001
			and absf(motion.y) <= 60.0 * DT + 0.001, "bounded pursuit at extreme distance")
		check(absf(step - prev_step) <= 540.0 * DT * DT + 0.001, "smooth pursuit acceleration")
		prev_step = step
	var far_aura := float(ghost.head.material.get_shader_parameter("aura"))
	var far_trail := ghost._echo.modulate.a
	var before := ghost.position
	ghost._physics_process(60.0)
	check(before.distance_to(ghost.position) < 9.0, "frame stall cannot skip a hurtbox")
	before = ghost.position
	player.position = Vector2(NAN, INF)
	ghost._physics_process(DT)
	check(ghost.position == before, "invalid target leaves transform intact")
	player.position = Vector2(4096 * direction, 0)
	for i in 30:
		ghost._physics_process(DT)
	player._invulnerable = 0.0
	player.position = ghost.head_rect().get_center() + Vector2(0, 8)
	for i in 14:
		player.position = ghost.head_rect().get_center() + Vector2(0, 8)
		ghost._physics_process(DT)
	check(player.hits == 0, "teleport onto the head grants arrival grace")
	check(float(ghost.head.material.get_shader_parameter("aura")) > far_aura
		and ghost._echo.modulate.a > far_trail, "near head strengthens aura and trail")
	ghost.hold_boss()
	before = ghost.position
	for i in 77:
		player.position = ghost.head_rect().get_center() + Vector2(0, 8)
		ghost._physics_process(DT)
		if i < 72:
			check(ghost.position == before and player.hits == 0, "bound head is stationary and harmless")
	check(player.hits == 1, "head contact resumes after release")
	check(before.distance_to(ghost.position) < 12.0, "post-hit recoil moves without a teleport")
	var refs: Array = ghost.get_children().map(func(child): return weakref(child))
	var material_ref: WeakRef = weakref(ghost.head.material)
	room.free()
	check(not is_instance_valid(ghost) and material_ref.get_ref() == null, "room releases ghost and material")
	for ref: WeakRef in refs:
		check(ref.get_ref() == null, "room releases all ghost sprites")
