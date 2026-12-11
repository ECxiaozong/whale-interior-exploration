extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"
var game
var hero
var failed := false
var last_hit: Object

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	if not ok:
		failed = true
		printerr("REVERSE_AHA_SHOWCASE_FAIL ", detail)
	return ok

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func tap(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	hero.handle_action(event)
	event.pressed = false
	hero.handle_action(event)

func shoot(direction: String) -> void:
	Input.action_press(direction)
	tap("wr_shoot")
	Input.action_release(direction)

func walk_to(x: float) -> bool:
	Input.action_press("wr_right")
	for i in 150:
		if hero.position.x >= x:
			break
		await physics_frame
	Input.action_release("wr_right")
	return check(hero.position.x >= x, "向东未到达 x=%s，停在 %s" % [x, hero.position])

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	hero.shot_impact.connect(func(target, _point): last_hit = target)
	if check(game.rooms.has_all(["M10", "M11"]), "展厅未加载两间房"):
		await dark_corridor()
		if not failed:
			await refuge()
	last_hit = null
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "退出后残留孤儿节点")
	if not failed:
		print("REVERSE_AHA_SHOWCASE_PASS")
	quit(1 if failed else 0)

func dark_corridor() -> void:
	game.enter("M10")
	await ticks(18)
	var room = game.room
	check(hero.try_interact_altar(), "靠近后主动交互祭坛")
	var candle: Area2D = room.by_kind.PurpleCandle[0]
	if not check(room.settings.dark_room and game.effective_camera_mode() == "lock"
			and room.dark_canvas is CanvasModulate and hero.shrimp_unlocked, "暗房、镜头或西侧虾祭坛"):
		return
	var dark: float = room.dark_canvas.color.get_luminance()
	var flash_lt: PointLight2D = room.get_node_or_null("ShrimpFlashLight") as PointLight2D
	if not check(dark < 0.25 and flash_lt != null and flash_lt.shadow_enabled and not flash_lt.enabled, "暗房初始应保持极暗且径向虾光关闭"):
		return
	shoot("wr_up")
	await ticks(1)
	var peak: float = flash_lt.energy
	if not check(flash_lt.enabled and peak > 1.5 and is_equal_approx(room.dark_canvas.color.get_luminance(), dark),
			"出生区开枪应从爆点发射带投影的径向虾光而不均匀拉亮全房"):
		return
	var prev := peak
	for i in range(1, 38):
		await physics_frame
		var light: float = flash_lt.energy
		if not check(light <= prev + 0.001 and prev - light < 0.18, "径向虾光未平滑衰减"):
			return
		if i == 16:
			check(light > 0.5 and light < peak - 0.2, "径向虾光中段亮度")
		if i == 30:
			check(light > 0.05, "径向虾光过早熄灭")
		prev = light
	check(prev <= 0.01 and not flash_lt.enabled and not candle.get_meta("lit", false), "闪光结束后应恢复暗场，远处紫烛应熄灭")
	var health: int = hero.half_hearts
	if not await walk_to(125):
		return
	tap("wr_jump")
	if not await walk_to(201):
		return
	await ticks(12)
	tap("wr_jump")
	if not await walk_to(257):
		return
	await ticks(20)
	shoot("wr_up")
	await ticks(40)
	var lamp := candle.get_node_or_null("CandleLight") as PointLight2D
	if not check(candle.get_meta("lit", false) and lamp != null and lamp.enabled
			and lamp.is_visible_in_tree() and lamp.texture != null and lamp.energy > 0.5
			and lamp.texture.get_width() < room.level.pxWid
			and is_equal_approx(room.dark_canvas.color.get_luminance(), dark), "闪光退去后中台应保留局部烛光"):
		return
	if not await walk_to(306):
		return
	tap("wr_jump")
	if not await walk_to(413):
		return
	check(hero.half_hearts == health, "到达东龛前应无伤通过两处刺沟")
	if not await walk_to(434):
		return
	await ticks(2)
	check(hero.half_hearts == health and game.saved_special_oranges.has("7"), "两次跨刺沟后应无伤取得东龛紫烛幽灵橘")
	game.enter("M10")
	candle = game.room.by_kind.PurpleCandle[0]
	if check(candle.get_meta("lit", false) and candle.has_node("CandleLight"), "重进房间未恢复烛光"):
		if DisplayServer.get_name() != "headless":
			await rendered_light(candle)

# 有渲染器时另外从世界视口取样，直接比较烛台边缘与西侧地面的像素。
func terrain_luminance(frame: Image, point: Vector2) -> float:
	var pixel := Vector2i(game.source.canvas_transform * point)
	var total := 0.0
	for y in range(4):
		for x in range(8):
			total += frame.get_pixel(pixel.x + x, pixel.y + y).get_luminance()
	return total / 32.0

func rendered_light(candle: Area2D) -> void:
	var lamp := candle.get_node("CandleLight") as PointLight2D
	var near_floor := candle.position + Vector2(0, 10)
	var west_floor := Vector2(96, 194)
	lamp.enabled = false
	await RenderingServer.frame_post_draw
	var reference: Image = game.source.get_texture().get_image()
	var near_dark := terrain_luminance(reference, near_floor)
	var far_dark := terrain_luminance(reference, west_floor)
	lamp.enabled = true
	await RenderingServer.frame_post_draw
	var lit: Image = game.source.get_texture().get_image()
	check(terrain_luminance(lit, near_floor) > near_dark + 0.04
			and absf(terrain_luminance(lit, west_floor) - far_dark) < 0.02, "烛光应只照亮邻近骨台像素")
	shoot("wr_up")
	await ticks(1)
	await RenderingServer.frame_post_draw
	var flash: Image = game.source.get_texture().get_image()
	check(terrain_luminance(flash, west_floor) > far_dark + 0.08, "虾炮应照亮远离紫烛的地形像素")

func refuge() -> void:
	game.enter("M11")
	await ticks(18)
	var room = game.room
	var gate: StaticBody2D = room.by_kind.Gate[0]
	var plate: Area2D = room.by_kind.Plate[0]
	var crate: CharacterBody2D = room.by_kind.Crate[0]
	var start_x := crate.position.x
	var edge := gate.position.x - 0.5 * float(gate.get_meta("size").x)
	if not check(not room.settings.dark_room and room.dark_canvas == null and room.settings.act == 6
			and plate.overlaps_body(crate) and plate.get_meta("down", false)
			and not gate.visible and gate.collision_layer == 0, "进入 M11 时骨箱应独自压板开门"):
		return
	if not await walk_to(214):
		return
	tap("wr_jump")
	if not await walk_to(286):
		return
	await ticks(12)
	if not check(hero.is_on_floor() and hero.body_rect().position.x >= edge + 16
			and room.ghost != null and room.ghost.head_rect().end.x < edge
			and is_equal_approx(crate.position.x, start_x), "应跳过原位骨箱，鲸魂从西侧追来"):
		return
	shoot("wr_left")
	await ticks(1)
	if not check(last_hit == crate, "从东侧回头开枪未命中骨箱"):
		return
	for i in 20:
		await physics_frame
		if not plate.get_meta("down", true):
			break
	if not check(crate.position.x < start_x - 8 and not plate.overlaps_body(crate)
			and not plate.get_meta("down", true) and gate.visible and gate.collision_layer == 1,
			"骨箱离板后应立即落闸恢复碰撞"):
		return
	var query := PhysicsRayQueryParameters2D.create(Vector2(edge + 40, crate.position.y),
			Vector2(edge - 8, crate.position.y), 1, [hero.get_rid()])
	check(gate.get_world_2d().direct_space_state.intersect_ray(query).get("collider") == gate, "门口射线未被牙闸截住")
	var health: int = hero.half_hearts
	var reached := false
	for i in 180:
		await physics_frame
		var nose: float = room.ghost.head_rect().end.x
		if not check(nose <= edge + 0.1, "鲸魂头部穿过落闸"):
			return
		reached = reached or edge - nose < 8.0
	check(reached and hero.half_hearts == health and gate.visible, "鲸魂须追到闸前并被持续挡住")
	if await walk_to(434):
		await ticks(2)
		check(game.saved_special_oranges.has("11"), "应能取得避难腔鲸骨化石橘")
