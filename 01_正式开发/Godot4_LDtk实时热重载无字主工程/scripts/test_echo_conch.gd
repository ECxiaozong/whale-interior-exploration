## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 先检验未授能状态，再从圣龛入口授能、回廊取果、去程与回程核对同号路标。

func result_name() -> String:
	return "ECHO_CONCH"

func route_sections() -> Array[Callable]:
	return [hear_shell]

func hear_shell() -> void:
	game.enter("A4_15", "from_A4_14")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await ticks(30)
	await walk(12)
	# ANTI_CHEESE: 未授能时进入秘窟不能让回程路标误响或隔房取果。
	check(not hero.octopus_unlocked and not game.saved_special_oranges.has("46"), "未授能时路标休眠")
	check_shell(false, false, false)
	game.enter("A4_04", "from_A4_03")
	await ticks(96)
	await earn_octopus()
	if failures:
		return
	game.enter("A4_15", "from_A4_14")
	await ticks(30)
	check_shell(true, false, false)
	await upper_route()
	check(game.saved_special_oranges.has("46") and game.current == "A4_15", "上廊往返保留同号收藏")
	check_shell(false, true, false)
