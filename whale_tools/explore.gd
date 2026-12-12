extends SceneTree
## Headless only. Each attempt starts a fresh game at a named Tiled spawn.
const MOVE := [&"wr_left", &"wr_right", &"wr_up", &"wr_down", &"wr_cling"]
var interacting := false
var game
var hero
var dead := false
var request: Dictionary

func _initialize() -> void:
	run.call_deferred()

func interact(down: bool) -> void:
	if interacting == down:
		return
	interacting = down
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func clear_keys() -> void:
	for key in MOVE:
		Input.action_release(key)

func tap(key: StringName) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = key
		event.pressed = down
		root.push_input(event)

func apply_keys(keys: Array) -> void:
	clear_keys()
	if "inflate" in keys:
		tap(&"wr_inflate")
	if "jump" in keys:
		tap(&"wr_jump")
	interact("interact" in keys)
	if "shoot" in keys:
		for k in MOVE:
			if "aim_" + k.substr(3) in keys:
				Input.action_press(k)
		tap(&"wr_shoot")
		clear_keys()
	for k in MOVE:
		if k.substr(3) in keys:
			Input.action_press(k)

# Replay a promising prefix from the entrance, then vary jump timing, recoil and grip.
func controls(goal: Vector2, strategy: int, tick: int, skills: Array) -> Array:
	var delta := goal - Vector2(hero.body_rect().get_center())
	var right := delta.x >= 0
	var keys := []
	if absf(delta.x) > 3:
		keys.append("right" if right else "left")
	var style := strategy % 8
	# Later batches explore a run-up or alternate departure time.
	if strategy >= 8:
		var wait := int(strategy / 8) * 9
		if tick < wait:
			return ["left" if right else "right"] if strategy >= 16 else []
		tick -= wait
	if style == 0:
		if delta.y > 16 and not hero.drop_supports().is_empty():
			return ["down", "jump"]
		return keys
	if style == 1 and "puffer" in skills:
		if not hero.inflated:
			keys.append("inflate")
		if "shrimp" in skills and tick % 14 == 0:
			keys.append_array(["shoot", "aim_left" if right else "aim_right"])
			if absf(delta.x) < 96:
				keys.append("aim_down" if hero.gravity_sign > 0 else "aim_up")
		return keys
	if style in [5, 7]:
		if "octopus" in skills:
			keys.append_array(["cling", "up"])
		if tick % 32 == 0:
			keys.append("interact")
	var delay: int = [0, 22, 0, 10, 0, 8, 22, 16][style]
	if tick >= delay and (tick - delay) % 37 == 0:
		keys.append("jump")
	if "shrimp" in skills and style >= 3 and tick >= delay:
		if (tick - delay) % 37 == (0 if style == 4 else 14):
			keys.append("shoot")
			if style in [6, 7]:
				keys.append("aim_left" if right else "aim_right")
			else:
				keys.append("aim_down" if hero.gravity_sign > 0 else "aim_up")
	return keys

func attempt(job: Dictionary, strategy: int, prefix: Array) -> Dictionary:
	clear_keys()
	seed(1)
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = request.world
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	if not game.rooms.has(request.room):
		push_error("World does not contain " + request.room)
		game.free()
		return {}
	hero = game.player
	hero.shrimp_unlocked = "shrimp" in job.skills
	hero.octopus_unlocked = "octopus" in job.skills
	hero.puffer_unlocked = "puffer" in job.skills
	dead = false
	hero.died.connect(func(): dead = true)
	game.enter(request.room, job.spawn)
	var rect := Rect2(job.x, job.y, job.width, job.height)
	var result := {"status":"budget", "samples":[], "distance":1e9, "closest":0}
	var keys := []
	var origin = game.room
	for i in range(int(request.frames) + 1):
		await physics_frame
		if dead or game.death_pending:
			result.status = "death"
			break
		if (hero.shrimp_unlocked and "shrimp" not in job.skills
			or hero.puffer_unlocked and "puffer" not in job.skills
			or hero.octopus_unlocked and "octopus" not in job.skills):
			result.status = "ability_changed"
			break
		if game.current != request.room or not is_instance_valid(origin):
			result.destination = [game.current, game.entry]
			result.status = "reached" if job.door == result.destination else "other_exit"
			break
		var pos: Vector2 = hero.body_rect().get_center()
		var dist := pos.distance_to(rect.get_center())
		result.samples.append({"x":pos.x, "y":pos.y, "frame":i, "gravity":hero.gravity_sign,
			"floor":hero.is_on_floor(), "hearts":hero.half_hearts, "shots":hero.mimic_shot_seq,
			"entry":game.entry})
		if dist < result.distance:
			result.distance = dist
			result.closest = i
		if job.door.is_empty() and rect.has_point(pos):
			result.status = "reached"
			break
		if i == int(request.frames):
			break
		if i < prefix.size():
			keys = prefix[i]
		elif strategy < 0:
			break
		elif i < 5:
			keys = []
		else:
			keys = controls(rect.get_center(), strategy, i - maxi(5, prefix.size()), job.skills)
		result.samples.back().next_inputs = keys
		apply_keys(keys)
	clear_keys()
	interact(false)
	game.free()
	await process_frame
	return result

func inputs(result: Dictionary) -> Array:
	return result.samples.filter(func(s): return s.has("next_inputs")).map(func(s): return s.next_inputs)

func search(job: Dictionary) -> Dictionary:
	var best := {}
	var trials := []
	for n in int(request.attempts):
		var prefix := []
		if n >= 3 and n % 2 == 1:
			prefix = inputs(best).slice(0, maxi(0, best.closest - 5 - (n * 7) % 24))
		var trial := await attempt(job, n, prefix)
		if trial.is_empty():
			return {}
		trials.append({"strategy":n, "prefix":prefix.size(), "status":trial.status,
			"distance":trial.distance, "frames":trial.samples.size()})
		if trial.status == "reached":
			var check := await attempt(job, -1, inputs(trial))
			if check.get("status") == "reached":
				trial.verified = true
				best = trial
				break
			trials.back().status = "replay_failed"
			trial.status = "replay_failed"
		if best.is_empty() or trial.distance < best.distance:
			best = trial
	best.trials = trials
	return best

func run() -> void:
	request = JSON.parse_string(FileAccess.get_file_as_string("res://request.json"))
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	var results := []
	for job in request.jobs:
		results.append(await search(job))
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2).timeout
	var out := FileAccess.open("res://routes.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(results))
	out.close()
	print("WHALE_EXPLORE_DONE")
	quit()
