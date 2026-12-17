## @playthrough_test
extends "res://scripts/test_act2_shrimp_quest.gd"
## 第一幕出生点下水，跑满实际物理帧，不改计时器或角色坐标。

var deaths := 0
var fatal_reason := ""

func result_name() -> String:
	return "DROWNING"

func route_sections() -> Array[Callable]:
	return [soak]

func record_damage(event: String, data: Dictionary) -> void:
	if event == "player_damage" and data.after == 0:
		fatal_reason = data.cause

func soak() -> void:
	game.enter("A1_01", "start")
	hero.died.connect(func(): deaths += 1)
	hero.observed.connect(record_damage)
	await ticks(16)
	await walk(12)
	if not check(hero.submerged_seconds > 0.0, "入水开始计时"):
		return
	jump_input()
	await ticks(12)
	check(hero.submerged_seconds == 0.0, "跳出水面清零")
	for frame in 120:
		await physics_frame
		if hero.submerged_seconds > 0.0:
			break
	if not check(is_equal_approx(hero.submerged_seconds, 1.0/60), "再次没顶从第一帧算起"):
		return
	# ANTI_CHEESE: 提前一帧仍满血，期间暂停不消耗水下时间。
	await ticks(35998)
	if not check(deaths == 0 and hero.half_hearts == hero.health_limit and is_equal_approx(hero.submerged_seconds, 35999.0/60), "十分钟前无损血"):
		return
	check(game.death_feedback.visible and game.death_feedback.cause.is_empty(), "最后十秒气泡预警")
	paused = true
	await ticks(120)
	paused = false
	check(deaths == 0 and is_equal_approx(hero.submerged_seconds, 35999.0/60), "暂停不计时")
	await physics_frame
	check(deaths == 1 and fatal_reason == "drowning", "满十分钟触发一次溺水")
	await ticks(240)
	check(not game.death_pending and game.current == game.checkpoint_room and hero.half_hearts == hero.health_limit
		and hero.submerged_seconds == 0.0 and deaths == 1, "正常满血复活，水下时间归零")
	var notice = game.death_feedback
	check(notice.visible and notice.waiting_for_input and notice.cause == "drowning", "挂机时保留死因")
	jump_input()
	await ticks(6)
	check(hero.velocity.y < 0, "恢复操作的第一跳仍然生效")
	await ticks(180)
	check(not notice.visible and notice.cause.is_empty(), "恢复操作后提示消失")
