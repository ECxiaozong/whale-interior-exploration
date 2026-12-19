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
	var pulses := []
	var relays := []
	var chord := []
	for id in game.rooms:
		for layer in game.rooms[id].layerInstances:
			if layer.__identifier != "Entities":
				continue
			for entity in layer.entityInstances:
				var fields := Format.fields(entity.fieldInstances)
				if entity.__identifier == "DecorProp" and fields.sprite == "ladder_pair":
					pairs.append(id)
				match entity.__identifier:
					"Act4Pulse":
						check(not Objection.accepts(fields), "回声乐师已退场")
						pulses.append([id, fields.score, fields.channel])
					"Act4EchoRelay":
						check(id == "A4_12" and fields.channel == "perm_echo", "接力器只在回声室")
						relays.append(fields.role)
					"Act4ChordNode":
						check(id == "A4_14" and fields.channel == "perm_stem_harp", "和弦节点只在和弦室")
						chord.append(fields.role)
	pulses.sort_custom(func(a,b): return a[0] < b[0])
	relays.sort()
	chord.sort()
	check(pairs.is_empty(), "已清除误导性假梯")
	check(pulses == [["A4_03","call","perm_call"], ["A4_13","rest","perm_stem_perc"],
		["A4_20","boss","perm_maestro"]], "三场回奏无重复乐师")
	check(relays == ["gong","receiver","sync_bell"] and chord == ["chime","harp","pedal"], "接力与和弦声部齐全且唯一")

func tower() -> void:
	game.enter("A4_11","from_A4_10")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await ticks(40)
	check(not game.room.by_kind.DecorProp.any(func(prop): return prop is LadderPair), "落钟楼不含不可攀爬的假梯")
	await walk(11.5,0,20,380)
	check(hero.is_on_floor() and absf(hero.position.y/16-14)<0.1, "上廊通行无阻挡")

func low_room() -> void:
	game.enter("A4_12","from_A4_11")
	hero.shrimp_unlocked = true
	await ticks(65)
	await walk(10, 0, 8)
	# ANTI_CHEESE: 单敲同步铃不会凭空产生声波。
	fire_input(Vector2.RIGHT)
	await ticks(55)
	check(game.room.instruments.waves.is_empty() and gate_closed("perm_echo"), "无锣声不能开闸")
	await solve_relay()
	await walk(28)
	await walk(32, 1)
	check(game.current == "A4_13" and game.room.by_kind.Act4Pulse[0].objection == null, "照常过门，邻室乐师无彩蛋")
