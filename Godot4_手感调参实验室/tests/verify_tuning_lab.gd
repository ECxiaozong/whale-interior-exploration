extends SceneTree
## Run after --import. Drive the same GUI, events and CharacterBody2D used by F5.
const LAB := preload("res://scenes/lab.tscn")
const FRONT := preload("res://scripts/lab.gd")
var lab: FRONT
var failures := PackedStringArray()
var test_path := "user://verify_tuning_%s.json" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
		printerr("FAIL  ", reason)

func ticks(count: int) -> void:
	for i: int in count:
		await physics_frame

func key_down(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func _run() -> void:
	var version := Engine.get_version_info()
	check([version.major, version.minor, version.patch] == [4, 4, 1], "Godot 4.4.1 required")
	if not root.has_node("AudioManager"):
		var manager := preload("res://scripts/audio_manager.gd").new()
		manager.name = "AudioManager"
		root.add_child(manager)
	root.size = Vector2i(1280, 720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	for i: int in 4:
		key_down([KEY_F1, KEY_F2, KEY_F3, KEY_F4][i])
		await ticks(5)
		check(lab.arena.index == i+1 and lab.world.get_child_count() == 1, "F%d switch" % (i+1))
		check(lab.arena.player.is_on_floor(), "F%d spawn must be supported" % (i+1))
	key_down(KEY_F1)
	await ticks(6)
	var p := lab.arena.player
	var spawn := p.position
	var h1 := await jump_height(13.0)
	var h2 := await jump_height(23.0)
	check(h2 > h1 + 2 and h1 > 1, "jump slider must change measured height")
	print("Jump peaks (tiles)  ", h1, " -> ", h2)
	var d1 := await shoot_span(3.0)
	var d2 := await shoot_span(8.0)
	check(absf(d1-3) < 0.1 and absf(d2-8) < 0.1, "wall pulse must travel the configured distance")
	print("Hard recoil spans (tiles)  ", d1, " -> ", d2)
	check(spawn.distance_to(p.room_spawn) < 1.0, "range origin drift")
	lab.export_path = test_path
	for id: String in lab.tuning.spec.presets:
		lab.preset_buttons[id].pressed.emit()
		check(lab.tuning.preset == id and p.cfg == lab.tuning.values, "live preset " + id)
		for field: String in lab.tuning.spec.presets[id]:
			check(is_equal_approx(lab.tuning.read(field), lab.tuning.spec.presets[id][field]), "preset value "+field)
		lab.sliders["shrimp.hitstop_frames"].value = 6
		lab.export_button.pressed.emit()
		check(FileAccess.file_exists(test_path) and lab.status.text.begins_with("Saved"), "export "+id)
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(test_path))
		check(saved is Dictionary and recursive_equal(saved, lab.tuning.values), "complete JSON round trip "+id)
	lab.tuning.apply_preset("Calibrated Baseline")
	check(recursive_equal(p.cfg, lab.tuning.baseline), "full baseline reset")
	var custom := p.cfg.duplicate(true)
	key_down(KEY_TAB)
	check(not lab.sidebar.visible, "Tab hides tuning")
	key_down(KEY_TAB)
	key_down(KEY_T)
	check(not lab.arena.trace.visible, "T hides samples")
	key_down(KEY_T)
	await check_materials()
	await check_water()
	await check_whale()
	check(recursive_equal(lab.tuning.values, custom), "baseline after switching")
	DirAccess.remove_absolute(test_path)
	root.remove_child(lab)
	lab.free()
	var audio := root.get_node("AudioManager")
	audio.stop_all()
	check(audio.get_child_count() == 0, "audio teardown")
	# The audio mixer may hold a playback reference until its next mix cycle.
	await create_timer(0.15, true, false, true).timeout
	await process_frame
	if failures.is_empty():
		print("GODOT_TUNING_LAB_PASS")
	quit(0 if failures.is_empty() else 1)

func recursive_equal(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not recursive_equal(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i: int in a.size():
			if not recursive_equal(a[i], b[i]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(a, b)
	return a == b

func jump_height(speed: float) -> float:
	lab._station(0)
	lab.sliders["movement.jump_speed"].value = speed
	await ticks(5)
	var p := lab.arena.player
	var start := p.position.y
	var top := start
	key_down(KEY_SPACE)
	for frame: int in 120:
		await physics_frame
		top = minf(top, p.position.y)
	check(not lab.arena.trace.active and lab.arena.trace.kind == "jump", "landed jump summary")
	check(absf((start-top)/16-lab.arena.trace.peak)<0.03, "peak vs sampled coordinates")
	return (start-top)/16

func shoot_span(distance: float) -> float:
	lab._station(0)
	lab.sliders["shrimp.hard_tiles"].value = distance
	await ticks(6)
	var p := lab.arena.player
	var start := p.position.x
	var far := start
	var size_px := lab.display.size
	var factor := minf(size_px.x/320, size_px.y/180)
	var aim_px := lab.world.canvas_transform * (p._center()-Vector2(34,0))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = lab.display.global_position + (size_px-Vector2(320,180)*factor)*0.5 + aim_px*factor
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	var frozen := 0
	for frame: int in 35:
		await physics_frame
		far = maxf(far, p.position.x)
		if p.frozen_this_tick:
			frozen += 1
	check(frozen == 2 and lab.arena.trace.kind == "shot", "hard contact and exactly two frozen ticks")
	check(absf((far-start)/16-lab.arena.trace.span)<0.03, "span vs sampled coordinates")
	return (far-start)/16

func check_materials() -> void:
	key_down(KEY_F2)
	await ticks(4)
	var room := lab.arena
	for i: int in 4:
		room.go_to(i)
		var p := room.player
		p.position = Vector2((i*10+3)*16+8.1, (room.DECK-1)*16)
		await ticks(1)
		var hit := p._ray(Vector2.LEFT, 0.22)
		check(hit.get("collider") == room.wall and p._material(hit) == [i%2==0, i<2], "wall permissions "+str(i))

func check_water() -> void:
	key_down(KEY_F3)
	await ticks(4)
	var room := lab.arena
	room.go_to(2)
	await ticks(4)
	check(absf(room.depth-6.0)<0.05, "six tile pool depth")
	key_down(KEY_E)
	await ticks(160)
	check(room.trace.breach_height > 5.7 and room.trace.breach_height < 6.3, "measured surface breach")
	room.go_to(3)
	await ticks(4)
	var p := room.player
	key_down(KEY_E)
	await ticks(2)
	p.position = Vector2(28*16, (room.DECK+2)*16)
	var hp := p.half_hearts
	await ticks(3)
	check(p._inside_acid and p.half_hearts == hp, "inflated acid immunity")
	room.go_to(4)
	await ticks(4)
	key_down(KEY_E)
	await ticks(8)
	check(p.in_wind and p.velocity.y < -60, "inflated updraft")
	lab.sliders["wind.speed"].value = 2
	await ticks(2)
	check(absf(p.velocity.y + 32)<0.1, "live wind velocity")
	lab.tuning.apply_preset("Calibrated Baseline")

func check_whale() -> void:
	key_down(KEY_F4)
	await ticks(8)
	var room := lab.arena
	var p := room.player
	var boss := room.boss
	key_down(KEY_H)
	check(not room.wire, "H hides hulls")
	key_down(KEY_H)
	check(room.wire, "H shows hulls")
	# Place the whale on the runway, then walk through two actual segment centers.
	boss.position = Vector2(820, room.DECK*16-8)
	boss.drifting_y = boss.position.y
	lab.sliders["boss.chase_speed"].value = 0
	var segment := boss.segments[1]
	p.position = Vector2(segment.global_position.x-15, room.DECK*16)
	var hp := p.half_hearts
	var first := p.position.x
	var inside := false
	Input.action_press("ui_right")
	for i: int in 46:
		await physics_frame
		inside = inside or segment.get_rect().has_point(segment.to_local(p.body_rect().get_center()))
	Input.action_release("ui_right")
	check(inside and p.position.x-first > 70 and p.half_hearts == hp, "body passage must be unblocked and harmless")
	p.position = boss.head_rect().get_center() + Vector2(0,p._shape.size.y*0.5)
	await ticks(1)
	check(p.half_hearts == hp-2, "head contact costs one heart")
	await ticks(3)
	check(p.half_hearts == hp-2, "invulnerability prevents repeated damage")
	lab.tuning.apply_preset("Calibrated Baseline")
