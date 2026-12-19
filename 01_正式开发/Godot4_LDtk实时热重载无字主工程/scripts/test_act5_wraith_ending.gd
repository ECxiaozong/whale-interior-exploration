extends SceneTree
## 与实走分开验证镜头时序、音效、手动与自动落幕。
const Epilogue := preload("res://scripts/act5_epilogue.gd")
const Rig := preload("res://scripts/whale_3d_pixel_rig.gd")
var failures := 0
var endings := 0
var cues: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("ACT5_WRAITH_FAIL ", message)

func run() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var audio := root.get_node("AudioManager")
	audio.effect_played.connect(cues.append)
	for manual in [false, true]:
		var prior := endings
		var game := Epilogue.new()
		game.finished.connect(func(): endings += 1)
		root.add_child(game)
		game.set_process(false)
		var whale := game.whale
		check(whale.is_inside_tree() and whale.mode == Rig.WRAITH and not whale.visible
			and whale.get_node("WhalePass/SkeletonGroup").visible, "红骨三维通道就绪，异变时仍在暗处")
		var key := InputEventKey.new()
		key.keycode = KEY_J
		key.pressed = true
		game._process(2.9)
		game._input(key)
		check(whale.visible and whale.gape == 0 and endings == prior, "鲸魂现身，不能提前跳过")
		var far := whale.view_height
		game._process(3.3)
		var jaw := whale.get_node("WhalePass/SkeletonGroup/JawPivot") as Node3D
		check(whale.gape == 1 and jaw.rotation.z > 0.89 and whale.view_height < far, "逼近张颌")
		var near := whale.view_height
		game._process(0.62)
		check(whale.view_height < near and whale.gape > 0 and whale.gape < 1, "吞噬合颌中")
		game._process(0.14)
		var phase := whale.swim_phase
		game._process(0.07)
		check(whale.visible and whale.swim_phase == phase and whale.gape == 0
			and is_zero_approx(jaw.rotation.z), "咬合停顿")
		check(cues.count("whale_ghost_roar") == 1 and cues.count("teeth_snap") == 1
			and cues.find("whale_ghost_roar") < cues.find("teeth_snap"), "咆哮与咬合音效各一次")
		game._process(0.3)
		check(not whale.visible and endings == prior, "黑场")
		game._process(2.1)
		if manual:
			key.echo = true
			game._input(key)
			check(endings == prior, "按住不误跳")
			key.echo = false
			root.push_input(key)
		else:
			game._process(2.6)
		check(endings == prior + 1, "定格后按键或满十二秒结束")
		game._process(3.0)
		check(endings == prior + 1, "不得重复结算")
		game.free()
		check(not is_instance_valid(whale) and not is_instance_valid(jaw), "随演出回收模型")
		cues.clear()
	audio.effect_played.disconnect(cues.append)
	audio.stop_all()
	# 固定帧率下也给混音线程留出回收时间。
	var drain_until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	var delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - before
	check(delta == 0, "孤儿节点")
	print("ACT5_WRAITH_ENDING_", "PASS" if failures == 0 else "FAIL", " orphan_delta=", delta)
	quit(1 if failures else 0)
