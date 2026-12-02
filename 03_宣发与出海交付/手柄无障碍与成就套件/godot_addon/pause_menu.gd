extends ColorRect
## Mount under a full-rect HUD. Start/Escape opens settings and restores prior focus.
const Options := preload("assist_options.gd")
var resume := Button.new()
var _previous_focus: WeakRef
var _owns_pause := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.03, 0.05, 0.08, 0.96)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	margin.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	resume.text = "继续游戏 / Resume"
	resume.pressed.connect(close_menu)
	body.add_child(resume)
	body.add_child(Options.new())
	hide()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("wr_pause") and (_owns_pause or not get_tree().paused):
		get_node("/root/WRInput").call("observe_event", event)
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
	show()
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

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
