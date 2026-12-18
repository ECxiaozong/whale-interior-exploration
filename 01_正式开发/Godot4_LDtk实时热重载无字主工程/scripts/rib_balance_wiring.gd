extends Node2D
## Separate input traces terminate at the fixed header above the two moving bolts.
var plates: Array[Area2D] = []
var routes: Array[PackedVector2Array] = []
var gates: Array = []
var charge_age := PackedFloat32Array()
var header := PackedVector2Array()

static func install(room: Node2D) -> void:
	var wire := new()
	for gate in room.by_kind.get("Act3SlowGate", []):
		if gate.fields.get("channel") == "perm_double_crate_gate":
			wire.gates.append(gate)
	if wire.gates.size() < 2:
		wire.free()
		return
	wire.gates.sort_custom(func(a, b): return a.position.x < b.position.x)
	for gate in wire.gates:
		wire.header.append((Vector2(gate.get_meta("origin")) - Vector2.DOWN * (gate.get_meta("size").y * 0.5 + 3)).round())
	var hub := Vector2(wire.header[0])
	for plate in room.by_kind.get("Plate", []):
		var channel: String = plate.get_meta("fields").channel
		if channel not in wire.gates[0].required:
			continue
		var start: Vector2 = (Vector2(plate.position) + Vector2.DOWN * (plate.get_meta("size").y * 0.5)).round()
		var end := hub if channel == "low_pan" else Vector2(wire.header[-1])
		var path := PackedVector2Array([start, start + Vector2(0, 3)])
		if channel == "low_pan":
			# Follow the west shelf and the stepped masonry below the balance arm.
			path.append_array(PackedVector2Array([Vector2(44, start.y + 3), Vector2(44, 256),
				Vector2(112, 256), Vector2(112, 274), Vector2(243, 274), Vector2(243, 244),
				Vector2(273, 244), Vector2(273, 274), Vector2(437, 274), Vector2(437, 241),
				Vector2(end.x - 4, 241), Vector2(end.x - 4, end.y)]))
		else:
			path.append_array(PackedVector2Array([Vector2(468, start.y + 3), Vector2(468, 102),
				Vector2(455, 102), Vector2(455, 131), Vector2(467, 131), Vector2(467, 164),
				Vector2(end.x, 164)]))
		path.append(end)
		wire.plates.append(plate)
		wire.routes.append(path)
		wire.charge_age.append(-1.0)
	wire.z_index = 1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	wire.material = ink
	room.add_child(wire)

func _process(delta: float) -> void:
	var changed := false
	for i in plates.size():
		var active: bool = gates[0].latched or plates[i].get_meta("down", false)
		var next := minf(1.0, maxf(0.0, charge_age[i]) + delta) if active else -1.0
		if next != charge_age[i]:
			charge_age[i] = next
			changed = true
	if changed:
		queue_redraw()

func _draw() -> void:
	for i in routes.size():
		_draw_trace(routes[i], charge_age[i])
	_draw_trace(header, 1.0 if gates[0].latched else -1.0)
	for i in routes.size():
		var end := routes[i][-1]
		var lit := charge_age[i] >= 0.0
		for y in range(-3, 4):
			var half := 3 - absi(y)
			draw_rect(Rect2(end + Vector2(-half, y), Vector2(2 * half + 1, 1)), Color("#c19e72"))
		draw_rect(Rect2(end - Vector2.ONE, Vector2(3, 3)), Color("#7aead4") if lit else Color("#315265"))
		draw_rect(Rect2(end, Vector2.ONE), Color("#effff2") if lit else Color("#799292"))

func _draw_trace(points: PackedVector2Array, age: float) -> void:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i-1].distance_to(points[i])
	var head := age * (total + 24.0)
	var distance := 0.0
	for i in range(1, points.size()):
		var a := points[i-1]
		var b := points[i]
		var length := a.distance_to(b)
		if length < 1:
			continue
		draw_line(a + Vector2.DOWN, b + Vector2.DOWN, Color("#142533"), 1)
		draw_line(a, b, Color("#5e8386") if age < 0 else Color("#6eb3ac"), 1)
		var tail := clampf(head - 24.0 - distance, 0, length)
		var tip := clampf(head - distance, 0, length)
		if tip > tail:
			var heading := a.direction_to(b)
			draw_line((a + heading * tail).round(), (a + heading * tip).round(), Color("#c6fff1"), 2)
		distance += length
