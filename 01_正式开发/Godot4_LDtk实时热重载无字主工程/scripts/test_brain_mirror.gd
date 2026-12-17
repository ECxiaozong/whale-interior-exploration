extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const FORMAT := preload("res://scripts/world_room_format.gd")
const SHOWCASE := "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"
const AXIS := 144.0
const W := 32
const H := 18

var game
var hero
var mirror
var fixture_dir: String
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("BRAIN_MIRROR_FAIL ", message)
		failed = true
	return ok

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func properties(values: Dictionary) -> Array:
	var result := []
	for key in values:
		result.append({"name": key, "value": values[key]})
	return result

func entity(id: int, kind: String, center: Vector2, size: Vector2, fields: Dictionary) -> Dictionary:
	return {"id": id, "type": kind, "x": center.x - size.x * 0.5, "y": center.y - size.y * 0.5,
		"width": size.x, "height": size.y, "properties": properties(fields)}

func write_json(name: String, value: Dictionary) -> void:
	var file := FileAccess.open(fixture_dir.path_join(name), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))

func make_fixture() -> String:
	var base := OS.get_environment("TMPDIR")
	if base.is_empty():
		base = OS.get_environment("TEMP")
	if base.is_empty():
		base = OS.get_user_data_dir()
	fixture_dir = base.path_join("brain_mirror_probe_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(fixture_dir) != OK:
		return ""
	write_json("fixture.tsj", {"tiles": [
		{"id": 0, "properties": properties({"terrain_kind": 1})},
		{"id": 1, "properties": properties({"fluid_kind": 6})},
		{"id": 2, "properties": properties({"terrain_kind": 5})},
	]})
	write_json("常用机关.tsj", {"tileoffset": {"x": 0, "y": 5}, "tiles": [
		{"id": 0, "imagewidth": 16, "imageheight": 21,
			"properties": properties({"mechanism_kind": "ToggleSwitch", "mechanism_variant": "mirror_flip", "body_height": 16})},
	]})
	var maps := []
	for room_id in ["Brain", "Other", "Flag", "NoAxis", "UpperRealm", "LowerOnly"]:
		var index := maps.size()
		var path: String = room_id + ".tmj"
		var cells: Array = []
		cells.resize(W * H)
		cells.fill(0)
		var fluids := cells.duplicate()
		if room_id == "NoAxis":
			fluids[8 * W + 10] = 2
		for x in range(W):
			if room_id == "UpperRealm" and x in [14, 15, 16, 17]:
				continue
			cells[(H - 1) * W + x] = 1
		if room_id == "LowerOnly":
			for x in range(W):
				if x in [14, 15, 16, 17]:
					continue
				cells[x] = 1
			for x in [6, 7, 8, 9]:
				cells[6 * W + x] = 3 # one_way platform
		cells[3 * W + 3] = 1
		if room_id == "Brain":
			for cx in [18, 19, 20]:
				cells[10 * W + cx] = 1
		var start := Vector2(82, 96) if room_id == "Brain" else (Vector2(112, 48) if room_id == "LowerOnly" else Vector2(368, 208))
		var objects := [entity(1, "Spawn", start, Vector2.ONE * 16, {"spawn_id": "start"})]
		if room_id == "Brain":
			objects.append_array([
				entity(2, "MirrorBridge", Vector2(96, 98.5), Vector2(96, 5), {"width_tiles": 6}),
				# Authored below the axis with travel on both axes.
				entity(3, "镜中桥", Vector2(240, 213.5), Vector2(112, 5),
					{"width_tiles": 7, "move_dx": 48.0, "move_dy": 20.0}),
				entity(4, "鲸脑翻面拉杆", Vector2(96, 88), Vector2.ONE * 16,
					{"channel": "flip", "lever_mode": "mirror_flip"}),
				entity(5, "ToggleSwitch", Vector2(96, 200), Vector2.ONE * 16,
					{"channel": "flip", "lever_mode": "mirror_flip"}),
				entity(6, "Spike", Vector2(60, 68), Vector2.ONE * 16, {"direction": "up"}),
				entity(7, "Crate", Vector2(271, 63), Vector2.ONE * 16, {"channel": "box"}),
				entity(8, "Crate", Vector2(352, 64), Vector2.ONE * 16, {"channel": "box"}),
				entity(9, "Act2Solid", Vector2(352, 209), Vector2(48, 12), {"surface": "hard_rough"}),
				entity(10, "Act2Solid", Vector2(410, 149), Vector2(32, 8), {"surface": "hard_rough"}),
				entity(11, "Act2Solid", Vector2(469, 147), Vector2(4, 8), {"surface": "hard_rough"}),
				entity(12, "Crate", Vector2(462, 135), Vector2.ONE * 16, {"channel": "line"}),
				entity(13, "Act2Solid", Vector2(352, 79), Vector2(48, 12), {"surface": "hard_rough"}),
				entity(14, "Orange", Vector2(176, 198), Vector2.ONE * 16, {"orange_id": "brain_test_orange"}),
				entity(15, "DecorProp", Vector2(96, 200), Vector2.ONE * 16, {"sprite": "shrine_pillar"}),
				entity(16, "Act2Solid", Vector2(156, 88), Vector2(16, 16), {"surface": "hard_rough"}),
				{"id": 17, "type": "ToggleSwitch", "x": 304, "y": 187, "width": 16, "height": 21,
					"gid": 0x40000000 | 10, "properties": properties({"channel": "flip", "lever_mode": "mirror_flip"})},
			])
		elif room_id == "UpperRealm":
			objects.append_array([
				entity(2, "Spawn", Vector2(256, 224), Vector2.ONE * 16, {"spawn_id": "from_lower"}),
				entity(3, "ExitDoor", Vector2(256, 280), Vector2(64, 16),
					{"direction": "down", "target_room": "LowerOnly", "target_spawn": "from_upper"}),
			])
		elif room_id == "LowerOnly":
			objects.append_array([
				entity(2, "Spawn", Vector2(256, 48), Vector2.ONE * 16, {"spawn_id": "from_upper"}),
				entity(3, "ExitDoor", Vector2(256, 8), Vector2(64, 16),
					{"direction": "up", "target_room": "UpperRealm", "target_spawn": "from_lower"}),
				entity(4, "Crate", Vector2(176, 80), Vector2.ONE * 16, {"channel": "lower_box"}),
				entity(5, "Orange", Vector2(320, 32), Vector2.ONE * 16, {"orange_id": "lower_only_orange"}),
			])
		else:
			objects.append(entity(7, "Crate", Vector2(208, 264), Vector2.ONE * 16, {"channel": "other"}))
			if room_id == "NoAxis":
				objects.append(entity(4, "ToggleSwitch", Vector2(96, 88), Vector2.ONE * 16,
					{"channel": "flip", "lever_mode": "mirror_flip"}))
		var room_props := {"id": room_id, "act": 5, "bgm_track": "act5_brain",
			"mirror_y": {"NoAxis": -1, "Flag": 144, "UpperRealm": -1, "LowerOnly": -1}.get(room_id, 9), "shader_id": 5,
			"brain_mirror": room_id in ["Flag", "NoAxis"]}
		if room_id == "UpperRealm":
			room_props["act5_realm"] = "upper"
		elif room_id == "LowerOnly":
			room_props["act5_realm"] = "lower"
		write_json(path, {"width": W, "height": H, "tilewidth": 16, "tileheight": 16,
			"tilesets": [{"firstgid": 1, "source": "fixture.tsj"}, {"firstgid": 10, "source": "常用机关.tsj"}],
			"properties": properties(room_props),
			"layers": [
				{"name": "地形墙体", "type": "tilelayer", "data": cells},
				{"name": "流体与风道", "type": "tilelayer", "data": fluids},
				{"name": "机关与实体", "type": "objectgroup", "objects": objects},
			]})
		maps.append({"fileName": path, "x": index * W * 16, "y": 0, "width": W * 16, "height": H * 16})
	write_json("fixture.world", {"maps": maps})
	return fixture_dir.path_join("fixture.world")

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var world := make_fixture()
	if not check(not world.is_empty(), "Could not create the test world directory"):
		quit(1)
		return
	game = MAIN.instantiate()
	game.save_enabled = false
	game.source_path = world
	root.add_child(game)
	game.watcher.set_process(false)
	hero = game.player
	if check(game.rooms.has_all(["Brain", "Other", "Flag", "NoAxis", "UpperRealm", "LowerOnly"]), "Tiled did not load the test world"):
		await test_mechanism()
		await test_lower_only_realm()
		await test_k13()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0.0, "orphan_delta=%s" % orphan_delta)
	for entry in DirAccess.get_files_at(fixture_dir):
		DirAccess.remove_absolute(fixture_dir.path_join(entry))
	DirAccess.remove_absolute(fixture_dir)
	if not failed:
		print("BRAIN_MIRROR_PASS orphan_delta=0")
	quit(1 if failed else 0)

func test_mechanism() -> void:
	game.enter("NoAxis")
	check(game.room.brain_mirror == null and game.room.mirror_y_px() == 128.0
		and hero.gravity_sign == 1.0, "inferred waterline must keep flip disabled")
	game.enter("Flag")
	check(game.room.brain_mirror != null and game.room.brain_mirror.axis_y == AXIS
		and hero.gravity_sign == -1.0, "flag alone activates with pixel axis; lower spawn starts inverted")
	game.enter("Other")
	await ticks(16)
	var other_box: Vector2 = game.room.entities["7"].position
	check(game.room.brain_mirror == null and hero.gravity_sign == 1.0 and not hero.body_sprite.flip_v, "room travel resets gravity")
	game.enter("Flag")
	game.enter("Brain")
	check(hero.gravity_sign == 1.0, "upper spawn resets gravity when arriving from another inverted room")
	mirror = game.room.brain_mirror
	if not check(mirror != null, "lever alone must activate the mirror"):
		return
	var fixture: Dictionary = game.rooms.Brain
	check(FORMAT.valid_level(fixture), "loaded Tiled data must pass the shared room schema")
	check(mirror.axis_y == AXIS and mirror.reflect(Vector2(70, 53)) == Vector2(70, 235), "mirror axis conversion")
	check(game.room.grid.solids.has(Rect2(48, 48, 16, 16)) and not game.room.grid.solids.has(Rect2(48, 224, 16, 16)),
		"authored wall must stay on one side")
	check(game.room.by_kind.Spike.size() == 1 and game.room.by_kind.Spike[0].position == Vector2(60, 68),
		"authored spike must stay on one side")
	check(game.picture.material == null, "water shader must leave independently authored sides visible")

	var still = mirror.bridges[0]
	var moving = mirror.bridges[1]
	await ticks(12)
	check_landing(still, 1.0)
	check_pair(still, 1.0)
	check_pair(moving, 1.0)
	check(mirror.light_alpha(1.0) >= 0.14 and mirror.light_alpha(1.0) <= 0.20
		and mirror.light_alpha(-1.0) == 0.0, "only the hero side gets mist")
	check(not mirror.has_method("bright_alpha"), "additive brightening removed")
	for child in mirror.get_children():
		if child is CanvasItem and child.material is CanvasItemMaterial:
			check(child.material.blend_mode != CanvasItemMaterial.BLEND_MODE_ADD, "no additive veil")
	var upper_lever = game.room.entities["4"]
	var lower_lever = game.room.entities["5"]
	var flipped_lever = game.room.entities["17"]
	check(not upper_lever.is_inverted() and lower_lever.is_inverted(), "lower-side lever must render inverted")
	check(flipped_lever.position.is_equal_approx(Vector2(312.0, 184.0)) and flipped_lever.is_inverted(),
		"vflipped mechanism stamp must align flush below ceiling")
	# Move upward from beneath the active face and verify the one-way direction.
	hero.position = Vector2(80, 115)
	hero.velocity = Vector2(0, -250)
	await ticks(8)
	check(hero.position.y < still.face(1.0).y and not hero.is_on_floor(), "upper bridge must pass actors from below")

	hero._respawn_at(Vector2(80, 78))
	await ticks(2)
	hero.position.x = 96.0
	pull(upper_lever)
	check(hero.gravity_sign == 1.0, "airborne lever interact must be ignored")
	await ticks(20)
	check_landing(still, 1.0)
	# Walking past the lever without pressing E must NOT flip!
	Input.action_press("wr_right")
	await ticks(8)
	Input.action_release("wr_right")
	check(hero.gravity_sign == 1.0, "walking past lever without pressing E must NOT flip")
	hero.position.x = 96.0
	await ticks(2)
	await maybe_shot("upper")
	var feet_before: Vector2 = hero.position
	var crates_before := crate_positions()
	pull(upper_lever)
	check(hero.position == mirror.reflect(feet_before) and hero.gravity_sign == -1.0
		and hero.up_direction == Vector2.DOWN and hero.body_sprite.flip_v, "grounded E interact reflects feet and inverts gravity")
	check(hero.body_rect().position.y >= hero.position.y and hero.body_rect().end.y > hero.position.y + 12.0,
		"inverted collider extends below feet")
	check_crates_stayed(crates_before)
	check_pair(still, -1.0)
	check_pair(moving, -1.0)
	mirror._process(0.15)
	check(is_equal_approx(mirror.shade_side, 0.0), "halfway through 0.30s flip")
	check(mirror.light_alpha(1.0) > 0.0 and mirror.light_alpha(-1.0) > 0.0, "shade must crossfade after flip")
	mirror._process(0.15)
	check(mirror.light_alpha(1.0) == 0.0, "crossfade completes at 0.30s")
	await ticks(20)
	check_landing(still, -1.0)
	await maybe_shot("lower")
	check(mirror.light_alpha(-1.0) >= 0.14 and mirror.light_alpha(-1.0) <= 0.20
		and mirror.light_alpha(1.0) == 0.0, "mist settles on the lower side")
	var jump := InputEventAction.new()
	jump.action = "wr_jump"
	jump.pressed = true
	hero.handle_action(jump)
	await ticks(3)
	check(hero.velocity.y > 0 and hero.position.y > still.face(-1.0).y + 2.0 and not hero.is_on_floor(),
		"inverted jump must move away from lower ceiling")
	hero.position = Vector2(80, 170)
	hero.velocity = Vector2(0, 250)
	await ticks(8)
	check(hero.position.y > still.face(-1.0).y and not hero.is_on_floor(), "lower bridge must pass actors from above")

	await check_moving(moving, -1.0)
	var movable = game.room.entities["7"]
	movable.position = moving.face(-1.0) + Vector2(31.0, 8.0)
	mirror.set_crate_side(movable, -1.0)
	await ticks(4)
	var box_local: Vector2 = movable.position - moving.face(-1.0)
	var last_face: Vector2 = moving.face(-1.0)
	await ticks(16)
	check(moving.face(-1.0).distance_to(last_face) > 2.0 and
		(movable.position - moving.face(-1.0)).distance_to(box_local) < 0.3,
		"inverted crate must travel with its moving bridge")

	await test_inverted_push()

	# Walking past lower lever without pressing E must NOT flip; pressing E flips back.
	hero._respawn_at(Vector2(82, still.face(-1.0).y + 4.0))
	await ticks(12)
	Input.action_press("wr_right")
	await ticks(12)
	Input.action_release("wr_right")
	check(hero.gravity_sign == -1.0 and hero.position.y > AXIS, "walking past lower lever without E must NOT flip")
	hero.position.x = 96.0
	await ticks(2)
	pull(lower_lever)
	check(hero.gravity_sign == 1.0 and hero.position.y < AXIS, "pressing E at lower lever flips back")
	mirror.apply_side(-1.0, true)
	hero._respawn_at(Vector2(312.0, 180.0))
	await ticks(8)
	check(hero.is_on_floor() and absf(hero.position.y - 176.0) < 0.3 and flipped_lever.can_interact(hero)
		and flipped_lever.interact_now(hero) and hero.gravity_sign == 1.0 and hero.position.y < AXIS,
		"vflipped lever interacts cleanly when grounded on ceiling")
	await check_moving(moving, 1.0)
	await test_line()
	await test_rules_and_octopus()
	game.enter("Other")
	check(game.room.entities["7"].position.is_equal_approx(other_box), "flip mutated another room's crate snapshot")
	game.enter("Brain")
	game.enter("Flag")
	game.reset_save_and_restart()
	check(hero.gravity_sign == 1.0, "restart restores gravity from first room spawn")

func pull(lever) -> void:
	lever.interact_now(hero)

func maybe_shot(tag: String) -> void:
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--shot-prefix")
	if idx < 0 or idx + 1 >= args.size():
		return
	for _i in range(4):
		await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(args[idx + 1] + "_" + tag + ".png")

func crate_positions() -> Dictionary:
	var records := {}
	for box in game.room.by_kind.Crate:
		records[box.get_meta("iid")] = box.position
	return records

func check_crates_stayed(positions: Dictionary) -> void:
	for box in game.room.by_kind.Crate:
		var before: Vector2 = positions[box.get_meta("iid")]
		check(box.position.is_equal_approx(before), "unattached crate must stay in original spot")

func check_pair(pair, side: float) -> void:
	var active: StaticBody2D = pair.body(side)
	var other: StaticBody2D = pair.body(-side)
	check(active.collision_layer & hero.collision_mask != 0 and other.collision_layer & hero.collision_mask == 0,
		"only active face should collide with the player")
	var expected_side: float = pair.initial_side if side == mirror.initial_player_side else -pair.initial_side
	check(mirror.bridge_reflection(pair).is_equal_approx(pair.face(expected_side))
		and (mirror.bridge_reflection(pair).y - AXIS) * expected_side < 0.0,
		"reflection must show on authored side initially and opposite side when flipped")

func check_landing(pair, side: float) -> void:
	check(hero.is_on_floor() and absf(hero.position.y - pair.face(side).y) < 0.5, "failed to land on face %s at %s" % [pair.face(side), hero.position])

func check_moving(pair, side: float) -> void:
	var face: Vector2 = pair.face(side)
	hero._respawn_at(face - Vector2(22.0, side * 5.0))
	await ticks(14)
	check_landing(pair, side)
	var origin: Vector2 = pair.face(side)
	var offset: Vector2 = hero.position - origin
	for i in range(24):
		await physics_frame
		check_pair(pair, side)
	check_landing(pair, side)
	check(pair.face(side).distance_to(origin) > 2.0 and (hero.position - pair.face(side)).distance_to(offset) < 0.3,
		"moving bridge did not carry hero on side %s" % side)
	check(pair.upper.get_meta("step_pulse") > 0.1, "active face missing step pulse")

func test_inverted_push() -> void:
	var box = game.room.entities["8"]
	box.position = Vector2(352, 223.0)
	mirror.set_crate_side(box, -1.0)
	hero._respawn_at(Vector2(330, 215))
	await ticks(6)
	var before: Vector2 = box.position
	Input.action_press("wr_right")
	await ticks(12)
	Input.action_release("wr_right")
	check(hero.is_on_floor() and hero.gravity_sign == -1.0 and box.position.x > before.x + 5.0
		and absf(box.position.y - before.y) < 0.2 and absf(box.position.y - 223.0) < 0.3,
		"player should push an inverted crate that is held to a ceiling by upward gravity")

func test_line() -> void:
	hero._respawn_at(Vector2(410, 145))
	mirror.apply_side(1.0, true)
	await ticks(18)
	if not check(game.room.brain_mirror == mirror and hero.is_on_floor()
			and hero.body_rect().end.y >= AXIS and hero.gravity_sign == 1.0,
			"grounded player touching line on a platform must stay safe"):
		return
	var box = game.room.entities["12"]
	box.position = Vector2(462, 135)
	hero._box_fall[box] = 0.0
	mirror.set_crate_side(box, 1.0)
	await ticks(4)
	hero._respawn_at(Vector2(455, box.position.y + 8.0))
	mirror.apply_side(-1.0, true)
	await ticks(18)
	if not check(game.room.brain_mirror == mirror and hero.is_on_floor()
			and hero.body_rect().position.y <= AXIS and hero.gravity_sign == -1.0,
			"grounded player touching line on a crate must stay safe"):
		return
	hero._respawn_at(Vector2(82, 96))
	box.position = Vector2(490, 132)
	mirror.set_crate_side(box, 1.0)
	for i in range(20):
		var previous: Vector2 = box.position
		await physics_frame
		if not check(is_instance_valid(box) and box.position.distance_to(previous) < 6.0,
				"crate must cross normally without teleport or despawn"):
			return
		if box.position.y > AXIS:
			break
	await ticks(1)
	check(box.position.y > AXIS and box.get_meta("gravity_sign") == -1.0,
		"crate continues into lower side, where gravity points up")
	# Cross the axis while airborne: lose 1 full heart (2 half-hearts) and return to last_safe;
	# puffer inflation does not reduce damage; lethal hit respawns at the checkpoint.
	hero._set_health(hero.health_limit)
	hero._invulnerable = 0.0
	hero._respawn_at(Vector2(312, 176))
	await ticks(6)
	var saved_safe: Vector2 = hero.last_safe
	check(saved_safe.distance_to(Vector2(312, 176)) < 1.0, "safe floor recorded before red-line hit")
	hero._respawn_at(Vector2(180, 153))
	hero.velocity.y = -320.0
	await ticks(4)
	check(not game.death_pending and hero.half_hearts == hero.health_limit - 2 and hero.gravity_sign == -1.0
		and hero.position.distance_to(saved_safe) < 1.0,
		"non-lethal red-line crossing must deal 1 full heart and return to last_safe")
	hero._set_health(hero.health_limit)
	hero._invulnerable = 0.0
	hero.puffer_unlocked = true
	hero._respawn_at(Vector2(180, 146))
	hero._set_size(true)
	hero.velocity.y = -320.0
	await ticks(12)
	check(not game.death_pending and hero.half_hearts == hero.health_limit - 2 and not hero.inflated
		and hero.gravity_sign == -1.0 and hero.position.distance_to(saved_safe) < 1.0,
		"inflated puffer must also take 1 full heart from red-line crossing and return to last_safe")
	hero._invulnerable = 0.0
	hero._respawn_at(Vector2(180, 153))
	hero.velocity.y = -320.0
	await ticks(12)
	check(not game.death_pending and hero.half_hearts == hero.health_limit and hero.gravity_sign == 1.0
		and hero.position.distance_to(hero.room_spawn) < 1.0,
		"lethal red-line crossing must kill and respawn at checkpoint")

func test_rules_and_octopus() -> void:
	mirror = game.room.brain_mirror
	var still = mirror.bridges[0]
	var upper_lever = game.room.entities["4"]
	var lower_lever = game.room.entities["5"]
	var spike = game.room.entities["6"]
	var crate = game.room.entities["7"]
	var other = game.room.entities["8"]
	var orange = game.room.entities["14"]
	hero.octopus_unlocked = true

	var orange_origin: Vector2 = orange.position
	orange.position = Vector2(96, 200)
	hero._respawn_at(Vector2(96, 96))
	await ticks(4)
	check(not upper_lever.interact_now(hero) and hero.gravity_sign == 1.0 and hero.position.y < AXIS,
		"uncollected orange at target must block flip")
	game.room.disable(orange)
	await ticks(2)
	check(upper_lever.interact_now(hero) and hero.gravity_sign == -1.0,
		"collected orange must not block flip")
	await ticks(4)
	lower_lever.interact_now(hero)
	orange.position = orange_origin

	var spike_origin: Vector2 = spike.position
	spike.position = Vector2(96, 200)
	hero._respawn_at(Vector2(96, 96))
	await ticks(4)
	check(not upper_lever.interact_now(hero) and hero.gravity_sign == 1.0,
		"spike at target must block flip")
	spike.position = spike_origin

	crate.position = Vector2(96, 200)
	mirror.set_crate_side(crate, -1.0)
	hero._box_fall[crate] = 0.0
	await ticks(4)
	check(not upper_lever.interact_now(hero) and hero.gravity_sign == 1.0,
		"unattached crate at target must block flip")

	other.position = Vector2(352, 64)
	mirror.set_crate_side(other, 1.0)
	crate.position = Vector2(114, 88)
	mirror.set_crate_side(crate, 1.0)
	hero._box_fall[crate] = 0.0
	hero._respawn_at(Vector2(99, 96))
	await ticks(4)
	Input.action_press("wr_cling")
	await ticks(3)
	check(hero._hat and mirror.attached_crate() == crate, "octopus cling attaches adjacent crate")
	var other_before: Vector2 = other.position
	check(upper_lever.interact_now(hero) and hero.gravity_sign == -1.0
		and crate.position.is_equal_approx(Vector2(114, 200)) and crate.get_meta("gravity_sign") == -1.0
		and mirror.attached_crate() == crate and other.position.is_equal_approx(other_before),
		"clung crate flips and stays gripped while other crates stay put")
	Input.action_release("wr_cling")
	await ticks(2)

	crate.position = Vector2(142.2, 202)
	mirror.set_crate_side(crate, -1.0)
	hero._box_fall[crate] = 0.0
	await ticks(2)
	hero._respawn_at(Vector2(126.0, still.face(-1.0).y + 4.0))
	await ticks(10)
	Input.action_press("wr_cling")
	await ticks(3)
	check(hero.is_on_floor() and mirror.attached_crate() == crate and not mirror.flip()
		and hero.gravity_sign == -1.0 and hero.position.y > AXIS and crate.position.y > AXIS,
		"blocked held crate keeps both hero and crate on original side")

	crate.position = Vector2(140.2, 200)
	await ticks(1)
	hero._respawn_at(Vector2(124.5, still.face(-1.0).y + 4.0))
	await ticks(10)
	check(hero.is_on_floor() and mirror.attached_crate() == crate and mirror.flip()
		and hero.gravity_sign == 1.0 and hero.position.y < AXIS
		and crate.position.y < AXIS and mirror.attached_crate() == crate,
		"flush edge contact must allow flip")
	await ticks(10)
	check(hero.is_on_floor() and mirror.flip() and hero.gravity_sign == -1.0, "flip back to lower side")
	await ticks(10)
	Input.action_release("wr_cling")
	crate.position = Vector2(142.2, 200)
	await ticks(3)
	check(hero.is_on_floor() and mirror.flip() and hero.gravity_sign == 1.0 and hero.position.y < AXIS and crate.position.y > AXIS,
		"after releasing blocked crate hero flips alone")

	mirror.apply_side(-1.0, true)
	hero._respawn_at(Vector2(200, 255.9))
	await ticks(2)
	Input.action_press("wr_cling")
	Input.action_press("wr_right")
	await ticks(10)
	check(hero._surface_dir == Vector2.DOWN and hero.position.x > 202.0 and hero.facing != 0,
		"inverted gravity octopus cling crawls horizontally with non-zero facing")
	Input.action_release("wr_right")
	Input.action_release("wr_cling")
	await ticks(2)

func test_lower_only_realm() -> void:
	game.enter("UpperRealm")
	await ticks(2)
	check(game.room.brain_mirror == null and hero.gravity_sign == 1.0,
		"upper-only act5_realm keeps normal gravity and no brain_mirror")
	game.enter("LowerOnly")
	await ticks(36)
	var bm = game.room.brain_mirror
	check(bm != null and bm.lower_only and bm.get_node_or_null("MirrorSurface") == null,
		"act5_realm=lower activates lower_only brain_mirror without MirrorSurface")
	check(hero.gravity_sign == -1.0 and hero.up_direction == Vector2.DOWN and hero.body_sprite.flip_v,
		"lower_only room spawns player with inverted gravity and flipped sprite")
	check(hero.is_on_floor() and absf(hero.position.y - 16.0) < 1.0,
		"lower_only player falls upward onto ceiling")
	check(not bm.flip(), "lower_only room disables mirror flip")
	var box: CharacterBody2D = game.room.entities["4"]
	check(box.get_meta("gravity_sign") == -1.0 and box.position.y < 32.0,
		"lower_only crate falls upward with inverted gravity (y=%s)" % box.position.y)
	var orange: Node2D = game.room.entities["5"]
	var orange_art := orange.get_node_or_null("Art") as Sprite2D
	check(orange.get_meta("mirror_inverted", false) and orange_art != null and orange_art.flip_v and absf(orange.position.y - 24.0) < 1.0,
		"lower_only props invert and snap to ceiling")
	# Jump downward away from ceiling.
	hero._respawn_at(Vector2(128.0, 16.0))
	await ticks(4)
	var jump := InputEventAction.new()
	jump.action = "wr_jump"
	jump.pressed = true
	hero.handle_action(jump)
	var peak_y: float = hero.position.y
	for _i in range(16):
		await physics_frame
		peak_y = maxf(peak_y, hero.position.y)
	check(peak_y > 40.0, "lower_only jump moves downward away from ceiling (peak_y=%s)" % peak_y)
	# Place below one-way platform (row 6: y=96..112, inverted surface at y=110) and let anti-gravity pull player up onto it.
	hero._respawn_at(Vector2(128.0, 140.0))
	await ticks(24)
	check(hero.is_on_floor() and hero.position.y > 100.0 and hero.position.y < 116.0,
		"lower_only one-way platform catches inverted player on its underside")
	# Moving near y=0 (top doorway) must NOT trigger mirror_axis damage.
	var hp_before: int = hero.half_hearts
	hero.position = Vector2(256.0, 4.0)
	hero.velocity = Vector2(0.0, -40.0)
	check(not bm.hit_axis(8.0) and hero.half_hearts == hp_before,
		"lower_only room has no lethal mirror_axis")
	# Vertical doorway transition UpperRealm -> LowerOnly -> UpperRealm.
	game.enter("UpperRealm")
	await ticks(2)
	game.enter("LowerOnly", "from_upper", false, Vector2.DOWN, Vector2.ZERO)
	await ticks(2)
	check(hero.gravity_sign == -1.0 and hero.velocity.y > 0.0,
		"downward doorway into lower_only sets inverted gravity and downward entry launch")
	game.enter("UpperRealm", "from_lower", false, Vector2.UP, Vector2.ZERO)
	await ticks(2)
	check(game.room.brain_mirror == null and hero.gravity_sign == 1.0 and not hero.body_sprite.flip_v,
		"returning upward to UpperRealm restores normal gravity")

func test_k13() -> void:
	game.watcher.watch(ProjectSettings.globalize_path("res://" + SHOWCASE))
	if not check(game.rooms.has("K13"), "K13 reference world did not load"):
		return
	game.enter("K13")
	await process_frame
	var room = game.room
	var bridge: StaticBody2D = room.by_kind.MirrorBridge[0]
	var size: Vector2 = bridge.get_meta("size")
	var top := bridge.position.y - size.y * 0.5
	hero._respawn_at(Vector2(bridge.position.x, top - 4.0))
	await ticks(20)
	check(room.brain_mirror == null and hero.gravity_sign == 1.0 and game._effective_shader_id() == 5
		and game._mirror_overlay.visible and room.mirror_y_px() == 192.0 and bridge.collision_layer == 1
		and hero.is_on_floor() and absf(hero.position.y - top) < 0.2 and bridge.get_meta("step_pulse") > 0.1,
		"legacy K13 keeps the invisible upper bridge and water reflection")
