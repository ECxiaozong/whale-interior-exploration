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
	game = load("res://scenes/main.tscn").instantiate()
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	var formal := OS.get_environment("GASTRIC_FORMAL") == "1"
	if formal:
		game.player.shrimp_unlocked = true
	var entry_ok: bool = game.current == "A2_13B" if formal else game.current in ["A2_HULK","A2_FOLD"] and game.rooms.size() == 4
	if not entry_ok or not game.rooms.has_all(["A2_HULK","A2_FOLD"]):
		printerr("未载入胃潮场景")
		await close_preview(1)
		return
	var view := ViewSwitch.new()
	view.handle = toggle_view
	root.add_child(view)
	print("PREVIEW_READY ",game.current," rooms=",game.rooms.size()," save=",game.save_enabled)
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
		if formal:
			# 前厅没有胃潮动态。从测试地图进入船内再验证动画开关。
			if not game.minimap.warp_to_room("A2_HULK"):
				printerr("MAP_WARP_FAIL")
				await close_preview(1)
				return
			await physics_frame
		var motion = game.room.grid.get_node_or_null("GastricRhythm")
		if motion == null:
			printerr("MOTION_MISSING ", game.current)
			await close_preview(1)
			return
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
