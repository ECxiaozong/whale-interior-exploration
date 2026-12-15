extends RefCounted
## 此套器官只匹配原生尺寸。其它规格或缺图整套回退到原有机关画法。
static func fit(room, folder: String) -> void:
	var art := {}
	for key in ["beam","stump","pivot","plate_idle","plate_down","gate","vent_0","vent_1","vent_2","vent_3"]:
		var file := folder.path_join("机关").path_join(key + ".png")
		if not FileAccess.file_exists(file): return
		var image := Image.load_from_file(file)
		if not image: return
		art[key] = ImageTexture.create_from_image(image)
	for arm in room.by_kind.get("Act3Seesaw", []):
		# 短秤梁左右各收两像素，保留轴心、叶纹与实际碰撞宽度。
		var margin: float = (art.beam.get_width() - arm.beam_size.x) * 0.5
		if arm.beam_size.y == 6 and margin in [0.0, 2.0]:
			arm.branch_art = art.duplicate()
			if margin > 0:
				var beam := AtlasTexture.new()
				beam.atlas = art.beam
				beam.region = Rect2(margin, 0, arm.beam_size.x, art.beam.get_height())
				arm.branch_art.beam = beam
			arm.self_modulate = Color(1.35,1.35,1.35)
			arm.queue_redraw()
	for gate in room.by_kind.get("Act3SlowGate", []):
		if gate.get_meta("size") == art.gate.get_size():
			gate.valve = art.gate
			gate.self_modulate = Color(1.4,1.4,1.4)
			gate.queue_redraw()
	for plate in room.by_kind.get("Plate", []):
		if plate.get_meta("size").x == art.plate_idle.get_width():
			var states := [art.plate_idle,art.plate_down]
			plate.set_meta("leaf_states",states)
			plate.get_node("Art").texture = states[int(plate.get_meta("down",false))]
	for fan in room.by_kind.get("Act3LungFan", []):
		if not fan.geyser and fan.channel != "tier_fans" and fan.extent.abs().dot(fan.flow.normalized().orthogonal().abs()) >= 32:
			fan.petals = [art.vent_0, art.vent_1, art.vent_2, art.vent_3, art.vent_2, art.vent_1]
			fan.queue_redraw()
