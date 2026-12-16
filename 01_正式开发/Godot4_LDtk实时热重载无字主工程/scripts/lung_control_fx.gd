extends "res://scripts/lever_fx.gd".Lever
## A command is accepted once, by the same E target as an ordinary lever.
const WindHint := preload("res://scripts/lung_wind_hint_fx.gd")
var room: Node2D
var dock: AnimatableBody2D
var mode := ""
var flash := 0.0
var hint_fx: WindHint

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
		# 风扇已经停着时再按停风开关不会改变任何东西，指引玩家去试送风开关。
		if mode == "OFF":
			_nudge_wind_switch()
		return false
	elif mode == "ON":
		_dismiss_hint()
		room.set_meta("wind_hint_learned", true)
	flash = 4.0 / 60.0
	player.sound("switch_latch")
	room.observed.emit("toggle_phase", {"channel":channel, "phase":room.toggle_phases.get(channel, 0)})
	queue_redraw()
	return true

func emphasize_wind_hint(from_world: Vector2, seconds := 8.0) -> void:
	if mode != "ON":
		return
	_ensure_hint().trigger(from_world, seconds)

func _nudge_wind_switch() -> void:
	if room == null or room.get_meta("wind_hint_learned", false):
		return
	for other in room.by_kind.get("ToggleSwitch", []):
		if other == self or not other.has_method("emphasize_wind_hint"):
			continue
		var fields: Dictionary = other.get_meta("fields", {})
		if str(fields.get("channel", "")) == channel and str(fields.get("switch_mode", "")) == "ON":
			other.emphasize_wind_hint(global_position)
			return

func _ensure_hint() -> WindHint:
	if is_instance_valid(hint_fx):
		return hint_fx
	hint_fx = WindHint.new()
	hint_fx.name = "WindHintFx"
	hint_fx.z_index = -1
	add_child(hint_fx)
	return hint_fx

func _dismiss_hint() -> void:
	if is_instance_valid(hint_fx):
		hint_fx.dismiss()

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
	var hint_glow: float = hint_fx.glow() if is_instance_valid(hint_fx) else 0.0
	_light.energy = maxf(0.92 if flash > 0 else 0.18, 0.18 + hint_glow * 0.85)
	_light.texture_scale = 0.72 + hint_glow * 0.78
	_light.color = dock.accent() if dock else Color("#ffe28a")

func _draw() -> void:
	if dock:
		LungArt.draw_dock(self, dock.accent(), dock.progress, dock.travel.x != 0, _hint_phase if channel == "tier_d_plate" else -1.0)
	elif not mode.is_empty():
		LungArt.draw_fan(self, mode, flash)
	_draw_interaction_hint(false)
