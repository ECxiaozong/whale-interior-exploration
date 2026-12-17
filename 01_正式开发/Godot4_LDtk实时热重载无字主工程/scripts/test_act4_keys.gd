## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"

func result_name() -> String:
	return "ACT4_KEYS"

func route_sections() -> Array[Callable]:
	return [check_keys]

func check_keys() -> void:
	game.enter("A4_03","from_A4_02")
	await ticks(24)
	var keys: Array = game.room.by_kind.Plate.duplicate()
	keys.sort_custom(func(a,b): return a.position.x<b.position.x)
	var right = keys[1].get_node("Keybed")
	check(right.hammer.stream!=keys[0].get_node("Keybed").hammer.stream,"左右琴键各有音高")
	await walk(24.5,0,6)
	check(right.pressed and right.depth==3 and right.ring>0,"触键发声并下沉")
	# ANTI_CHEESE: 持续站立不能重复触键。
	await ticks(24)
	check(right.ring==0 and right.pressed,"持续压住不连发")
	await walk(22.5,0,12)
	check(not right.pressed and right.depth==0,"离键回弹")
