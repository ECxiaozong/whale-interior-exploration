extends SceneTree
## No flags are inserted by the test. Contacts use the active World2D and production signals.
const MAIN := preload("res://scenes/main.tscn")
const DT := 1.0 / 60.0
var game
var failures: Array[String] = []
var checked := {}
var finishing := false
var crossings := {}
var initial_orphans := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, detail: String) -> bool:
	if not condition:
		push_error(detail)
		failures.append(detail)
	return condition

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func player():
	return game.room.get_node("Player")

func place(feet: Vector2) -> void:
	player()._respawn_at(feet)

func touch(node: Area2D) -> void:
	place(node.global_position + Vector2(0,8))
	await ticks(5)

func walk_door(to: String) -> bool:
	var origin: String = game.room_id
	var door = game.room.get_node_or_null("Doors/Door_"+to)
	if not check(door != null and game.eligible(door.edge),origin+" gate closed: "+to):
		return false
	await touch(door)
	crossings[origin+"/"+to] = true
	if to == "SEA":
		return check(game.ending and is_instance_valid(game.coast),"SEA coast instantiated")
	if not check(game.room_id == to,origin+" door contact failed: "+to):
		return false
	var marker := game.room.get_node("Entries/From_"+origin) as Marker2D
	return check(player().room_spawn.is_equal_approx(marker.global_position),
		"%s → %s paired arrival" % [origin,to])

func floor_check() -> void:
	var p = player()
	var terrain := game.room.get_node("Terrain") as TileMapLayer
	check(p.is_on_floor() and p.cfg.simulation_hz == 60 and absf(p.velocity.y)<0.1,
		game.room_id+" calibrated player failed to land")
	for dx in [-7.5, 0.0, 7.5]:
		var foot: Vector2 = p.global_position + Vector2(dx,0)
		var hit := physics_probe(foot+Vector2.UP*6,foot+Vector2.DOWN*12)
		check(hit.get("collider") == terrain,game.room_id+" missing TileMapLayer support")
		if hit.has("position"):
			check(absf(hit.position.y-foot.y)<0.6,game.room_id+" floor penetration")
	check(terrain.get_used_rect().size == game.room.room_size,game.room_id+" engine tile bounds")
	checked[game.room_id] = true

func physics_probe(a: Vector2,b: Vector2) -> Dictionary:
	var p = player()
	var q := PhysicsRayQueryParameters2D.create(a,b,15,[p.get_rid()])
	return p.get_world_2d().direct_space_state.intersect_ray(q)

func shoot(target: StaticBody2D) -> void:
	# Use the calibrated raycast. Only the aim is supplied by the harness.
	var p = player()
	place(target.position+Vector2(24,10))
	await ticks(3)
	p._shot_aim = Vector2.LEFT
	await ticks(5)

func pull(anchor: StaticBody2D) -> void:
	var p = player()
	place(anchor.position+Vector2(16,10))
	await ticks(4)
	# Run the same grip and fire steps as the Shift+LMB physics tick.
	p._hat = true
	p._update_grip()
	check(p._grip == anchor,game.room_id+" physically grip the hard anchor")
	check(anchor.collision_layer != 0,game.room_id+" grip alone keeps latch closed")
	p._fire(Vector2.DOWN,false,DT)
	await ticks(5)
	check(not anchor.visible and anchor.collision_layer == 0,game.room_id+" recoil removes anchor")

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)

func check_scenery(i: int) -> void:
	var room = game.room
	for layer in ["Far","Mid","Near"]:
		var parallax := room.get_node("Interior/"+layer) as Parallax2D
		var plate := parallax.get_node("Plate") as Sprite2D
		check(plate.texture.get_size() == Vector2(320,180) and
			("/act%d_" % int(room.data.act)) in plate.texture.resource_path, room.room_id+" "+layer)
	for animal in room.get_node("Ecology").get_children():
		check(animal.is_playing(), room.room_id+" live ecology")
	if i >= 22 and i <= 26:
		var eye = room.get_node("Interior/Gaze/AbyssEye")
		var original: Vector2 = player().global_position
		for side in [-1,1]:
			player().global_position = eye.to_global(Vector2(96*side,0))
			eye._process(0.0)
			check(eye.target == player() and eye.pupil.position.x == side*8, "Eye tracks player")
		player().global_position = original
	if i == 26:
		var mirror := room.get_node("Mirror") as Node2D
		for animal in ["Octopus","Puffer","Shrimp"]:
			var living = mirror.get_node("Spirit"+animal)
			var bones = mirror.get_node("Remains"+animal)
			check(living.position.y < 0 and bones.position == living.position*Vector2(1,-1)
				and living.animation == &"idle" and bones.animation == &"skeleton_idle", "Mirror "+animal)
	if i >= 27:
		check(is_instance_valid(room.ghost) and room.ghost.segments.size() == 5, room.room_id+" pursuit")

func solve_plates() -> void:
	var r = game.room
	var box: CharacterBody2D
	for prop in r.get_node("Mechanisms").get_children():
		if prop.is_in_group("bone_box"):
			box = prop
	var aim := Vector2.LEFT if game.room_id == "R29" else Vector2.RIGHT
	var initial := box.position
	place(initial - aim*16 + Vector2.DOWN*8)
	await ticks(3)
	player()._shot_aim = aim
	await ticks(21)
	check((box.position.x-initial.x)*aim.x > 44, game.room_id+" shot slides crate to B")
	check(r.plates_latched, game.room_id+" recoil onto A locks both plates")

func dissolve_salt() -> void:
	var r = game.room
	var salt := r.get_node("Mechanisms/Salt") as CharacterBody2D
	var low: float = r.acid.position.y + r.acid.get_meta("surface_y")
	place(salt.position + Vector2(-16,8))
	await ticks(3)
	player()._shot_aim = Vector2.RIGHT
	await ticks(100)
	check(not salt.visible and r.acid.released and r.acid.rise == 1.0, "Salt dissolves and raises acid")
	check(is_equal_approx(low-32,r.acid.position.y+r.acid.get_meta("surface_y")), "Two-tile rise")

func inspect_brittle() -> void:
	var bone := game.room.get_node("Mechanisms/BrittleBone") as StaticBody2D
	place(bone.position + Vector2.UP*4)
	await ticks(12)
	check(bone.get_node("Art").phase == 1, "Landing cracks the bone")
	await ticks(23)
	check(bone.collision_layer == 0 and player().position.y > bone.position.y,
		"Player falls through collapsed bone")
	await ticks(126)
	check(bone.collision_layer == 1 and bone.get_node("Art").phase == 0, "Bone regenerates")

func main_route() -> void:
	for i in range(1,31):
		var id := "R%02d" % i
		if not check(game.room_id == id,"Expected sequential loaded scene "+id):
			return
		await ticks(13)
		floor_check()
		check_scenery(i)
		var r = game.room
		var p = player()
		var bgm: String = game.blueprint.chase_bgm if game.reverse else r.data.bgm
		check(game.audio.current_track == bgm.get_file().get_basename(),id+" BGM")
		var stations := r.get_node("Stations") as Node2D
		if stations.has_node("Altar"):
			await touch(stations.get_node("Altar"))
			check(game.last_altar == r.data.economy.altar_id,id+" altar contact")
			check(game.altars[game.last_altar] == ("红" if game.reverse else "白"),id+" altar state")
		if stations.has_node("Gift"):
			await touch(stations.get_node("Gift"))
			check(game.stage == game.GIFTS.find(r.data.grant),id+" acquired ability")
		if stations.has_node("Orange"):
			await touch(stations.get_node("Orange"))
			check(game.oranges.has(id) and not stations.get_node("Orange").visible,id+" collected orange")
		if i == 1:
			check(not game.eligible(r.get_node("Doors/Door_R02").edge),"R01 latch starts closed")
			var dock := r.get_node("Bays/Bay01") as Marker2D
			place(Vector2(dock.position.x,r.get_node("Entries/Start").position.y))
			key(KEY_W)
			check(p.position.distance_to(dock.position)<2,"W reaches the measured takeoff")
		if i in [8,10]:
			await solve_plates()
		if i == 9:
			await dissolve_salt()
		if i == 21:
			await inspect_brittle()
		if i == 20 or i == 30:
			if i == 30:
				await touch(r.get_node("Doors/Door_SEA"))
				check(not game.ending,"SEA locked before anchor")
				await shoot(stations.get_node("Target"))
				check(not game.has_flag("裂齿已破"),"May not break teeth before anchor")
			await pull(stations.get_node("Anchor"))
			if i == 30:
				check(not game.eligible(r.get_node("Doors/Door_SEA").edge),"Anchor alone cannot open SEA")
				await shoot(stations.get_node("Target"))
				check(game.has_flag("裂齿已破"),"Ray broke exposed tooth")
		elif i == 26:
			check(not game.reverse,"Outward phase before core")
			await shoot(stations.get_node("Target"))
			check(r.get_node("Mirror").reflected and r.get_node("Mirror/RemainsShrimp").animation == &"skeleton_reveal",
				"Brain impact reveals remains")
			check(game.reverse and is_instance_valid(r.ghost) and r.get_node("SideSection").scale.y < 0,
				"R26 impact mirrors the room and starts the chase")
		else:
			for station in stations.get_children():
				if station is Area2D and station.role == "event":
					await touch(station)
					if station.get_meta("flag") == "断后":
						check(r.get_node("Holdout").visible and r.ghost.held_left > 0 and
							p.shrimp_unlocked and p.puffer_unlocked and p.octopus_unlocked, id+" spirit hold")
						if i == 27:
							var held_at: Vector2 = r.ghost.position
							await ticks(24)
							check(r.ghost.position == held_at, "Octopus stops the whale")
							await ticks(60)
							check(not r.get_node("Holdout").visible and r.ghost.position != held_at,
								"Pursuit resumes after the spirit leaves")
		if i == 1:
			place(r.get_node("Entries/Start").position)
			await ticks(12)
			var before: float = p.global_position.y
			p._jump_requested = true
			await ticks(5)
			check(p.position.y < before-4,"Space uses calibrated jump")
		if i == 2:
			if not await walk_door("R01"): return
			await touch(game.room.get_node("Stations/Switch0"))
			if not await walk_door("R02"): return
			check(not game.room.get_node("Stations/Orange").visible,"Revisit preserves orange")
			await touch(game.room.get_node("Stations/Switch0"))
		var target := "SEA" if i == 30 else "R%02d" % (i+1)
		if not await walk_door(target):
			return

func review_tools() -> void:
	for i in range(1,31):
		key(KEY_M)
		var id := "R%02d" % i
		if not check(paused and game.hud.buttons.size() == 30, "M shows thirty selectable rooms"):
			return
		game.hud.buttons[id].pressed.emit()
		await ticks(3)
		check(not paused and game.room_id == id,"Map click "+id)
	key(KEY_TAB)
	check(paused and game.hud.card.get_child(0).get_child_count() == 14,"Tab shows all seven answers")
	key(KEY_TAB)
	key(KEY_G)
	check(game.room.get_node("Grid").visible,"16px ruler")
	key(KEY_F3)
	check(not player().octopus_unlocked and not player().puffer_unlocked and not player().shrimp_unlocked,"F3 clears gifts")
	key(KEY_F2)
	check(player().octopus_unlocked and player().puffer_unlocked and player().shrimp_unlocked,"F2 grants gifts")
	game.teleport("R27")
	key(KEY_P)
	check(not game.reverse and not is_instance_valid(game.room.ghost),"P returns to outward phase")
	key(KEY_P)
	check(game.reverse and is_instance_valid(game.room.ghost),"P enables pursuit")
	# Walk all three high forks, including physical contact at each old room's return exit.
	for pair in [["R20","R28"],["R15","R29"],["R09","R30"]]:
		if game.room_id == "R29":
			await solve_plates()
		for station in game.room.get_node("Stations").get_children():
			if station is Area2D and station.role == "event":
				await touch(station)
		if not await walk_door(pair[0]): return
		if not await walk_door(pair[1]): return
		await ticks(8)
		floor_check()

func remaining_doors() -> void:
	for spec in game.blueprint.rooms:
		for edge in spec.exits:
			if crossings.has(str(spec.id)+"/"+str(edge.to)):
				continue
			game.teleport(spec.id)
			if game.reverse != (edge.phase == "归途"):
				key(KEY_P)
			await ticks(3)
			if not await walk_door(edge.to):
				return
	check(crossings.size() == 57,"Physics contact with all 57 directed doors")

func check_patterns(expected: float) -> void:
	for layer in game.room.get_children():
		if layer is TileMapLayer:
			var material := layer.material as ShaderMaterial
			check(material.shader.resource_path.ends_with("colorblind_pattern_overlay.gdshader") and
				is_equal_approx(material.get_shader_parameter("strength"), expected), "C toggles "+str(layer.name))

func rich_controls() -> void:
	game.teleport("R14")
	check_patterns(0)
	key(KEY_C)
	check_patterns(1)
	game.teleport("R11")
	check_patterns(1)
	key(KEY_C)
	check_patterns(0)
	var pad = game.controls
	pad.override_device(0, pad.XBOX)
	for i in 8:
		var aim := Vector2.RIGHT.rotated(i*TAU/8)
		check(pad.aim_from_sticks(Vector2.ZERO,aim).is_equal_approx(aim), "Right-stick sector")
	key(KEY_J)
	check(pad.single_stick and pad.aim_from_sticks(Vector2.UP,Vector2.DOWN).is_equal_approx(Vector2.UP), "Left-stick aim")
	key(KEY_J)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_START
	event.pressed = true
	root.push_input(event)
	check(paused and game.hud.panel == "map", "Start opens map")
	event.pressed = false
	root.push_input(event)
	event.pressed = true
	root.push_input(event)
	check(not paused and game.hud.panel.is_empty(), "Start resumes")
	await ticks(5)
	var feet: Vector2 = player().position
	event.button_index = JOY_BUTTON_A
	root.push_input(event)
	await ticks(5)
	check(player().position.y < feet.y-4,"Controller A jumps")
	for button in [JOY_BUTTON_B, JOY_BUTTON_Y]:
		event.button_index = button
		root.push_input(event)
		await ticks(2)
		check(player().inflated == (button == JOY_BUTTON_B), "Controller inflation toggle")

func fluid_contacts() -> void:
	game.teleport("R09")
	var p = player()
	var acid = game.room.acid
	p._set_health(p.FULL_HEALTH)
	var feet: Vector2 = acid.position + Vector2(-8,5)
	place(feet)
	var before: int = p.half_hearts
	await ticks(3)
	check(p.half_hearts == before-2,"Ordinary acid contact costs one heart")
	place(feet)
	p._try_toggle()
	await ticks(55)
	check(p.inflated and p.half_hearts == before-2,"Puffer stays immune after invulnerability expires")
	game.teleport("R14")
	p = player()
	var pool := game.room.get_node("Volumes/Volume02") as Area2D
	place(pool.position)
	await ticks(8)
	check(p.velocity.y > 0, "Normal body sinks")
	p._try_toggle()
	await ticks(24)
	check(p.inflated and p.velocity.y < 0 and p.position.y < pool.position.y,"Deep pool buoyancy")
	game.teleport("R11")
	for wind in game.room.get_node("Volumes").get_children():
		var flow: Vector2 = wind.get_meta("wind_velocity")
		place(wind.position)
		player()._try_toggle()
		await ticks(3)
		check(player().inflated and player().velocity.dot(flow) > 0, "Calibrated wind "+str(flow))

func whale_contacts() -> void:
	game.teleport("R30")
	if not game.reverse:
		key(KEY_P)
	var p = player()
	var g = game.room.ghost
	var ground: float = game.room.get_node("Entries/Start").position.y
	place(Vector2(435,ground))
	await ticks(4)
	p._set_health(p.FULL_HEALTH)
	var before: int = p.half_hearts
	var rib: Sprite2D = g.segments[2]
	g.global_position += p.body_rect().get_center() - rib.global_position
	g.drifting_y = g.position.y
	Input.action_press("wr_right")
	var start: float = p.position.x
	await ticks(12)
	Input.action_release("wr_right")
	check(p.position.x > start+12 and p.half_hearts == before and rib.modulate.a < 1 and
		g.find_children("*","CollisionObject2D",true,false).is_empty(), "Walk through ghost ribs without damage")
	var frame: Array = g.frames[g.head.animation].frames[g.head.frame].hurtbox_rect
	var local := Rect2(Vector2(frame[0]-48, frame[1]-32),Vector2(frame[2],frame[3]))
	local.position.x = -local.end.x
	var expected: Rect2 = g.global_transform * local
	check(g.head_rect().is_equal_approx(expected), "Mirrored per-frame head hurtbox")
	g.global_position += p.body_rect().get_center() - g.head_rect().get_center()
	g.drifting_y = g.position.y
	await ticks(3)
	check(p.half_hearts == before-2,"Only head contact costs one heart")
	check(is_instance_valid(g.halo.texture),"Head glow follows animation")
	key(KEY_P)
	check(not is_instance_valid(game.room.ghost),"Leaving reverse despawns R30 whale")

func _run() -> void:
	initial_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	create_timer(120.0).timeout.connect(_timeout)
	var version := Engine.get_version_info()
	check([version.major,version.minor,version.patch] == [4,4,1],"Requires Godot 4.4.1")
	if not root.has_node("WRInput"):
		var controls := preload("res://scripts/input_profile_manager.gd").new()
		controls.name = "WRInput"
		root.add_child(controls)
	if not root.has_node("AudioManager"):
		var manager := preload("res://scripts/audio_manager.gd").new()
		manager.name = "AudioManager"
		root.add_child(manager)
	game = MAIN.instantiate()
	root.add_child(game)
	current_scene = game
	await main_route()
	check(checked.size()==30 and game.ending,"30 sequential physics rooms and SEA")
	check(game.oranges.size()==9 and game.altars.size()==3,"9 distinct oranges and 3 paired altars")
	if failures.is_empty():
		await review_tools()
	if failures.is_empty():
		await remaining_doors()
		await rich_controls()
		await fluid_contacts()
		await whale_contacts()
	await _finish()

func _timeout() -> void:
	check(false,"Acceptance timeout")
	_finish()

func _finish() -> void:
	if finishing:
		return
	finishing = true
	paused = false
	current_scene = null
	if is_instance_valid(game):
		game.free()
	if root.has_node("AudioManager"):
		var manager = root.get_node("AudioManager")
		manager.stop_all()
		manager.free()
	if root.has_node("WRInput"):
		root.get_node("WRInput").free()
	await create_timer(0.15).timeout
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= initial_orphans, "No orphan nodes after teardown")
	if failures.is_empty():
		print("GODOT_30_ROOMS_PASS")
		print("GODOT_30_RICH_PASS")
		quit(0)
	else:
		print("GODOT_30_ROOMS_FAIL ", failures)
		quit(1)
