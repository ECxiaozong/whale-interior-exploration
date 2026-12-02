extends CanvasLayer
## Dev-only world & room picker (toggle with Tab or F1). Built lazily so wordless gameplay stays untouched.

const WORLDS := [
	{"name": "正式关卡", "rel": "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"},
	{"name": "机制展厅(32关)", "rel": "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"},
	{"name": "30房大世界参考", "rel": "../Tiled_鲸魂曲大世界关卡工程/示例/01_30房大世界参考/30房大世界参考.world"},
]

var main_ref: Node
var panel: PanelContainer
var world_bar: HBoxContainer
var room_grid: GridContainer
var unlock_btn: Button
var aim_btn: Button
var puffer_btn: Button
var active_world_path := ""
var is_open := false


func setup(main_node: Node) -> void:
	main_ref = main_node
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_TAB, KEY_F1, KEY_ESCAPE]:
		close_picker()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close_picker()
	else:
		open_picker()


func open_picker() -> void:
	_ensure_ui()
	is_open = true
	visible = true
	get_tree().paused = true
	refresh()


func close_picker() -> void:
	is_open = false
	visible = false
	get_tree().paused = false


func _ensure_ui() -> void:
	if panel != null:
		return
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.11, 0.72)
	add_child(bg)

	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 20
	panel.offset_top = 16
	panel.offset_right = -20
	panel.offset_bottom = -16
	add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	world_bar = HBoxContainer.new()
	world_bar.add_theme_constant_override("separation", 6)
	root.add_child(world_bar)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	root.add_child(tools)

	unlock_btn = _make_btn("一键全能力", func():
		var p = main_ref.player
		var next_state: bool = not (p.shrimp_unlocked and p.puffer_unlocked and p.octopus_unlocked)
		p.shrimp_unlocked = next_state
		p.puffer_unlocked = next_state
		p.octopus_unlocked = next_state
		refresh()
	)
	tools.add_child(unlock_btn)
	aim_btn = _make_btn("瞄准模式", func():
		main_ref.player.mouse_aim = not main_ref.player.mouse_aim
		refresh()
	)
	tools.add_child(aim_btn)
	puffer_btn = _make_btn("河豚平移", func():
		main_ref.player.puffer_can_walk = not main_ref.player.puffer_can_walk
		refresh()
	)
	tools.add_child(puffer_btn)
	tools.add_child(_make_btn("重置(R)", func():
		close_picker()
		main_ref.enter(main_ref.current, main_ref.entry)
	))
	tools.add_child(_make_btn("关闭(Tab)", close_picker))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	room_grid = GridContainer.new()
	room_grid.columns = 2
	room_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_grid.add_theme_constant_override("h_separation", 6)
	room_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(room_grid)


func _make_btn(caption: String, cb: Callable, highlight := false) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 11)
	if highlight:
		btn.modulate = Color(0.55, 0.92, 1.0)
	btn.pressed.connect(cb)
	return btn


func _world_abs(rel: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join(rel).simplify_path()


func _room_title(level: Dictionary) -> String:
	for f in level.get("fieldInstances", []):
		if f is Dictionary and f.get("__identifier") == "showcase_title":
			var txt := str(f.get("__value", ""))
			if not txt.is_empty():
				return txt
	return ""


func refresh() -> void:
	if panel == null or main_ref == null:
		return
	active_world_path = str(main_ref.watcher.path)
	for c in world_bar.get_children():
		c.queue_free()
	for w in WORLDS:
		var abs_path := _world_abs(w.rel)
		if not FileAccess.file_exists(abs_path):
			continue
		var selected := abs_path == active_world_path
		world_bar.add_child(_make_btn(("★ " if selected else "") + w.name, func():
			main_ref.switch_world(abs_path)
			refresh()
		, selected))

	var p = main_ref.player
	var all_on: bool = p.shrimp_unlocked and p.puffer_unlocked and p.octopus_unlocked
	unlock_btn.text = "三能力:全开" if all_on else "三能力:正常"
	aim_btn.text = "瞄准:鼠标左键" if p.mouse_aim else "瞄准:键盘8向"
	puffer_btn.text = "河豚:可缓移" if p.puffer_can_walk else "河豚:禁平移"

	for c in room_grid.get_children():
		c.queue_free()
	var ids: Array = main_ref.rooms.keys()
	ids.sort()
	for raw_id in ids:
		var rid := str(raw_id)
		var title := _room_title(main_ref.rooms[rid])
		var caption := rid if title.is_empty() else ("%s · %s" % [rid, title])
		var is_cur := rid == str(main_ref.current)
		room_grid.add_child(_make_btn(("▶ " if is_cur else "") + caption, func():
			close_picker()
			main_ref.enter(rid)
		, is_cur))
