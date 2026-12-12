extends SceneTree
## 无头回归测试：验证荧光飞虫群（GlowSwarm）领地外栖息、进入追击、虾炮短暂震散后仍追击、离开领地回巢与零泄露退出。

const GlowSwarmFX := preload("res://scripts/glow_swarm_fx.gd")


class DummyHero extends Node2D:
	var poke_count := 0
	var last_away := Vector2.ZERO
	var in_water := false

	func body_rect() -> Rect2:
		return Rect2(global_position - Vector2(6.0, 6.0), Vector2(12.0, 12.0))

	func _water_at_feet() -> Area2D:
		return Area2D.new() if in_water else null

	func take_urchin_poke(away: Vector2) -> void:
		poke_count += 1
		last_away = away


func _init() -> void:
	call_deferred("_run")


func _step(swarm: GlowSwarmFX, hero: DummyHero, seconds: float, dt := 0.05) -> void:
	var steps := int(round(seconds / dt))
	for _i in steps:
		swarm.tick_swarm(dt, hero)


func _fail(msg: String) -> void:
	push_error("test_glow_swarm FAILED: " + msg)
	quit(1)


func _run() -> void:
	var holder := Node2D.new()
	root.add_child(holder)

	var swarm := GlowSwarmFX.new()
	swarm.position = Vector2(200.0, 140.0)
	swarm.configure(Vector2(112.0, 64.0), {
		"swarm_count": 7,
		"chase_speed": 80.0,
		"stun_seconds": 0.6,
		"return_delay": 0.3,
	})
	holder.add_child(swarm)

	var hero := DummyHero.new()
	# 1. 玩家在领地外：保持 IDLE，不追击、不伤人
	hero.position = Vector2(60.0, 140.0)
	holder.add_child(hero)
	_step(swarm, hero, 0.8)
	if swarm.state != GlowSwarmFX.State.IDLE or hero.poke_count != 0:
		_fail("expected IDLE outside territory")

	# 2. 玩家进入领地：触发 CHASE 并靠近玩家
	hero.position = Vector2(170.0, 140.0)
	_step(swarm, hero, 0.45)
	if swarm.state != GlowSwarmFX.State.CHASE:
		_fail("expected CHASE after entering territory")
	var dist_before := swarm.swarm_world_pos().distance_to(hero.position)
	_step(swarm, hero, 0.25)
	var dist_after := swarm.swarm_world_pos().distance_to(hero.position)
	if dist_after >= dist_before:
		_fail("expected swarm to approach player while chasing")

	# 3. 开虾炮震散：短暂进入 STUNNED，停顿期间不移动也不消除仇恨
	var stunned := swarm.on_shrimp_shot(swarm.swarm_world_pos() + Vector2(8.0, 0.0), hero.position)
	if not stunned or swarm.state != GlowSwarmFX.State.STUNNED:
		_fail("expected STUNNED after nearby shrimp shot")
	var frozen_pos := swarm.swarm_center
	_step(swarm, hero, 0.25)
	if swarm.state != GlowSwarmFX.State.STUNNED or swarm.swarm_center.distance_to(frozen_pos) > 0.1:
		_fail("expected swarm to stay paused during stun")

	# 4. 震散结束但玩家仍在领地内：立刻恢复 CHASE，必须走出领地才行
	_step(swarm, hero, 0.50)
	if swarm.state != GlowSwarmFX.State.CHASE:
		_fail("expected CHASE to resume when player stays inside territory after stun")

	# 5. 玩家离开领地：先 RETURN 盘旋，再飞回巢恢复 IDLE
	hero.position = Vector2(40.0, 140.0)
	_step(swarm, hero, 0.15)
	if swarm.state != GlowSwarmFX.State.RETURN:
		_fail("expected RETURN after player leaves territory")
	_step(swarm, hero, 1.8)
	if swarm.state != GlowSwarmFX.State.IDLE:
		_fail("expected IDLE after returning home")

	holder.free()
	await create_timer(0.1).timeout
	print("test_glow_swarm: PASS")
	quit(0)
