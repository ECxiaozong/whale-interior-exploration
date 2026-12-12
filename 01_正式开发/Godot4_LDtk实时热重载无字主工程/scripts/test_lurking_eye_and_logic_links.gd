extends SceneTree

const Wiring := preload("res://scripts/plate_gate_wiring_fx.gd")
const Eye := preload("res://scripts/lurking_eye_fx.gd")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const Format := preload("res://scripts/world_room_format.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("LURKING_EYE_LOGIC_FAIL ", message)

func entity(kind: String, id: String, x: int, y: int, fields: Dictionary) -> Dictionary:
	return {"__identifier": kind, "iid": id, "px": [x,y], "width": 16, "height": 16,
		"fieldInstances": Tiled.field_instances(fields)}

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	var room = game.room
	var data: Dictionary = room.level.duplicate(true)
	var eye_ent := entity(Tiled.ENTITY_CLASSES["猩红潜伏眼"], "eye", 40, 16, {})
	check(Format.valid_entity(eye_ent), "fieldless Tiled eye validates")
	var settings := Format.fields(data.fieldInstances)
	settings.mirror_y = 64
	data.fieldInstances = Tiled.field_instances(settings)
	for config in [[1, 1, 16, 48], [2, 1, 48, 16], [2, 2, 16, 48], [2, 2, 48, 16]]:
		var plate_count: int = config[0]
		var required: int = config[1]
		for layer in data.layerInstances:
			if layer.__identifier == "Entities":
				layer.entityInstances = [eye_ent,
					entity("Gate", "gate", 84, 16, {"channel":"test", "requires_plates":required}),
					entity("Plate", "left", 24, 90, {"linked_gate": {"entityIid":"gate"}, "channel":"other", "hold_seconds":2.0}),
					entity("Plate", "right", 128, 90, {"linked_gate":null, "channel":"test", "hold_seconds":2.0})]
				layer.entityInstances[1].width = config[2]
				layer.entityInstances[1].height = config[3]
				if plate_count == 1:
					layer.entityInstances.remove_at(2)
		room.clear_contents()
		room.build(data, game.player, {})
		var eye: Eye = room.entities.eye
		check(room.by_kind.LurkingEye == [eye] and eye.get_child_count() == 0, "manual decorative entity")
		var near := eye.position + Vector2(12, 0)
		eye.track(0.1, near, 64)
		check(eye.openness > 0 and eye.openness < 1 and eye.pupil.x > 0, "gradual opening and rightward tracking")
		eye.track(1, Vector2(near.x, 70), 64)
		check(eye.openness == 0, "opposite mirror side")
		eye.track(1, eye.position + Vector2.LEFT * 129, -1)
		check(eye.openness == 0, "out of range")
		eye.track(1, eye.position + Vector2.LEFT * 128, -1)
		check(eye.openness == 1 and eye.pupil.x < 0, "inclusive range without mirror")
		room.on_shot(null, near)
		check(eye.openness == 0 and eye.fright_left == 1.2, "shot snaps shut")
		eye.track(1.19, near, 64)
		check(eye.openness == 0, "remains spooked")
		eye.track(0.3, near, 64)
		check(eye.openness == 1, "resumes tracking")

		var gate: StaticBody2D = room.entities.gate
		var wire: Wiring = gate.get_meta("plate_wiring")
		check(wire.cores.size() == required and wire.branches.size() == plate_count, "both targeting conventions")
		var horizontal: bool = config[2] > config[3]
		var center := Vector2i(gate.position) - (Vector2i(20, 0) if horizontal else Vector2i(0, 20))
		check(wire.cores[0] + wire.cores[-1] == center * 2, "灯槽组居中嵌入门框")
		if required == 2:
			check(wire.cores[1] - wire.cores[0] == (Vector2i(0, 8) if horizontal else Vector2i(8, 0)), "双槽沿门框分开")
		elif plate_count > 1:
			check(wire.junction == center + Vector2i(8, 0), "横门任一板开门，线路沿门轴汇合")
		for i in plate_count:
			var path := wire.branches[i]
			check(path.size() > 1 and path[-1] == (wire.junction if not wire.trunk.is_empty() else wire.cores[i]), "branch terminal")
			check(path.any(func(p): return p.y == wire.mirror_row), "mirror crossing")
			for j in range(1, path.size()):
				check((path[j] - path[j-1]).length_squared() == 1, "orthogonal path")
		check(wire.trunk.is_empty() if required == 2 or plate_count == 1 else wire.trunk[-1] == wire.cores[0], "OR trunk / AND slots")
		room.make_entity(entity("Crate", "weight", 128, 90, {}), Vector2.ZERO)
		room.update_gates(0.02)
		check(gate.visible and wire.progress[-1] > 0 and wire.progress[-1] < 1, "signal travels before opening")
		room.update_gates(0.4)
		check(wire.lit.count(1) == 1 and gate.visible == (required == 2), "one live input")
		if required == 2:
			check(wire.lit == PackedByteArray([0, 1]), "右板仅点亮对应灯槽")
			room.entities.left.set_meta("hold_left", 2.0)
			room.update_gates(0.4)
			check(not gate.visible and wire.lit.count(1) == 2 and wire.flash_left > 0, "AND opens with both cores")
		room.entities.weight.collision_layer = 0
		room.update_gates(2.1)
		check(gate.visible and wire.lit.count(1) == 0, "momentary circuit resets")
	game.free()
	await create_timer(0.2, true, false, true).timeout
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orphans
	check(orphan_delta == 0.0, "orphan_delta=" + str(orphan_delta))
	if failures == 0:
		print("LURKING_EYE_LOGIC_PASS orphan_delta=0")
	quit(int(failures > 0))
