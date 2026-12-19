extends CanvasLayer
## Dev-only world & room picker (toggle with Tab or F1). Built lazily so wordless gameplay stays untouched.

const WORLDS := [
	{"name": "正式关卡", "rel": "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"},
	{"name": "示例01·14房精选示范", "rel": "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"},
	{"name": "示例02·机制展厅(37关)", "rel": "../Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world"},
]

const TUNABLES := [
	{"sec": "movement", "key": "walk_speed", "label": "移动速度(格/s)", "step": 0.4, "min": 1.0, "max": 16.0, "int": false},
	{"sec": "movement", "key": "jump_speed", "label": "起跳速度(格/s)", "step": 0.5, "min": 6.0, "max": 30.0, "int": false},
	{"sec": "movement", "key": "gravity", "label": "重力加速度", "step": 2.0, "min": 10.0, "max": 90.0, "int": false},
	{"sec": "movement", "key": "fall_gravity_mult", "label": "下落快沉倍率", "step": 0.05, "min": 1.0, "max": 2.2, "int": false},
	{"sec": "movement", "key": "fall_speed", "label": "最大下落速度", "step": 1.0, "min": 6.0, "max": 40.0, "int": false},
	{"sec": "shrimp", "key": "air_tiles", "label": "虾·空气反冲(格)", "step": 0.25, "min": 0.5, "max": 10.0, "int": false},
	{"sec": "shrimp", "key": "hard_tiles", "label": "虾·硬墙反冲(格)", "step": 0.25, "min": 1.0, "max": 12.0, "int": false},
	{"sec": "shrimp", "key": "recoil_gravity_mult", "label": "虾·垂直爆发倍率", "step": 0.1, "min": 1.0, "max": 2.5, "int": false},
	{"sec": "shrimp", "key": "recoil_decay", "label": "虾·横向爆发衰减", "step": 0.04, "min": 0.55, "max": 1.0, "int": false},
	{"sec": "shrimp", "key": "reach_tiles", "label": "虾·射程(格)", "step": 0.25, "min": 1.0, "max": 6.0, "int": false},
	{"sec": "shrimp", "key": "cooldown_frames", "label": "虾·冷却(帧)", "step": 1.0, "min": 1.0, "max": 30.0, "int": true},
	{"sec": "shrimp", "key": "hitstop_frames", "label": "虾·硬墙顿帧(帧)", "step": 1.0, "min": 0.0, "max": 8.0, "int": true},
	{"sec": "shrimp", "key": "air_hitstop_frames", "label": "虾·空气顿帧(帧)", "step": 1.0, "min": 0.0, "max": 6.0, "int": true},
	{"sec": "shrimp", "key": "box_slide_tiles", "label": "虾·骨箱滑行(格)", "step": 0.5, "min": 0.5, "max": 8.0, "int": false},
	{"sec": "puffer", "key": "walk_speed", "label": "河豚·膨胀移速", "step": 0.4, "min": 0.0, "max": 10.0, "int": false},
	{"sec": "puffer", "key": "fall_gravity", "label": "河豚·慢落重力", "step": 0.5, "min": 1.0, "max": 25.0, "int": false},
	{"sec": "puffer", "key": "recoil_scale", "label": "河豚·叠虾系数", "step": 0.05, "min": 0.2, "max": 1.2, "int": false},
	{"sec": "octopus", "key": "cling_speed", "label": "章鱼·扒墙爬速", "step": 0.2, "min": 0.6, "max": 8.0, "int": false},
]

var main_ref: Node
var panel: PanelContainer
var world_bar: HBoxContainer
var room_grid: GridContainer
var tune_box: VBoxContainer
var invincible_btn: Button
var act_filter := 0
var current_btn: Button
var _legend: Control
var _scroll: ScrollContainer
var unlock_btn: Button
var aim_btn: Button
var puffer_btn: Button
var zoom_btn: Button
var cam_btn: Button
var crt_btn: Button
var minimap_btn: Button
var room_tag_btn: Button
var map_all_btn: Button
var tune_btn: Button
var reset_game_btn: Button
var copy_btn: Button
var default_cfg: Dictionary = {}
var tuning_mode := false
var show_room_tag := false
var _confirm_reset_game := false
var active_world_path := ""
var is_open := false
var _tag_layer: CanvasLayer
var _tag_btn: Button


func setup(main_node: Node) -> void:
	main_ref = main_node
	main_ref.minimap.reveal_all_rooms = true
	if OS.has_feature("qa_tools"):
		show_room_tag = true
		main_ref.player.debug_all_skills = true
		main_ref.player.debug_invincible = true
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_tag_overlay()


func _ensure_tag_overlay() -> void:
	if _tag_layer != null or main_ref == null:
		return
	_tag_layer = CanvasLayer.new()
	_tag_layer.name = "DevRoomTagLayer"
	_tag_layer.layer = 45
	_tag_layer.visible = false
	_tag_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	main_ref.add_child(_tag_layer)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_top = 4
	bar.offset_bottom = 28
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_tag_layer.add_child(bar)
	_tag_btn = Button.new()
	_tag_btn.disabled = true
	_tag_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_btn.focus_mode = Control.FOCUS_NONE
	_tag_btn.add_theme_font_size_override("font_size", 13)
	_tag_btn.add_theme_color_override("font_disabled_color", Color(0.98, 0.96, 0.82))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.08, 0.14, 0.88)
	box.border_color = Color(0.45, 0.86, 0.96, 0.95)
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	_tag_btn.add_theme_stylebox_override("disabled", box)
	_tag_btn.add_theme_stylebox_override("normal", box)
	bar.add_child(_tag_btn)
	_legend = Control.new()
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_layer.add_child(_legend)
	_legend.draw.connect(_draw_legend)


func _draw_legend() -> void:
	var chart: Rect2 = main_ref.minimap._canvas.last_chart
	if not chart.has_area():
		return
	var start := Vector2(chart.get_center().x - 151, chart.end.y + 16)
	for item in [[0, "◆ 当前位置", "#ffda72"], [70, "实线  已到访", "#68edd7"],
			[146, "虚线  未到访", "#99b3ce"], [224, "祭坛", "#beafff"], [265, "橘子", "#ffae58"]]:
		_legend.draw_string(ThemeDB.fallback_font, start + Vector2(item[0], 0), item[1],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(item[2]))


func _process(_delta: float) -> void:
	if main_ref == null:
		return
	var map_open: bool = main_ref.minimap != null and main_ref.minimap.is_open()
	if show_room_tag or map_open or _tag_layer.visible:
		update_room_tag()


func set_room_tag_visible(on: bool) -> void:
	show_room_tag = on
	update_room_tag()


func _format_room_name(rid: String) -> String:
	if rid.is_empty() or main_ref == null:
		return rid
	var title := _room_title(main_ref.rooms[rid]) if main_ref.rooms.has(rid) else ""
	return rid if title.is_empty() else ("%s · %s" % [rid, title])


func update_room_tag() -> void:
	_ensure_tag_overlay()
	if _tag_layer == null or _tag_btn == null or main_ref == null:
		return
	var map: Variant = main_ref.get("minimap")
	var map_open: bool = is_instance_valid(map) and map.is_open()
	_legend.visible = map_open
	_tag_layer.visible = (show_room_tag or map_open) and not is_open and main_ref.epilogue == null and not (
		main_ref.title_screen != null and main_ref.title_screen.is_blocking_gameplay())
	if not _tag_layer.visible:
		return
	var rid := str(main_ref.current)
	var cur_text := _format_room_name(rid)
	if map_open:
		var hovered: String = map.hovered_room
		var action := "左键跳房" if map.reveal_all_rooms else "迷雾模式"
		if not hovered.is_empty():
			var state := "已到访" if map._visited.has(hovered) else "未到访"
			action = "%s · %s · %s" % [hovered, state, action]
		_tag_btn.text = "当前 %s    |    %s    |    滚轮缩放 · 右键拖动 · 0 定位" % [rid, action]
		return
	var grid := Vector2i.ONE
	if is_instance_valid(map) and map._rooms.has(rid):
		grid = map._rooms[rid].grid
	var cell_txt := ""
	if grid.x > 1 or grid.y > 1:
		cell_txt = " [%d,%d]" % [map._cell.x, map._cell.y]
	_tag_btn.text = _format_room_name(rid) + cell_txt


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
	if main_ref.minimap.is_open():
		main_ref.minimap.set_open(false)
	_ensure_ui()
	is_open = true
	visible = true
	get_tree().paused = true
	update_room_tag()
	refresh()


func close_picker() -> void:
	_confirm_reset_game = false
	is_open = false
	visible = false
	get_tree().paused = false
	update_room_tag()


func _ensure_ui() -> void:
	if panel != null:
		return
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.11, 0.72)
	add_child(bg)

	panel = PanelContainer.new()
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#081829fb")
	surface.border_color = Color("#427e95")
	surface.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", surface)
	var skin := Theme.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = Color("#102c42") if state == "normal" else Color("#225877")
		face.border_color = Color("#25495e") if state == "normal" else Color("#78dcd9")
		face.set_border_width_all(1)
		face.set_content_margin_all(4)
		face.draw_center = state != "focus"
		skin.set_stylebox(state, "Button", face)
	skin.set_color("font_color", "Button", Color("#ddf4ff"))
	panel.theme = skin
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

	var tools := GridContainer.new()
	tools.columns = 5
	tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_theme_constant_override("h_separation", 6)
	tools.add_theme_constant_override("v_separation", 4)
	root.add_child(tools)

	unlock_btn = _make_btn("全技能", func():
		var p = main_ref.player
		if p.debug_all_skills and p.inflated and not p.earned_abilities.puffer:
			p._try_toggle()
		p.debug_all_skills = not p.debug_all_skills
		refresh()
	)
	tools.add_child(unlock_btn)
	invincible_btn = _make_btn("无敌模式", func():
		main_ref.player.debug_invincible = not main_ref.player.debug_invincible
		refresh()
	)
	tools.add_child(invincible_btn)
	minimap_btn = _make_btn("地图(M)", func():
		close_picker()
		main_ref.minimap.toggle()
	)
	tools.add_child(minimap_btn)
	room_tag_btn = _make_btn("房号浮标  关", func():
		set_room_tag_visible(not show_room_tag)
		refresh()
	)
	tools.add_child(room_tag_btn)
	map_all_btn = _make_btn("全图跳转  开", func():
		if main_ref.minimap != null:
			main_ref.minimap.reveal_all_rooms = not bool(main_ref.minimap.get("reveal_all_rooms"))
			main_ref.minimap.hovered_room = ""
		refresh()
	)
	tools.add_child(map_all_btn)
	aim_btn = _make_btn("瞄准模式", func():
		var p = main_ref.player
		if p.twin_stick_arrows and not p.reverse_dash_aim and not p.mouse_aim:
			p.reverse_dash_aim = true
		elif p.reverse_dash_aim:
			p.reverse_dash_aim = false
			p.mouse_aim = true
		elif p.mouse_aim:
			p.mouse_aim = false
			p.twin_stick_arrows = false
		else:
			p.twin_stick_arrows = true
			p.reverse_dash_aim = false
			p.mouse_aim = false
		refresh()
	)
	tools.add_child(aim_btn)
	puffer_btn = _make_btn("河豚平移", func():
		main_ref.player.puffer_can_walk = not main_ref.player.puffer_can_walk
		refresh()
	)
	tools.add_child(puffer_btn)
	zoom_btn = _make_btn("视野比例", func():
		main_ref.cycle_zoom()
		refresh()
	)
	tools.add_child(zoom_btn)
	cam_btn = _make_btn("镜头模式", func():
		main_ref.cycle_camera_mode()
		refresh()
	)
	tools.add_child(cam_btn)
	crt_btn = _make_btn("CRT滤镜", func():
		main_ref.cycle_crt_mode()
		refresh()
	)
	tools.add_child(crt_btn)
	tune_btn = _make_btn("手感调参", func():
		tuning_mode = not tuning_mode
		refresh()
	)
	tools.add_child(tune_btn)
	tools.add_child(_make_btn("重开本房(R)", func():
		close_picker()
		main_ref.enter(main_ref.current, main_ref.entry)
	))
	reset_game_btn = _make_btn("重置游戏", func():
		if not _confirm_reset_game:
			_confirm_reset_game = true
			reset_game_btn.text = "确认清档重玩?"
			reset_game_btn.modulate = Color(1.0, 0.45, 0.42)
			return
		_confirm_reset_game = false
		close_picker()
		main_ref.reset_save_and_restart()
	)
	reset_game_btn.modulate = Color(1.0, 0.78, 0.56)
	tools.add_child(reset_game_btn)
	tools.add_child(_make_btn("关闭(Tab)", close_picker))

	current_btn = _make_btn("", func():
		act_filter = main_ref.minimap._rooms[main_ref.current].act + 1 if OS.has_feature("qa_tools") else 0
		tuning_mode = false
		refresh()
		for button in room_grid.get_children():
			if button.text.begins_with("▶"):
				_scroll.ensure_control_visible.call_deferred(button)
	)
	current_btn.modulate = Color("#ffda72")
	tools.add_child(current_btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)

	room_grid = GridContainer.new()
	room_grid.columns = 5 if OS.has_feature("qa_tools") else 2
	room_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_grid.add_theme_constant_override("h_separation", 6)
	room_grid.add_theme_constant_override("v_separation", 5)
	body.add_child(room_grid)

	tune_box = VBoxContainer.new()
	tune_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tune_box.add_theme_constant_override("separation", 4)
	body.add_child(tune_box)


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
		world_bar.remove_child(c)
		c.queue_free()
	if OS.has_feature("qa_tools"):
		for act in 6:
			var caption := "全部房间" if act == 0 else "第 %d 幕" % act
			world_bar.add_child(_make_btn(caption, func():
				act_filter = act
				tuning_mode = false
				refresh()
				_scroll.scroll_vertical = 0
			, act == act_filter))
	else:
		for w in WORLDS:
			var abs_path := _world_abs(w.rel)
			if not FileAccess.file_exists(abs_path):
				continue
			var selected := abs_path == active_world_path
			world_bar.add_child(_make_btn(("★ " if selected else "") + w.name, func():
				main_ref.switch_world(abs_path)
				refresh()
			, selected))

		var restart := _make_btn("清档重来", func():
			close_picker()
			main_ref.reset_save_and_restart()
		)
		restart.size_flags_horizontal = Control.SIZE_SHRINK_END
		world_bar.add_child(restart)
	_confirm_reset_game = false
	if reset_game_btn != null:
		reset_game_btn.text = "重置游戏"
		reset_game_btn.modulate = Color(1.0, 0.78, 0.56)

	current_btn.text = "当前  " + str(main_ref.current)
	var p = main_ref.player
	if default_cfg.is_empty() and p.cfg is Dictionary:
		default_cfg = p.cfg.duplicate(true)
	unlock_btn.text = "全技能  开" if p.debug_all_skills else "全技能  关"
	unlock_btn.modulate = Color("#83ffdf") if p.debug_all_skills else Color.WHITE
	invincible_btn.text = "无敌模式  开" if p.debug_invincible else "无敌模式  关"
	invincible_btn.modulate = Color("#83ffdf") if p.debug_invincible else Color.WHITE
	if p.mouse_aim:
		aim_btn.text = "瞄准:鼠标360°"
	elif p.reverse_dash_aim:
		aim_btn.text = "瞄准:蔚蓝反向冲"
	elif p.twin_stick_arrows:
		aim_btn.text = "瞄准  方向键"
	else:
		aim_btn.text = "瞄准  单手八向"
	puffer_btn.text = "河豚:可缓移" if p.puffer_can_walk else "河豚:禁平移"
	zoom_btn.text = main_ref.ZOOM_LABELS[main_ref.zoom_index].get_slice("(", 0)
	var eff_cam: String = main_ref.effective_camera_mode()
	cam_btn.text = ("%s(%s)" % [main_ref.CAMERA_OVERRIDE_LABELS[main_ref.camera_override_index], eff_cam]) if main_ref.camera_override_index == 0 else main_ref.CAMERA_OVERRIDE_LABELS[main_ref.camera_override_index]
	crt_btn.text = main_ref.CRT_LABELS[main_ref.crt_index]
	crt_btn.modulate = Color(0.68, 0.96, 0.85) if main_ref.crt_index > 0 else Color.WHITE
	if room_tag_btn != null:
		room_tag_btn.text = "房号浮标  开" if show_room_tag else "房号浮标  关"
		room_tag_btn.modulate = Color(0.55, 0.92, 1.0) if show_room_tag else Color.WHITE
	if map_all_btn != null and main_ref.minimap != null:
		var all_map := bool(main_ref.minimap.get("reveal_all_rooms"))
		map_all_btn.text = "全图跳转  开" if all_map else "全图跳转  关"
		map_all_btn.modulate = Color(0.68, 0.96, 0.85) if all_map else Color.WHITE
	tune_btn.text = "返回选关" if tuning_mode else "手感调参"
	tune_btn.modulate = Color(0.55, 0.92, 1.0) if tuning_mode else Color.WHITE

	room_grid.visible = not tuning_mode
	tune_box.visible = tuning_mode
	if tuning_mode:
		_refresh_tunables(p)
		return

	for c in room_grid.get_children():
		room_grid.remove_child(c)
		c.queue_free()
	var ids: Array = main_ref.rooms.keys()
	ids.sort()
	for raw_id in ids:
		var rid := str(raw_id)
		if act_filter != 0 and main_ref.minimap._rooms[rid].act + 1 != act_filter:
			continue
		var title := _room_title(main_ref.rooms[rid])
		var caption := rid if title.is_empty() or OS.has_feature("qa_tools") else ("%s · %s" % [rid, title])
		var is_cur := rid == str(main_ref.current)
		var button := _make_btn(("▶ " if is_cur else "") + caption, func():
			close_picker()
			main_ref.enter(rid)
		, is_cur)
		button.tooltip_text = _format_room_name(rid)
		if OS.has_feature("qa_tools"):
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER
			if is_cur:
				button.modulate = Color("#ffda72")
			elif main_ref.minimap._visited.has(rid):
				button.modulate = Color("#68edd7")
			else:
				button.modulate = Color("#a4c1d9")
		room_grid.add_child(button)


func _adjust_param(p: Node, item: Dictionary, delta: float) -> void:
	var sec: Dictionary = p.cfg[item.sec]
	var next_v := clampf(float(sec[item.key]) + delta, float(item.min), float(item.max))
	sec[item.key] = int(round(next_v)) if item.int else snappedf(next_v, 0.01)
	refresh()


func _refresh_tunables(p: Node) -> void:
	for c in tune_box.get_children():
		c.queue_free()
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	tune_box.add_child(actions)
	copy_btn = _make_btn("复制当前手感JSON(发群对齐)", func():
		DisplayServer.clipboard_set(JSON.stringify(p.cfg, "  "))
		copy_btn.text = "已复制JSON到剪贴板!"
	, true)
	actions.add_child(copy_btn)
	actions.add_child(_make_btn("恢复默认手感", func():
		if not default_cfg.is_empty():
			p.cfg = default_cfg.duplicate(true)
			refresh()
	))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	tune_box.add_child(grid)
	for item in TUNABLES:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		var cur: Variant = p.cfg[item.sec][item.key]
		var val_str := str(int(cur)) if item.int else ("%.2f" % float(cur))
		var name_btn := _make_btn("%s: %s" % [item.label, val_str], func(): pass)
		name_btn.disabled = true
		var minus_btn := _make_btn("-", func(): _adjust_param(p, item, -float(item.step)))
		minus_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		minus_btn.custom_minimum_size.x = 24
		var plus_btn := _make_btn("+", func(): _adjust_param(p, item, float(item.step)))
		plus_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		plus_btn.custom_minimum_size.x = 24
		row.add_child(name_btn)
		row.add_child(minus_btn)
		row.add_child(plus_btn)
		grid.add_child(row)
