## @playthrough_test
extends "res://scripts/test_act3_mirror_v14.gd"
## Reuse the worker's TMJ importer fixture and the project input driver.
const Jelly := preload("res://scripts/act3_jelly_boss_fx.gd")
var boss: Jelly
var visited := {}
var moving_without_wind := false
var movement_fault := false
var last_state := -1
var last_elapsed := 0.0
var last_center := Vector2.ZERO
var hit_count := 0
var observed_hits: Array[int] = []

func run() -> void:
	if await start_act3("A3_11", "from_west_shaft", Rect2i(896,2304,512,288)):
		for node in game.room.by_kind.Act3JellyBoss:
			if node is Jelly:
				boss = node
		if check(is_instance_valid(boss), "V3 controller"):
			physics_frame.connect(observe)
			await fight()
			physics_frame.disconnect(observe)
	await finish_act3("ACT3_JELLY_BOSS")

func observe() -> void:
	if not is_instance_valid(boss):
		return
	if last_state != boss.state:
		check(boss.bell.visible == (boss.state != Jelly.State.DEFEATED), "伞盖随首领退场")
		if boss.bell.visible:
			check(boss.bell.get_rect().get_center() == boss.center.round(), "伞盖与放电中心对齐")
			var closed := boss.state in [Jelly.State.WEAK, Jelly.State.HIT]
			check(boss.bell.material.get_shader_parameter("dormant") == closed, "虚弱与受击时闭眼")
	if last_state in [Jelly.State.CHASE,Jelly.State.WARNING,Jelly.State.DISCHARGE] and boss.active >= 0:
		moving_without_wind = true
		if last_center.distance_to(boss.center) > Jelly.SPEED * Engine.time_scale / Engine.physics_ticks_per_second + 0.05:
			movement_fault = true
	if boss.state == Jelly.State.HIT and last_state != Jelly.State.HIT:
		observed_hits.append(boss.active)
		check(last_state == Jelly.State.WEAK and boss.used.count(true) == hit_count + 1, "one new broken spike per weak wind impact")
		hit_count = boss.used.count(true)
	if last_state != boss.state and last_state in [Jelly.State.WARNING, Jelly.State.DISCHARGE, Jelly.State.HIT]:
		var expected: float = {Jelly.State.WARNING:2.5, Jelly.State.DISCHARGE:1.0, Jelly.State.HIT:2.0}[last_state]
		check(absf(last_elapsed-expected) <= 0.02, "real-time phase duration")
	if last_state == Jelly.State.WEAK and boss.state == Jelly.State.CHASE:
		check(absf(last_elapsed-7.0) <= 0.02, "unspent weak window lasts seven seconds")
	last_elapsed = boss.elapsed
	last_center = boss.center
	last_state = boss.state
	if hero.is_on_floor():
		for platform in boss.platforms:
			var r: Rect2 = platform.bounds()
			if absf(hero.position.y-r.position.y) < 1 and hero.position.x > r.position.x-5 and hero.position.x < r.end.x+5:
				visited[platform.index] = true

# Walk, or jump with at most one downward shot. Requesting a landing height
# makes each segment assert the real one-way collision it depends upon.
func go(x: float, landing: float, jumping := false, boost := false) -> bool:
	if not is_instance_valid(boss):
		return check(false, "encounter survived")
	if jumping:
		jump_input()
	var dir := signf(x-float(hero.position.x))
	var key := &"wr_right" if dir > 0 else &"wr_left"
	for i in 180:
		if not is_instance_valid(boss):
			break
		if boost and i == 17:
			fire_input(Vector2.DOWN)
		if (x-float(hero.position.x))*dir > 0.7:
			Input.action_press(key)
		else:
			Input.action_release(key)
			if i > 2 and hero.is_on_floor() and absf(float(hero.position.y)-landing) < 1.2:
				return true
		await physics_frame
	Input.action_release(key)
	return check(false, "land at " + str(Vector2(x,landing)))

func wait_state(wanted: int, at_least := 0.0, limit := 840) -> bool:
	for i in limit:
		if not is_instance_valid(boss):
			break
		if boss.state == wanted and boss.elapsed >= at_least:
			return true
		await physics_frame
	return check(false, "reached boss state " + str(wanted))

func hit(index: int) -> bool:
	for i in 900:
		if not is_instance_valid(boss):
			break
		if boss.used[index]:
			return check(boss.state == Jelly.State.HIT and boss.seal.body.collision_layer != 0, "impact recovery still seals exit")
		await physics_frame
	return check(false, "wind broke spike " + str(index))

func return_to_updraft() -> bool:
	if not await wait_state(Jelly.State.WARNING,1.35) or not await go(362,256):
		return false
	if not await wait_state(Jelly.State.WEAK) or not await go(340,256):
		return false
	return await go(221,224,true)

func fight() -> void:
	# ANTI_CHEESE: overlap alone, a different switch, and a previously used
	# spike are independently rejected by the production impact predicate.
	check(not Jelly.can_break_spike(Jelly.State.WEAK,-1,0,false,true), "unpowered spike")
	check(not Jelly.can_break_spike(Jelly.State.WEAK,1,0,false,true), "wrong jet")
	check(not Jelly.can_break_spike(Jelly.State.WEAK,0,0,true,true), "spent tooth")
	check(not Jelly.can_break_spike(Jelly.State.CHASE,0,0,false,true), "chasing boss ignores spike")
	check(boss.seal.body.collision_layer != 0, "arena initially sealed")
	for jet in boss.jets:
		check(not jet.is_in_group("wind"), "jet never enters hero wind sampling")

	# Bottom plinth, then up to C. Move off its right edge on the same deck.
	if not await go(100,256,true) or not await go(174,256) or not await go(221,224,true):
		return
	await ticks(2)
	check(boss.active == 2, "C switch held by feet")
	Input.action_press(&"wr_right")
	for i in 14:
		await physics_frame
		if hero.position.x > boss.switches[2].bounds().end.x:
			break
	Input.action_release(&"wr_right")
	# ANTI_CHEESE: first frame beyond the switch edge cuts the jet.
	check(hero.is_on_floor() and boss.active == -1, "stepping off cuts wind immediately")
	if not await go(221,224):
		return
	jump_input()
	await ticks(2)
	check(not hero.is_on_floor() and boss.active == -1, "jump releases switch")
	if not await go(221,224) or not await return_to_updraft() or not await hit(2):
		return
	# ANTI_CHEESE: lure it back, dodge a second discharge, and blow the
	# weak boss all the way to the already broken tooth in another cycle.
	if not await return_to_updraft():
		return
	for i in 300:
		if boss.center.y <= boss.origin.y + 50*Jelly.S:
			break
		await physics_frame
	if not check(boss.center.y <= boss.origin.y + 50*Jelly.S and boss.active == 2 and boss.state == Jelly.State.WEAK and boss.used.count(true) == 1, "second powered collision leaves the tooth spent"):
		return
	if not await go(243,224):
		return
	var at_tooth := boss.center
	await ticks(4)
	check(boss.active == -1 and boss.center.is_equal_approx(at_tooth) and boss.state == Jelly.State.WEAK, "unpowered contact cannot score a hit")

	# Ascend the left wall. Hold A through one real discharge.
	if not await go(193,224) or not await go(116,-80+500*Jelly.S,true,true):
		return
	if not await go(158,-80+365*Jelly.S,true,true) or not await go(111,-58+230*Jelly.S,true,true):
		return
	if not await go(72,-58+230*Jelly.S) or not await hit(0):
		return
	# Cross using both center ledges. Visit the right high perch, then drop onto B.
	if not await go(166,-80+365*Jelly.S) or not await go(207,-80+365*Jelly.S):
		return
	if not await go(297,-80+345*Jelly.S,true,true) or not await go(337,-80+345*Jelly.S):
		return
	if not await go(405,-58+230*Jelly.S,true,true) or not await go(474,-80+440*Jelly.S):
		return
	if not await go(434,-80+440*Jelly.S):
		return
	# Let B draw the warning into the horizontal band. Escape left and up,
	# then return via the same ledge during the seven-second weak window.
	if not boss.used[1] and boss.state != Jelly.State.WEAK:
		if not await wait_state(Jelly.State.WARNING,1.45):
			return
		if not await go(403,-80+440*Jelly.S) or not await go(307,-80+345*Jelly.S,true,true):
			return
		if not await wait_state(Jelly.State.WEAK) or not await go(337,-80+345*Jelly.S):
			return
		if not await go(434,-80+440*Jelly.S):
			return
	if not boss.used[1] and not await hit(1):
		return
	if not await wait_state(Jelly.State.DEFEATED):
		return
	check(visited.size() == 7, "all seven authored platforms reached by input")
	check(moving_without_wind and not movement_fault, "pressure never accelerated chase, warning or discharge")
	check(observed_hits == [2,0,1] and hit_count == 3, "three distinct weak wind impacts")
	check(boss.seal.body.collision_layer == 0, "final recovery opens exit")
	check(not boss.bell.visible, "闸门打开时首领已消散")
	# Step off the right deck, then approach the low seam from inside the room.
	if not await go(488,272):
		return
	await stride(1,30)
	check(travelled == "A3_11S/from_A3_11", "exit crossed on foot")
