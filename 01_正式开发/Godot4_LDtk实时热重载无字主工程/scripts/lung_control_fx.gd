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
		_draw_dock()
	elif not mode.is_empty():
		_draw_fan()
	_draw_interaction_hint(false)

func _draw_dock() -> void:
	var tint: Color = dock.accent()
	var arm := Vector2(0,2)
	var tip := Vector2(lerpf(-5,5,dock.progress),-5).round()
	if channel == "tier_d_plate":
		# 暗水下保留粉色握把和基座的像素光边，不盖住虚实图标和交互键。
		var pulse := (sin(_hint_phase * 0.63) + 1.0) * 0.5
		var glint := tint.lightened(0.35 + pulse * 0.42)
		for i in 4:
			var span := Vector2(6+i*2, 8-i)
			draw_rect(Rect2(tip-span,span*2+Vector2.ONE),Color(tint,0.045 + 0.035*pulse))
		draw_rect(Rect2(-8,0,16,1),tint)
		for side in [-1,1]:
			draw_rect(Rect2(8 if side > 0 else -9,1,1,7),glint)
			draw_rect(Rect2(8 if side > 0 else -9,6,1,2),tint)
		var twinkle := tip + Vector2(-5 if tip.x < 0 else 5,-2)
		draw_rect(Rect2(twinkle-Vector2(1,0),Vector2(3,1)),glint)
		draw_rect(Rect2(twinkle-Vector2(0,1),Vector2(1,3)),glint)
		draw_rect(Rect2(twinkle,Vector2.ONE),Color.WHITE)
	draw_rect(Rect2(-8,1,16,7),Color("#102039"))
	for j in 10:
		var p := arm.lerp(tip,j/9.0).round()
		draw_rect(Rect2(p-Vector2.ONE,Vector2(3,3)),Color("#36526b"))
		draw_rect(Rect2(p,Vector2.ONE),tint.lightened(.32))
	draw_rect(Rect2(tip-Vector2(2,2),Vector2(5,4)),tint)
	draw_rect(Rect2(tip-Vector2(1,2),Vector2(3,1)),Color.WHITE)
	for i in 2:
		var cell := Rect2(-6 + i*7,3,5,3) if dock.travel.x else Rect2(-4,2+i*3,8,2)
		if dock.progress == float(i):
			draw_rect(cell,tint)
		else:
			for x in range(0,int(cell.size.x),2):
				for y in [0,cell.size.y-1]:
					draw_rect(Rect2(cell.position+Vector2(x,y),Vector2.ONE),tint.lightened(.3))

func _draw_fan() -> void:
	var gold := Color("#ffd158")
	var top := Color("#a7c5dd") if mode == "OFF" else gold
	var ink := Color("#101b31")
	var steel := Color("#52718c")
	var hub := Vector2(-3,2)
	draw_rect(Rect2(-8,-3,11,10),ink)
	draw_rect(Rect2(-7,-2,9,8),Color("#24374c"))
	draw_rect(Rect2(-8,6,11,2),steel)
	draw_rect(Rect2(-6,-4,7,2),top)
	for s in [-1,1]:
		for x in 3:
			draw_rect(Rect2(-3+s*(4+x),-3-x,1,2),top)
		draw_rect(Rect2(-3+s*4,6,1,1),Color.WHITE)
		for t in [-1,1]:
			draw_rect(Rect2(hub + Vector2(s*2,t*2)-Vector2.ONE,Vector2(3,2)),top)
			draw_rect(Rect2(hub + Vector2(s,t),Vector2.ONE),top)
	draw_rect(Rect2(hub,Vector2.ONE),Color.WHITE)
	if mode == "TOGGLE":
		for s in [-1,1]:
			draw_rect(Rect2(4,s*3,6,1),gold)
			for i in 3:
				draw_rect(Rect2(6-s*(3-i),s*(3-i),1,1),gold)
	else:
		for i in 3:
			draw_rect(Rect2(4,i*2-2,5-i%2,1),Color("#78faff"))
			draw_rect(Rect2(9-i%2,i*2-3,1,1),Color("#78faff"))
		if mode == "OFF":
			for i in 7:
				draw_rect(Rect2(4+i,-i+3,1,2),Color("#ff4956"))
	if flash > 0:
		for x in [-6,-3,0]:
			draw_rect(Rect2(x,-8,1,2),Color.WHITE)
