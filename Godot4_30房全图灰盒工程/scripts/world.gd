extends Node2D

const BLUEPRINT := "res://data/rooms_blueprint.json"
const GIFTS := ["", "虾", "河豚", "章鱼", "K17"]
const SHRINES := {"STOMACH": ["R05","R29"], "LUNG": ["R11","R28"], "HEART": ["R17","R27"]}
const Door := preload("res://scripts/door.gd")
const Station := preload("res://scripts/station.gd")
const COAST := preload("res://scripts/coast.gd")
const FX := preload("res://scripts/pixel_fx.gd")
var blueprint: Dictionary
var rooms := {}
var visited := {}
var oranges := {}
var altars := {}
var flags := {}
var last_altar := ""
var initial_room := "R01"
var room
var room_id := ""
var stage := 0
var reverse := false
var grid := false
var colorblind := false
@onready var controls = get_node("/root/WRInput")
var ending := false
var passage_pending := false
var coast: Node2D
var notice := ""
@onready var hud = $HUD/Review
@onready var audio = get_node("/root/AudioManager")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	blueprint = JSON.parse_string(FileAccess.get_file_as_string(BLUEPRINT))
	for spec in blueprint.rooms:
		rooms[spec.id] = spec
	enter(initial_room)
	hud.setup(self)

func enter(id: String, origin := "", entry := "") -> void:
	if not rooms.has(id):
		return
	hud.close_panel()
	var hearts := 6
	if room != null:
		hearts = room.get_node("Player").half_hearts
		remove_child(room)
		room.queue_free()
	if is_instance_valid(coast):
		coast.queue_free()
		coast = null
	ending = false
	passage_pending = false
	room_id = id
	_clear_room_switches()
	visited[id] = true
	var packed: PackedScene = load("res://scenes/rooms".path_join(id+".tscn"))
	room = packed.instantiate()
	room.process_mode = Node.PROCESS_MODE_PAUSABLE
	room.data = rooms[id]
	var player = room.get_node("Player")
	var arrivals = room.get_node("Entries")
	var marker = arrivals.get_node("Start") if origin.is_empty() else arrivals.get_node("From_"+origin)
	player.position = marker.position
	if entry == "altar":
		var altar = room.get_node("Stations/Altar")
		player.position = altar.position + altar.get_node("Spawn").position
	add_child(room)
	room.set_patterns(colorblind)
	room.plates_pressed.connect(_on_plates)
	player._set_health(hearts)
	player.health_changed.connect(func(_hp: int): hud.refresh())
	player.get_node("Camera").make_current()
	player.get_node("Camera").reset_smoothing()
	player.orange_taken.connect(_on_orange)
	player.altar_touched.connect(_on_altar)
	player.heavy_released.connect(_on_heavy)
	player.shot_impact.connect(_on_shot)
	player.respawned_at_altar.connect(_on_death)
	player.room_reset_requested.connect(_reset_chase)
	for station in room.get_node("Stations").get_children():
		if station is Area2D:
			station.body_entered.connect(_on_station.bind(station))
	for door in room.get_node("Doors").get_children():
		door.crossed.connect(_on_door)
	notice = "在竖虚线处按 W 上台，踩亮「解房」后穿门。 " + str(room.data.lesson)
	if id in ["R08", "R10"]:
		notice = "虾枪推箱上 B 板，借反冲退到 A 板，同时压亮双板。"
	elif id == "R09":
		notice = "从酸岸把白色盐块推入酸池，随升起的骨筏横渡。"
	if int(room.data.act) == 6:
		notice = "向左归途 · 触碰断后机关，左门下层直达，上层可绕高路。"
	if id in ["R20", "R30"]:
		notice = "贴锚收身，按住 Shift 向下开枪拔锚" + ("，再向裂齿开枪。" if id == "R30" else "。")
	elif id == "R26":
		notice = "贴近投梦核心，瞄准核心开枪。 "
	apply_phase()
	refresh()

func teleport(id: String) -> void:
	enter(id)

func apply_phase() -> void:
	room.phase(reverse)
	var track: String = blueprint.chase_bgm if reverse else room.data.bgm
	audio.change_music(track.get_file().get_basename())
	refresh()

func toggle_phase() -> void:
	if ending:
		return
	reverse = not reverse
	apply_phase()

func grant_all(full: bool) -> void:
	if ending:
		return
	stage = 4 if full else 0
	if not full:
		var player = room.get_node("Player")
		player._respawn_at(player.last_safe)
	refresh()

func eligible(edge: Dictionary) -> bool:
	if not phase_matches(edge) or stage < int(edge.stage):
		return false
	for flag in edge.requires:
		if not has_flag(flag):
			return false
	return true

func phase_matches(edge: Dictionary) -> bool:
	if reverse and room_id == "R26" and edge.to == "R27":
		return has_flag("破脑")
	return edge.phase == ("归途" if reverse else "去程")

func has_flag(flag: String) -> bool:
	return flags.has(room_id+"/"+flag)

func mark(flag: String) -> bool:
	if has_flag(flag):
		return false
	for event in room.data.events:
		if event.flag != flag or stage < int(event.stage):
			continue
		for pre in event.requires:
			if not has_flag(pre):
				return false
		flags[room_id+"/"+flag] = true
		notice = flag + " · " + str(event.action)
		refresh()
		return true
	return false

func refresh() -> void:
	var p = room.get_node("Player")
	p.shrimp_unlocked = stage >= 1
	p.puffer_unlocked = stage >= 2
	p.octopus_unlocked = stage >= 3
	room.get_node("Grid").visible = grid
	for door in room.get_node("Doors").get_children():
		door.matches_phase = phase_matches(door.edge)
		door.available = eligible(door.edge)
		door.queue_redraw()
	for station in room.get_node("Stations").get_children():
		if station is StaticBody2D:
			var gone := has_flag(station.get_meta("flag"))
			if room_id == "R20":
				gone = reverse or (gone and stage == 4)
			station.visible = not gone
			station.set_deferred("collision_layer", 0 if gone else 1)
			continue
		match station.role:
			"orange":
				station.visible = not oranges.has(room_id)
				station.set_deferred("collision_layer", 32 if station.visible else 0)
			"altar":
				var art = station.get_node("Art")
				art.kind = "altar_blood" if reverse else "altar_white"
				art.phase = -1
				art.set_frame_index(int(altars.has(station.get_meta("altar_id"))))
				station.done = altars.has(station.get_meta("altar_id"))
			"grant":
				station.done = stage >= GIFTS.find(room.data.grant)
			"event":
				station.done = has_flag(station.get_meta("flag"))
		station.queue_redraw()
	hud.refresh()

func _on_orange(_area: Area2D) -> void:
	oranges[room_id] = true
	notice = "橘子  %d / 9" % oranges.size()
	refresh()

func _on_altar(area: Area2D) -> void:
	last_altar = area.get_meta("altar_id")
	var state := "红" if reverse else "白"
	if altars.get(last_altar,"") != state:
		audio.effect("altar_save_chime")
		FX.play(room, &"altar_purple_corrupt" if reverse else &"altar_white_cleanse", area.position)
	altars[last_altar] = state
	refresh()

func _on_plates() -> void:
	if room_id == "R08":
		mark("解房")
	else:
		notice = "双板锁定，骨筏随酸面上浮。"
		hud.refresh()

func _on_station(body: Node2D, station: Station) -> void:
	if body != room.get_node("Player"):
		return
	if station.role == "grant":
		var wanted := GIFTS.find(room.data.grant)
		if stage+1 == wanted:
			stage = wanted
			notice = "已解锁 · " + GIFTS[stage]
			audio.effect("altar_save_chime")
			refresh()
	elif station.role == "event":
		var flag: String = station.get_meta("flag")
		if flag == "断后" and not reverse:
			return
		if flag == "解房" and room_id == "R08" and not room.plates_latched:
			return
		if flag == "解房" and room_id in ["R09","R10"] and not room.acid.released:
			return
		if flag == "高路机关" and room_id == "R29" and not room.plates_latched:
			return
		if mark(flag):
			audio.effect("plate_press")
			if flag == "断后" and is_instance_valid(room.ghost):
				room.hold_pursuit()

func _on_heavy(body: PhysicsBody2D, recoil: Vector2) -> void:
	var loose := Sprite2D.new()
	var art = body.get_node("Art")
	art.set_frame_index(1)
	loose.texture = art.texture
	loose.region_enabled = true
	loose.region_rect = art.region_rect
	art.set_frame_index(0)
	loose.position = body.position
	loose.z_index = 6
	room.add_child(loose)
	var lift := loose.create_tween().set_parallel(true)
	lift.tween_property(loose, "position", loose.position + recoil*28, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lift.tween_property(loose, "rotation", 0.28 if recoil.x >= 0 else -0.28, 0.32)
	lift.tween_property(loose, "modulate:a", 0.0, 0.22).set_delay(0.12)
	lift.chain().tween_callback(loose.queue_free)
	if room_id == "R20":
		stage = 4
		mark("解房")
		refresh()
	elif room_id == "R30":
		# A three-ability developer visit can also demonstrate K17 here.
		stage = 4
		mark("终锚脱槽")
	audio.effect("octo_k17_heavy_yank")

func _on_shot(target: Object, point: Vector2) -> void:
	if target == null or target != room.get_node_or_null("Stations/Target"):
		return
	var flag: String = target.get_meta("flag")
	if mark(flag):
		audio.effect("shrimp_break_rock")
		FX.play(room, &"mirror_ripple" if flag == "破脑" else &"shrimp_hard_hitstop", point)
		if flag == "破脑":
			reverse = true
			# The phase adds the pursuer after the current physics iteration.
			apply_phase.call_deferred()

func _on_door(door: Door) -> void:
	if passage_pending or not phase_matches(door.edge):
		return
	if not eligible(door.edge):
		notice = "门闩 · " + ("需要 "+GIFTS[int(door.edge.stage)]+"  " if stage < int(door.edge.stage) else "") + "、".join(door.edge.requires)
		hud.refresh()
		return
	passage_pending = true
	_finish_crossing.call_deferred(room, door)

func _finish_crossing(source: Node2D, door: Door) -> void:
	if source != room:
		return
	passage_pending = false
	if not eligible(door.edge):
		return
	audio.effect("gate_open")
	if door.edge.to == "SEA":
		ending = true
		room.hide()
		room.process_mode = Node.PROCESS_MODE_DISABLED
		room.get_node("Player/Camera").enabled = false
		get_viewport().canvas_transform = Transform2D.IDENTITY
		coast = COAST.new()
		coast.scale = get_viewport_rect().size / Vector2(320,180)
		add_child(coast)
		audio.stop_all()
		notice = "海岸 · 破牙入海"
		hud.refresh()
	else:
		if door.edge.to == "R27" and room_id == "R26":
			reverse = true
		enter(door.edge.to,room_id)

func _on_death() -> void:
	if last_altar.is_empty():
		_reset_chase()
		return
	var id: String = SHRINES[last_altar][int(reverse)]
	enter.call_deferred(id, "", "altar")

func _clear_room_switches() -> void:
	# Ordinary puzzle switches reset on arrival/R. Story latches and each holdout survive.
	if room_id != "R20":
		flags.erase(room_id+"/解房")
	flags.erase(room_id+"/高路机关")

func _reset_chase() -> void:
	room.reset_mechanisms()
	_clear_room_switches()
	refresh()
	if is_instance_valid(room.ghost):
		room.ghost.reset_chase(room.get_node("Player").room_spawn)

func bay_near_player():
	if ending or room == null:
		return null
	var p = room.get_node("Player")
	for bay in room.get_node("Bays").get_children():
		if absf(p.position.x - bay.position.x) <= 13 and p.position.y >= (room.room_size.y-2)*16:
			return bay
	return null

func _input(event: InputEvent) -> void:
	if room == null:
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_START: hud.toggle("map")
			JOY_BUTTON_BACK: toggle_aim_mode()
			JOY_BUTTON_X: board_bay()
			_: return
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_M: hud.toggle("map")
		KEY_TAB: hud.toggle("card")
		KEY_ESCAPE: hud.close_panel()
		KEY_P: toggle_phase()
		KEY_F2: grant_all(true)
		KEY_F3: grant_all(false)
		KEY_C:
			colorblind = not colorblind
			room.set_patterns(colorblind)
		KEY_J: toggle_aim_mode()
		KEY_G:
			grid = not grid
			refresh()
		KEY_W: board_bay()
		_: return
	get_viewport().set_input_as_handled()

func toggle_aim_mode() -> void:
	controls.single_stick = not controls.single_stick
	notice = "左摇杆移动兼瞄准" if controls.single_stick else "左摇杆移动 · 右摇杆瞄准"
	hud.refresh()

func board_bay() -> void:
	if hud.panel.is_empty():
		var bay = bay_near_player()
		if bay:
			room.get_node("Player")._respawn_at(bay.position-Vector2(0,1))
			notice = bay.get_meta("label")
			hud.refresh()
