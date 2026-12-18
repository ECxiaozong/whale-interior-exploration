extends SceneTree
## @playthrough_test
## Enter each fixture at its normal spawn and use the game's action handling.
const MAIN := preload("res://scenes/main.tscn")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("JELLY_FEEDBACK_FAIL ", message)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func entity(kind: String, iid: String, x: int, y: int, values: Dictionary) -> Dictionary:
	var fields := []
	for key in values:
		fields.append({"__identifier": key, "__value": values[key]})
	return {"__identifier": kind, "iid": iid, "px": [x, y], "width": 16, "height": 16,
		"fieldInstances": fields}

func fixture(jelly_center: Vector2i, wall: bool) -> Dictionary:
	var terrain := []
	terrain.resize(32 * 18)
	terrain.fill(0)
	for x in 32:
		terrain[10 * 32 + x] = 1
	if wall:
		for y in range(5, 10):
			terrain[y * 32 + 8] = 1
	var entities := [
		entity("Spawn", "spawn", 100, 160, {"spawn_id": "start"}),
		{"__identifier": "ElectricJelly", "iid": "jelly",
			"px": [jelly_center.x, jelly_center.y], "width": 16, "height": 16, "__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "axis", "__value": "y"}, {"__identifier": "range_px", "__value": 0},
				{"__identifier": "speed", "__value": 0.0}]}
	]
	return {
		"pxWid": 512, "pxHei": 288, "worldX": 0, "worldY": 0,
		"fieldInstances": [
			{"__identifier": "act", "__value": 1}, {"__identifier": "bgm_track", "__value": "act1_mouth"},
			{"__identifier": "shader_id", "__value": 1}, {"__identifier": "mirror_y", "__value": -1},
			{"__identifier": "camera_mode", "__value": "lock"}],
		"layerInstances": [
			{"__identifier": "Terrain", "__cWid": 32, "__cHei": 18, "intGridCsv": terrain},
			{"__identifier": "Fluids", "__cWid": 32, "__cHei": 18, "intGridCsv": []},
			{"__identifier": "Entities", "entityInstances": entities}]
	}

func shoot(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = "wr_shoot"
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = MAIN.instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	var world := {
		"direct": fixture(Vector2i(136, 152), false),
		"guarded": fixture(Vector2i(136, 152), false),
		"near_miss": fixture(Vector2i(136, 130), false),
		"blocked": fixture(Vector2i(154, 152), true),
		"beyond": fixture(Vector2i(177, 152), false),
		"contact": fixture(Vector2i(136, 152), false)
	}
	for rid in world:
		world[rid].identifier = rid
	game._load_world(world)
	var player = game.player
	var zaps: Array[String] = []
	var audio := root.get_node("AudioManager")
	audio.effect_played.connect(func(id: String):
		if id == "electric_shock":
			zaps.append(id)
	)
	for id in ["direct", "guarded", "near_miss", "blocked", "beyond"]:
		game.enter(id, "start")
		player.shrimp_unlocked = true
		player.reverse_dash_aim = false
		player.facing = 1
		player._set_health(player.health_limit)
		player._invulnerable = 0.0
		await ticks(22)
		if id == "guarded":
			player._invulnerable = 0.5
		var hp: int = player.half_hearts
		var before_zaps := zaps.size()
		var shots := [0]
		var count_shot := func(_direction, _target, _recoil): shots[0] += 1
		player.shot_fired.connect(count_shot)
		shoot(true)
		await ticks(4)
		shoot(false)
		player.shot_fired.disconnect(count_shot)
		check(shots[0] == 1, "%s fixture must actually fire" % id)
		var arc := game.room.get_node_or_null("JellyShotCounterArc") as Line2D
		var jelly: Area2D = game.room.by_kind.ElectricJelly[0]
		if id == "direct":
			check(player.half_hearts == hp - 1, "direct visible shot causes half-heart feedback")
			check(arc != null and arc.points.size() == 6, "direct hit draws a return arc")
			check(float(jelly.get_meta("zap_left")) > 0.0, "direct hit visibly charges jelly")
			check(game.room.has_node("JellyShockBurst") and player.has_node("HeroShockArcs"),
				"direct hit draws jelly and hero sparks")
			check(player._shock_left > 0.0 and player.body_sprite.offset != Vector2.ZERO,
				"direct hit starts hero jitter")
			check(zaps.size() == before_zaps + 1, "direct hit plays one electric zap")
			var first_path := arc.points if arc else PackedVector2Array()
			var first_color: Color = player.body_sprite.modulate
			await ticks(3)
			check(is_instance_valid(arc) and arc.points != first_path, "counter-arc changes shape")
			check(player.body_sprite.modulate != first_color, "hero changes shock color")
		elif id == "guarded":
			check(arc != null and player.half_hearts == hp, "return arc may not bypass existing invulnerability")
		else:
			# ANTI_CHEESE: a near miss, obstructed ray, or out-of-range target may not hurt the player.
			check(player.half_hearts == hp and arc == null,
				"%s may not conduct (hp=%s, before=%s)" % [id, player.half_hearts, hp])
			if id in ["near_miss", "blocked"]:
				check(float(jelly.get_meta("zap_left")) > 0.0, "%s preserves existing ambient disturbance" % id)
		if id != "direct":
			check(zaps.size() == before_zaps and player._shock_left == 0.0,
				"%s does not trigger a damaging zap" % id)
		await ticks(30)
		check(player._shock_left == 0.0 and player.body_sprite.offset == Vector2.ZERO
			and player.body_sprite.modulate == Color.WHITE, "%s restores hero sprite" % id)
		check(not game.room.has_node("JellyShotCounterArc") and not game.room.has_node("JellyShockBurst")
			and not player.has_node("HeroShockArcs"), "%s removes transient shock nodes" % id)
		check(float(jelly.get_meta("zap_left")) <= 0.0, "%s finishes the jelly charge" % id)
	game.enter("contact", "start")
	player._set_health(player.health_limit)
	player._invulnerable = 0.0
	await ticks(16)
	var contact_hp: int = player.half_hearts
	var contact_zaps := zaps.size()
	var saw_impact := false
	Input.action_press("wr_right")
	for i in 22:
		await physics_frame
		if not saw_impact and player.half_hearts < contact_hp:
			saw_impact = true
			check(player._hitstop > 0 and player._shock_left > 0.0, "body contact starts hitstop and strobe")
			check(game.room.has_node("JellyShockBurst") and player.has_node("HeroShockArcs"),
				"body contact creates both shock effects")
	Input.action_release("wr_right")
	check(player.half_hearts == contact_hp - 2, "ordinary contact still costs one whole heart")
	check(saw_impact and zaps.size() == contact_zaps + 1, "body contact plays one electric zap")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.25, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orphans
	print("orphan_delta=", orphan_delta)
	check(orphan_delta == 0.0, "no orphan nodes after cleanup")
	if failures == 0:
		print("JELLY_FEEDBACK_PASS")
	quit(0 if failures == 0 else 1)
