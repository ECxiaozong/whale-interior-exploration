extends Node2D
## A timed phase channel with a sealed electric jelly and room-authored cue positions.

const PALETTE := [Color("#54ccff"), Color("#c691ff")]
const ARC_SECONDS := 0.18
const FISH_SPOTS := [Vector2(-11, -9), Vector2(0, -11), Vector2(11, -9),
	Vector2(11, 1), Vector2(10, 10), Vector2(0, 11), Vector2(-10, 10), Vector2(-11, 0)]

var animal: Node2D
var receivers: Array[Vector2] = []
var countdown: Array[Node2D] = []
var banks: Array = []
var room: Node
var player: Node2D
var active := -1
var beat_seconds := 2.0
var beat_clock := 0.0
var lit_count := 1
var warning := 0.0
var arc_left := 0.0
var rest_position := Vector2.ZERO
var fish_rng := RandomNumberGenerator.new()
var fish_offset := Vector2(-11, 0)
var fish_target := Vector2(-11, -9)
var fish_speed := 0.0
var fish_hold := 0.0
var fish_facing := 1
var fish_wag := 0.0

func configure(target_room: Node, hero: Node2D) -> bool:
	var channel := ""
	for jelly: Node2D in target_room.by_kind.get("ElectricJelly", []):
		channel = str(jelly.get_meta("fields").get("jelly_niche_channel", ""))
		if not channel.is_empty():
			animal = jelly
			break
	if channel.is_empty():
		return false
	var anchors: Array[Node2D] = [null, null]
	var lamps: Array[Node2D] = [null, null, null, null]
	for marker: Node2D in target_room.by_kind.get("DesignNote", []):
		var fields: Dictionary = marker.get_meta("fields")
		var side := int(fields.get("jelly_phase", -1))
		var index := int(fields.get("countdown_index", -1))
		if side >= 0 and side < anchors.size():
			anchors[side] = marker
		if index >= 0 and index < lamps.size():
			lamps[index] = marker
	if anchors.has(null) or lamps.has(null):
		return false
	for block: Node2D in target_room.by_kind.get("ToggleBlock", []):
		var fields: Dictionary = block.get_meta("fields")
		if fields.get("channel") == channel:
			banks.append(block)
	if banks.is_empty():
		return false
	beat_seconds = maxf(0.25, float(banks[0].get_meta("fields").get("beat_seconds", 2.0)))
	room = target_room
	player = hero
	z_index = 3
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	animal.modulate = Color(0.73, 0.79, 0.83)
	for child in animal.get_children():
		if child is PointLight2D:
			child.energy *= 0.58
	for mark in anchors:
		receivers.append(mark.position)
	countdown = lamps
	for mark in anchors + lamps:
		mark.hide()
	for bank in banks:
		bank.paint_override = _paint_platform
	rest_position = animal.position
	return true

func drives(block: Node2D) -> bool:
	return banks.has(block)

func step(delta: float) -> void:
	beat_clock = fposmod(beat_clock + delta, beat_seconds * 2.0)
	_swim_fish(delta)
	var phase := int(beat_clock / beat_seconds)
	var progress := fposmod(beat_clock, beat_seconds)
	var previous_lit_count := lit_count
	lit_count = mini(4, int(progress * 4.0 / beat_seconds) + 1)
	if phase != active or lit_count != previous_lit_count:
		player.sound("plate_timer_tick", 9.0 if phase != active else 5.0)
	warning = 1.0 - smoothstep(0.0, minf(0.30, beat_seconds * 0.25), beat_seconds - progress)
	arc_left = maxf(0.0, arc_left - delta)
	if phase != active:
		if active >= 0:
			arc_left = ARC_SECONDS
		active = phase
		var boxes: Array = room.by_kind.get("Crate", []) + room.by_kind.get("Salt", [])
		var mimics: Array = room.by_kind.get("EchoMimic", [])
		for bank in banks:
			bank.set_phase(active, player, boxes, mimics)
	for bank in banks:
		bank.queue_redraw()
	queue_redraw()

func _paint_platform(node: Node2D, size: Vector2, phase: int, solid: bool, _pending: bool, flash: float) -> void:
	var tint: Color = PALETTE[phase]
	var strength := 1.0 - 0.58 * warning if solid else 0.22
	var rim := Color(tint, strength)
	var slab := Rect2(-size * 0.5, size)
	node.draw_rect(slab, Color(tint.darkened(0.62), strength))
	node.draw_rect(Rect2(slab.position, Vector2(size.x, 2)), rim)
	node.draw_rect(Rect2(slab.position + Vector2(0, size.y - 2), Vector2(size.x, 1)), rim)
	for x in range(4, int(size.x) - 2, 8):
		node.draw_rect(Rect2(slab.position + Vector2(x, 5), Vector2(4, 2)), rim)
	if flash > 0.0 and solid:
		node.draw_rect(slab, Color(tint, flash * 0.32))

func _draw() -> void:
	if receivers.size() != 2 or not is_instance_valid(animal):
		return
	_paint_tiny_whale()
	for i in range(2):
		var point := receivers[i].round()
		var hue: Color = PALETTE[i]
		draw_rect(Rect2(point - Vector2(2, 5), Vector2(4, 10)), Color("#101f28"))
		draw_rect(Rect2(point - Vector2(1, 4), Vector2(2, 8)), hue.darkened(0.40 if i == active else 0.81))
	var first := countdown[0].position.round()
	var last := countdown[-1].position.round()
	var lip := Rect2(first - Vector2(4, 2), Vector2(last.x - first.x + 8, 8))
	var stone := Color("#192c24")
	var bevel := Color("#2d4839")
	draw_rect(lip, stone)
	draw_rect(Rect2(lip.position + Vector2(1, 0), Vector2(lip.size.x - 2, 1)), bevel)
	draw_rect(Rect2(lip.position + Vector2(1, 7), Vector2(lip.size.x - 2, 1)), Color("#10231e"))
	var upcoming: Color = PALETTE[1 - active]
	var lamp_on := upcoming.lerp(Color("#526362"), 0.24).darkened(0.18)
	for i in range(4):
		var point := countdown[i].position.round()
		draw_rect(Rect2(point - Vector2(2, 1), Vector2(4, 3)), Color("#0e1c18"))
		if i < lit_count:
			draw_rect(Rect2(point - Vector2(1, 0), Vector2(2, 2)), lamp_on)
	if arc_left > 0.0:
		var direction := 1 if active == 1 else -1
		var endpoint := receivers[active].round()
		var start := animal.position.round() + Vector2(direction * 6, 1)
		var bend := start.lerp(endpoint, 0.5).round()
		var arc := PackedVector2Array([start, bend + Vector2(-direction, -2),
			bend + Vector2(direction, 2), endpoint])
		draw_polyline(arc, Color(PALETTE[active], 0.62 * arc_left / ARC_SECONDS), 1.0)

func _swim_fish(delta: float) -> void:
	var remaining := fish_offset.distance_to(fish_target)
	if remaining < 0.45:
		fish_speed = 0.0
		fish_hold -= delta
		if fish_hold > 0.0:
			return
		var choices: Array[Vector2] = []
		for spot: Vector2 in FISH_SPOTS:
			if fish_offset.distance_to(spot) < 5.0:
				continue
			var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, fish_offset, spot)
			if nearest.length_squared() >= 88.0:
				choices.append(spot)
		if choices.is_empty():
			return
		fish_target = choices[fish_rng.randi_range(0, choices.size() - 1)]
		fish_hold = fish_rng.randf_range(0.25, 0.75)
		remaining = fish_offset.distance_to(fish_target)
	var forward := fish_offset.direction_to(fish_target)
	fish_speed = move_toward(fish_speed, lerpf(3.0, 11.0, smoothstep(0.0, 6.0, remaining)), delta * 22.0)
	fish_offset = fish_offset.move_toward(fish_target, delta * fish_speed)
	if absf(forward.x) > 0.25:
		fish_facing = 1 if forward.x > 0.0 else -1
	fish_wag += delta * fish_speed

func _paint_tiny_whale() -> void:
	var pixel := (rest_position + fish_offset).round()
	var glow := Color("#75edc7")
	var tail := -fish_facing * 2
	var flick := -1 if sin(fish_wag * 2.0) >= 0.0 else 0
	draw_rect(Rect2(pixel + Vector2(-1, 0), Vector2(3, 1)), glow)
	draw_rect(Rect2(pixel + Vector2(fish_facing, -1), Vector2(1, 1)), glow)
	draw_rect(Rect2(pixel + Vector2(tail, flick), Vector2(1, 2)), glow.darkened(0.26))
