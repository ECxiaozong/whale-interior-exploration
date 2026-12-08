extends "stomach_route_effects.gd"

const SHARD_CHANNEL_PREFIX := "A2_95:mirror_shard_"
const PERMANENT_SHORTCUT_GATES := {
	"A2_91": "heart_roof_gate",
	"A2_93": "stomach_lower_shortcut_gate",
}

var installed: Node
var installed_grid: Node
var decor: Array[Dictionary] = []

func _has_shard(index: int) -> bool:
	var key := SHARD_CHANNEL_PREFIX + str(index)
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
	var settings := preload("res://scripts/world_room_format.gd").fields(game.rooms[game.current].get("fieldInstances"))
	if not settings.get("numbered_stomach", false):
		return
	super._physics_process(dt)
	if not is_instance_valid(installed) or installed != game.room or not is_instance_valid(installed_grid) or installed_grid != game.room.grid:
		installed = game.room
		installed_grid = game.room.grid
		if PERMANENT_SHORTCUT_GATES.has(game.current) and not installed.channel_unlocked.is_connected(_keep_shortcut_gate_open):
			installed.channel_unlocked.connect(_keep_shortcut_gate_open)
		_install_markers()
	var hero: CharacterBody2D = game.player
	if settings.get("wall_rebound", false) and hero.is_on_wall() and not hero.is_on_floor() and Input.is_action_just_pressed("wr_jump"):
		var normal := hero.get_wall_normal()
		hero.velocity = Vector2(normal.x * 125.0, -236.0)
	if is_instance_valid(mirror):
		mirror.set_shard_count(_shard_count(), dt)
	for entry in decor:
		var art: Node2D = entry.art
		var f: Dictionary = entry.fields
		if art.mode == "shard" and art.visible:
			if hero.body_rect().grow(2.0).has_point(art.global_position):
				game.saved_unlocked_channels[SHARD_CHANNEL_PREFIX + str(int(f.mirror_shard))] = true
				art.hide()
				hero.sound("plate_press")
		elif art.mode == "thorn":
			art.position.y = float(entry.base_y) + sin(elapsed * 1.65 + float(f.phase_offset)) * float(f.travel_px)
			if hero.body_rect().grow(7.0).has_point(art.global_position):
				hero._hurt(1, "spike")
		art.queue_redraw()

func _keep_shortcut_gate_open(channel: String) -> void:
	if channel == PERMANENT_SHORTCUT_GATES.get(game.current, ""):
		game.saved_unlocked_channels[game.current + ":" + channel] = true

func _install_markers() -> void:
	for block in installed.by_kind.get("ToggleBlock", []):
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
	for plate in installed.by_kind.get("Plate", []):
		if plate.get_meta("fields").get("echo_only", false):
			plate.collision_mask = 16
	for marker in installed.by_kind.get("DesignNote", []):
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
		installed.add_child(art)
		decor.append({"art":art,"fields":f,"base_y":art.position.y})

class MarkerArt extends Node2D:
	var mode := ""
	func _draw() -> void:
		match mode:
			"shard":
				draw_colored_polygon(PackedVector2Array([Vector2(-5,3),Vector2(-3,-7),Vector2(6,-3),Vector2(2,6)]),Color("#9de4ff"))
				draw_line(Vector2(-2,-5),Vector2(2,-3),Color.WHITE)
			"thorn":
				draw_circle(Vector2.ZERO, 8, Color("#a93344"))
				draw_circle(Vector2.ZERO, 6.5, Color("#141527"))
				for i in range(8):
					var dir := Vector2.RIGHT.rotated(TAU * float(i) / 8.0)
					draw_line(dir * 6.0, dir * 10.0, Color("#e75c62"),1.5)
			"glyph":
				draw_rect(Rect2(-9,-6,18,10),Color("#d8b557"))
				draw_line(Vector2.ZERO,Vector2(0,-4),Color("#4b3428"),2.0)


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
