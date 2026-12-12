extends SceneTree
## Isolated arrival probe. No movement input, saves, or edits to the player's position.
# A floating puffer can spend ~37 frames between two touches of the wind.
const SUPPORT_WINDOW := 60
var request: Dictionary

func _initialize() -> void:
	run.call_deferred()

func probe(edge: Dictionary) -> Dictionary:
	seed(1)
	var game = load("res://scenes/main.tscn").instantiate()
	game.source_path = request.world
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game.enter(edge.source)
	# Let deferred room setup finish before releasing the departure room.
	game.player.set_physics_process(false)
	await process_frame
	var direction: Vector2 = game.room.DOOR_DIRECTIONS[edge.direction]
	if edge.mode == "authored":
		direction = Vector2.ZERO
	if edge.form == "puffer":
		# Set up the departure hull before the normal seam placement and launch.
		game.player.puffer_unlocked = true
		game.player._set_size(true)
	game.enter(edge.target, edge.spawn, false, direction, Vector2.ZERO)
	var hero = game.player
	var origin = game.room
	var height := float(origin.level.pxHei)
	var life := int(hero.half_hearts)
	var last: Vector2 = hero.position
	var result := {"status":"unsettled", "form":"puffer" if hero.inflated else "base",
		"start_px":[last.x,last.y], "floor_frames":0,
		"max_floor_frames":0, "resets":0, "frames":0, "outside":0}
	var tail := Rect2()
	var lifted := false
	var tail_start := int(request.frames) - SUPPORT_WINDOW + 1
	await physics_frame
	for frame in range(1, int(request.frames) + 1):
		await physics_frame
		result.frames = frame
		if result.status == "auto_travel":
			if game.current != edge.source:
				if game.current == edge.target:
					result.status = "bounce_loop"
				break
			continue
		if not is_instance_valid(origin) or game.room != origin:
			result.status = "fall_reset" if game.current == edge.target and result.outside else "auto_travel"
			result.destination = game.current
			result.travel_frame = frame
			if edge.source != edge.target and game.current == edge.source:
				continue
			break
		if game.death_pending or hero.half_hearts < life:
			result.status = "damage"
			break
		var feet: Vector2 = hero.position
		if hero.inflated and frame >= tail_start:
			if frame == tail_start:
				tail = Rect2(feet, Vector2.ZERO)
			tail = tail.expand(feet)
			if hero._wind_at_body().y < 0:
				lifted = true
		if feet.y > height or feet.y < 0:
			result.outside += 1
		if last.distance_to(feet) > 32:
			result.resets += 1
		result.floor_frames = result.floor_frames + 1 if hero.is_on_floor() else 0
		result.max_floor_frames = maxi(result.floor_frames, result.max_floor_frames)
		last = feet
		if result.resets >= 2:
			result.status = "repeated_displacement"
			break
	if result.status == "unsettled" and not result.resets and not result.outside:
		if result.floor_frames >= 15:
			result.status = "stable"
		elif hero.inflated and result.frames >= SUPPORT_WINDOW and lifted and tail.size.length() <= hero.tile:
			result.status = "wind_supported"
	result.end_px = [last.x,last.y]
	game.free()
	return result

func run() -> void:
	request = JSON.parse_string(FileAccess.get_file_as_string("res://arrivals.json"))
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	var results := []
	for edge in request.edges:
		results.append(await probe(edge))
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2).timeout
	var out := FileAccess.open("res://landings.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(results))
	out.close()
	print("WHALE_LANDINGS_PASS")
	quit()
