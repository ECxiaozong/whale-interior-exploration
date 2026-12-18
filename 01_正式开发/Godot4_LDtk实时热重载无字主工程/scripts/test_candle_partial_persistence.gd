extends "res://scripts/test_act2_shrimp_quest.gd"
## @playthrough_test
## 连续往返两间三烛暗室，检查每个烛台的火焰、光晕和频道门。

func result_name() -> String:
	return "CANDLE_PARTIAL_PERSISTENCE"

func route_sections() -> Array[Callable]:
	return [light_two_in_a2_17, revisit_and_finish, light_one_in_a2_16, verify_return]

func candle_state(room_id: String, lit_indices: Array) -> bool:
	if not check(game.current == room_id, "未通过出口抵达 " + room_id):
		return false
	var candles: Array = game.room.by_kind.get("PurpleCandle", []).duplicate()
	var gates: Array = game.room.by_kind.get("Gate", [])
	if not check(candles.size() == 3 and gates.size() == 1, "需要三盏紫烛和一道石闸"):
		return false
	# 从西向东编号，不依赖 Tiled 对象 ID 或创建顺序。
	candles.sort_custom(func(a, b): return a.position.x < b.position.x)
	for i in candles.size():
		var candle: Area2D = candles[i]
		var lit := i in lit_indices
		var frame: Rect2 = game.room.prop_rect("candle", "flame_1" if lit else "unlit")
		var wick := "%s 第 %d 盏烛" % [room_id, i + 1]
		if not check(candle.get_meta("lit", false) == lit and candle.get_node("Art").region_rect == frame,
				wick + (" 应点亮" if lit else " 应熄灭")):
			return false
		var glow := candle.get_node_or_null("Glow") as Sprite2D
		if not check(glow != null and glow.is_visible_in_tree() and (glow.self_modulate == game.room.LIT_CANDLE) == lit,
				wick + " 光晕与火焰不一致"):
			return false
		var lamp := candle.get_node_or_null("CandleLight") as PointLight2D
		var lights := candle.find_children("*", "PointLight2D", false, false)
		if not check(lights.size() == int(lit) and (not lit or (lamp != null and lamp.enabled and lamp.texture != null)),
				wick + " 点光源状态错误"):
			return false
	var gate: StaticBody2D = gates[0]
	var complete := lit_indices.size() == candles.size()
	var channel: String = gate.get_meta("fields").channel
	# ANTI_CHEESE: 切房后仍须保留未点烛的熄灭帧；少任意一盏都不能开启频道或解除门碰撞。
	return check(gate.visible == (not complete) and (gate.collision_layer != 0) == gate.visible
			and game.room.channels.has(channel) == complete, room_id + " 三烛开门条件错误")

func light_one_in_a2_16() -> void:
	if not candle_state("A2_16", []):
		return
	await walk(5.0)
	await walk(9.6, 2)
	var west_jelly: Area2D = game.room.by_kind.ElectricJelly[0]
	for _j in 360:
		if west_jelly.position.y >= 151.0:
			break
		await physics_frame
	await walk(14.8, 2)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(17.4)
	jump_input()
	await ticks(3)
	fire_input(Vector2.DOWN)
	await ticks(28)
	if not candle_state("A2_16", [1]):
		return
	var west_jelly_ret: Area2D = game.room.by_kind.ElectricJelly[0]
	for _k in 360:
		if west_jelly_ret.position.y >= 151.0:
			break
		await physics_frame
	await walk(10.5, 1)
	await walk(9.45)
	await walk(5.15, 1)
	await walk(0)

func light_two_in_a2_17() -> void:
	# 从南井开始。未点齐时东闸两面均不通，原路落回西塔检查跨房保存。
	hero.shrimp_unlocked = true
	game.enter("A2_17", "from_A2_14")
	await ticks(36)
	if not candle_state("A2_17", []):
		return
	await walk(6.5, 2)
	await walk(14.5, 2)
	await shoot(Vector2.UP)
	await walk(12.5)
	await walk(8.7, 2)
	await walk(6.5)
	await shoot(Vector2.UP)
	if not candle_state("A2_17", [0, 1]):
		return
	await walk(10.55)
	await walk(10.4)
	if not check(not hero.drop_supports().is_empty(), "南井瓣膜接住自然下落"):
		return
	await drop_through_membrane()
	await ticks(36)
	check(game.current == "A2_14" and game.entry == "from_A2_17", "由井口右缘回到西塔")

func revisit_and_finish() -> void:
	await walk(9.5, 2)
	if not candle_state("A2_17", [0, 1]):
		return
	await walk(6.5, 2)
	await walk(14.5, 2)
	await walk(25.55)
	await walk(25.4, 2)
	await walk(25.65)
	await walk(25.55, 2, 0)
	await walk(22.55)
	await shoot(Vector2.UP)
	if not candle_state("A2_17", [0, 1, 2]):
		return
	await walk(24.8)
	await walk(28.6, 2)
	await walk(32)

func verify_return() -> void:
	if not candle_state("A2_17", [0, 1, 2]):
		return
	await walk(32)
	candle_state("A2_16", [1])
