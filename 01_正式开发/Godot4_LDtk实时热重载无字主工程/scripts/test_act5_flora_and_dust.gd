extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Flora := preload("res://scripts/act5_dream_flora_layer.gd")
const FORMAL := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failed = true
		printerr("ACT5_FLORA_DUST_FAIL ", message)
	return ok

func check_flora(room, hero) -> void:
	# Shift the terrain origin to catch a reflection computed in the wrong space.
	var raw := PackedInt32Array()
	raw.resize(32 * 16)
	for row in [0, 5, 10, 15]:
		for x in 32:
			raw[row * 32 + x] = 1
	raw[10 * 32 + 15] = 0
	raw[11 * 32 + 19] = 1
	var blocked: Array[Rect2] = [Rect2(0, 192, 64, 16)]
	var water: Array[Rect2] = [Rect2(64, 192, 64, 16)]
	var flora := Flora.new()
	room.add_child(flora)
	flora._rng.seed = 31337
	flora.configure(32, 16, raw, Vector2(0, 16), {}, hero, blocked, water, room)
	for plants in [flora._lilies, flora._boughs]:
		var uppers: Array = plants.filter(func(p): return not p.inv)
		var lowers: Array = plants.filter(func(p): return p.inv)
		if not check(not uppers.is_empty() and not lowers.is_empty(), "both sides grow flora independently"):
			continue
		var upper_xs: Array = uppers.map(func(p): return int(roundf(p.pos.x)))
		var lower_xs: Array = lowers.map(func(p): return int(roundf(p.pos.x)))
		check(upper_xs != lower_xs, "upper and lower flora are not mirror-symmetric copies")
		for u in uppers:
			check(u.pos.y < 144.0, "upper flora stays above mirror line")
			if u.has("ghost"):
				check(u.ghost, "upper flower is moon white")
			else:
				check(u.pos.y in [32.0, 112.0], "upper branches hang from ceiling")
		for l in lowers:
			check(l.pos.y > 144.0, "lower flora stays below mirror line")
			if l.has("ghost"):
				check(not l.ghost, "lower flower is crimson")
				if l.pos.y == 192.0:
					check(l.pos.x >= 128.0, "lower exclusion regions respected")
					check(int(l.pos.x / 16.0) not in [15, 19], "missing support or occupied cell skipped")
			else:
				check(l.pos.y in [176.0, 256.0], "lower branches grow up from bottom surface")
	var sample_lower: Dictionary = flora._lilies.filter(func(p): return p.inv)[0]
	flora.disturb(sample_lower.pos)
	flora._update_flowers(0.05)
	check(absf(float(sample_lower.lean)) > 0.01, "disturbing lower flower sways it independently")
	var count := flora._petals.size()
	check(count >= 2 and flora._petals[0].pos.x != flora._petals[1].pos.x, "independent dust starts")
	for pt in flora._petals:
		pt.pos = Vector2(80, 144 - pt.side)
		flora._advance(pt, 0.2, [])
		check((144 - pt.pos.y) * pt.side > 0 and not pt.landed, "recycle on own side")
		check(flora._ripples.back().side == pt.side, "ripple retains incoming color")
	check(flora._ripples.size() == count, "one ripple per barrier hit")
	flora.configure(32, 16, raw, Vector2(0, 16), {}, hero, [], [])
	check(not flora._lilies.is_empty() and flora._lilies.all(func(l): return not l.inv), "upright fallback")

func check_bridge_dust(room) -> void:
	var flora: Flora = room.cavern_decor.flora_layer()
	var platform := Node2D.new()
	platform.set_meta("size", Vector2(20, 4))
	room.add_child(platform)
	platform.hide()
	platform.add_to_group("invisible_platform")
	var surfaces := flora.collect_landing_surfaces(room)
	check(surfaces.any(func(s): return s.node == platform), "invisible group supplies a landing surface")
	platform.remove_from_group("invisible_platform")
	flora.register_surface_provider(func(): return [platform])
	platform.position = Vector2(40, 30)
	surfaces = flora.collect_landing_surfaces(room)
	check(surfaces.any(func(s): return s.node == platform and s.rect == Rect2(30, 28, 20, 4)), "live provider bounds")
	if not check(not room.brain_mirror.bridges.is_empty(), "authored mirror bridge"):
		return
	var pair = room.brain_mirror.bridges[0]
	for side: float in [1.0, -1.0]:
		var body: Node2D = pair.body(side)
		var candidates := surfaces.filter(func(s): return s.node == body)
		if not check(candidates.size() == 1, "each visible or invisible mirror body collected once"):
			continue
		var rect: Rect2 = candidates[0].rect
		var face := rect.position.y if side > 0 else rect.end.y
		var pt := {"side": side, "landed": false, "pos": Vector2(rect.get_center().x, face - side * 2),
			"spd": 100.0, "drift": 0.0, "phase": 0.0}
		flora._advance(pt, 0.2, surfaces)
		if not check(pt.landed and pt.node == body and pt.pos.y == face and pt.linger == 1.5, "first swept face catches dust"):
			continue
		var landed_pos: Vector2 = pt.pos
		body.position += Vector2(4, side)
		flora._advance(pt, 1.2, surfaces)
		check(pt.pos == landed_pos + Vector2(4, side) and is_equal_approx(pt.linger, 0.3), "ride through fade interval")
		flora._advance(pt, 0.31, surfaces)
		check(not pt.landed and pt.node == null and (flora._mirror_y - pt.pos.y) * side > 0, "release after 1.5s")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	# This visual fixture changes rooms within one tick. Keep its audio catalog silent.
	var audio := root.get_node("AudioManager")
	var catalog: Dictionary = audio.clips
	audio.clips = {}
	var game = MAIN.instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://" + FORMAL)
	root.add_child(game)
	game.watcher.set_process(false)
	if check(game.rooms.has("A5_22"), "formal mirror room loaded"):
		game.enter("A5_22")
		await physics_frame
		check_flora(game.room, game.player)
		check_bridge_dust(game.room)
	game.free()
	root.get_node("AudioManager").stop_all()
	audio.clips = catalog
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0.0, "orphan_delta=%s" % orphan_delta)
	if not failed:
		print("ACT5_FLORA_DUST_PASS orphan_delta=0")
	quit(1 if failed else 0)
