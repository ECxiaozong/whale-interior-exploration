extends SceneTree
## No flags are inserted by the test. Contacts use the active World2D and production signals.
const MAIN := preload("res://scenes/main.tscn")
const DT := 1.0 / 60.0
var game
var failures: Array[String] = []
var checked := {}
var finishing := false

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

func main_route() -> void:
	for i in range(1,31):
		var id := "R%02d" % i
		if not check(game.room_id == id,"Expected sequential loaded scene "+id):
			return
		await ticks(13)
		floor_check()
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
			check(game.reverse and is_instance_valid(r.ghost) and r.get_node("SideSection").scale.y < 0,
				"R26 impact mirrors the room and starts the chase")
		else:
			for station in stations.get_children():
				if station is Area2D and station.role == "event":
					await touch(station)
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
		for station in game.room.get_node("Stations").get_children():
			if station is Area2D and station.role == "event":
				await touch(station)
		if not await walk_door(pair[0]): return
		if not await walk_door(pair[1]): return
		await ticks(8)
		floor_check()

func _run() -> void:
	create_timer(100.0).timeout.connect(_timeout)
	var version := Engine.get_version_info()
	check([version.major,version.minor,version.patch] == [4,4,1],"Requires Godot 4.4.1")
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
	await create_timer(0.15).timeout
	await process_frame
	if failures.is_empty():
		print("GODOT_30_ROOMS_PASS")
		quit(0)
	else:
		print("GODOT_30_ROOMS_FAIL ", failures)
		quit(1)
