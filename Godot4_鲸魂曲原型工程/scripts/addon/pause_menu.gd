extends ColorRect

const Options := preload("assist_options.gd")
const CATALOG := "res://assets/data/steam_achievements_16.json"
const ICONS := preload("res://assets/data/achievement_icons.png")
var resume := Button.new()
var language := OptionButton.new()
var body := VBoxContainer.new()
var details := VBoxContainer.new()
var scroll := ScrollContainer.new()
var catalog: Array
var telemetry
var ui: Control
var select_language: Callable
var to_title: Callable
var _previous_focus: WeakRef
var _owns_pause := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.03, 0.05, 0.08, 0.98)
	var compact := Theme.new()
	compact.default_font = preload("res://assets/fonts/whale_ui_font.tres")
	compact.default_font_size = 10
	theme = compact
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 12
	scroll.offset_right = -12
	scroll.offset_top = 5
	scroll.offset_bottom = -5
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.add_child(resume)
	body.add_child(language)
	body.add_child(details)
	resume.pressed.connect(close_menu)
	language.item_selected.connect(_choose_language)
	catalog = JSON.parse_string(FileAccess.get_file_as_string(CATALOG)).achievements

func setup(interface_node: Control, set_language: Callable, title: Callable, logger: Node) -> void:
	telemetry = logger
	ui = interface_node
	select_language = set_language
	to_title = title
	for key in ui.LANGUAGE_KEYS:
		language.add_item(ui.localize(key))

func _choose_language(index: int) -> void:
	select_language.call(ui.LOCALES[index])
	_refresh()
	language.grab_focus()

func _refresh() -> void:
	for old in details.get_children():
		details.remove_child(old)
		old.queue_free()
	resume.text = ui.localize("ui.resume")
	language.tooltip_text = ui.localize("ui.language")
	language.select(ui.LOCALES.find(ui.locale))
	var status := Label.new()
	status.name = "TelemetryStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status_key := "ui.telemetry_off"
	if telemetry.protocol != null:
		status_key = "ui.telemetry_on"
	elif telemetry.actions != null:
		status_key = "ui.telemetry_actions"
	status.text = ui.localize(status_key)
	if telemetry.protocol != null or not telemetry.path.is_empty() and FileAccess.file_exists(telemetry.path):
		status.text += "\n" + ProjectSettings.globalize_path(telemetry.path)
	if telemetry.actions != null or not telemetry.action_path.is_empty() and FileAccess.file_exists(telemetry.action_path):
		status.text += "\n" + ProjectSettings.globalize_path(telemetry.action_path)
	details.add_child(status)
	var options := Options.new()
	options.name = "AssistOptions"
	details.add_child(options)
	options.populate(ui)
	if ui.mode == "game":
		var hints := Button.new()
		hints.text = ui.localize("slice.hints")
		hints.pressed.connect(func():
			ui.toggle_hint()
			close_menu()
		)
		details.add_child(hints)
	if ui.mode != "title":
		var back := Button.new()
		back.text = ui.localize("ui.title_screen")
		back.pressed.connect(func():
			close_menu()
			to_title.call()
		)
		details.add_child(back)
	var run = get_node("/root/WRRun")
	var heading := Label.new()
	heading.text = "%s · %d/16" % [ui.localize("run.achievements"), run.unlocked.size()]
	details.add_child(heading)
	for item in catalog:
		var row := HBoxContainer.new()
		details.add_child(row)
		var atlas := AtlasTexture.new()
		atlas.atlas = ICONS
		var r: Array = item.icon_rect
		atlas.region = Rect2(r[0], r[1], r[2], r[3])
		var icon := TextureRect.new()
		icon.texture = atlas
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(16, 16)
		icon.modulate.a = 1.0 if run.unlocked.has(item.api_name) else 0.35
		row.add_child(icon)
		var label := Label.new()
		label.text = ("%s   " % ("✓" if run.unlocked.has(item.api_name) else "·")) + str(item.name[ui.locale])
		row.add_child(label)
		# A controller can scroll through the record list using focus alone.
		row.focus_mode = Control.FOCUS_ALL
	var times := Label.new()
	times.text = ui.localize("run.splits")
	details.add_child(times)
	for i in range(1, 7):
		var key := "A%02d" % i
		var line := Label.new()
		line.text = "%s    %s" % [ui.localize("slice.act%d" % i),
			run.display_time(run.splits[key]) if run.splits.has(key) else "—"]
		line.focus_mode = Control.FOCUS_ALL
		details.add_child(line)
	var story_keys := ["ability.shrimp", "ability.puffer", "ability.octopus", "run.mirror", "run.clean"]
	for i in run.MILESTONES.size():
		var line := Label.new()
		line.text = "%s   %s" % ["✓" if run.milestones.has(run.MILESTONES[i]) else "·", ui.localize(story_keys[i])]
		line.focus_mode = Control.FOCUS_ALL
		details.add_child(line)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("wr_pause") and (_owns_pause or not get_tree().paused):
		get_node("/root/WRInput").observe_event(event)
		if _owns_pause:
			close_menu()
		else:
			open_menu()
		get_viewport().set_input_as_handled()

func open_menu() -> void:
	if get_tree().paused:
		return
	var owner_control := get_viewport().gui_get_focus_owner()
	_previous_focus = weakref(owner_control) if owner_control != null else null
	_owns_pause = true
	get_tree().paused = true
	_refresh()
	show()
	scroll.scroll_vertical = 0
	resume.grab_focus()

func close_menu() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	get_tree().paused = false
	hide()
	var prior: Control = _previous_focus.get_ref() if _previous_focus != null else null
	if is_instance_valid(prior) and prior.is_visible_in_tree():
		prior.grab_focus()
	elif ui.mode in ["title", "complete"]:
		ui.get_node("ui_start" if ui.mode == "title" else "slice_replay").grab_focus()

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
