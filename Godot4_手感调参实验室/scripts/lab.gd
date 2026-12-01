extends Control

const ARENA := preload("res://scripts/arena.gd")
const TUNING := preload("res://scripts/tuning.gd")
const NAMES := ["Ballistics", "Surfaces", "Hydraulics", "Pursuit"]
const TITLES := ["Recoil range", "Adhesion gallery", "Dive chamber", "Ghost pursuit"]
const GUIDES := [
	"Aim at the left bone wall. Jump or fire across the marked gaps.",
	"Hold Shift against a pillar. Climb with W/S and cross the beam with A/D.",
	"Sink first, then inflate with E. Enter acid or a wind column while inflated.",
	"Run right. H shows the head, body segments and player hull."
]
const SONGS := ["01_mouth_daylight", "01_mouth_daylight", "03_lung_wind_chime", "06_requiem_whale_chase"]
const BG := Color("#0a131b")
const PANEL := Color("#12232d")
const LINE := Color("#2c4650")
const PAPER := Color("#e5eeec")
const MUTED := Color("#a0b7bb")
const MINT := Color("#78dfc8")
const GOLD := Color("#ffca83")
const UNITS := {"walk_speed":"t/s", "jump_speed":"t/s", "gravity":"t/s²", "coyote_s":"s", "hard_tiles":"t", "air_tiles":"t", "hitstop_frames":"fr", "reach_tiles":"t", "fall_speed":"t/s", "recoil_scale":"×", "buoyancy":"t/s²", "cling_speed":"t/s", "contact_reach_tiles":"t", "speed":"t/s", "chase_speed":"t/s", "accel_curve":"exp"}
const KEYS := {KEY_A:"←",KEY_D:"→",KEY_W:"↑",KEY_S:"↓",KEY_LEFT:"←",KEY_RIGHT:"→",KEY_UP:"↑",KEY_DOWN:"↓",KEY_SPACE:"SPC",KEY_E:"E",KEY_SHIFT:"SHF"}
var tuning := TUNING.new()
var arena: ARENA
var world := SubViewport.new()
var display := TextureRect.new()
var rail := VBoxContainer.new()
var sidebar := PanelContainer.new()
var preset_buttons := {}
var preset_state: Label
var overview := Control.new()
var export_path := TUNING.EXPORT_PATH
var export_button: Button
var toggler: Button
var stage_buttons: Array[Button] = []
var locations := HBoxContainer.new()
var heading: Label
var guide: Label
var metrics: Label
var state_line: Label
var lamp: Label
var history: Label
var status: Label
var sliders := {}
var readouts := {}
var keys := PackedStringArray()
var traces := true
var wires := true

func _box(color: Color, edge: Color, margin: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_content_margin(side, margin)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, margin*0.65)
	return box

func _label(parent: Control, title: String, points: int = 15, ink: Color = PAPER) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = title
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _grow(node: Control) -> void:
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _row(parent: Control, spacing: int = 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", spacing)
	parent.add_child(row)
	return row

func _ready() -> void:
	var skin := Theme.new()
	skin.default_font_size = 15
	skin.set_stylebox("normal", "Button", _box(PANEL, LINE, 10))
	skin.set_stylebox("hover", "Button", _box(Color("#204047"), MINT, 10))
	skin.set_stylebox("pressed", "Button", _box(Color("#29534f"), MINT, 10))
	theme = skin
	var backdrop := ColorRect.new()
	backdrop.color = BG
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side, 16)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var nav := _row(column)
	_label(nav, "WHALE REQUIEM", 21)
	_label(nav, "/   Motion lab", 17, MINT)
	var gap := Control.new()
	nav.add_child(gap)
	_grow(gap)
	for i: int in 4:
		stage_buttons.append(_button(nav, "F%d   %s" % [i+1, NAMES[i]], switch_arena.bind(i+1)))
	toggler = _button(nav, "Tab   Hide tuning", toggle_sidebar)
	var main := _row(column, 14)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(rail)
	rail.add_theme_constant_override("separation", 6)
	_grow(rail)
	var title_row := _row(rail)
	heading = _label(title_row, "", 24)
	_grow(heading)
	lamp = _label(title_row, "", 15, MUTED)
	guide = _label(rail, "", 15, MUTED)
	world.size = Vector2i(320, 180)
	world.world_2d = World2D.new()
	world.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(world)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _box(Color("#09121a"), LINE, 2))
	rail.add_child(frame)
	display.texture = world.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.mouse_default_cursor_shape = Control.CURSOR_CROSS
	display.gui_input.connect(_viewport_click)
	frame.add_child(display)
	overview.custom_minimum_size.y = 24
	overview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overview.draw.connect(_draw_overview)
	rail.add_child(overview)
	rail.add_child(locations)
	metrics = _label(rail, "", 20, MINT)
	state_line = _label(rail, "", 15)
	history = _label(rail, "", 15, MUTED)
	_build_sidebar(main)
	var footer := _row(column, 14)
	_label(footer, "A/D  move     SPC  jump     LMB  fire     E  inflate     SHF  cling", 14, MUTED)
	var spacer := Control.new()
	footer.add_child(spacer)
	_grow(spacer)
	_label(footer, "R  restart     T  trace     H  hulls     Tab  panel", 14, MINT)
	tuning.changed.connect(_sync)
	switch_arena(1)
	_sync()

func _build_sidebar(main: HBoxContainer) -> void:
	sidebar.custom_minimum_size.x = 326
	sidebar.add_theme_stylebox_override("panel", _box(PANEL, LINE, 14))
	main.add_child(sidebar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	sidebar.add_child(col)
	var title_bar := _row(col)
	_grow(_label(title_bar, "Live tuning", 22))
	preset_state = _label(title_bar, "", 13, GOLD)
	for id: String in tuning.spec.presets:
		preset_buttons[id] = _button(col, id, tuning.apply_preset.bind(id))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var list := VBoxContainer.new()
	_grow(list)
	scroll.add_child(list)
	var group := ""
	for key: String in tuning.spec.controls:
		var path := key.split(".")
		if path[0] != group:
			group = path[0]
			_label(list, group.to_upper(), 13, MINT)
		var row := _row(list)
		_grow(_label(row, path[1], 15))
		readouts[key] = _label(row, "", 14, GOLD)
		var bar := HSlider.new()
		var bounds: Array = tuning.spec.controls[key]
		bar.min_value = bounds[0]
		bar.max_value = bounds[1]
		bar.step = bounds[2]
		bar.scrollable = false
		bar.focus_mode = Control.FOCUS_NONE
		bar.custom_minimum_size.y = 23
		bar.value_changed.connect(_on_tune.bind(key))
		sliders[key] = bar
		list.add_child(bar)
	var actions := _row(col)
	export_button = _button(actions, "Export JSON", _export)
	_grow(export_button)
	_button(actions, "Reset baseline", tuning.apply_preset.bind("Calibrated Baseline"))
	status = _label(col, "user://physics_tuned.json", 13, MUTED)

func _on_tune(value: float, key: String) -> void:
	tuning.set_value(key, value)

func _sync() -> void:
	arena.update_settings(tuning.values)
	for key: String in sliders:
		var value := tuning.read(key)
		sliders[key].set_value_no_signal(value)
		var leaf := key.get_slice(".", 1)
		readouts[key].text = "%s %s" % [String.num(value, 4), UNITS[leaf]]
	preset_state.text = "CUSTOM" if tuning.preset == "Custom" else "PRESET"
	for id in preset_buttons:
		preset_buttons[id].modulate = MINT if id == tuning.preset else Color.WHITE
	status.text = "user://physics_tuned.json"

func _export() -> void:
	var err := tuning.export_json(export_path)
	status.text = "Saved   ·   physics_tuned.json" if err == OK else "Export failed   ·   " + error_string(err)
	status.tooltip_text = ProjectSettings.globalize_path(export_path)

func switch_arena(id: int) -> void:
	if is_instance_valid(arena):
		world.remove_child(arena)
		arena.queue_free()
	arena = ARENA.new()
	world.add_child(arena)
	arena.build(id, tuning.values)
	arena.wire = wires
	arena.trace.visible = traces
	keys.clear()
	heading.text = TITLES[id-1]
	guide.text = GUIDES[id-1]
	for i: int in stage_buttons.size():
		stage_buttons[i].modulate = MINT if i == id-1 else Color.WHITE
	for child in locations.get_children():
		locations.remove_child(child)
		child.queue_free()
	_label(locations, "STATIONS", 13, MUTED)
	for i: int in arena.flags.size():
		_button(locations, arena.flags[i].title, _station.bind(i))
	_mark_station()
	get_node("/root/AudioManager").change_music(SONGS[id-1])

func _station(i: int) -> void:
	arena.go_to(i)
	_mark_station()

func _mark_station() -> void:
	for i: int in arena.flags.size():
		locations.get_child(i+1).modulate = GOLD if i == arena.station else Color.WHITE

func toggle_sidebar() -> void:
	sidebar.visible = not sidebar.visible
	toggler.text = "Tab   Hide tuning" if sidebar.visible else "Tab   Show tuning"

func toggle_wire() -> void:
	wires = not wires
	arena.wire = wires
	arena.overlays.queue_redraw()

func _remember(key: String) -> void:
	keys.append(key)
	if keys.size() > 10:
		keys.remove_at(0)

func _input(event: InputEvent) -> void:
	if not is_instance_valid(arena) or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode
	if KEYS.has(key):
		_remember(KEYS[key])
	match key:
		KEY_F1, KEY_F2, KEY_F3, KEY_F4: switch_arena(key-KEY_F1+1)
		KEY_TAB: toggle_sidebar()
		KEY_H: toggle_wire()
		KEY_T:
			traces = not traces
			arena.trace.visible = traces
		KEY_R: _station(arena.station)
		KEY_SPACE: arena.player._jump_requested = true
		KEY_E: arena.player._toggle_requested = true
		_: return
	get_viewport().set_input_as_handled()

func _viewport_click(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var direction := _aim_at(event.position)
	if direction != Vector2.ZERO:
		arena.player._shot_aim = direction
		_remember("LMB")
	display.accept_event()

func _process(_dt: float) -> void:
	overview.visible = arena.index == 1
	overview.queue_redraw()
	var t := arena.trace
	var p := arena.player
	var mode := "READY" if t.kind.is_empty() else (t.kind.to_upper() if t.active else "SETTLED · "+t.kind.to_upper())
	if t.interrupted and not t.kind.is_empty():
		mode = "RETURNED · "+t.kind.to_upper()
	metrics.text = "Peak H   %.2f t      Span W   %.2f t       %s" % [t.peak, t.span, mode]
	var info := ""
	match arena.index:
		1: info = "16 px / tile     ·     Major tick every 5 tiles"
		2: info = arena.contact + ("   ·   SLIP" if p.slip_contact else ("   ·   ATTACHED" if p.last_cling != Vector2.ZERO else ""))
		3: info = "Depth %.2f t    Breach peak %.2f t    Wind %.1f t/s%s" % [arena.depth, t.breach_height, tuning.read("wind.speed"), "    Acid contact" if p._inside_acid else ""]
		4: info = "Head −1 HP   /   Body 0   /   Hulls %s" % ("ON" if wires else "OFF")
	state_line.text = "%s     ·     HP %.1f / 3     ·     %s" % [info, p.half_hearts*0.5, "Puffer" if p.inflated else "Base"]
	lamp.text = "● FREEZE" if p.frozen_this_tick else ("● HIT  %d fr" % arena.last_hit if arena.hit_ticks > 0 else "○ HITSTOP")
	lamp.modulate = GOLD if p.frozen_this_tick else (MINT if arena.hit_ticks > 0 else Color.WHITE)
	history.visible = traces
	history.text = "v (%+.2f, %+.2f) t/s     │     %s" % [p.velocity.x/16, p.velocity.y/16, "   ".join(keys)]

func _draw_overview() -> void:
	if not is_instance_valid(arena) or arena.index != 1:
		return
	var scale_x := overview.size.x / arena.width_tiles
	for ledge in arena.ledges:
		overview.draw_rect(Rect2(ledge.x*scale_x, 18, ledge.y*scale_x, 4), LINE)
	for slot in arena.gaps:
		overview.draw_string(ThemeDB.fallback_font, Vector2(slot.x*scale_x, 15), "%d t" % slot.y, HORIZONTAL_ALIGNMENT_CENTER, slot.y*scale_x, 13, GOLD)
	var x := arena.player.position.x / 16 * scale_x
	overview.draw_line(Vector2(x, 2), Vector2(x, 22), MINT, 2)

func _aim_at(local_pixel: Vector2) -> Vector2:
	var factor := minf(display.size.x/320, display.size.y/180)
	if factor <= 0.0:
		return Vector2.ZERO
	var pixel := (local_pixel-(display.size-Vector2(320,180)*factor)*0.5)/factor
	if not Rect2(0,0,320,180).has_point(pixel):
		return Vector2.ZERO
	var aim := world.canvas_transform.affine_inverse()*pixel-arena.player._center()
	if aim.length_squared() < 0.01:
		return Vector2.ZERO
	return Vector2.RIGHT.rotated(roundf(aim.angle()/(PI/4))*(PI/4)).normalized()

func _physics_process(_dt: float) -> void:
	if arena.index == 2:
		arena.aim = _aim_at(display.get_local_mouse_position())
