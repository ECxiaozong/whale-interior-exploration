extends SceneTree
## Exercises the shipped scenes and their physics space. No external test add-on.
const MAIN := preload("res://scenes/main.tscn")
const DT := 1.0 / 60.0
var game
var failures: Array[String] = []
var cues: Array[String] = []
var save_file := ""

func _initialize() -> void:
	call_deferred("_run")

func _timeout() -> void:
	push_error("Vertical slice test timed out before completion")
	quit(1)

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures.append(detail)
		push_error(detail)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func place(p, feet: Vector2) -> void:
	p.set_physics_process(false)
	p._respawn_at(feet)
	p._invulnerable = 0.0

func enter_trigger(feet: Vector2) -> void:
	place(game.room.player, feet)
	await ticks(5)
	await process_frame

func _run() -> void:
	create_timer(45.0).timeout.connect(_timeout)
	var v := Engine.get_version_info()
	check([v.major,v.minor,v.patch] == [4,4,1], "Use Godot 4.4.1")
	if not root.has_node("AudioManager"):
		var manager := preload("res://scripts/audio_manager.gd").new()
		manager.name = "AudioManager"
		root.add_child(manager)
	root.get_node("AudioManager").effect_played.connect(func(id: String): cues.append(id))
	game = MAIN.instantiate()
	save_file = "user://slice_test_%s_%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.save_path = save_file
	root.add_child(game)
	current_scene = game
	check(game.ui.lines.title.text == "WHALE REQUIEM", "Default English title")
	game.ui.get_node("slice_lang").pressed.emit()
	check(game.ui.lines.title.text == "鲸魂曲", "Chinese title from the dictionary")
	game.ui.get_node("ui_start").pressed.emit()
	await ticks(8)
	await _mouth()
	await _stomach()
	await _brain()
	game.ui.get_node("slice_replay").pressed.emit()
	check(game.room.number == 1 and game.gathered.is_empty(), "Replay starts a fresh run")
	current_scene = null
	game.free()
	if root.has_node("AudioManager"):
		var am := root.get_node("AudioManager")
		am.stop_all()
		am.free()
	await create_timer(0.15).timeout
	await process_frame
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(save_file)
	if failures.is_empty():
		print("GODOT_SLICE_PASS")
		quit(0)
	else:
		print("GODOT_SLICE_FAIL ", failures)
		quit(1)

func _mouth() -> void:
	var r = game.room
	var p = r.player
	check(r.number == 1 and game.ui.lines.room.text == "齿隙口腔", "Room 01 and locale")
	check(p.is_on_floor() and p.cfg.simulation_hz == 60, "Calibrated controller landed")
	place(p,Vector2(159,124))
	p.last_safe = Vector2(32,128)
	p.set_physics_process(true)
	await ticks(14)
	check(p.is_on_floor() and p.last_safe.x == 32, "Incomplete ledge support cannot replace safe spawn")
	place(p,Vector2(44,122))
	p.set_physics_process(true)
	await ticks(20)
	check(absf(p.last_safe.x - 44) < 0.1, "Full stable footprint records safe ground")
	await enter_trigger(Vector2(52,128))
	check(p.shrimp_unlocked, "Shrimp shrine contact")
	var safe := Vector2(54,128)
	for puff in [false, true]:
		place(p,Vector2(176,149))
		p.last_safe = safe
		p._set_health(6)
		if puff:
			p._try_toggle()
		p._process_areas()
		check(p.half_hearts == (5 if puff else 4), "Spike damage, inflated=%s" % puff)
		check(p.position.is_equal_approx(safe), "Spike returns to last safe support")
	check(cues.has("puffer_spike_poke"), "Half-heart spike sound")
	place(p,Vector2(211,115))
	p._set_health(3)
	p._process_areas()
	check(p.half_hearts == 5 and game.gathered.size() == 1 and not r.get_node("Orange").visible, "Orange heals exactly one heart")
	place(p,Vector2(231,128))
	p._fire(Vector2.RIGHT,false,DT)
	check(r.candle_lit and cues.has("shrimp_ignite_candle"), "Candle ray hit")
	place(p,Vector2(332,128))
	p._fire(Vector2.RIGHT,false,DT)
	check(r.get_node("Brittle").collision_layer == 0, "Fractured rock loses collision")
	var reset := InputEventKey.new()
	reset.physical_keycode = KEY_R
	reset.pressed = true
	p._unhandled_input(reset)
	p._physics_process(DT)
	check(p.position == p.room_spawn and r.get_node("Brittle").visible and p.shrimp_unlocked, "R resets room mechanisms")
	place(p,Vector2(304,156))
	p._try_toggle()
	check(p.inflated and p._water_at_feet() != null, "Inflate in clear water")
	p.set_physics_process(true)
	await ticks(75)
	check(cues.has("puffer_water_breach"), "Buoyancy breached the waterline")
	place(p,Vector2(396,128))
	p._process_areas()
	check(p.half_hearts == 6 and game._read_save().state.altar, "Altar restores and persists")
	game.title()
	game.ui.get_node("ui_continue").pressed.emit()
	check(game.room.player.position.distance_to(Vector2(396,128)) < 1 and game.gathered.size() == 1, "Resume at altar with oranges")
	await enter_trigger(Vector2(459,128))
	check(game.room.number == 2 and game._read_save().state.room == 2, "Mouth exit and transition save")

func _stomach() -> void:
	var r = game.room
	var p = r.player
	var terrain: TileMapLayer = r.get_node("Terrain")
	var cells := [Vector2i(4,4),Vector2i(7,4),Vector2i(9,4),Vector2i(12,4)]
	var names := ["Hard Bone","Soft Flesh","Slick Hard","Mucus Soft"]
	var feet := [Vector2(55,88),Vector2(103,88),Vector2(169,88),Vector2(217,88)]
	for i in 4:
		var data := terrain.get_cell_tile_data(cells[i])
		var hard := i in [0,2]
		var rough := i in [0,1]
		check(data.get_custom_data("material_name") == names[i], "Material name " + names[i])
		check(data.get_custom_data("can_shrimp_recoil") == hard and data.get_custom_data("can_octo_cling") == rough, "Tile data " + names[i])
		var aim := Vector2.RIGHT if i < 2 else Vector2.LEFT
		place(p,feet[i])
		check(p._ray(aim,2.5).get("collider") == terrain,"Ray hits authored wall " + names[i])
		var fired: bool = p._fire(aim,false,DT)
		check(fired == hard and p._hitstop == (2 if hard else 0), "Recoil and hitstop " + names[i])
		var kick: float = absf(p._pulse_vx) * DT * p._pulse_left
		check(is_equal_approx(kick,80.0 if hard else 0.0), "Five-tile hard / zero soft impulse")
		check(cues.back() == ("shrimp_shoot_hard" if hard else "shrimp_shoot_soft_muffled"), "Material sound " + names[i])
		place(p,feet[i])
		p._hat = true
		p._update_grip()
		check(p._surface_dir == (aim if rough else Vector2.ZERO), "Octopus grip " + names[i])
		if not rough:
			check(p.slip_contact and cues.back() == "octo_slip_mucus", "Slippery wall feedback")
	place(p,Vector2(72,113))
	p._hat = true
	p._update_grip()
	p._update_visual()
	check(p._surface_dir == Vector2.UP and p.get_node("Visual").scale.y < 0, "Ceiling inversion")
	for puff in [true,false]:
		place(p,Vector2(214,152))
		p.last_safe = Vector2(25,128)
		p._set_health(6)
		if puff:
			p._try_toggle()
		p._process_areas()
		check(p.half_hearts == (6 if puff else 4), "Stomach acid, inflated=%s" % puff)
		check((p.position.x == 214) == puff, "Acid return and immunity")
	place(p,Vector2(241,143))
	p._try_toggle()
	p._move_player(0,0,false,null,DT)
	check(p.velocity.y < 0 and cues.has("puffer_wind_float"), "Updraft lifts the inflated body")
	place(p,Vector2(301,128))
	# Walk the production controller into the box until the physical plate catches it.
	p.set_physics_process(true)
	Input.action_press("ui_right")
	await ticks(82)
	Input.action_release("ui_right")
	check(r.plate_down and not r.gate_open, "Bone crate pressed the plate, anchor still locked")
	place(p,Vector2(436,128))
	p._hat = true
	p._update_grip()
	check(p._grip == r.get_node("Anchor") and not r.anchor_free, "Grip alone holds the anchor")
	p._fire(Vector2.RIGHT,false,DT)
	check(r.gate_open and r.get_node("Gate").collision_layer == 0 and cues.has("octo_k17_heavy_yank"), "K17 grip plus recoil opens gate")
	await enter_trigger(Vector2(562,128))
	check(game.room.number == 3, "Stomach exit reaches brain")

func _brain() -> void:
	var r = game.room
	var p = r.player
	var layer: TileMapLayer = r.get_node("HiddenBone")
	var reflection: TileMapLayer = r.get_node("ReflectedBone")
	check(not layer.visible and layer.collision_enabled and reflection.visible and not reflection.collision_enabled, "Reality and reflection layers")
	check(layer.get_used_cells() == reflection.get_used_cells(), "Mirror uses matching cells")
	place(p,Vector2(122,54))
	p.set_physics_process(true)
	await ticks(36)
	check(p.is_on_floor() and absf(p.position.y-80) < 0.5, "Player lands on the invisible bridge")
	check(p._ray(Vector2.DOWN,0.15).get("collider") == layer, "Bridge contact is physical")
	place(p,Vector2(149,80))
	check(p._fire(Vector2.RIGHT,false,DT) and p._hitstop == 2, "Reflected wall grants hard recoil")
	var eye = r.get_node("Interior/Gaze/AbyssEye")
	p.position.x = 24
	eye._process(0)
	var left: float = eye.pupil.position.x
	p.position.x = 293
	eye._process(0)
	check(eye.target == p and left < 0 and eye.pupil.position.x > 0, "Eye tracks the player's screen position")
	game.ui.get_node("slice_language_hud").pressed.emit()
	check(game.ui.lines.room.text == "Brain Mirror", "Live HUD language swap")
	await enter_trigger(Vector2(296,80))
	check(game.ui.mode == "complete" and game.ui.lines.gathered.text.contains("1"), "Exit monument and run summary")

