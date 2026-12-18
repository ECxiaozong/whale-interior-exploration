extends RefCounted
## 世界槽只接受 JSON 基本类型。磁盘格式与场景里的 Vector2、集合字典分开。
const SCHEMA_VERSION := 1
const SLOT_COUNT := 3
const COMPLETED := "campaign:three_lights"
const ABILITIES := ["shrimp", "puffer", "octopus"]

static func normalize_world(world_path: String) -> String:
	# 内置世界使用固定标识，移动应用或更新版本后仍能找到三个槽。
	if world_path == preload("res://scripts/ldtk_world_loader.gd").packed_world():
		return world_path.simplify_path()
	if world_path.is_relative_path():
		world_path = "res://".path_join(world_path)
	return ProjectSettings.globalize_path(world_path).simplify_path()

static func path_for_world(world_path: String, override_path := "") -> String:
	if not override_path.is_empty():
		return override_path
	return "user://whale_requiem_save_%s.json" % normalize_world(world_path).sha256_text().left(16)

static func _legacy_path(world_path: String) -> String:
	return "user://altar_%s.cfg" % normalize_world(world_path).sha256_text()

static func read_save(world_path: String, override_path := "") -> Dictionary:
	var path := path_for_world(world_path, override_path)
	if not FileAccess.file_exists(path):
		if override_path.is_empty():
			return _read_legacy(world_path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not _valid(json.data):
		return {}
	return json.data

# 永久奖励只合并单项，首次存档也不提交本轮临时进度或伪造祭坛。
static func commit_reward(world_path: String, override_path: String, field: String, key: String, start: String, feet: Vector2) -> Error:
	if field not in ["saved_unlocked_channels", "saved_special_oranges"] or key.is_empty():
		return ERR_INVALID_PARAMETER
	var state := read_save(world_path, override_path)
	if state.is_empty():
		# 首次祭坛前也可以解锁，但不要把无法解析的旧档当作空档覆盖。
		if FileAccess.file_exists(path_for_world(world_path, override_path)) or (
				override_path.is_empty() and FileAccess.file_exists(_legacy_path(world_path))):
			return ERR_FILE_CORRUPT
		var abilities := {}
		for spirit in ABILITIES:
			abilities[spirit] = false
		state = {"checkpoint_room": start, "checkpoint_spawn": [feet.x, feet.y], "abilities": abilities,
			"saved_collected": [], "saved_unlocked_channels": [], "visited_cells": {}, "altar_rooms": [], "crt_index": 1}
	var records: Array = state.get_or_add(field, [])
	if key in records:
		return OK
	records.append(key)
	return write_save(world_path, state, override_path)

static func write_save(world_path: String, state: Dictionary, override_path := "") -> Error:
	var data := state.merged({"schema_version": SCHEMA_VERSION}, true)
	if not _valid(data):
		return ERR_INVALID_DATA
	var path := path_for_world(world_path, override_path)
	var pending := path + ".%d.%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var bytes := JSON.stringify(data, "", true, true).to_utf8_buffer()
	file.store_buffer(bytes)
	file.flush()
	var err := file.get_error()
	if err == OK and file.get_length() != bytes.size():
		err = ERR_FILE_CANT_WRITE
	file.close()
	if err == OK:
		err = DirAccess.rename_absolute(pending, path)
	if err != OK:
		DirAccess.remove_absolute(pending)
	return err

static func clear_save(world_path: String, override_path := "") -> Error:
	var paths := [path_for_world(world_path, override_path)]
	if override_path.is_empty():
		paths.push_front(_legacy_path(world_path))
	for path: String in paths:
		if FileAccess.file_exists(path):
			var err := DirAccess.remove_absolute(path)
			if err != OK:
				return err
	return OK

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

static func _pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _number(value[0]) and _number(value[1])

static func _valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("schema_version") != SCHEMA_VERSION:
		return false
	if not data.get("checkpoint_room") is String or data.checkpoint_room.is_empty():
		return false
	if not _pair(data.get("checkpoint_spawn")) or not Vector2(data.checkpoint_spawn[0], data.checkpoint_spawn[1]).is_finite():
		return false
	if not data.get("abilities") is Dictionary or not data.get("visited_cells") is Dictionary:
		return false
	for ability in ABILITIES:
		if not data.abilities.get(ability) is bool:
			return false
	for field in ["saved_collected", "saved_unlocked_channels", "altar_rooms"]:
		if not data.get(field) is Array:
			return false
		for id in data[field]:
			if not id is String:
				return false
	if data.has("saved_special_oranges"):
		if not data.saved_special_oranges is Array:
			return false
		for id in data.saved_special_oranges:
			if not id is String:
				return false
	if not _valid_cells(data.visited_cells) or not _valid_cells(data.get("broken_rocks", {})):
		return false
	var crt: Variant = data.get("crt_index")
	return _number(crt) and crt >= 0 and crt <= 2 and crt == floor(crt)

static func _valid_cells(cells: Variant) -> bool:
	if not cells is Dictionary:
		return false
	for id in cells:
		if not id is String or not cells[id] is Array:
			return false
		for cell in cells[id]:
			if not _pair(cell):
				return false
			for coord in cell:
				if coord < 0 or coord > 2147483647 or coord != floor(coord):
					return false
	return true

static func _read_legacy(world_path: String) -> Dictionary:
	var path := _legacy_path(world_path)
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK:
		return {}
	var id: Variant = cfg.get_value("altar", "room", "")
	var feet: Variant = cfg.get_value("altar", "spawn", Vector2.INF)
	var oranges: Variant = cfg.get_value("altar", "oranges", {})
	var channels: Variant = cfg.get_value("altar", "unlocked_channels", {})
	if not feet is Vector2 or not oranges is Dictionary or not channels is Dictionary:
		return {}
	var abilities := {}
	for ability in ABILITIES:
		abilities[ability] = cfg.get_value("abilities", ability, false)
	var data := {"schema_version": SCHEMA_VERSION, "checkpoint_room": id,
		"checkpoint_spawn": [feet.x, feet.y], "abilities": abilities,
		"saved_collected": oranges.keys(), "saved_unlocked_channels": channels.keys(),
		"visited_cells": {}, "altar_rooms": [id], "crt_index": 1}
	return data if _valid(data) else {}

# 1 号槽（index=0）直接复用默认路径并兼容旧版 .cfg，实现玩家旧单档零迁移风险自动归入 1 号槽；
# 2、3 号槽使用 _s2 / _s3 后缀独立落盘。
static func slot_path(world_path: String, slot_idx: int, base_override := "") -> String:
	var idx := clampi(slot_idx, 0, SLOT_COUNT - 1)
	if not base_override.is_empty():
		if idx == 0:
			return base_override
		var ext := base_override.get_extension()
		if ext.is_empty():
			return "%s_s%d" % [base_override, idx + 1]
		return "%s_s%d.%s" % [base_override.trim_suffix("." + ext), idx + 1, ext]
	var base := path_for_world(world_path)
	if idx == 0:
		return base
	return base.trim_suffix(".json") + ("_s%d.json" % (idx + 1))

static func read_slot(world_path: String, slot_idx: int, base_override := "") -> Dictionary:
	var idx := clampi(slot_idx, 0, SLOT_COUNT - 1)
	if idx == 0 and base_override.is_empty():
		return read_save(world_path, "")
	return read_save(world_path, slot_path(world_path, idx, base_override))

static func clear_slot(world_path: String, slot_idx: int, base_override := "") -> Error:
	var idx := clampi(slot_idx, 0, SLOT_COUNT - 1)
	if idx == 0 and base_override.is_empty():
		return clear_save(world_path, "")
	return clear_save(world_path, slot_path(world_path, idx, base_override))

static func infer_act_from_room(room_id: String, rooms := {}) -> int:
	if rooms.has(room_id) and rooms[room_id] is Dictionary:
		var act_val := int(rooms[room_id].get("act", 0))
		if act_val >= 1 and act_val <= 6:
			return act_val
	if room_id.length() >= 3 and room_id[0] == "A" and room_id[2] == "_":
		var n := room_id.substr(1, 1).to_int()
		if n >= 1 and n <= 6:
			return n
	return 1

static func slot_summary(world_path: String, slot_idx: int, base_override := "", rooms := {}) -> Dictionary:
	var idx := clampi(slot_idx, 0, SLOT_COUNT - 1)
	var state := read_slot(world_path, idx, base_override)
	if state.is_empty():
		return {"exists": false, "slot": idx, "act": 1, "room": "",
			"hearts": 2, "abilities": {"shrimp": false, "puffer": false, "octopus": false},
			"special_count": 0, "visited_count": 0}
	var room_id := String(state.get("checkpoint_room", ""))
	var specials: Array = state.get("saved_special_oranges", [])
	var channels: Array = state.get("saved_unlocked_channels", [])
	var bonus := int(specials.size() / 4)
	if "badge:pelican" in channels or "A2_13:pelican_badge" in channels or "A2_13C:pelican_badge" in channels:
		bonus += 1
	var visited_total := 0
	var cells_map: Dictionary = state.get("visited_cells", {})
	for rid in cells_map:
		if cells_map[rid] is Array:
			visited_total += (cells_map[rid] as Array).size()
	return {
		"exists": true,
		"completed": COMPLETED in channels,
		"slot": idx,
		"room": room_id,
		"act": infer_act_from_room(room_id, rooms),
		"hearts": clampi(2 + bonus, 2, 6),
		"abilities": (state.get("abilities", {}) as Dictionary).duplicate(),
		"special_count": specials.size(),
		"visited_count": maxi(1, visited_total),
	}
