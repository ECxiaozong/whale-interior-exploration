extends Node
const GameKeys := preload("res://scripts/gameplay_keys.gd")
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const Room := preload("res://scripts/ldtk_room.gd")
const GateMode := preload("res://scripts/gate_mode_fx.gd")
const SaveStore := preload("res://scripts/save_store.gd")
const Epilogue := preload("res://scripts/act5_epilogue.gd")
var epilogue: Epilogue
const Picker := preload("res://scripts/dev_level_picker.gd")
const RoomTransitionFX := preload("res://scripts/room_transition_fx.gd")
const Minimap := preload("res://scripts/wordless_minimap.gd")
const PauseMenu := preload("res://scripts/pause_menu_fx.gd")
const TitleScreen := preload("res://scripts/title_screen_fx.gd")
const MirrorBridgeOverlay := preload("res://scripts/mirror_bridge_fx.gd")
const HERO := preload("res://scenes/player.tscn")
const SHADERS := [
	preload("res://assets/shaders/01_deepsea_caustics_godrays.gdshader"),
	preload("res://assets/shaders/02_gastric_acid_surface_glow.gdshader"),
	preload("res://assets/shaders/03_lung_wind_stream_distort.gdshader"),
	preload("res://assets/shaders/04_heart_organ_pulse_vignette.gdshader"),
	preload("res://assets/shaders/05_brain_mirror_water_reflection.gdshader"),
	preload("res://assets/shaders/06_whale_ghost_spectral_aura.gdshader"),
	preload("res://assets/shaders/07_hitstop_flash_and_pixel_outline.gdshader"),
	preload("res://assets/shaders/08_coast_sunrise_bloom_palette.gdshader")
]
const CRT_SHADER := preload("res://scripts/crt_post.gdshader")
const CRT_PRESETS := [0.0, 0.35, 0.65]
const CRT_LABELS := ["CRT:关闭", "CRT:柔和", "CRT:复古"]
var rooms := {}
var room: Room
var current := ""
var entry := ""
var player
var checkpoint_room := ""
var checkpoint_spawn := Vector2.ZERO
const SPECIAL_ORANGES_PER_HEART := 4
const MEMBRANE_TUTORIAL := "tutorial:membrane"
var saved_collected := {}
var temp_collected := {}
var saved_special_oranges := {}
# 永久奖励和已提交的机关记录。临时解锁可跨房，触坛提交，回坛时回滚。
var saved_unlocked_channels := {}
var temp_unlocked_channels := {}
# 本局实体快照不写盘。门锁、紫烛和跨房联动以频道为准。
var room_puzzles := {}
var broken_rocks := {}
var saved_broken_rocks := {}
var collected: Dictionary:
	get:
		return saved_collected.merged(temp_collected)
var save_enabled := not DisplayServer.get_name().to_lower().begins_with("headless")
var title_enabled := not DisplayServer.get_name().to_lower().begins_with("headless")
var active_slot := 0
var _slot_base_override := ""
var _title_shown_once := false
var override_path := ""
var save_path := ""
var _world_path := ""
var _first_room := ""
var death_pending := false
var patterns := false
var source_path := ""
const ZOOM_PRESETS := [2.0, 2.5, 3.2]
const ZOOM_LABELS := ["视野:整屏32x18(2x锐利)", "视野:适中26x15", "视野:特写20x11"]
const CAMERA_MODES := ["auto", "lock", "snap", "follow"]
const CAMERA_OVERRIDE_LABELS := ["镜头:房间默认", "镜头:强锁(lock)", "镜头:屏切(snap)", "镜头:跟随(follow)"]
var zoom_index := 0
var camera_override_index := 0
var crt_index := 1
var crt_mat: ShaderMaterial
var crt_glitch_left := 0.0
var shake_left := 0.0
var shake_duration := 0.0
var shake_strength := 0.0
var kick_offset := Vector2.ZERO
var _zoom_punch_boost := 0.0
var _zoom_punch_hold := 0.0
var _zoom_punch_dur := 0.35
var _zoom_punch_left := 0.0
var _zoom_punch_focus := Vector2.ZERO
var _boss_cam_blend := 0.0
var _was_revealed := false
var camera := Camera2D.new()
var camera_pan_offset := Vector2.ZERO
var camera_pan_pinned := false
var _pan_target := Vector2.ZERO
var _pan_peek_hold := 0.0
var _pan_peeking := false
var _pan_rmb_drag := false
var _pan_viewfinder: PanViewfinder

class PanViewfinder extends Node2D:
	var strength := 0.0
	var pinned := false
	var view_size := Vector2(1024, 576)

	func _draw() -> void:
		if strength <= 0.02:
			return
		var col := Color(0.98, 0.84, 0.36, strength * 0.72) if pinned else Color(0.32, 0.94, 1.0, strength * 0.62)
		var m := 10.0
		var arm := 18.0
		var w := view_size.x
		var h := view_size.y
		for c in [
			[Vector2(m, m), Vector2(1, 0), Vector2(0, 1)],
			[Vector2(w - m, m), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(m, h - m), Vector2(1, 0), Vector2(0, -1)],
			[Vector2(w - m, h - m), Vector2(-1, 0), Vector2(0, -1)],
		]:
			var p: Vector2 = c[0]
			draw_line(p, p + (c[1] as Vector2) * arm, col, 2.0)
			draw_line(p, p + (c[2] as Vector2) * arm, col, 2.0)
var revision := 0
var closing := false
var picker: CanvasLayer
var minimap: Minimap
var pause_menu: CanvasLayer
var title_screen: TitleScreen
var telemetry: Node
var transition_fx: RoomTransitionFX
var _mirror_overlay: Node2D
@onready var source: SubViewport = $Source
@onready var picture: TextureRect = $Picture
@onready var hud = $HUD
@onready var orange_notice := preload("res://scripts/orange_notice.gd").new()
@onready var death_feedback := preload("res://scripts/death_feedback.gd").new()
@onready var watcher = $Watcher

func _ready() -> void:
	get_tree().auto_accept_quit = false
	# The scene has attached Source before _ready. The camera owns subsequent scrolling.
	if source.is_inside_tree():
		source.world_2d = World2D.new()
		source.canvas_transform = Transform2D.IDENTITY
	picture.texture = source.get_texture()
	player = HERO.instantiate()
	$Source/World.add_child(player)
	var z: float = ZOOM_PRESETS[zoom_index]
	camera.zoom = Vector2(z, z)
	$Source/World.add_child(camera)
	camera.make_current()
	player.set_physics_process(false)
	player.shrimp_unlocked = false
	player.altar_touched.connect(_altar)
	player.orange_taken.connect(_orange)
	player.special_orange_taken.connect(_special_orange)
	player.membrane_learned.connect(_on_membrane_learned)
	player.died.connect(_request_respawn)
	player.room_reset_requested.connect(_reset_requested)
	hud.player = player
	hud.add_child(death_feedback)
	death_feedback.bind_player(player)
	var stomach_route_rules := preload("res://scripts/stomach_route_rules.gd").new()
	stomach_route_rules.game = self
	add_child(stomach_route_rules)
	_mirror_overlay = MirrorBridgeOverlay.new()
	_mirror_overlay.setup(self)
	add_child(_mirror_overlay)
	move_child(_mirror_overlay, hud.get_index())
	transition_fx = RoomTransitionFX.new()
	add_child(transition_fx)
	move_child(transition_fx, hud.get_index())
	transition_fx.setup(picture)
	_setup_crt_post()
	_pan_viewfinder = PanViewfinder.new()
	_pan_viewfinder.name = "CameraPanViewfinder"
	hud.add_child(_pan_viewfinder)
	minimap = Minimap.new()
	add_child(minimap)
	minimap.setup(self)
	# Main drives the map tick alongside the camera, including its open-map pulse.
	minimap.set_process(false)
	if not Loader.player_build():
		picker = Picker.new()
		add_child(picker)
		picker.setup(self)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.setup(self)
	orange_notice.setup(self)
	title_screen = TitleScreen.new()
	add_child(title_screen)
	move_child(title_screen, $CRTRect.get_index())
	title_screen.setup(self)
	_slot_base_override = override_path
	_setup_playtest_telemetry()
	if not override_path.is_empty() and _slot_base_override.is_empty():
		_slot_base_override = override_path
	watcher.world_ready.connect(_load_world)
	if Loader.player_build():
		watcher.watch(Loader.path_for_session())
		watcher.set_process(false)
	else:
		watcher.watch(source_path if not source_path.is_empty() else Loader.path_for_session())

func _setup_playtest_telemetry() -> void:
	var args := OS.get_cmdline_user_args()
	var path := OS.get_environment("WR_PLAYTEST_LOG")
	if path.is_empty() and not args.has("--playtest-log"):
		return
	var recorder: GDScript = load("res://scripts/playtest_telemetry.gd")
	if args.has("--playtest-log"):
		path = recorder.cli_path(args)
		if path.is_empty():
			push_error("--playtest-log 缺少文件路径")
			shutdown.call_deferred(1)
			return
	# 双击启动器为本场分配独立的祭坛存档槽。
	if OS.has_environment("WR_PLAYTEST_SAVE") and override_path.is_empty():
		override_path = OS.get_environment("WR_PLAYTEST_SAVE")
	telemetry = recorder.new()
	telemetry.enabled = true
	telemetry.log_path = path
	add_child(telemetry)
	if not telemetry.is_recording():
		shutdown.call_deferred(1)

func switch_world(world_file: String) -> void:
	if not Loader.player_build():
		watcher.watch(world_file)

func mouse_aim_vector(origin_world: Vector2) -> Vector2:
	if picture == null or source == null:
		return Vector2.ZERO
	var rect := picture.get_global_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	var uv := (picture.get_global_mouse_position() - rect.position) / rect.size
	var vp_pos := uv * Vector2(source.size)
	var world_mouse := source.get_canvas_transform().affine_inverse() * vp_pos
	return world_mouse - origin_world

func _cli_start_room() -> String:
	if Loader.player_build():
		return ""
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--start-room="):
			return arg.trim_prefix("--start-room=").strip_edges()
	return ""


func _load_world(snapshot: Dictionary) -> void:
	var live := room != null
	rooms = snapshot.duplicate()
	preload("res://scripts/deferred_exits.gd").apply(rooms)
	var sorted_ids := rooms.keys()
	sorted_ids.sort()
	# Standalone room snapshots can omit world coordinates. Lay those rooms out in a row.
	var next_x := 0
	for id in sorted_ids:
		var level: Dictionary = rooms[id]
		if not level.has_all(["worldX", "worldY"]):
			level = {"worldX": next_x, "worldY": 0}.merged(level, true)
			rooms[id] = level
		next_x = maxi(next_x, int(level.worldX) + int(level.pxWid))
	var cli_room := _cli_start_room()
	if not cli_room.is_empty() and rooms.has(cli_room):
		_first_room = cli_room
	else:
		_first_room = "R01" if rooms.has("R01") else str(sorted_ids[0])
	var world_path := SaveStore.normalize_world(watcher.path)
	var new_world := _world_path != world_path
	var open_boot_title := not _title_shown_once and _should_open_title_on_boot()
	# A live edit can replace the room data during a dive. Build it at slot entry
	# so enter() never resets the swimming player or takes over the camera.
	if not new_world and title_screen != null and title_screen.at_sea():
		revision += 1
		title_screen.refresh_slots()
		return
	if new_world:
		_world_path = world_path
		save_path = SaveStore.path_for_world(_world_path, override_path)
		_reset_progress()
		if save_enabled and not open_boot_title:
			_restore_checkpoint(SaveStore.read_save(_world_path, override_path))
	var resume := not open_boot_title and new_world and rooms.has(checkpoint_room) and (cli_room.is_empty() or not rooms.has(cli_room))
	var next := current if rooms.has(current) else _first_room
	enter(checkpoint_room if resume else next, entry, live and next == current,
		Vector2.ZERO, Vector2.ZERO, resume)
	if open_boot_title and title_screen != null:
		_title_shown_once = true
		title_screen.open_title()
	elif title_screen != null and title_screen.at_sea():
		title_screen.suspend_room()
	revision += 1
	if live:
		hud.flash_left = 0.14
		get_node("/root/AudioManager").effect("altar_save_chime",-10.0)
	if picker != null and picker.is_open:
		picker.refresh()

func enter(id: String, spawn_id := "", preserve := false, direction := Vector2.ZERO, offset := Vector2.ZERO, at_checkpoint := false) -> void:
	if not rooms.has(id):
		if room != null:
			room.exiting = false
		return
	transition_fx.finish()
	var slide := room != null and transition_fx.capture(source, direction)
	var feet: Vector2 = player.position
	var puff: bool = player.inflated
	var hull: Vector2 = player.body_rect().size
	var chase_speed := 0.0
	var previous_altar := ""
	var previous_id := current
	if room != null and not at_checkpoint and not current.is_empty() and is_instance_valid(room.ghost):
		chase_speed = room.ghost.speed_px
	if preserve and is_instance_valid(player._inside_altar):
		previous_altar = str(player._inside_altar.get_meta("iid"))
	var carried_keys: Array[String] = []
	var reuse := room != null and preserve and current == id
	if room != null:
		if not current.is_empty() and minimap != null:
			minimap._sync()
		# 重开或换世界已清空 current，不能把旧房写回新一局。
		if not current.is_empty():
			var leaving := current != id or at_checkpoint or death_pending
			room_puzzles[current] = room.snapshot_puzzle(leaving)
			# 必须在快照之后清理，否则同房复活会把刚丢弃的锚行程写回来。
			if at_checkpoint:
				for state in room_puzzles.values():
					Room.clear_counterweights(state)
			elif death_pending:
				Room.clear_counterweights(room_puzzles[current])
			elif leaving and is_instance_valid(room.counterweight_rig):
				_restore_anchor_supports(current, broken_rocks.get(current, {}), room_puzzles[current])
			carried_keys = room.pending_keys()
		player.clear_room_contacts()
		if reuse:
			room.clear_contents()
		else:
			room.free()
	current = id
	entry = spawn_id
	if not reuse:
		room = Room.new()
		$Source/World.add_child(room)
		room.travel.connect(_request_travel)
		room.channel_unlocked.connect(_remember_channel)
		room.badge_collected.connect(_on_badge_collected)
		player.shot_impact.connect(room.on_shot)
		player.heavy_released.connect(room.on_anchor)
		player.plug_pulled.connect(room.on_plug_pulled)
	if not preserve and bool(preload("res://scripts/world_room_format.gd").room_settings(rooms[id].get("fieldInstances")).get("entry_checkpoint", false)):
		broken_rocks.erase(id)
	room.build(rooms[id],player,collected,saved_special_oranges,broken_rocks.get_or_add(id, {}))
	room.restore_channels(id, saved_unlocked_channels.merged(temp_unlocked_channels), not room_puzzles.has(id))
	if id == "A2_05":
		preload("res://scripts/well_gate.gd").setup(self, previous_id)
	room.restore_puzzle(room_puzzles.get(id, {}))
	room.grid.show_patterns(patterns)
	player.room_root = room
	player.bind_crates(room.by_kind.get("Crate",[]) + room.by_kind.get("Salt",[]))
	var spawn := room.safe_spawn(spawn_id)
	var keep := preserve and room.clear_at(feet,hull)
	player.room_spawn = spawn
	if not rooms.has(checkpoint_room):
		checkpoint_room = current
		checkpoint_spawn = spawn
	player.altar_spawn = checkpoint_spawn
	room.sync_altar_statues(current == checkpoint_room, checkpoint_spawn)
	if not preserve or not room.clear_at(player.last_safe, hull):
		player.last_safe = spawn
	if direction != Vector2.ZERO:
		# The same moving body crosses the seam. Room contacts and the local safe floor change.
		player.position = room.doorway_spawn(spawn_id, previous_id, direction, offset, hull)
		player.sync_spawn_gravity(player.position)
		if direction.x != 0.0:
			room.arrival_velocity_x = player.velocity.x
		elif direction == Vector2.UP and ((current == "A3_05" and previous_id == "A3_08") or (current == "A3_15" and previous_id == "A3_11")) and room.clear_at(room.spawns[spawn_id], hull):
			# These shafts receive the player on a solid walkway beside the opening.
			player.position = room.spawns[spawn_id]
			player.velocity = Vector2.ZERO
		elif direction == Vector2.UP:
			# Preserve faster ascents and give a spent jump enough lift to clear the receiving sill.
			var gravity: float = player.cfg.movement.gravity
			if player._shrimp_rising:
				gravity *= float(player.cfg.shrimp.recoil_gravity_mult)
			var rise := room.shaft_rise_tiles(player.position, hull, spawn_id)
			var launch: float = player._launch_speed_g(rise, gravity, get_physics_process_delta_time())
			player.velocity.y = minf(player.velocity.y, -launch * player.tile)
			if room.entry_shaft == null and player.octopus_unlocked and spawn.y < player.position.y:
				player.grip_resume_y = spawn.y
		elif direction == Vector2.DOWN:
			if player.gravity_sign < 0.0:
				var gravity: float = player.cfg.movement.gravity
				if player._shrimp_rising:
					gravity *= float(player.cfg.shrimp.recoil_gravity_mult)
				var launch: float = player._launch_speed_g(2.5, gravity, get_physics_process_delta_time())
				player.velocity.y = clampf(maxf(player.velocity.y, launch * player.tile), 0.0, 260.0)
			else:
				player.velocity.y = minf(player.velocity.y, 260.0)
		player.reset_physics_interpolation()
	elif at_checkpoint:
		# 热编辑可能已用岩体填住旧祭坛。此时退回本房安全出生点。
		var size := Vector2.ONE * float(player.tile)
		if not room.clear_at(checkpoint_spawn, size):
			checkpoint_spawn = spawn
		elif room.brain_mirror != null:
			checkpoint_spawn = room.brain_mirror.recover_checkpoint(checkpoint_spawn, size, spawn)
		player.altar_spawn = checkpoint_spawn
		player.revive_at(checkpoint_spawn)
	else:
		player._respawn_at(feet if keep else spawn)
	for channel in carried_keys:
		room.grant_key(channel, player.position + Vector2(0, -18), true)
	if keep and room.entities.has(previous_altar):
		player._inside_altar = room.entities[previous_altar]
	if keep and puff:
		player._set_size(true)
	if chase_speed > 0 and (reuse or int(room.settings.act) == 6):
		room.spawn_ghost(chase_speed)
	player.set_physics_process(true)
	camera.limit_left = 0
	camera.limit_top = 0
	reset_camera_pan()
	_apply_camera_bounds()
	_boss_cam_blend = 1.0 if (room.boss_camera_rect.has_area() and room.boss_camera_rect.grow(8.0).has_point(player.position)) else 0.0
	_update_camera(true)
	minimap._sync()
	if picker != null:
		picker.update_room_tag()
	mount_shader(_effective_shader_id())
	if slide:
		transition_fx.start(direction, player, room)
	var conductors: Array = room.by_kind.get("Act4Pulse", [])
	var rate: float = conductors[0].rate if not conductors.is_empty() else 1.0
	get_node("/root/AudioManager").enter_room(str(room.settings.bgm_track), room.is_aero(), rate)
	_sync_act4_symphony()

func _sync_act4_symphony(channel := "") -> void:
	const Symphony := preload("res://scripts/act4_symphony_audio.gd")
	const COMPLETE := "perm_symphony_complete"
	if not channel.is_empty() and channel.rsplit(":", true, 1)[-1] in Symphony.STEM_CHANNELS.values():
		var reward := channel if ":" in channel else current + ":" + channel
		if not saved_unlocked_channels.has(reward):
			saved_unlocked_channels[reward] = true
			_commit_reward("saved_unlocked_channels", reward)
	var unlocked := saved_unlocked_channels.merged(temp_unlocked_channels)
	var stems := Symphony.unlocked_stems(unlocked)
	if stems.has_all(Symphony.MAIN_STEM_IDS):
		temp_unlocked_channels[COMPLETE] = true
		if not saved_unlocked_channels.has(COMPLETE):
			saved_unlocked_channels[COMPLETE] = true
			_commit_reward("saved_unlocked_channels", COMPLETE)
	if current.is_empty() or not is_instance_valid(room):
		return
	if int(room.settings.act) == 4 and stems.has_all(Symphony.MAIN_STEM_IDS):
		room.channels[COMPLETE] = true
	var audio = get_node("/root/AudioManager")
	var rate: float = audio.music.pitch_scale if is_instance_valid(audio.music) else 1.0
	audio.sync_act4_stems(unlocked, bool(room.settings.get("oasis", false)), int(room.settings.act) == 4, rate)

func _effective_shader_id() -> int:
	if room == null:
		return 1
	var sid := int(room.settings.shader_id)
	if room.brain_mirror == null and not room.is_aero() and sid != 5 and (room.has_mirror_water() or not room.by_kind.get("MirrorBridge", []).is_empty()):
		return 5
	return sid

func cycle_zoom() -> void:
	zoom_index = (zoom_index + 1) % ZOOM_PRESETS.size()
	var z: float = ZOOM_PRESETS[zoom_index]
	camera.zoom = Vector2(z, z)
	_apply_camera_bounds()
	_update_camera(true)

func cycle_camera_mode() -> void:
	camera_override_index = (camera_override_index + 1) % CAMERA_MODES.size()
	_apply_camera_bounds()
	_update_camera(true)

func _setup_crt_post() -> void:
	var rect := ColorRect.new()
	rect.name = "CRTRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 1)
	crt_mat = ShaderMaterial.new()
	crt_mat.shader = CRT_SHADER
	crt_mat.set_shader_parameter("source_rows", 288.0)
	crt_mat.set_shader_parameter("intensity", CRT_PRESETS[crt_index])
	crt_mat.set_shader_parameter("glitch", 0.0)
	rect.material = crt_mat
	add_child(rect)
	# Keep CRT strictly below HUD so hearts, orange, and spirit silhouettes stay razor crisp.
	move_child(rect, hud.get_index())

func cycle_crt_mode() -> void:
	set_crt_mode((crt_index + 1) % CRT_PRESETS.size())

func set_crt_mode(idx: int) -> void:
	_apply_crt_mode(idx)
	# A preference change must never commit pickups or abilities acquired since the altar.
	if save_enabled and not _world_path.is_empty():
		var committed := SaveStore.read_save(_world_path, override_path)
		if rooms.has(committed.get("checkpoint_room", "")):
			committed.crt_index = crt_index
			_persist(committed)

func _apply_crt_mode(idx: int) -> void:
	crt_index = posmod(idx, CRT_PRESETS.size())
	if crt_mat != null:
		crt_mat.set_shader_parameter("intensity", CRT_PRESETS[crt_index])

func trigger_crt_glitch(duration := 0.22) -> void:
	crt_glitch_left = maxf(crt_glitch_left, duration)

func shake_camera(strength := 2.4, duration := 0.12) -> void:
	if strength >= shake_strength or shake_left <= 0.0:
		shake_strength = strength
		shake_duration = maxf(0.01, duration)
		shake_left = duration

func kick_camera(dir: Vector2, px := 3.2) -> void:
	if dir.length() > 0.05:
		kick_offset = (kick_offset + dir.normalized() * px).limit_length(6.5)

func punch_camera_zoom(focus_world_pos: Vector2, boost := 0.26, hold := 0.11, recover := 0.36) -> void:
	_zoom_punch_focus = focus_world_pos
	_zoom_punch_boost = clampf(boost, 0.0, 0.65)
	_zoom_punch_hold = maxf(0.0, hold)
	_zoom_punch_dur = maxf(0.05, recover)
	_zoom_punch_left = _zoom_punch_dur
	var base_z: float = ZOOM_PRESETS[zoom_index]
	camera.zoom = Vector2(base_z + _zoom_punch_boost, base_z + _zoom_punch_boost)
	_apply_camera_bounds()

func effective_camera_mode() -> String:
	var mode := "auto"
	if camera_override_index > 0:
		mode = CAMERA_MODES[camera_override_index]
	elif room != null:
		mode = str(room.settings.get("camera_mode", "auto")).to_lower()
	if mode not in ["auto", "lock", "snap", "follow"]:
		mode = "auto"
	if mode == "auto" and room != null and room.level.has("pxWid"):
		var z: float = maxf(0.1, camera.zoom.x)
		var vw := float(source.size.x) / z
		var vh := float(source.size.y) / z
		return "lock" if float(room.level.pxWid) <= vw + 0.5 and float(room.level.pxHei) <= vh + 0.5 else "follow"
	return mode

func _apply_camera_bounds() -> void:
	if room == null or not room.level.has("pxWid"):
		return
	var z: float = maxf(0.1, camera.zoom.x)
	camera.limit_right = maxi(ceili(float(source.size.x) / z), int(room.level.pxWid))
	camera.limit_bottom = maxi(ceili(float(source.size.y) / z), int(room.level.pxHei))

func reset_camera_pan() -> void:
	camera_pan_offset = Vector2.ZERO
	_pan_target = Vector2.ZERO
	camera_pan_pinned = false
	_pan_peek_hold = 0.0
	_pan_peeking = false
	_pan_rmb_drag = false
	if is_instance_valid(player):
		player.camera_pan_locked = false

func set_camera_pan_target(offset: Vector2, pin := false) -> void:
	_pan_target = offset
	camera_pan_pinned = pin
	if pin:
		_pan_peeking = false
		if is_instance_valid(player):
			player.camera_pan_locked = false

func camera_world_rect(unpanned := false) -> Rect2:
	if room == null or not room.level.has("pxWid"):
		return Rect2(0, 0, 512, 288)
	var z: float = maxf(0.1, camera.zoom.x)
	var vw := float(source.size.x) / z
	var vh := float(source.size.y) / z
	var rw := maxf(vw, float(room.level.pxWid))
	var rh := maxf(vh, float(room.level.pxHei))
	var center := _base_camera_position(effective_camera_mode(), vw, vh, rw, rh) if unpanned else camera.position
	var cx := clampf(center.x, vw * 0.5, rw - vw * 0.5)
	var cy := clampf(center.y, vh * 0.5, rh - vh * 0.5)
	return Rect2(cx - vw * 0.5, cy - vh * 0.5, vw, vh)

func _update_camera_pan(dt: float) -> void:
	if room == null or not is_instance_valid(player) or not room.level.has("pxWid"):
		return
	var z: float = maxf(0.1, camera.zoom.x)
	var vw := float(source.size.x) / z
	var vh := float(source.size.y) / z
	var rw := float(room.level.pxWid)
	var rh := float(room.level.pxHei)
	var can_pan_x := rw > vw + 1.0
	var can_pan_y := rh > vh + 1.0
	if not can_pan_x and not can_pan_y:
		if camera_pan_offset != Vector2.ZERO:
			reset_camera_pan()
		return
	# 1. 手柄右摇杆随时平滑移镜（不打断左摇杆控制角色/替身）
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	var stick_active := absf(rx) > 0.25 or absf(ry) > 0.25
	if stick_active:
		_pan_target += Vector2(rx if absf(rx) > 0.25 else 0.0, ry if absf(ry) > 0.25 else 0.0) * 260.0 * dt
	# 2. 纯键盘不明说二段探头：静止站定按住 W/S 0.32s 进入移镜态，按 WASD 自由滑出视野；按 Q 钉住镜头即可控替身！
	var held_w := GameKeys.held(KEY_W)
	var held_s := GameKeys.held(KEY_S)
	var held_a := GameKeys.held(KEY_A)
	var held_d := GameKeys.held(KEY_D)
	if not camera_pan_pinned and not _pan_rmb_drag:
		var still_ground: bool = player.is_on_floor() and absf(player.velocity.x) < 8.0 and not player._hat
		if not _pan_peeking:
			# 键帽示范会按住 S 超过移镜阈值。站在可下穿面时，给跳跃留出完整输入时间。
			var ready_to_drop: bool = still_ground and held_s and not player.drop_supports().is_empty()
			if still_ground and (held_w or held_s) and not held_a and not held_d and not ready_to_drop:
				_pan_peek_hold += dt
				if _pan_peek_hold >= 0.32:
					_pan_peeking = true
					player.camera_pan_locked = true
			else:
				_pan_peek_hold = 0.0
		else:
			var kx := float(int(held_d) - int(held_a))
			var ky := float(int(held_s) - int(held_w))
			if kx == 0.0 and ky == 0.0:
				_pan_peeking = false
				_pan_peek_hold = 0.0
				player.camera_pan_locked = false
			else:
				_pan_target += Vector2(kx, ky).normalized() * 250.0 * dt
	if not _pan_peeking and not _pan_rmb_drag and not stick_active and not camera_pan_pinned:
		_pan_target = _pan_target.lerp(Vector2.ZERO, minf(1.0, dt * 10.0))
		if _pan_target.length() < 0.8:
			_pan_target = Vector2.ZERO
	_pan_target.x = clampf(_pan_target.x, -rw, rw) if can_pan_x else 0.0
	_pan_target.y = clampf(_pan_target.y, -rh, rh) if can_pan_y else 0.0
	camera_pan_offset = camera_pan_offset.lerp(_pan_target, minf(1.0, dt * 12.0))
	if _pan_viewfinder != null:
		_pan_viewfinder.view_size = Vector2(get_viewport().get_visible_rect().size)
		_pan_viewfinder.pinned = camera_pan_pinned
		_pan_viewfinder.strength = clampf((camera_pan_offset.length() - 6.0) / 36.0, 0.0, 1.0)
		_pan_viewfinder.queue_redraw()

func _base_camera_position(mode: String, vw: float, vh: float, rw: float, rh: float) -> Vector2:
	if mode == "lock":
		return Vector2(rw * 0.5, rh * 0.5)
	if mode == "snap":
		# Öoo-style integer screen-grid hard cut with y-1 bias to avoid edge flicker.
		var sw := maxi(16, int(round(vw)))
		var sh := maxi(16, int(round(vh)))
		var sx := clampi(floori(maxf(0.0, player.position.x) / float(sw)) * sw, 0, maxi(0, int(room.level.pxWid) - sw))
		var sy := clampi(floori(maxf(0.0, player.position.y - 1.0) / float(sh)) * sh, 0, maxi(0, int(room.level.pxHei) - sh))
		var cx := rw * 0.5 if rw <= float(sw) else float(sx) + float(sw) * 0.5
		var cy := rh * 0.5 if rh <= float(sh) else float(sy) + float(sh) * 0.5
		return Vector2(cx, cy)
	var peek: float = float(room.settings.get("camera_peek_left_px", 0.0))
	if peek > 0.0 and player.position.x >= float(room.settings.get("camera_peek_min_x", 0.0)) and player.position.x <= float(room.settings.get("camera_peek_max_x", room.level.pxWid)) and player.position.y <= float(room.settings.get("camera_peek_max_y", room.level.pxHei)):
		return player.position + Vector2(-peek, -8.0)
	return player.position

func _update_camera(immediate := false) -> void:
	if room == null or not is_instance_valid(player) or not room.level.has("pxWid"):
		return
	var z: float = maxf(0.1, camera.zoom.x)
	var vw := float(source.size.x) / z
	var vh := float(source.size.y) / z
	var rw := float(room.level.pxWid)
	var rh := float(room.level.pxHei)
	var mode := effective_camera_mode()
	var base_pos := _base_camera_position(mode, vw, vh, rw, rh)
	if room.boss_camera_rect.has_area() and _boss_cam_blend > 0.001:
		var bc: Vector2 = room.boss_camera_rect.get_center()
		bc.x = clampf(bc.x, vw * 0.5, maxf(vw * 0.5, rw - vw * 0.5))
		bc.y = clampf(bc.y, vh * 0.5, maxf(vh * 0.5, rh - vh * 0.5))
		var w := _boss_cam_blend * _boss_cam_blend * (3.0 - 2.0 * _boss_cam_blend)
		base_pos = base_pos.lerp(bc, w)
	if _zoom_punch_boost > 0.001 and (_zoom_punch_hold > 0.0 or _zoom_punch_left > 0.0):
		var p_ratio := 1.0 if _zoom_punch_hold > 0.0 else clampf(_zoom_punch_left / maxf(0.05, _zoom_punch_dur), 0.0, 1.0)
		var f_pos := Vector2(clampf(_zoom_punch_focus.x, vw * 0.5, maxf(vw * 0.5, rw - vw * 0.5)),
			clampf(_zoom_punch_focus.y, vh * 0.5, maxf(vh * 0.5, rh - vh * 0.5)))
		base_pos = base_pos.lerp(f_pos, 0.24 * p_ratio)
	camera.position_smoothing_enabled = mode == "follow" and not immediate and camera_pan_offset.length() < 1.0
	if mode == "follow":
		camera.position_smoothing_speed = 9.0
	if camera_pan_offset.length() >= 0.5:
		var max_cx := maxf(vw * 0.5, rw - vw * 0.5)
		var max_cy := maxf(vh * 0.5, rh - vh * 0.5)
		var raw_pos := base_pos + camera_pan_offset
		camera.position = Vector2(clampf(raw_pos.x, vw * 0.5, max_cx), clampf(raw_pos.y, vh * 0.5, max_cy))
		camera.reset_smoothing()
		camera.force_update_scroll()
	else:
		camera.position = base_pos
		if immediate or mode != "follow":
			camera.reset_smoothing()
			camera.force_update_scroll()

func mount_shader(id: int, prologue := false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SHADERS[id-1]
	picture.material = null
	player.body_sprite.material = null
	var daylight := not prologue and room != null and room.is_aero()
	if crt_mat != null:
		crt_mat.set_shader_parameter("aero_daylight", daylight)
	if daylight:
		return # The branch uses its own glass post-process and pool-local reflection.
	if not prologue and room != null:
		room.set_backdrop_shader(null)
		if room.brain_mirror != null and id == 5:
			return
	if id in [6,7]:
		# These atlases use alpha-neighbour sampling around a silhouette.
		player.body_sprite.material = mat
	elif id in [2, 3]:
		# 暗室禁挂 unshaded 背景着色器，确保视差背景完整受 dark_canvas 与点光源压暗/闪亮联动。
		if room != null and bool(room.settings.get("dark_room", false)):
			return
		# Keep Act 2 acid vapor & Act 3 wind distortion strictly in the cavern backdrop, never painting over solid rock walls.
		if id == 2:
			mat.set_shader_parameter("surface_y", 0.78)
			mat.set_shader_parameter("strength", 0.24 if room.settings.get("acid_surface_effect", true) else 0.0)
		else:
			mat.set_shader_parameter("strength", 0.22)
		if room != null:
			room.set_backdrop_shader(mat)
	else:
		match id:
			1:
				mat.set_shader_parameter("strength", 0.16)
			4:
				# 外围音乐王国彻底静止清透；仅心脏核心区（心肌弹射房、司祭核心、显式 heart_core）启用柔和边缘呼吸。
				var boss_room: bool = room != null and room.by_kind.get("Act4Pulse", []).any(func(p): return p.fields.score == "boss")
				var heart_core: bool = boss_room or (room != null and (room.by_kind.has("Act4PumpPad") or bool(room.settings.get("heart_core", false))))
				mat.set_shader_parameter("pressure", 0.42 if boss_room else (0.24 if heart_core else 0.0))
			5:
				mat.set_shader_parameter("ripple_px", 1.1)
			8:
				mat.set_shader_parameter("dawn", 0.36)
		picture.material = mat

func _update_camera_shake(dt: float) -> void:
	var cam_ofs := Vector2.ZERO
	if kick_offset.length_squared() > 0.04:
		cam_ofs += kick_offset.round()
		kick_offset = kick_offset.lerp(Vector2.ZERO, minf(1.0, dt * 20.0))
	else:
		kick_offset = Vector2.ZERO
	if shake_left > 0.0:
		shake_left = maxf(0.0, shake_left - dt)
		var decay := shake_left / maxf(0.01, shake_duration)
		var amp := shake_strength * decay
		cam_ofs += Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
	if camera.offset != cam_ofs:
		camera.offset = cam_ofs

func _process(dt: float) -> void:
	if orange_notice.visible or epilogue != null:
		return
	if title_screen != null and title_screen.at_sea():
		_update_camera_shake(dt)
		return
	if picture.material is ShaderMaterial and picture.material.shader == SHADERS[3]:
		var clock: float = get_node("/root/AudioManager").beat_clock()
		# 司祭静拍时屏边也停止搏动，音轨游标继续判拍。
		if room.by_kind.has("Act4Pulse") and room.by_kind.Act4Pulse[0].count_in_silence():
			clock = 0.0
		picture.material.set_shader_parameter("clock_seconds", clock)
	if _zoom_punch_hold > 0.0:
		_zoom_punch_hold = maxf(0.0, _zoom_punch_hold - dt)
	elif _zoom_punch_left > 0.0:
		_zoom_punch_left = maxf(0.0, _zoom_punch_left - dt)
		var base_z: float = ZOOM_PRESETS[zoom_index]
		var ease_t := _zoom_punch_left / maxf(0.05, _zoom_punch_dur)
		var z_now := base_z + _zoom_punch_boost * ease_t * ease_t
		if _zoom_punch_left <= 0.0:
			z_now = base_z
			_zoom_punch_boost = 0.0
		camera.zoom = Vector2(z_now, z_now)
		_apply_camera_bounds()
	if room != null and is_instance_valid(player) and room.boss_camera_rect.has_area():
		var in_boss: bool = room.boss_camera_rect.grow(8.0).has_point(player.position)
		_boss_cam_blend = move_toward(_boss_cam_blend, 1.0 if in_boss else 0.0, dt * 3.0)
	else:
		_boss_cam_blend = 0.0
	_update_camera_pan(dt)
	_update_camera(false)
	minimap._process(dt)
	_update_camera_shake(dt)
	if crt_mat != null:
		var g := 0.0
		if crt_glitch_left > 0.0:
			crt_glitch_left = maxf(0.0, crt_glitch_left - dt)
			g = minf(1.0, crt_glitch_left * 4.5)
		elif room != null and is_instance_valid(room.ghost) and is_instance_valid(player):
			var dist: float = (player.position as Vector2).distance_to(room.ghost.position)
			if dist < 112.0:
				g = clampf((112.0 - dist) / 112.0 * 0.45, 0.0, 0.45)
		crt_mat.set_shader_parameter("glitch", g)
	if room != null:
		if room.revealed and not _was_revealed:
			trigger_crt_glitch(0.28)
		_was_revealed = room.revealed
	if room == null or room.brain_mirror != null or room.is_aero() or _effective_shader_id() != 5 or not source.is_inside_tree():
		return
	var my_px: float = room.mirror_y_px()
	if my_px >= 0.0:
		var y := (source.canvas_transform * Vector2(0, my_px)).y
		picture.material.set_shader_parameter("waterline",clampf(y/float(source.size.y),0,1))
	picture.material.set_shader_parameter("reveal",float(room.revealed))

func _request_travel(id: String, spawn_id: String, direction := Vector2.ZERO, offset := Vector2.ZERO) -> void:
	_finish_travel.call_deferred(room.get_instance_id(),id,spawn_id,direction,offset)

func _finish_travel(previous: int, id: String, spawn_id: String, direction: Vector2, offset: Vector2) -> void:
	if not death_pending and is_instance_valid(room) and room.get_instance_id() == previous:
		var finish := current == "A5_21" and id == "A5_16" and spawn_id == "from_A5_21_lower" \
			and not saved_unlocked_channels.has(SaveStore.COMPLETED) \
			and saved_unlocked_channels.has_all(Epilogue.LIGHTS)
		enter(id,spawn_id,false,direction,offset)
		if finish and current == id:
			saved_unlocked_channels[SaveStore.COMPLETED] = true
			_commit_reward("saved_unlocked_channels", SaveStore.COMPLETED)
			if telemetry != null:
				telemetry.campaign_complete()
			if title_enabled:
				_play_epilogue()

func _play_epilogue() -> void:
	transition_fx.finish()
	source.process_mode = Node.PROCESS_MODE_DISABLED
	player.set_physics_process(false)
	hud.hide()
	epilogue = Epilogue.new()
	add_child(epilogue)
	move_child(epilogue, $CRTRect.get_index())
	epilogue.finished.connect(_end_epilogue, CONNECT_ONE_SHOT)

func _end_epilogue() -> void:
	epilogue.queue_free()
	epilogue = null
	source.process_mode = Node.PROCESS_MODE_PAUSABLE
	return_to_title()

func _reset_requested() -> void:
	if room:
		if room.by_kind.has("Act3Seesaw"):
			room.set_meta("reset_seesaw_crates", true)
		_request_travel(current,entry)

func _request_respawn() -> void:
	if death_pending:
		return
	death_pending = true
	room.exiting = true
	player.set_physics_process(false)
	_respawn.call_deferred()

func return_to_altar() -> void:
	if death_pending or not is_instance_valid(room) or not rooms.has(checkpoint_room):
		return
	death_pending = true
	room.exiting = true
	player.set_physics_process(false)
	_respawn.call_deferred(true)

func _respawn(force_altar := false) -> void:
	if not death_pending:
		return
	if not force_altar and room.settings.get("entry_checkpoint", false):
		enter(current, entry)
		player.revive_at(player.room_spawn)
		death_pending = false
		return
	temp_collected.clear()
	temp_unlocked_channels.clear()
	broken_rocks = saved_broken_rocks.duplicate(true)
	hud.orange_lit = not saved_collected.is_empty() or not saved_special_oranges.is_empty()
	enter(checkpoint_room, "", false, Vector2.ZERO, Vector2.ZERO, true)
	death_pending = false

func _reset_progress() -> void:
	orange_notice.clear_notice()
	death_feedback.clear_notice()
	room_puzzles.clear()
	broken_rocks.clear()
	saved_broken_rocks.clear()
	current = ""
	entry = ""
	death_pending = false
	checkpoint_room = ""
	checkpoint_spawn = Vector2.ZERO
	temp_collected.clear()
	saved_collected.clear()
	saved_special_oranges.clear()
	temp_unlocked_channels.clear()
	saved_unlocked_channels.clear()
	player.learned_membrane = false
	player.membrane_hint_cooldown = 0.0
	for ability in Room.SPIRITS:
		player.set(ability + "_unlocked", false)
	player.set_health_limit(player.BASE_HEALTH_LIMIT, true)
	player._invulnerable = 0.0
	_was_revealed = false
	crt_glitch_left = 0.0
	shake_left = 0.0
	kick_offset = Vector2.ZERO
	camera.offset = Vector2.ZERO
	hud.orange_lit = false
	hud.special_count = 0
	hud.has_pelican_badge = false
	minimap.reset_exploration()
	_apply_crt_mode(1)

func _should_open_title_on_boot() -> bool:
	if not title_enabled:
		return false
	if Loader.player_build():
		return true
	if not _cli_start_room().is_empty():
		return false
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg == "--skip-title":
			return false
	return true

func _apply_slot_path(slot_idx: int) -> void:
	active_slot = clampi(slot_idx, 0, SaveStore.SLOT_COUNT - 1)
	if _slot_base_override.is_empty():
		override_path = "" if active_slot == 0 else SaveStore.slot_path(_world_path, active_slot)
	else:
		override_path = SaveStore.slot_path(_world_path, active_slot, _slot_base_override)
	if not _world_path.is_empty():
		save_path = SaveStore.path_for_world(_world_path, override_path)

func prepare_new_slot(slot_idx: int) -> void:
	_apply_slot_path(slot_idx)
	_reset_progress()
	reset_camera_pan()
	minimap.set_open(false)

func begin_new_game_in_first_room() -> void:
	_reset_progress()
	reset_camera_pan()
	minimap.set_open(false)
	var start_room := "A1_01" if rooms.has("A1_01") else _first_room
	enter(start_room, "start")
	if save_enabled and not _world_path.is_empty() and is_instance_valid(room):
		checkpoint_room = current
		checkpoint_spawn = player.room_spawn
		_write_checkpoint(checkpoint_spawn, {}, {}, "", {}, false)

func load_existing_slot(slot_idx: int) -> void:
	_apply_slot_path(slot_idx)
	_reset_progress()
	reset_camera_pan()
	minimap.set_open(false)
	var state := SaveStore.read_slot(_world_path, active_slot, _slot_base_override)
	_restore_checkpoint(state)
	var has_cp := rooms.has(checkpoint_room)
	var target := checkpoint_room if has_cp else _first_room
	enter(target, "", false, Vector2.ZERO, Vector2.ZERO, has_cp)

func delete_save_slot(slot_idx: int) -> void:
	if save_enabled and not _world_path.is_empty():
		var err := SaveStore.clear_slot(_world_path, slot_idx, _slot_base_override)
		if err != OK:
			push_warning("删除存档槽失败：" + error_string(err))

func return_to_title() -> void:
	orange_notice.clear_notice()
	get_tree().paused = false
	if pause_menu != null and pause_menu.is_open():
		pause_menu.set_open(false)
	if minimap != null and minimap.is_open():
		minimap.set_open(false)
	reset_camera_pan()
	if title_screen != null:
		title_screen.open_title()

func reset_save_and_restart() -> void:
	if _world_path.is_empty():
		return
	if save_enabled:
		var err := SaveStore.clear_save(_world_path, override_path)
		if err != OK:
			push_warning("清档失败：" + error_string(err))
			return
	_reset_progress()
	reset_camera_pan()
	minimap.set_open(false)
	enter(_first_room)
	if hud != null:
		hud.flash_left = 0.25

func _restore_checkpoint(state: Dictionary) -> void:
	if not rooms.has(state.get("checkpoint_room", "")):
		return
	checkpoint_room = state.checkpoint_room
	checkpoint_spawn = Vector2(state.checkpoint_spawn[0], state.checkpoint_spawn[1])
	for id in state.saved_collected:
		saved_collected[id] = true
	if saved_collected.has("lung_song_reward"):
		saved_special_oranges[str(preload("res://scripts/special_orange_art.gd").WHALEWICK)] = true
	for id in state.get("saved_special_oranges", []):
		saved_special_oranges[str(id)] = true
	for id in state.saved_unlocked_channels:
		saved_unlocked_channels[id] = true
	player.learned_membrane = saved_unlocked_channels.has(MEMBRANE_TUTORIAL)
	for id in state.get("broken_rocks", {}):
		var cells := {}
		for cell in state.broken_rocks[id]:
			cells[Vector2i(cell[0], cell[1])] = true
		saved_broken_rocks[id] = cells
	broken_rocks = saved_broken_rocks.duplicate(true)
	for ability in Room.SPIRITS:
		player.set(ability + "_unlocked", state.abilities[ability])
	_sync_special_health_limit(true)
	hud.special_count = saved_special_oranges.size()
	hud.orange_lit = not saved_collected.is_empty() or not saved_special_oranges.is_empty()
	hud.has_pelican_badge = saved_unlocked_channels.has("badge:pelican")
	_apply_crt_mode(int(state.crt_index))
	# Build the new world's index before importing cells. The map prunes missing rooms and cells.
	minimap._sync()
	for id in state.visited_cells:
		for cell in state.visited_cells[id]:
			minimap.mark_visited(id, Vector2i(cell[0], cell[1]))
	for id in state.altar_rooms:
		minimap.mark_altar(id)
	_sync_act4_symphony()

func _remember_channel(channel: String) -> void:
	if int(room.settings.act) == 4 and (channel.begins_with("perm_stem_") or ":perm_stem_" in channel):
		_sync_act4_symphony(channel)
	if current.begins_with("A4_") and channel.begins_with("perm_music_"):
		var reward := current + ":" + channel
		if not saved_unlocked_channels.has(reward):
			saved_unlocked_channels[reward] = true
			_commit_reward("saved_unlocked_channels", reward)
		return
	if channel.begins_with("candle_sync:"):
		saved_unlocked_channels[channel] = true
		_commit_reward("saved_unlocked_channels", channel)
		return
	# 显式门型优先于旧频道命名。多段门共用一条解锁记录。
	var explicit := false
	for gate in room.by_kind.get("Gate", []):
		var f: Dictionary = gate.get_meta("fields")
		if str(f.channel) != channel or f.get("gate_mode") not in [GateMode.PUZZLE, GateMode.SHORTCUT]:
			continue
		explicit = true
		var record := GateMode.record_key(current, f)
		if saved_unlocked_channels.has(record):
			continue
		if f.gate_mode == GateMode.SHORTCUT:
			saved_unlocked_channels[record] = true
			temp_unlocked_channels.erase(record)
			_commit_reward("saved_unlocked_channels", record)
		else:
			temp_unlocked_channels[record] = true
	if explicit:
		return
	var key := current + ":" + channel
	# 圣井只记每根烛，通行资格每次进房重算，不能从旧闸记录推断已过幕。
	if current == "A2_05" and channel == "a2_lung_passage":
		return
	if channel == "a2_11_crate_drop" or (current == "A2_05" and channel.begins_with("candle_lit:")):
		if not saved_unlocked_channels.has(key):
			saved_unlocked_channels[key] = true
			_commit_reward("saved_unlocked_channels", key)
	elif channel.begins_with("perm_"):
		saved_unlocked_channels[key] = true
	elif not saved_unlocked_channels.has(key):
		temp_unlocked_channels[key] = true

func _on_membrane_learned() -> void:
	saved_unlocked_channels[MEMBRANE_TUTORIAL] = true
	_commit_reward("saved_unlocked_channels", MEMBRANE_TUTORIAL)

func _on_badge_collected(badge_id: String) -> void:
	var key := "badge:" + badge_id
	saved_unlocked_channels[key] = true
	_sync_special_health_limit(true)
	if hud != null:
		hud.has_pelican_badge = saved_unlocked_channels.has("badge:pelican")
		hud.flash_left = 0.55
	if is_instance_valid(player):
		player.sound("relic_found")
	shake_camera(2.0, 0.14)
	_commit_reward("saved_unlocked_channels", key)

func _commit_reward(field: String, key: String) -> void:
	if not save_enabled or _world_path.is_empty():
		return
	# 出生房的配重可能在首次登记出生点前就已触发。
	var ready := rooms.has(checkpoint_room)
	var err := SaveStore.commit_reward(_world_path, override_path, field, key,
		checkpoint_room if ready else current, checkpoint_spawn if ready else room.safe_spawn(""))
	if err != OK:
		push_warning("奖励仅在本局生效，下次祭坛将重试保存：" + error_string(err))

func _persist(state: Dictionary) -> bool:
	var err := SaveStore.write_save(_world_path, state, override_path)
	if err != OK:
		push_warning("祭坛存档写入失败：" + error_string(err))
	return err == OK

func _cell_lists(by_room: Dictionary) -> Dictionary:
	var cells := {}
	for id in by_room:
		if by_room[id].is_empty():
			continue
		var coords := []
		for cell: Vector2i in by_room[id]:
			coords.append([cell.x, cell.y])
		cells[id] = coords
	return cells

func _write_checkpoint(feet: Vector2, oranges: Dictionary, unlocked: Dictionary, ability: String, rocks: Dictionary, at_altar := true) -> bool:
	var abilities := {}
	for spirit in Room.SPIRITS:
		abilities[spirit] = spirit == ability or player.earned_abilities[spirit]
	minimap._sync()
	var altars := minimap._altars.keys()
	if at_altar and current not in altars:
		altars.append(current)
	return _persist({"checkpoint_room": current, "checkpoint_spawn": [feet.x, feet.y],
		"abilities": abilities, "saved_collected": oranges.keys(),
		"saved_special_oranges": saved_special_oranges.keys(),
		"saved_unlocked_channels": unlocked.keys(), "visited_cells": _cell_lists(minimap._visited),
		"broken_rocks": _cell_lists(rocks),
		"altar_rooms": altars, "crt_index": crt_index})

# 离房时仅复原未解锚的支撑。复活时所有锚从原位开始，支撑也必须完好。
func _restore_anchor_supports(room_id: String, rocks: Dictionary, kept: Dictionary = {}) -> void:
	if rocks.is_empty() or not rooms.has(room_id):
		return
	for layer in rooms[room_id].get("layerInstances", []):
		if layer.get("__identifier", "") != "Entities":
			continue
		for ent in layer.get("entityInstances", []):
			if ent.get("__identifier", "") != "CounterweightAnchor" or kept.has(ent.iid):
				continue
			var f: Dictionary = Room.Loader.fields(ent.get("fieldInstances"))
			var w := float(ent.get("width", 16))
			var h := float(ent.get("height", 21))
			var px: Array = ent.get("px", [0, 0])
			var pivot: Array = ent.get("__pivot", [0.5, 0.5])
			var cx := float(px[0]) + (0.5 - float(pivot[0])) * w
			var cy := float(px[1]) + (0.5 - float(pivot[1])) * h
			var max_travel := float(f.get("max_travel_px", 128.0))
			var c0 := int(floor((cx - w * 0.5 + 1.0) / 16.0))
			var c1 := int(floor((cx + w * 0.5 - 1.0) / 16.0))
			var r0 := int(floor((cy + h * 0.5) / 16.0))
			var r1 := int(floor((cy + h * 0.5 + max_travel + 16.0) / 16.0))
			for ry in range(r0, r1 + 1):
				for rx in range(c0, c1 + 1):
					rocks.erase(Vector2i(rx, ry))

func _altar(area: Area2D) -> void:
	var f: Dictionary = area.get_meta("fields")
	var ability := str(f.ability).to_lower()
	var oranges := collected
	var unlocked := saved_unlocked_channels.merged(temp_unlocked_channels)
	# 只过滤存档副本，现场的破岩记录与碰撞保持同步，写盘失败也不回滚现场。
	var rocks := broken_rocks.duplicate(true)
	for id in rocks:
		_restore_anchor_supports(id, rocks[id])
	if save_enabled and not _write_checkpoint(player.altar_spawn, oranges, unlocked, ability, rocks):
		player.altar_spawn = checkpoint_spawn
		return
	var newly_granted := (ability in Room.SPIRITS) and not bool(player.earned_abilities[ability])
	if ability in Room.SPIRITS:
		player.set(ability + "_unlocked", true)
	checkpoint_room = current
	checkpoint_spawn = player.altar_spawn
	saved_collected = oranges
	temp_collected.clear()
	saved_unlocked_channels = unlocked
	saved_broken_rocks = rocks
	temp_unlocked_channels.clear()
	Room.FX.play(room,&"altar_white_cleanse",area.position)
	player.sound("altar_save_chime")
	if newly_granted:
		for sp in room.by_kind.get("Spirit", []):
			var sf: Dictionary = sp.get_meta("fields", {})
			if str(sf.get("animal", "")).to_lower() == ability and not bool(sf.get("is_mirror_reveal", false)):
				sp.hide()
		var ceremony := preload("res://scripts/ability_ceremony_fx.gd").new()
		ceremony.name = "AbilityCeremonyFX"
		var ceremony_pos: Vector2 = area.ceremony_origin() if area.has_method("ceremony_origin") else area.position
		ceremony.setup(ability, ceremony_pos, player)
		room.add_child(ceremony)
		hud.flash_left = 0.55
		shake_camera(2.2, 0.16)
	area.set_meta("attuned_act",int(f.act))
	area.set_meta("seraph_active", true)
	room.sync_altar_statues(true, checkpoint_spawn)
	minimap.mark_altar(current)

func _sync_special_health_limit(refill := false) -> void:
	var bonus_hearts := int(saved_special_oranges.size() / SPECIAL_ORANGES_PER_HEART)
	if saved_unlocked_channels.has("badge:pelican") or saved_unlocked_channels.has("A2_13:pelican_badge") or saved_unlocked_channels.has("A2_13C:pelican_badge"):
		bonus_hearts += 1
	player.set_health_limit(player.BASE_HEALTH_LIMIT + bonus_hearts * 2, refill)

func _special_orange(area: Area2D) -> void:
	var f: Dictionary = area.get_meta("fields")
	var variant := Room.SpecialArt.variant_id(int(f.get("variant", 1)))
	var key := str(variant)
	if saved_special_oranges.has(key):
		return
	var old_limit: int = player.health_limit
	saved_special_oranges[key] = true
	room.mark_special_collected(area)
	_sync_special_health_limit(true)
	hud.special_count = saved_special_oranges.size()
	hud.orange_lit = true
	player.sound("relic_found")
	var gained: bool = player.health_limit > old_limit
	if gained:
		hud.flash_left = 0.55
		shake_camera(2.2, 0.14)
	else:
		hud.flash_left = 0.22
	Room.FX.play(room, &"orange_heal_sparkle", area.position)
	room.pixel_burst(room, area.position, Room.SpecialArt.glow_color(variant), -18.0)
	_commit_reward("saved_special_oranges", key)
	orange_notice.collect(variant, hud.special_count, gained, player.health_limit >= player.MAX_HEALTH_LIMIT)
	if minimap != null:
		minimap._redraw()

func _orange(area: Area2D) -> void:
	temp_collected[area.get_meta("fields").orange_id] = true
	hud.orange_lit = true
	Room.FX.play(room,&"orange_heal_sparkle",area.position)

func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _input(event: InputEvent) -> void:
	if closing or not is_instance_valid(player):
		return
	if epilogue != null:
		get_viewport().set_input_as_handled()
		return
	if (not title_screen.is_blocking_gameplay() and not get_tree().paused and not event.is_action_pressed("pause_game")
			and is_instance_valid(room) and is_instance_valid(room.abc_controller) and room.abc_controller.handle_control(event)):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
	if pause_menu != null and pause_menu.is_open():
		if pause_menu.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	if title_screen != null and title_screen.is_blocking_gameplay():
		if title_screen.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if picker != null and event.keycode == KEY_R and event.shift_pressed and (event.ctrl_pressed or event.meta_pressed):
			if picker.is_open:
				picker.close_picker()
			reset_save_and_restart()
			get_viewport().set_input_as_handled()
			return
	if picker != null and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_TAB, KEY_F1]:
		picker.toggle()
		get_viewport().set_input_as_handled()
		return
	if picker != null and picker.is_open:
		if event.is_action_pressed("pause_game"):
			picker.close_picker()
			get_viewport().set_input_as_handled()
		return
	# R 在游玩中保留为空键。越界恢复由房间检测触发，不经过玩家输入。
	if event is InputEventKey and GameKeys.matches(event, KEY_R):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and GameKeys.matches(event, KEY_Q) and event.pressed and not event.echo and not get_tree().paused:
		if camera_pan_pinned:
			reset_camera_pan()
		elif camera_pan_offset.length() > 8.0 or _pan_peeking:
			camera_pan_pinned = true
			_pan_peeking = false
			player.camera_pan_locked = false
		get_viewport().set_input_as_handled()
		return
	if minimap != null and minimap.is_open() and (event is InputEventMouse or event is InputEventGesture or (event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_EQUAL, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_0, KEY_HOME])):
		_pan_rmb_drag = false
		minimap.handle_mouse_input(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not get_tree().paused:
		_pan_rmb_drag = event.pressed
		if event.pressed:
			camera_pan_pinned = false
		return
	if event is InputEventMouseMotion and _pan_rmb_drag and not get_tree().paused:
		var z_drag: float = maxf(0.1, camera.zoom.x)
		_pan_target += event.relative * (1.15 / z_drag)
		return
	if event is InputEventKey and GameKeys.matches(event, KEY_M) and event.pressed and not event.echo and not get_tree().paused:
		minimap.toggle()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause_game"):
		if minimap.is_open():
			minimap.set_open(false)
			get_viewport().set_input_as_handled()
			return
		if pause_menu != null:
			pause_menu.toggle()
		else:
			get_tree().paused = not get_tree().paused
	elif picker != null and event.is_action_pressed("reload_room"):
		watcher.refresh(true)
	elif get_tree().paused or not is_instance_valid(room):
		return
	elif event is InputEventKey and GameKeys.matches(event, KEY_E) and room.has_node("PearlClam") and room.get_node("PearlClam").handle(event):
		get_viewport().set_input_as_handled()
	elif picker != null and event.is_action_pressed("room_jump"):
		var ids := rooms.keys()
		ids.sort()
		enter(str(ids[(ids.find(current)+1)%ids.size()]))
	elif picker != null and event.is_action_pressed("patterns"):
		patterns = not patterns
		room.grid.show_patterns(patterns)
	else:
		player.handle_action(event)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not closing and is_inside_tree():
		shutdown()

func shutdown(code := 0) -> void:
	if closing:
		return
	closing = true
	var drain_until := 0
	if telemetry != null:
		telemetry.free() # _exit_tree 写入 session_end 并关闭文件。
		telemetry = null
		drain_until = Time.get_ticks_msec() + 150
	get_tree().paused = true
	watcher.set_process(false)
	get_node("/root/AudioManager").stop_all()
	await get_tree().create_timer(0.15,true,false,true).timeout
	# 慢帧可能提前耗尽计时器。试玩退出时给音频线程留足实际回收时间。
	while Time.get_ticks_msec() < drain_until:
		await get_tree().process_frame
	get_tree().quit(code)
