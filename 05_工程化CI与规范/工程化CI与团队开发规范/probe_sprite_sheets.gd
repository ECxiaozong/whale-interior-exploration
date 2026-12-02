extends SceneTree

# CI copies this probe into the isolated delivery beside the four PNG/TRES pairs.
func _initialize() -> void:
	var names := ["hippo_base_sheet", "hippo_puffer_sheet", "shrimp_claw_vfx_sheet", "octopus_hat_cling_sheet"]
	for stem in names:
		var frames := load("res://%s.tres" % stem) as SpriteFrames
		var spec = JSON.parse_string(FileAccess.get_file_as_string("res://%s.json" % stem))
		if frames == null or not spec is Dictionary:
			quit(1)
			return
		for action in spec.animations:
			var expected: Array = spec.animations[action].frames
			if not frames.has_animation(action) or frames.get_frame_count(action) != expected.size():
				push_error("%s: %s" % [stem, action])
				quit(1)
				return
			for i in expected.size():
				var texture := frames.get_frame_texture(action, i) as AtlasTexture
				var rect: Array = expected[i].rect
				if texture == null or texture.atlas == null or texture.region != Rect2(rect[0], rect[1], rect[2], rect[3]):
					push_error("%s: %s frame %d" % [stem, action, i])
					quit(1)
					return
	print("GODOT_SHEETS_PASS")
	quit()
