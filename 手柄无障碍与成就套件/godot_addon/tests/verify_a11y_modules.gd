extends SceneTree
const Inputs := preload("../input_profile_manager.gd")
const Assist := preload("../accessibility_manager.gd")
const Run := preload("../achievement_and_speedrun.gd")
var failures: Array[String] = []
var checks := 0
var now := 100000
var captions: Array = []
var ids: Array = []
var observed_splits: Array = []

class OfflineSteam:
	extends RefCounted
	var ids: Array = []
	var stores := 0
	func setAchievement(id: String) -> bool:
		ids.append(id)
		return true
	func storeStats() -> bool:
		stores += 1
		return true

func _initialize() -> void:
	go.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL ", message)

func go() -> void:
	var input := Inputs.new()
	input.name = "WRInput"
	root.add_child(input)
	check_input(input)
	var assist := Assist.new()
	assist.name = "WRAssist"
	assist.config_path = "user://probe_assist.cfg"
	root.add_child(assist)
	check_assist(assist, input)
	var run := Run.new()
	run.clock_ms = func(): return now
	run.save_path = "user://probe_records.json"
	root.add_child(run)
	check_run(run)
	if failures.is_empty():
		print("WR_A11Y_PASS checks=%d achievements=%d splits=%d" % [checks, ids.size(), observed_splits.size()])
	quit(0 if failures.is_empty() else 1)

func check_input(m: Inputs) -> void:
	expect(Inputs.classify("Sony DualSense") == Inputs.PS, "Sony")
	expect(Inputs.classify("Steam Deck Controller") == Inputs.DECK, "Deck")
	expect(Inputs.classify("XInput") == Inputs.XBOX, "Xbox")
	for i in 8:
		var direction := Vector2.RIGHT.rotated(i * PI / 4)
		expect(m.quantize(direction).is_equal_approx(direction), "8-way aim %d" % i)
	m.quantize(Vector2.ZERO)
	expect(m.quantize(Vector2.LEFT * 0.239).is_equal_approx(Vector2.RIGHT.rotated(-PI/4)), "drift holds last aim")
	expect(m.quantize(Vector2.LEFT * 0.24).is_equal_approx(Vector2.LEFT), "entry radius")
	m.quantize(Vector2.RIGHT)
	expect(m.quantize(Vector2.RIGHT.rotated(deg_to_rad(26))).is_equal_approx(Vector2.RIGHT), "sector hysteresis")
	expect(m.quantize(Vector2.RIGHT.rotated(deg_to_rad(29))).is_equal_approx(Vector2(1, 1).normalized()), "leave sector")
	expect(m.quantize(Vector2.DOWN * .20).is_equal_approx(Vector2.DOWN), "radial hysteresis")
	expect(m.quantize(Vector2.LEFT * .17).is_equal_approx(Vector2.DOWN), "release holds aim")
	var pad := InputEventJoypadButton.new()
	pad.device = 3
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	for family in [Inputs.XBOX, Inputs.DECK, Inputs.PS]:
		m.override_device(3, family)
		m._input(pad)
		expect(m.profile == family and m.device == 3, "active device " + family)
		expect(m.glyph("wr_shoot") == {"Xbox":"RT", "PlayStation":"R1", "Steam Deck":"R2"}[family], "shoot prompt " + family)
		var trigger := m._axis(JOY_AXIS_TRIGGER_LEFT, 3)
		var lb := m._button(JOY_BUTTON_LEFT_SHOULDER, 3)
		expect(trigger.is_action("wr_reset" if family == Inputs.PS else "wr_cling"), "trigger " + family)
		expect(lb.is_action("wr_cling" if family == Inputs.PS else "wr_reset"), "shoulder " + family)
		expect(not lb.is_action("wr_reset" if family == Inputs.PS else "wr_cling"), "no double action " + family)
	m._input(InputEventMouseMotion.new())
	expect(m.profile == Inputs.KEYBOARD and m.glyph("wr_reset") == "R", "mouse switch")
	var motion := m._axis(JOY_AXIS_RIGHT_X, 3)
	motion.axis_value = .009
	m._input(motion)
	expect(m.profile == Inputs.KEYBOARD, "axis drift cannot steal prompt")
	motion.axis_value = .7
	m._input(motion)
	expect(m.profile == Inputs.PS, "axis switch")
	m._input(InputEventKey.new())
	expect(m.profile == Inputs.KEYBOARD, "keyboard switch")
	expect(m.aim(Vector2(-9, 8)).is_equal_approx(Vector2(-1, 1).normalized()), "mouse 8-way")
	expect(pad.is_action("wr_jump"), "Cross/A maps to jump")
	for action in m.COMMANDS + m.MOVEMENT + m.AIM_AXES:
		expect(InputMap.action_get_events(action).size() > 0, "map " + action)
	m.single_stick = true
	expect(m.aim_from_sticks(Vector2.UP, Vector2.LEFT).is_equal_approx(Vector2.UP), "one stick")
	m.single_stick = false
	expect(m.aim_from_sticks(Vector2.UP, Vector2.LEFT).is_equal_approx(Vector2.LEFT), "dual stick")
	var keyboard_shift := m._key(KEY_SHIFT)
	expect(keyboard_shift.is_action("wr_cling"), "shift binding")
	m._on_connection(3, false)

func check_assist(a: Assist, m: Inputs) -> void:
	expect(a.max_hearts() == 3 and a.damage("acid", 2) == 2, "assist defaults")
	for s in [70, 80, 90, 100]:
		a.configure({"speed_percent": s}, false)
		expect(is_equal_approx(Engine.time_scale, s / 100.0), "speed %d" % s)
	a.configure({"speed_percent": 93, "extra_hearts": true, "acid_safe": true, "single_stick": true,
		"high_contrast": true, "captions": true, "flash_reduction": 50, "hitstop_reduction": 50})
	expect(a.speed_percent == 100 and a.max_hearts() == 5 and m.single_stick, "tier guard and settings")
	expect(a.damage("acid", 2) == 0 and a.damage("spike", 2) == 2, "acid only")
	expect(a.flash_alpha(.6) == .3 and a.hitstop_frames(6) == 3, "half FX")
	a.configure({"flash_reduction": 101, "hitstop_reduction": -1}, false)
	expect(a.flash_alpha(1) == 0 and a.hitstop_frames(6) == 6, "clamp limits")
	a.configure({"hitstop_reduction": 100}, false)
	expect(a.hitstop_frames(6) == 0, "no hitstop")
	var uniforms := []
	for entry in a.PATTERN.get_shader_uniform_list():
		uniforms.append(entry.name)
	expect("material_kind" in uniforms and "strength" in uniforms, "shader compiled and exposes both uniforms")
	for i in 4:
		var mat := a.wall_material(i)
		expect(mat.get_shader_parameter("material_kind") == i and mat.get_shader_parameter("strength") == 1.0, "wall %d" % i)
	var hud := Control.new()
	root.add_child(hud)
	var cap := a.add_caption_capsule(hud)
	a.caption_requested.connect(func(id, cn, en): captions.append([id, cn, en]))
	for cue in a.CUES:
		a.sound_cue(cue)
		expect(cap.visible and cap.label.text == "\n".join(a.CUES[cue]), "capsule " + cue)
	a.sound_cue("unknown")
	a.configure({"captions": false, "high_contrast": false}, false)
	a.sound_cue("whale_ghost_roar")
	expect(not cap.visible and captions.size() == 4, "silent captions and unknown cue")
	expect(a.wall_material(2).get_shader_parameter("strength") == 0.0, "overlay off")
	var second := Assist.new()
	second.config_path = a.config_path
	root.add_child(second)
	expect(second.captions and second.flash_reduction == 50 and second.single_stick, "settings reloaded")
	second.free()
	var options := preload("../assist_options.gd").new()
	hud.add_child(options)
	expect(options.get_child_count() == 10, "settings controls")
	var menu := a.add_pause_menu(hud)
	m.override_device(3, Inputs.XBOX)
	var start := m._button(JOY_BUTTON_START, 3)
	start.pressed = true
	menu._input(start)
	expect(paused and menu.visible, "Start opens pause")
	menu._input(start)
	expect(not paused and not menu.visible, "Start resumes")
	paused = true
	menu._input(start)
	expect(paused and not menu.visible, "host retains its own pause")
	paused = false
	hud.free()

func check_run(r: Run) -> void:
	var steam := OfflineSteam.new()
	r._steam = steam
	r.achievement_unlocked.connect(func(id): ids.append(id))
	r.split_recorded.connect(func(id, cumulative, duration): observed_splits.append([id, cumulative, duration]))
	for cue in r.EVENTS:
		r.record_event(cue)
		r.record_event(cue)
	for i in 7:
		r.shot_fired(Vector2.RIGHT.rotated(i * PI / 4))
	r.shot_fired(Vector2.ZERO)
	expect(not r.unlocked.has("WR_COMPASS"), "7/8 directions")
	r.shot_fired(Vector2.RIGHT.rotated(-PI/4))
	r.start_run()
	expect(not r.cross_door("R06", "R07"), "skip rejected")
	now += 37
	paused = true
	now += 500
	r.set_pause_source("menu", true)
	paused = false
	now += 750
	expect(r.elapsed_ms() == 37 and not r.cross_door("R01", "R02"), "overlapping pauses")
	r.set_pause_source("menu", false)
	now += 63
	expect(r.elapsed_ms() == 100, "precise resume")
	for room in range(1, 31):
		var source := "R%02d" % room
		var dest := "SEA" if room == 30 else "R%02d" % (room + 1)
		if room in [27, 28, 29]:
			dest = {27:"R20", 28:"R15", 29:"R09"}[room]
		now += 101
		expect(not r.cross_door(source, "R00"), "wrong exit")
		expect(r.cross_door(source, dest), "valid " + source)
		expect(not r.cross_door(source, dest), "duplicate " + source)
	expect(r.elapsed_ms() == 3130 and r.best_segments.R01 == 201 and r.best_segments.A01 == 504, "IGT and segments")
	now += 15000
	expect(r.elapsed_ms() == 3130 and r.pb.splits_ms.R30 == 3130, "finish clock frozen")
	expect(ids.size() == 16 and r.unlocked.size() == 16 and steam.stores == 16, "16 unique Steam/local unlocks")
	expect(steam.ids == ids and observed_splits.size() == 36, "Steam IDs and split signals")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://community/steam_achievements_16.json"))
	for row in catalog.achievements:
		expect(r.unlocked.has(row.api_name), "published API " + row.api_name)
	r.start_run()
	now += 20
	r.cross_door("R01", "R02")
	expect(r.best_segments.R01 == 20 and r.pb.splits_ms.R01 == 201, "gold independent of PB")
	var restored := Run.new()
	restored.save_path = r.save_path
	root.add_child(restored)
	expect(restored.unlocked.size() == 16 and restored.pb.total_ms == 3130 and restored.best_segments.R01 == 20, "JSON round trip")
	restored._steam = steam
	restored.sync_steam()
	expect(steam.ids.size() == 32 and steam.stores == 17, "reconnect batch")
	restored.free()
	var slow := Run.new()
	slow.save_path = "user://slow.json"
	slow.clock_ms = r.clock_ms
	root.add_child(slow)
	slow.start_run()
	now += 1800000
	slow.record_event("death")
	for n in range(1, 31):
		slow.cross_door("R%02d" % n, "SEA" if n == 30 else "R%02d" % (n+1))
	expect(not slow.unlocked.has("WR_UNBROKEN") and not slow.unlocked.has("WR_UNDERTOW"), "strict speed/death conditions")
	slow.free()
