## @playthrough_test
extends "res://scripts/test_act4_encore.gd"

const Keepsakes := preload("res://scripts/keepsake_art.gd")
const Applause := preload("res://scripts/act4_applause.gd")
const Format := preload("res://scripts/world_room_format.gd")
const TRIO := [[0,2,6],[1,4,7],[0,1,3,4,6]]

func result_name() -> String:
	return "KEEPSAKES"

func route_sections() -> Array[Callable]:
	return [unique_sites, cove, concert]

func unique_sites() -> void:
	var hats := []
	var claps := []
	var boxes := []
	for id in game.rooms:
		for layer in game.rooms[id].layerInstances:
			if layer.__identifier != "Entities":
				continue
			for entity in layer.entityInstances:
				var fields := Format.fields(entity.fieldInstances)
				if entity.__identifier == "DecorProp" and fields.sprite == "straw_hat":
					hats.append(id)
				if entity.__identifier == "Act4Pulse" and Applause.accepts(fields):
					claps.append(id)
				if entity.__identifier == "Crate" and Keepsakes.marked_box(fields):
					boxes.append(id)
	boxes.sort()
	check(hats == ["A1_S2"] and claps == ["A4_14"], "全图草帽和鼓掌各一处")
	check(boxes == ["A2_11","A2_18B"], "只有跨房同一只落箱的起点和终点有心扣")

func cove() -> void:
	game.enter("A1_S2","from_east")
	await ticks(32)
	var hat = game.room.by_kind.DecorProp.filter(func(p): return p.get_meta("fields").sprite == "straw_hat")[0]
	check(hat is Sprite2D and hat.z_index < 0 and hat.get_child_count() == 0, "草帽是无碰撞的背景装饰")
	await walk(26.5,1)
	await walk(14.5,0,24,430)
	await walk(11.75,1)
	check(hat.visible and hero.position.x < hat.position.x and hero.is_on_floor() and
		absf(hero.position.y - hat.position.y - 8) < 1, "从水里跳上旧锚台，走过草帽仍留在原地")

func approach_trio() -> void:
	game.enter("A4_14","from_A4_13")
	hero.shrimp_unlocked = true
	await ticks(8)
	await walk(14,0,4)

func concert() -> void:
	await approach_trio()
	var pulse = game.room.by_kind.Act4Pulse[0]
	check(not pulse.applause.visible, "进门不鼓掌")
	for notes in TRIO:
		await repeat_line(notes)
	check(pulse.stars == 3 and pulse.applause.visible and pulse.applause.voice.playing
		and pulse.applause.voice.bus == &"Feedback", "三星收尾两席合掌")
	check(game.room.channels.has(pulse.fields.channel), "最后一击立即解锁")
	await ticks(40)
	check(not game.room.by_kind.Gate[0].visible, "鼓掌时已能通过")
	await ticks(66)
	check(pulse.applause.visible, "掌声持续到最后一拍")
	await ticks(14)
	check(not pulse.applause.visible and not pulse.applause.voice.playing, "两秒后退场")
	await approach_trio()
	pulse = game.room.by_kind.Act4Pulse[0]
	# ANTI_CHEESE: 历史三星不触发掌声，也不能替代重演的本轮成绩。
	check(pulse.records[0] == 3 and not pulse.applause.visible, "重访安静")
	await open_book()
	tap_key(KEY_E)
	await ticks(3)
	for notes in TRIO:
		await repeat_line(notes,Vector2.UP,5)
	check(pulse.stars == 2 and pulse.records[0] == 3 and not pulse.applause.visible
		and not pulse.applause.voice.playing, "两星保留最高分但不鼓掌")
