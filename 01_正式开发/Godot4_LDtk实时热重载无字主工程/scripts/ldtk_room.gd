extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
signal travel(room_id: String, spawn_id: String, direction: Vector2, offset: Vector2)
signal observed(event: String, data: Dictionary)
signal channel_unlocked(channel: String)
signal badge_collected(badge_id: String)
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const Grid := preload("res://scripts/room_grid.gd")
const Act2FX := preload("res://scripts/act2_mechanism_fx.gd")
const LungControl := preload("res://scripts/lung_control_fx.gd")
const Act3LungRegistry := preload("res://scripts/act3_lung_registry.gd")
const PropFX := preload("res://scripts/room_prop_fx.gd")
const EnvironmentFX := preload("res://scripts/room_environment_fx.gd")
const SkullLanternFX := PropFX.SkullLanternFX
const HoppingBeanFX := PropFX.HoppingBeanFX
const FX := preload("res://scripts/pixel_fx.gd")
const JellyFeedback := preload("res://scripts/electric_jelly_feedback.gd")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const BiolumArt := preload("res://scripts/biolum_art.gd")
const CamPuzzle := preload("res://scripts/camera_puzzle_fx.gd")
const TogglePuzzle := preload("res://scripts/toggle_block_fx.gd")
const ShrimpDrop := preload("res://scripts/shrimp_drop_platform.gd")
const CounterweightPulley := preload("res://scripts/counterweight_pulley_fx.gd")
const Act1Eco := preload("res://scripts/act1_ecology_fx.gd")
const OctoGripFX := preload("res://scripts/octo_grip_fx.gd")
const Act4Monolith := preload("res://scripts/act4_symphony_monolith.gd")
const Instruments := preload("res://scripts/act4_multi_instrument_fx.gd")
const HeartPulse := preload("res://scripts/act4_pulse_fx.gd")
const GateMode := preload("res://scripts/gate_mode_fx.gd")
const DoorGateFX := preload("res://scripts/door_gate_fx.gd")
const LeverFX := preload("res://scripts/lever_fx.gd")
const LurkingEyeFX := preload("res://scripts/lurking_eye_fx.gd")
const PlateArt := preload("res://scripts/pressure_plate_art.gd")
const PlateGateWiringFX := preload("res://scripts/plate_gate_wiring_fx.gd")
const WeightLink := preload("res://scripts/weight_link_fx.gd")
const BrainMirror := preload("res://scripts/brain_mirror_fx.gd")
const Act5Downwind := preload("res://scripts/act5_downwind_fx.gd")
const WindGate := preload("res://scripts/wind_gate_fx.gd")
const Act5WindUrchinFX := preload("res://scripts/act5_wind_urchin_fx.gd")
const SoftCrate := preload("res://scripts/soft_crate_fx.gd")
const SwitchLink := preload("res://scripts/switch_link_fx.gd")
const PropGlow := preload("res://scripts/prop_glow_fx.gd")
const AnglerLureNode := preload("res://scripts/angler_lure_fx.gd")
const DesignNoteMarker := preload("res://scripts/design_note_marker.gd")
const GateAwareGhost := preload("res://scripts/gate_aware_ghost.gd")
const KeyChestFX := preload("res://scripts/key_chest_fx.gd")
const GlassWallFX := preload("res://scripts/glass_wall_fx.gd")
const GlowSwarmFX := preload("res://scripts/glow_swarm_fx.gd")
const PelicanBossFX := preload("res://scripts/pelican_boss_fx.gd")
const DarkOccluderFX := preload("res://scripts/dark_occluder_fx.gd")
const PreviewOverlayFX := preload("res://scripts/preview_overlay_fx.gd")
const Aero := preload("res://scripts/frutiger_aero_fx.gd")
const CavernDecor := preload("res://scripts/cavern_decor.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const WaterFX := preload("res://scripts/interactive_water.gd")
const Ghost := preload("res://scripts/whale_ghost.gd")
const EYE := preload("res://assets/environment/parallax/act5_brain/abyss_eye.tscn")
const PROPS := preload("res://assets/environment/props/props_sheet.png")
const ALTAR_STATUES := preload("res://assets/environment/props/altar_statues_sheet.png")
const ACT5_CANDLE := preload("res://assets/environment/act5_temple/act5_mirror_candle.png")
const DOOR_DIRECTIONS := {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}
const SHAFT_ENTRY_GRACE := 0.18
const PROP_KIND := {"Crate":"bone_crate",
	"Salt":"salt","Orange":"orange","Altar":"altar_white","Spike":"fishbone",
	"LoosePlug":"spring_plug","HeavyAnchor":"rust_anchor","CounterweightAnchor":"rust_anchor","PurpleCandle":"candle","HoldoutGate":"altar_blood"}
const SPIRITS := {
	"shrimp":preload("res://assets/npc/spirits_and_skeletons/shrimp_spirit.tres"),
	"puffer":preload("res://assets/npc/spirits_and_skeletons/puffer_spirit.tres"),
	"octopus":preload("res://assets/npc/spirits_and_skeletons/octopus_spirit.tres")
}
# Tiled 压力板在运行时使用 Plate。颜色 alpha 是每种机关的峰值亮度。
const GLOW_COLORS := {
	"Altar": Color(0.74, 0.98, 0.96, 0.14),
	"Orange": Color(1.0, 0.44, 0.18, 0.26),
	"PurpleCandle": Color(0.62, 0.34, 0.86, 0.26),
	"Plate": Color(1.0, 0.63, 0.18, 0.23),
	"Salt": Color(1.0, 0.91, 0.74, 0.16),
	"HeavyAnchor": Color(0.98, 0.76, 0.56, 0.16),
	"CounterweightAnchor": Color(0.98, 0.76, 0.56, 0.16),
}
const CANDLE_RADIUS_TILES := 1.6
const UNLIT_CANDLE_SCALE := 0.48
const LIT_CANDLE := Color(0.78, 0.48, 1.0, 0.50)
const DARK_AMBIENT := Color(0.018, 0.024, 0.038)
const FLASH_AMBIENT := Color(0.84, 0.91, 0.96)
const FLASH_SECONDS := 0.60
const FLASH_PEAK_ENERGY := 2.65
const ACTIVE_PLATE := Color(0.40, 0.98, 0.77, 0.42)

var precise_wall_texture: Texture2D
var counterweight_rig: CounterweightPulley
var brain_mirror: BrainMirror
var visibility_mask: ColorRect
var dark_canvas: CanvasModulate
var dark_occluders: DarkOccluderFX = null
var shrimp_flash_light: PointLight2D = null
var cavern_decor: CavernDecor = null
var aero_fx: Aero

var atmosphere: Atmosphere = null
var water_fx: WaterFX = null
var flash_left := 0.0
var glow_texture: ImageTexture
var additive: CanvasItemMaterial
var grid: Grid
var backdrop: Node2D
var level: Dictionary
var settings: Dictionary
var player
var entities := {}
var by_kind := {}
var abc_controller: Node2D
var spawns := {}
var channels := {}
var instruments: Instruments
var salt_activation_times := {}
var timed_plate_targets := {}
var gate_links: Array[SwitchLink] = []
var prop_defs: Dictionary
var _spike_ink: CanvasItemMaterial
var ghost: Ghost
var elapsed := 0.0
var exiting := false
var _orange_prompt: Sprite2D
var _orange_prompt_tex: ImageTexture
var _orange_prompt_code := 0
var entry_shaft: Area2D
var arrival_velocity_x := 0.0
var revealed := false
var collected: Dictionary
var special_collected := {}
var toggle_phases := {}
var active_keys: Array = []
var badges_owned := {}
var boss_camera_rect := Rect2()

var act2_phase_values := {}
var act2_phase_key_down := false

func update_act2_phases() -> void:
	for block in by_kind.get("Act2PhaseBlock", []):
		var f: Dictionary = block.get_meta("fields")
		var active: bool = act2_channels_on(str(f.channel)) == (f.phase == "1")
		block.visible = active
		block.set_deferred("collision_layer", 1 if active else 0)
	for lever in by_kind.get("Act2PhaseLever", []):
		var arm: Line2D = lever.get_node("Arm")
		var channel: String = lever.get_meta("fields").channel
		arm.set_point_position(1, Vector2(5 if act2_phase_values.get(channel, false) else -5, -6))

func act2_channels_on(channel: String) -> bool:
	for key in channel.split("+", false):
		if not act2_phase_values.get(key, false):
			return false
	return true

func step_act2_controls(hull: Rect2) -> void:
	var changed := false
	for trigger in by_kind.get("Act2Control", []):
		var info: Dictionary = trigger.get_meta("fields")
		if info.phase == "shot":
			if info.get("interact_nearby", false) and GameKeys.held(KEY_E) and trigger.position.distance_to(hull.get_center()) <= 24.0:
				if not act2_channels_on(info.channel):
					act2_phase_values[info.channel] = true
					changed = true
			continue
		var size: Vector2 = trigger.get_meta("size")
		var bounds := Rect2(trigger.position - size * 0.5,size).grow(2)
		var active := false
		if info.phase == "person_latch":
			active = hull.intersects(bounds) or act2_channels_on(info.channel)
		else:
			for crate in by_kind.get("Crate", []):
				var crate_size: Vector2 = crate.get_meta("size")
				if Rect2(crate.position - crate_size * 0.5,crate_size).intersects(bounds):
					active = true
					break
		var plate_art := trigger.get_node_or_null("MechanismArt") as Polygon2D
		if plate_art != null:
			plate_art.color = Color("#dce8a1") if active else Act2FX.PHASE_COLORS.get(info.channel,Color("#c39b70"))
		if active != act2_phase_values.get(info.channel, false):
			act2_phase_values[info.channel] = active
			changed = true
	if changed:
		update_act2_phases()

func step_act2_phases() -> void:
	if not by_kind.has("Act2PhaseLever"):
		return
	var pressed := GameKeys.held(KEY_E)
	if pressed and not act2_phase_key_down and player.is_on_floor():
		var center: Vector2 = player.body_rect().get_center()
		var closest: Node2D = null
		var distance := 20.0
		for lever in by_kind.Act2PhaseLever:
			var gap: float = lever.position.distance_to(center)
			if gap < distance:
				closest = lever
				distance = gap
		if closest != null:
			var channel: String = closest.get_meta("fields").channel
			act2_phase_values[channel] = not act2_phase_values.get(channel, false)
			update_act2_phases()
	act2_phase_key_down = pressed

func clear_contents() -> void:
	instruments = null
	abc_controller = null
	act2_phase_values.clear()
	act2_phase_key_down = false
	entry_shaft = null
	arrival_velocity_x = 0.0
	boss_camera_rect = Rect2()
	_orange_prompt = null
	for child in get_children():
		child.free()
	brain_mirror = null
	grid = null
	dark_canvas = null
	dark_occluders = null
	shrimp_flash_light = null
	cavern_decor = null
	aero_fx = null
	atmosphere = null
	water_fx = null
	flash_left = 0.0
	glow_texture = null
	additive = null
	player = null
	backdrop = null
	ghost = null
	entities.clear()
	active_keys.clear()
	badges_owned.clear()
	by_kind.clear()
	spawns.clear()
	channels.clear()
	toggle_phases.clear()
	salt_activation_times.clear()
	timed_plate_targets.clear()
	gate_links.clear()
	elapsed = 0.0
	exiting = false
	revealed = false

func is_aero() -> bool:
	return settings.get("visual_theme", "") == Aero.THEME

func build(data: Dictionary, hero, oranges: Dictionary, specials: Dictionary = {}, broken_cells: Dictionary = {}) -> void:
	level = data
	settings = Loader.room_settings(data.fieldInstances)
	if settings.dark_room and not is_aero():
		dark_canvas = CanvasModulate.new()
		dark_canvas.color = DARK_AMBIENT
		add_child(dark_canvas)
	player = hero
	player.dry_horizontal_wind = settings.get("dry_horizontal_wind", false)
	collected = oranges
	special_collected = specials
	prop_defs = JSON.parse_string(FileAccess.get_file_as_string("res://assets/environment/props/props_sheet.json")).sprites
	var room_size := Vector2(float(data.pxWid), float(data.pxHei))
	var oasis := int(settings.act) == 4 and bool(settings.get("oasis", false))
	if is_aero():
		aero_fx = Aero.new()
		aero_fx.setup(room_size, settings.aero_tier, str(data.identifier))
		add_child(aero_fx)
	else:
		backdrop = EnvironmentFX.add_backdrop(self, int(settings.act), room_size)
	grid = Grid.new()
	grid.custom_wall_sheet_path = str(settings.get("custom_wall_sheet", ""))
	grid.aero_tier = settings.aero_tier if is_aero() else 0
	grid.broken_cells = broken_cells
	add_child(grid)
	for layer in data.layerInstances:
		if layer.__identifier in ["Terrain","Fluids","FakeWall","Midground","Trim"]:
			if settings.get("precise_geometry_art", false):
				layer = layer.duplicate()
				layer["visual_only"] = true
			grid.configure(layer)
		elif layer.__identifier == "Entities":
			var offset := Vector2(layer.get("__pxTotalOffsetX",0),layer.get("__pxTotalOffsetY",0))
			for ent in layer.entityInstances:
				make_entity(ent,offset)

	add_child(OctoGripFX.new())
	for kind in Instruments.KINDS:
		if by_kind.has(kind):
			instruments = Instruments.new()
			add_child(instruments)
			break
	# 实体已完成解析，沿用心压着色器的核心区判据，外环统一冷色鲸骨砖。
	var is_heart_core := false
	if int(settings.act) == 4:
		is_heart_core = bool(settings.get("heart_core", false)) or by_kind.has("Act4PumpPad") \
			or by_kind.get("Act4Pulse", []).any(func(p): return p.get_meta("fields").get("score", "") == "boss")
		_mount_heart_music(oasis)
	var palette := (4 if is_heart_core else 3) if int(settings.act) == 4 else int(settings.act)
	for anchor in by_kind.get("HeavyAnchor", []) + by_kind.get("LoosePlug", []):
		var hint := preload("res://scripts/act4_anchor_fx.gd").new()
		hint.anchor = anchor
		add_child(hint)
	for control in by_kind.get("ToggleSwitch", []):
		if control is LungControl:
			control.bind_controls(self)
	for gate in by_kind.get("Act3SlowGate", []):
		if gate.fields.get("crate_plates", false):
			for plate in by_kind.get("Plate", []):
				if plate.get_meta("fields").channel in gate.required and not plate.has_meta("crate_only"):
					plate.set_meta("crate_only", true)
					var mark := PropFX.SignalMark.new("crate")
					mark.position.y = roundf(plate.get_meta("size").y * 0.5) - 5.0
					plate.add_child(mark)

	if data.identifier == "A3_07":
		preload("res://scripts/rib_balance_wiring.gd").install(self)

	if settings.has("abc_zone"):
		abc_controller = preload("res://scripts/lung_abc.gd").new()
		add_child(abc_controller)
		abc_controller.setup(self, player, settings.abc_zone)
	if by_kind.get("PurpleCandle", []).any(func(candle): return str(candle.get_meta("fields").get("sync_key", "")).begins_with("lung_song_")):
		var song := preload("res://scripts/act3_song_progress.gd").new()
		song.name = "LungSongProgress"
		add_child(song)
		song.setup(self)

	if BrainMirror.enabled(settings, by_kind.get("ToggleSwitch", [])):
		brain_mirror = BrainMirror.new()
		add_child(brain_mirror)
		brain_mirror.setup(self, player)
	sync_altar_statues()

	if by_kind.get("ToggleBlock", []).any(func(block): return str(block.get_meta("fields").get("channel", "")) == "wind_gate"):
		var gate := WindGate.new()
		add_child(gate)
		gate.setup(self, player)

	for ctrl in by_kind.get("Act5WindUrchin", []):
		ctrl.configure(self, ctrl.get_meta("fields"))

	if by_kind.has("ToggleBlock") and by_kind.get("EchoMimic", []).any(func(m): return m.shy):
		grid.reveal_sight_grates(by_kind.ToggleBlock)

	# 计时压板全部登记后再选择门贴图，和碰撞判定共用同一条规则。
	for gate: StaticBody2D in by_kind.get("Gate", []):
		var gate_fields: Dictionary = gate.get_meta("fields")
		var mode: String = gate_fields.get("gate_mode", GateMode.AUTO)
		var vis := DoorGateFX.GateSlideVisual.new()
		vis.name = "GateVis_" + str(gate.get_meta("iid"))
		var art: Node2D
		if is_aero() and mode == GateMode.AUTO:
			var glass := Aero.GlassGate.new()
			glass.name = "Art"
			glass.extent = gate.get_meta("size")
			glass.z_index = 2
			art = glass
		else:
			var b_art := DoorGateFX.BoneGateFX.new()
			b_art.name = "Art"
			b_art.signal_color = Color(gate_fields.get("signal_color", "#00000000"))
			b_art.configure(gate.get_meta("size"), _momentary_gate(gate), str(gate_fields.get("requires_badge", "")), mode)
			for pocket in by_kind.get("DarkPocket", []):
				if pocket.room_rect().has_point(gate.position):
					b_art.bind_pocket(pocket)
			art = b_art
		if gate_fields.get("open_on_puffer_entry", false):
			var enamel := CanvasItemMaterial.new()
			enamel.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			art.material = enamel
			for lever in by_kind.get("ToggleSwitch", []):
				if lever.channel == gate_fields.channel:
					lever.material = enamel
			if is_instance_valid(player) and player.puffer_unlocked:
				disable(gate)
		add_child(vis)
		vis.setup(gate, art, gate.get_meta("size"))
		gate.set_meta("slide_visual", vis)
		var required := int(gate.get_meta("fields").requires_plates)
		if required > 0:
			var inputs := _gate_plates(gate)
			if not inputs.is_empty():
				if mode != GateMode.AUTO:
					for plate in inputs:
						plate.set_meta("gate_controls_hold", true)
				var wiring := PlateGateWiringFX.new()
				add_child(wiring)
				gate.set_meta("locks_open", not _momentary_gate(gate))
				wiring.setup(gate, inputs, required, grid.solids, by_kind.get("DarkPocket", []), mirror_y_px())
				gate.set_meta("plate_wiring", wiring)
		if gate.visible and not _momentary_gate(gate) and str(gate.get_meta("fields").get("requires_badge", "")).is_empty():
			var p_parent: Node = player.get_parent().get_parent() if is_instance_valid(player) and player.get_parent() != null else null
			var ent_id := str(p_parent.get("entry")) if p_parent != null and p_parent.get("entry") != null else ""
			if not ent_id.is_empty() and spawns.has(ent_id) and absf(gate.position.x - spawns[ent_id].x) <= 40.0 and absf(gate.position.y - spawns[ent_id].y) <= 40.0:
				vis.open_t = 1.0
				vis._apply_anim()
	for plate in by_kind.get("Plate", []):
		var fields: Dictionary = plate.get_meta("fields")
		if not fields.get("show_link", false):
			continue
		for gate in by_kind.get("Gate", []):
			if _plate_target(fields) in ["gate:" + str(gate.get_meta("iid")), "channel:" + str(gate.get_meta("fields").channel)]:
				var link := WeightLink.new()
				link.name = "WeightLink"
				plate.add_child(link)
				link.setup(plate, gate, _momentary_gate(gate))
				break

	for plate in by_kind.get("Plate", []):
		if plate.get_meta("fields").get("accepts_echo", false):
			var strip := preload("res://scripts/echo_plate_strip.gd").new()
			strip.setup(plate)
			plate.add_child(strip)
		for pocket in by_kind.get("DarkPocket", []):
			if pocket.room_rect().has_point(plate.position):
				plate.set_meta("dark_pocket", pocket)
				# 暗龛接管透明度，防止子节点的常规呼吸动画在同帧覆写。
				plate.get_node("Glow").set_process(false)
				_update_pocket_plate(plate, 0.0)
				break

	if settings.get("precise_geometry_art", false):
		grid.visible = false
	# Grid preallocates both layers, including when a room omits an empty layer.
	for tiles in [grid.terrain, grid.fluids]:
		if tiles.get_parent() == null:
			grid.add_child(tiles)
	if is_aero():
		grid.apply_aero_palette()
	else:
		var act5_realm := str(settings.get("act5_realm", ""))
		if int(settings.act) == 5 and (mirror_y_px() > 0.0 or act5_realm in ["upper", "lower"]):
			EnvironmentFX.add_temple_backdrop(self, backdrop, room_size, mirror_y_px(), level.identifier, act5_realm)
		grid.apply_act_cavern_palette(palette, by_kind.has("DarkPocket"), mirror_y_px(), act5_realm)
		if settings.visual_theme == "pearl_inlay":
			grid.apply_pearl_inlay()
	if level.identifier == "A3_02":
		grid.apply_mirror_grid(room_size)
	elif level.identifier == "A5_23" and mirror_y_px() > 0.0:
		preload("res://scripts/act5_hourglass_sand_fx.gd").mount(self, grid, player, mirror_y_px())
	elif data.has("scenery"):
		preload("res://scripts/gastric_scenery.gd").mount(grid, data, player)
		if settings.visual_theme == "pearl_inlay":
			# 保留壁画的两色嵌石，避免附近灯光过曝，果实和角色仍接受动态光。
			for layer in grid.get_children():
				if layer is TileMapLayer and layer.z_index == 1 and not layer.collision_enabled:
					var stone := CanvasItemMaterial.new()
					stone.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
					layer.material = stone
	if not grid.water_pools.is_empty():
		# 交互水体接管格子底色，子节点风迹保持独立亮度。
		grid.fluids.self_modulate.a = 0.0
		water_fx = WaterFX.new()
		water_fx.setup(grid.water_pools, player, Aero.WATER if is_aero() else {})
		add_child(water_fx)
	if not is_aero():
		cavern_decor = CavernDecor.new()
		cavern_decor.setup(grid, player, palette, room_size, self)
		add_child(cavern_decor)
		if settings.get("precise_geometry_art", false):
			cavern_decor.visible = false
		atmosphere = Atmosphere.new()
		atmosphere.setup(self, player, palette, bool(settings.dark_room), room_size)
	if by_kind.has("CounterweightAnchor") or by_kind.has("CounterweightTray"):
		counterweight_rig = CounterweightPulley.new()
		counterweight_rig.name = "CounterweightPulleyRig"
		add_child(counterweight_rig)
		counterweight_rig.setup(by_kind.get("CounterweightAnchor", []), by_kind.get("CounterweightTray", []), player, float(data.pxHei))
		for box in by_kind.get("Crate", []):
			counterweight_rig.add_actor(box)
		for salt in by_kind.get("Salt", []):
			counterweight_rig.add_actor(salt)
	if atmosphere != null:
		dark_occluders = DarkOccluderFX.new()
		dark_occluders.setup(grid)
		add_child(dark_occluders)
	if dark_canvas != null and not is_aero():
		shrimp_flash_light = EnvironmentFX.add_shrimp_flash(self)
	visibility_mask = null
	var sight_radius := float(settings.get("sight_radius_tiles", 0.0))
	if dark_canvas != null and sight_radius > 0.0:
		visibility_mask = EnvironmentFX.add_visibility_mask(self, room_size, sight_radius * player.tile, player.body_rect().get_center())
		dark_canvas.color = Color.WHITE
		for candle in by_kind.get("PurpleCandle", []):
			if candle.get_meta("lit", false):
				visibility_mask.visible = false

	if settings.get("exit_beacon", false) == true:
		for door in by_kind.get("ExitDoor", []):
			EnvironmentFX.add_exit_beacon(self, door.position)

	if atmosphere != null:
		add_child(atmosphere)
	update_act2_phases()
	if data.has("identifier"):
		PreviewOverlayFX.attach(self, str(data.identifier))

func _mount_heart_music(oasis: bool) -> void:
	var extent := Vector2(level.pxWid, level.pxHei)
	add_child(preload("res://scripts/act4_snow_encore_fx.gd").new())
	if oasis:
		EnvironmentFX.add_oasis_backdrop(self, backdrop, extent)
	else:
		var arteries := preload("res://scripts/act4_artery_fx.gd").new()
		arteries.name = "Act4ArteryFX"
		add_child(arteries)
		if not arteries.heart_core:
			EnvironmentFX.add_music_backdrop(self, backdrop, extent)
	for altar in by_kind.get("Altar", []):
		if altar.get_meta("fields").get("ability") == "octopus":
			EnvironmentFX.add_pipe_whisper(self, altar)
			break
	preload("res://scripts/act4_keys.gd").mount(self)
	for mechanism in by_kind.get("Act2Platform", []) + by_kind.get("ToggleBlock", []):
		var tuning: Dictionary = mechanism.get_meta("fields")
		if tuning.has("lift_height") or tuning.has("beat_seconds"):
			var pipes := preload("res://scripts/act4_organ_fx.gd").new()
			pipes.source = mechanism
			pipes.lift = tuning.has("lift_height")
			add_child(pipes)
	const Duet := preload("res://scripts/act4_bean_duet.gd")
	for gate in by_kind.get("Gate", []):
		if gate.get_meta("fields").get("channel") == Duet.CHANNEL:
			var duet := Duet.new()
			duet.name = "BeanDuet"
			add_child(duet)
			break
	var seats: Array[Vector2] = []
	for prop in by_kind.get("DecorProp", []):
		if prop.get_meta("fields").sprite == "heart_choir":
			seats.append(prop.position)
	if not seats.is_empty():
		var choir := preload("res://scripts/act4_choir.gd").new()
		choir.name = "HeartChoir"
		choir.seats = seats
		add_child(choir)

static func spike_hitbox(size: Vector2, direction: String) -> Dictionary:
	var facing := direction.to_lower()
	if facing in ["left", "right"]:
		var w := minf(size.x, maxf(6.0, size.x * 0.45))
		var h := maxf(6.0, size.y - 6.0)
		var x := (size.x - w) * 0.5
		return {"size": Vector2(w, h), "offset": Vector2(-x if facing == "right" else x, 0.0)}
	var w := maxf(6.0, size.x - 6.0)
	var h := minf(size.y, maxf(6.0, size.y * 0.45))
	var y := (size.y - h) * 0.5
	return {"size": Vector2(w, h), "offset": Vector2(0.0, -y if facing == "down" else y)}

func make_entity(e: Dictionary, offset: Vector2) -> void:
	var kind := str(e.__identifier)
	var f := Loader.fields(e.fieldInstances)
	var size := Vector2(e.get("width",16), e.get("height",16))
	var pivot: Array = e.get("__pivot",[0,0])
	var pos := Vector2(e.px[0],e.px[1]) + offset + (Vector2(0.5,0.5)-Vector2(pivot[0],pivot[1]))*size
	var node: Node2D
	match kind:
		"Spawn":
			node = Marker2D.new()
			pos = Vector2(e.px[0],e.px[1]) + offset
			spawns[str(f.spawn_id)] = pos
		"Act5Downwind":
			if int(settings.act) != 5:
				return
			node = Act5Downwind.new()
		"Act2Solid":
			node = StaticBody2D.new()
			node.set_meta("surface", f.surface)
			node.add_to_group("safe_floor")
		"Crate","Salt":
			node = CharacterBody2D.new()
			node.add_to_group("bone_box")
		"Act2Control":
			node = StaticBody2D.new() if f.phase == "shot" else Node2D.new()
		"Gate","HeavyAnchor","MirrorBridge","LoosePlug","Act2PhaseBlock":
			node = StaticBody2D.new()
			if kind == "LoosePlug":
				node.add_to_group("loose_plug")
				node.set_meta("surface", "soft_rough")
			if kind == "HeavyAnchor":
				node.add_to_group("heavy_hatch")
				node.z_index = 2
			if kind == "MirrorBridge":
				size.x = maxi(1,int(f.width_tiles))*16
				pos.x += (0.5-float(pivot[0]))*(size.x-float(e.get("width",16)))
				size.y = minf(5,size.y)
		"Act2Platform":
			node = AnimatableBody2D.new()
			node.sync_to_physics = false
		"ShrimpDropPlatform":
			node = ShrimpDrop.new()
		"CounterweightAnchor":
			node = CounterweightPulley.AnchorNode.new()
		"CounterweightTray":
			node = CounterweightPulley.TrayNode.new()
		"AcidRaft":
			node = AnimatableBody2D.new()
			size.x = maxf(32,size.x)
			size.y = minf(6,size.y)
		"LurkingEye":
			node = LurkingEyeFX.new()
			pos = pos.round()
		"AbyssalEye":
			node = EYE.instantiate()
		"DecorProp":
			node = PropFX.make_decor(f, pos, size, int(settings.act), additive_material)
		"AeroBubble":
			var bubble := Aero.AeroBubbleNode.new()
			bubble.configure(size, float(f.get("respawn_seconds", 2.2)), float(f.get("bounce_boost", 1.22)))
			node = bubble
		"AnglerLure":
			node = AnglerLureNode.new()
		"GazeEye":
			var eye_node := CamPuzzle.GazeEyeNode.new()
			eye_node.configure(str(f.get("channel", "")), float(f.get("gaze_seconds", 0.50)))
			if is_aero():
				var glass_eye := Aero.GlassEye.new()
				glass_eye.eye = eye_node
				eye_node.use_alternate_art(glass_eye)
			elif int(settings.act) == 1 and eye_node.channel.is_empty():
				eye_node.use_whale_eye()
			eye_node.gaze_activated.connect(_on_gaze_activated.bind(eye_node))
			node = eye_node
		"ShyGate":
			var sgate := CamPuzzle.ShyGateNode.new()
			sgate.configure(size)
			node = sgate
		"EchoMimic":
			# 替身自带以脚底为原点的碰撞体。
			pos.y += size.y * 0.5
			var mimic := CamPuzzle.EchoMimicNode.new()
			mimic.configure(player, self, bool(f.get("invert_x", false)), bool(f.get("shy", false)), bool(f.get("shy_occlusion", false)))
			if is_aero() and mimic.shy_occlusion:
				aero_fx.add_echo_window(pos + Vector2(0, -11), Vector2(56, 33))
			node = mimic
		"ToggleSwitch":
			var mode := str(f.get("lever_mode", ""))
			var sw: TogglePuzzle.ToggleSwitchNode
			if mode == "mirror_flip":
				sw = BrainMirror.FlipLever.new()
			elif f.has("switch_mode") or f.get("dock_control",false):
				sw = LungControl.new()
			elif mode == "ceiling_plate":
				sw = TogglePuzzle.CeilingPlate.new()
			elif mode.is_empty():
				sw = TogglePuzzle.ToggleSwitchNode.new()
			else:
				sw = LeverFX.Lever.new()
				(sw as LeverFX.Lever).latching = mode == "unlock"
			var sw_ch := str(f.get("channel", "default"))
			if sw_ch == "":
				sw_ch = "default"
			var sw_ph := int(toggle_phases.get(sw_ch, 0))
			sw.jelly_sensor = mode.is_empty() and bool(f.get("jelly_sensor", false))
			sw.shot_only = mode.is_empty() and not sw.jelly_sensor and bool(f.get("shot_only", false))
			sw.configure(sw_ch, sw_ph)
			if sw.shot_only:
				sw.toggled.connect(_on_shot_only_switch)
			elif mode == "unlock":
				sw.toggled.connect(_on_return_lever)
			elif mode != "mirror_flip":
				sw.toggled.connect(_on_toggle_switch)
			node = sw
		"ToggleBlock":
			var tb := TogglePuzzle.ToggleBlockNode.new()
			if is_aero():
				tb.paint_override = Aero.draw_phase_block
			var tb_ch := str(f.get("channel", "default"))
			if tb_ch == "":
				tb_ch = "default"
			var tb_ph := int(toggle_phases.get(tb_ch, 0))
			tb.configure(tb_ch, int(f.get("phase", 0)), size, tb_ph)
			node = tb
		"RollingUrchin":
			var ur := Act1Eco.RollingUrchinNode.new()
			ur.configure(float(f.get("speed", 42.0)), float(f.get("dir", 1.0)), bool(f.get("fall_off_ledge", true)))
			node = ur
		"Act5WindUrchin":
			node = Act5WindUrchinFX.Act5WindUrchinController.new()
		"DarkPocket":
			var dp := Act1Eco.DarkPocketNode.new()
			dp.position = pos
			dp.configure(size, bool(f.get("rehide", true)), str(f.get("open_side", "")))
			dp.reveal_strength = float(f.get("reveal_strength", 1.0))
			node = dp
		"Sunbeam":
			var sb := Act1Eco.SunbeamNode.new()
			sb.configure(size.x, size.y, float(f.get("skew_x", 64.0)))
			node = sb
		"DesignNote":
			var dn := DesignNoteMarker.new()
			dn.configure(size)
			node = dn
		"KeyChest":
			var kc := KeyChestFX.KeyChestNode.new()
			kc.configure(str(f.get("channel", "key_1")), KeyChestFX.chest_texture(false), KeyChestFX.chest_texture(true))
			node = kc
		"KeyDoor":
			var kd := KeyChestFX.KeyDoorNode.new()
			var texture := KeyChestFX.door_texture(is_aero())
			kd.configure(str(f.get("channel", "key_1")), size, texture, KeyChestFX.padlock_texture())
			node = kd
		"GlassWall":
			var gw := GlassWallFX.new()
			gw.configure(size, str(f.get("tint", "#8be8ff")))
			node = gw
		"GlowSwarm":
			var gs := GlowSwarmFX.new()
			gs.configure(size, f)
			node = gs
		"PelicanBoss":
			var pb := PelicanBossFX.new()
			pb.configure(pos, size, f, player, self, badges_owned.has("pelican"))
			pb.badge_collected.connect(_on_pelican_badge_collected)
			boss_camera_rect = Rect2(pos - size * 0.5, size)
			pb.set_meta("room_space", true)
			node = pb
		"Act4Monolith":
			node = Act4Monolith.new()
		"Act4ChordNode", "Act4EchoRelay", "Act4OrganValve":
			node = Instruments.Device.new()
		"Act4PumpPad":
			node = preload("res://scripts/act4_pump_pad.gd").new()
		"Act4PulseBell":
			node = preload("res://scripts/act4_pulse_bell.gd").new()
		"Act4Pulse":
			node = HeartPulse.new()
		"Act3FogBreath", "Act3PufferShrine", "Act3LungFan", "Act3WindJelly", "Act3SlowGate", "Act3Seesaw", "Act3MirrorV14", "Act3JellyBoss":
			node = Act3LungRegistry.spawn(kind, self, player, pos, size, f)
		_:
			node = Area2D.new()
	node.name = kind + "_" + str(e.iid)
	node.position = Vector2.ZERO if node.get_meta("room_space", false) else pos
	node.set_meta("origin",pos)
	node.set_meta("kind",kind)
	node.set_meta("iid",e.iid)
	node.set_meta("fields",f)
	if settings.visual_theme == "pearl_inlay" and kind in ["Orange", "SpecialOrange"]:
		node.z_index = 2
	if kind == "Orange" and f.get("visible_through_wall", false):
		node.z_index = 3
	if kind == "PurpleCandle" and f.get("channel") == "lung_song_gallery" and str(level.identifier) == "A3_09" and not by_kind.get("PurpleCandle", []).any(func(candle): return candle.has_node("SongGallery")):
		var tablet := PropFX.Act3MuralFX.SongGallery.new()
		tablet.name = "SongGallery"
		tablet.position = Vector2(256, 108) - pos
		node.add_child(tablet)
	node.set_meta("size",size)
	entities[e.iid] = node
	if not by_kind.has(kind):
		by_kind[kind] = []
	by_kind[kind].append(node)
	if node is CollisionObject2D and kind not in ["RollingUrchin", "KeyDoor", "EchoMimic", "ShrimpDropPlatform", "CounterweightAnchor", "CounterweightTray"]:
		var col_size := size
		var col_offset := Vector2.ZERO
		if kind in ["Crate", "Salt"]:
			col_size = _box_bounds(node).size
		elif kind == "Spike":
			var hitbox := spike_hitbox(size, str(f.direction))
			col_size = hitbox.size
			col_offset = hitbox.offset
		var upward_pass := kind == "ToggleBlock" and bool(f.get("one_way", false))
		Grid.collision(node, col_size, col_offset, upward_pass or kind in ["MirrorBridge", "AcidRaft"])
		if kind == "Spike":
			node.get_child(0).name = "Hitbox"
		if node is Area2D:
			node.collision_layer = 32
			node.collision_mask = 17
		elif kind == "ToggleBlock":
			node.collision_layer = 1 if (node as TogglePuzzle.ToggleBlockNode).is_solid else 0
			node.collision_mask = 0
		else:
			node.collision_layer = 1
			node.collision_mask = 17
	if kind == "Act2Solid":
		grid.solids.append(Rect2(pos - size * 0.5, size))
		if precise_wall_texture == null and settings.get("textured_solid_art", settings.get("precise_geometry_art", false)):
			precise_wall_texture = Act2FX.wall_texture()
	elif kind == "Act2AcidPool":
		node.add_to_group("acid")
		var acid_rect := Rect2(pos - size * 0.5, size)
		grid.acid_bounds.append(acid_rect)
		grid.water_pools.append({"rect":acid_rect, "kind":2})
	Act2FX.attach(node, kind, f, size, pos, e.iid, precise_wall_texture if settings.get("textured_solid_art", settings.get("precise_geometry_art", false)) else null)
	add_child(node)
	if kind == "Act5Downwind":
		(node as Act5Downwind).configure(size)
	if kind == "ShrimpDropPlatform":
		(node as ShrimpDrop).configure(size, float(f.drop_px))
	if kind == "CounterweightAnchor":
		(node as CounterweightPulley.AnchorNode).configure(str(f.channel), size, float(f.get("max_travel_px", 128.0)), float(f.get("pulley_y", 0.0)))
	if kind == "CounterweightTray":
		(node as CounterweightPulley.TrayNode).configure(str(f.channel), size, bool(f.get("guard_rails", true)), int(f.get("required_weight", 0)))
	if PROP_KIND.has(kind):
		var art_id := str(PROP_KIND[kind])
		# 标记了 skull_candle 的烛台改用「颅顶插烛的骷髅」造型（第三幕 A3_04）。
		if art_id == "candle" and bool(f.get("skull_candle", false)):
			art_id = "skull_candle"
		elif art_id == "candle" and ("candle_sync:" + str(f.get("sync_key", ""))) in preload("res://scripts/act3_song_progress.gd").KEYS:
			art_id = "whale_candle"
		elif art_id == "candle" and int(settings.get("act", 0)) == 5:
			art_id = "act5_candle"
		prop(node,art_id,str(f.get("direction","")).to_lower() if kind == "Spike" else "",size)
	if kind == "Crate" and f.get("surface", "hard_rough") != "hard_rough":
		SoftCrate.new().bind_box(node, size, f.surface)
	if GLOW_COLORS.has(kind):
		attach_glow(node, kind, size)
	match kind:
		"Gate":
			node.set_meta("surface","hard_rough")
		"HeavyAnchor":
			node.set_meta("surface", "hard_rough")
		"Crate":
			node.set_meta("surface", f.get("surface", "hard_rough"))
			const Keepsakes := preload("res://scripts/keepsake_art.gd")
			if Keepsakes.marked_box(f):
				node.add_child(Keepsakes.heart())
			var req_ch := str(f.get("requires_channel", ""))
			if not req_ch.is_empty():
				node.set_meta("requires_channel", req_ch)
				disable(node)
				node.collision_mask = 0
		"Orange":
			node.add_to_group("orange")
			if f.get("hide_until_discovered",false):
				node.hide()
				node.set_meta("discovered",false)
			if collected.has(f.orange_id):
				node.set_meta("song_collected", true)
				disable(node)
		"SpecialOrange":
			var variant := SpecialArt.variant_id(int(f.get("variant", 1)))
			var art := Sprite2D.new()
			art.name = "Art"
			art.texture = SpecialArt.texture_for(variant)
			art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.add_child(art)
			attach_glow(node, "SpecialOrange", size, SpecialArt.glow_color(variant))
			node.add_to_group("special_orange")
			node.set_meta("variant", variant)
			var key := str(variant)
			if special_collected.has(key) or special_collected.has(str(f.get("orange_id", ""))):
				mark_special_collected(node)
			if f.get("orange_id") == "A4_clam_recital":
				var clam := preload("res://scripts/act4_clam.gd").new()
				clam.name = "PearlClam"
				clam.bind_fruit(node)
				add_child(clam)
		"ElectricJelly":
			var art := Sprite2D.new()
			art.name = "Art"
			art.texture = BiolumArt.jelly_texture(0)
			art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var jelly_mat := CanvasItemMaterial.new()
			jelly_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			art.material = jelly_mat
			node.add_child(art)
			var dream := Sprite2D.new()
			dream.name = "DreamAura"
			dream.texture = Atmosphere.light_texture()
			dream.scale = Vector2(0.72, 0.72)
			dream.material = additive_material()
			dream.modulate = Color(0.56, 0.78, 1.0, 0.34)
			dream.z_index = -1
			node.add_child(dream)
			node.z_index = 2
			attach_glow(node, "ElectricJelly", size, Color(0.36, 0.90, 1.0, 0.62))
			node.collision_layer |= JellyFeedback.SHOT_LAYER
			node.add_to_group("electric_jelly")
			node.set_meta("phase", fmod(pos.x * 0.05 + pos.y * 0.03, TAU))
			node.set_meta("zap_left", 0.0)
			node.set_meta("knock", Vector2.ZERO)
		"AnglerLure":
			if glow_texture == null:
				attach_glow(node, "AnglerLure", size, Color(0.45, 1.0, 0.90, 0.0))
				var tmp := node.get_node_or_null("Glow")
				if tmp != null:
					tmp.free()
			(node as AnglerLureNode).configure(
				float(f.get("stalk_px", 28.0)), glow_texture, additive_material(), int(settings.act) == 2)
		"Altar":
			if is_aero():
				Aero.apply_altar(node)
			elif str(f.ability).to_lower() == "shrimp":
				var shrine_art := node.get_node_or_null("Art") as Sprite2D
				var s_tex: Texture2D = load("res://assets/environment/props/shrine_shrimp.png")
				if shrine_art != null and s_tex != null:
					shrine_art.texture = s_tex
					shrine_art.scale = Vector2(0.78, 0.78)
					shrine_art.position = Vector2(0.0, size.y * 0.5 - 48.0 * 0.78 * 0.5)
			else:
				var statue_art := node.get_node_or_null("Art") as Sprite2D
				if statue_art != null:
					statue_art.texture = ALTAR_STATUES
					statue_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					statue_art.region_enabled = true
					statue_art.region_rect = Rect2(0.0, 0.0, 56.0, 72.0)
					statue_art.scale = Vector2(0.5, 0.5)
					statue_art.position = Vector2(0.0, size.y * 0.5 - 36.0 * 0.5)
					node.set_meta("seraph_statue", true)
					node.set_meta("seraph_evil", false)
					node.set_meta("seraph_active", false)
			node.add_to_group("altar")
			var marker := Marker2D.new()
			marker.name = "Spawn"
			marker.position.y = size.y/2
			node.add_child(marker)
		"Spike":
			node.add_to_group("spike_side")
			if _spike_ink == null:
				_spike_ink = CanvasItemMaterial.new()
				_spike_ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			# 薄薄叠一层原图，避免深色环境光把尖刺压成水草。
			var ink := node.get_node("Art").duplicate(0) as Sprite2D
			ink.name = "BoneHighlights"
			ink.material = _spike_ink
			ink.self_modulate.a = 0.32
			node.add_child(ink)
		"Spirit":
			var sprite := AnimatedSprite2D.new()
			sprite.sprite_frames = SPIRITS.get(str(f.animal).to_lower(), SPIRITS.shrimp)
			sprite.name = "Spirit"
			sprite.scale = Vector2(0.55, 0.55)
			node.add_child(sprite)
			sprite.play(&"idle")
			attach_glow(node, "Altar", Vector2(18, 18), Color(0.45, 0.94, 1.0, 0.34))
			var sp_animal := str(f.get("animal", "")).to_lower()
			if not bool(f.get("is_mirror_reveal", false)) and sp_animal in SPIRITS and is_instance_valid(player) and bool(player.get(sp_animal + "_unlocked")) and by_kind.get("HoldoutGate", []).is_empty():
				node.hide()
		"MirrorBridge":
			# 镜中隐形桥：空中常隐且单向碰撞常开，水下由 MirrorBridgeOverlay 沿 mirror_y 轴对称绘制发光倒影
			node.collision_layer = 1
			node.set_meta("step_pulse", 0.0)
			node.set_meta("step_foot_x", pos.x)
			node.set_meta("was_stepped", false)
		"ExitDoor":
			var d_art := DoorGateFX.DoorwayPortalFX.new()
			d_art.name = "Art"
			var d_vec: Vector2 = DOOR_DIRECTIONS.get(str(f.direction).to_lower(), Vector2.RIGHT)
			var act5_realm := 0
			if int(settings.get("act", 1)) == 5:
				var realm_str := str(settings.get("act5_realm", ""))
				if realm_str == "upper":
					act5_realm = 1
				elif realm_str == "lower":
					act5_realm = -1
				elif mirror_y_px() > 0.0:
					act5_realm = 1 if node.position.y < mirror_y_px() else -1
			d_art.configure(size, d_vec, act5_realm)
			node.add_child(d_art)
		"PurpleCandle":
			if not str(f.get("sync_key", "")).is_empty():
				var indicator := bool(f.get("indicator_only", false))
				if str(f.sync_key).begins_with("lung_song_"):
					node.set_meta("lit", false)
					node.get_node("Glow").hide()

				PropFX.attach_candle_mark(node, indicator, int(settings.get("act", 0)))
		"Plate":
			if float(f.get("hold_seconds", 0.0)) > 0.0:
				timed_plate_targets[_plate_target(f)] = true
			PlateArt.setup(node, size, f, GLOW_COLORS.Plate)

func prop(node: Node2D, id: String, state: String, size: Vector2) -> void:
	var art := Sprite2D.new()
	art.name = "Art"
	if id in ["bone_crate", "fishbone"]:
		const Art := preload("res://scripts/mechanism_art.gd")
		art.texture = Art.crate(size) if id == "bone_crate" else Art.spikes(size, state)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	elif id in ["skull_candle", "whale_candle", "act5_candle"]:
		# 与通用烛台共用同一套取帧坐标，所以点亮/熄灭逻辑无需分支。
		if id == "act5_candle":
			art.texture = ACT5_CANDLE
		else:
			const CandleArt := preload("res://scripts/mechanism_art.gd")
			art.texture = CandleArt.whale_candle() if id == "whale_candle" else CandleArt.skull_candle()
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.region_enabled = true
		art.region_rect = prop_rect("candle", state)
		art.scale = size / Vector2(16, 16)
		if id == "whale_candle":
			# 发光鲸鱼烛按触发盒等比绘制，不再额外放大；鲸歌主题由青蓝鲸身承接。
			art.region_rect.size.y = art.texture.get_height() - art.region_rect.position.y
			art.position.y = (size.y - art.region_rect.size.y * art.scale.y) * 0.5
			node.set_meta("wick_offset", art.position + Vector2(1, 3 - art.region_rect.size.y * 0.5) * art.scale)
			var enamel := CanvasItemMaterial.new()
			enamel.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			art.material = enamel
	else:
		var rect := prop_rect(id, state)
		art.texture = PROPS
		art.region_enabled = true
		art.region_rect = rect
		art.scale = size / rect.size
	node.add_child(art)

func prop_rect(id: String, state: String) -> Rect2:
	var frames: Array = prop_defs[id].frames
	var box: Array = frames[0].rect
	for frame in frames:
		if frame.state == state:
			box = frame.rect
			break
	return Rect2(box[0], box[1], box[2], box[3])

func additive_material() -> CanvasItemMaterial:
	if additive == null:
		additive = CanvasItemMaterial.new()
		additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return additive

func attach_glow(node: Node2D, kind: String, size: Vector2, custom_color: Variant = null) -> void:
	if glow_texture == null:
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		for y in img.get_height():
			for x in img.get_width():
				var distance := Vector2(x - 11.5, y - 11.5).length() / 11.5
				var raw := pow(maxf(0.0, 1.0 - distance), 2.6)
				var stepped := floorf(raw * 5.0) / 5.0
				img.set_pixel(x, y, Color(1, 1, 1, stepped))
		glow_texture = ImageTexture.create_from_image(img)
	var glow := PropGlow.new()
	glow.name = "Glow"
	glow.texture = glow_texture
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glow.material = additive_material()
	glow.self_modulate = custom_color if custom_color is Color else GLOW_COLORS[kind]
	glow.phase = fmod(node.position.x + node.position.y, TAU)
	glow.scale = (size + Vector2(14, 14)) / glow_texture.get_size()
	if kind == "SpecialOrange":
		glow.scale = (size + Vector2(30, 30)) / glow_texture.get_size()
	elif kind == "PurpleCandle":
		glow.position.y = -0.30 * size.y
		glow.scale *= UNLIT_CANDLE_SCALE
	# Draw the halo behind the prop art, on the same side of the terrain.
	node.add_child(glow)
	node.move_child(glow, 0)

func mark_special_collected(node: Area2D) -> void:
	node.set_meta("special_claimed", true)
	if node.get_meta("fields").get("orange_id") == "lung_special_17_hidden4":
		channels["hidden_orange_collected"] = true
	node.collision_layer = 0
	var art := node.get_node_or_null("Art") as Sprite2D
	if art != null:
		art.modulate = Color(0.72, 0.88, 0.96, 0.24)
		art.position.y = 0.0
	var glow := node.get_node_or_null("Glow") as Sprite2D
	if glow != null:
		glow.hide()

func pixel_burst(parent: Node2D, point: Vector2, tint: Color, lift: float) -> void:
	var sparks := CPUParticles2D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = 8
	sparks.lifetime = 0.38
	sparks.explosiveness = 1.0
	sparks.direction = Vector2.UP
	sparks.spread = 72.0
	sparks.initial_velocity_min = 12.0
	sparks.initial_velocity_max = 32.0
	sparks.gravity = Vector2(0, lift)
	sparks.scale_amount_min = 1.0
	sparks.scale_amount_max = 2.0
	sparks.color = tint
	sparks.material = additive_material()
	sparks.position = point
	sparks.z_index = 1
	parent.add_child(sparks)
	sparks.finished.connect(sparks.queue_free)
	sparks.emitting = true

func disable(node: CollisionObject2D) -> void:
	node.hide()
	node.collision_layer = 0

func _box_on_plate(box: CharacterBody2D, area: Rect2, crate_only: bool) -> bool:
	var bounds := _box_bounds(box)
	if box.collision_layer == 0 or not area.intersects(bounds):
		return false
	if not crate_only:
		return true
	# 秤盘与单向台共底。向上穿过或从下方擦过时不能点灯、锁门或保存配重。
	return box.get_meta("kind") == "Crate" and absf(bounds.end.y - area.end.y) < 1.0 and is_zero_approx(player._box_fall.get(box, 0.0))

func _gate_plates(gate: StaticBody2D) -> Array:
	var keys := ["gate:" + str(gate.get_meta("iid")), "channel:" + str(gate.get_meta("fields").channel)]
	return by_kind.get("Plate", []).filter(func(p): return _plate_target(p.get_meta("fields")) in keys)

# 持续门不存开关量。只保留能独立撑开整扇门的箱组，排除角色代压、半解和倒计时。
func _held_gate_weights(boxes: Array) -> Dictionary:
	var keep := {}
	for gate in by_kind.get("Gate", []):
		var f: Dictionary = gate.get_meta("fields")
		if gate.visible or int(f.requires_plates) <= 0 or not _momentary_gate(gate):
			continue
		var mode: String = f.get("gate_mode", GateMode.AUTO)
		var plates := _gate_plates(gate)
		if mode == GateMode.TIMED or (mode == GateMode.AUTO and plates.any(
				func(p): return timed_plate_targets.has(_plate_target(p.get_meta("fields"))))):
			continue
		var weights := {}
		var pressed := 0
		for plate in plates:
			var extent: Vector2 = plate.get_meta("size")
			var area := Rect2(plate.position - extent * 0.5, extent)
			for box in boxes:
				if not is_zero_approx(player._box_fall.get(box, 0.0)) or player._box_slides.has(box):
					continue
				if _box_on_plate(box, area, plate.has_meta("crate_only")):
					weights[box] = true
					pressed += 1
					break
		if pressed >= int(f.requires_plates):
			keep.merge(weights)
	return keep

# 升锚和托盘上的箱组必须一起保留、一起清除。单箱加玩家的临时重量不能跨房。
func _settled_counterweights(boxes: Array) -> Dictionary:
	var loaded := {}
	if not is_instance_valid(counterweight_rig):
		return loaded
	for pair in counterweight_rig._pairs:
		var tray: CounterweightPulley.TrayNode = pair.tray
		var anchor: CounterweightPulley.AnchorNode = pair.anchor
		if anchor.travel > 0.05 and not pair.falling:
			loaded[anchor] = true
		if tray == null or tray.required_weight <= 0 or anchor.travel > -anchor.max_travel_px + 0.05:
			continue
		var riders := boxes.filter(func(box): return pair.tray_riding_ids.has(box.get_instance_id()))
		if riders.size() >= tray.required_weight:
			loaded[anchor] = true
			for box in riders:
				loaded[box] = true
	return loaded

static func clear_counterweights(state: Dictionary) -> void:
	for id in state.keys():
		var record: Dictionary = state[id]
		if record.get("kind") == "CounterweightAnchor" or record.get("on_tray", false):
			state.erase(id)

# 同房热重载保留现场。离房仅保留已完成的实体状态，以稳定编号匹配，不持有旧节点。
func snapshot_puzzle(leaving := false) -> Dictionary:
	var state := {}
	var boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
	var held := _held_gate_weights(boxes) if leaving else {}
	var loaded := _settled_counterweights(boxes) if leaving else {}
	for kind in ["Crate", "Salt", "KeyChest", "KeyDoor"]:
		for node in by_kind.get(kind, []):
			var id = node.get_meta("iid")
			if kind in ["Crate", "Salt"]:
				var dissolved: bool = kind == "Salt" and node.collision_layer == 0
				if leaving and not (dissolved or held.has(node) or loaded.has(node)):
					continue
				if kind == "Crate" and get_meta("reset_seesaw_crates", false):
					continue
				state[id] = {"kind": kind, "origin": node.get_meta("origin"), "position": node.position}
				if loaded.has(node):
					state[id]["on_tray"] = true
				if brain_mirror != null and kind == "Crate":
					state[id]["gravity_sign"] = node.get_meta("gravity_sign")
			elif (kind == "KeyChest" and node.opened) or (kind == "KeyDoor" and node.unlocked):
				state[id] = {"kind": kind, "channel": node.channel}
	for node: ShrimpDrop in by_kind.get("ShrimpDropPlatform", []):
		if node.has_released():
			state[node.get_meta("iid")] = {"kind": "ShrimpDropPlatform", "origin": node.get_meta("origin"),
				"size": node.get_meta("size"), "fields": node.get_meta("fields")}
	for node: CounterweightPulley.AnchorNode in by_kind.get("CounterweightAnchor", []):
		if loaded.has(node) or (not leaving and absf(node.travel) > 0.05):
			state[node.get_meta("iid")] = {"kind": "CounterweightAnchor", "origin": node.get_meta("origin"),
				"size": node.get_meta("size"), "fields": node.get_meta("fields"), "travel": node.travel}
	var phases := toggle_phases.duplicate()
	# 未解推箱房的换色墙和箱子同时归位，不影响已锁存的慢闸、码头与跨房烛。
	if leaving and not boxes.is_empty() and held.is_empty() and loaded.is_empty() and channels.is_empty():
		for block in by_kind.get("ToggleBlock", []):
			phases.erase(block.channel)
	if not phases.is_empty():
		state["__toggle_phases"] = phases
	return state

func restore_puzzle(state: Dictionary) -> void:
	var saved_tp: Variant = state.get("__toggle_phases")
	if saved_tp is Dictionary:
		toggle_phases = saved_tp.duplicate()
		for dock in by_kind.get("Act3SlowGate", []):
			var key := "dock:" + str(dock.fields.get("channel",""))
			if dock.fields.has("move_axis") and toggle_phases.has(key):
				dock.progress = float(toggle_phases[key])
				dock.destination_phase = dock.progress
				dock.position = dock.get_meta("origin") + dock.travel * dock.progress
				dock.queue_redraw()
		var boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
		var mimics: Array = by_kind.get("EchoMimic", [])
		for sw in by_kind.get("ToggleSwitch", []):
			if is_instance_valid(sw) and sw.has_method("set_phase") and not (sw is BrainMirror.FlipLever):
				(sw as TogglePuzzle.ToggleSwitchNode).set_phase(int(toggle_phases.get(sw.channel, 0)))
		for tb in by_kind.get("ToggleBlock", []):
			if is_instance_valid(tb):
				(tb as TogglePuzzle.ToggleBlockNode).set_phase(int(toggle_phases.get(tb.channel, 0)), player, boxes, mimics)
	for id in state:
		if id == "__toggle_phases":
			continue
		var record: Dictionary = state[id]
		var node = entities.get(id)
		if node == null or node.get_meta("kind") != record.kind:
			continue
		if record.kind == "ShrimpDropPlatform":
			if node.get_meta("origin") == record.origin and node.get_meta("size") == record.size \
					and node.get_meta("fields") == record.fields:
				(node as ShrimpDrop).restore_released()
		elif record.kind == "CounterweightAnchor":
			if counterweight_rig != null and node.get_meta("origin") == record.origin \
					and node.get_meta("size") == record.size and node.get_meta("fields") == record.fields:
				counterweight_rig.set_anchor_travel(node as CounterweightPulley.AnchorNode, float(record.get("travel", 0.0)))
		elif record.kind in ["Crate", "Salt"]:
			if node.get_meta("origin") != record.origin:
				continue
			var bounds := _box_bounds(node)
			bounds.position += Vector2(record.position) - node.position
			# 容忍物理解算的亚像素嵌入，热编辑填实坑位时仍以新地图为准。
			var interior := bounds.grow(-0.5)
			if not Rect2(0, 0, level.pxWid, level.pxHei).encloses(interior) or grid.solids.any(
					func(wall: Rect2) -> bool: return wall.intersects(interior)):
				continue
			node.position = record.position
			if brain_mirror != null and record.kind == "Crate":
				brain_mirror.set_crate_side(node, record.get("gravity_sign", brain_mirror.side_at(node.position.y)))
			if record.kind == "Salt":
				for acid in grid.acid_bounds:
					if bounds.intersects(acid, true):
						_dissolve_salt(node)
						break
		elif node.channel == record.channel:
			if record.kind == "KeyChest":
				node.set_opened(true)
			else:
				node.set_unlocked()
				_unlock_channel(node.channel)
	# 回访房间时，同步烛的当前状态优先于离开时缓存的方块相位。
	for candle in by_kind.get("PurpleCandle", []):
		var fields: Dictionary = candle.get_meta("fields")
		if not fields.get("indicator_only", false): continue
		var ch := str(fields.channel)
		for block in by_kind.get("ToggleBlock", []):
			if block.channel == ch:
				var phase := int(_candle_channel_complete(ch))
				toggle_phases[ch] = phase
				block.set_phase(phase, player, by_kind.get("Crate", []) + by_kind.get("Salt", []), by_kind.get("EchoMimic", []))
	# 出生点判定前同步压板和门的碰撞、外观。恢复快照时不重播机关反馈。
	update_gates(0.0, state.is_empty())

func _box_bounds(box: CharacterBody2D) -> Rect2:
	var size: Vector2 = box.get_meta("size")
	size.x = maxf(8.0, size.x - 0.4)
	return Rect2(box.position - size * 0.5, size)

func pending_keys() -> Array[String]:
	var pending: Array[String] = []
	for key in active_keys:
		# 飞行中仍属玩家，抵达锁孔后才会排队释放。
		if is_instance_valid(key) and not key.is_queued_for_deletion():
			pending.append(key.channel)
	return pending

func restore_channels(room_id: String, unlocked: Dictionary, restore_key_channels := true) -> void:
	if room_id == "A3_15" and unlocked.has("A3_15:a315_exit"):
		channels["a315_exit_a"] = true
		channels["a315_exit_b"] = true
	# 声部在别的房间获得，存档键含原房号。普通谜题仍按本房频道恢复。
	if instruments or by_kind.has("Act4Monolith") or (int(settings.act) == 4 and settings.get("oasis", false)):
		const Symphony := preload("res://scripts/act4_symphony_audio.gd")
		var stems := Symphony.unlocked_stems(unlocked)
		for stem in stems:
			channels[Symphony.STEM_CHANNELS[stem]] = true
		if stems.has_all(Symphony.MAIN_STEM_IDS):
			channels["perm_symphony_complete"] = true
		for kind in Instruments.KINDS + ["Act4Monolith"]:
			for device in by_kind.get(kind, []):
				var ch := str(device.get_meta("fields").get("channel", ""))
				if not ch.is_empty() and (unlocked.has(ch) or unlocked.has(room_id + ":" + ch)):
					channels[ch] = true
	if room_id.begins_with("A4_"):
		for conductor in by_kind.get("Act4Pulse", []):
			conductor.restore_scores(unlocked, room_id)
	# The west passage now connects to A3_07 independently of the old A3_13 valve.
	if room_id == "A2_28":
		channels["lung_west_valve"] = true
	var forest = grid.get_node_or_null("LungForest") if is_instance_valid(grid) else null
	if forest != null:
		forest.restore_veins(unlocked)
	if has_node("LungSongProgress"):
		get_node("LungSongProgress").restore(unlocked)
	if unlocked.has("badge:pelican") or unlocked.has("A2_13:pelican_badge") or unlocked.has("A2_13C:pelican_badge"):
		badges_owned["pelican"] = true
		for pb: PelicanBossFX in by_kind.get("PelicanBoss", []):
			if is_instance_valid(pb):
				pb.set_already_won()
				if not pb.channel.is_empty():
					channels[pb.channel] = true
	for crate in by_kind.get("Crate", []):
		var req := str(crate.get_meta("requires_channel", ""))
		if not req.is_empty() and unlocked.has(req):
			crate.show()
			crate.collision_layer = 2
			crate.collision_mask = 1 | 2 | 4
		elif str(crate.get_meta("fields", {}).get("channel", "")) == "a2_11_crate_drop" and unlocked.has(room_id + ":a2_11_crate_drop"):
			disable(crate)
			crate.collision_mask = 0
	for gate in by_kind.get("Act3SlowGate", []):
		var latch_channel := str(gate.fields.get("channel", ""))
		if gate.fields.get("latch", false) and latch_channel.begins_with("perm_") and unlocked.has(room_id + ":" + latch_channel):
			gate.latched = true
			channels[latch_channel] = true
	var candle_channels := {}
	for kind in ["Gate", "LoosePlug", "HeavyAnchor", "PurpleCandle", "KeyChest", "KeyDoor"]:
		# 旧祭坛记录只有频道，本局已有快照时按实体逐个恢复。
		if not restore_key_channels and kind in ["KeyChest", "KeyDoor"]:
			continue
		for node in by_kind.get(kind, []):
			var fields: Dictionary = node.get_meta("fields")
			if not fields.has("channel"):
				continue
			var ch := str(fields.channel)
			var unlock_key := room_id + ":" + ch
			if kind == "Gate":
				# 圣井通行由双烛、徽章或已过幕历史推导，不恢复独立门闩。
				if room_id == "A2_05" and ch == "a2_lung_passage":
					continue
				unlock_key = GateMode.record_key(room_id, fields)
			if kind == "PurpleCandle":
				var sync_key := str(fields.get("sync_key", ""))
				var indicator := bool(fields.get("indicator_only", false))
				var lit_by_sync := not sync_key.is_empty() and unlocked.has("candle_sync:" + sync_key)
				var lit_individually := unlocked.has(room_id + ":" + _candle_persist_key(node))
				if lit_by_sync or lit_individually or (not indicator and unlocked.has(unlock_key)):
					_set_candle_lit(node)
				candle_channels[ch] = true
				continue
			if not unlocked.has(unlock_key) and not (kind == "Gate" and channels.has(ch)):
				continue
			if kind == "Gate" and _momentary_gate(node):
				continue
			channels[ch] = true
			match kind:
				"Gate":
					if is_instance_valid(abc_controller) and fields.get("gate_mode") == GateMode.SHORTCUT:
						abc_controller.solved = true
					disable(node)
					if node.has_meta("slide_visual"):
						(node.get_meta("slide_visual") as DoorGateFX.GateSlideVisual).snap_state()
				"LoosePlug":
					_set_plug_pulled(node)
				"HeavyAnchor":
					disable(node)
					node.collision_mask = 0
					if fields.is_final:
						_open_final_exit(true)
				"KeyChest":
					(node as KeyChestFX.KeyChestNode).set_opened(true)
				"KeyDoor":
					(node as KeyChestFX.KeyDoorNode).set_unlocked()
	for ch in candle_channels:
		if not ch.is_empty() and not channels.has(ch) and _candle_channel_complete(ch):
			_unlock_channel(ch)

# 只有模板的通用名称限定在来源房间。已取出的随行钥匙带着原房号过门。
# 原始频道继续负责存档，兼容已开的旧锁。
func _key_token(ch: String) -> String:
	if ch in ["key1", "key_1"]:
		return str(level.identifier) + ":" + ch
	return ch

func grant_key(ch: String, start_pos: Vector2, following := false) -> void:
	var k := KeyChestFX.FollowerKeyNode.new()
	k.configure(_key_token(ch), start_pos, KeyChestFX.key_texture(), following)
	add_child(k)
	active_keys.append(k)

func consume_key(ch: String) -> Node2D:
	for k in active_keys:
		if is_instance_valid(k) and not k.used and k.channel == _key_token(ch):
			k.used = true
			return k
	return null

func unlock_key_channel(ch: String) -> void:
	_unlock_channel(ch)

func _on_pelican_badge_collected(ch: String) -> void:
	badges_owned["pelican"] = true
	if not ch.is_empty():
		_unlock_channel(ch)
	badge_collected.emit("pelican")

func unlock_channel(channel: String) -> void:
	if not channel.is_empty() and not channels.has(channel):
		_unlock_channel(channel)

func _unlock_channel(ch: String) -> void:
	channels[ch] = true
	channel_unlocked.emit(ch)

func _dissolve_salt(salt: CharacterBody2D) -> void:
	var ch := str(salt.get_meta("fields").channel)
	if not salt_activation_times.has(ch):
		salt_activation_times[ch] = elapsed
	channels[ch] = true
	disable(salt)
	if water_fx != null:
		water_fx.disturb_at(salt.position, 2.4, 24.0, 1.0)
	FX.play(self, &"acid_splash_bubble", salt.position)
	player.sound("salt_dissolve")

# Distance to the first hit on a square target, or INF on a miss.
static func _shot_target_distance(origin: Vector2, end: Vector2, center: Vector2, radius := 8.0) -> float:
	var hitbox := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	if hitbox.has_point(origin):
		return 0.0
	var corners := [hitbox.position, Vector2(hitbox.end.x, hitbox.position.y),
		hitbox.end, Vector2(hitbox.position.x, hitbox.end.y)]
	var distance := INF
	for i in 4:
		var hit: Variant = Geometry2D.segment_intersects_segment(origin, end, corners[i], corners[(i + 1) % 4])
		if hit is Vector2:
			distance = minf(distance, origin.distance_squared_to(hit))
	return distance

func rhythm_target():
	for conductor in by_kind.get("Act4Pulse", []):
		if conductor.engaged and not conductor.cleared and not exiting:
			return conductor
	return null

func resting_shot_aim(fallback: Vector2) -> Vector2:
	for conductor in by_kind.get("Act4Pulse", []):
		if conductor.boss and conductor.stage > 0 and conductor.engaged and not conductor.cleared:
			return player.last_cling
	return fallback

# 命中通知早于虾炮反冲，等同一发的结算信号再托举。每炮只选最近一钟。
func _heart_shot(point: Vector2) -> void:
	var origin: Vector2 = player.body_rect().get_center()
	var muzzle := origin + origin.direction_to(point) * 8.0
	var nearest := INF
	var device: Node2D
	for bell in by_kind.get("Act4PulseBell", []):
		var distance: float = bell.shot_distance(origin, muzzle, point)
		if distance < nearest:
			nearest = distance
			device = bell
	if not device:
		for pad in by_kind.get("Act4PumpPad", []):
			if pad.touching():
				device = pad
				break
	if device:
		player.shot_fired.connect(Callable(device, "strike").unbind(3), CONNECT_ONE_SHOT)

func on_shot(target: Object, point: Vector2) -> void:
	if instruments:
		instruments.strike(player.body_rect().get_center(), point)
	if by_kind.has("Act4PulseBell") or by_kind.has("Act4PumpPad"):
		_heart_shot(point)
	for conductor in by_kind.get("Act4Pulse", []):
		conductor.reply()
	for eye: LurkingEyeFX in by_kind.get("LurkingEye", []):
		eye.spook(1.2)
	# 实际射线只碰实体。旧调用方可直接传紫烛和贴近它的闪光坐标。
	if atmosphere != null:
		atmosphere.pulse_muzzle(point)
	if water_fx != null:
		water_fx.disturb_at(point, 2.8, 28.0, 1.0)
	if cavern_decor != null:
		cavern_decor.on_shot(point)
	for lure in by_kind.get("AnglerLure", []):
		if is_instance_valid(lure):
			var dist_l := (lure as AnglerLureNode).bulb_world_pos().distance_to(point)
			if dist_l < 64.0:
				var sign_dir := 1.0 if (lure as AnglerLureNode).bulb_world_pos().x >= point.x else -1.0
				(lure as AnglerLureNode).kick(sign_dir * (1.8 - dist_l / 40.0))
	for jelly in by_kind.get("ElectricJelly", []):
		if is_instance_valid(jelly) and jelly.position.distance_to(point) < 42.0:
			var push_dir: Vector2 = ((jelly.position as Vector2) - point).normalized()
			if push_dir.length() < 0.1:
				push_dir = Vector2.RIGHT
			jelly.set_meta("knock", push_dir * 18.0)
			jelly.set_meta("zap_left", 0.25)
	var hero_center_shot: Vector2 = player.body_rect().get_center()
	for swarm in by_kind.get("GlowSwarm", []):
		if is_instance_valid(swarm):
			(swarm as GlowSwarmFX).on_shrimp_shot(point, hero_center_shot)
	if dark_canvas != null and visibility_mask == null and shrimp_flash_light != null:
		flash_left = FLASH_SECONDS
		var hero_c: Vector2 = player.body_rect().get_center()
		var shot_d: Vector2 = point - hero_c
		var flash_pos := hero_c
		if shot_d.length() > 6.0:
			flash_pos = hero_c + shot_d.normalized() * minf(12.0, shot_d.length() - 4.0)
		shrimp_flash_light.position = flash_pos
		shrimp_flash_light.energy = FLASH_PEAK_ENERGY
		shrimp_flash_light.texture_scale = 2.8
		shrimp_flash_light.enabled = true
	var flash: Vector2 = player.body_rect().get_center()
	if target is Area2D and target.get_meta("kind", "") == "PurpleCandle":
		flash = point
	for candle: Area2D in by_kind.get("PurpleCandle", []):
		if bool(candle.get_meta("fields", {}).get("indicator_only", false)):
			continue
		var distance := flash.distance_to(candle.global_position)
		var radius: float = player.tile * CANDLE_RADIUS_TILES
		if not candle.get_meta("lit", false) and (distance <= radius or is_equal_approx(distance, radius)):
			light_candle(candle)
	var switches: Array = by_kind.get("ToggleSwitch", [])
	if not switches.is_empty():
		var origin: Vector2 = player.body_rect().get_center()
		var shot_vec := point - origin
		var dir := shot_vec.normalized() if shot_vec.length() > 2.0 else Vector2(float(player.facing), 0.0)
		var beam_end: Vector2 = origin + dir * (float(player.tile) * 14.0)
		var rq := PhysicsRayQueryParameters2D.create(origin, beam_end, 1, [player.get_rid()])
		var rhit := get_world_2d().direct_space_state.intersect_ray(rq)
		if not rhit.is_empty():
			beam_end = rhit.position
		var shot_switch: TogglePuzzle.ToggleSwitchNode
		# A hit on a solid wins a tie: a crystal behind a flush wall/box stays off.
		var target_distance := origin.distance_squared_to(point) - 0.05 if is_instance_valid(target) else INF
		for sw in switches:
			if not is_instance_valid(sw):
				continue
			if sw is LeverFX.Lever or sw.jelly_sensor:
				continue
			var sw_pos: Vector2 = (sw as Node2D).global_position
			if sw.shot_only:
				# Unlike legacy crystals, a shot-only target has no proximity forgiveness
				# and uses the real shot endpoint (solid wall/box or range limit).
				var distance := _shot_target_distance(origin, point, sw_pos)
				if distance < target_distance:
					target_distance = distance
					shot_switch = sw
				continue
			var closest := Geometry2D.get_closest_point_to_segment(sw_pos, origin, beam_end)
			if closest.distance_to(sw_pos) <= 14.0 or point.distance_to(sw_pos) <= 18.0:
				(sw as TogglePuzzle.ToggleSwitchNode).trigger_switch(false)
		if shot_switch != null:
			shot_switch.trigger_from_shot()
	if not is_instance_valid(target):
		return
	if target.get_meta("kind", "") == "Act2Control":
		var info: Dictionary = target.get_meta("fields")
		if info.phase == "shot":
			act2_phase_values[info.channel] = true
			update_act2_phases()
	if target.is_in_group("brittle_rock"):
		grid.shatter(target)
		if dark_occluders != null:
			dark_occluders.rebuild()
		player.sound("shrimp_break_rock")

func _on_shot_only_switch(ch: String, world_pos: Vector2) -> void:
	_on_toggle_switch(ch, world_pos)
	for platform: ShrimpDrop in by_kind.get("ShrimpDropPlatform", []):
		if str(platform.get_meta("fields").channel) == ch:
			platform.trigger()
	var first := true
	if not channels.has(ch):
		for gate in by_kind.get("Gate", []):
			var fields: Dictionary = gate.get_meta("fields")
			if not gate.visible or fields.channel != ch or int(fields.requires_plates) != 0 \
					or _momentary_gate(gate) or not str(fields.get("requires_badge", "")).is_empty():
				continue
			_send_link(to_local(world_pos), gate, SwitchLink.AMBER, first)
			first = false
		if not first:
			_unlock_channel(ch)

func _on_toggle_switch(ch: String, world_pos: Vector2) -> void:
	var next_phase := (int(toggle_phases.get(ch, 0)) + 1) & 1
	toggle_phases[ch] = next_phase
	var boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
	var mimics: Array = by_kind.get("EchoMimic", [])
	for sw in by_kind.get("ToggleSwitch", []):
		if sw is BrainMirror.FlipLever or (sw is LeverFX.Lever and sw.latching):
			continue
		if is_instance_valid(sw) and (sw as TogglePuzzle.ToggleSwitchNode).channel == ch:
			(sw as TogglePuzzle.ToggleSwitchNode).set_phase(next_phase)
	for tb in by_kind.get("ToggleBlock", []):
		if is_instance_valid(tb) and (tb as TogglePuzzle.ToggleBlockNode).channel == ch:
			(tb as TogglePuzzle.ToggleBlockNode).set_phase(next_phase, player, boxes, mimics)
	var burst_col := TogglePuzzle.COLOR_A_EDGE if next_phase == 0 else TogglePuzzle.COLOR_B_EDGE
	pixel_burst(self, world_pos, burst_col, 72.0)
	if is_instance_valid(player):
		player.sound("switch_latch",-12.0 if int(settings.act)==4 else 0.0)
	observed.emit("toggle_phase", {"channel": ch, "phase": next_phase})

func _candle_persist_key(candle: Area2D) -> String:
	return "candle_lit:%d_%d" % [roundi(candle.position.x), roundi(candle.position.y)]

func _candle_channel_complete(ch: String) -> bool:
	var has_local := false
	var indicators_lit := true
	for candle in by_kind.PurpleCandle:
		var fields: Dictionary = candle.get_meta("fields")
		if str(fields.channel) != ch:
			continue
		if fields.get("indicator_only", false):
			indicators_lit = indicators_lit and candle.get_meta("lit", false)
		else:
			has_local = true
			if not candle.get_meta("lit", false):
				return false
	# 只有替身烛的频道等全部跨房同步；有本地烛的频道只由本地烛开门。
	return has_local or indicators_lit

func _set_candle_lit(candle: Area2D) -> void:
	if candle.get_meta("lit", false):
		return
	if visibility_mask != null and not candle.get_meta("fields").get("decorative_only", false):
		visibility_mask.visible = false
	if dark_canvas != null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color.BLACK])
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		var halo := GradientTexture2D.new()
		halo.gradient = gradient
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5, 0.5)
		halo.fill_to = Vector2(1.0, 0.5)
		halo.width = 144
		halo.height = 144
		var light := PointLight2D.new()
		light.name = "CandleLight"
		light.texture = halo
		light.color = Color(0.90, 0.77, 1.0)
		candle.add_child(light)
	var glow := candle.get_node("Glow") as Sprite2D
	glow.scale /= UNLIT_CANDLE_SCALE
	glow.show()
	glow.self_modulate = LIT_CANDLE
	candle.get_node("Art").self_modulate = Color.WHITE
	candle.set_meta("lit", true)
	if candle.has_node("SongGallery"):
		candle.get_node("SongGallery").reveal()
	if candle.has_node("SignalMark"):
		candle.get_node("SignalMark").set_active(true)
	var art := candle.get_node("Art") as Sprite2D
	art.region_rect.position = prop_rect("candle", "flame_1").position

func light_candle(candle: Area2D) -> void:
	if candle.get_meta("ignition_locked", false) or candle.get_meta("lit", false):
		return
	var fields: Dictionary = candle.get_meta("fields")
	if bool(fields.get("indicator_only", false)):
		return
	if is_instance_valid(abc_controller) and fields.has("abc_index"):
		abc_controller.hit(candle)
		return
	var ch := str(fields.channel)
	var sync_key := str(fields.get("sync_key", ""))
	_set_candle_lit(candle)
	channel_unlocked.emit(_candle_persist_key(candle))
	if fields.get("decorative_only", false):
		pixel_burst(candle, candle.get_node("Glow").position, LIT_CANDLE, -12.0)
		player.sound("shrimp_ignite_candle")
		return
	if not sync_key.is_empty():
		channel_unlocked.emit("candle_sync:" + sync_key)
	_signal_gates(candle.position, ch, Color("#c293ff"))
	pixel_burst(candle, candle.get_node("Glow").position, LIT_CANDLE, -12.0)
	player.sound("shrimp_ignite_candle")
	if _candle_channel_complete(ch):
		_unlock_channel(ch)

func _set_plug_pulled(plug: PhysicsBody2D) -> void:
	plug.collision_layer = 0
	plug.collision_mask = 0
	plug.get_node("Art").region_rect = prop_rect("spring_plug", "pulled")
	plug.position.y = Vector2(plug.get_meta("origin")).y + 6.0

func on_plug_pulled(plug: PhysicsBody2D) -> void:
	_set_plug_pulled(plug)
	pixel_burst(self, plug.position, Color("#efdfbe"), 86.0)
	player.sound("octo_pull_plug")
	var fields: Dictionary = plug.get_meta("fields")
	if fields.has("channel"):
		_signal_gates(plug.position, str(fields.channel))
		_unlock_channel(str(fields.channel))

func on_anchor(anchor: PhysicsBody2D, _dir: Vector2) -> void:
	var f: Dictionary = anchor.get_meta("fields")
	_signal_gates(anchor.position, str(f.channel))
	_unlock_channel(str(f.channel))
	FX.play(self,&"k17_anchor_spark",anchor.position)
	player.sound("octo_k17_heavy_yank")
	if f.is_final:
		_open_final_exit(false)

func _open_final_exit(restoring: bool) -> void:
	for teeth in grid.get_children():
		if teeth.is_in_group("exit_teeth"):
			grid.remove_teeth(teeth)
	if dark_occluders != null:
		dark_occluders.rebuild()
	reveal(restoring)

func has_mirror_water() -> bool:
	if grid == null:
		return false
	for pool in grid.water_pools:
		if int(pool.get("kind", 0)) == 6:
			return true
	return false

func mirror_y_px() -> float:
	var raw := int(settings.get("mirror_y", -1))
	if raw >= 0:
		# 自动兼容格数（如 12 -> 192px）与像素（如 192 -> 192px）
		if raw > 0 and raw <= 40:
			return float(raw * 16)
		return float(raw)
	if grid != null:
		var top_y := INF
		for pool in grid.water_pools:
			if int(pool.get("kind", 0)) == 6:
				var r: Rect2 = pool.rect
				top_y = minf(top_y, r.position.y)
		if top_y < INF:
			return top_y
	return -1.0

func reveal(restoring := false) -> void:
	if revealed:
		return
	revealed = true
	if brain_mirror == null:
		for bridge in by_kind.get("MirrorBridge",[]):
			bridge.collision_layer = 1
	for area in by_kind.get("Spirit",[]):
		if area.get_meta("fields").is_mirror_reveal:
			var sprite := area.get_node("Spirit") as AnimatedSprite2D
			if restoring:
				sprite.play(&"skeleton_idle")
				continue
			sprite.play(&"skeleton_reveal")
			sprite.animation_finished.connect(sprite.play.bind(&"skeleton_idle"), CONNECT_ONE_SHOT)
			FX.play(self,&"mirror_ripple",area.position)

func start_chase(trigger: Area2D) -> void:
	if is_instance_valid(ghost):
		return
	spawn_ghost(float(trigger.get_meta("fields").speed))
	player.sound("whale_ghost_roar")

func spawn_ghost(speed: float) -> void:
	var barriers: Array[StaticBody2D] = []
	for gate: StaticBody2D in by_kind.get("Gate", []):
		if _momentary_gate(gate):
			barriers.append(gate)
	if barriers.is_empty():
		ghost = Ghost.new()
	else:
		var pursuer := GateAwareGhost.new()
		pursuer.gates = barriers
		ghost = pursuer
	ghost.player = player
	ghost.speed_px = maxf(1,speed)
	var doors: Array = by_kind.get("ExitDoor",[])
	if not doors.is_empty() and doors.all(func(door): return str(door.get_meta("fields").direction).to_lower() == "left"):
		ghost.chase_sign = -1
	add_child(ghost)

func update_hidden_oranges() -> void:
	if not is_instance_valid(player):
		return
	var center: Vector2 = player.body_rect().get_center()
	for fruit in by_kind.get("Orange", []):
		var f: Dictionary = fruit.get_meta("fields")
		if not f.get("hide_until_discovered",false) or fruit.collision_layer == 0:
			continue
		var lookout := Rect2(float(f.reveal_x),float(f.reveal_y),float(f.reveal_width),float(f.reveal_height))
		var hidden := Rect2(float(f.hidden_x),float(f.hidden_y),float(f.hidden_width),float(f.hidden_height))
		if lookout.has_point(center) or hidden.has_point(center):
			fruit.set_meta("discovered",true)
		fruit.visible = fruit.get_meta("discovered",false)

func _update_pocket_plate(plate: Node2D, illumination: float) -> void:
	plate.get_node("Art").modulate = Color.WHITE * lerpf(0.04, 1.0, illumination)
	plate.get_node("Glow").modulate.a = illumination
	for detail in [&"EchoStrip", &"SignalMark"]:
		var accent := plate.get_node_or_null(NodePath(detail)) as CanvasItem
		if accent != null:
			accent.modulate.a = illumination

func _process(dt: float) -> void:
	update_hidden_oranges()
	for plate in by_kind.get("Plate",[]):
		var illumination := 1.0
		if plate.has_meta("dark_pocket"):
			illumination = float(plate.get_meta("dark_pocket").illumination)
			_update_pocket_plate(plate, illumination)
		if plate.get_meta("fields").get("high_visibility",false):
			plate.get_node("Glow").modulate.a = illumination * (.65+.35*(.5+.5*sin(Time.get_ticks_msec()*.004)))
	var bob_t := Time.get_ticks_msec() * 0.0036
	for fruit in by_kind.get("SpecialOrange", []):
		if is_instance_valid(fruit) and fruit.collision_layer != 0:
			var art := fruit.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.position.y = roundf(sin(bob_t + float(fruit.get_meta("variant", 1)) * 0.7) * 1.4)
	var altar_pulse_on := sin(Time.get_ticks_msec() * 0.0032) > 0.35
	for altar in by_kind.get("Altar", []):
		if is_instance_valid(altar) and altar.get_meta("seraph_statue", false):
			var s_art := altar.get_node_or_null("Art") as Sprite2D
			if s_art != null:
				var is_evil := bool(altar.get_meta("seraph_evil", false))
				var pulse := altar_pulse_on and (is_evil or bool(altar.get_meta("seraph_active", false)))
				s_art.region_rect.position.x = (112.0 if is_evil else 0.0) + (56.0 if pulse else 0.0)
	if is_instance_valid(player) and grid != null:
		EnvironmentFX.fade_fake_walls(grid.fake_walls, grid.fake_cells, player.body_rect().get_center(), dt)
	_update_orange_prompt()
	if level.has("pxHei"):
		EnvironmentFX.move_backdrop(backdrop, get_viewport(), float(level.pxHei))

func _is_evil_altar(altar: Node2D) -> bool:
	if int(settings.get("act", 0)) != 5:
		return false
	if str(settings.get("act5_realm", "")) == "lower" or bool(altar.get_meta("mirror_inverted", false)):
		return true
	var my := mirror_y_px()
	return my > 0.0 and altar.position.y > my

func sync_altar_statues(active_room := false, active_spawn := Vector2.INF) -> void:
	for altar in by_kind.get("Altar", []):
		if not is_instance_valid(altar) or not bool(altar.get_meta("seraph_statue", false)):
			continue
		var evil := _is_evil_altar(altar)
		altar.set_meta("seraph_evil", evil)
		if active_room:
			var spawn_marker := altar.get_node_or_null("Spawn") as Marker2D
			var sp: Vector2 = spawn_marker.global_position if spawn_marker != null else Vector2(altar.position)
			if active_spawn == Vector2.INF or sp.distance_to(active_spawn) <= 40.0:
				altar.set_meta("seraph_active", true)
		var s_art := altar.get_node_or_null("Art") as Sprite2D
		if s_art != null:
			var active := bool(altar.get_meta("seraph_active", false))
			s_art.region_rect.position.x = (112.0 if evil else 0.0) + (56.0 if active and not evil else 0.0)

func outside_gate_travel(bounds: Rect2) -> bool:
	for gate in by_kind.get("Act3SlowGate", []):
		var size: Vector2 = gate.get_meta("size")
		var start := Rect2(Vector2(gate.get_meta("origin")) - size * 0.5, size)
		if start.merge(Rect2(start.position + gate.travel, size)).grow(1.0).intersects(bounds):
			return false
	for gate in by_kind.get("Act2Platform", []):
		var fields: Dictionary = gate.get_meta("fields")
		if fields.channel != "gate_slide":
			continue
		var size: Vector2 = gate.get_meta("size")
		var origin: Vector2 = gate.get_meta("origin")
		var travel := Rect2(origin - size * 0.5 - Vector2(0, float(fields.range_px)), size + Vector2(0, float(fields.range_px)))
		if travel.grow(2.0).intersects(bounds):
			return false
	return true

func record_crate_safe_positions() -> void:
	for crate in by_kind.get("Crate", []):
		var size: Vector2 = crate.get_meta("size")
		if not crate.has_meta("last_safe"):
			crate.set_meta("last_safe", crate.get_meta("origin"))
		if absf(crate.velocity.y) > 1.0 or not outside_gate_travel(Rect2(crate.position - size * 0.5, size)):
			continue
		var supported := true
		for offset in [-0.45, 0.0, 0.45]:
			var down: Vector2 = -crate.up_direction
			var foot: Vector2 = crate.position + Vector2(size.x * offset, 0.0) + down * size.y * 0.5
			var query := PhysicsRayQueryParameters2D.create(foot - down * 2, foot + down * 2, 1, [crate.get_rid()])
			var hit := get_world_2d().direct_space_state.intersect_ray(query)
			var support := hit.get("collider") as Node
			if support == null or not support.is_in_group("safe_floor"):
				supported = false
				break
		if supported:
			crate.set_meta("last_safe", crate.position)

func step_act2_platforms(hull: Rect2, dt: float) -> void:
	for raft in by_kind.get("Act2Platform", []):
		var size: Vector2 = raft.get_meta("size")
		var origin: Vector2 = raft.get_meta("origin")
		var fields: Dictionary = raft.get_meta("fields")
		var goal := Vector2(raft.position)
		if fields.channel != "gate_slide" and not str(fields.get("activation","")).is_empty() and not act2_channels_on(fields.activation):
			continue
		if fields.channel == "crush":
			var surface := Rect2(raft.position - size * 0.5, size)
			var riding := absf(hull.end.y - surface.position.y) <= 3.0 and hull.end.x > surface.position.x and hull.position.x < surface.end.x
			if riding and not raft.has_meta("started_at"):
				raft.set_meta("started_at", elapsed)
			if raft.has_meta("started_at"):
				var time := elapsed - float(raft.get_meta("started_at"))
				var range_px: float = fields.range_px
				if time < 1.2:
					goal.y = origin.y - range_px * time / 1.2 * 0.76
				elif time < 3.6:
					goal.y = origin.y - range_px * 0.76
				elif time < 4.6:
					goal.y = origin.y - range_px * (0.76 + 0.24 * (time - 3.6))
				elif time < 6.0:
					goal.y = origin.y - range_px * (6.0 - time) / 1.4
				else:
					goal.y = origin.y
					raft.remove_meta("started_at")
		elif fields.channel == "gate_slide":
			var raised := act2_channels_on(str(fields.activation))
			goal.y = move_toward(raft.position.y, origin.y - (float(fields.range_px) if raised else 0.0), 92.0 * dt)
		elif fields.channel == "ferry" and fields.has("speed_px"):
			var speed := maxf(1.0, float(fields.speed_px))
			var wait := maxf(0.0, float(fields.get("wait_seconds", 1.45)))
			var travel := absf(float(fields.range_px)) / speed
			var phase := fposmod(elapsed, 2.0 * (travel + wait))
			var distance := clampf((phase - wait) * speed, 0.0, absf(float(fields.range_px)))
			if phase > travel + wait:
				distance = absf(float(fields.range_px)) - clampf((phase - travel - 2.0 * wait) * speed, 0.0, absf(float(fields.range_px)))
			goal.x = origin.x + distance * signf(float(fields.range_px))
		elif fields.channel == "ferry":
			var phase := fposmod(elapsed, 18.0)
			var t := clampf((phase - 3.0) / 6.0, 0.0, 1.0) if phase < 9.0 else 1.0 - clampf((phase - 12.0) / 6.0, 0.0, 1.0)
			goal.x = origin.x + t * float(fields.range_px)
		else:
			var surface := Rect2(raft.position - size * 0.5, size)
			var riding := absf(hull.end.y - surface.position.y) <= 3.0 and hull.end.x > surface.position.x and hull.position.x < surface.end.x
			if riding and GameKeys.held(KEY_E):
				raft.set_meta("started", true)
			if raft.get_meta("started", false):
				goal.y = move_toward(raft.position.y, origin.y - float(fields.range_px), 108.0 * dt)
		if fields.channel == "gate_slide" and goal.y >= raft.position.y:
			var swept := Rect2(goal - size * 0.5, size).merge(Rect2(raft.position - size * 0.5, size)).grow(-0.05)
			if swept.intersects(player.body_rect()):
				player._hurt(2, "crush")
			for crate in by_kind.get("Crate", []):
				var crate_size: Vector2 = crate.get_meta("size")
				if swept.intersects(Rect2(crate.position - crate_size * 0.5, crate_size)):
					crate.position = crate.get_meta("last_safe", crate.get_meta("origin"))
					crate.velocity = Vector2.ZERO
					player._box_slides.erase(crate)
		var displacement := goal - Vector2(raft.position)
		if displacement == Vector2.ZERO:
			continue
		var top: float = raft.position.y - size.y * 0.5
		for crate in by_kind.get("Crate", []):
			var crate_size: Vector2 = crate.get_meta("size")
			if absf(crate.position.y + crate_size.y * 0.5 - top) <= 2.0 and absf(crate.position.x - raft.position.x) <= (crate_size.x + size.x) * 0.5:
				crate.position += displacement
		raft.position = goal

func step_act2_acid(hull: Rect2, dt: float) -> bool:
	if settings.get("act2_lethal_acid", false):
		for pool: Rect2 in grid.acid_bounds:
			if hull.intersects(pool):
				player._change_health(0, "acid")
				player._die()
				return true
	for emitter in by_kind.get("Act2AcidDrop", []):
		var drop: Polygon2D = emitter.get_node("Drop")
		var local_time: float = elapsed + emitter.get_meta("offset")
		var cycle := floori(local_time / 3.2)
		if cycle != emitter.get_meta("cycle"):
			emitter.set_meta("cycle", cycle)
			emitter.set_meta("landed", false)
		var phase := fposmod(local_time, 3.2)
		drop.position.y = maxf(0.0, phase - 0.64) * 168.0
		var nozzle_halo := emitter.get_node_or_null("NozzleHalo") as Sprite2D
		if phase < 0.64:
			var charge := clampf((phase - 0.16) / 0.48, 0.0, 1.0)
			drop.visible = phase >= 0.16
			drop.scale = Vector2.ONE * lerpf(0.42, 1.12, charge)
			drop.modulate.a = lerpf(0.55, 1.0, charge)
			if nozzle_halo != null:
				nozzle_halo.modulate.a = lerpf(0.24, 0.48, charge)
			continue
		drop.scale = Vector2.ONE
		if nozzle_halo != null:
			nozzle_halo.modulate.a = 0.24
		if not emitter.get_meta("landed"):
			var at := drop.global_position
			var query := PhysicsRayQueryParameters2D.create(at - Vector2(0, 168.0 * dt + 2), at + Vector2(0,2), 1, [player.get_rid()])
			if not get_world_2d().direct_space_state.intersect_ray(query).is_empty():
				emitter.set_meta("landed", true)
			elif hull.intersects(Rect2(at - Vector2(3, 4), Vector2(6, 8))):
				player._hurt(2, "acid")
				return true
		drop.visible = not emitter.get_meta("landed")
		drop.modulate.a = 1.0
	return false

func _physics_process(dt: float) -> void:
	if not is_instance_valid(player) or exiting:
		return
	# The player ticks first. Releasing movement during the cut otherwise discards the
	# carried stride before it moves at all. Held input and recoil already moved the body.
	if arrival_velocity_x != 0.0:
		if player.is_physics_processing() and is_zero_approx(player.velocity.x) and is_zero_approx(player.get_position_delta().x):
			player.move_and_collide(Vector2(arrival_velocity_x * dt, 0.0))
		arrival_velocity_x = 0.0
	if visibility_mask != null:
		visibility_mask.material.set_shader_parameter("hero_center", player.body_rect().get_center())
	step_act2_phases()
	elapsed += dt
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - dt)
		if shrimp_flash_light != null and is_instance_valid(shrimp_flash_light):
			if flash_left <= 0.0:
				shrimp_flash_light.energy = 0.0
				shrimp_flash_light.enabled = false
			else:
				var age := FLASH_SECONDS - flash_left
				var expand := clampf(age / 0.06, 0.0, 1.0)
				var fade := smoothstep(0.0, FLASH_SECONDS, flash_left)
				shrimp_flash_light.energy = FLASH_PEAK_ENERGY * fade
				shrimp_flash_light.texture_scale = lerpf(2.8, 4.8, expand) * lerpf(0.55, 1.0, pow(fade, 0.4))
	var hull: Rect2 = player.body_rect()
	for bubble in by_kind.get("AeroBubble", []):
		if (bubble as Aero.AeroBubbleNode).tick(dt, player, hull) and water_fx != null:
			water_fx.disturb_at(bubble.position, 2.0, 34.0, 0.6)
	step_act2_controls(hull)
	record_crate_safe_positions()
	step_act2_platforms(hull, dt)
	if step_act2_acid(hull, dt):
		return
	if level.identifier == "A3_11" and elapsed > SHAFT_ENTRY_GRACE and Input.is_action_pressed("wr_up") and Rect2(160, 0, 32, 64).has_point(hull.get_center()):
		exiting = true
		travel.emit("A3_15", "from_A3_11", Vector2.UP, Vector2.ZERO)
		return
	if level.identifier == "A3_12" and player.velocity.y < 0.0:
		var mouth: Vector2 = spawns["from_A3_10"]
		var center := hull.get_center()
		if absf(center.x - mouth.x) <= 24.0 and center.y <= mouth.y + 16.0:
			exiting = true
			travel.emit("A3_10", "from_A3_12", Vector2.UP, Vector2(center.x - mouth.x, 0))
			return
	for door in by_kind.get("ExitDoor",[]):
		var size: Vector2 = door.get_meta("size")
		if not hull.intersects(Rect2(door.position - size * 0.5, size)):
			continue
		var f: Dictionary = door.get_meta("fields")
		var direction: Vector2 = DOOR_DIRECTIONS.get(str(f.direction).to_lower(), Vector2.ZERO)
		# Moving into the destination room cannot activate its return door.
		if direction != Vector2.ZERO and direction.dot(player.velocity) <= 0.0:
			continue
		# Commit an upward crossing once the body center enters the ceiling tile.
		# The leading edge alone can brush the trigger while a jump is still being aimed below it.
		if direction == Vector2.UP and hull.get_center().y > door.position.y + size.y * 0.5:
			continue
		if door == entry_shaft and elapsed < SHAFT_ENTRY_GRACE:
			continue
		if f.get("boss_return", false) and by_kind.get("Act3JellyBoss", []).any(func(part): return part.has_method("blocks_return") and part.blocks_return()):
			continue
		if f.has("blocked_by_gate_id"):
			var gate = entities.get(str(int(f.blocked_by_gate_id)))
			if not is_instance_valid(gate) or gate.get_meta("kind", "") != "Gate" or gate.collision_layer != 0:
				continue
		if f.has("second_gate_id"):
			var second_gate = entities.get(str(int(f.second_gate_id)))
			if not is_instance_valid(second_gate) or second_gate.collision_layer != 0:
				continue
		if f.target_room == "SEA" and final_anchor_closed():
			continue
		var offset := Vector2.ZERO
		if direction != Vector2.ZERO:
			offset = (Vector2(player.position) - Vector2(door.position)).slide(direction)
		exiting = true
		travel.emit(str(f.target_room), str(f.target_spawn), Vector2.ZERO if f.get("use_authored_spawn", false) else direction, offset)
		return
	for eye in by_kind.get("AbyssalEye",[]):
		eye.target = player if eye.position.distance_to(player.position) <= float(eye.get_meta("fields").radius_px) else null
	for jelly in by_kind.get("ElectricJelly", []):
		if not is_instance_valid(jelly):
			continue
		var jf: Dictionary = jelly.get_meta("fields")
		var origin: Vector2 = jelly.get_meta("origin")
		var axis_dir := Vector2.RIGHT if str(jf.get("axis", "y")).to_lower() == "x" else Vector2.UP
		var span := float(jf.get("range_px", 28.0)) * 0.5
		var spd := float(jf.get("speed", 1.3))
		var ph := float(jelly.get_meta("phase", 0.0))
		var knock: Vector2 = jelly.get_meta("knock", Vector2.ZERO)
		knock = knock.lerp(Vector2.ZERO, 1.0 - exp(-5.0 * dt))
		jelly.set_meta("knock", knock)
		var wave_s := sin(elapsed * spd + ph)
		jelly.position = origin + axis_dir * (wave_s * span) + knock
		var zap := maxf(0.0, float(jelly.get_meta("zap_left", 0.0)) - dt)
		jelly.set_meta("zap_left", zap)
		var art := jelly.get_node_or_null("Art") as Sprite2D
		if art != null:
			var periodic_arc := fmod(elapsed * spd + ph, TAU) > TAU - 0.35
			if zap > 0.0 or periodic_arc:
				art.texture = BiolumArt.jelly_texture(2)
			else:
				art.texture = BiolumArt.jelly_texture(1 if cos(elapsed * spd + ph) > 0.2 else 0)
		var dream := jelly.get_node_or_null("DreamAura") as Sprite2D
		if dream != null:
			var blend := 0.5 + 0.5 * sin(elapsed * 1.4 + ph)
			var col := Color(0.38, 0.92, 1.0).lerp(Color(0.78, 0.56, 1.0), blend)
			dream.modulate = Color(col.r, col.g, col.b, 0.34 + 0.12 * sin(elapsed * 2.6 + ph))
			dream.scale = Vector2.ONE * (0.68 + 0.10 * sin(elapsed * 1.8 + ph))
	for lure in by_kind.get("AnglerLure", []):
		if is_instance_valid(lure):
			var tip: Vector2 = (lure as AnglerLureNode).bulb_world_pos()
			if tip.distance_to(hull.get_center()) < 16.0 and absf(player.velocity.x) > 10.0:
				(lure as AnglerLureNode).kick(clampf(player.velocity.x * 0.015, -2.2, 2.2))
	for decor in by_kind.get("DecorProp", []):
		if not is_instance_valid(decor):
			continue
		if decor is SkullLanternFX:
			(decor as SkullLanternFX).step_lantern(dt)
		elif decor is PropFX.EchoConchFX:
			(decor as PropFX.EchoConchFX).step(dt, hull.get_center(), player.octopus_unlocked, special_collected, elapsed)
		elif decor is HoppingBeanFX:
			(decor as HoppingBeanFX).step_bean(dt, player, flash_left > 0.05)
		elif decor.has_meta("bio_art"):
			var always_lit := bool(decor.get_meta("bio_always_lit", false))
			var g := 1.0
			if not always_lit:
				var dist := (decor as Node2D).global_position.distance_to(hull.get_center())
				var target_g := clampf((116.0 - dist) / 48.0, 0.0, 1.0)
				g = move_toward(float(decor.get_meta("bio_glow", 0.0)), target_g, dt * 2.2)
			decor.set_meta("bio_glow", g)
			var pulse := 0.85 + 0.15 * sin(elapsed * 2.2 + (decor as Node2D).position.x * 0.1)
			(decor.get_meta("bio_art") as Sprite2D).modulate.a = g * (0.78 if always_lit else 0.62) * pulse
			(decor.get_meta("bio_halo") as Sprite2D).modulate.a = g * (0.34 if always_lit else 0.24) * pulse
	var main_scene := get_tree().current_scene
	if main_scene != null and main_scene.has_method("camera_world_rect"):
		var cam_rect: Rect2 = main_scene.camera_world_rect()
		var cam_panned: bool = (main_scene.camera_pan_offset as Vector2).length() > 16.0
		var single_screen := float(level.get("pxWid", 512)) <= cam_rect.size.x + 1.0 and float(level.get("pxHei", 288)) <= cam_rect.size.y + 1.0
		for eye in by_kind.get("GazeEye", []):
			if is_instance_valid(eye):
				var focus := cam_panned
				if is_aero():
					# A locked room has no camera pan. Hold still facing the eye to charge it.
					var delta: Vector2 = eye.position - hull.get_center()
					focus = player.is_on_floor() and absf(player.velocity.x) < 8.0 and delta.x * player.facing > 0
				(eye as CamPuzzle.GazeEyeNode).tick_gaze(cam_rect, focus, dt, hull.get_center(), single_screen or is_aero())
		for sgate in by_kind.get("ShyGate", []):
			if is_instance_valid(sgate):
				(sgate as CamPuzzle.ShyGateNode).tick_visibility(cam_rect, player)
	var toggle_actors: Array = by_kind.get("Crate", []) + by_kind.get("Salt", []) + by_kind.get("RollingUrchin", []) + by_kind.get("EchoMimic", [])
	var toggle_boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
	var toggle_mimics: Array = by_kind.get("EchoMimic", [])
	for ur in by_kind.get("RollingUrchin", []):
		if is_instance_valid(ur):
			(ur as Act1Eco.RollingUrchinNode).tick_urchin(dt, player)
	for ctrl in by_kind.get("Act5WindUrchin", []):
		if is_instance_valid(ctrl):
			ctrl.tick_controller(dt, player)
	for dp in by_kind.get("DarkPocket", []):
		if is_instance_valid(dp):
			(dp as Act1Eco.DarkPocketNode).tick_pocket(dt, player)
	for swarm in by_kind.get("GlowSwarm", []):
		if is_instance_valid(swarm):
			(swarm as GlowSwarmFX).tick_swarm(dt, player)
	for sw in by_kind.get("ToggleSwitch", []):
		if is_instance_valid(sw):
			(sw as TogglePuzzle.ToggleSwitchNode).tick_switch(dt, player, toggle_actors)
	for tb in by_kind.get("ToggleBlock", []):
		if is_instance_valid(tb):
			(tb as TogglePuzzle.ToggleBlockNode).tick_block(dt, player, toggle_boxes, toggle_mimics)
	for kc in by_kind.get("KeyChest", []):
		if is_instance_valid(kc):
			(kc as KeyChestFX.KeyChestNode).tick_chest(player, self)
	for kd in by_kind.get("KeyDoor", []):
		if is_instance_valid(kd):
			(kd as KeyChestFX.KeyDoorNode).tick_door(player, self)
	for i in range(active_keys.size() - 1, -1, -1):
		var k = active_keys[i]
		if not is_instance_valid(k):
			active_keys.remove_at(i)
		else:
			k.tick_key(dt, player)
	for bridge in by_kind.get("MirrorBridge", []) if brain_mirror == null else []:
		if not is_instance_valid(bridge):
			continue
		var b_size: Vector2 = bridge.get_meta("size", Vector2(32, 5))
		var b_top: float = bridge.position.y - b_size.y * 0.5
		var b_left: float = bridge.position.x - b_size.x * 0.5
		var on_bridge: bool = (
			player.is_on_floor()
			and absf(player.position.y - b_top) <= 3.5
			and player.position.x >= b_left - 5.0
			and player.position.x <= b_left + b_size.x + 5.0
		)
		var pulse := float(bridge.get_meta("step_pulse", 0.0))
		if on_bridge:
			var was_stepped := bool(bridge.get_meta("was_stepped", false))
			bridge.set_meta("step_foot_x", player.position.x)
			if not was_stepped:
				pulse = 1.0
				bridge.set_meta("was_stepped", true)
			else:
				pulse = maxf(pulse - dt * 1.4, 0.42)
		else:
			bridge.set_meta("was_stepped", false)
			pulse = maxf(0.0, pulse - dt * 2.8)
		bridge.set_meta("step_pulse", pulse)
	var my_px := mirror_y_px()
	for eye: LurkingEyeFX in by_kind.get("LurkingEye", []):
		eye.track(dt, to_local(player.global_position), my_px)
	if brain_mirror == null and not revealed and my_px >= 0.0 and player.position.y >= my_px:
		reveal()
	for spirit in by_kind.get("Spirit",[]):
		if spirit.overlaps_body(player) and spirit.get_meta("fields").is_mirror_reveal:
			reveal()
	for trigger in by_kind.get("WhaleGhostTrigger",[]):
		if trigger.overlaps_body(player):
			start_chase(trigger)
	for hold in by_kind.get("HoldoutGate",[]):
		if is_instance_valid(ghost) and hold.visible and hold.overlaps_body(player):
			var animal := str(hold.get_meta("fields").animal).to_lower()
			if animal in SPIRITS and player.get(animal+"_unlocked"):
				ghost.hold_boss()
				for spirit in by_kind.get("Spirit",[]):
					if str(spirit.get_meta("fields").animal).to_lower() == animal:
						spirit.get_node("Spirit").play(&"hold_boss")
				disable(hold)
	for salt: CharacterBody2D in by_kind.get("Salt", []):
		if salt.visible:
			var size: Vector2 = salt.get_meta("size")
			var bounds := Rect2(salt.position - size * 0.5, size)
			for acid in grid.acid_bounds:
				if bounds.intersects(acid, true):
					_dissolve_salt(salt)
					break
	for raft in by_kind.get("AcidRaft",[]):
		var f: Dictionary = raft.get_meta("fields")
		if f.get("vertical", false):
			var ch := str(f.channel)
			if salt_activation_times.has(ch):
				var rise := smoothstep(0.0, 1.5, elapsed - float(salt_activation_times[ch]))
				raft.position = Vector2(raft.get_meta("origin")) + Vector2.UP * absf(f.range_px) * rise
		elif salt_activation_times.has(str(f.channel)) or by_kind.get("Salt",[]).is_empty():
			raft.position = Vector2(raft.get_meta("origin")) + Vector2.RIGHT*sin(elapsed)*float(f.range_px)
	if instruments:
		instruments.tick(dt, player.body_rect())
	update_gates(dt)
	# Doors get first use of the post-movement hull before guarding unlinked edges.
	var half_width := hull.size.x * 0.5
	var x := clampf(player.position.x, half_width, float(level.pxWid) - half_width)
	if x != player.position.x:
		player.position.x = x
		player.velocity.x = 0.0
	var min_y := 0.0 if player.gravity_sign < 0.0 else hull.size.y
	if player.position.y < min_y:
		player.position.y = min_y
		player.velocity.y = maxf(player.velocity.y, 0.0)
	if player.position.y > float(level.pxHei)+24:
		player.reset_room()

func _plate_target(fields: Dictionary) -> String:
	if fields.linked_gate is Dictionary:
		return "gate:" + str(fields.linked_gate.entityIid)
	return "channel:" + str(fields.channel)

func _momentary_gate(gate: StaticBody2D) -> bool:
	return GateMode.momentary(gate, timed_plate_targets)

func _send_link(origin: Vector2, target: StaticBody2D, tint: Color, flash: bool) -> SwitchLink:
	var pulse := SwitchLink.new()
	pulse.setup(origin, target, tint, by_kind.get("DarkPocket", []))
	pulse.flash_source = flash
	add_child(pulse)
	gate_links.append(pulse)
	return pulse

func _signal_gates(origin: Vector2, channel: String, tint := SwitchLink.MINT) -> void:
	var first := true
	for gate in by_kind.get("Gate", []):
		var f: Dictionary = gate.get_meta("fields")
		if channels.has(channel) or not gate.visible or _momentary_gate(gate):
			continue
		if channel != str(f.channel) and channel not in str(f.get("required_channels", "")).split(",", false):
			continue
		_send_link(origin, gate, tint, first)
		first = false

func _signal_plate(plate: Area2D, feedback: bool) -> void:
	var key := _plate_target(plate.get_meta("fields"))
	var origin: Vector2 = plate.position + Vector2.DOWN * (plate.get_meta("size").y * 0.5 - 4)
	var first := true
	for gate in by_kind.get("Gate", []):
		var f: Dictionary = gate.get_meta("fields")
		if int(f.requires_plates) == 0 or key not in ["gate:" + str(gate.get_meta("iid")), "channel:" + str(f.channel)]:
			continue
		var sustained := _momentary_gate(gate)
		if not sustained and (not gate.visible or channels.has(str(f.channel)) or not feedback):
			continue
		var pulse := _send_link(origin, gate, SwitchLink.MINT, first and feedback)
		if gate.has_meta("plate_wiring"):
			gate.get_meta("plate_wiring").bind_pulse(plate, pulse)
			pulse.hide()
		if sustained:
			pulse.sustain(plate, feedback)
		first = false

func _on_return_lever(ch: String, world_pos: Vector2) -> void:
	_signal_gates(to_local(world_pos), ch, SwitchLink.AMBER)
	_unlock_channel(ch)

func _on_gaze_activated(ch: String, eye: Node2D = null) -> void:
	if ch.is_empty():
		return
	if eye != null:
		_signal_gates(eye.position, ch)
	channels[ch] = true
	_unlock_channel(ch)
	player.sound("switch_latch")

func update_gates(dt := 0.0, play_feedback := true) -> void:
	var counts := {}
	var boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
	if not channels.has("a2_11_crate_drop"):
		for c_box in by_kind.get("Crate", []):
			if not is_instance_valid(c_box) or c_box.collision_layer == 0:
				continue
			var cf: Dictionary = c_box.get_meta("fields", {})
			if str(cf.get("channel", "")) == "a2_11_crate_drop" and c_box.position.y >= float(level.get("pxHei", 288)) - 16.0:
				_unlock_channel("a2_11_crate_drop")
				if play_feedback:
					player.sound("hippo_push_box")
					pixel_burst(self, c_box.position, Color("#e8b878"), 120.0)
				disable(c_box)
				c_box.collision_mask = 0
				break
	for plate in by_kind.get("Plate",[]):
		var f: Dictionary = plate.get_meta("fields")
		var crate_only: bool = plate.has_meta("crate_only")
		var pressed := false
		for body in plate.get_overlapping_bodies():
			if crate_only:
				break
			if body is CamPuzzle.EchoMimicNode:
				if not f.get("accepts_echo", false) or (body.shy and body.in_sight()):
					continue
			# 同帧连续切房时 Area 可能还报告传送前的角色位置。
			if body == player:
				var extent: Vector2 = plate.get_meta("size")
				if not Rect2(plate.global_position - extent * 0.5, extent).grow(0.05).intersects(player.body_rect()):
					continue
			if body == player or body.is_in_group("bone_box") or body.is_in_group("echo_mimic") or body.is_in_group("rolling_urchin"):
				pressed = true
				break
		if not pressed:
			var size: Vector2 = plate.get_meta("size")
			var area := Rect2(plate.position - size * 0.5, size)
			for box in boxes:
				if _box_on_plate(box, area, crate_only):
					pressed = true
					break
			if not pressed:
				for cw in by_kind.get("CounterweightAnchor", []):
					if is_instance_valid(cw) and cw.collision_layer != 0:
						var cw_size: Vector2 = (cw as CounterweightPulley.AnchorNode).anchor_size
						var cw_rect := Rect2(cw.position - cw_size * 0.5, cw_size + Vector2(0.0, 2.0))
						if area.intersects(cw_rect):
							pressed = true
							break
		if not pressed and not crate_only:
			var pr := Rect2(plate.global_position - Vector2(8, 8), Vector2(16, 16))
			for ur in by_kind.get("RollingUrchin", []):
				if is_instance_valid(ur) and Rect2((ur as Node2D).global_position - Vector2(7, 7), Vector2(14, 14)).intersects(pr):
					pressed = true
					break
		var hold_seconds := 0.0 if plate.has_meta("gate_controls_hold") else float(f.get("hold_seconds", 0.0))
		var hold_left := 0.0
		if hold_seconds > 0.0:
			var previous := float(plate.get_meta("hold_left", 0.0))
			hold_left = hold_seconds if pressed else maxf(0.0, previous - dt)
			if play_feedback and not pressed and hold_left > 0.0 and hold_left <= 1.5 and ceilf(previous * 2) > ceilf(hold_left * 2):
				player.sound("plate_timer_tick")
			plate.set_meta("hold_left", hold_left)
		var instrument := plate.get_node_or_null("Keybed") as Node
		if instrument:
			instrument.contact(pressed,play_feedback)
		var down := pressed or hold_left > 0.0
		if hold_seconds > 0.0 and down:
			var pulse := 0.5 + 0.5 * cos((hold_seconds - hold_left) * TAU * 2.0)
			plate.get_node("Glow").self_modulate = Color(plate.get_meta("idle_glow",GLOW_COLORS.Plate)).lerp(ACTIVE_PLATE, 0.3 + 0.7 * pulse)
		if down != bool(plate.get_meta("down", false)):
			if down and play_feedback:
				player.sound("plate_press",-12.0 if instrument else 0.0)
			if down and not plate.has_node("WeightLink"):
				_signal_plate(plate, play_feedback)
			if down and str(f.get("channel", "")) == "a2_11_crate_drop" and not channels.has("a2_11_crate_drop"):
				var p_area := Rect2(plate.position - Vector2(plate.get_meta("size")) * 0.5, plate.get_meta("size"))
				for c_box in by_kind.get("Crate", []):
					if is_instance_valid(c_box) and c_box.collision_layer != 0 and p_area.intersects(_box_bounds(c_box)):
						_unlock_channel("a2_11_crate_drop")
						if play_feedback:
							pixel_burst(self, c_box.position, Color("#e8b878"), 120.0)
						disable(c_box)
						c_box.collision_mask = 0
						break
			plate.set_meta("down", down)
			if crate_only:
				plate.get_node("SignalMark").set_active(down)
			if plate.has_node("EchoStrip"):
				plate.get_node("EchoStrip").set_pressed(down)
			plate.get_node("Glow").self_modulate = ACTIVE_PLATE if down else plate.get_meta("idle_glow",GLOW_COLORS.Plate)
			if plate.has_meta("leaf_states"):
				plate.get_node("Art").texture = plate.get_meta("leaf_states")[int(down)]
			else:
				plate.get_node("Art").texture = PlateArt.texture(plate.get_meta("size").x, down)
		var link := plate.get_node_or_null("WeightLink") as WeightLink
		if link != null and not link.tick(down, dt, play_feedback, boxes):
			continue
		if down:
			var key := _plate_target(f)
			counts[key] = int(counts.get(key,0))+1
	# 先按本帧压板状态撤销或推进信号，再用同一个光点进度判定开门。
	var traveling := {}
	for i in range(gate_links.size() - 1, -1, -1):
		var pulse := gate_links[i]
		pulse.advance(dt)
		if pulse.is_queued_for_deletion():
			gate_links.remove_at(i)
		elif pulse.age < pulse.travel:
			traveling[pulse.target] = int(traveling.get(pulse.target, 0)) + 1
	for gate in by_kind.get("Gate",[]):
		var f: Dictionary = gate.get_meta("fields")
		var req_badge := str(f.get("requires_badge", ""))
		if not req_badge.is_empty():
			if gate.visible and (channels.has(str(f.channel)) or (badges_owned.has(req_badge) and (not is_instance_valid(player) or player.body_rect().get_center().distance_to(gate.position) <= 44.0))):
				if not channels.has(str(f.channel)):
					_unlock_channel(str(f.channel))
				disable(gate)
				if not play_feedback and gate.has_meta("slide_visual"):
					(gate.get_meta("slide_visual") as DoorGateFX.GateSlideVisual).snap_state()
				if play_feedback:
					player.sound("gate_open")
					pixel_burst(self, gate.position, Color("#ffe98a"), 86.0)
			continue
		var count := int(counts.get("gate:"+str(gate.get_meta("iid")),0))+int(counts.get("channel:"+str(f.channel),0))
		var required := int(f.requires_plates)
		var enough_plates := required > 0 and count >= required
		var momentary := _momentary_gate(gate)
		if f.get("gate_mode") == GateMode.TIMED:
			enough_plates = GateMode.timed_signal(gate, enough_plates, dt)
		var unlocked := channels.has(str(f.channel))
		if not unlocked and f.has("required_channels"):
			var inputs: PackedStringArray = f.required_channels.split(",",false)
			unlocked = not inputs.is_empty()
			for input in inputs:
				unlocked = unlocked and bool(channels.get(input.strip_edges(),false))
		var open_signal := enough_plates or unlocked
		if momentary and not open_signal and not gate.visible:
			gate.show()
			gate.collision_layer = 1
			if play_feedback:
				player.sound("teeth_snap")
				pixel_burst(self, gate.position + Vector2.DOWN * gate.get_meta("size").y * 0.5, Color.WHEAT, -36.0)
		elif gate.visible and open_signal:
			# 常开门收到完整输入即锁存，短踩或切房不会丢失解锁。
			if not momentary and not channels.has(str(f.channel)):
				_unlock_channel(str(f.channel))
			var pending := int(traveling.get(gate, 0))
			if pending > 0 and (required == 0 or count - pending < required):
				continue
			disable(gate)
			if not play_feedback and gate.has_meta("slide_visual"):
				(gate.get_meta("slide_visual") as DoorGateFX.GateSlideVisual).snap_state()
			if play_feedback:
				player.sound("gate_open")
				pixel_burst(self, gate.position, Color(0.81, 0.93, 0.87, 0.65), 86.0)

	for gate in by_kind.get("Gate", []):
		if gate.has_meta("plate_wiring"):
			gate.get_meta("plate_wiring").tick(dt, play_feedback)

	# 骨箱压板、回程拉杆或存档恢复都以同一扇门的解锁状态为准。
	for sw in by_kind.get("ToggleSwitch", []):
		if sw is LeverFX.Lever and sw.latching and sw.phase == 0 and channels.has(sw.channel):
			sw.set_phase(1)

func clear_at(feet: Vector2, size: Vector2) -> bool:
	var above_feet := size.y if brain_mirror == null or brain_mirror.side_at(feet.y) > 0.0 else 0.0
	var hull := Rect2(feet-Vector2(size.x/2,above_feet),size).grow(-0.035)
	if not Rect2(0,0,level.pxWid,level.pxHei).encloses(hull):
		return false
	for rect in grid.solids:
		if rect.intersects(hull):
			return false
	for kind in ["Crate","Gate","KeyDoor","HeavyAnchor","MirrorBridge","Salt","LoosePlug","AcidRaft","ToggleBlock"]:
		if kind == "MirrorBridge" and brain_mirror != null:
			if brain_mirror.bridge_overlaps(hull, feet.y):
				return false
			continue
		for body in by_kind.get(kind,[]):
			var box: Vector2 = body.get_meta("size")
			if body.collision_layer and Rect2(body.position-box/2,box).intersects(hull):
				return false
	return true

func doorway_spawn(id: String, from_room: String, direction: Vector2, offset: Vector2, size: Vector2) -> Vector2:
	if (level.identifier == "A3_15" and from_room == "A3_11") or (level.identifier == "A3_11" and from_room == "A3_15"):
		return safe_spawn(id, size)
	var marker: Vector2 = spawns[id] if spawns.has(id) else safe_spawn(id, size)
	var reference := marker
	var nearest := INF
	var return_door: Area2D
	var height := float(level.pxHei)
	var border := height if direction == Vector2.UP else 0.0
	var inverted_edge := brain_mirror != null and brain_mirror.side_at(border) < 0.0
	var outer_y := height - 2.0 if direction == Vector2.UP else size.y + 2.0
	if inverted_edge:
		outer_y -= size.y
	var border_y := outer_y - 12.0 if direction == Vector2.UP else outer_y
	var marker_open_border: bool = direction.y != 0.0 and id != "start" and (
		clear_at(Vector2(marker.x, outer_y), size) or clear_at(Vector2(marker.x, border_y), size)
	)
	for door: Area2D in by_kind.get("ExitDoor", []):
		var fields: Dictionary = door.get_meta("fields")
		if fields.target_room != from_room or DOOR_DIRECTIONS.get(str(fields.direction).to_lower()) != -direction:
			continue
		# 同一条墙面上有双井/单向井（marker 所在物理边界本身已开口）或双水平通道时，不串到隔壁口。
		var aperture: Vector2 = door.get_meta("size")
		if marker_open_border and absf(marker.x - door.position.x) > maxf(aperture.x * 0.5 + 8.0, 32.0):
			continue
		if direction.x != 0.0 and absf(marker.y - door.position.y) > maxf(aperture.y * 0.5 + 16.0, 40.0):
			continue
		var distance := marker.distance_squared_to(door.position)
		if distance < nearest:
			return_door = door
			reference = door.position
			nearest = distance
	if direction.y != 0.0:
		var mouth_width := 48.0
		if return_door != null:
			entry_shaft = return_door
			var lock_id := int(return_door.get_meta("fields").get("blocked_by_gate_id", -1))
			var lock_gate: Node = entities.get(str(lock_id))
			if lock_gate != null and lock_gate.get_meta("fields").get("open_on_puffer_entry", false) and lock_gate.visible:
				return safe_spawn(id, size)
			var mouth_size: Vector2 = return_door.get_meta("size")
			mouth_width = mouth_size.x
		var margin := maxf(0.0, (mouth_width - size.x) * 0.5)
		var mouth_x := reference.x + clampf(offset.x, -margin, margin)
		var heights := [outer_y]
		if direction == Vector2.UP:
			# A sill can intersect the hull at the bottom lip. Try its upper face.
			heights.append_array([border_y, float(level.pxHei) - 32.0])
		for y: float in heights:
			var first_clear: Variant = null
			for x: float in [mouth_x, reference.x, reference.x - margin, reference.x + margin]:
				var candidate := Vector2(x, y)
				if not clear_at(candidate, size):
					continue
				if direction != Vector2.UP or _shaft_has_headroom(candidate, size):
					return candidate
				if first_clear == null:
					first_clear = candidate
			if first_clear != null:
				return first_clear
		return safe_spawn(id, size)

	# Keep the whole hull inside the incoming aperture (also for an inflated player).
	var half_width := maxf(12.0, size.x * 0.5)
	var edge_x := half_width if direction.x > 0.0 else float(level.pxWid) - half_width
	var above_feet := 0.0 if brain_mirror != null and brain_mirror.side_at(reference.y + offset.y) < 0.0 else size.y
	var below_feet := size.y - above_feet
	var low := above_feet
	var high := height - below_feet
	if return_door != null:
		var door_size: Vector2 = return_door.get_meta("size")
		low = maxf(low, reference.y - door_size.y * 0.5 + above_feet)
		high = minf(high, reference.y + door_size.y * 0.5 - below_feet)
	var feet_y := clampf(reference.y + offset.y, low, high)
	for y: float in [feet_y, feet_y + 2.0, feet_y + 4.0, feet_y - 2.0, feet_y - 4.0, marker.y]:
		var feet := Vector2(edge_x, clampf(y, low, high))
		if clear_at(feet, size):
			return feet
	# A stepped lintel or floor can leave only part of the mouth open.
	if return_door != null:
		for y in range(ceili(low), floori(high) + 1):
			var feet := Vector2(edge_x, y)
			if clear_at(feet, size):
				return feet
	return safe_spawn(id, size)

# A wide mouth can narrow one tile above the lip. Prefer a lane the hero can rise through.
func _shaft_has_headroom(feet: Vector2, size: Vector2) -> bool:
	var rise := Rect2(feet - Vector2(size.x * 0.5, size.y + 48.0), size + Vector2(0, 48.0)).grow(-0.035)
	for body in grid.get_children():
		if body is StaticBody2D and body.has_meta("bounds") and not body.is_in_group("one_way"):
			if rise.intersects(body.get_meta("bounds")):
				return false
	return true

# Match the receiving shaft's first one-way landing within a normal jump/recoil's reach.
func shaft_rise_tiles(feet: Vector2, size: Vector2, spawn_id: String) -> float:
	var nearest := INF
	for solid: Rect2 in grid.solids:
		# The grid stores the four-pixel collision strip of a one-way plank.
		var rise := feet.y - solid.position.y
		if solid.size.y != 4.0 or rise <= 0 or rise > 5.0 * player.tile:
			continue
		if feet.x + size.x * 0.5 > solid.position.x and feet.x - size.x * 0.5 < solid.end.x:
			nearest = minf(nearest, rise)
	if is_inf(nearest):
		var marker: Vector2 = spawns.get(spawn_id, feet)
		nearest = feet.y - marker.y
	return clampf((nearest + 2.0) / player.tile, 3.0, 5.0)

func safe_spawn(id: String, size := Vector2(16,16)) -> Vector2:
	var origin: Vector2 = spawns.get(id,spawns.get("start",spawns.values().front() if not spawns.is_empty() else Vector2(8,16)))
	if clear_at(origin,size):
		return origin
	var nearest := origin
	var distance := INF
	for y in range(16,int(level.pxHei)+1,16):
		for x in range(8,int(level.pxWid),16):
			var point := Vector2(x,y)
			var cost := point.distance_squared_to(origin)
			if cost < distance and clear_at(point,size):
				nearest = point
				distance = cost
	return nearest

func final_anchor_closed() -> bool:
	for anchor in by_kind.get("HeavyAnchor",[]):
		if anchor.visible and anchor.get_meta("fields").is_final:
			return true
	return false

func set_backdrop_shader(mat: ShaderMaterial) -> void:
	EnvironmentFX.set_backdrop_shader(backdrop, mat)

func _update_orange_prompt() -> void:
	var near: Area2D = null
	var y_off := -14.0
	if is_instance_valid(player) and player.has_method("interaction_target"):
		var target: Node2D = player.interaction_target()
		if target != null and target == player.nearby_altar():
			near = target
			y_off = -float(near.get_meta("size", Vector2(32, 32)).y) * 0.5 - 10.0
		elif target == player.nearby_orange():
			near = target
	if near == null:
		if _orange_prompt != null:
			_orange_prompt.hide()
		return
	if _orange_prompt_tex == null or _orange_prompt_code != GameKeys.code(KEY_E):
		_orange_prompt_code = GameKeys.code(KEY_E)
		_orange_prompt_tex = preload("res://scripts/pixel_keycap_fx.gd").make_keycap_texture("E", Color("#ffe26d"))
	if _orange_prompt == null or not is_instance_valid(_orange_prompt):
		_orange_prompt = Sprite2D.new()
		_orange_prompt.name = "OrangeInteractPrompt"
		_orange_prompt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_orange_prompt.z_index = 22
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_orange_prompt.material = mat
		add_child(_orange_prompt)
	var bob := roundf(sin(float(Time.get_ticks_msec()) * 0.008) * 1.5)
	_orange_prompt.position = near.position + Vector2(0.0, y_off + bob)
	_orange_prompt.texture = _orange_prompt_tex
	_orange_prompt.show()
