extends Node2D
## 读取 WhaleForge 资源包，按世界坐标搭建连通的房间。

signal room_loaded(room_id: String, spawn_position: Vector2)
signal exit_requested(room_id: String, spawn_id: String, actor: Node2D)
signal entity_entered(entity: Node2D, actor: Node2D)
signal entity_exited(entity: Node2D, actor: Node2D)
signal channel_changed(channel: String, source: Node2D, receivers: Array[Node2D])

const COLLISIONS := {"S": [&"soft_wall", 1], "H": [&"hard_wall", 2],
	"-": [&"oneway", 4], "B": [&"breakable", 8]}
const TINTS := {"S": Color("#ded2ed"), "H": Color("#b0f3ff")}
const SOLID_ENTITIES := ["bone_box", "salt_block", "bone_plug", "gate", "float_platform"]
const TRIGGERS := ["exit", "checkpoint", "spike", "teeth", "acid", "wind", "pressure_plate", "candle"]

## 留空时读取脚本旁的 JSON。角色默认位于碰撞第 5 层。
@export_file("*.json") var world_file: String
@export var initial_room: String
@export_flags_2d_physics var actor_mask: int = 16

var physics: Dictionary = {}
var current_room: String
var edge_links: Array = []
var asset_directory: String
var manifest: Dictionary
var _rooms: Dictionary = {}
var _textures: Dictionary = {}
var _receivers: Dictionary = {}
var _level: Node2D
var _world: Node2D
var _room_nodes: Dictionary = {}
var _continuous := false


func _ready() -> void:
	var script_path: String = get_script().resource_path
	if not load_world(world_file if not world_file.is_empty() else script_path.get_base_dir().path_join("whale_world.godot.json")):
		return
	load_room(initial_room if not initial_room.is_empty() else String(_rooms.keys()[0]))


func load_world(path: String) -> bool:
	var data: Dictionary = _read_json(path)
	if data.get("format") != "whaleforge-godot" or data.get("rooms", []).is_empty():
		push_error("WhaleForge：找不到有效的关卡文件 " + path)
		return false
	asset_directory = path.get_base_dir().path_join("assets")
	manifest = _read_json(asset_directory.path_join("manifest.json"))
	if is_instance_valid(_world):
		remove_child(_world)
		_world.queue_free()
	_world = Node2D.new()
	_world.name = "WhaleWorld"
	_world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_world)
	_textures.clear()
	_rooms.clear()
	_room_nodes.clear()
	_receivers.clear()
	current_room = ""
	physics = data.get("physics", {})
	edge_links = data.get("edgeLinks", [])
	_continuous = true
	for room: Dictionary in data["rooms"]:
		_rooms[String(room["id"])] = room
		_continuous = _continuous and room.has("worldX") and room.has("worldY")
	if _continuous:
		for room_id: String in _rooms:
			_room_nodes[room_id] = _build_room(_rooms[room_id])
	return true


## 玩家应是加载器的兄弟节点。收到出口信号后可 call_deferred("load_room", ...)，
## 再在 room_loaded 中把玩家放到指定出生点。坐标相对加载器。
func load_room(room_id: String, spawn_id: String = "") -> bool:
	if not _rooms.has(room_id):
		push_error("WhaleForge：找不到房间 " + room_id)
		return false
	if not _continuous:
		if is_instance_valid(_level):
			_world.remove_child(_level)
			_level.queue_free()
		_receivers.clear()
		_room_nodes.clear()
		_room_nodes[room_id] = _build_room(_rooms[room_id])
	current_room = room_id
	var root: Node2D = _room_nodes[room_id]
	var spawn_position := root.position
	var has_spawn := false
	for entity: Dictionary in _rooms[room_id]["entities"]:
		if entity["type"] != "spawn":
			continue
		if not has_spawn or entity["id"] == spawn_id:
			var pixel: Dictionary = entity["pixel"]
			spawn_position = root.position + Vector2(float(pixel["x"]), float(pixel["y"]))
			has_spawn = true
		if entity["id"] == spawn_id:
			break
	room_loaded.emit(room_id, spawn_position)
	return true


func _build_room(room: Dictionary) -> Node2D:
	var size: int = int(room.get("tileSize", manifest.get("tileSize", 16)))
	var columns: int = int(room.get("atlasColumns", 39))
	_level = Node2D.new()
	_level.name = String(room["id"]).validate_node_name()
	_level.position = Vector2(
		float(room.get("worldPixelX", float(room.get("worldX", 0)) * size)),
		float(room.get("worldPixelY", float(room.get("worldY", 0)) * size))
	)
	_world.add_child(_level, true)
	_receivers[_level] = {}
	for decoration: Dictionary in room["decos"]:
		_add_decoration(decoration, size)
	_build_terrain(room["terrain"], room["autotile_ids"], size, columns)
	for entity: Dictionary in room["entities"]:
		_add_entity(entity)
	return _level


func _build_terrain(terrain: Array, ids: Array, size: int, columns: int) -> void:
	var atlas := _texture(String(manifest.get("atlas", "tileset.png")))
	var colliders: Dictionary = {}
	for y in range(terrain.size()):
		var line: String = terrain[y]
		for x in range(line.length()):
			var tile := line[x]
			if not COLLISIONS.has(tile):
				continue
			var kind: Array = COLLISIONS[tile]
			var top_left := Vector2(x, y) * size
			var dimensions := Vector2(size, size)
			if tile == "B":
				# 每块脆岩为独立刚体，能力命中后可单独移除。
				var piece := _static_body(kind[0], kind[1])
				piece.position = top_left
				piece.set_meta("cell", Vector2i(x, y))
				_level.add_child(piece)
				_shape(piece, dimensions)
				if not _sprite(piece, "breakable", dimensions, Vector2.ZERO):
					_chip(piece, atlas, int(ids[y][x]), size, columns, Vector2.ZERO)
				continue
			if not colliders.has(tile):
				var body := _static_body(kind[0], kind[1])
				_level.add_child(body)
				colliders[tile] = body
			_shape(colliders[tile], Vector2(size, 4 if tile == "-" else size), top_left, tile == "-")
			var sprite := _chip(_level, atlas, int(ids[y][x]), size, columns, top_left)
			if sprite != null and TINTS.has(tile):
				sprite.modulate = TINTS[tile]


func _add_entity(entity: Dictionary) -> Node2D:
	var kind: String = entity["type"]
	var props: Dictionary = entity["props"]
	var pixel: Dictionary = entity["pixel"]
	var dimensions := Vector2(float(pixel["w"]), float(pixel["h"]))
	var node: Node2D
	if kind in SOLID_ENTITIES:
		var body := _static_body(StringName(kind), 4 if kind == "float_platform" else 2)
		_shape(body, Vector2(dimensions.x, minf(6.0, dimensions.y)) if kind == "float_platform" else dimensions,
			Vector2.ZERO, kind == "float_platform")
		node = body
	elif kind in TRIGGERS:
		var area := Area2D.new()
		area.collision_layer = 0
		area.collision_mask = actor_mask | (2 if kind == "pressure_plate" or kind == "acid" else 0)
		_shape(area, dimensions)
		area.body_entered.connect(_on_entity_entered.bind(area))
		area.body_exited.connect(_on_entity_exited.bind(area))
		node = area
	elif kind == "spawn":
		node = Marker2D.new()
	else:
		node = Node2D.new()
	node.name = String(entity["id"]).validate_node_name()
	node.position = Vector2(float(pixel["x"]), float(pixel["y"]))
	node.set_meta("whaleforge", entity)
	node.add_to_group(StringName("wf_" + kind))
	_level.add_child(node, true)
	var channel: String = props.get("channel", "")
	if not channel.is_empty() and kind in ["gate", "wind", "acid", "float_platform"]:
		var channels: Dictionary = _receivers[_level]
		if not channels.has(channel):
			channels[channel] = []
		channels[channel].append(node)

	var slot: String = {"spawn": "hippo_idle", "checkpoint": "checkpoint_corrupt" if props.get("state") == "corrupt" else "checkpoint"}.get(kind, kind)
	match kind:
		"gate":
			var remaining := dimensions.y
			while remaining > 0:
				var height := minf(16.0, remaining)
				_sprite(node, slot, Vector2(dimensions.x, height), Vector2(0, remaining - height))
				remaining -= height
		"teeth":
			var jaw := Vector2(dimensions.x, dimensions.y / 2)
			_sprite(node, "teeth_down", jaw, Vector2.ZERO)
			_sprite(node, "teeth_up", jaw, Vector2(0, jaw.y), true)
		"wind", "acid", "float_platform", "mirror_line":
			var swatches := {"wind": Color("#88bed54d"), "acid": Color("#49e4ad94"),
				"float_platform": Color("#c7a57c"), "mirror_line": Color("#bd8dff")}
			var marker := ColorRect.new()
			marker.color = swatches[kind]
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.size = dimensions if kind in ["wind", "acid"] else Vector2(dimensions.x, minf(5, dimensions.y))
			node.add_child(marker)
		_:
			if kind != "spike":
				_sprite(node, slot, dimensions, Vector2.ZERO, false, kind == "exit")
			else:
				var pivot := Node2D.new()
				pivot.position = dimensions / 2
				var direction: String = props.get("dir", "up")
				pivot.rotation_degrees = {"up": 0.0, "right": 90.0, "down": 180.0, "left": -90.0}.get(direction, 0.0)
				var box := Vector2(dimensions.y, dimensions.x) if direction in ["left", "right"] else dimensions
				node.add_child(pivot)
				_sprite(pivot, slot, box, -box / 2)
	return node


func _on_entity_entered(actor: Node2D, source: Area2D) -> void:
	var data: Dictionary = source.get_meta("whaleforge")
	var props: Dictionary = data["props"]
	if data["type"] == "exit" and not String(props.get("toRoom", "")).is_empty():
		exit_requested.emit(String(props["toRoom"]), String(props["toSpawnId"]), actor)
	entity_entered.emit(source, actor)
	notify_channel(source)


func _on_entity_exited(actor: Node2D, source: Area2D) -> void:
	entity_exited.emit(source, actor)
	notify_channel(source)


## 互动逻辑可调用此方法，例如触腕拔出骨栓后通知同频道的风道。
func notify_channel(source: Node2D) -> void:
	var data: Dictionary = source.get_meta("whaleforge", {})
	var props: Dictionary = data.get("props", {})
	var channel: String = props.get("channel", "")
	if channel.is_empty():
		return
	var receivers: Array[Node2D] = []
	var channels: Dictionary = _receivers.get(source.get_parent(), {})
	for receiver: Node2D in channels.get(channel, []):
		if is_instance_valid(receiver) and receiver != source:
			receivers.append(receiver)
	channel_changed.emit(channel, source, receivers)


func _add_decoration(deco: Dictionary, size: int) -> void:
	var origin := Vector2(float(deco["x"]), float(deco["y"])) * size
	var dimensions := Vector2.ONE * float(deco.get("scale", 1)) * size
	var kind: String = deco["type"]
	var layer := Node2D.new()
	layer.z_index = 1 if deco.get("layer") == "fg" else -1
	layer.set_meta("whaleforge", deco)
	_level.add_child(layer)
	var hanging: bool = deco.get("auto", false) and kind in ["deco_lamp", "deco_vine"]
	if hanging:
		dimensions.y *= 2
	_sprite(layer, "candle" if kind == "deco_candle" else kind, dimensions, origin, hanging)


func _static_body(group: StringName, layer: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.add_to_group(group)
	return body


func _shape(parent: CollisionObject2D, dimensions: Vector2, origin := Vector2.ZERO, oneway := false) -> void:
	var rectangle := RectangleShape2D.new()
	rectangle.size = dimensions
	var collision := CollisionShape2D.new()
	collision.shape = rectangle
	collision.position = origin + dimensions / 2
	collision.one_way_collision = oneway
	parent.add_child(collision)


func _chip(parent: Node2D, atlas: Texture2D, id: int, size: int, columns: int, origin: Vector2) -> Sprite2D:
	if atlas == null or id < 0:
		return null
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = Rect2(Vector2(id % columns, floori(float(id) / columns)) * size, Vector2.ONE * size)
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = origin
	parent.add_child(sprite)
	return sprite


func _sprite(parent: Node2D, slot: String, dimensions: Vector2, origin: Vector2, top := false, native := false) -> bool:
	var metadata: Dictionary = manifest.get("slots", {}).get(slot, {})
	var texture := _texture(String(metadata.get("path", "")))
	if texture == null:
		return false
	if metadata.get("source") == "ooo" and metadata.has("studyCrop"):
		var rect: Array = metadata["studyCrop"]
		var region := AtlasTexture.new()
		region.atlas = texture
		region.region = Rect2(rect[0], rect[1], rect[2], rect[3])
		texture = region
	var pixels := texture.get_size()
	var scale_factor := 1.0 if native and metadata.get("source") == "ooo" else minf(dimensions.x / pixels.x, dimensions.y / pixels.y)
	var margin := dimensions - pixels * scale_factor
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.scale = Vector2.ONE * scale_factor
	sprite.position = (origin + Vector2(margin.x / 2, 0 if top else margin.y)).round()
	parent.add_child(sprite)
	return true


func _texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _textures.has(path):
		var full_path := asset_directory.path_join(path)
		if ResourceLoader.exists(full_path):
			_textures[path] = load(full_path)
		elif FileAccess.file_exists(full_path):
			var image := Image.load_from_file(full_path)
			if image != null and not image.is_empty():
				_textures[path] = ImageTexture.create_from_image(image)
	return _textures.get(path)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
