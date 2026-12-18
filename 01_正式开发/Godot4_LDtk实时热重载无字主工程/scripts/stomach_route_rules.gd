extends "stomach_route_effects.gd"

const GateMode := preload("res://scripts/gate_mode_fx.gd")
const PERMANENT_SHORTCUT_GATES := {
	"A2_91": "heart_roof_gate",
	"A2_93": "stomach_lower_shortcut_gate",
}

var decor: Array[Dictionary] = []
var shrine_gate: StaticBody2D
var shrine_lip: StaticBody2D

# A2_12 上层登坛，授虾后从坛沿左侧落入下层试射区。两层共用一扇门。
func _step_shrine(room: Node) -> void:
	var rocks: Dictionary = room.grid.broken_cells
	for y in range(10, 13):
		var left := Vector2i(19, y)
		var right := Vector2i(20, y)
		if rocks.has(left) and rocks.has(right):
			if is_instance_valid(shrine_gate):
				shrine_gate.free()
				if is_instance_valid(shrine_lip):
					shrine_lip.free()
				game.player.sound("gate_open")
				_save_shrine_passage(left, right)
			return
	var feet: Vector2 = game.player.position / 16.0
	var armed: bool = game.player.shrimp_unlocked
	if not is_instance_valid(shrine_gate):
		# 不依赖进房方向。只在身体越过坛沿后落闸，兼容空中按 E 和祭坛读档。
		var left_edge: float = game.player.body_rect().position.x / 16.0
		if feet.x >= 19 or left_edge < (15 if armed else 16):
			return
		if feet.y > 5.1 and not (armed and game.player.nearby_altar() != null):
			return
		shrine_gate = _bone_gate(room, Rect2(14, 2, 1, 13))
		if not armed:
			# 空手时补齐坛沿的一格，防止掉下去后无法登坛。
			shrine_lip = _bone_gate(room, Rect2(15, 2, 1, 3))
		game.player.sound("teeth_snap")
	if armed and is_instance_valid(shrine_lip):
		shrine_lip.free()

func _bone_gate(parent: Node, bounds: Rect2) -> StaticBody2D:
	var gate := StaticBody2D.new()
	gate.position = bounds.get_center() * 16
	gate.set_meta("surface", "hard_rough")
	preload("res://scripts/room_grid.gd").collision(gate, bounds.size * 16)
	var art := preload("res://scripts/door_gate_fx.gd").BoneGateFX.new()
	art.configure(bounds.size * 16)
	gate.add_child(art)
	parent.add_child(gate)
	return gate

# 只合并已经打通的一行，死亡和重启保留通路，不提交其它临时进度。
func _save_shrine_passage(left: Vector2i, right: Vector2i) -> void:
	var cells: Dictionary = game.saved_broken_rocks.get_or_add("A2_12", {})
	cells[left] = true
	cells[right] = true
	if not game.save_enabled:
		return
	var state: Dictionary = game.SaveStore.read_save(game._world_path, game.override_path)
	if state.is_empty() or not state.abilities.shrimp:
		return
	var saved: Array = state.get_or_add("broken_rocks", {}).get_or_add("A2_12", [])
	for cell in [left, right]:
		if not saved.any(func(pair: Array): return Vector2i(pair[0], pair[1]) == cell):
			saved.append([cell.x, cell.y])
	game._persist(state)

func _shard_key(index: int) -> String:
	return "%s:mirror_shard_%d" % [game.room.settings.get("mirror_shard_room", "A2_95"), index]

func _has_shard(index: int) -> bool:
	var key := _shard_key(index)
	return game.saved_unlocked_channels.has(key) or game.temp_unlocked_channels.has(key)

func _shard_count() -> int:
	var total := 0
	for index in range(1, 6):
		if _has_shard(index):
			total += 1
	return total

func _physics_process(dt: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.room):
		return
	var room: Node = game.room
	if game.current == "A2_12":
		_step_shrine(room)
	var settings: Dictionary = room.settings
	var has_act2_platform := false
	for raft in room.by_kind.get("Act2Platform", []):
		var rf: Dictionary = raft.get_meta("fields")
		if rf.has("crumble_delay") or rf.has("lift_height") or rf.has("bubble_height"):
			has_act2_platform = true
			break
	var timed_valves: bool = settings.get("act") == 4 and room.by_kind.has("ToggleBlock")
	if not settings.numbered_stomach and not has_act2_platform and not timed_valves:
		return
	var rebuilt: bool = room.grid.get_instance_id() != last_grid_id
	super._physics_process(dt)
	if not settings.numbered_stomach:
		return
	if rebuilt:
		if PERMANENT_SHORTCUT_GATES.has(game.current) and not room.channel_unlocked.is_connected(_keep_shortcut_gate_open):
			room.channel_unlocked.connect(_keep_shortcut_gate_open)
		_install_markers(room)
	var hero: CharacterBody2D = game.player
	if settings.wall_rebound and hero.is_on_wall() and not hero.is_on_floor() and Input.is_action_just_pressed("wr_jump"):
		var normal := hero.get_wall_normal()
		hero.velocity = Vector2(normal.x * 125.0, -236.0)
	if is_instance_valid(mirror):
		mirror.set_shard_count(_shard_count(), dt)
	for entry in decor:
		var art: Node2D = entry.art
		var f: Dictionary = entry.fields
		if art.mode == "shard" and art.visible:
			if hero.body_rect().grow(2.0).has_point(art.global_position):
				game.saved_unlocked_channels[_shard_key(int(f.mirror_shard))] = true
				art.hide()
				hero.sound("plate_press")
		elif art.mode == "thorn":
			art.position.y = float(entry.base_y) + sin(elapsed * 1.65 + float(f.phase_offset)) * float(f.travel_px)
			if hero.body_rect().grow(7.0).has_point(art.global_position):
				hero._hurt(1, "spike")

func _keep_shortcut_gate_open(channel: String) -> void:
	if channel == PERMANENT_SHORTCUT_GATES.get(game.current, ""):
		for gate in game.room.by_kind.get("Gate", []):
			var f: Dictionary = gate.get_meta("fields")
			if str(f.channel) == channel and f.get("gate_mode", GateMode.AUTO) == GateMode.AUTO:
				game.saved_unlocked_channels[game.current + ":" + channel] = true

func _install_markers(room: Node) -> void:
	for block in room.by_kind.get("ToggleBlock", []):
		var tint: String = str(block.get_meta("fields").get("room_tint", ""))
		if tint.is_empty():
			continue
		if tint == "red":
			for child in block.get_children():
				if child is CollisionShape2D:
					child.one_way_collision = true
					child.one_way_collision_margin = 1.0
			block.add_to_group("one_way")
		var overlay := PhaseInk.new()
		overlay.block = block
		overlay.tint = Color("#edca48") if tint == "yellow" else Color("#ce424e")
		block.add_child(overlay)
	decor.clear()
	for marker in room.by_kind.get("DesignNote", []):
		var f: Dictionary = marker.get_meta("fields")
		var art := MarkerArt.new()
		art.position = marker.position
		art.z_index = 4
		if f.has("mirror_shard"):
			art.mode = "shard"
			art.visible = not _has_shard(int(f.mirror_shard))
		elif f.has("thorn_ball"):
			art.mode = "thorn"
		elif f.has("route_marker"):
			art.mode = "glyph"
		else:
			art.free()
			continue
		room.add_child(art)
		decor.append({"art":art,"fields":f,"base_y":art.position.y})

class MarkerArt extends Node2D:
	const PIXELS := {
		"shard": [
			"..........s", "........shs", "......shhhs", "....shhhwws",
			"..shhhwwwhs", ".shhwwwhhds", "..swwwhddds", "..swhdddbbs",
			"...sdddbbbs", "...sddbbbbs", "....sbbbhhs", "....sbbhhhs",
			".....shhhhs", ".....shhs", "......ss", "......s",
		],
		"thorn": [
			".......rr", ".......rr", "..r...rrrr...r", "...rrrrrrrrrr",
			"....rrddddrr", "...rrddddddrr", "..rrddddddddrr",
			"rrrrddddddddrrrr", "rrrrddddddddrrrr",
			"..rrddddddddrr", "...rrddddddrr", "....rrddddrr",
			"...rrrrrrrrrr", "..r...rrrr...r", ".......rr", ".......rr",
		],
		"glyph": [
			"", "", ".ssssssssssssss", "shhhhhhhhhhhhhhs", "shbbbbddbbbbbbhs",
			"shbbbbddbbbbbbhs", "shbbbbddbbbbbbhs", "shbbbbddbbbbbbhs",
			"shbbbbddbbbbbbhs", "shbbbbbbbbbbbbhs", "shbbbbbbbbbbbbhs", "shhhhhhhhhhhhhhs",
			".ssssssssssssss",
		],
	}
	const INKS := {
		"shard": {"s": Color("#d5f4fa"), "h": Color("#80acbd"), "b": Color("#50657b"), "w": Color.WHITE, "d": Color("#22334c")},
		"thorn": {"r": Color("#e75c62"), "d": Color("#141527")},
		"glyph": {"s": Color("#9e723f"), "h": Color("#f9d77a"), "b": Color("#d8b557"), "d": Color("#4b3428")},
	}
	static var textures: Dictionary = {}
	var mode := ""
	var glint_time := 0.0
	var art_texture: ImageTexture

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art_texture = texture_for(mode)
		set_process(mode == "shard")
		if mode == "shard":
			var silver := CanvasItemMaterial.new()
			silver.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			material = silver

	func _process(delta: float) -> void:
		if visible:
			glint_time = fmod(glint_time + delta, 2.4)
			queue_redraw()

	static func texture_for(kind: String) -> ImageTexture:
		if not textures.has(kind):
			var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
			var rows: Array = PIXELS[kind]
			var ink: Dictionary = INKS[kind]
			for y in rows.size():
				var row: String = rows[y]
				for x in row.length():
					if ink.has(row[x]):
						image.set_pixel(x, y, ink[row[x]])
			textures[kind] = ImageTexture.create_from_image(image)
		return textures[kind]

	func _draw() -> void:
		draw_texture(art_texture, Vector2(-8, -8))
		if mode == "shard":
			var reach := roundi(3.0 * maxf(0.0, 1.0 - absf(glint_time - 0.32) / 0.32))
			if reach > 0:
				var tip := Vector2(2, -7)
				draw_rect(Rect2(tip - Vector2(reach, 0), Vector2(2 * reach + 1, 1)), Color.WHITE)
				draw_rect(Rect2(tip - Vector2(0, reach), Vector2(1, 2 * reach + 1)), Color.WHITE)


class PhaseInk extends Node2D:
	var block: Node
	var tint: Color
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if not is_instance_valid(block):
			return
		var size: Vector2 = block.get_meta("size")
		for cell in range(int(size.x/16)):
			for row in range(int(size.y/16)):
				var box := Rect2(-size*.5 + Vector2(cell*16+1,row*16+1),Vector2(14,14))
				if block.is_solid:
					draw_rect(box,tint.darkened(.77))
				draw_rect(box,tint if block.is_solid else Color(tint,.55),false,1.0)
