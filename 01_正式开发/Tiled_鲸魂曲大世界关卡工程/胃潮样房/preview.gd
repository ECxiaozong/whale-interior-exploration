extends SceneTree

class ViewSwitch extends Node:
	var handle: Callable
	func _input(event: InputEvent) -> void:
		handle.call(event)

var game
var closing := false

func _initialize() -> void:
	auto_accept_quit = false
	root.close_requested.connect(close_preview)
	launch.call_deferred()

func launch() -> void:
	load(get_script().resource_path.get_base_dir().path_join("tiles.gd")).bind(self,preload("res://scripts/ldtk_world_loader.gd").path_for_session())
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	if game.current not in ["A2_HULK","A2_FOLD"] or game.rooms.size() != 4:
		printerr("未载入三幕样房")
		await close_preview(1)
		return
	var view := ViewSwitch.new()
	view.handle = toggle_view
	root.add_child(view)
	print("PREVIEW_READY ",game.rooms.keys())
	if DisplayServer.get_name() == "headless":
		await create_timer(0.3).timeout
		for expected in [true, false]:
			var press := InputEventKey.new()
			press.pressed = true
			press.keycode = KEY_G
			root.push_input(press)
			await process_frame
			if not is_instance_valid(mono) or mono.visible != expected:
				printerr("MONO_FAIL")
				await close_preview(1)
				return
		print("MONO_PASS")
		var motion = game.room.grid.get_node("GastricRhythm")
		for expected in [false,true]:
			var press := InputEventKey.new()
			press.pressed = true
			press.keycode = KEY_V
			root.push_input(press)
			await physics_frame
			await physics_frame
			var first: int = motion.frame
			await create_timer(.2).timeout
			if motion.enabled!=expected or (motion.frame!=first)!=expected:
				printerr("MOTION_FAIL")
				await close_preview(1)
				return
		print("MOTION_PASS")
		await create_timer(0.3).timeout
		await close_preview()

func close_preview(code := 0) -> void:
	if closing: return
	closing = true
	if is_instance_valid(game): game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.3, true, false, true).timeout
	quit(code)

var mono: CanvasLayer
func toggle_view(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		root.set_meta("alive", not bool(root.get_meta("alive",true)))
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		if mono == null:
			mono = load(get_script().resource_path.get_base_dir().path_join("mono.gd")).attach(self)
		else:
			mono.visible = not mono.visible
