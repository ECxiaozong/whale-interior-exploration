## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 从圣龛真实入口起步，首访授能、回廊取果、去程与回程核对同号路标。

func result_name() -> String:
	return "ECHO_CONCH"

func route_sections() -> Array[Callable]:
	return [hear_shell]

func hear_shell() -> void:
	game.enter("A4_15", "from_A4_14")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await ticks(30)
	await walk(10)
	# ANTI_CHEESE: 首访单纯靠近神龛不能让回程路标误响或隔房取果。
	check(not hero.octopus_unlocked and not game.saved_special_oranges.has("46"), "未授能时路标休眠")
	check_shell(false, false, false)
	await interact()
	await ticks(120)
	check_shell(true, false, true)
	if not failures:
		await upper_route()
