## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
func result_name() -> String:
	return "ACT4_MEMORIES"

func route_sections() -> Array[Callable]:
	return [pearl_game, orchestra, west_arm, learn_grip, summer_and_samples]

func press_e() -> void:
	key(KEY_E,true)
	key(KEY_E,false)

func pearl_game() -> void:
	game.enter("A4_19","from_A4_18")
	await ticks(35)
	await walk(19.5)
	var pearl = game.room.get_node("Pearl")
	for i in 900:
		if pearl.mode==pearl.Mode.READY:
			break
		await physics_frame
	if not check(pearl.mode==pearl.Mode.READY,"小歌者先抛给自己看"):
		return
	# ANTI_CHEESE: 早伸手再补按、错过八拍都不能获得友谊。
	press_e()
	await ticks(270)
	press_e()
	await ticks(30)
	press_e()
	await ticks(58)
	check(pearl.round_no==0 and pearl.misses==1,"提前接不能靠连按补救")
	press_e()
	await ticks(370)
	check(pearl.misses==2 and not pearl.friend,"漏接留在原轮")
	for i in 5:
		press_e()
		await ticks(300)
		press_e()
		check(pearl.round_no==i+1 and pearl.perfect,"伴奏变化不移动第八拍")
		await ticks(42)
	await ticks(68)
	check(pearl.mode==pearl.Mode.AIR and not pearl.friend,"假谢幕后多一抛")
	await ticks(294)
	press_e()
	check(pearl.friend and game.saved_unlocked_channels.has("A4_19:perm_music_pearl"),"无声接珠留到尾声")
	await walk(24)
	check(not game.room.get_node("HeartChoir").solo,"离开即恢复合唱")
	game.enter("A4_20","from_A4_19")
	await ticks(8)
	check(game.room.by_kind.Act4Pulse[0].pearl_friend,"司祭终句多一声珠响")

func orchestra() -> void:
	game.enter("A4_03","from_A4_02")
	await ticks(24)
	var keys: Array = game.room.by_kind.Plate.duplicate()
	keys.sort_custom(func(a,b): return a.position.x<b.position.x)
	var right = keys[1].get_node("Keybed")
	check(right.hammer.stream!=keys[0].get_node("Keybed").hammer.stream,"左右琴键各有音高")
	await walk(24.5,0,6)
	check(right.pressed and right.depth==3 and right.ring>0,"触键发声并下沉")
	await ticks(24)
	check(right.ring==0 and right.pressed,"持续压住不连发")
	await walk(22.5,0,12)
	check(not right.pressed and right.depth==0,"离键回弹")
	game.enter("A4_11","from_A4_10")
	await ticks(24)
	var fish = game.room.get_node("Memory")
	await walk(12,0,36)
	# ANTI_CHEESE: 只听完整乐队也不发奖，必须回头撞见它们。
	check(fish.count==3 and not fish.found and fish.track.playing,"三尾鱼骨半拍追上")
	await walk(13,0,12)
	check(fish.found and fish.fall>0,"回头散架")
	await ticks(60)
	check(not fish.active,"鱼骨离场交回背景音乐")
	game.enter("A4_06","from_A4_02")
	await ticks(24)
	await walk(9)
	check(not game.room.get_node("Memory").active,"下层仍为两声部合唱")
	game.enter("A4_21","from_A4_20")
	await ticks(24)
	await walk(14.5)
	check(not game.room.get_node("Memory").active,"破冠前没有海面")

func summer_and_samples() -> void:
	game.enter("A4_06","from_A4_02_high")
	await ticks(24)
	await walk(12,0,16)
	var flowers = game.room.get_node("Memory")
	check(flowers.active and not flowers.phrase.is_empty(),"上层唱席接住路上的音效")
	await ticks(12)
	fire_input(Vector2.UP)
	await ticks(12)
	if not check(flowers.shots.size()==1,"虾炮录入一次"):
		return
	var recorded = flowers.shots[0]
	var delay: int = flowers.phrase[recorded][1]
	check(delay>flowers.beat*4+50,"录音留在下一圈")
	await ticks(ceili((delay-flowers.beat*4)*flowers.period*15)+4)
	check(flowers.flashes[3]>0 and flowers.shots.size()==1 and flowers.found,"下一圈回放且不会重新采入")
