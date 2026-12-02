extends "res://scripts/world_room_format.gd"
## Convert Tiled's room-local rectangles and GIDs before the game sees a snapshot.
const LAYER_NAMES := {"地形墙体": "Terrain", "流体与风道": "Fluids", "机关与实体": "Entities", "伪装假墙": "FakeWall"}

# A native Tiled save may retain only the displayed class on an object.
const ENTITY_CLASSES := {
	"出生点": "Spawn", "出口": "ExitDoor", "骨箱": "Crate", "压力板": "Plate", "闸门": "Gate",
	"盐块": "Salt", "酸液浮台": "AcidRaft", "橘子": "Orange", "祭坛": "Altar", "尖刺": "Spike",
	"重锚": "HeavyAnchor", "动物灵": "Spirit", "深渊巨眼": "AbyssalEye", "鲸魂触发": "WhaleGhostTrigger",
	"断后门": "HoldoutGate", "镜中桥": "MirrorBridge", "紫烛": "PurpleCandle",
	"装饰与补充物": "DecorProp"
}

# Keep parsed maps across polls. A new TMJ can introduce a new TSJ dependency.
var map_cache := {}
var tileset_cache := {}

static func relative_file(value: Variant) -> bool:
	return value is String and not value.is_empty() and not value.is_absolute_path()

static func parse_index(bytes: PackedByteArray) -> Dictionary:
	var doc := parse_object(bytes)
	if not doc.get("maps") is Array or doc.maps.is_empty():
		return {}
	for entry in doc.maps:
		if not entry is Dictionary or not relative_file(entry.get("fileName")):
			return {}
		for key in ["x", "y", "width", "height"]:
			if not integer(entry.get(key)):
				return {}
	return doc

static func parse_map_snapshot(file: Dictionary, rel: String) -> Dictionary:
	var map := {} if file.is_empty() else parse_object(file.bytes)
	var sets := []
	if map.get("tilesets") is Array:
		for ref in map.tilesets:
			if not ref is Dictionary or not relative_file(ref.get("source")) or not integer(ref.get("firstgid")) or ref.firstgid < 1:
				sets.clear()
				break
			var source := rel.get_base_dir().path_join(ref.source).simplify_path()
			sets.append({"path": source, "first": int(ref.firstgid)})
	return {"file": file, "map": map, "sets": sets}

func read_dependencies(doc: Dictionary, world_path: String) -> Dictionary:
	var world_dir := world_path.get_base_dir()
	var files := {}
	var maps := {}
	var tilesets := {}
	for entry in doc.maps:
		var rel: String = entry.fileName
		var file := read_file(world_dir.path_join(rel).simplify_path())
		files[rel] = file
		var cached: Dictionary = map_cache.get(rel, {})
		if cached.is_empty() or cached.file != file:
			cached = parse_map_snapshot(file, rel)
		maps[rel] = cached
		for ref in cached.sets:
			if tilesets.has(ref.path):
				continue
			var tileset := read_file(world_dir.path_join(ref.path).simplify_path())
			files[ref.path] = tileset
			var parsed: Dictionary = tileset_cache.get(ref.path, {})
			if parsed.is_empty() or parsed.file != tileset:
				var kinds := {} if tileset.is_empty() else material_ids(tileset.bytes)
				parsed = {"file": tileset, "kinds": kinds}
			tilesets[ref.path] = parsed
	map_cache = maps
	tileset_cache = tilesets
	return files

static func properties(items: Variant) -> Dictionary:
	var values := {}
	if items is Array:
		for item in items:
			if not item is Dictionary or not item.get("name") is String or not item.has("value") or values.has(item.name):
				return {}
			values[item.name] = item.value
	return values

static func field_instances(values: Dictionary) -> Array:
	var result := []
	for key in values:
		result.append({"__identifier": key, "__value": values[key]})
	return result

static func material_ids(bytes: PackedByteArray) -> Dictionary:
	var doc := parse_object(bytes)
	if doc.is_empty() or not doc.get("tiles", []) is Array:
		return {}
	# A visual-only TSJ is valid and contributes two empty material maps.
	var kinds := {"Terrain": {}, "Fluids": {}}
	for tile in doc.get("tiles", []):
		if not tile is Dictionary or not integer(tile.get("id")) or tile.id < 0:
			return {}
		var props := properties(tile.get("properties"))
		for layer in kinds:
			var key := "terrain_kind" if layer == "Terrain" else "fluid_kind"
			if props.has(key):
				if not integer(props[key]) or props[key] < 1 or props[key] > 6:
					return {}
				kinds[layer][int(tile.id)] = int(props[key])
	return kinds

static func convert_entities(objects: Variant) -> Array:
	var entities := []
	if not objects is Array:
		return []
	for obj in objects:
		if not obj is Dictionary or not integer(obj.get("id")):
			return []
		for key in ["x", "y"]:
			if not (obj.get(key) is int or obj.get(key) is float):
				return []
		var kind: Variant = obj.get("type", "")
		if kind == "":
			kind = obj.get("class")
		kind = ENTITY_CLASSES.get(kind, kind)
		if not integer(obj.get("width")) or not integer(obj.get("height")):
			return []
		# Orthogonal tile objects are anchored bottom-left, rectangles top-left.
		var tile_object: bool = obj.has("gid") and integer(obj.get("gid")) and int(obj.get("gid")) > 0
		var half_height := float(obj.height) * 0.5
		var center := [obj.x + obj.width * 0.5, obj.y - half_height if tile_object else obj.y + half_height]
		var props := properties(obj.get("properties"))
		if kind == "Plate" and props.has("linked_gate_id"):
			var link: Variant = props.linked_gate_id
			if not integer(link):
				return []
			props.erase("linked_gate_id")
			props["linked_gate"] = {"entityIid": str(int(link))} if link != 0 else null
		entities.append({"__identifier": kind, "iid": str(int(obj.id)), "px": center,
			"width": obj.width, "height": obj.height, "__pivot": [0.5, 0.5],
			"fieldInstances": field_instances(props)})
	return entities

static func convert_room(entry: Dictionary, map: Dictionary, meta: Dictionary, gids: Dictionary) -> Dictionary:
	if map.get("tilewidth") != 16 or map.get("tileheight") != 16 or not map.get("layers") is Array:
		return {}
	if not integer(map.get("width")) or not integer(map.get("height")) or map.width <= 0 or map.height <= 0:
		return {}
	var settings := meta.duplicate()
	settings.erase("id")
	var room := {"identifier": meta.id, "iid": meta.id, "worldX": entry.x, "worldY": entry.y,
		"pxWid": int(map.width)*16, "pxHei": int(map.height)*16,
		"fieldInstances": field_instances(settings), "layerInstances": []}
	for src in map.layers:
		if not src is Dictionary:
			return {}
		var name_: Variant = src.get("class")
		if name_ not in ["Entities", "Terrain", "Fluids", "FakeWall"]:
			name_ = LAYER_NAMES.get(src.get("name"))
		if name_ == null:
			continue
		var layer := {"__identifier": name_, "iid": str(meta.id) + "/" + str(name_), "__gridSize": 16, "__cWid": map.width, "__cHei": map.height,
			"__pxTotalOffsetX": src.get("offsetx", 0), "__pxTotalOffsetY": src.get("offsety", 0)}
		if name_ == "Entities":
			if src.get("type") != "objectgroup":
				return {}
			layer.__type = "Entities"
			layer.entityInstances = convert_entities(src.get("objects"))
		else:
			if src.get("type") != "tilelayer" or not src.get("data") is Array or src.data.size() != int(map.width)*int(map.height):
				return {}
			layer.__type = "IntGrid"
			var gid_table: Dictionary = gids["Terrain"] if name_ == "FakeWall" else gids[name_]
			var csv := []
			for raw in src.data:
				if not integer(raw) or raw < 0 or raw > 0xffffffff:
					return {}
				var gid := int(raw) & 0x1FFFFFFF
				if not gid_table.has(gid):
					return {}
				csv.append(gid_table[gid])
			layer.intGridCsv = csv
		room.layerInstances.append(layer)
	return room if valid_level(room) else {}

func assemble_rooms(doc: Dictionary, files: Dictionary, previous_files := {}, previous_rooms := {}) -> Dictionary:
	var rooms := {}
	for entry in doc.maps:
		var rel: String = entry.fileName
		var cached: Dictionary = map_cache[rel]
		var meta := properties(cached.map.get("properties"))
		if not meta.get("id") is String or rooms.has(meta.id) or cached.sets.is_empty():
			return {}
		var reuse: bool = previous_rooms.has(meta.id) and files[rel] == previous_files.get(rel)
		for ref in cached.sets:
			if files[ref.path].is_empty():
				return {}
			reuse = reuse and files[ref.path] == previous_files.get(ref.path)
		if reuse:
			rooms[meta.id] = previous_rooms[meta.id]
			continue
		var gids := {"Terrain": {0: 0}, "Fluids": {0: 0}}
		for ref in cached.sets:
			var kinds: Dictionary = tileset_cache[ref.path].kinds
			if kinds.is_empty():
				return {}
			for layer in gids:
				for local_id in kinds[layer]:
					gids[layer][ref.first + local_id] = kinds[layer][local_id]
		var room := convert_room(entry, cached.map, meta, gids)
		if room.is_empty():
			return {}
		rooms[meta.id] = room
	return rooms
