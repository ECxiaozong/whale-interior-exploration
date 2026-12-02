extends RefCounted
## Keep LDtk pixel coordinates room-local. World offsets describe the atlas only.
const SAMPLE := "res://assets/levels/whale_requiem.ldtk"
const SIBLING := "../LDtk_鲸魂曲大世界关卡工程/whale_requiem.ldtk"
const FIELDS := {
	"Spawn":["spawn_id"], "ExitDoor":["target_room","target_spawn","direction"],
	"Crate":["channel"], "Plate":["channel","linked_gate"], "Gate":["channel","requires_plates"],
	"Salt":["channel"], "AcidRaft":["channel","range_px"], "Orange":["orange_id"],
	"Altar":["ability","act"], "Spike":["direction"], "HeavyAnchor":["channel","is_final"],
	"Spirit":["animal","is_mirror_reveal"], "AbyssalEye":["radius_px"],
	"WhaleGhostTrigger":["speed"], "HoldoutGate":["animal"], "MirrorBridge":["width_tiles"],
	"PurpleCandle":["channel"]
}

static func path_for_session() -> String:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--ldtk-path="):
			return arg.trim_prefix("--ldtk-path=")
	var sibling := ProjectSettings.globalize_path("res://").path_join(SIBLING).simplify_path()
	return sibling if FileAccess.file_exists(sibling) else SAMPLE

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

# Read once so validation and fingerprinting use exactly the same bytes.
static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	if bytes.size() != size or file.get_length() != size:
		return {}
	return {"mtime": FileAccess.get_modified_time(path), "size": size, "bytes": bytes}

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

static func parse_index(bytes: PackedByteArray) -> Dictionary:
	var doc := parse_object(bytes)
	if doc.get("jsonVersion") != "1.5.3" or not doc.get("levels") is Array:
		return {}
	if not doc.get("externalLevels", false) is bool:
		return {}
	for level in doc.levels:
		if not level is Dictionary:
			return {}
		var rel: Variant = level.get("externalRelPath")
		if rel != null and (not rel is String or rel.is_absolute_path()):
			return {}
		if level.get("layerInstances") == null and (rel == null or rel == ""):
			return {}
	return doc

static func read_dependencies(doc: Dictionary, path: String) -> Dictionary:
	var files := {}
	for level in doc.levels:
		var rel: Variant = level.get("externalRelPath")
		if rel != null and rel != "" and not files.has(rel):
			files[rel] = read_file(path.get_base_dir().path_join(rel).simplify_path())
	return files

static func parse_world(bytes: PackedByteArray, path := SAMPLE) -> Dictionary:
	var doc := parse_index(bytes)
	if doc.is_empty():
		return {}
	return assemble_rooms(doc, read_dependencies(doc, path))

static func assemble_rooms(doc: Dictionary, files: Dictionary, previous_files := {}, previous_rooms := {}) -> Dictionary:
	var rooms := {}
	for stub in doc.levels:
		var level: Dictionary = stub
		var rel: Variant = stub.get("externalRelPath")
		# Reuse validated rooms only when the root index is unchanged.
		var id: Variant = stub.get("identifier")
		if previous_rooms.has(id) and files.get(rel) == previous_files.get(rel):
			rooms[id] = previous_rooms[id]
			continue
		if rel != null and rel != "":
			if files[rel].is_empty():
				return {}
			var external := parse_object(files[rel].bytes)
			if not external.get("layerInstances") is Array:
				return {}
			if stub.get("layerInstances") == null:
				level = stub.duplicate(false)
				for key in ["layerInstances", "pxWid", "pxHei", "fieldInstances"]:
					if external.has(key):
						level[key] = external[key]
		if not valid_level(level) or rooms.has(level.identifier):
			return {}
		rooms[level.identifier] = level
	return rooms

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
		if not integer(e.get(key,16)) or e.get(key,16) <= 0:
			return false
	var f := fields(e.get("fieldInstances"))
	if not f.has_all(FIELDS[e.__identifier]):
		return false
	for key in FIELDS[e.__identifier]:
		var value: Variant = f[key]
		if key == "linked_gate":
			if value != null and (not value is Dictionary or not value.get("entityIid") is String):
				return false
		elif key in ["requires_plates","act","range_px","width_tiles","radius_px","speed"]:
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
