extends Node
## 挂在主场景根节点下，一场一个文件。仅订阅已有玩法信号和读取房间状态。
const Format := preload("res://scripts/world_room_format.gd")
const SPIRITS := ["puffer", "shrimp", "octopus"]

@export var enabled := false
@export var log_path := ""
var _file: FileAccess
var _start_ms: int
var _game
var _hero
var _room_id := ""
var _known_abilities := {}
var _channels := {}
var _wall_cells := {}
var _seen_walls := {}
var _before_altar := {}
var _death_cause := "unknown"
var _hard_launch := false
var _registered_k3 := false

static func cli_path(args: PackedStringArray) -> String:
	var index := args.find("--playtest-log")
	if index >= 0 and index + 1 < args.size() and not args[index + 1].begins_with("--"):
		return args[index + 1]
	return ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	set_physics_process(false)
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	if args.has("--playtest-log"):
		log_path = cli_path(args)
		if log_path.is_empty():
			push_error("--playtest-log 缺少文件路径")
			return
	elif not enabled:
		return
	if log_path.is_empty():
		log_path = "user://playtest_%d_%d.jsonl" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(log_path):
		push_error("试玩日志已存在：" + log_path)
		return
	_file = FileAccess.open(log_path, FileAccess.WRITE)
	if _file == null:
		push_error("无法打开试玩日志：" + log_path)
		return
	_start_ms = Time.get_ticks_msec()
	_game = get_parent()
	if _game.is_node_ready():
		_bind_game()
	else:
		_game.ready.connect(_bind_game, CONNECT_ONE_SHOT)

func _bind_game() -> void:
	_hero = _game.player
	_hero.observed.connect(_observed)
	_hero.shot_fired.connect(_shot)
	_hero.died.connect(_death)
	_hero.altar_touched.connect(_altar)
	_hero.orange_taken.connect(_orange)
	_hero.special_orange_taken.connect(_orange)
	_game.get_node("Source/World").child_entered_tree.connect(_room_added)
	if is_instance_valid(_game.room):
		_room_added(_game.room)
	process_priority = 100
	set_process(true)
	process_physics_priority = 100
	set_physics_process(true)

func _write(event: String, data: Dictionary = {}) -> void:
	if _file == null:
		return
	var elapsed := Time.get_ticks_msec() - _start_ms
	data.merge({"event": event, "ts_ms": elapsed, "room_id": _room_id})
	if event == "ability_unlock":
		data["elapsed_ms"] = elapsed
	_file.store_line(JSON.stringify(data))
	_file.flush()
	if _file.get_error() != OK:
		push_error("试玩日志写入失败：" + log_path)
		_file.close()
		_file = null
		set_process(false)
		set_physics_process(false)

func campaign_complete() -> void:
	_write("campaign_complete")

func _room_added(node: Node) -> void:
	if not node.has_signal("channel_unlocked"):
		return
	var previous := _room_id
	_room_id = _game.current
	_hard_launch = false
	_channels.clear()
	for key in _game.saved_unlocked_channels.merged(_game.temp_unlocked_channels):
		if str(key).begins_with(_room_id + ":"):
			_channels[str(key).trim_prefix(_room_id + ":")] = true
	for spirit in SPIRITS:
		_known_abilities[spirit] = _hero.get(spirit + "_unlocked")
	node.connect("channel_unlocked", _channel)
	# enter() 此时已选好房号，但还没有 build()。用同一份已加载房间数据列出可发现物。
	var oranges := []
	var walls := []
	_wall_cells.clear()
	for layer in _game.rooms[_room_id].layerInstances:
		if layer.__identifier == "Entities":
			for entity in layer.entityInstances:
				if entity.__identifier in ["Orange", "SpecialOrange"]:
					oranges.append(Format.fields(entity.fieldInstances).orange_id)
		elif layer.__identifier == "FakeWall":
			walls = _index_walls(layer)
	_write("room_enter", {"from_room": previous, "oranges": oranges, "fake_walls": walls})

func _index_walls(layer: Dictionary) -> Array:
	# 四邻接的一片墙算一个秘密，用最靠上的首格标识，重访仍对应同一片。
	var remaining := {}
	var width := int(layer.__cWid)
	for i in layer.intGridCsv.size():
		if layer.intGridCsv[i] != 0:
			remaining[Vector2i(i % width, floori(float(i) / width))] = true
	var ids := []
	for first: Vector2i in remaining.keys():
		if not remaining.erase(first):
			continue
		var id := "wall_%d_%d" % [first.x, first.y]
		ids.append(id)
		var stack: Array[Vector2i] = [first]
		while not stack.is_empty():
			var cell: Vector2i = stack.pop_back()
			_wall_cells[cell] = id
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if remaining.erase(cell + direction):
					stack.append(cell + direction)
	return ids

func _observed(event: String, data: Dictionary) -> void:
	if event == "health_change" and data.cause == "altar":
		# 主场景只在成功提交检查点后替换这个字典；可分辨同一祭坛重存与写盘失败。
		_before_altar = _game.saved_collected
	elif event == "player_damage":
		_hard_launch = false
		if data.after == 0 and data.before > 0:
			_death_cause = "ghost" if data.cause == "head" else data.cause
	elif event == "room_reset":
		_hard_launch = false

func _death() -> void:
	var p: Vector2 = _hero.position
	_write("death", {"x": p.x, "y": p.y, "cause": _death_cause})
	_death_cause = "unknown"
	_hard_launch = false

func _altar(area: Area2D) -> void:
	if is_same(_before_altar, _game.saved_collected):
		return
	_write("altar_save", {"altar_id": area.get_meta("iid")})
	var spirit := str(area.get_meta("fields").ability).to_lower()
	if spirit in SPIRITS and not _known_abilities[spirit] and _hero.get(spirit + "_unlocked"):
		_known_abilities[spirit] = true
		_write("ability_unlock", {"ability": spirit})

func _orange(area: Area2D) -> void:
	_write("orange_collect", {"orange_id": area.get_meta("fields").orange_id})

func _channel(ch: String) -> void:
	if _channels.has(ch):
		return
	_channels[ch] = true
	var data := {"channel": ch}
	for kind in ["HeavyAnchor", "PurpleCandle", "LoosePlug"]:
		for object in _game.room.by_kind.get(kind, []):
			if object.get_meta("fields").get("channel") == ch:
				data["object_id"] = object.get_meta("iid")
				if kind == "HeavyAnchor":
					data["knowledge"] = "K17"
				elif kind == "PurpleCandle":
					data["knowledge"] = "K12"
				_write("channel_unlock", data)
				return
	_write("channel_unlock", data)

func _shot(aim: Vector2, hit: Object, recoil: bool) -> void:
	if _hard_launch and recoil and aim.y > 0 and hit == null and not _hero.is_on_floor():
		if not _registered_k3:
			_write("knowledge_unlock", {"knowledge": "K3"})
			_registered_k3 = true
	_hard_launch = recoil and aim.y > 0 and is_instance_valid(hit)

func _physics_process(_delta: float) -> void:
	var room = _game.room
	if not is_instance_valid(room) or not is_instance_valid(room.grid):
		return
	if _hero.is_on_floor() and _hero.velocity.y >= 0:
		_hard_launch = false
	for ch in room.salt_activation_times:
		_channel(ch)

func _process(_delta: float) -> void:
	var room = _game.room
	if _wall_cells.is_empty() or not is_instance_valid(room) or not is_instance_valid(room.grid):
		return
	var tiles: TileMapLayer = room.grid.fake_walls
	if tiles == null:
		return
	var cell := tiles.local_to_map(tiles.to_local(_hero.body_rect().get_center()))
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var id: String = _wall_cells.get(cell + Vector2i(dx, dy), "")
			var key := _room_id + ":" + id
			if not id.is_empty() and not _seen_walls.has(key):
				_seen_walls[key] = true
				_write("channel_unlock", {"channel": id, "knowledge": "K14"})

func _exit_tree() -> void:
	if _file != null:
		_write("session_end")
		if _file != null:
			_file.close()
			_file = null

func is_recording() -> bool:
	return _file != null
