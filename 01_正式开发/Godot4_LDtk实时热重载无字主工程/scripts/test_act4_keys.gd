## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"

func result_name() -> String:
	return "ACT4_KEYS"

func route_sections() -> Array[Callable]:
	return [check_keys, check_response]

func check_keys() -> void:
	game.enter("A4_03","from_A4_02")
	await ticks(24)
	var keys: Array = game.room.by_kind.Plate.duplicate()
	keys.sort_custom(func(a,b): return a.position.x<b.position.x)
	var right = keys[1].get_node("Keybed")
	var bus := AudioServer.get_bus_index(&"HeartChamber")
	if not check(bus >= 0 and AudioServer.get_bus_send(bus) == &"Feedback" and AudioServer.get_bus_effect_count(bus) == 1, "心腔总线送入反馈组"):
		return
	var reverb := AudioServer.get_bus_effect(bus,0) as AudioEffectReverb
	check(reverb != null and is_equal_approx(reverb.wet,0.18) and right.hammer.bus == &"HeartChamber","击键使用心腔短混响")
	var arteries = game.room.get_node("Act4ArteryFX")
	check(arteries.points.size() >= 18 and arteries.points.size() <= 32,"腔壁采样预算")
	check(right.hammer.stream!=keys[0].get_node("Keybed").hammer.stream,"左右琴键各有音高")
	await walk(24.5,0,6)
	check(not arteries.waves.is_empty(),"触键引起血脉共振")
	check(right.pressed and right.depth==3 and right.ring>0,"触键发声并下沉")
	# ANTI_CHEESE: 持续站立不能重复触键。
	await ticks(24)
	check(right.ring==0 and right.pressed,"持续压住不连发")
	await walk(22.5,0,12)
	check(not right.pressed and right.depth==0,"离键回弹")

func check_response() -> void:
	var previous := weakref(game.room.get_node("Act4ArteryFX")) as WeakRef
	game.enter("A4_09","from_A4_05")
	hero.shrimp_unlocked = true
	await ticks(110)
	await walk(16)
	check(previous.get_ref() == null,"换房释放旧脉络")
	var arteries = game.room.get_node("Act4ArteryFX")
	var pulse = game.room.by_kind.Act4Pulse[0]
	var audio = root.get_node("AudioManager")
	check(pulse.voices.all(func(v): return v.bus == &"HeartChamber") and pulse.guide.bus == &"HeartChamber" and pulse.tight_voice.bus == &"HeartChamber","示范与完美拍同腔")
	check(is_equal_approx(audio.clips[audio.ACT_TRACKS.act4_heart].recommended_gain_db,-2.8),"心腔配乐增益")
	check(audio._listening and is_equal_approx(audio._backing_gain,0.48),"首句保留伴奏")
	await repeat_line([4])
	check(pulse.tight_streak == 1 and pulse.tight_voice.playing and pulse.hit_arcs.size() == 1,"精准回奏叠加泛音与像素光束")
	check(not arteries.waves.is_empty() and arteries.waves.back().tight,"完美拍激起强共振")
	check(is_equal_approx(audio._backing_gain,0.68),"末句伴奏渐强")
	await repeat_line([2,4,5],Vector2.UP,5)
	check(pulse.cleared and pulse.tight_streak == 0 and not audio._listening,"有效晚拍不连击，完成恢复原曲")
	await ticks(60)
	check(arteries.waves.is_empty() and pulse.hit_arcs.is_empty(),"余波消散")
	check(pulse.replay_prompt and not pulse.prefer_side_b,"破冠前现场只重演原谱")
	await interact()
	check(pulse.replaying and not pulse.remix,"现场重演原谱")
	pulse.stop_replay()
	game.temp_unlocked_channels["A4_20:perm_maestro"] = true
	await ticks(3)
	await interact()
	check(pulse.replaying and pulse.remix and audio._backing_gain == 0.0,"破冠后现场直达反面谱")
	pulse.stop_replay()
