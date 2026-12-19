extends Control
## 中文菜单只在标题和存档选择层显示。海面与主角在 Source/World 中渲染。

const Resonance := preload("res://scripts/title_resonance.gd")
const CREST := preload("res://assets/ui/title_crest.png")
const SHRINE := preload("res://assets/ui/title_shrine.png")
const BAR := preload("res://assets/ui/title_bar.png")
const OceanStage := preload("res://scripts/title_ocean_stage.gd")
const SaveStore := preload("res://scripts/save_store.gd")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const HUD_ICONS := preload("res://assets/ui/hud_icons_sheet.png")
const HIPPO_SHEET := preload("res://assets/sprites/hippo_base_sheet.png")

enum Phase { HIDDEN, TITLE, SLOTS, INTRO, WAKEUP }

const ACT_INKS := [
	Color("#51c1ae"), Color("#acd56b"), Color("#72c6ee"),
	Color("#db6a83"), Color("#ab87df"), Color("#e4b865"),
]
const DELETE_HOLD_SEC := 0.80
const INTRO_DURATION := 11.05
const WAKEUP_DURATION := 1.15

const ENCOUNTER := preload("res://assets/ui/title_encounter.jpg")
const SURFACE := preload("res://scripts/title_surface.gdshader")
var _art := TextureRect.new()
var _water := ShaderMaterial.new()
var _main: Node
var _stage: OceanStage
var _canvas: StageCanvas
var _wake: WakeFX
var _heartbeat: Resonance
var _bubbles: Resonance
var phase: int = Phase.HIDDEN
var time_sec := 0.0
var intro_t := 0.0
var wakeup_t := 0.0
var menu := preload("res://scripts/title_menu.gd").new()
var new_slot := false
var slot_sel := 0
var slots: Array[Dictionary] = []
var delete_hold := 0.0
var _delete_key_down := false
var _delete_mouse_down := false
var skip_prompt_left := 0.0
var _fired_cues := {}
var _delete_slot := -1
var _slot_entry := false
var _wake_tint := Color.WHITE

func _init() -> void:
	name = "TitleScreenFX"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(main_node: Node) -> void:
	_main = main_node

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.texture = ENCOUNTER
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water.shader = SURFACE
	_art.material = _water
	add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = StageCanvas.new()
	_canvas.ui = self
	add_child(_canvas)
	# 草稿原图自带编辑器灰边。美术交 16:9 成图后直接展示整幅。
	if ENCOUNTER.get_size() == Vector2(1272, 904):
		_water.set_shader_parameter("artwork", Vector4(18.0/1272, 18.0/904, 1237.0/1272, 875.0/904))
	menu.screen = self
	add_child(menu)

func at_sea() -> bool:
	return _stage != null

func suspend_room() -> void:
	var room: Node2D = _main.room
	room.hide()
	room.process_mode = Node.PROCESS_MODE_DISABLED
	_set_gameplay_active(false)
	_main.mount_shader(1, true)
	_main.crt_mat.set_shader_parameter("glitch", 0.0)
	_main.camera.zoom = Vector2(2, 2)
	_main.camera.limit_right = 512
	_main.camera.limit_bottom = OceanStage.SEA_HEIGHT
	_stage.bind_light(room)

func _mount_sea() -> void:
	if at_sea():
		return
	_stage = OceanStage.new()
	_stage.camera = _main.camera
	_stage.player = _main.player
	_main.get_node("Source/World").add_child(_stage)
	_stage.place_on_cliff()
	suspend_room()

func _unmount_sea() -> void:
	if not at_sea():
		return
	_stage.end_dive()
	_stage.free()
	_stage = null
	_main.room.process_mode = Node.PROCESS_MODE_INHERIT
	_main.room.show()
	_main.camera.zoom = Vector2.ONE * _main.ZOOM_PRESETS[_main.zoom_index]
	_main.player.show()
	_main.player.get_node("Visual").modulate = Color.WHITE
	_restore_player_visual()

func _refresh_stage() -> void:
	if phase == Phase.HIDDEN:
		return
	if at_sea():
		_stage.advance(time_sec)
	var fading := phase == Phase.INTRO and _slot_entry and intro_t < 0.64
	_art.visible = phase == Phase.SLOTS or fading or (phase == Phase.TITLE
		and (menu.gallery.active or menu.controls.active or menu.settings))
	if _art.visible:
		_art.modulate.a = 1.0 - smoothstep(0.0, 0.64, intro_t) if fading else 1.0
		_water.set_shader_parameter("slots", phase != Phase.TITLE or menu.gallery.active or menu.controls.active)
	menu.visible = phase == Phase.TITLE or phase == Phase.SLOTS
	menu.scale = size / Vector2(640, 360)
	menu.queue_redraw()
	_canvas.scale = size / Vector2(320, 180)
	_canvas.queue_redraw()

func is_blocking_gameplay() -> bool:
	return phase != Phase.HIDDEN

func open_title() -> void:
	phase = Phase.TITLE
	intro_t = 0.0
	_mount_sea()
	visible = true
	delete_hold = 0.0
	_delete_key_down = false
	_delete_mouse_down = false
	skip_prompt_left = 0.0
	refresh_slots()
	menu.reset()
	_set_gameplay_active(false)
	var audio := _audio()
	if audio != null:
		audio.change_music("07_sky_garden")
	_refresh_stage()

func slot_allowed(idx: int, creating := new_slot) -> bool:
	if idx < 0 or idx >= slots.size():
		return false
	var slot := slots[idx]
	if creating:
		return not slot.exists and not slot.get("blocked", false)
	return slot.exists and _main.rooms.has(slot.get("room", ""))

func first_slot(creating: bool) -> int:
	for i in slots.size():
		if slot_allowed(i, creating):
			return i
	return -1

func open_slots(creating := false) -> void:
	refresh_slots()
	var initial := first_slot(creating)
	if initial == -1:
		open_title()
		return
	new_slot = creating
	phase = Phase.SLOTS
	visible = true
	delete_hold = 0.0
	_delete_key_down = false
	_delete_mouse_down = false
	slot_sel = initial
	_sfx("menu_touch", -4.0)
	_refresh_stage()

func _cycle_slot(direction: int) -> void:
	for step in range(1, slots.size() + 1):
		var idx := posmod(slot_sel + step * direction, slots.size())
		if slot_allowed(idx):
			slot_sel = idx
			break
	delete_hold = 0.0
	_delete_slot = -1
	_sfx("menu_touch", -6.0)

func refresh_slots() -> void:
	slots.clear()
	var wpath := ""
	var b_override := ""
	var rmap := {}
	if is_instance_valid(_main):
		wpath = String(_main.get("_world_path"))
		b_override = String(_main.get("_slot_base_override"))
		rmap = _main.get("rooms") if _main.get("rooms") is Dictionary else {}
	for i in SaveStore.SLOT_COUNT:
		if wpath.is_empty():
			slots.append({"exists": false, "slot": i, "act": 1, "hearts": 2,
				"abilities": {"shrimp": false, "puffer": false, "octopus": false}, "special_count": 0})
		else:
			var info := SaveStore.slot_summary(wpath, i, b_override, rmap)
			# 读取失败的文件不能视为空槽。
			info.blocked = not info.exists and FileAccess.file_exists(SaveStore.slot_path(wpath, i, b_override))
			slots.append(info)

func start_intro_cutscene() -> void:
	_slot_entry = phase == Phase.SLOTS
	phase = Phase.INTRO
	if _heartbeat == null:
		_heartbeat = Resonance.new()
		_bubbles = Resonance.new()
		_heartbeat.prepare(true)
		_bubbles.prepare(false)
		add_child(_heartbeat)
		add_child(_bubbles)
	_mount_sea()
	visible = true
	intro_t = 0.0
	_stage.begin_dive()
	skip_prompt_left = 0.0
	_fired_cues.clear()
	_set_gameplay_active(false)
	_refresh_stage()

func close_all() -> void:
	_unmount_sea()
	if phase == Phase.WAKEUP and is_instance_valid(_main.player):
		_main.player.get_node("Visual").modulate = _wake_tint
	phase = Phase.HIDDEN
	if is_instance_valid(_wake):
		_wake.free()
		_wake = null
	visible = false
	_restore_player_visual()
	_set_gameplay_active(true)

func _set_gameplay_active(active: bool) -> void:
	if not is_instance_valid(_main):
		return
	if is_instance_valid(_main.player):
		_main.player.set_physics_process(active)
	if _main.hud != null:
		_main.hud.visible = active

func _restore_player_visual() -> void:
	if is_instance_valid(_main) and is_instance_valid(_main.player):
		var vis := _main.player.get_node_or_null("Visual") as Node2D
		if vis != null:
			vis.position = Vector2.ZERO
			vis.rotation = 0.0
			vis.scale = Vector2.ONE

func _audio() -> Node:
	return get_tree().root.get_node_or_null("AudioManager") if is_inside_tree() else null

func _sfx(id: String, gain_db := 0.0) -> void:
	var a := _audio()
	if a != null and a.has_method("effect"):
		a.effect(id, gain_db, phase == Phase.INTRO)

func _cue(stamp: float, key: String, clip: String, gain_db := 0.0) -> void:
	if intro_t >= stamp and not _fired_cues.has(key):
		_fired_cues[key] = true
		_sfx(clip, gain_db)

func _process(dt: float) -> void:
	if phase == Phase.HIDDEN:
		return
	time_sec += dt
	skip_prompt_left = maxf(0.0, skip_prompt_left - dt)
	if phase == Phase.SLOTS:
		var holding := _delete_key_down or _delete_mouse_down
		var can_del := slot_sel >= 0 and slot_sel < slots.size() and bool(slots[slot_sel].get("exists", false))
		if holding and can_del and _delete_slot == slot_sel:
			delete_hold += dt
			if delete_hold >= DELETE_HOLD_SEC:
				delete_hold = 0.0
				_delete_key_down = false
				_delete_mouse_down = false
				if is_instance_valid(_main) and _main.has_method("delete_save_slot"):
					_main.delete_save_slot(slot_sel)
				refresh_slots()
				slot_sel = first_slot(false)
				if slot_sel == -1:
					open_title()
				_sfx("chest_unlock", -3.0)
		else:
			delete_hold = 0.0
			_delete_slot = -1
	elif phase == Phase.INTRO:
		intro_t = minf(INTRO_DURATION, intro_t + dt)
		if _stage.simulate(intro_t):
			_sfx("hippo_jump", -12.0)
		_drive_intro_audio()
		if intro_t >= INTRO_DURATION:
			_finish_intro_into_wakeup()
	elif phase == Phase.WAKEUP:
		wakeup_t += dt
		_drive_wakeup_anim()
		if wakeup_t >= WAKEUP_DURATION:
			close_all()
	_refresh_stage()

func _drive_intro_audio() -> void:
	if intro_t >= OceanStage.HARD_CUT_T:
		if not _fired_cues.has("hard_cut"):
			_fired_cues["hard_cut"] = true
			_heartbeat.stop()
			_bubbles.stop()
			var cut_audio := _audio()
			if cut_audio != null and cut_audio.has_method("stop_all"):
				cut_audio.stop_all()
		return
	_cue(OceanStage.JUMP_T, "jump", "hippo_jump", -4.0)
	_cue(OceanStage.FRUIT_SPLASH_T, "fruit", "puffer_water_breach", -16.0)
	_cue(OceanStage.SUBMERGE_T, "submerge", "puffer_water_breach", -6.5)
	if intro_t >= OceanStage.SUBMERGE_T and not _fired_cues.has("quiet"):
		_fired_cues["quiet"] = true
		var a := _audio()
		if a != null:
			a.current_track = ""
			a.set_process(true)
	for stamp in [3.16, 4.28, 6.45, 8.92]:
		if intro_t >= stamp and not _fired_cues.has(stamp):
			_fired_cues[stamp] = true
			_bubbles.play()
	# Beat 2 -> Beat 3: Accelerating Jaws semitone bass ostinato (E1 -> F1).
	const JAWS_OSTINATO := [
		[4.82, 0, -2.0], [5.30, 1, -1.6],
		[5.98, 0, -1.4], [6.36, 1, -1.0],
		[6.92, 0, -0.8], [7.21, 1, -0.5],
		[7.60, 0, -0.3], [7.82, 1, 0.0],
		[8.14, 0, 0.3], [8.31, 1, 0.6],
		[8.58, 0, 0.8], [8.73, 1, 1.0],
		[8.98, 0, 1.1], [9.12, 1, 1.3],
		[9.36, 0, 1.4], [9.49, 1, 1.5],
		[9.72, 0, 1.6], [9.84, 1, 1.8],
	]
	for pulse in JAWS_OSTINATO:
		if intro_t >= pulse[0] and not _fired_cues.has(pulse[0]):
			_fired_cues[pulse[0]] = true
			_heartbeat.play_note(int(pulse[1]), float(pulse[2]))
			_main.shake_camera(1.25 if pulse[0] < 8.0 else 1.85, 0.12)
	if intro_t >= 8.06 and not _fired_cues.has("roar"):
		_main.shake_camera(3.2, 0.35)
	_cue(8.06, "roar", "whale_ghost_roar", -3.5)
	_cue(8.32, "inhale", "bill_inhale", -2.5)
	_cue(10.01, "swallow", "bill_swallow", -1.5)

func _finish_intro_into_wakeup() -> void:
	_heartbeat.stop()
	_bubbles.stop()
	_unmount_sea()
	if is_instance_valid(_main) and _main.has_method("begin_new_game_in_first_room"):
		_main.begin_new_game_in_first_room()
	phase = Phase.WAKEUP
	var player: CharacterBody2D = _main.player
	# Physics is paused during wakeup; settle feet vertically onto the floor directly beneath start spawn.
	var down := Vector2.DOWN * 16
	var landing := player.move_and_collide(down, true)
	if landing and landing.get_normal().dot(Vector2.UP) > 0.7:
		player.move_and_collide(down)
	_wake_tint = player.get_node("Visual").modulate
	_wake = WakeFX.new()
	_wake.z_index = 12
	player.add_child(_wake)
	wakeup_t = 0.0
	_fired_cues.clear()
	_set_gameplay_active(false)
	_drive_wakeup_anim()
	_refresh_stage()

func _drive_wakeup_anim() -> void:
	if not is_instance_valid(_main) or not is_instance_valid(_main.player):
		return
	var vis := _main.player.get_node_or_null("Visual") as Node2D
	if vis == null:
		return
	_wake.elapsed = wakeup_t
	_wake.queue_redraw()
	vis.modulate = Color(0.56, 0.53, 0.66).lerp(_wake_tint, smoothstep(0.17, 0.67, wakeup_t))
	if wakeup_t < 0.46:
		var p := wakeup_t / 0.46
		vis.position = Vector2(0.0, lerpf(-34.0, 0.0, p * p))
		vis.scale = Vector2(0.9, 1.12)
	else:
		if not _fired_cues.has("splat"):
			_fired_cues["splat"] = true
			_main.player.body_sprite.play(&"idle")
			_sfx("hippo_land", -1.5)
			_main.shake_camera(2.2, 0.14)
		var rec := wakeup_t - 0.46
		var squash := 0.35 * cos(rec * 23.0) * exp(-rec * 9.0)
		var shake := smoothstep(0.18, 0.32, rec) * (1.0 - smoothstep(0.47, 0.76, rec))
		vis.position = Vector2(roundf(shake * sin(rec * 47.0) * 2), 0)
		vis.scale = Vector2(1.0 + squash, 1.0 - squash)

func _activate_slot(idx: int) -> void:
	refresh_slots()
	if not slot_allowed(idx):
		return
	slot_sel = idx
	var exists := bool(slots[idx].get("exists", false))
	_sfx("altar_save_chime" if exists else "menu_touch", -5.0)
	if exists:
		_unmount_sea()
		_main.load_existing_slot(idx)
		close_all()
	else:
		_main.prepare_new_slot(idx)
		start_intro_cutscene()

func handle_input(event: InputEvent) -> bool:
	if phase == Phase.HIDDEN:
		return false
	if phase == Phase.WAKEUP:
		return true
	if phase == Phase.INTRO:
		if (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]) or (
				event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START) or (
				event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			if skip_prompt_left > 0.05:
				_finish_intro_into_wakeup()
			else:
				skip_prompt_left = 2.4
			if _canvas != null:
				_canvas.queue_redraw()
		return true

	if phase == Phase.TITLE:
		menu.handle(event)
		return true

	if event is InputEventKey and event.keycode in [KEY_R, KEY_DELETE, KEY_BACKSPACE]:
		if not new_slot and not event.echo:
			_delete_slot = slot_sel if event.pressed else -1
			_delete_key_down = event.pressed
			if not event.pressed:
				delete_hold = 0.0
		return true

	var key := KEY_NONE
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		key = {JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
			JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_START: KEY_ENTER,
			JOY_BUTTON_B: KEY_ESCAPE}.get(event.button_index, KEY_NONE)
	match key:
		KEY_LEFT, KEY_A: _cycle_slot(-1)
		KEY_RIGHT, KEY_D: _cycle_slot(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_J: _activate_slot(slot_sel)
		KEY_ESCAPE: _back_to_title()

	if event is InputEventMouse:
		var mp: Vector2 = event.position * Vector2(320, 180) / size
		if event is InputEventMouseMotion:
			if _delete_mouse_down and (slot_sel >= _canvas.trash_rects.size() or not _canvas.trash_rects[slot_sel].has_point(mp)):
				_delete_mouse_down = false
				delete_hold = 0.0
			for i in _canvas.slot_rects.size():
				if _canvas.slot_rects[i].has_point(mp) and slot_sel != i and slot_allowed(i):
					slot_sel = i
					_delete_slot = -1
					delete_hold = 0.0
					_sfx("menu_touch", -8.0)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_delete_mouse_down = false
				delete_hold = 0.0
				return true
			if _canvas.back_rect.has_point(mp):
				_back_to_title()
				return true
			for i in _canvas.trash_rects.size():
				if not new_slot and _canvas.trash_rects[i].has_point(mp):
					slot_sel = i
					_delete_slot = i
					_delete_mouse_down = true
					return true
			for i in _canvas.slot_rects.size():
				if _canvas.slot_rects[i].has_point(mp):
					_activate_slot(i)
					return true
	return true

func _back_to_title() -> void:
	phase = Phase.TITLE
	_delete_key_down = false
	_delete_mouse_down = false
	delete_hold = 0.0
	_sfx("menu_touch", -6.0)
	_refresh_stage()

class StageCanvas extends Node2D:
	const GOLD := Color("#ffe6a0")
	const PEARL := Color("#9de8fa")
	const SPIRITS := ["shrimp", "puffer", "octopus"]
	const ICONS := [Vector2(16, 16), Vector2(64, 16), Vector2(16, 32)]
	var ui
	var slot_rects: Array[Rect2] = []
	var trash_rects: Array[Rect2] = []
	var back_rect := Rect2(9, 9, 28, 20)

	func _draw() -> void:
		match ui.phase:
			Phase.TITLE:
				_title()
			Phase.SLOTS:
				_cards(1.0)
			Phase.INTRO:
				if ui._slot_entry and ui.intro_t < 0.64:
					_cards(1.0 - smoothstep(0.0, 0.64, ui.intro_t))
				if ui.skip_prompt_left > 0.05:
					Keycaps.draw_glyph(self, Vector2(293, 159), "SKIP", 2, Color(GOLD, minf(1.0, ui.skip_prompt_left)))

	func _star(pos: Vector2, color: Color, radius: int) -> void:
		draw_rect(Rect2(pos - Vector2(radius, 0), Vector2(radius * 2 + 1, 1)), color)
		draw_rect(Rect2(pos - Vector2(0, radius), Vector2(1, radius * 2 + 1)), color)
		draw_rect(Rect2(pos, Vector2.ONE), Color(Color.WHITE, color.a))

	func _title() -> void:
		if ui._art.visible:
			return
		draw_texture(CREST,Vector2(21,7))
		for i in 48:
			var opacity := 0.58*smoothstep(0,26,i)
			draw_rect(Rect2(176+i*3,44,3,136),Color(OceanStage.NIGHT,opacity))
			for j in 8:
				draw_rect(Rect2(176+i*3,28+j*2,3,2),Color(OceanStage.NIGHT,opacity*j/8.0))
		for i in 8:
			var height := fposmod(ui.time_sec * (3 + i % 3) + i * 31, 69)
			var x := 183 + i * 15 + sin(ui.time_sec + i) * 2
			draw_rect(Rect2(roundf(x), 173 - floorf(height), 1, 1), Color(PEARL, 0.58 * sin(PI * height / 69)))

	func _stamp(pos: Vector2, pixels: Array, ink: Color) -> void:
		for y in pixels.size():
			for x in pixels[y].length():
				if pixels[y][x] == "+":
					draw_rect(Rect2(pos + Vector2(x, y), Vector2.ONE), ink)

	func _cards(alpha: float) -> void:
		slot_rects.clear()
		trash_rects.clear()
		_star(Vector2(12, 19), Color(PEARL, alpha), 1)
		_stamp(back_rect.get_center() - Vector2(5, 3), ["...++.....","..++......",".++.......","++++++++++",
			".++.......","..++......","...++....."], Color(PEARL, alpha))
		for i in ui.slots.size():
			var slot: Dictionary = ui.slots[i]
			var selected: bool = ui.slot_sel == i
			var filled := bool(slot.get("exists", false))
			var origin := Vector2(32 + i * 90, (43 if selected else 50) + roundf((1.0 - alpha) * 10))
			var center := origin + Vector2(38, 0)
			slot_rects.append(Rect2(origin, SHRINE.get_size()))
			var tint := Color(0.64, 1.25, 1.66) if selected else Color(0.28, 0.58, 1.0)
			var slot_alpha: float = alpha if ui.slot_allowed(i) else alpha * 0.35
			draw_texture(SHRINE, origin, Color(tint, slot_alpha))
			var ink := Color(Color.WHITE if selected else PEARL, alpha)
			for j in i + 1:
				_star(center + Vector2(10 * j - 5 * i, 19), ink, 2)
			if selected:
				_star(center + Vector2(0, -6), ink, 3)
			if filled:
				_progress(slot, center, slot_alpha)
				if ui.new_slot:
					trash_rects.append(Rect2())
					continue
				var bin := Rect2(center + Vector2(10, 80), Vector2(14, 14))
				trash_rects.append(bin)
				var held: float = ui.delete_hold / DELETE_HOLD_SEC if selected else 0.0
				var warning := Color("#ff7395") if held > 0 else Color("#d698ab")
				_stamp(bin.position + Vector2(2, 2), ["..+++.+..",".+..+..+.","+..+....+","+...+...+",
					"+....++.+","+...+...+","+..+....+",".+.+...+.","..+.+++.."], Color(warning, alpha))
				for j in int(held * 15):
					draw_rect(Rect2(bin.position + Vector2(j, 12), Vector2.ONE), warning)
			else:
				trash_rects.append(Rect2())
				if not ui.slot_allowed(i):
					continue
				var pearl := center + Vector2(0, 56 + roundi(1.4 * sin(ui.time_sec * 1.8 + i)))
				_stamp(pearl - Vector2(7, 7), [".....+++++.....","...++.....++...","..+.........+..",
					".+...........+.",".+...........+.","+.............+","+.............+","+.............+",
					"+.............+","+.............+",".+...........+.",".+...........+.","..+.........+..",
					"...++.....++...",".....+++++....."], Color(PEARL, alpha * 0.68))
				_stamp(pearl - Vector2(5, 5), [".....+.....",".....+.....","....+++....","....+++....",
					"..+++++++..","+++++++++++","..+++++++..","....+++....","....+++....",".....+.....",".....+....."], ink)
				for side in [-1, 1]:
					_star(pearl + Vector2(14 * side, 0), ink, 1)
					_star(pearl + Vector2(0, 17 * side), ink, 2)

	func _progress(slot: Dictionary, center: Vector2, alpha: float) -> void:
		var act := clampi(int(slot.get("act", 1)), 1, 5)
		var frame := int(ui.time_sec * 5.0) % 4
		_stamp(center + Vector2(-16, 47), ["...++++++++++++++++++++++++++...",
			".++++++++++++++++++++++++++++++.", "++++++++++++++++++++++++++++++++",
			"...+++++...++++++++++...+++++...", "....++++++++++++++++++++++++...."], Color(Color("#294869"), alpha))
		draw_rect(Rect2(center + Vector2(-13, 47), Vector2(26, 1)), Color(Color("#7cacc0"), alpha))
		draw_rect(Rect2(center + Vector2(-9, 47), Vector2(18, 1)), Color(Color("#122641"), alpha))
		draw_texture_rect_region(HIPPO_SHEET, Rect2(center + Vector2(-16, 18), Vector2(32, 32)),
			Rect2(frame * 32, 0, 32, 32), Color(0.79, 0.82, 0.9, alpha))
		if slot.get("completed", false):
			_stamp(center + Vector2(-5, 22), [".....+.....", "+...+++...+", "++..+++..++",
				"+++++++++++", ".+++++++++.", ".+++++++++."], Color(GOLD, alpha))
		for j in 5:
			var ink: Color = ACT_INKS[act - 1] if j < act else Color("#294765")
			draw_rect(Rect2(center + Vector2(j * 7 - 16, 54), Vector2(5, 2)), Color(ink, alpha))
		var hearts := clampi(int(slot.get("hearts", 2)), 2, 6)
		for j in hearts:
			_stamp(center + Vector2(j * 8 - hearts * 4 + 1, 59),
				[".++.++.", "+++++++", ".+++++.", "..+++..", "...+..."], Color(Color("#ff7499"), alpha))
		var ab: Dictionary = slot.get("abilities", {})
		for j in 3:
			var tint := Color.WHITE if ab.get(SPIRITS[j], false) else Color(0.24, 0.33, 0.49)
			draw_texture_rect_region(HUD_ICONS, Rect2(center + Vector2(-25 + j * 17, 65), Vector2(16, 16)),
				Rect2(ICONS[j], Vector2(16, 16)), Color(tint, alpha))
		var fruit := center + Vector2(-20, 84)
		_stamp(fruit, [".++++.", "++++++", "++++++", "++++++", ".++++."], Color(Color("#fe8340"), alpha))
		draw_rect(Rect2(fruit + Vector2(3, -1), Vector2(2, 1)), Color(Color("#67da81"), alpha))
		draw_rect(Rect2(fruit + Vector2.ONE, Vector2.ONE), Color(GOLD, alpha))
		var count := str(int(slot.get("special_count", 0)))
		for j in count.length():
			Keycaps.draw_glyph(self, fruit + Vector2(9 + j * 5, 0), count[j], 1, Color(GOLD, alpha))

class WakeFX extends Node2D:
	const PEARL := Color("#9de8fa")
	var elapsed := 0.0

	func _draw() -> void:
		var fade := 1.0 - smoothstep(0, 0.39, elapsed)
		draw_rect(Rect2(-528, -304, 1056, 608), Color(OceanStage.NIGHT, fade))
		var feet := Vector2.ZERO
		for i in 4:
			var rise: float = elapsed - 0.24 - i * 0.083
			if rise <= 0.0:
				continue
			var bubble := feet + Vector2(sin(i * 4 + rise * 7) * 3, -11 - rise * 35)
			var intensity := 0.8 * (1.0 - smoothstep(1.06, WAKEUP_DURATION, elapsed))
			if i % 2:
				for delta in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					draw_rect(Rect2(bubble.round() + delta, Vector2.ONE), Color(PEARL, intensity))
			else:
				draw_rect(Rect2(bubble.round(), Vector2.ONE), Color(PEARL, intensity))
		for i in 22:
			var age: float = elapsed - (0.46 if i < 12 else 0.78)
			if age < 0 or age > 0.42:
				continue
			var velocity := Vector2((1 if i % 2 else -1) * (13 + i * 13 % 43), -30 - i * 17 % 45)
			var p := feet + velocity * age + Vector2(0, 175 * age * age - (1 if i < 12 else 7))
			if p.y < feet.y:
				draw_rect(Rect2(p.round(), Vector2.ONE), Color(PEARL, 1.0 - age * 2.2))
