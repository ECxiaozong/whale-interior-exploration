extends PanelContainer
## Place inside a full-rect HUD Control. The newest audible event takes precedence.
var label := Label.new()
var timer := Timer.new()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -21
	offset_top = -21
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#151b24")
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	add_theme_stylebox_override("panel", style)
	label.add_theme_font_size_override("font_size", 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color.WHITE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	timer.one_shot = true
	timer.ignore_time_scale = true
	add_child(timer)
	timer.timeout.connect(hide)
	hide()

func show_cue(_cue: String, chinese: String, english: String) -> void:
	label.text = chinese + "\n" + english
	show()
	reset_size()
	timer.start(1.8)
