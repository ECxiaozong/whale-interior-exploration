extends Node2D
signal travel(room_id: String, spawn_id: String, direction: Vector2, offset: Vector2)
signal observed(event: String, data: Dictionary)
signal channel_unlocked(channel: String)
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const Grid := preload("res://scripts/room_grid.gd")
const FX := preload("res://scripts/pixel_fx.gd")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const BiolumArt := preload("res://scripts/biolum_art.gd")
const CamPuzzle := preload("res://scripts/camera_puzzle_fx.gd")
const TogglePuzzle := preload("res://scripts/toggle_block_fx.gd")
const Act1Eco := preload("res://scripts/act1_ecology_fx.gd")
const DoorGateFX := preload("res://scripts/door_gate_fx.gd")
const LeverFX := preload("res://scripts/lever_fx.gd")
const WeightLink := preload("res://scripts/weight_link_fx.gd")
const BrainMirror := preload("res://scripts/brain_mirror_fx.gd")
const SoftCrate := preload("res://scripts/soft_crate_fx.gd")
const SwitchLink := preload("res://scripts/switch_link_fx.gd")
const KeyChestFX := preload("res://scripts/key_chest_fx.gd")
const ForegroundArchFX := preload("res://scripts/foreground_arch_fx.gd")
const SkullLanternFX := preload("res://scripts/skull_lantern_fx.gd")
const HoppingBeanFX := preload("res://scripts/hopping_bean_fx.gd")
const DarkOccluderFX := preload("res://scripts/dark_occluder_fx.gd")
const Aero := preload("res://scripts/frutiger_aero_fx.gd")
const CavernDecor := preload("res://scripts/cavern_decor.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const WaterFX := preload("res://scripts/interactive_water.gd")
const Ghost := preload("res://scripts/whale_ghost.gd")
const EYE := preload("res://assets/environment/parallax/act5_brain/abyss_eye.tscn")
const PROPS := preload("res://assets/environment/props/props_sheet.png")
const EXTRA_PROPS := preload("res://assets/environment/props/extra_props_decor_sheet.png")
const DOOR_DIRECTIONS := {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}
const SHAFT_ENTRY_GRACE := 0.18
const ACT_BACKDROP_COLORS := [
	Color("#040712"),
	Color("#040712"),
	Color("#050a08"),
	Color("#040812"),
	Color("#0a050b"),
	Color("#050612"),
	Color("#070812")
]
const BACKGROUNDS := [
	preload("res://assets/environment/parallax/act6_requiem/parallax.tscn"),
	preload("res://assets/environment/parallax/act1_mouth/parallax.tscn"),
	preload("res://assets/environment/parallax/act2_stomach/parallax.tscn"),
	preload("res://assets/environment/parallax/act3_lung/parallax.tscn"),
	preload("res://assets/environment/parallax/act4_heart/parallax.tscn"),
	preload("res://assets/environment/parallax/act5_brain/parallax.tscn"),
	preload("res://assets/environment/parallax/act6_requiem/parallax.tscn")
]
const PROP_KIND := {"Crate":"bone_crate","Plate":"bone_platform",
	"Salt":"salt","AcidRaft":"bone_platform","Orange":"orange","Altar":"altar_white","Spike":"fishbone",
	"LoosePlug":"spring_plug","HeavyAnchor":"rust_anchor","MirrorBridge":"bone_platform","PurpleCandle":"candle","HoldoutGate":"altar_blood"}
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
	"Plate": Color(0.30, 0.68, 0.57, 0.14),
	"Salt": Color(1.0, 0.91, 0.74, 0.16),
	"HeavyAnchor": Color(0.98, 0.76, 0.56, 0.16),
}
const CANDLE_RADIUS_TILES := 1.6
const UNLIT_CANDLE_SCALE := 0.48
const LIT_CANDLE := Color(0.78, 0.48, 1.0, 0.50)
const DARK_AMBIENT := Color(0.018, 0.024, 0.038)
const FLASH_AMBIENT := Color(0.84, 0.91, 0.96)
const FLASH_SECONDS := 0.60
const FLASH_PEAK_ENERGY := 2.65
const ACTIVE_PLATE := Color(0.40, 0.98, 0.77, 0.42)

class PropGlow extends Sprite2D:
	var phase := 0.0

	func _process(dt: float) -> void:
		phase = fmod(phase + dt * 2.2, TAU)
		modulate.a = 0.88 + 0.12 * sin(phase)

class AnglerLureNode extends Node2D:
	var stalk_px := 28.0
	var angle := 0.0
	var ang_vel := 0.0
	var phase := 0.0
	var bulb: Sprite2D

	func configure(length_px: float, glow_tex: ImageTexture, add_mat: CanvasItemMaterial, in_stomach: bool) -> void:
		stalk_px = clampf(length_px, 12.0, 72.0)
		phase = fmod(position.x * 0.07 + position.y * 0.03, TAU)
		z_index = 2
		var glow := PropGlow.new()
		glow.name = "Glow"
		glow.texture = glow_tex
		glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		glow.material = add_mat
		var glow_color := Atmosphere.STOMACH_LURE_LIGHT if in_stomach else Color(0.45, 1.0, 0.90)
		glow.self_modulate = Color(glow_color, 0.62)
		glow.scale = Vector2(36.0, 36.0) / glow_tex.get_size()
		add_child(glow)
		bulb = Sprite2D.new()
		bulb.name = "Art"
		bulb.texture = BiolumArt.lure_texture()
		bulb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if in_stomach:
			bulb.self_modulate = Color("#d5ffac")
		add_child(bulb)
		_sync_bulb()

	func kick(impulse: float) -> void:
		ang_vel = clampf(ang_vel + impulse, -3.5, 3.5)

	func bulb_world_pos() -> Vector2:
		return position + Vector2(sin(angle) * stalk_px, cos(angle) * stalk_px)

	func _sync_bulb() -> void:
		var tip := Vector2(roundf(sin(angle) * stalk_px), roundf(cos(angle) * stalk_px))
		if bulb != null:
			bulb.position = tip
		var glow := get_node_or_null("Glow") as Sprite2D
		if glow != null:
			glow.position = tip

	func _process(dt: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		var sway := sin(t * 1.35 + phase) * 0.08
		ang_vel += (-11.0 * (angle - sway) - 2.6 * ang_vel) * dt
		angle = clampf(angle + ang_vel * dt, -0.75, 0.75)
		_sync_bulb()
		queue_redraw()

	func _draw() -> void:
		var tip := Vector2(sin(angle) * stalk_px, cos(angle) * stalk_px)
		var steps := maxi(4, int(ceilf(stalk_px / 2.0)))
		for i in steps:
			var u := float(i) / float(steps)
			var bend := sin(u * PI) * angle * stalk_px * 0.22
			var pt := Vector2(roundf(tip.x * u + bend), roundf(tip.y * u))
			draw_rect(Rect2(pt, Vector2(1, 2)), Color("#1e4e59") if i < steps - 3 else Color("#4ec9bd"))

# 鲸魂以 Node2D 自行前进。只在配有回落闸的房间约束头部，仍沿用原追逐和受击逻辑。
class DesignNoteMarker extends Node2D:
	var box_size := Vector2(16, 16)

	func configure(sz: Vector2) -> void:
		box_size = sz
		z_index = 3

	func _draw() -> void:
		var o := -box_size * 0.5
		var w := roundi(box_size.x)
		var h := roundi(box_size.y)
		var c := Color(0.98, 0.78, 0.34, 0.52)
		var pin := Color(1.0, 0.90, 0.56, 0.75)
		for x in range(0, w, 4):
			var seg := minf(2.0, float(w - x))
			draw_rect(Rect2(o.x + x, o.y, seg, 1.0), c)
			draw_rect(Rect2(o.x + x, o.y + h - 1.0, seg, 1.0), c)
		for y in range(2, h - 1, 4):
			var seg := minf(2.0, float(h - 1 - y))
			draw_rect(Rect2(o.x, o.y + y, 1.0, seg), c)
			draw_rect(Rect2(o.x + w - 1.0, o.y + y, 1.0, seg), c)
		draw_rect(Rect2(-1.0, -1.0, 2.0, 2.0), pin)

class GateAwareGhost extends Ghost:
	var gates: Array[StaticBody2D] = []
	var head_bounds: Rect2

	func _ready() -> void:
		super._ready()
		# 合并张口、闭口各帧的头部边界，动画换帧时也不会探过门缝。
		var half := head.sprite_frames.get_frame_texture(head.animation, 0).get_size() * 0.5
		for animation in frames.values():
			for frame in animation.frames:
				var r: Array = frame.hurtbox_rect
				var box := Rect2(half.x - r[0] - r[2], r[1] - half.y, r[2], r[3])
				head_bounds = head_bounds.merge(box) if head_bounds.has_area() else box

	func _chase(feet: Vector2, dt: float) -> void:
		var previous_x := global_position.x
		super._chase(feet, dt)
		for gate in gates:
			if gate.collision_layer == 0:
				continue
			var size: Vector2 = gate.get_meta("size")
			var barrier := Rect2(gate.global_position - size * 0.5, size)
			var head_box := global_transform * head_bounds
			if not barrier.intersects(head_box):
				continue
			if previous_x <= barrier.position.x:
				global_position.x -= head_box.end.x - barrier.position.x
			elif previous_x >= barrier.end.x:
				global_position.x += barrier.end.x - head_box.position.x

var precise_wall_texture: Texture2D
var brain_mirror: BrainMirror
var phase_rules: RefCounted
var well_rules: RefCounted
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
var spawns := {}
var channels := {}
var salt_activation_times := {}
var timed_plate_targets := {}
var gate_links: Array[SwitchLink] = []
var prop_defs: Dictionary
var _spike_ink: CanvasItemMaterial
var ghost: Ghost
var elapsed := 0.0
var exiting := false
var entry_shaft: Area2D
var revealed := false
var collected: Dictionary
var special_collected := {}
var toggle_phases := {}
var active_keys: Array = []

var act2_phase_values := {}
var act2_phase_key_down := false
const ACT2_PHASE_COLORS := {"orange": Color("#c99567"), "cyan": Color("#77bcb5"), "violet": Color("#ae91ca"), "red": Color("#c68189")}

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
			if info.get("interact_nearby", false) and Input.is_physical_key_pressed(KEY_E) and trigger.position.distance_to(hull.get_center()) <= 24.0:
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
			plate_art.color = Color("#dce8a1") if active else ACT2_PHASE_COLORS.get(info.channel,Color("#c39b70"))
		if active != act2_phase_values.get(info.channel, false):
			act2_phase_values[info.channel] = active
			if well_rules != null and info.channel == "well_gate":
				if active:
					well_rules.gate_opened()
				else:
					well_rules.opened_at = -1.0
					well_rules.gate_clock = 2.35
					well_rules.ejecting = false
			changed = true
	if changed:
		update_act2_phases()

func step_act2_phases() -> void:
	if not by_kind.has("Act2PhaseLever"):
		return
	var pressed := Input.is_physical_key_pressed(KEY_E)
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
	if phase_rules != null:
		phase_rules.restore()
		phase_rules = null
	if well_rules != null:
		well_rules.restore()
		well_rules = null
	act2_phase_values.clear()
	act2_phase_key_down = false
	entry_shaft = null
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
	if is_aero():
		aero_fx = Aero.new()
		aero_fx.setup(room_size, settings.aero_tier, str(data.identifier))
		add_child(aero_fx)
	else:
		var act_idx := clampi(int(settings.act), 0, BACKGROUNDS.size() - 1)
		var fill := ColorRect.new()
		fill.z_index = -40
		fill.color = ACT_BACKDROP_COLORS[act_idx]
		fill.position = Vector2(-160, -160)
		fill.size = Vector2(float(data.pxWid) + 320.0, float(data.pxHei) + 320.0)
		add_child(fill)
		backdrop = BACKGROUNDS[act_idx].instantiate()
		if backdrop.has_node("Gaze"):
			backdrop.get_node("Gaze").free() # The editable Entities layer supplies this eye.
		var repeats := maxi(4, ceili(float(data.pxWid) / 320.0) + 2)
		for child in backdrop.get_children():
			if child is Parallax2D:
				child.scroll_scale.y = 1.0
				child.repeat_times = repeats
				if act_idx == 1 and child.name in ["Far", "Mid"]:
					child.repeat_size = Vector2(320.0, 180.0)
		add_child(backdrop)
	grid = Grid.new()
	grid.aero_tier = settings.aero_tier if is_aero() else 0
	grid.broken_cells = broken_cells
	add_child(grid)
	for layer in data.layerInstances:
		if layer.__identifier in ["Terrain","Fluids","FakeWall"]:
			if settings.get("precise_geometry_art", false):
				layer = layer.duplicate()
				layer["visual_only"] = true
			grid.configure(layer)
		elif layer.__identifier == "Entities":
			var offset := Vector2(layer.get("__pxTotalOffsetX",0),layer.get("__pxTotalOffsetY",0))
			for ent in layer.entityInstances:
				make_entity(ent,offset)

	if BrainMirror.enabled(settings, by_kind.get("ToggleSwitch", [])):
		brain_mirror = BrainMirror.new()
		add_child(brain_mirror)
		brain_mirror.setup(self, player)

	if by_kind.has("ToggleBlock") and by_kind.get("EchoMimic", []).any(func(m): return m.shy):
		grid.reveal_sight_grates(by_kind.ToggleBlock)

	# 计时压板全部登记后再选择门贴图，和碰撞判定共用同一条规则。
	for gate: StaticBody2D in by_kind.get("Gate", []):
		if is_aero():
			var glass := Aero.GlassGate.new()
			glass.name = "Art"
			glass.extent = gate.get_meta("size")
			glass.z_index = 2
			gate.add_child(glass)
		else:
			var art := DoorGateFX.BoneGateFX.new()
			art.name = "Art"
			art.configure(gate.get_meta("size"), _momentary_gate(gate))
			gate.add_child(art)
			for pocket in by_kind.get("DarkPocket", []):
				if pocket.room_rect().has_point(gate.position):
					art.bind_pocket(pocket)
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

	if settings.get("precise_geometry_art", false):
		grid.visible = false
	# Grid preallocates both layers, including when a room omits an empty layer.
	for tiles in [grid.terrain, grid.fluids]:
		if tiles.get_parent() == null:
			grid.add_child(tiles)
	if is_aero():
		grid.apply_aero_palette()
	else:
		grid.apply_act_cavern_palette(int(settings.act), by_kind.has("DarkPocket"))
	if not grid.water_pools.is_empty():
		grid.fluids.modulate.a = 0.20
		water_fx = WaterFX.new()
		water_fx.setup(grid.water_pools, player, Aero.WATER if is_aero() else {})
		add_child(water_fx)
		if int(settings.act) == 2:
			for cell in grid.fluids.get_used_cells():
				if grid.fluids.get_cell_source_id(cell) == 1 and grid.fluids.get_cell_atlas_coords(cell) == Vector2i(0,1):
					grid.fluids.erase_cell(cell)
	if not is_aero():
		cavern_decor = CavernDecor.new()
		cavern_decor.setup(grid, player, int(settings.act), Vector2(float(data.pxWid), float(data.pxHei)), self)
		add_child(cavern_decor)
		if settings.get("precise_geometry_art", false):
			cavern_decor.visible = false
		atmosphere = Atmosphere.new()
		atmosphere.setup(self, player, int(settings.act), bool(settings.dark_room), Vector2(float(data.pxWid), float(data.pxHei)))
	if dark_canvas != null and not is_aero():
		dark_occluders = DarkOccluderFX.new()
		dark_occluders.setup(grid)
		add_child(dark_occluders)
		shrimp_flash_light = PointLight2D.new()
		shrimp_flash_light.name = "ShrimpFlashLight"
		shrimp_flash_light.texture = Atmosphere.light_texture()
		shrimp_flash_light.color = Color("#b8f7ff")
		shrimp_flash_light.energy = 0.0
		shrimp_flash_light.texture_scale = 2.8
		shrimp_flash_light.blend_mode = Light2D.BLEND_MODE_ADD
		shrimp_flash_light.shadow_enabled = true
		shrimp_flash_light.shadow_color = Color(0.01, 0.015, 0.025, 0.94)
		shrimp_flash_light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
		shrimp_flash_light.shadow_filter_smooth = 1.0
		shrimp_flash_light.enabled = false
		add_child(shrimp_flash_light)
	visibility_mask = null
	var sight_radius := float(settings.get("sight_radius_tiles", 0.0))
	if dark_canvas != null and sight_radius > 0.0:
		visibility_mask = ColorRect.new()
		visibility_mask.name = "DarkRoomVisibility"
		visibility_mask.size = Vector2(float(data.pxWid), float(data.pxHei))
		visibility_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_mask.z_index = 100
		var sight_material := ShaderMaterial.new()
		sight_material.shader = preload("res://scripts/dark_room_visibility.gdshader")
		sight_material.set_shader_parameter("room_size", visibility_mask.size)
		sight_material.set_shader_parameter("radius_px", sight_radius * player.tile)
		sight_material.set_shader_parameter("hero_center", player.body_rect().get_center())
		visibility_mask.material = sight_material
		add_child(visibility_mask)
		dark_canvas.color = Color.WHITE
		for candle in by_kind.get("PurpleCandle", []):
			if candle.get_meta("lit", false):
				visibility_mask.visible = false

	if settings.get("exit_beacon", false) == true:
		for door in by_kind.get("ExitDoor", []):
			var beacon := ColorRect.new()
			beacon.name = "ExitBeacon"
			beacon.size = Vector2(18, 26)
			beacon.position = door.position - beacon.size * 0.5
			beacon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			beacon.z_index = 101
			var beacon_material := ShaderMaterial.new()
			beacon_material.shader = preload("res://scripts/exit_beacon.gdshader")
			beacon.material = beacon_material
			add_child(beacon)

	if atmosphere != null:
		add_child(atmosphere)
	update_act2_phases()
	if settings.get("well_reference", false):
		well_rules = preload("res://scripts/well_crossing.gd").new()
		well_rules.setup(self)
	if settings.get("phase_reference", false):
		phase_rules = preload("res://scripts/phase_corridor.gd").new()
		phase_rules.setup(self)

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
		"AcidRaft":
			node = AnimatableBody2D.new()
			size.x = maxf(32,size.x)
			size.y = minf(6,size.y)
		"AbyssalEye":
			node = EYE.instantiate()
		"DecorProp":
			var sp_name := str(f.sprite)
			var is_foreground := bool(f.get("foreground", false)) or sp_name in ["fg_pillar", "fg_bridge"]
			if sp_name == "skull_lantern":
				var sl := SkullLanternFX.new()
				sl.configure(pos, str(f.get("patrol_axis", "x")), float(f.get("patrol_px", 96.0)),
					float(f.get("patrol_speed", 0.85)), Atmosphere.light_texture(), additive_material())
				node = sl
			elif sp_name == "hopping_bean":
				var bean := HoppingBeanFX.new()
				bean.configure(pos, Atmosphere.light_texture(), additive_material())
				node = bean
			elif sp_name in ["fg_pillar", "fg_bridge"]:
				var fg := ForegroundArchFX.new()
				fg.z_index = 6 if is_foreground else -2
				fg.configure(sp_name, size, int(settings.get("act", 1)), pos)
				node = fg
			else:
				node = Node2D.new()
				node.z_index = 6 if is_foreground else -2
				var extra_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/environment/props/extra_props_decor_sheet.json"))
				if extra_doc is Dictionary and extra_doc.get("sprites", {}).has(sp_name):
					var box: Array = extra_doc.sprites[sp_name]
					var art := Sprite2D.new()
					art.texture = EXTRA_PROPS
					art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					art.region_enabled = true
					art.region_rect = Rect2(box[0], box[1], box[2], box[3])
					art.scale = size / Vector2(box[2], box[3])
					if sp_name in ["shrine_pillar", "ribcage_arch", "moving_platform_l", "moving_platform_m", "moving_platform_r", "depth_ruler", "bone_gate", "human_skeleton"]:
						var bone_mat := Grid.bone_palette_material(int(settings.get("act", 1)))
						if bone_mat != null:
							art.material = bone_mat
					if sp_name.begins_with("mural_"):
						art.modulate = Color(0.50, 0.62, 0.76, 0.70)
					elif is_foreground:
						art.modulate = Color(0.66, 0.72, 0.76, 1.0)
					node.add_child(art)
					if sp_name == "glow_anemone":
						# 感应式深海微光：默认走近（<=116px）才苏醒；勾选 always_lit 时全屏保持柔和常亮路标。
						var always_lit := bool(f.get("always_lit", false))
						var bio_art := Sprite2D.new()
						bio_art.texture = EXTRA_PROPS
						bio_art.region_enabled = true
						bio_art.region_rect = art.region_rect
						bio_art.scale = art.scale
						var bio_mat := CanvasItemMaterial.new()
						bio_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
						bio_art.material = bio_mat
						bio_art.modulate = Color(0.45, 0.92, 0.96, 0.62 if always_lit else 0.0)
						var halo := Sprite2D.new()
						halo.texture = Atmosphere.light_texture()
						halo.scale = Vector2(0.28, 0.28) if always_lit else Vector2(0.24, 0.24)
						var halo_mat := CanvasItemMaterial.new()
						halo_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
						halo_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
						halo.material = halo_mat
						halo.modulate = Color(0.28, 0.88, 0.94, 0.28 if always_lit else 0.0)
						node.add_child(halo)
						node.add_child(bio_art)
						node.set_meta("bio_art", bio_art)
						node.set_meta("bio_halo", halo)
						node.set_meta("bio_always_lit", always_lit)
						node.set_meta("bio_glow", 1.0 if always_lit else 0.0)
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
			elif mode.is_empty():
				sw = TogglePuzzle.ToggleSwitchNode.new()
			else:
				sw = LeverFX.Lever.new()
				(sw as LeverFX.Lever).latching = mode == "unlock"
			var sw_ch := str(f.get("channel", "default"))
			if sw_ch == "":
				sw_ch = "default"
			var sw_ph := int(toggle_phases.get(sw_ch, 0))
			sw.configure(sw_ch, sw_ph)
			if mode == "unlock":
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
			var texture := Aero.key_door_texture() if is_aero() else KeyChestFX.door_texture()
			kd.configure(str(f.get("channel", "key_1")), size, texture)
			node = kd
		_:
			node = Area2D.new()
	node.name = kind + "_" + str(e.iid)
	node.position = pos
	node.set_meta("origin",pos)
	node.set_meta("kind",kind)
	node.set_meta("iid",e.iid)
	node.set_meta("fields",f)
	if kind == "Orange" and f.get("visible_through_wall", false):
		node.z_index = 3
	node.set_meta("size",size)
	entities[e.iid] = node
	if not by_kind.has(kind):
		by_kind[kind] = []
	by_kind[kind].append(node)
	if node is CollisionObject2D and kind not in ["RollingUrchin", "KeyDoor", "EchoMimic"]:
		var col_size := size
		var col_offset := Vector2.ZERO
		if kind in ["Crate", "Salt"]:
			col_size = _box_bounds(node).size
		elif kind == "Spike":
			var hitbox := spike_hitbox(size, str(f.direction))
			col_size = hitbox.size
			col_offset = hitbox.offset
		Grid.collision(node, col_size, col_offset, kind in ["MirrorBridge", "AcidRaft"])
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
	if kind in ["Act2Solid", "Act2AcidPool", "Act2PhaseBlock", "Act2Platform", "Act2Control"]:
		var art := Polygon2D.new()
		art.name = "MechanismArt"
		var half := size / 2
		art.polygon = PackedVector2Array([Vector2(-half.x,-half.y),Vector2(half.x,-half.y),half,Vector2(-half.x,half.y)])
		art.color = Color("#4b3442") if kind == "Act2Solid" else Color("#91b95c") if kind == "Act2AcidPool" else ACT2_PHASE_COLORS.get(f.channel, Color("#c39b70"))
		if kind == "Act2Solid":
			grid.solids.append(Rect2(pos-size*0.5,size))
			if settings.get("textured_solid_art",settings.get("precise_geometry_art",false)):
				if precise_wall_texture == null:
					var source_atlas := Grid.TILESET.get_source(0) as TileSetAtlasSource
					precise_wall_texture = ImageTexture.create_from_image(source_atlas.texture.get_image().get_region(Rect2i(0,0,16,16)))
				art.texture = precise_wall_texture
				art.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				art.uv = PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])
				art.color = Color("#a9bdad")
			art.visible = f.get("show_art", true)
			var edge := Line2D.new()
			edge.points = PackedVector2Array([Vector2(-half.x,-half.y), Vector2(half.x,-half.y)])
			edge.width = 1.0
			edge.default_color = Color("#a87e83")
			edge.visible = f.get("show_art", true)
			node.add_child(edge)
		elif kind == "Act2AcidPool":
			node.add_to_group("acid")
			grid.acid_bounds.append(Rect2(pos-size*0.5,size))
		node.add_child(art)
	elif kind == "Act2AcidDrop":
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var nozzle := Sprite2D.new()
		nozzle.name = "Nozzle"
		nozzle.texture = EXTRA_PROPS
		nozzle.region_enabled = true
		nozzle.region_rect = Rect2(0, 16, 16, 16)
		nozzle.position = Vector2(0, -1)
		nozzle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		nozzle.material = unshaded
		nozzle.modulate = Color("#c8f66c")
		node.add_child(nozzle)
		var nozzle_halo := Sprite2D.new()
		nozzle_halo.name = "NozzleHalo"
		nozzle_halo.texture = Atmosphere.light_texture()
		nozzle_halo.scale = Vector2(0.24, 0.24)
		nozzle_halo.position = Vector2(0, 2)
		nozzle_halo.material = add_mat
		nozzle_halo.modulate = Color(0.62, 1.0, 0.22, 0.26)
		node.add_child(nozzle_halo)
		if f.has("mount_y"):
			var pipe := Line2D.new()
			pipe.points = PackedVector2Array([Vector2(0, float(f.mount_y)-pos.y),Vector2(0,-5)])
			pipe.width = 2
			pipe.default_color = Color("#9f9262")
			node.add_child(pipe)
		var drop := Polygon2D.new()
		drop.name = "Drop"
		drop.polygon = PackedVector2Array()
		drop.color = Color.TRANSPARENT
		var drop_halo := Sprite2D.new()
		drop_halo.texture = Atmosphere.light_texture()
		drop_halo.scale = Vector2(0.26, 0.26)
		drop_halo.material = add_mat
		drop_halo.modulate = Color(0.74, 1.0, 0.24, 0.42)
		drop.add_child(drop_halo)
		var drop_art := Sprite2D.new()
		drop_art.texture = EXTRA_PROPS
		drop_art.region_enabled = true
		drop_art.region_rect = Rect2(16, 16, 16, 16)
		drop_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		drop_art.material = unshaded
		drop_art.modulate = Color("#e8ff64")
		drop.add_child(drop_art)
		node.add_child(drop)
		node.set_meta("offset", float(int(e.iid) % 5) * 0.47)
		node.set_meta("cycle", -1)
		node.set_meta("landed", false)
	elif kind == "Act2PhaseLever":
		var arm := Line2D.new()
		arm.name = "Arm"
		arm.points = PackedVector2Array([Vector2(0,5),Vector2(-5,-6)])
		arm.width = 2
		arm.default_color = ACT2_PHASE_COLORS.get(f.channel, Color.WHITE)
		node.add_child(arm)
	add_child(node)
	if PROP_KIND.has(kind):
		prop(node,PROP_KIND[kind],str(f.get("direction","")).to_lower() if kind == "Spike" else "",size)
	if kind == "Crate" and f.get("surface", "hard_rough") != "hard_rough":
		SoftCrate.new().bind_box(node, size, f.surface)
	if GLOW_COLORS.has(kind):
		attach_glow(node, kind, size)
	match kind:
		"Gate":
			node.set_meta("surface","hard_rough")
		"HeavyAnchor","Crate":
			node.set_meta("surface",f.get("surface", "hard_rough") if kind == "Crate" else "hard_rough")
		"Orange":
			node.add_to_group("orange")
			if f.get("hide_until_discovered",false):
				node.hide()
				node.set_meta("discovered",false)
			if collected.has(f.orange_id):
				disable(node)
		"SpecialOrange":
			var variant := SpecialArt.clamp_variant(int(f.get("variant", 1)))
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
			sprite.sprite_frames = SPIRITS.get(str(f.animal).to_lower(),SPIRITS.shrimp)
			sprite.name = "Spirit"
			node.add_child(sprite)
			sprite.play(&"idle")
		"MirrorBridge":
			# 镜中隐形桥：空中常隐且单向碰撞常开，水下由 MirrorBridgeOverlay 沿 mirror_y 轴对称绘制发光倒影
			node.collision_layer = 1
			node.set_meta("step_pulse", 0.0)
			node.set_meta("step_foot_x", pos.x)
			node.set_meta("was_stepped", false)
			var mb_art := node.get_node_or_null("Art")
			if mb_art != null:
				mb_art.visible = false
		"ExitDoor":
			var d_art := DoorGateFX.DoorwayPortalFX.new()
			d_art.name = "Art"
			var d_vec: Vector2 = DOOR_DIRECTIONS.get(str(f.direction).to_lower(), Vector2.RIGHT)
			d_art.configure(size, d_vec)
			node.add_child(d_art)
		"Plate":
			if float(f.get("hold_seconds", 0.0)) > 0.0:
				timed_plate_targets[_plate_target(f)] = true
			_setup_plate_art(node, size)
			var art := node.get_node("Art") as Sprite2D
			var idle_glow: Color = GLOW_COLORS.Plate
			idle_glow.a = clampf(float(f.get("glow_strength",idle_glow.a)),0.0,1.0)
			node.set_meta("idle_glow",idle_glow)
			var plate_glow := node.get_node("Glow") as Sprite2D
			plate_glow.self_modulate = idle_glow
			if f.has("glow_strength"):
				plate_glow.scale = Vector2(size.x+20.0,14.0)/plate_glow.texture.get_size()
			if f.get("high_visibility",false):
				art = node.get_node("Art") as Sprite2D
				node.z_index = 20
				var bright_material := CanvasItemMaterial.new()
				bright_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				art.material = bright_material
				art.scale = Vector2(maxf(20.0,size.x)/16.0,1.0)
				art.position.y = size.y*.5-8.0
				art.modulate = Color("#ffe26d")
				idle_glow = Color(1.0,.78,.14,.9)
				node.set_meta("idle_glow",idle_glow)
				plate_glow.self_modulate = idle_glow
				plate_glow.scale = Vector2(42,24)/plate_glow.texture.get_size()
				var bright_add := CanvasItemMaterial.new()
				bright_add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				bright_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				plate_glow.material = bright_add
				var rim := Line2D.new()
				rim.name = "PlateRim"
				rim.points = PackedVector2Array([Vector2(-10,2),Vector2(-10,-4),Vector2(10,-4),Vector2(10,2),Vector2(-10,2)])
				rim.width = 1.0
				rim.default_color = Color("#fff2a0")
				rim.material = bright_material
				node.add_child(rim)

static var _plate_textures: Array[ImageTexture] = []

static func _plate_tex(pressed: bool) -> ImageTexture:
	if _plate_textures.is_empty():
		var rim := Color("#070c1a")
		var base_d := Color("#16264a")
		var base_m := Color("#2e4f82")
		var base_h := Color("#5488b8")
		var pad_hi := Color("#e8f8ff")
		var pad_mid := Color("#8bc2de")
		var pad_sh := Color("#3a5c8a")
		var amb_hi := Color("#fff4b8")
		var amb_m := Color("#f2b844")
		var amb_d := Color("#b86c1c")
		var cya_hi := Color("#e6fff8")
		var cya_m := Color("#4ce8c8")
		var cya_d := Color("#1a8c7c")
		for state in 2:
			var is_down := state == 1
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			# 1. 底座（紧贴格子最底行 y=13..15，彻底消除悬空！）
			for x in range(0, 16):
				img.set_pixel(x, 15, rim)
				img.set_pixel(x, 14, base_m if (x >= 1 and x <= 14) else rim)
				img.set_pixel(x, 13, base_h if (x >= 2 and x <= 13) else (base_d if (x == 1 or x == 14) else rim))
			# 2. 踏板本体（未踩抬起在 y=9..12，踩下物理压沉 2px 到 y=11..13）
			var py := 11 if is_down else 9
			for x in range(2, 14):
				img.set_pixel(x, py, pad_hi if (x >= 3 and x <= 12) else pad_mid)
				img.set_pixel(x, py + 1, pad_mid if (x >= 3 and x <= 12) else pad_sh)
				img.set_pixel(x, py + 2, rim)
			img.set_pixel(1, py + 1, rim)
			img.set_pixel(14, py + 1, rim)
			if not is_down:
				# 抬起态可见底部压缩槽暗影，一眼看出“可踩下”
				for x in range(3, 13):
					img.set_pixel(x, 12, base_d if (x % 3 != 0) else rim)
			# 3. 中央锁芯宝石（未踩暖琥珀金呼应骨锁门，踩下亮起荧光青绿！）
			var gh := cya_hi if is_down else amb_hi
			var gm := cya_m if is_down else amb_m
			var gd := cya_d if is_down else amb_d
			for x in range(6, 10):
				img.set_pixel(x, py, gh if (x == 7 or x == 8) else gm)
				img.set_pixel(x, py + 1, gm if (x == 7 or x == 8) else gd)
			img.set_pixel(5, py, rim)
			img.set_pixel(10, py, rim)
			_plate_textures.append(ImageTexture.create_from_image(img))
	return _plate_textures[1 if pressed else 0]

func _setup_plate_art(node: Node2D, size: Vector2) -> void:
	var art := node.get_node("Art") as Sprite2D
	art.texture = _plate_tex(false)
	art.region_enabled = false
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.scale = Vector2(maxf(1.0, size.x / 16.0), 1.0)
	art.position = Vector2(0.0, size.y * 0.5 - 8.0)

func prop(node: Node2D, id: String, state: String, size: Vector2) -> void:
	var rect := prop_rect(id, state)
	var art := Sprite2D.new()
	art.name = "Art"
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
	elif kind == "Plate":
		glow.position.y = 0.32 * size.y
		glow.scale.y *= 0.44
	# Draw the halo behind the prop art, on the same side of the terrain.
	node.add_child(glow)
	node.move_child(glow, 0)

func mark_special_collected(node: Area2D) -> void:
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

# 仅存值，按房间内稳定的实体编号匹配，绝不持有旧房节点。
func snapshot_puzzle() -> Dictionary:
	var state := {}
	for kind in ["Crate", "Salt", "KeyChest", "KeyDoor"]:
		for node in by_kind.get(kind, []):
			var id = node.get_meta("iid")
			if kind in ["Crate", "Salt"]:
				state[id] = {"kind": kind, "origin": node.get_meta("origin"), "position": node.position}
				if brain_mirror != null and kind == "Crate":
					state[id]["gravity_sign"] = node.get_meta("gravity_sign")
			elif (kind == "KeyChest" and node.opened) or (kind == "KeyDoor" and node.unlocked):
				state[id] = {"kind": kind, "channel": node.channel}
	return state

func restore_puzzle(state: Dictionary) -> void:
	for id in state:
		var record: Dictionary = state[id]
		var node = entities.get(id)
		if node == null or node.get_meta("kind") != record.kind:
			continue
		if record.kind in ["Crate", "Salt"]:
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
	for kind in ["Gate", "LoosePlug", "HeavyAnchor", "PurpleCandle", "KeyChest", "KeyDoor"]:
		# 旧祭坛记录只有频道，本局已有快照时按实体逐个恢复。
		if not restore_key_channels and kind in ["KeyChest", "KeyDoor"]:
			continue
		for node in by_kind.get(kind, []):
			var fields: Dictionary = node.get_meta("fields")
			if not fields.has("channel"):
				continue
			var ch := str(fields.channel)
			if (kind == "Gate" and _momentary_gate(node)) or not unlocked.has(room_id + ":" + ch):
				continue
			channels[ch] = true
			match kind:
				"Gate":
					disable(node)
				"LoosePlug":
					_set_plug_pulled(node)
				"HeavyAnchor":
					disable(node)
					node.collision_mask = 0
					if fields.is_final:
						_open_final_exit(true)
				"PurpleCandle":
					_set_candle_lit(node)
				"KeyChest":
					(node as KeyChestFX.KeyChestNode).set_opened(true)
				"KeyDoor":
					(node as KeyChestFX.KeyDoorNode).set_unlocked()

func grant_key(ch: String, start_pos: Vector2, following := false) -> void:
	var k := KeyChestFX.FollowerKeyNode.new()
	k.configure(ch, start_pos, KeyChestFX.key_texture(), following)
	add_child(k)
	active_keys.append(k)

func consume_key(ch: String) -> Node2D:
	for k in active_keys:
		if is_instance_valid(k) and not k.used and (k.channel == ch or ch.is_empty() or k.channel.is_empty()):
			k.used = true
			return k
	return null

func unlock_key_channel(ch: String) -> void:
	_unlock_channel(ch)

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

func on_shot(target: Object, point: Vector2) -> void:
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
		for sw in switches:
			if not is_instance_valid(sw):
				continue
			if sw is LeverFX.Lever:
				continue
			var sw_pos: Vector2 = (sw as Node2D).global_position
			var closest := Geometry2D.get_closest_point_to_segment(sw_pos, origin, beam_end)
			if closest.distance_to(sw_pos) <= 14.0 or point.distance_to(sw_pos) <= 18.0:
				(sw as TogglePuzzle.ToggleSwitchNode).trigger_switch(false)
	if not is_instance_valid(target):
		return
	if target.get_meta("kind", "") == "Act2Control":
		var info: Dictionary = target.get_meta("fields")
		if info.phase == "shot":
			if well_rules != null and info.channel == "well_gate" and well_rules.ejecting:
				return
			act2_phase_values[info.channel] = true
			if well_rules != null and info.channel == "well_gate":
				well_rules.gate_opened()
			update_act2_phases()
	if target.is_in_group("brittle_rock"):
		grid.shatter(target)
		if dark_occluders != null:
			dark_occluders.rebuild()
		player.sound("shrimp_break_rock")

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
		player.sound("plate_press")
	observed.emit("toggle_phase", {"channel": ch, "phase": next_phase})

func _set_candle_lit(candle: Area2D) -> void:
	if candle.get_meta("lit", false):
		return
	if visibility_mask != null:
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
	glow.self_modulate = LIT_CANDLE
	candle.set_meta("lit", true)
	candle.get_node("Art").region_rect = prop_rect("candle", "flame_1")

func light_candle(candle: Area2D) -> void:
	var ch := str(candle.get_meta("fields").channel)
	_set_candle_lit(candle)
	_signal_gates(candle.position, ch, Color("#c293ff"))
	pixel_burst(candle, candle.get_node("Glow").position, LIT_CANDLE, -12.0)
	player.sound("shrimp_ignite_candle")
	for other in by_kind.PurpleCandle:
		if str(other.get_meta("fields").channel) == ch and not other.get_meta("lit", false):
			return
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

func _process(dt: float) -> void:
	update_hidden_oranges()
	for plate in by_kind.get("Plate",[]):
		if plate.get_meta("fields").get("high_visibility",false):
			plate.get_node("Glow").modulate.a = .65+.35*(.5+.5*sin(Time.get_ticks_msec()*.004))
	var bob_t := Time.get_ticks_msec() * 0.0036
	for fruit in by_kind.get("SpecialOrange", []):
		if is_instance_valid(fruit) and fruit.collision_layer != 0:
			var art := fruit.get_node_or_null("Art") as Sprite2D
			if art != null:
				art.position.y = roundf(sin(bob_t + float(fruit.get_meta("variant", 1)) * 0.7) * 1.4)
	if is_instance_valid(player) and grid != null and grid.fake_walls != null and not grid.fake_cells.is_empty():
		var walls := grid.fake_walls
		var center: Vector2 = player.body_rect().get_center()
		var c := walls.local_to_map(walls.to_local(center))
		var inside := false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if grid.fake_cells.has(c + Vector2i(dx, dy)):
					inside = true
					break
			if inside:
				break
		var target_alpha := 0.25 if inside else 1.0
		walls.modulate.a = lerpf(walls.modulate.a, target_alpha, 1.0 - exp(-9.0 * dt))
	if not is_instance_valid(backdrop) or not level.has("pxHei"):
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var view_h := get_viewport_rect().size.y / maxf(0.01, cam.zoom.y)
	var bg_scale := maxf(1.0, view_h / 180.0)
	backdrop.scale = Vector2(bg_scale, bg_scale)
	var top_y := cam.get_screen_center_position().y - view_h * 0.5
	backdrop.position.y = floorf(clampf(top_y, 0.0, maxf(0.0, float(level.pxHei) - 180.0 * bg_scale)))

func outside_gate_travel(bounds: Rect2) -> bool:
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
		if fields.channel == "well_ferry" and well_rules != null:
			goal = well_rules.ferry_step(raft, dt)
		elif fields.channel == "crush":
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
		elif fields.channel == "well_ferry":
			var direction: float = raft.get_meta("direction", 1.0)
			var hold_left: float = raft.get_meta("hold", 0.0)
			if hold_left > 0.0:
				raft.set_meta("hold", maxf(0.0,hold_left-dt))
			else:
				goal.x = clampf(raft.position.x + 54.4 * dt * direction, origin.x, origin.x + float(fields.range_px))
				var barrier := origin.x + 74.0
				if direction > 0 and not act2_channels_on("well_gate") and goal.x >= barrier:
					goal.x = barrier
					var duration: float = raft.get_meta("blocked_for", 0.0) + dt
					raft.set_meta("blocked_for", duration)
					if duration > 2.35:
						for crate in by_kind.get("Crate", []):
							if absf(crate.position.x - raft.position.x) <= size.x * 0.5:
								crate.velocity.x = 160.0
						raft.set_meta("blocked_for", 0.0)
				if goal.x >= origin.x + float(fields.range_px) or (direction < 0 and goal.x <= origin.x):
					raft.set_meta("direction", -direction)
					raft.set_meta("hold", 2.4)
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
			if riding and Input.is_physical_key_pressed(KEY_E):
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
				if fields.channel == "well_ferry" and well_rules != null:
					crate.move_and_collide(displacement)
				else:
					crate.position += displacement
		if fields.channel == "well_ferry" and well_rules != null and absf(hull.end.y-top) <= 3.0 and player.velocity.y >= 0.0 and hull.end.x > raft.position.x-size.x*.5 and hull.position.x < raft.position.x+size.x*.5:
			player.move_and_collide(displacement)
		raft.position = goal

func step_act2_acid(hull: Rect2, dt: float) -> bool:
	if phase_rules != null:
		for pool: Rect2 in grid.acid_bounds:
			if hull.intersects(pool):
				player._hurt(2, "acid")
				return true
	if settings.get("act2_lethal_acid", false):
		for pool: Rect2 in grid.acid_bounds:
			if hull.intersects(pool):
				player._change_health(0, "acid")
				player._die()
				return true
	for emitter in by_kind.get("Act2AcidDrop", []):
		if well_rules != null:
			if well_rules.acid_step(emitter, hull):
				return true
			continue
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
	if phase_rules != null:
		phase_rules.step()
	if well_rules != null:
		well_rules.step()
	record_crate_safe_positions()
	step_act2_platforms(hull, dt)
	if step_act2_acid(hull, dt):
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
		if door == entry_shaft and elapsed < SHAFT_ENTRY_GRACE:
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
	for dp in by_kind.get("DarkPocket", []):
		if is_instance_valid(dp):
			(dp as Act1Eco.DarkPocketNode).tick_pocket(dt, player)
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
	update_gates(dt)
	# Doors get first use of the post-movement hull before guarding unlinked edges.
	var half_width := hull.size.x * 0.5
	var x := clampf(player.position.x, half_width, float(level.pxWid) - half_width)
	if x != player.position.x:
		player.position.x = x
		player.velocity.x = 0.0
	if player.position.y < hull.size.y:
		player.position.y = hull.size.y
		player.velocity.y = maxf(player.velocity.y, 0.0)
	if player.position.y > float(level.pxHei)+24:
		player.reset_room()

func _plate_target(fields: Dictionary) -> String:
	if fields.linked_gate is Dictionary:
		return "gate:" + str(fields.linked_gate.entityIid)
	return "channel:" + str(fields.channel)

func _momentary_gate(gate: StaticBody2D) -> bool:
	var fields: Dictionary = gate.get_meta("fields")
	if fields.get("momentary", false):
		return true
	return int(fields.requires_plates) > 0 and (timed_plate_targets.has("gate:" + str(gate.get_meta("iid")))
		or timed_plate_targets.has("channel:" + str(fields.channel)))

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
		if channels.has(channel) or not gate.visible or channel != str(f.channel) or _momentary_gate(gate):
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
	player.sound("altar_save_chime")

func update_gates(dt := 0.0, play_feedback := true) -> void:
	var counts := {}
	var boxes: Array = by_kind.get("Crate", []) + by_kind.get("Salt", [])
	for plate in by_kind.get("Plate",[]):
		var f: Dictionary = plate.get_meta("fields")
		var pressed := false
		for body in plate.get_overlapping_bodies():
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
				if box.collision_layer != 0 and area.intersects(_box_bounds(box)):
					pressed = true
					break
		if not pressed:
			var pr := Rect2(plate.global_position - Vector2(8, 8), Vector2(16, 16))
			for ur in by_kind.get("RollingUrchin", []):
				if is_instance_valid(ur) and Rect2((ur as Node2D).global_position - Vector2(7, 7), Vector2(14, 14)).intersects(pr):
					pressed = true
					break
		var hold_seconds := float(f.get("hold_seconds", 0.0))
		var hold_left := 0.0
		if hold_seconds > 0.0:
			hold_left = hold_seconds if pressed else maxf(0.0, float(plate.get_meta("hold_left", 0.0)) - dt)
			plate.set_meta("hold_left", hold_left)
		var down := pressed or hold_left > 0.0
		if hold_seconds > 0.0 and down:
			var pulse := 0.5 + 0.5 * cos((hold_seconds - hold_left) * TAU * 2.0)
			plate.get_node("Glow").self_modulate = Color(plate.get_meta("idle_glow",GLOW_COLORS.Plate)).lerp(ACTIVE_PLATE, 0.3 + 0.7 * pulse)
		if down != bool(plate.get_meta("down", false)):
			if down and play_feedback:
				player.sound("plate_press")
			if down and not plate.has_node("WeightLink"):
				_signal_plate(plate, play_feedback)
			plate.set_meta("down", down)
			if plate.has_node("EchoStrip"):
				plate.get_node("EchoStrip").set_pressed(down)
			plate.get_node("Glow").self_modulate = ACTIVE_PLATE if down else plate.get_meta("idle_glow",GLOW_COLORS.Plate)
			var p_art := plate.get_node("Art") as Sprite2D
			p_art.texture = _plate_tex(down)
			p_art.modulate = (Color("#a5edc7") if down else Color("#ffe26d")) if f.get("high_visibility",false) else Color.WHITE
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
		var count := int(counts.get("gate:"+str(gate.get_meta("iid")),0))+int(counts.get("channel:"+str(f.channel),0))
		var required := int(f.requires_plates)
		var enough_plates := required > 0 and count >= required
		var momentary := _momentary_gate(gate)
		if momentary and not enough_plates and not gate.visible:
			gate.show()
			gate.collision_layer = 1
			if play_feedback:
				player.sound("teeth_snap")
				pixel_burst(self, gate.position + Vector2.DOWN * gate.get_meta("size").y * 0.5, Color.WHEAT, -36.0)
		elif gate.visible and (enough_plates or (not momentary and channels.has(str(f.channel)))):
			# 常开门收到完整输入即锁存，短踩或切房不会丢失解锁。
			if not momentary and not channels.has(str(f.channel)):
				_unlock_channel(str(f.channel))
			var pending := int(traveling.get(gate, 0))
			if pending > 0 and (not momentary or count - pending < required):
				continue
			disable(gate)
			if play_feedback:
				player.sound("gate_open")
				pixel_burst(self, gate.position, Color(0.81, 0.93, 0.87, 0.65), 86.0)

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
	var marker: Vector2 = spawns[id] if spawns.has(id) else safe_spawn(id, size)
	var reference := marker
	var nearest := INF
	var return_door: Area2D
	for door: Area2D in by_kind.get("ExitDoor", []):
		var fields: Dictionary = door.get_meta("fields")
		if fields.target_room != from_room or DOOR_DIRECTIONS.get(str(fields.direction).to_lower()) != -direction:
			continue
		# A daylight seam can have independent ascent and descent mouths on the same wall.
		if is_aero() and direction.y != 0.0:
			var aperture: Vector2 = door.get_meta("size")
			if absf(marker.x - door.position.x) >= aperture.x * 0.5:
				continue
		var distance := marker.distance_squared_to(door.position)
		if distance < nearest:
			return_door = door
			reference = door.position
			nearest = distance
	if direction.y != 0.0:
		# One-way shafts use their authored arrival marker as the mouth center.
		var mouth_width: float = 48.0
		var feet_y: float = marker.y
		if return_door != null:
			entry_shaft = return_door
			var mouth_size: Vector2 = return_door.get_meta("size")
			mouth_width = mouth_size.x
			var mouth_top: float = reference.y - mouth_size.y * 0.5
			# The player origin is at the feet. Leave the toes (up) or head (down) inside the opening.
			feet_y = mouth_top + 2.0
			if direction == Vector2.DOWN:
				feet_y += size.y
		feet_y = clampf(feet_y, size.y + 2.0, float(level.pxHei) - 2.0)
		var margin: float = maxf(0.0, (mouth_width - size.x) * 0.5)
		var shaft_feet: Vector2 = Vector2(reference.x + clampf(offset.x, -margin, margin), feet_y)
		if clear_at(shaft_feet, size):
			return shaft_feet
		shaft_feet.x = reference.x
		return shaft_feet if clear_at(shaft_feet, size) else safe_spawn(id, size)
	# The spawn sets the entry depth. Paired openings define the transverse offset.
	var feet := marker + (reference - marker).slide(direction) + offset
	return feet if clear_at(feet, size) else safe_spawn(id, size)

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
	if backdrop == null or not is_instance_valid(backdrop):
		return
	var stack: Array[Node] = [backdrop]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Sprite2D:
			(cur as Sprite2D).material = mat
		for child in cur.get_children():
			stack.append(child)

