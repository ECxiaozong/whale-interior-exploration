extends "res://scripts/world_room_format.gd"
## Keep LDtk pixel coordinates room-local. World offsets describe the atlas only.
const SAMPLE := "res://assets/levels/whale_requiem.ldtk"
const SIBLING := "../../99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/whale_requiem.ldtk"
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const TILED_SIBLING := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"
const TiledWorldLoader := preload("res://scripts/tiled_world_loader.gd")

# 关卡只在导出暂存目录内装配，开发工程没有副本。
static func packed_world() -> String:
	return "res://".path_join("campaign/正式关卡/正式大世界.world")

static func player_build() -> bool:
	return not OS.has_feature("editor") or OS.has_feature("five_act")

# 仅供独立测试包和本地工程。调试包仍使用五幕资源和正式开场。
static func tools_enabled() -> bool:
	return not player_build() or OS.has_feature("qa_tools")

static func path_for_session() -> String:
	if player_build():
		return packed_world()
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--world-path="):
			return arg.trim_prefix("--world-path=")
		if arg.begins_with("--ldtk-path="):
			return arg.trim_prefix("--ldtk-path=")
	for candidate in [FORMAL_WORLD, TILED_SIBLING, SIBLING]:
		var sibling := ProjectSettings.globalize_path("res://").path_join(candidate).simplify_path()
		if FileAccess.file_exists(sibling):
			return sibling
	return SAMPLE

static func parse_world_from_path(path: String) -> Dictionary:
	var root := read_file(path)
	if root.is_empty():
		return {}
	if path.get_extension().to_lower() == "world":
		var tiled := TiledWorldLoader.new()
		var doc := TiledWorldLoader.parse_index(root.bytes)
		if doc.is_empty():
			return {}
		return tiled.assemble_rooms(doc, tiled.read_dependencies(doc, path))
	return parse_world(root.bytes, path)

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
