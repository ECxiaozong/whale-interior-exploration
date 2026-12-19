extends RefCounted
## Shared room contract and single-read filesystem snapshots for both editors.
const GateMode := preload("res://scripts/gate_mode_fx.gd")
const FIELDS := {
	"Act2Solid":["surface"], "Act2AcidPool":[],
	"Act3FogBreath":[], "Act3PufferShrine":[], "Act3LungFan":[], "Act3WindJelly":[], # 风扇可选 reverse_on_toggle，兼容旧房
	"Act3SlowGate":[], "Act3Seesaw":[], "Act3MirrorV14":[], "Act3JellyBoss":[], "Act4Pulse":["channel","score"],
	"Act4Monolith":["stem_id"],
	"Act4ChordNode":["channel","role"],
	"Act4EchoRelay":["channel","role"],
	"Act4OrganValve":["channel","valve_index"],
	"Act4PumpPad":["launch_dx","launch_dy","launch_tiles","beat_stride","beat_offset"],
	"Act4PulseBell":["channel","note_index","order_index","beat_stride","beat_offset","boost_dx","boost_dy","boost_tiles"],
	"Spawn":["spawn_id"], "ExitDoor":["target_room","target_spawn","direction"],
	"Crate":["channel"], # 可选 surface 见下方校验
	"Plate":["channel","linked_gate"], "Gate":["channel","requires_plates"], # 可选 gate_mode、gate_seconds、unlock_key 见下方校验
	"Salt":["channel"], "AcidRaft":["channel","range_px"], "Orange":["orange_id"],
	"SpecialOrange":["orange_id","variant"],
	"Altar":["ability","act"], "Spike":["direction"], "HeavyAnchor":["channel","is_final"],
	"Spirit":["animal","is_mirror_reveal"], "AbyssalEye":["radius_px"],
	"WhaleGhostTrigger":["speed"], "HoldoutGate":["animal"], "MirrorBridge":["width_tiles"], # 可选移动参数见下方校验
	"Act2Control":["channel","phase"], "Act2Platform":["channel","range_px"], # 可选 crumble_warning_seconds 见下方校验
	"Act2AcidDrop":["channel"], "Act2PhaseLever":["channel"], "Act2PhaseBlock":["channel","phase"],
	"PurpleCandle":["channel"], "DecorProp":["sprite"],
	"ElectricJelly":["axis","range_px","speed"], "AnglerLure":["stalk_px"],
	"GazeEye":["channel"], "LurkingEye": [], "ShyGate":[], "EchoMimic":[], # 可选 shy_occlusion 见下方校验
	"ToggleSwitch":["channel"], "ToggleBlock":["channel","phase"], # 可选 one_way 与 lever_mode 见下方校验
	"RollingUrchin":[], "Act5Downwind":[], "Act5WindUrchin":[], "DarkPocket":[], "Sunbeam":[], "DesignNote":[],
	"KeyChest":["channel"], "KeyDoor":["channel"], "AeroBubble":[],
	"GlassWall":[], "PelicanBoss":[], "ShrimpDropPlatform":["channel","drop_px"], "GlowSwarm":[],
	"CounterweightAnchor":["channel"], "CounterweightTray":["channel"]
}

const ECHO_CONCH_DEFAULTS := {"echo_variant": 0}
const MIRROR_BRIDGE_MOVEMENT := {"move_dx": 0.0, "move_dy": 0.0, "move_speed": 40.0}
const OPTIONAL_ROOM_BOOLEANS := [
	"dark_room", "brain_mirror", "dry_horizontal_wind", "defer_cross_act",
	"numbered_stomach", "wall_rebound", "act2_lethal_acid", "disable_shift",
	"exit_beacon", "precise_geometry_art", "textured_solid_art", "acid_surface_effect",
	"entry_checkpoint", "oasis", "heart_core",
]

static func finite_number(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))

static func positive_dimension(v: Variant) -> bool:
	return finite_number(v) and float(v) > 0.0

static func integer(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and v == floor(v))

static func fields(items: Variant) -> Dictionary:
	var result := {}
	if items is Array:
		for f in items:
			if not f is Dictionary or not f.get("__identifier") is String or not f.has("__value"):
				return {}
			result[f.__identifier] = f.__value
	return result

static func room_settings(items: Variant) -> Dictionary:
	var settings := fields(items)
	settings["dark_room"] = settings.get("dark_room") is bool and settings.dark_room
	settings["brain_mirror"] = settings.get("brain_mirror", false)
	settings["numbered_stomach"] = settings.get("numbered_stomach", false)
	settings["wall_rebound"] = settings.get("wall_rebound", false)
	settings["visual_theme"] = settings.get("visual_theme", "")
	settings["aero_tier"] = int(settings.get("aero_tier", 1))
	return settings

static func valid_visual_theme(f: Dictionary) -> bool:
	var tier: Variant = f.get("aero_tier", 1)
	var theme: Variant = f.get("visual_theme", "")
	return theme is String and theme in ["", "frutiger_aero", "pearl_inlay"] and integer(tier) and tier >= 1 and tier <= 3

static func valid_room_booleans(f: Dictionary) -> bool:
	for key in OPTIONAL_ROOM_BOOLEANS:
		if f.has(key) and not f[key] is bool:
			return false
	return true

# Read once so validation and fingerprinting use exactly the same bytes.
static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	if bytes.size() != size or file.get_length() != size:
		return {}
	return {"mtime": FileAccess.get_modified_time(path), "size": size, "hash": hash(bytes), "bytes": bytes}

static func parse_object(bytes: PackedByteArray) -> Dictionary:
	# A mid-save can end inside a UTF-8 character. Avoid decoding an unfinished object.
	var end := bytes.size() - 1
	while end >= 0 and bytes[end] in [9, 10, 13, 32]:
		end -= 1
	if end < 0 or bytes[end] != 125: # closing brace
		return {}
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data

static func valid_level(level: Dictionary) -> bool:
	for key in ["identifier","iid"]:
		if not level.get(key) is String or level[key].is_empty():
			return false
	for key in ["worldX","worldY","pxWid","pxHei"]:
		if not integer(level.get(key)):
			return false
	if level.pxWid <= 0 or level.pxHei <= 0 or not level.get("layerInstances") is Array:
		return false
	var f := fields(level.get("fieldInstances"))
	if not f.get("bgm_track") is String or not integer(f.get("mirror_y")):
		return false
	if not integer(f.get("act")) or f.act < 0 or f.act > 6:
		return false
	if not integer(f.get("shader_id")) or f.shader_id < 1 or f.shader_id > 8:
		return false
	if not valid_visual_theme(f) or not valid_room_booleans(f):
		return false
	if f.has("camera_mode"):
		if not f.camera_mode is String or str(f.camera_mode).to_lower() not in ["auto", "lock", "snap", "follow"]:
			return false
	if f.has("custom_wall_sheet") and not f.custom_wall_sheet is String:
		return false
	var found := {}
	var entity_ids := {}
	var has_spawn := false
	for layer in level.layerInstances:
		if not layer is Dictionary or not layer.get("__identifier") is String:
			return false
		var id: String = str(layer.get("__identifier",""))
		if id not in ["Entities","Fluids","Terrain"]:
			continue
		if found.has(id) or layer.get("__gridSize") != 16:
			return false
		found[id] = true
		for key in ["__pxTotalOffsetX","__pxTotalOffsetY"]:
			if not integer(layer.get(key, 0)):
				return false
		if id == "Entities":
			if layer.get("__type") != "Entities" or not layer.get("entityInstances") is Array:
				return false
			for entity in layer.entityInstances:
				if not entity is Dictionary or not valid_entity(entity) or entity_ids.has(entity.iid):
					return false
				entity_ids[entity.iid] = true
				has_spawn = has_spawn or entity.__identifier == "Spawn"
		else:
			if layer.get("__type") != "IntGrid" or not layer.get("intGridCsv") is Array:
				return false
			for key in ["__cWid","__cHei"]:
				if not integer(layer.get(key)) or layer[key] < 1:
					return false
			if layer.intGridCsv.size() != int(layer.__cWid)*int(layer.__cHei):
				return false
			for value in layer.intGridCsv:
				if not integer(value) or value < 0 or value > 6:
					return false
	return found.size() == 3 and has_spawn

static func valid_entity(e: Dictionary) -> bool:
	if not e.get("iid") is String or not FIELDS.has(e.get("__identifier")):
		return false
	for key in ["px","__pivot"]:
		var pair: Variant = e.get(key, [0,0] if key == "__pivot" else null)
		if not pair is Array or pair.size() != 2:
			return false
		for value in pair:
			if not (value is float or value is int):
				return false
	for key in ["width","height"]:
		if not positive_dimension(e.get(key,16)):
			return false
	var f := fields(e.get("fieldInstances"))
	if not f.has_all(FIELDS[e.__identifier]):
		return false
	if e.__identifier == "Act2Platform" and f.has("crumble_warning_seconds"):
		var warning: Variant = f.crumble_warning_seconds
		if not finite_number(warning) or warning < 0 or not positive_dimension(f.get("crumble_delay")) or warning >= f.crumble_delay:
			return false
	if e.__identifier == "ToggleBlock" and not f.get("one_way",false) is bool:
		return false
	if e.__identifier == "Act4Monolith":
		return f.stem_id in ["bass", "perc", "harp", "lead"] and f.get("channel", "") is String
	if e.__identifier in ["Act4ChordNode", "Act4EchoRelay", "Act4OrganValve"]:
		if not f.channel is String or f.channel.strip_edges().is_empty():
			return false
		match e.__identifier:
			"Act4ChordNode":
				return f.role in ["pedal", "harp", "chime"] and f.get("puffer_only", false) is bool \
					and positive_dimension(f.get("hold_seconds", 6.0))
			"Act4EchoRelay":
				var sync: Variant = f.get("sync_beat", 1.0)
				return f.role in ["gong", "receiver", "sync_bell"] and finite_number(sync) and sync >= 0.0 \
					and positive_dimension(f.get("flight_beats", 2.0)) and positive_dimension(f.get("window_beats", 0.45))
			"Act4OrganValve":
				return integer(f.valve_index) and f.valve_index >= 0 and f.valve_index <= 3
	if e.__identifier in ["Act4PumpPad", "Act4PulseBell"]:
		if not integer(f.beat_stride) or f.beat_stride < 1 or not finite_number(f.beat_offset):
			return false
		var pad: bool = e.__identifier == "Act4PumpPad"
		var prefix := "launch_" if pad else "boost_"
		var dx: Variant = f[prefix + "dx"]
		var dy: Variant = f[prefix + "dy"]
		var tiles: Variant = f[prefix + "tiles"]
		if not finite_number(dx) or not finite_number(dy) or (dx == 0 and dy == 0) or not positive_dimension(tiles):
			return false
		if pad:
			return tiles >= 4.0 and tiles <= 18.0
		return f.channel is String and integer(f.note_index) and f.note_index >= 0 and f.note_index <= 2 and integer(f.order_index) and f.order_index >= 0 and f.order_index <= 7
	if e.__identifier == "Act4Pulse":
		return f.channel is String and not f.channel.strip_edges().is_empty() and f.score in ["call","echo","rest","trio","boss"]
	if e.__identifier in ["Act3SlowGate","ToggleSwitch"] and f.has("signal_color"):
		if not f.signal_color is String or not Color.html_is_valid(f.signal_color):
			return false
	if e.__identifier in ["Act3WindJelly","ToggleSwitch"] and f.has("patrol_id"):
		if not f.patrol_id is String or f.patrol_id.strip_edges().is_empty():
			return false
	if e.__identifier == "Act3SlowGate" and f.has("move_axis"):
		if f.move_axis not in ["horizontal","vertical"] or f.get("initial_state","A") not in ["A","B"]:
			return false
		if not positive_dimension(f.get("move_duration",0.5)) or not f.get("show_ghost",true) is bool:
			return false
		if not f.get("wind_baffle",false) is bool or not f.get("channel") is String or f.channel.strip_edges().is_empty():
			return false
	if e.__identifier == "Act3LungFan":
		if not f.get("clip_wind",false) is bool:
			return false
		if f.get("clip_wind",false):
			var dx: Variant = f.get("dir_x",0)
			var dy: Variant = f.get("dir_y",-1)
			if not integer(dx) or not integer(dy) or absi(int(dx)) + absi(int(dy)) != 1:
				return false
		if not f.get("reverse_on_toggle", false) is bool:
			return false
		if f.get("reverse_on_toggle", false) and (str(f.get("channel", "")).strip_edges().is_empty() or not f.get("default_on", true)):
			return false
	if e.__identifier == "ToggleSwitch":
		var mode: Variant = f.get("lever_mode", "")
		if not f.get("dock_control",false) is bool:
			return false
		if f.has("switch_mode") or f.get("dock_control", false):
			if mode != "toggle" or f.get("step_control",false) or not f.channel is String or f.channel.strip_edges().is_empty():
				return false
			if f.has("switch_mode") and (f.switch_mode not in ["ON","OFF","TOGGLE"] or f.get("dock_control",false)):
				return false
		var shot_only: Variant = f.get("shot_only", false)
		if mode not in ["", "toggle", "unlock", "mirror_flip", "ceiling_plate"] or not shot_only is bool or (shot_only and mode != ""):
			return false
	if e.__identifier == "ShrimpDropPlatform":
		if not positive_dimension(f.drop_px) or float(f.drop_px) > 384.0 or str(f.channel).strip_edges().is_empty():
			return false
	if e.__identifier == "CounterweightAnchor":
		var travel: Variant = f.get("max_travel_px", 128.0)
		var pulley_y: Variant = f.get("pulley_y", 0.0)
		if str(f.channel).strip_edges().is_empty() or not positive_dimension(travel) or float(travel) > 512.0:
			return false
		if not finite_number(pulley_y) or float(pulley_y) < 0.0:
			return false
	if e.__identifier == "CounterweightTray":
		var req_w: Variant = f.get("required_weight", 0)
		if str(f.channel).strip_edges().is_empty() or not f.get("guard_rails", true) is bool:
			return false
		if not finite_number(req_w) or int(req_w) < 0:
			return false
	if e.__identifier == "MirrorBridge":
		for key in MIRROR_BRIDGE_MOVEMENT:
			if not finite_number(f.get(key, MIRROR_BRIDGE_MOVEMENT[key])):
				return false
		if f.get("move_speed", 40.0) <= 0.0:
			return false
	if e.__identifier == "Crate" and f.get("surface", "hard_rough") not in ["hard_rough", "soft_rough", "soft_smooth"]:
		return false
	if e.__identifier == "EchoMimic" and not f.get("shy_occlusion", false) is bool:
		return false
	if e.__identifier == "AeroBubble":
		if not positive_dimension(f.get("respawn_seconds", 2.2)) or not positive_dimension(f.get("bounce_boost", 1.22)):
			return false
	if e.__identifier == "RollingUrchin":
		pass
	if e.__identifier == "Act5WindUrchin":
		if not positive_dimension(f.get("spawn_interval", 6.0)) or not positive_dimension(f.get("speed", 46.0)):
			return false
		for num_key in ["despawn_x", "lane_top_y", "lane_bottom_y"]:
			if not finite_number(f.get(num_key, 0.0)):
				return false
		if not integer(f.get("max_loop_count", 5)) or int(f.get("max_loop_count", 5)) < 1:
			return false
		if not integer(f.get("baffle_phase", 1)):
			return false
		if not f.get("channel", "wind_gate") is String or not f.get("loop_rect", "400,48,80,64") is String:
			return false
	if e.__identifier == "DarkPocket":
		var strength: Variant = f.get("reveal_strength", 1.0)
		if not (strength is int or strength is float) or not is_finite(float(strength)) or strength < 0 or strength > 1:
			return false
	if e.__identifier == "GlowSwarm":
		if not integer(f.get("swarm_count", 14)) or int(f.get("swarm_count", 14)) < 1:
			return false
		if not positive_dimension(f.get("chase_speed", 78.0)) or not positive_dimension(f.get("stun_seconds", 1.0)):
			return false
		var rd: Variant = f.get("return_delay", 0.5)
		if not finite_number(rd) or float(rd) < 0.0:
			return false
		if not finite_number(f.get("home_x", 0.0)) or not finite_number(f.get("home_y", 0.0)):
			return false
	if e.__identifier == "Gate":
		if f.has("required_channels") and (not f.required_channels is String or f.required_channels.strip_edges().is_empty() or f.requires_plates != 0):
			return false
		var mode: Variant = f.get("gate_mode", GateMode.AUTO)
		if not mode is String or mode not in GateMode.MODES or not f.get("requires_badge", "") is String:
			return false
		if mode != GateMode.AUTO:
			if not integer(f.requires_plates) or f.requires_plates < 0 or str(f.channel).strip_edges().is_empty():
				return false
			if mode in [GateMode.HELD, GateMode.TIMED] and (f.requires_plates == 0 or not str(f.get("requires_badge", "")).is_empty()):
				return false
			if f.has("unlock_key") and (not f.unlock_key is String or f.unlock_key.strip_edges().is_empty()):
				return false
		if not positive_dimension(f.get("gate_seconds", GateMode.DEFAULTS.gate_seconds)):
			return false
	if e.__identifier == "GlassWall":
		if not f.get("tint", "#8be8ff") is String:
			return false
	if e.__identifier == "PelicanBoss":
		if not f.get("channel", "pelican_badge") is String:
			return false
		if not integer(f.get("fish_needed", 3)) or int(f.get("fish_needed", 3)) < 1:
			return false
		if not finite_number(f.get("water_y", 0.0)):
			return false
	if e.__identifier == "Plate" and not f.get("accepts_echo", false) is bool:
		return false
	if e.__identifier == "Plate" and not f.get("show_link", false) is bool:
		return false
	if e.__identifier == "PurpleCandle":
		if not f.get("indicator_only", false) is bool or not f.get("sync_key", "") is String:
			return false
	if e.__identifier == "DecorProp":
		if f.get("sprite") == "echo_conch":
			var key_id: Variant = f.get("echo_variant", ECHO_CONCH_DEFAULTS.echo_variant)
			if not integer(key_id) or key_id < 0:
				return false
		if f.get("sprite") == "puffer_dream_tree":
			if not finite_number(f.get("flight_dx", 0.0)) or not finite_number(f.get("flight_dy", 0.0)):
				return false
		if not f.get("always_lit", false) is bool or not f.get("foreground", false) is bool:
			return false
		if str(f.get("patrol_axis", "x")).to_lower() not in ["x", "y"]:
			return false
		if not (f.get("patrol_px", 0.0) is int or f.get("patrol_px", 0.0) is float):
			return false
		if not positive_dimension(f.get("patrol_speed", 0.85)):
			return false
	for key in FIELDS[e.__identifier]:
		var value: Variant = f[key]
		if key == "linked_gate":
			if value != null and (not value is Dictionary or not value.get("entityIid") is String):
				return false
		elif key == "phase" and str(e.__identifier).begins_with("Act2"):
			if not value is String:
				return false
		elif key in ["requires_plates","act","range_px","drop_px","width_tiles","radius_px","speed","variant","stalk_px","phase"]:
			if not (value is int or value is float):
				return false
		elif key in ["is_final","is_mirror_reveal"]:
			if not value is bool:
				return false
		elif key == "channel":
			if not (value is String or integer(value)):
				return false
		elif not value is String:
			return false
	return true
