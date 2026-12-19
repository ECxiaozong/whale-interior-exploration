extends Node2D
## A timed phase channel with a sealed electric jelly and room-authored cue positions.

const PALETTE := [Color("#54ccff"), Color("#c691ff")]
const ARC_SECONDS := 0.22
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
var lit_count := 0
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
	# 一相四拍，首帧只同步碰撞。第四拍才亮满四灯，并与实体换相共用同一时钟。
	var quarter := beat_seconds / 4.0
	var beat := floori(beat_clock / quarter + 0.000001) % 8
	var phase := beat >> 2
	var count := beat % 4
	var progress := fposmod(beat_clock, beat_seconds)
	warning = smoothstep(beat_seconds - quarter, beat_seconds, progress) if count == 3 else 0.0
	arc_left = maxf(0.0, arc_left - delta)
	if phase != active:
		if active >= 0:
			arc_left = minf(ARC_SECONDS, quarter)
			player.sound("plate_timer_tick", 9.0)
			player.sound("jelly_arc", 2.0)
		active = phase
		var boxes: Array = room.by_kind.get("Crate", []) + room.by_kind.get("Salt", [])
		var mimics: Array = room.by_kind.get("EchoMimic", [])
		for bank in banks:
			bank.set_phase(active, player, boxes, mimics)
	elif count > 0 and count != lit_count:
		player.sound("plate_timer_tick", 5.0)
	lit_count = 4 if count == 0 and arc_left > 0.0 else count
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
		node.draw_rect(slab, Color(tint, flash * 0.58))
		node.draw_rect(Rect2(slab.position, Vector2(size.x, 2)), Color(Color.WHITE, flash))

func _draw() -> void:
	if active < 0 or receivers.size() != 2 or not is_instance_valid(animal):
		return
	_paint_tiny_whale()
	for i in range(2):
		var point := receivers[i].round()
		var hue: Color = PALETTE[i]
		draw_rect(Rect2(point - Vector2(2, 5), Vector2(4, 10)), Color("#101f28"))
		draw_rect(Rect2(point - Vector2(1, 4), Vector2(2, 8)), hue.darkened(0.40 if i == active else 0.81))
	var first := countdown[0].position.round()
	var last := countdown[-1].position.round()
	var lip := Rect2(first.min(last) - Vector2(4, 2), Vector2(absf(last.x - first.x) + 8, 8))
	var stone := Color("#192c24")
	var bevel := Color("#2d4839")
	draw_rect(lip, stone)
	draw_rect(Rect2(lip.position + Vector2(1, 0), Vector2(lip.size.x - 2, 1)), bevel)
	draw_rect(Rect2(lip.position + Vector2(1, 7), Vector2(lip.size.x - 2, 1)), Color("#10231e"))
	var lamp_on: Color = PALETTE[active] if lit_count == 4 else PALETTE[1 - active]
	for i in range(4):
		var point := countdown[i].position.round()
		draw_rect(Rect2(point - Vector2(2, 1), Vector2(4, 3)), Color("#0e1c18"))
		if i < lit_count:
			draw_rect(Rect2(point - Vector2(1, 1), Vector2(3, 3)), lamp_on)
			draw_rect(Rect2(point, Vector2.ONE), Color.WHITE)
	if arc_left > 0.0:
		var endpoint := receivers[active].round()
		var start := animal.position.round()
		var direction := signf(endpoint.x - start.x)
		start.x += direction * 6
		var pulse := arc_left / ARC_SECONDS
		var zig := 1 if int(arc_left * 30.0) % 2 else -1
		var arc := PackedVector2Array([start])
		for i in range(1, 5):
			var tip := start.lerp(endpoint, i * 0.25).round()
			if i < 4:
				tip.y += zig * (3 if i == 2 else -2)
			arc.append(tip)
		draw_polyline(arc, Color(PALETTE[active], pulse), 3.0)
		draw_polyline(arc, Color(Color.WHITE, pulse), 1.0)
		draw_rect(Rect2(endpoint - Vector2(2, 3), Vector2(4, 6)), Color(Color.WHITE, pulse))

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
