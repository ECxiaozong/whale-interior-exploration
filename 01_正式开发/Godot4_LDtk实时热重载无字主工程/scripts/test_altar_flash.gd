## @playthrough_test
extends "res://scripts/test_lung_abc.gd"
const Recoil := preload("res://scripts/shrimp_recoil_fx.gd")

func watch_shots(aim: Vector2, expected_mode: int, repeat := false) -> void:
	var fog = game.room.abc_controller.b_fog_layer
	var mask: PackedFloat32Array = fog._mask.duplicate()
	var seen := {}
	var pulse: PointLight2D = game.room.atmosphere._muzzle_light
	check(not pulse.enabled, "未开虾时无冲击补光")
	var tracked_tail := false
	var peak := 0
	var lights: int = game.room.find_children("*", "PointLight2D", true, false).size()
	fire_input(aim)
	for i in 40:
		if repeat and i == 10:
			fire_input(aim)
		await ticks(1)
		for source in game.room.get_children():
			if source is Recoil:
				var id: int = source.get_instance_id()
				if not check(fog.waves.has(source), "每发空化泡对应独立波纹"):
					return
				var wave: Vector4 = fog.waves[source]
				var contact: Vector2 = source.to_global(source._impact) - fog.band.position
				check(Vector2(wave.x, wave.y).distance_to(contact) < 0.1, "波纹对准本发命中点")
				check(source._aim.is_equal_approx(aim) and int(wave.w) == expected_mode, "波向和命中材质一致")
				seen[id] = seen.get(id, 0) + 1
		peak = maxi(peak, fog.waves.size())
		check(game.room.find_children("*", "PointLight2D", true, false).size() == lights, "冲击不新增点光")
		if not fog.waves.is_empty():
			check(pulse.enabled and pulse.energy > 0.0, "空化泡存续期间波前照亮环境")
			if i >= 10 and not repeat:
				tracked_tail = true
		if not seen.is_empty():
			check(fog.surface.material.get_shader_parameter("wave_count") == fog.waves.size(), "雾面波纹随特效消退")
	print("WAVE ", aim, " mode=", expected_mode, " frames=", seen.values(), " peak=", peak)
	check(not seen.is_empty() and fog.waves.is_empty(), "冲击波结束无残留")
	check(not pulse.enabled and pulse.energy == 0.0, "最后一发消失时立即熄灯")
	if not repeat:
		check(tracked_tail, "补光跟随硬墙波持续到普通闪光计时结束之后")
	if repeat:
		check(peak == 2, "连发时两道波纹可重叠")
	# ANTI_CHEESE: 瞬时冲击不算持续送风，不能借此解谜。
	check(mask == fog._mask and not game.room.abc_controller.solved, "风区和闸门不受冲击影响")

func run() -> void:
	if await start_act3("A3_04", "from_A3_03", Rect2i(-512,1152,512,288)):
		await walk(16)
		await watch_shots(Vector2.UP, Recoil.Mode.HARD)
		await watch_shots(Vector2.RIGHT, Recoil.Mode.AIR, true)
		await walk(32.1,0,15)
		if check(game.current == "A3_03", "回到壁画房"):
			await shoot(Vector2.UP)
			check(game.room.abc_controller.b_fog_layer == null, "壁画房不接入祭坛波纹")
	await finish_act3("ALTAR_WAVE")
