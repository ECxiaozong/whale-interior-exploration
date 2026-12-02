extends SceneTree
## Exercises the shipped scenes and their physics space. No external test add-on.
const MAIN := preload("res://scenes/main.tscn")
const DT := 1.0 / 60.0
var game
var failures: Array[String] = []
var cues: Array[String] = []
var save_file := ""
var telemetry_file := ""
var assist
var inputs
var run
var clock_now := 1000
const LANGS := ["en", "zh_CN", "ja", "ko", "es", "fr", "de", "pt_BR"]
const START_TEXT := ["New Game", "新游戏", "はじめから", "새 게임", "Nueva partida", "Nouvelle partie", "Neues Spiel", "Novo jogo"]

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

func _manager(id: String, script: Script) -> Node:
	if not root.has_node(id):
		var manager: Node = script.new()
		manager.name = id
		root.add_child(manager)
	return root.get_node(id)

func _run() -> void:
	create_timer(75.0).timeout.connect(_timeout)
	var v := Engine.get_version_info()
	check([v.major,v.minor,v.patch] == [4,4,1], "Use Godot 4.4.1")
	var output_dir := ProjectSettings.globalize_path("res://").path_join(".godot/playtest")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var prefix := "slice_test_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	telemetry_file = output_dir.path_join(prefix + ".jsonl")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--telemetry-path="):
			telemetry_file = arg.trim_prefix("--telemetry-path=")
	save_file = telemetry_file.get_base_dir().path_join(prefix + ".json")
	# --script can start a bare SceneTree. Use the same singleton order as F5.
	inputs = _manager("WRInput", preload("res://scripts/addon/input_profile_manager.gd"))
	assist = _manager("AccessibilityManager", preload("res://scripts/addon/accessibility_manager.gd"))
	run = _manager("WRRun", preload("res://scripts/addon/achievement_and_speedrun.gd"))
	run.bind_steam(null)
	run.save_path = save_file + ".records"
	run.pb.clear()
	run.best_segments.clear()
	run.unlocked.clear()
	run.clock_ms = func(): return clock_now
	assist.config_path = save_file + ".assist"
	assist.configure({"speed_percent":100, "high_contrast":false, "captions":false, "acid_safe":false,
		"single_stick":false, "extra_hearts":false, "flash_reduction":0, "hitstop_reduction":0, "timer_hud":false}, false)
	var audio := _manager("AudioManager", preload("res://scripts/audio_manager.gd"))
	audio.effect_played.connect(func(id: String): cues.append(id))
	game = MAIN.instantiate()
	game.save_path = save_file
	root.add_child(game)
	current_scene = game
	var legacy := FileAccess.open(save_file, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"version":1,"oranges":["1/Orange"],"state":{
		"room":3,"altar":true,"shrimp":true,"plate":false,"anchor":false,"hearts":4}}))
	legacy.close()
	var migrated: Dictionary = game._read_save()
	check(migrated.state.room == 5 and migrated.state.puffer and migrated.state.octopus
		and migrated.oranges == ["1/Orange"], "Read the original brain checkpoint")
	check(game.ui.get_node("TitleLogo").texture.get_size() == Vector2(320,96) and game.ui.get_node("ui_start").text == "New Game", "Default English title")
	game.ui.get_node("slice_lang").pressed.emit()
	check(game.ui.get_node("ui_start").text == "新游戏", "Chinese title from the dictionary")
	_gold_languages_and_input()
	for number in range(1,7):
		game.telemetry_path = save_file + ".select%d.jsonl" % number
		game.ui.get_node("slice_act%d" % number).pressed.emit()
		check(game.room.number == number and game.room.player.puffer_unlocked == (number > 3)
			and game.room.player.octopus_unlocked == (number > 4), "Act select and prior gifts %d" % number)
		check(root.get_node("AudioManager").current_track == game.MUSIC[number-1], "Regional music %d" % number)
		game.title()
	game.telemetry_path = save_file + ".checkpoint.jsonl"
	game.ui.get_node("ui_start").pressed.emit()
	await ticks(8)
	await _mouth(true)
	game.title()
	game.telemetry_path = telemetry_file
	game.ui.get_node("ui_start").pressed.emit()
	await ticks(8)
	await _mouth()
	await _stomach()
	await _lung()
	await _heart()
	await _brain()
	await _chase()
	for id in ["WR_ORANGE", "WR_RECOIL", "WR_MUFFLED", "WR_ANCHOR", "WR_INFLATE"]:
		check(run.unlocked.has(id), "Earned through gameplay " + id)
	for event in ["gift_shrimp", "gift_puffer", "gift_octopus", "mirror_remains"]:
		check(run.milestones.has(event), "Observed world milestone " + event)
	check(not run.milestones.has("clean_chase"), "Taking chase damage disqualifies the clean chase")
	for act in range(1, 7):
		var key := "A%02d" % act
		check(run.splits.get(key, -1) == act * 1000 and run.best_segments.get(key, -1) == 1000,
			"One timed segment per real exit " + key)
		check(run.unlocked.has("WR_ACT_%02d" % act), "Act completion %d" % act)
	check(not run.running and run.pb.get("total_ms") == 6000, "Full-route finish at the coast")
	check(run.pb.get("splits_ms") == run.splits, "PB retains the same run's splits")
	_verify_telemetry()
	game.telemetry_path = save_file + ".replay.jsonl"
	game.ui.get_node("slice_replay").pressed.emit()
	check(game.room.number == 1 and game.gathered.is_empty(), "Replay starts a fresh run")
	current_scene = null
	game.free()
	run.clock_ms = Time.get_ticks_msec
	if root.has_node("AudioManager"):
		var am := root.get_node("AudioManager")
		am.stop_all()
		am.free()
	await create_timer(0.15).timeout
	await process_frame
	for path in [save_file, save_file + ".records", save_file + ".assist"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if failures.is_empty():
		print("GODOT_SIX_ACT_PASS")
		print("GODOT_SLICE_PASS")
		print("GODOT_GOLD_EDITION_PASS")
		print("GODOT_PLATINUM_PASS")
		quit(0)
	else:
		print("GODOT_SLICE_FAIL ", failures)
		quit(1)

func _gold_languages_and_input() -> void:
	for step in range(2, 9):
		game.ui.get_node("slice_lang").pressed.emit()
		var i := step % 8
		check(game.ui.locale == LANGS[i] and game.ui.get_node("ui_start").text == START_TEXT[i],
			"Title cycle " + LANGS[i])
	var menu = game.get_node("Canvas/Overlay/Pause")
	var start_button := InputEventJoypadButton.new()
	start_button.device = 3
	start_button.button_index = JOY_BUTTON_START
	start_button.pressed = true
	inputs.override_device(3, inputs.DECK)
	menu._input(start_button)
	check(paused and menu.visible and menu.language.item_count == 8, "Start opens the eight-language menu")
	for i in LANGS.size():
		menu.language.item_selected.emit(i)
		check(game.ui.locale == LANGS[i] and game.ui.get_node("ui_start").text == START_TEXT[i], "Direct language selection")
	menu.language.item_selected.emit(1)
	menu._input(start_button)
	check(not paused and not menu.visible, "Start resumes")
	for i in 8:
		var direction := Vector2.RIGHT.rotated(i * PI / 4)
		check(inputs.aim_from_sticks(Vector2.ZERO, direction).is_equal_approx(direction), "Right stick sector %d" % i)
	inputs.quantize(Vector2.ZERO)
	check(inputs.quantize(Vector2.LEFT * 0.23).is_equal_approx(Vector2.RIGHT.rotated(-PI/4)), "Deadzone keeps last aim")
	assist.configure({"single_stick":true}, false)
	check(inputs.aim_from_sticks(Vector2.UP, Vector2.DOWN).is_equal_approx(Vector2.UP), "Single stick selects movement axis")
	assist.configure({"single_stick":false}, false)
	inputs._on_connection(3, false)
	inputs.observe_event(InputEventMouseMotion.new())

func _gold_controller(p) -> void:
	inputs.override_device(3, inputs.DECK)
	var jump := InputEventJoypadButton.new()
	jump.device = 3
	jump.button_index = JOY_BUTTON_A
	jump.pressed = true
	inputs.observe_event(jump)
	p._unhandled_input(jump)
	check(p._jump_requested and game.ui.localize("slice.controls").contains("R2"), "Deck jump and live prompts")
	var fire := InputEventJoypadMotion.new()
	fire.device = 3
	fire.axis = JOY_AXIS_TRIGGER_RIGHT
	fire.axis_value = 1.0
	place(p, Vector2(55,88))
	inputs.aim_from_sticks(Vector2.ZERO, Vector2.RIGHT)
	p._unhandled_input(fire)
	check(p._shot_aim.is_equal_approx(Vector2.RIGHT), "Deck trigger queues an eight-way shot")
	p._physics_process(DT)
	check(p._cooldown > 0 and p._hitstop > 0, "Deck trigger fires the claw into a real bone tile")
	check(p.flash_layer.visible and p.flash_ticks == 2, "Cyan flash on the firing frame")
	p._physics_process(DT)
	check(p.flash_layer.visible and p.flash_ticks == 1, "Cyan flash on the second frozen frame")
	p._physics_process(DT)
	check(not p.flash_layer.visible, "Cyan flash ends when movement resumes")
	fire.axis_value = 0.0
	p._unhandled_input(fire)
	inputs._on_connection(3, false)
	inputs.observe_event(InputEventMouseMotion.new())

func _gold_assists(r, p, cells: Array) -> void:
	var menu = game.get_node("Canvas/Overlay/Pause")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	menu._input(escape)
	check(paused and menu.visible, "Esc keeps current room and pauses")
	check(menu.details.get_node("TelemetryStatus").text.contains(telemetry_file), "Menu displays the active export path")
	var telemetry_ms: int = game.telemetry.active_ms()
	await create_timer(0.05, true).timeout
	check(game.telemetry.active_ms() == telemetry_ms, "Active telemetry clock freezes in pause")
	var frozen: int = run.elapsed_ms()
	clock_now += 500
	check(run.elapsed_ms() == frozen, "Paused wall time excluded")
	var patterns: CheckButton = menu.details.get_node("AssistOptions/high_contrast")
	patterns.button_pressed = true
	var terrain: TileMapLayer = r.get_node("Terrain")
	for i in cells.size():
		var mat := terrain.get_cell_tile_data(cells[i]).material as ShaderMaterial
		check(mat != null and mat.shader == assist.PATTERN and mat.get_shader_parameter("material_kind") == i
			and mat.get_shader_parameter("strength") == 1.0, "Playable tile shader kind %d" % i)
	patterns.button_pressed = false
	check(terrain.get_cell_tile_data(cells[0]).material == null, "Disable tile patterns")
	assist.configure({"speed_percent":70, "extra_hearts":true, "acid_safe":true, "captions":true,
		"hitstop_reduction":100, "timer_hud":true}, false)
	check(p.health_limit == 10 and p.half_hearts == 10 and is_equal_approx(Engine.time_scale, 0.7), "Live hearts and game speed")
	menu._input(escape)
	check(run.elapsed_ms() == frozen, "Resume excludes paused interval")
	game.ui._process(0.0)
	check(game.ui.lines.timer.visible and game.ui.lines.timer.text == run.display_time(frozen), "Live timer HUD")
	place(p, Vector2(237,149))
	p._process_areas()
	check(p.position == Vector2(237,149) and p.half_hearts == 10, "Base body can stand in acid")
	place(p, Vector2(55,88))
	p._fire(Vector2.RIGHT, false, DT)
	check(not p.flash_layer.visible, "Zero hitstop has no cyan flash")
	var capsule = game.get_node("Canvas/Overlay/Captions")
	check(p._hitstop == 0 and capsule.visible and capsule.label.text.contains("hard recoil"), "Hard impact triggers captions without hitstop")
	assist.configure({"speed_percent":100, "extra_hearts":false, "acid_safe":false, "captions":false,
		"hitstop_reduction":0, "timer_hud":false}, false)
	check(p.half_hearts == 6 and not capsule.visible, "Restore base assists")

func _mouth(resume_checkpoint := false) -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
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
	place(p,Vector2(176,149))
	p.last_safe = safe
	p._try_toggle()
	check(not p.inflated and not p.octopus_unlocked, "Later gifts locked")
	p._process_areas()
	_check_flash(p, 3)
	check(p.half_hearts == 4 and p.position == safe, "Spike costs a heart and returns to safety")
	place(p,Vector2(211,115))
	p._process_areas()
	check(has_fx(r,&"orange_heal_sparkle"), "Orange sparkle")
	check(p.half_hearts == 6 and game.gathered.size() == 1 and not r.get_node("Orange").visible, "Orange heals exactly one heart")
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
	place(p,Vector2(176,149))
	p._process_areas()
	check(p.half_hearts == 4, "Health deficit before the white altar")
	place(p,Vector2(396,128))
	p._process_areas()
	check(has_fx(r,&"altar_white_cleanse"), "White altar column")
	check(p.half_hearts == 6 and game._read_save().state.altar, "Altar restores and persists")
	if resume_checkpoint:
		game.title()
		game.telemetry_path = save_file + ".continue.jsonl"
		game.ui.get_node("ui_continue").pressed.emit()
		check(game.room.player.position.distance_to(Vector2(396,128)) < 1 and game.gathered.size() == 1, "Resume at altar with oranges")
	clock_now += 1000
	await enter_trigger(Vector2(459,128))
	check(game.room.number == 2 and game._read_save().state.room == 2, "Mouth exit and transition save")

func _stomach() -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
	var terrain: TileMapLayer = r.get_node("Terrain")
	var cells := [Vector2i(4,4),Vector2i(7,4),Vector2i(9,4),Vector2i(12,4)]
	_gold_controller(p)
	await _gold_assists(r, p, cells)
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
		check(has_fx(r,&"shrimp_hard_hitstop" if hard else &"shrimp_soft_muffle"), "Material impact animation")
		if hard:
			_check_flash(p, 2)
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
	place(p,Vector2(237,149))
	p.last_safe = Vector2(25,128)
	p._set_health(6)
	p._process_areas()
	check(has_fx(r,&"acid_splash_bubble") and has_fx(r,&"hippo_hurt_flash"), "Acid contact and hurt flash")
	check(p.half_hearts == 4 and p.position.x == 25, "Acid damages the base body")
	r.get_node("Salt").position = Vector2(188,146)
	await ticks(5)
	check(not r.get_node("Salt").visible and cues.has("salt_dissolve"), "Salt dissolves on acid contact")
	place(p,Vector2(301,128))
	# Walk the production controller into the box until the physical plate catches it.
	p.set_physics_process(true)
	Input.action_press("ui_right")
	await ticks(82)
	Input.action_release("ui_right")
	check(r.plate_down and r.gate_open and r.get_node("Gate").collision_layer == 0, "Physical plate opens the gastric gate")
	clock_now += 1000
	await enter_trigger(Vector2(562,128))
	check(game.room.number == 3, "Stomach exit reaches lung")

func has_fx(r, animation: StringName) -> bool:
	for child in r.get_children():
		if child is AnimatedSprite2D and child.animation == animation:
			return true
	return false

func _lung() -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
	await enter_trigger(Vector2(56,96))
	check(p.puffer_unlocked and not p.octopus_unlocked and r.get_node("Companion").animation == &"cheer", "Puffer shrine")
	place(p,Vector2(152,157))
	p._try_toggle()
	check(p.inflated and p._water_at_feet() != null, "Inflate deep in clear water")
	p.set_physics_process(true)
	var breached := false
	for i in 110:
		await physics_frame
		if has_fx(r, &"water_breach_spray"):
			breached = p.position.y <= 80 and p.velocity.y < 0
			break
	check(breached and cues.has("puffer_water_breach"), "Depth produces an upward breach, spray and sound")
	place(p,Vector2(332,90))
	p._try_toggle()
	p._move_player(0,0,false,null,DT)
	check(p.in_wind and p.velocity.y < 0, "Vertical lung duct")
	place(p,Vector2(281,111))
	p._fire(Vector2.RIGHT,false,DT)
	check(r.get_node("WindStream").material.get_shader_parameter("wind") == Vector2.RIGHT, "Wind shader follows the valve")
	check(r.wind_sideways and r.get_node("Wind0").rotation > 1.5, "Valve switches wind and particle direction")
	place(p,Vector2(332,90))
	p._try_toggle()
	p._move_player(0,0,false,null,DT)
	check(p.in_wind and p.velocity.x > 0, "Switched horizontal duct carries player")
	place(p,Vector2(244,94))
	p._fire(Vector2.RIGHT,false,DT)
	check(not r.get_node("Brittle").visible and has_fx(r,&"rock_shatter"), "Lung fracture")
	clock_now += 1000
	await enter_trigger(Vector2(494,64))
	check(game.room.number == 4, "Lung exit reaches heart")

func yank(r, feet: Vector2) -> void:
	var p = r.player
	place(p,feet)
	p._fire(Vector2.RIGHT,false,DT)
	check(not r.gate_open, "Claw alone cannot move K17")
	place(p,feet)
	p._hat = true
	p._update_grip()
	check(p._grip == r.get_node("Anchor") and not r.anchor_free, "Suction alone holds K17 shut")
	p._fire(Vector2.RIGHT,false,DT)
	check(r.gate_open and r.get_node("Gate").collision_layer == 0 and has_fx(r,&"k17_anchor_spark")
		and cues.has("octo_k17_heavy_yank"), "Suction plus recoil yanks K17")

func _heart() -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
	await enter_trigger(Vector2(56,112))
	check(p.octopus_unlocked and p.puffer_unlocked, "Octopus shrine keeps preceding gift")
	place(p,Vector2(209,155))
	var before_spike: int = p.half_hearts
	p._try_toggle()
	p._process_areas()
	check(p.half_hearts == before_spike - 1 and cues.has("puffer_spike_poke"), "Inflated spikes cost half a heart")
	place(p,Vector2(130,81))
	p._hat = true
	p._update_grip()
	p._update_visual()
	check(p._surface_dir == Vector2.UP and p.get_node("Visual").scale.y < 0, "Inverted ceiling traversal")
	p._move_player(1,0,false,null,DT)
	check(p.position.x > 130, "Crawl horizontally while attached")
	yank(r,Vector2(365,112))
	clock_now += 1000
	await enter_trigger(Vector2(494,112))
	check(game.room.number == 5, "Heart exit reaches brain")

func _brain() -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
	var layer: TileMapLayer = r.get_node("HiddenBone")
	var reflection: TileMapLayer = r.get_node("ReflectedBone")
	check(not layer.visible and layer.collision_enabled and reflection.visible and not reflection.collision_enabled, "Reality and reflection layers")
	check(layer.get_used_cells() == reflection.get_used_cells(), "Mirror uses matching cells")
	place(p,Vector2(122,54))
	p.set_physics_process(true)
	await ticks(5)
	var reveal: float = r.get_node("Reflection").material.get_shader_parameter("reveal")
	check(reveal > 0.0, "Three remains drive a live reveal envelope")
	assist.configure({"flash_reduction":50}, false)
	check(is_equal_approx(r.get_node("Reflection").material.get_shader_parameter("reveal"), reveal * 0.5), "Reveal attenuation")
	assist.configure({"flash_reduction":0}, false)
	for i in 3:
		var living = r.get_node("Spirit%d" % i)
		var bones = r.get_node("Remains%d" % i)
		check(living.animation == &"idle" and bones.animation == &"skeleton_reveal"
			and living.position.x == bones.position.x and living.position.y + bones.position.y == 224,
			"Waterline revelation %d" % i)
	await ticks(52)
	for i in 3:
		check(r.get_node("Remains%d" % i).animation == &"skeleton_idle", "Skeleton settles %d" % i)
	check(is_zero_approx(r.get_node("Reflection").material.get_shader_parameter("reveal")), "Reveal decays to zero")
	check(has_fx(r,&"mirror_ripple"), "Standing on mirror bone emits ripples")
	check(p.is_on_floor() and absf(p.position.y-80) < 0.5, "Player lands on the invisible bridge")
	check(p._ray(Vector2.DOWN,0.15).get("collider") == layer, "Bridge contact is physical")
	Input.action_press("ui_right")
	await ticks(24)
	Input.action_release("ui_right")
	check(r.crossed, "Walk one tile along the real mirror support")
	place(p,Vector2(149,80))
	check(p._fire(Vector2.RIGHT,false,DT) and p._hitstop == 2, "Reflected wall grants hard recoil")
	var eye = r.get_node("Interior/Gaze/AbyssEye")
	p.position.x = 24
	eye._process(0)
	var left: float = eye.pupil.position.x
	p.position.x = 293
	eye._process(0)
	check(eye.target == p and left < 0 and eye.pupil.position.x > 0, "Eye tracks the player's screen position")
	place(p,Vector2(249,80))
	p._process_areas()
	check(has_fx(r,&"altar_purple_corrupt") and game._read_save().state.room == 5, "Blood altar column and checkpoint")
	for step in range(2, 9):
		game.ui.get_node("slice_language_hud").pressed.emit()
		check(game.ui.locale == LANGS[step % 8] and game.ui.lines.room.text == game.ui.strings["slice.room5"][game.ui.locale],
			"HUD cycles through room names")
	check(game.ui.lines.room.text == "Brain Mirror", "Live HUD language swap")
	clock_now += 1000
	await enter_trigger(Vector2(296,80))
	check(r.leaving and has_fx(r,&"rock_shatter"), "Touching the brain core fractures it")
	await ticks(34)
	check(game.room.number == 6, "Fracture opens the return passage")

func _chase() -> void:
	var r = game.room
	var p = r.player
	_check_room_materials(r)
	var boss = r.get_node("WhaleGhost")
	check(p.shrimp_unlocked and p.puffer_unlocked and p.octopus_unlocked, "All gifts carried into chase")
	boss.set_physics_process(false)
	place(p,Vector2(90,78))
	p._set_health(6)
	boss.position = Vector2(170,70)
	boss.drifting_y = 70
	boss._physics_process(DT)
	check(p.half_hearts == 6 and p._center().distance_to(boss.segments[0].global_position) < 10
		and not p.test_move(p.global_transform,Vector2(35,0)), "Whale shoulder overlaps and permits passage without damage")
	check(boss.find_children("*","CollisionObject2D",true,false).is_empty(), "Ghost has no blocking physics geometry")
	# Compare to the authored first frame, independently of the collision routine.
	boss.head.play(&"chase_glide")
	boss.head.frame = 0
	check(boss.head_rect() == Rect2(boss.position + Vector2(-26,-9),Vector2(59,12)), "Mirrored first-frame head bounds")
	boss.position = Vector2(90,70)
	var roars := cues.count("whale_ghost_roar")
	boss._physics_process(DT)
	check(p.half_hearts == 4 and cues.count("whale_ghost_roar") == roars+1, "Head contact costs exactly one heart with roar")
	boss.set_physics_process(true)
	var moves := {}
	for tick in 210:
		await physics_frame
		moves[boss.head.animation] = true
	check(moves.has(&"chase_glide") and moves.has(&"roar_telegraph") and moves.has(&"chomp_lunge"), "Chase, warning and lunge cycle")
	for i in 3:
		await enter_trigger(Vector2(r.CROSSINGS[i]+2,115))
		check(r.holds == i+1 and boss.head.animation == &"stunned_held"
			and r.apparition.animation == &"hold_boss" and r.apparition.sprite_frames == r.SPIRITS[i], "Spirit holds in order %d" % i)
		var held_x: float = boss.position.x
		await ticks(5)
		check(boss.position.x == held_x and p.shrimp_unlocked and p.puffer_unlocked and p.octopus_unlocked, "Hold freezes whale and preserves gifts")
		await ticks(76)
		check(boss.held_left == 0 and boss.head.animation != &"stunned_held", "Chase resumes")
	place(p,Vector2(492,150))
	p._set_health(4)
	p._try_toggle()
	check(p.inflated and p._process_areas() and p.half_hearts == 4, "Puffer gift still shields against acid on return")
	yank(r,Vector2(831,128))
	place(p,Vector2(956,128))
	p._fire(Vector2.RIGHT,false,DT)
	check(r.broken_teeth and r.get_node("Teeth").collision_layer == 0, "Final tooth barrier shattered")
	clock_now += 1000
	await enter_trigger(Vector2(1038,128))
	check(game.ui.mode == "complete" and game.ui.lines.end.text == "Daybreak on the shore"
		and game.ui.lines.gathered.text.contains("Spirits 3/3"), "Coast and English stats")
	_check_effect(game.ui.get_node("Coast"), 8, "dawn", 0.80)
	game.ui.get_node("slice_lang").pressed.emit()
	check(game.ui.lines.end.text == "海岸破晓" and game.ui.lines.gathered.text.contains("橘子 1"), "Chinese ending stats")

func _check_effect(item: CanvasItem, index: int, param: String, base: float) -> void:
	var mat := item.material as ShaderMaterial
	check(mat != null and mat.shader.resource_path.get_file().begins_with("%02d_" % index),
		"Live shader %d on %s" % [index,item.name])
	if mat == null:
		return
	for reduction in [0,50,100,0]:
		assist.configure({"flash_reduction":reduction}, false)
		check(is_equal_approx(mat.get_shader_parameter(param), base * (1.0 - reduction / 100.0)),
			"%s follows %d%% reduction" % [param,reduction])
	check(item.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Nearest pixels on " + String(item.name))

func _check_flash(p, mode: int) -> void:
	check(p.flash_layer.material.get_shader_parameter("flash_mode") == mode and p.flash_layer.visible, "Resolved impact mode %d" % mode)
	assist.configure({"flash_reduction":50}, false)
	check(is_equal_approx(p.flash_layer.self_modulate.a, 0.5), "Half flash blends over the original body")
	assist.configure({"flash_reduction":100}, false)
	check(not p.flash_layer.visible and p.body_sprite.visible, "Zero flash preserves the player")
	assist.configure({"flash_reduction":0}, false)

func _check_room_materials(r) -> void:
	check(r.player.body_sprite.material.shader == r.player.IMPACT_SHADER, "Player feedback material")
	for path in ["Orange/Art","Anchor/Art","Altar/Art"]:
		if r.has_node(path):
			_check_effect(r.get_node(path), 7, "outline", 0.88)
	if r.number < 6:
		var names := ["Caustics","AcidSurface","WindStream","HeartPulse","Reflection"]
		var region = r.get_node(names[r.number - 1])
		check(region.texture == region.source.get_texture() and region.source.size == region.source_rect.size
			and (region.source.canvas_cull_mask & region.visibility_layer) == 0, "Native-size source excludes its own output")
	match r.number:
		1: _check_effect(r.get_node("Caustics"), 1, "strength", 0.72)
		4: _check_effect(r.get_node("HeartPulse"), 4, "pressure", 0.84)
		2: _check_effect(r.get_node("AcidSurface"), 2, "strength", 0.83)
		3: _check_effect(r.get_node("WindStream"), 3, "strength", 0.78)
		5: _check_effect(r.get_node("Reflection"), 5, "ripple_px", 2.0)
		6:
			var boss = r.get_node("WhaleGhost")
			_check_effect(boss.head, 6, "aura", 0.86)
			check(boss.head.material.get_shader_parameter("head_mask") == 1.0, "Head mask")
			for segment in boss.segments:
				_check_effect(segment, 6, "aura", 0.86)
				check(segment.material != boss.head.material and segment.material.get_shader_parameter("head_mask") == 0.0, "Independent spectral body mask")

func _read_events(path: String) -> Array:
	var rows := []
	var file := FileAccess.open(path, FileAccess.READ)
	check(file != null, "Open engine output " + path)
	if file == null:
		return rows
	var ms := 0
	var csv_trace := path.ends_with(".csv")
	if csv_trace:
		check(file.get_csv_line() == PackedStringArray(["sid","seq","ms","room","action","data"]), "Action CSV header")
	while file.get_position() < file.get_length():
		var row: Variant
		if csv_trace:
			var fields := file.get_csv_line()
			check(fields.size() == 6, "Action CSV columns")
			if fields.size() != 6:
				break
			row = {"sid":fields[0], "seq":int(fields[1]), "ms":int(fields[2]),
				"room":fields[3], "event":fields[4], "data":JSON.parse_string(fields[5])}
		else:
			row = JSON.parse_string(file.get_line())
		check(row is Dictionary, "One JSON object per line")
		if not row is Dictionary:
			break
		check(row.sid == game.telemetry.sid and row.seq == rows.size() + 1 and row.ms >= ms, "Ordered runtime events")
		ms = int(row.ms)
		rows.append(row)
	file.close()
	return rows

func _verify_telemetry() -> void:
	var required := {"shrimp_shot":"G02","player_damage":"G01","ability_unlock":"G03","anchor_yank":"G04",
		"mirror_cross":"G05","boss_contact":"G06","orange_collect":"G01","room_reset":"G01"}
	for path in [telemetry_file, telemetry_file.get_basename() + ".actions.csv"]:
		var rows := _read_events(path)
		if rows.is_empty():
			check(false, "Nonempty six-act session")
			continue
		var entered := []
		var exited := []
		for row in rows:
			if row.event == "room_enter":
				entered.append(row.room)
			elif row.event == "room_leave" and row.data.result == "cleared":
				exited.append(row.room)
			elif path != telemetry_file and required.get(row.event) == row.room:
				required.erase(row.event)
		check(rows[0].event == "session_start" and rows[0].ms == 0 and rows[0].data.source == "runtime"
			and rows[-1].event == "session_end" and rows[-1].data.result == "coast", "Session brackets")
		check(entered == ["G01","G02","G03","G04","G05","G06"] and exited == entered, "Six real room visits")
	check(required.is_empty(), "Missing runtime actions " + str(required.keys()))
