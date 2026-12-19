## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"

func result_name() -> String:
	return "ACT4_KEYS"

func route_sections() -> Array[Callable]:
	return [check_keys, check_response]

func check_keys() -> void:
	game.enter("A4_02", "from_A4_03")
	hero.shrimp_unlocked = true
	await ticks(24)
	check_monoliths(false)
	await walk(8.5, 0, 4)
	var bass = game.room.by_kind.Act4Monolith.filter(func(m): return m.stem_id == "bass")[0]
	# ANTI_CHEESE: 试听不授予声部。
	check(bass.swell > 0 and not bass.awake and not game.room.channels.has("perm_stem_bass"), "靠近低音碑只试听")
	var bus := AudioServer.get_bus_index(&"HeartChamber")
	if not check(bus >= 0 and AudioServer.get_bus_send(bus) == &"Feedback" and AudioServer.get_bus_effect_count(bus) == 1, "心腔总线送入反馈组"):
		return
	var reverb := AudioServer.get_bus_effect(bus,0) as AudioEffectReverb
	check(reverb != null and is_equal_approx(reverb.wet,0.18), "心腔短混响")
	game.enter("A4_06", "from_A4_02")
	await ticks(24)
	var anchors: Array = game.room.by_kind.get("HeavyAnchor", [])
	check(anchors.size() == 1 and anchors[0].get_meta("fields").channel == "perm_stem_bass"
		and hero.dry_horizontal_wind and gate_closed("perm_stem_bass"), "风廊重锚与低音闸同频道")

# 单独检查没有示范音和鼓棒的答奏小节。反拍镲从偏移后的采样开始。
func check_groove(pulse) -> void:
	var pcm: PackedByteArray = pulse.next_guide.data
	var peak := 0
	for i in range(0,pcm.size(),2):
		peak = maxi(peak,absi(pcm.decode_s16(i)))
	check(peak > 0 and peak <= roundi(32767*0.90), "示范与预备保留峰值余量")
	var tails := []
	var hats := []
	for slot in 8:
		var start := roundi((pulse.PRE_ROLL + pulse.ANSWER + slot * pulse.STEP) * pulse.MIX_RATE)
		var end := roundi((pulse.PRE_ROLL + pulse.ANSWER + (slot + 1) * pulse.STEP) * pulse.MIX_RATE)
		var onset := -1
		var tail := 0
		var level := 0
		for sample in range(end-start):
			var value := absi(pcm.decode_s16(2*(start+sample)))
			if value > 0:
				if onset < 0:
					onset = sample
				tail = sample
				level = maxi(level,value)
		if slot % 2:
			check(absi(onset-roundi(0.006*pulse.MIX_RATE)) <= 2,"反拍镲延后六毫秒")
			hats.append(level)
		tails.append(tail)
	check(tails[0] > tails[2] and tails[2] > tails[1] and tails[1] > 0
		and tails[4] > tails[6] and tails[6] > tails[5] and tails[5] > 0,
		"两组底鼓、军鼓和踩镲的尾音依次缩短 %s" % [tails])
	check(hats[2] > hats[0] and hats[0] > hats[1] and hats[1] > hats[3] and hats[3] > 0,
		"四次反拍镲的力度层次 %s" % [hats])

func check_response() -> void:
	var previous := weakref(game.room.get_node("Act4ArteryFX")) as WeakRef
	game.enter("A4_03", "from_A4_02")
	await ticks(24)
	await walk(19)
	check(previous.get_ref() == null,"换房释放旧脉络")
	var arteries = game.room.get_node("Act4ArteryFX")
	var pulse = game.room.by_kind.Act4Pulse[0]
	check(not arteries.heart_core and is_zero_approx(game.picture.material.get_shader_parameter("pressure")), "外围鼓厅无心压")
	check(arteries.points.size() >= 18 and arteries.points.size() <= arteries.MAX_SEGMENTS, "腔壁采样预算")
	check(pulse.fields.score == "call" and pulse.position.y + pulse.floor_y + 4 == 14*16, "启蒙鼓落在台面")
	var audio = root.get_node("AudioManager")
	check(pulse.voices.all(func(v): return v.bus == &"HeartChamber") and pulse.guide.bus == &"HeartChamber" and pulse.tight_voice.bus == &"HeartChamber","示范与完美拍同腔")
	check(is_equal_approx(audio.clips[audio.ACT_TRACKS.act4_heart].recommended_gain_db,-2.8),"心腔配乐增益")
	check(pulse.invited and not pulse.engaged and not audio._listening, "入场先邀请，路过不判拍")
	await interact()
	check(audio._listening and is_equal_approx(audio._backing_gain,0.14),"首句保留伴奏")
	check_groove(pulse)
	var x: float = hero.position.x
	if not await listen_for_call(4):
		return
	check(pulse.drum_bounce[0] > 0 and not pulse.drum_ripples.is_empty(), "示范敲响鼓面")
	await ticks(beat_frames(16))
	button(&"wr_shoot", true)
	button(&"wr_shoot", false)
	await ticks(5)
	check(pulse.drum_bounce[0] > 0 and pulse.drum_ripples.size() == 1
		and pulse.hit_arcs.size() == 1 and pulse.drum_ripples[0].center == pulse.hit_arcs[0].end, "回奏光束落在回弹鼓面")
	check(absf(hero.position.x-x)<1 and game.shake_left <= 0, "单按射击击中乐师，无横移和镜头晃动")
	check(pulse.tight_streak == 1 and pulse.tight_voice.playing and pulse.hit_arcs.size() == 1,"精准回奏叠加泛音与像素光束")
	check(not arteries.waves.is_empty() and arteries.waves.back().tight,"完美拍激起强共振")
	check(pulse.feedback_voice.playing and pulse.clear_left > 0, "单句完成响起和弦与舞台波纹")
	check(is_equal_approx(audio._backing_gain,0.20),"末句伴奏渐强")
	await repeat_line([0,4],Vector2.UP,5)
	check(pulse.cleared and pulse.tight_streak == 0 and not audio._listening,"有效晚拍不连击，完成恢复原曲")
	await ticks(60)
	check(arteries.waves.is_empty() and pulse.hit_arcs.is_empty() and pulse.drum_ripples.is_empty() and pulse.drum_bounce[0] == 0,"余波消散")
	check(pulse.replay_prompt and not pulse.prefer_side_b,"破冠前现场只重演原谱")
	await interact()
	check(pulse.replaying and not pulse.remix,"现场重演原谱")
	pulse.stop_replay()
	game.temp_unlocked_channels["A4_20:perm_maestro"] = true
	await ticks(3)
	check(pulse.replay_prompt and pulse.prefer_side_b, "破冠后提示反面谱")
	await interact()
	check(pulse.replaying and pulse.remix and audio._backing_gain == 0.0,"破冠后现场直达反面谱")
	pulse.stop_replay()
