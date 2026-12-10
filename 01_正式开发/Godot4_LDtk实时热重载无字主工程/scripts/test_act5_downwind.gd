extends SceneTree
## Sample the real physics areas so gaps and opposing stacked winds both fail.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	game.source_path = ProjectSettings.globalize_path("res://").path_join("../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world").simplify_path()
	root.add_child(game)
	game.enter("A5_16","start")
	await physics_frame
	await physics_frame
	var good := 0
	for r in [Rect2i(9,6,9,8),Rect2i(23,1,2,7)]:
		for x in range(r.position.x,r.end.x):
			for y in range(r.position.y,r.end.y):
				var q := PhysicsPointQueryParameters2D.new()
				q.position = game.room.to_global(Vector2(x*16+8,y*16+8))
				q.collide_with_areas = true
				q.collide_with_bodies = false
				var flow := Vector2.ZERO
				for hit in game.room.get_world_2d().direct_space_state.intersect_point(q):
					if hit.collider.is_in_group("wind"):
						flow += Vector2(hit.collider.get_meta("wind_velocity"))
				var expected := Vector2.UP if r.position.x == 23 else Vector2.DOWN
				if flow == expected * 8.0:
					good += 1
	# Test puffer transport both above mirror (y=110) and below mirror (y=170, inverted gravity).
	for layer in game.rooms["A5_16"].layerInstances:
		if layer.__identifier == "Entities":
			layer.entityInstances.append({"__identifier":"Spawn", "iid":"wind_test_above",
				"px":[208,110], "width":16, "height":16, "__pivot":[0.5,0.5],
				"fieldInstances":[{"__identifier":"spawn_id","__value":"wind_test_above"}]})
			layer.entityInstances.append({"__identifier":"Spawn", "iid":"wind_test_below",
				"px":[208,170], "width":16, "height":16, "__pivot":[0.5,0.5],
				"fieldInstances":[{"__identifier":"spawn_id","__value":"wind_test_below"}]})
	var results := []
	for spawn_id in ["wind_test_above", "wind_test_below"]:
		game.enter("A5_16", spawn_id)
		await physics_frame
		var start_y: float = game.player.position.y
		game.player.puffer_unlocked = true
		var inflate := InputEventAction.new()
		inflate.action = "wr_inflate"
		inflate.pressed = true
		game.player.handle_action(inflate)
		for tick in 6:
			await physics_frame
		var ok: bool = game.player.inflated and game.player.in_wind and game.player.position.y > start_y and game.player.velocity.y > 0
		results.append(ok)
		print("ACT5_DOWNWIND_", spawn_id, " ok=", ok, " grav=", game.player.gravity_sign, " dy=", game.player.position.y - start_y, " vy=", game.player.velocity.y)
	var transported: bool = results[0] and results[1]
	print("ACT5_DOWNWIND_TRANSPORT ", transported)
	print("ACT5_WIND_MATCH ",good,"/86")
	root.get_node("AudioManager").stop_all()
	await create_timer(0.5,true,false,true).timeout
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.8,true,false,true).timeout
	quit(0 if good == 86 and transported else 1)
