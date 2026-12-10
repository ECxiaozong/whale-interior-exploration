extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const BASELINE := Color(0.28, 0.34, 0.40)
const TWILIGHT := Color(0.56, 0.62, 0.68)

var game
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("DARK_ROOM_ALL_CANDLES_LIT_FAIL ", message)
	return ok

func check_chamber() -> void:
	game.enter("A2_17")
	var room = game.room
	var fx = room.atmosphere
	var fill := fx.get_node_or_null("CandleClearFillLight") as PointLight2D
	var candles: Array = room.by_kind.PurpleCandle
	if not check(fill != null and candles.size() == 3, "A2_17 needs one fill and three candles"):
		return
	check(fill.texture.get_size() == Vector2(4, 4), "flat fill texture size")
	check(fill.scale * fill.texture.get_size() == Vector2(room.level.pxWid, room.level.pxHei) + Vector2(96, 96),
			"flat fill must cover the whole chamber")
	for i in candles.size():
		fx._process(1.0 / 60.0)
		check(not fill.enabled and is_zero_approx(fill.energy), "fill active at %d/3" % i)
		check(room.backdrop.modulate.is_equal_approx(BASELINE), "backdrop lifted at %d/3" % i)
		room.light_candle(candles[i])

	# Sample two known points on the fade before letting normal frames finish it.
	for progress in [0.25, 0.5]:
		fx._process(0.85 / 4.0)
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		check(fill.enabled and is_equal_approx(fill.energy, eased), "fill fade at %s" % progress)
		check(room.backdrop.modulate.is_equal_approx(BASELINE.lerp(TWILIGHT, eased)), "backdrop fade")
	await create_timer(1.0).timeout
	check(fill.enabled and fill.energy >= 0.99, "completed fill")
	check(room.backdrop.modulate.is_equal_approx(TWILIGHT), "completed backdrop")
	check(room.dark_canvas.color.is_equal_approx(room.DARK_AMBIENT), "dark canvas ambient")
	check(fx._light_count <= 16 and is_equal_approx(fx._hero_light.texture_scale, 0.92), "light budget and hero glow")
	for candle in candles:
		var halo := candle.get_node_or_null("CandleLight") as PointLight2D
		check(halo != null and is_equal_approx(halo.energy, 1.24) and halo.scale.is_equal_approx(Vector2.ONE * 1.38)
				and halo.texture.get_width() == 144, "local halo bloom")

	game.enter("A2_14")
	check(not game.room.atmosphere.has_node("CandleClearFillLight"), "single-candle room must keep its local halo")
	game.enter("A2_17")
	room = game.room
	for candle in room.by_kind.PurpleCandle:
		check(candle.get_meta("lit", false) and candle.has_node("CandleLight"), "restored candle")
	fill = room.atmosphere.get_node_or_null("CandleClearFillLight")
	room.atmosphere._process(0.0)
	check(fill != null and fill.enabled and fill.energy >= 0.99, "restored fill on first tick")

func check_pocket() -> void:
	game.enter("A2_16")
	var room = game.room
	var fx = room.atmosphere
	var fill := fx.get_node_or_null("CandleClearFillLight") as PointLight2D
	if not check(fill != null and room.by_kind.PurpleCandle.size() == 3 and not room.by_kind.DarkPocket.is_empty(),
			"A2_16 needs a masked fill, three candles and a pocket"):
		return
	fx._process(0.0)
	for candle in room.by_kind.PurpleCandle:
		room.light_candle(candle)
	fx._process(1.0)
	check(fill.enabled and fill.energy >= 0.99 and fx._light_count <= 16, "completed pocket-room fill")
	var mask := fill.texture.get_image()
	var size := Vector2(mask.get_size())
	var coverage := size * fill.texture_scale * fill.scale
	check(coverage == Vector2(room.level.pxWid, room.level.pxHei), "mask must cover the chamber")
	var corner := fill.position - coverage * 0.5
	check(corner.is_zero_approx(), "mask must align with the room origin")
	for pocket in room.by_kind.DarkPocket:
		var rect: Rect2 = pocket.room_rect()
		var interior_samples := 0
		var max_interior_alpha := 0.0
		var max_hall_alpha := 0.0
		for y in mask.get_height():
			for x in mask.get_width():
				var pos := corner + (Vector2(x, y) + Vector2(0.5, 0.5)) * coverage / size
				var alpha := mask.get_pixel(x, y).a
				if rect.has_point(pos):
					interior_samples += 1
					max_interior_alpha = maxf(max_interior_alpha, alpha)
				else:
					max_hall_alpha = maxf(max_hall_alpha, alpha)
		check(interior_samples > 0 and max_interior_alpha < 0.01, "twilight leaked into pocket")
		check(max_hall_alpha > 0.99, "mask must transmit light in the hall")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if check(game.rooms.has_all(["A2_14", "A2_16", "A2_17"]), "formal world rooms"):
		await check_chamber()
		check_pocket()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(delta == 0.0, "orphan_delta=%.1f" % delta)
	if not failed:
		print("DARK_ROOM_ALL_CANDLES_LIT_PASS orphan_delta=%.1f" % delta)
	quit(1 if failed else 0)
