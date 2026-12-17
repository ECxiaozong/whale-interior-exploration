extends CanvasLayer
## 一镜到底纯无字开始页面 + 3 存档槽选择 + 《大白鲨》反差开场动画与摔落苏醒层。
## 严格遵守纯无字像素铁律（零可见文字控件、零 #000000 死黑、零抗锯齿矢量几何）。

const OceanStage := preload("res://scripts/title_ocean_stage.gd")
const SaveStore := preload("res://scripts/save_store.gd")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const WordlessHUD := preload("res://scripts/wordless_hud.gd")
const HUD_ICONS := preload("res://assets/ui/hud_icons_sheet.png")
const HIPPO_SHEET := preload("res://assets/sprites/hippo_base_sheet.png")

enum Phase { HIDDEN, TITLE, SLOTS, INTRO, WAKEUP }

const ACT_INKS := [
	Color("#51c1ae"), Color("#acd56b"), Color("#72c6ee"),
	Color("#db6a83"), Color("#ab87df"), Color("#e4b865"),
]
const DELETE_HOLD_SEC := 0.80
const INTRO_DURATION := 11.75
const WAKEUP_DURATION := 0.95

var _main: Node
var _stage: OceanStage
var _canvas: StageCanvas
var _orange_icon: ImageTexture
var phase: int = Phase.HIDDEN
var time_sec := 0.0
var intro_t := 0.0
var wakeup_t := 0.0
var title_sel := 0
var slot_sel := 0
var slots: Array[Dictionary] = []
var delete_hold := 0.0
var _delete_key_down := false
var _delete_mouse_down := false
var skip_prompt_left := 0.0
var _fired_cues := {}
var _spawn_base_y := 0.0

func _init() -> void:
	name = "TitleScreenFX"
	layer = 28
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(main_node: Node) -> void:
	_main = main_node

func _ready() -> void:
	_stage = OceanStage.new()
	_orange_icon = _stage._orange_tex
	_canvas = StageCanvas.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)

func is_blocking_gameplay() -> bool:
	return phase != Phase.HIDDEN

func open_title() -> void:
	phase = Phase.TITLE
	visible = true
	title_sel = 0
	delete_hold = 0.0
	_delete_key_down = false
	_delete_mouse_down = false
	skip_prompt_left = 0.0
	refresh_slots()
	_set_gameplay_active(false)
	var audio := _audio()
	if audio != null:
		audio.change_music("07_sky_garden")
	if _canvas != null:
		_canvas.queue_redraw()

func open_slots() -> void:
	refresh_slots()
	phase = Phase.SLOTS
	visible = true
	delete_hold = 0.0
	_delete_key_down = false
	_delete_mouse_down = false
	# 默认高亮首个已有存档槽，全空则停在 1 号槽
	slot_sel = 0
	for i in slots.size():
		if bool(slots[i].get("exists", false)):
			slot_sel = i
			break
	_sfx("menu_touch", -4.0)
	if _canvas != null:
		_canvas.queue_redraw()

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
			slots.append(SaveStore.slot_summary(wpath, i, b_override, rmap))

func start_intro_cutscene() -> void:
	phase = Phase.INTRO
	visible = true
	intro_t = 0.0
	skip_prompt_left = 0.0
	_fired_cues.clear()
	_set_gameplay_active(false)
	if _canvas != null:
		_canvas.queue_redraw()

func close_all() -> void:
	phase = Phase.HIDDEN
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
			vis.scale = Vector2.ONE

func _audio() -> Node:
	return get_tree().root.get_node_or_null("AudioManager") if is_inside_tree() else null

func _sfx(id: String, gain_db := 0.0) -> void:
	var a := _audio()
	if a != null and a.has_method("effect"):
		a.effect(id, gain_db)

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
		if holding and can_del:
			delete_hold += dt
			if delete_hold >= DELETE_HOLD_SEC:
				delete_hold = 0.0
				_delete_key_down = false
				_delete_mouse_down = false
				if is_instance_valid(_main) and _main.has_method("delete_save_slot"):
					_main.delete_save_slot(slot_sel)
				refresh_slots()
				_sfx("chest_unlock", -3.0)
		else:
			delete_hold = maxf(0.0, delete_hold - dt * 3.0)
	elif phase == Phase.INTRO:
		intro_t += dt
		_drive_intro_audio()
		if intro_t >= INTRO_DURATION:
			_finish_intro_into_wakeup()
	elif phase == Phase.WAKEUP:
		wakeup_t += dt
		_drive_wakeup_anim()
		if wakeup_t >= WAKEUP_DURATION:
			close_all()
	if _canvas != null:
		_canvas.queue_redraw()

func _drive_intro_audio() -> void:
	_cue(0.35, "pad1", "puffer_water_breach", -14.0)
	_cue(1.55, "pad2", "puffer_water_breach", -13.0)
	if intro_t >= 2.80 and not _fired_cues.has("bgm_cut"):
		_fired_cues["bgm_cut"] = true
		var a := _audio()
		if a != null and a.music != null:
			a.music.stop()
			a.current_track = ""
	# 第一波《大白鲨》双音低频心跳（小背鳍虚惊 -> 蹦出小河豚）
	_cue(3.00, "jaws_f1", "plate_press", -4.0)
	_cue(3.68, "jaws_f2", "plate_press", -2.5)
	_cue(4.18, "jaws_f3", "plate_press", -1.5)
	_cue(4.56, "puffer_gag", "puffer_inflate", -4.0)
	# 第二波深渊低频急促逼近（巨鲸上浮 -> 双眼亮起 -> 巨口吞没）
	_cue(5.85, "abyss_1", "jelly_rise", -5.0)
	_cue(6.55, "abyss_2", "plate_press", -2.0)
	_cue(7.02, "eyes_open", "relic_found", -9.0)
	_cue(7.35, "abyss_3", "jelly_charge", -6.0)
	_cue(7.85, "abyss_4", "plate_press", -1.0)
	_cue(8.25, "abyss_5", "plate_press", 0.0)
	_cue(8.58, "abyss_6", "plate_press", 0.5)
	_cue(9.05, "maw_open", "whale_ghost_roar", -4.0)
	_cue(9.35, "vortex", "bill_inhale", -3.0)
	_cue(10.65, "swallow", "bill_swallow", -2.0)

func _finish_intro_into_wakeup() -> void:
	if is_instance_valid(_main) and _main.has_method("begin_new_game_in_first_room"):
		_main.begin_new_game_in_first_room()
	phase = Phase.WAKEUP
	wakeup_t = 0.0
	_fired_cues.clear()
	_set_gameplay_active(false)
	_drive_wakeup_anim()

func _drive_wakeup_anim() -> void:
	if not is_instance_valid(_main) or not is_instance_valid(_main.player):
		return
	var vis := _main.player.get_node_or_null("Visual") as Node2D
	if vis == null:
		return
	if wakeup_t < 0.26:
		var p := wakeup_t / 0.26
		vis.position = Vector2(0.0, lerpf(-30.0, 0.0, p * p))
		vis.scale = Vector2(0.90, 1.12)
	elif wakeup_t < 0.62:
		if not _fired_cues.has("splat"):
			_fired_cues["splat"] = true
			_sfx("hippo_land", -1.5)
			if _main.has_method("shake_camera"):
				_main.shake_camera(2.2, 0.14)
		var rec := (wakeup_t - 0.26) / 0.36
		vis.position = Vector2.ZERO
		vis.scale = Vector2(1.32, 0.68).lerp(Vector2(0.95, 1.06), rec)
	else:
		var settle := clampf((wakeup_t - 0.62) / 0.33, 0.0, 1.0)
		vis.position = Vector2.ZERO
		vis.scale = Vector2(0.95, 1.06).lerp(Vector2.ONE, settle)

func _activate_title_item(idx: int) -> void:
	if idx == 0:
		open_slots()
	elif is_instance_valid(_main) and _main.has_method("shutdown"):
		_main.shutdown()

func _activate_slot(idx: int) -> void:
	if idx < 0 or idx >= slots.size() or not is_instance_valid(_main):
		return
	slot_sel = idx
	var exists := bool(slots[idx].get("exists", false))
	_sfx("altar_save_chime" if exists else "menu_touch", -5.0)
	if exists:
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
		if (event is InputEventKey and event.pressed and not event.echo) or (
				event is InputEventJoypadButton and event.pressed) or (
				event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			if skip_prompt_left > 0.05:
				_finish_intro_into_wakeup()
			else:
				skip_prompt_left = 2.4
			if _canvas != null:
				_canvas.queue_redraw()
		return true

	# KEYBOARD & GAMEPAD
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode in [KEY_R, KEY_DELETE, KEY_BACKSPACE]:
			_delete_key_down = ke.pressed
			if not ke.pressed:
				delete_hold = 0.0
			return true
		if ke.pressed and not ke.echo:
			if phase == Phase.TITLE:
				if ke.keycode in [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D]:
					title_sel = 1 - title_sel
					_sfx("menu_touch", -6.0)
				elif ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_J]:
					_activate_title_item(title_sel)
				elif ke.keycode == KEY_ESCAPE and is_instance_valid(_main):
					_main.shutdown()
			elif phase == Phase.SLOTS:
				if ke.keycode in [KEY_LEFT, KEY_A]:
					slot_sel = (slot_sel + SaveStore.SLOT_COUNT - 1) % SaveStore.SLOT_COUNT
					delete_hold = 0.0
					_sfx("menu_touch", -6.0)
				elif ke.keycode in [KEY_RIGHT, KEY_D]:
					slot_sel = (slot_sel + 1) % SaveStore.SLOT_COUNT
					delete_hold = 0.0
					_sfx("menu_touch", -6.0)
				elif ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_J]:
					_activate_slot(slot_sel)
				elif ke.keycode == KEY_ESCAPE:
					phase = Phase.TITLE
					_sfx("menu_touch", -6.0)
			if _canvas != null:
				_canvas.queue_redraw()
			return true

	if event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if phase == Phase.TITLE:
			if jb in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				title_sel = 1 - title_sel
			elif jb in [JOY_BUTTON_A, JOY_BUTTON_START]:
				_activate_title_item(title_sel)
		elif phase == Phase.SLOTS:
			if jb == JOY_BUTTON_DPAD_LEFT:
				slot_sel = (slot_sel + SaveStore.SLOT_COUNT - 1) % SaveStore.SLOT_COUNT
			elif jb == JOY_BUTTON_DPAD_RIGHT:
				slot_sel = (slot_sel + 1) % SaveStore.SLOT_COUNT
			elif jb in [JOY_BUTTON_A, JOY_BUTTON_START]:
				_activate_slot(slot_sel)
			elif jb == JOY_BUTTON_B:
				phase = Phase.TITLE
		return true

	# MOUSE (映射到 320x180 逻辑像素坐标)
	if _canvas != null and (event is InputEventMouseMotion or event is InputEventMouseButton):
		var mp := _canvas.to_logical((event as InputEventMouse).position)
		if event is InputEventMouseMotion:
			if phase == Phase.TITLE:
				for i in _canvas.title_rects.size():
					if (_canvas.title_rects[i] as Rect2).has_point(mp) and title_sel != i:
						title_sel = i
						_sfx("menu_touch", -8.0)
			elif phase == Phase.SLOTS:
				for i in _canvas.slot_rects.size():
					if (_canvas.slot_rects[i] as Rect2).has_point(mp) and slot_sel != i:
						slot_sel = i
						delete_hold = 0.0
						_sfx("menu_touch", -8.0)
		elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if not mb.pressed:
				_delete_mouse_down = false
				return true
			if phase == Phase.TITLE:
				for i in _canvas.title_rects.size():
					if (_canvas.title_rects[i] as Rect2).has_point(mp):
						title_sel = i
						_activate_title_item(i)
						return true
			elif phase == Phase.SLOTS:
				if _canvas.back_rect.has_point(mp):
					phase = Phase.TITLE
					_sfx("menu_touch", -6.0)
					return true
				for i in _canvas.trash_rects.size():
					if (_canvas.trash_rects[i] as Rect2).has_area() and (_canvas.trash_rects[i] as Rect2).has_point(mp):
						slot_sel = i
						_delete_mouse_down = true
						return true
				for i in _canvas.slot_rects.size():
					if (_canvas.slot_rects[i] as Rect2).has_point(mp):
						_activate_slot(i)
						return true
	return true

class StageCanvas extends Control:
	var title_rects: Array[Rect2] = []
	var slot_rects: Array[Rect2] = []
	var trash_rects: Array[Rect2] = []
	var back_rect := Rect2()

	func _xform() -> Vector3:
		var sc := maxf(1.0, minf(size.x / 320.0, size.y / 180.0))
		return Vector3(floorf((size.x - 320.0 * sc) * 0.5), floorf((size.y - 180.0 * sc) * 0.5), sc)

	func to_logical(vp_pos: Vector2) -> Vector2:
		var xf := _xform()
		return (vp_pos - Vector2(xf.x, xf.y)) / xf.z

	func _draw() -> void:
		var ui := get_parent()
		title_rects.clear()
		slot_rects.clear()
		trash_rects.clear()
		back_rect = Rect2()
		if ui.phase == Phase.HIDDEN:
			return
		var xf := _xform()
		if ui.phase == Phase.WAKEUP:
			var fade := 1.0 - clampf(float(ui.wakeup_t) / 0.42, 0.0, 1.0)
			if fade > 0.01:
				draw_rect(Rect2(Vector2.ZERO, size), Color(0.016, 0.027, 0.071, fade))
			return
		draw_rect(Rect2(Vector2.ZERO, size), OceanStage.ABYSS_DARK)
		draw_set_transform(Vector2(xf.x, xf.y), 0.0, Vector2(xf.z, xf.z))
		var in_intro: bool = (ui.phase == Phase.INTRO)
		var crest_a := 1.0 if ui.phase == Phase.TITLE else (0.0 if ui.phase == Phase.SLOTS else clampf(1.0 - float(ui.intro_t) / 0.65, 0.0, 1.0))
		ui._stage.draw_stage(self, float(ui.time_sec), float(ui.intro_t), in_intro, crest_a)
		if ui.phase == Phase.TITLE:
			_draw_title_buttons(ui)
		elif ui.phase == Phase.SLOTS:
			_draw_slot_cards(ui)
		elif in_intro and float(ui.skip_prompt_left) > 0.05:
			var a := clampf(float(ui.skip_prompt_left), 0.0, 1.0)
			var box := Rect2(252, 160, 60, 15)
			draw_rect(box, Color(0.04, 0.08, 0.16, 0.86 * a))
			draw_rect(box, Color(0.48, 0.96, 1.0, 0.85 * a), false, 1.0)
			Keycaps.draw_glyph(self, Vector2(258, 165), "SKIP", 1.0, Color(1.0, 0.89, 0.43, a))
			Keycaps.draw_keycap(self, Vector2(270, 162), "SPACE", 1.0, Color("#ffe26d"), false, a)

	func _draw_title_buttons(ui) -> void:
		var specs := [["PLAY", "SPACE"], ["PWR", "ESC"]]
		for i in 2:
			var bw := 88.0 if i == 0 else 72.0
			var rr := Rect2(floorf(160.0 - bw * 0.5), 106.0 + float(i) * 26.0, bw, 20.0)
			title_rects.append(rr)
			var sel: bool = (int(ui.title_sel) == i)
			draw_rect(rr, Color("#123149ee") if sel else Color("#081728d8"))
			draw_rect(rr, Color("#ffe26d") if sel else Color("#2f617a"), false, 1.0)
			if sel:
				draw_rect(rr.grow(-2.0), Color(1.0, 0.89, 0.43, 0.22), false, 1.0)
			Keycaps.draw_glyph(self, Vector2(rr.position.x + 12.0, rr.position.y + 7.0), specs[i][0], 1.0,
				Color("#ffe26d") if sel else Color("#8be8f5"))
			Keycaps.draw_keycap(self, Vector2(rr.end.x - (36.0 if i == 0 else 28.0), rr.position.y + 5.0),
				specs[i][1], 1.0, Color("#ffe26d") if sel else Color("#7bf4ff"), false, 1.0)

	func _draw_slot_cards(ui) -> void:
		back_rect = Rect2(8, 6, 34, 15)
		draw_rect(back_rect, Color("#081728cc"))
		draw_rect(back_rect, Color("#4ea8be"), false, 1.0)
		Keycaps.draw_glyph(self, Vector2(12, 11), "LEFT", 1.0, Color("#9ef4ff"))
		Keycaps.draw_keycap(self, Vector2(20, 8), "ESC", 1.0, Color("#7bf4ff"), false, 0.95)
		var spirit_regions := [Rect2(16, 16, 16, 16), Rect2(64, 16, 16, 16), Rect2(16, 32, 16, 16)]
		var spirit_keys := ["shrimp", "puffer", "octopus"]
		for i in ui.slots.size():
			var s: Dictionary = ui.slots[i]
			var exists := bool(s.get("exists", false))
			var sel: bool = (int(ui.slot_sel) == i)
			var card := Rect2(13.0 + float(i) * 100.0, 64.0, 94.0, 106.0)
			slot_rects.append(card)
			var act_idx := clampi(int(s.get("act", 1)), 1, 6) - 1
			var accent: Color = ACT_INKS[act_idx] if exists else Color("#5cd7e8")
			draw_rect(card, Color("#0d2538f2") if sel else Color("#071424e4"))
			draw_rect(card, Color("#ffe26d") if sel else (accent if exists else Color("#284e66")), false, 1.0)
			draw_rect(Rect2(card.position.x + 1, card.position.y + 1, card.size.x - 2, 4), accent if exists else Color("#1c3c52"))
			for p in (i + 1):
				draw_rect(Rect2(card.position.x + 5 + p * 5, card.position.y + 8, 3, 3), Color("#ffe26d") if sel else Color("#8ee9f5"))
			if exists:
				for a_i in 6:
					var dot_c := accent if a_i <= act_idx else Color("#193247")
					draw_rect(Rect2(card.end.x - 31 + a_i * 4, card.position.y + 9, 3, 2), dot_c)
				var frame := int(floor(float(ui.time_sec) * 5.0)) % 4
				draw_texture_rect_region(HIPPO_SHEET, Rect2(card.position.x + 5, card.position.y + 15, 32, 32),
					Rect2(frame * 32, 0, 32, 32))
				var hearts := clampi(int(s.get("hearts", 2)), 2, 6)
				var htex: Texture2D = WordlessHUD._get_heart(2)
				for h_i in hearts:
					var hx := card.position.x + 40 + float(h_i % 3) * 11.0
					var hy := card.position.y + 19 + float(int(h_i / 3)) * 10.0
					draw_texture(htex, Vector2(hx, hy))
				var ab: Dictionary = s.get("abilities", {})
				for sp in 3:
					var unlocked := bool(ab.get(spirit_keys[sp], false))
					var sr := Rect2(card.position.x + 10 + sp * 26, card.position.y + 50, 16, 16)
					draw_rect(sr.grow(1.0), Color("#15354c") if unlocked else Color("#091829"))
					draw_texture_rect_region(HUD_ICONS, sr, spirit_regions[sp],
						Color(1, 1, 1, 1) if unlocked else Color(0.18, 0.28, 0.40, 0.42))
				draw_texture_rect(ui._orange_icon, Rect2(card.position.x + 12, card.position.y + 71, 12, 12), false)
				var cnt_str := str(int(s.get("special_count", 0)))
				for d_i in cnt_str.length():
					Keycaps.draw_glyph(self, Vector2(card.position.x + 28 + d_i * 5, card.position.y + 75),
						cnt_str.substr(d_i, 1), 1.0, Color("#ffe49e"))
				if sel:
					Keycaps.draw_keycap(self, Vector2(card.position.x + 7, card.end.y - 16), "E", 1.0, Color("#ffe26d"), false, 1.0)
				var tr := Rect2(card.end.x - 27, card.end.y - 17, 22, 13)
				trash_rects.append(tr)
				draw_rect(tr, Color("#2a1422") if sel else Color("#0c1c2e"))
				draw_rect(tr, Color("#ff7a8a") if (sel and float(ui.delete_hold) > 0.01) else Color("#3c5b70"), false, 1.0)
				Keycaps.draw_glyph(self, Vector2(tr.position.x + 3, tr.position.y + 4), "TRASH", 1.0,
					Color("#ff8e9c") if sel else Color("#5e8196"))
				Keycaps.draw_glyph(self, Vector2(tr.position.x + 12, tr.position.y + 4), "R", 1.0,
					Color("#ffd27a") if sel else Color("#5e8196"))
				if sel and float(ui.delete_hold) > 0.01:
					var ratio := clampf(float(ui.delete_hold) / DELETE_HOLD_SEC, 0.0, 1.0)
					draw_rect(Rect2(card.position.x + 2, card.end.y - 3, (card.size.x - 4) * ratio, 2), Color("#ff647c"))
			else:
				trash_rects.append(Rect2())
				var inner := card.grow(-8.0)
				inner.position.y += 4.0
				inner.size.y -= 4.0
				draw_rect(inner, Color("#0a1d30"), false, 1.0)
				var plus_c := Color("#ffe26d") if sel else Color("#6cd8ea")
				Keycaps.draw_glyph(self, Vector2(card.get_center().x - 3.0, card.position.y + 38.0), "+", 2.0, plus_c)
				if sel:
					Keycaps.draw_keycap(self, Vector2(card.get_center().x - 16.0, card.end.y - 20.0), "SPACE", 1.0, Color("#ffe26d"), false, 1.0)
