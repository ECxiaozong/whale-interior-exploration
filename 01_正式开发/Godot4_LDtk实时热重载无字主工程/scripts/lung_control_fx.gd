extends "res://scripts/lever_fx.gd".Lever
## A command is accepted once, by the same E target as an ordinary lever.
var room: Node2D
var dock: AnimatableBody2D
var mode := ""
var flash := 0.0

func bind_controls(owner_room: Node2D) -> void:
	room = owner_room
	var f: Dictionary = get_meta("fields")
	mode = f.get("switch_mode", "")
	if mode.is_empty():
		for gate in room.by_kind.get("Act3SlowGate", []):
			if gate.fields.get("channel") == channel and gate.fields.has("move_axis"):
				dock = gate
				break
	var paint := CanvasItemMaterial.new()
	paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = paint

func can_interact(player: Node2D) -> bool:
	if not super.can_interact(player):
		return false
	return not mode.is_empty() or (is_instance_valid(dock) and dock.can_depart())

func interact_now(player: Node2D) -> bool:
	if not can_interact(player):
		return false
	if mode.is_empty():
		dock.depart()
	elif not _command_fans():
		return false
	flash = 4.0 / 60.0
	player.sound("switch_latch")
	room.observed.emit("toggle_phase", {"channel":channel, "phase":room.toggle_phases.get(channel, 0)})
	queue_redraw()
	return true

func _command_fans() -> bool:
	var targets := []
	var changed := false
	for fan in room.by_kind.get("Act3LungFan", []):
		if fan.channel == channel and not fan.reverse_on_toggle:
			targets.append(fan)
			if mode == "TOGGLE" or fan.enabled != (mode == "ON"):
				changed = true
	if not changed:
		return false
	# Preserve the shared phase for existing interlocks. Only mixed defaults
	# need a per-fan inversion to represent ON/OFF faithfully.
	var first = targets[0]
	var desired: bool = not first.enabled if mode == "TOGGLE" else mode == "ON"
	var flipped: bool = desired != first.default_on
	room.toggle_phases[channel] = int(flipped)
	for fan in targets:
		fan.command(not fan.enabled if mode == "TOGGLE" else mode == "ON", flipped)
	return true

func tick_switch(dt: float, player: Node2D, boxes: Array) -> void:
	super.tick_switch(dt,player,boxes)
	if flash > 0 or dock:
		flash = maxf(0.0,flash-dt)
		queue_redraw()
	_light.energy = 0.92 if flash > 0 else 0.18
	_light.color = dock.accent() if dock else Color("#ffe28a")

func _draw() -> void:
	if dock:
		LungArt.draw_dock(self, dock.accent(), dock.progress, dock.travel.x != 0, _hint_phase if channel == "tier_d_plate" else -1.0)
	elif not mode.is_empty():
		LungArt.draw_fan(self, mode, flash)
	_draw_interaction_hint(false)
