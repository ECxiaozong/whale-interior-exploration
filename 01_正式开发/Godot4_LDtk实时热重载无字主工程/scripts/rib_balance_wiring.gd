extends Node2D
## Separate input traces terminate at the fixed header above the two moving bolts.
const Link := preload("res://scripts/switch_link_fx.gd")
var plates: Array[Area2D] = []
var traces: Array[Link.Trace] = []
var bridge := Link.Trace.new()
var clock := 0.0
var gates: Array = []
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
	wire.bridge.route(wire.header)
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
		var trace := Link.Trace.new()
		trace.route(path)
		wire.traces.append(trace)
	wire.z_index = 3
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	wire.material = ink
	room.add_child(wire)

func _process(delta: float) -> void:
	clock += delta
	for i in plates.size():
		var active: bool = gates[0].latched or plates[i].get_meta("down", false)
		traces[i].tick(active, delta, clock > delta)
	bridge.tick(gates[0].latched, delta, clock > delta)
	queue_redraw()

func _draw() -> void:
	bridge.paint(self, clock)
	for i in traces.size():
		traces[i].paint(self, clock)
		var end := traces[i].points[-1]
		var lit := traces[i].powered
		for y in range(-3, 4):
			var half := 3 - absi(y)
			draw_rect(Rect2(end + Vector2(-half, y), Vector2(2 * half + 1, 1)), Link.INK)
		draw_rect(Rect2(end - Vector2.ONE, Vector2(3, 3)), Link.MINT if lit else Link.IDLE)
		draw_rect(Rect2(end, Vector2.ONE), Link.PEAK if lit else Link.INK)
	for gate in gates:
		bridge.frame(self, gate.position, gate.get_meta("size"), 0.0)
