## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"

const Objection := preload("res://scripts/act4_objection.gd")
const LadderPair := preload("res://scripts/ladder_pair.gd")
const Format := preload("res://scripts/world_room_format.gd")

func result_name() -> String:
	return "ACT4_OBJECTION"

func route_sections() -> Array[Callable]:
	return [unique_sites, tower, low_room]

func unique_sites() -> void:
	var pairs := []
	var soloists := []
	for id in game.rooms:
		for layer in game.rooms[id].layerInstances:
			if layer.__identifier != "Entities":
				continue
			for entity in layer.entityInstances:
				var fields := Format.fields(entity.fieldInstances)
				if entity.__identifier == "DecorProp" and fields.sprite == "ladder_pair":
					pairs.append(id)
				if entity.__identifier == "Act4Pulse" and Objection.accepts(fields):
					soloists.append(id)
	check(pairs == ["A4_11"] and soloists == ["A4_12"], "全图梯子与拍案乐师各一处")

func tower() -> void:
	game.enter("A4_11","from_A4_10")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await ticks(40)
	check(game.room.by_kind.DecorProp.any(func(prop): return prop is LadderPair), "落钟楼梯子成对")
	await walk(11.5,0,20,380)
	check(hero.is_on_floor() and absf(hero.position.y/16-14)<0.1, "穿过双梯不被阻挡")

func approach() -> void:
	game.enter("A4_12","from_A4_11")
	hero.shrimp_unlocked = true
	await ticks(60)
	await drop_valve()
	await drop_valve()
	await walk(15,0,6)

func low_room() -> void:
	await approach()
	var pulse = game.room.by_kind.Act4Pulse[0]
	var act = pulse.objection
	# ANTI_CHEESE: 三轮完全不出手不演出，常规听答和提示计数不变。
	for i in 3:
		if not await listen_for_call():
			return
		await ticks(beat_frames(9))
	check(pulse.broken and pulse.retries >= 3 and act.streak == 0 and not act.performed, "旁听不会拍桌")
	await repeat_line([0,2])
	check(act.streak == 1 and pulse.broken, "应答空拍只记一次")
	await repeat_line([0,4])
	check(pulse.line == 1 and act.streak == 0, "答对清零")
	for i in 4:
		if i == 1:
			# 首拍漏掉再连发，仍只能记一次。
			if not await listen_for_call():
				return
			await ticks(beat_frames(10))
			fire_input(Vector2.UP)
			await ticks(24)
			fire_input(Vector2.UP)
			await ticks(5)
			check(act.streak == 2, "迟到的两炮同属一轮")
		else:
			await repeat_line([0,2])
		check(pulse.broken and pulse.line == 1 and game.room.by_kind.Gate[0].visible, "拍案不改变判定或开门")
		check(act.visible == (i == 2), "只有第三次连错拍桌")
		if i == 2:
			check(act.voice.playing and act.voice.bus == &"Feedback" and act.scale.x < 0, "拍案声走音效，指向左侧玩家")
			check(act.voice.stream.get_length() < 0.33, "拍案只留短促的木桌声")
	await repeat_line([0,3,6])
	check(pulse.line == 2 and not pulse.cleared, "错拍后可继续叠奏")
	await repeat_line([0,1,3,6])
	await ticks(46)
	check(pulse.cleared and not game.room.by_kind.Gate[0].visible, "三句答对放行")
	await walk(32)
	check(game.current == "A4_13" and game.room.by_kind.Act4Pulse[0].objection == null, "照常过门，邻室乐师无彩蛋")
