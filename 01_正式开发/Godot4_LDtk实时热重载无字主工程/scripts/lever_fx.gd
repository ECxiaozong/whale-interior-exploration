extends RefCounted
## 靠近后按 E 拨杆。回程杆开启后锁定并放平。
const Toggle := preload("res://scripts/toggle_block_fx.gd")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")

class Lever extends Toggle.ToggleSwitchNode:
	var latching := false
	var external_control := false
	var inverted := false
	var _in_range := false
	var _hint_phase := 0.0
	static var _textures := {}

	func can_interact(player: Node2D) -> bool:
		if external_control or not is_instance_valid(player) or (latching and phase == 1):
			return false
		var feet := player.global_position - global_position
		var gsign := float(player.get("gravity_sign"))
		return absf(feet.x) <= 18.0 and absf(feet.y * gsign - 8.0) <= 6.0

	func interact_now(player: Node2D) -> bool:
		if not can_interact(player):
			return false
		if latching:
			set_phase(1)
		return super.trigger_switch(true)

	func tick_switch(dt: float, player: Node2D, _boxes: Array) -> void:
		_pulse = maxf(0.0, _pulse - dt * 4.2)
		_hint_phase += dt * 5.0
		if get_meta("fields", {}).get("step_control", false):
			var standing: bool = player.is_on_floor() and can_interact(player)
			if standing and not _in_range:
				interact_now(player)
			_in_range = standing
			queue_redraw()
			_sync_light()
			return
		var ready: bool = can_interact(player) and player.interaction_target() == self
		if ready or ready != _in_range:
			_in_range = ready
			queue_redraw()
		elif channel == "hs_baffle":
			queue_redraw()
		_sync_light()

	func trigger_switch(_force := false) -> bool:
		# 炮击与触碰只触发晶体开关。
		return false

	func _sync_light() -> void:
		if not latching:
			super._sync_light()
		elif _light != null:
			_light.color = Color("#ffd993")
			_light.energy = 0.32 if phase == 0 else 0.0

	func _draw() -> void:
		if get_meta("fields", {}).get("step_control", false):
			preload("res://scripts/pressure_plate_art.gd").draw_at(self,Rect2(-8,0,16,8),phase==1)
			return
		if channel == "hs_baffle":
			LungArt.draw_dock(self, Color(get_meta("fields", {}).get("signal_color", "#ff769d")), float(phase), false, _hint_phase)
			_draw_interaction_hint(false)
			return
		var state := (2 if latching else 0) + phase
		if not _textures.has(state):
			_textures[state] = _make_texture(state)
		if inverted:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, -1.0))
		draw_texture(_textures[state], Vector2(-8, -8))
		if inverted:
			draw_set_transform(Vector2.ZERO)
		_draw_interaction_hint(inverted)

	func _draw_interaction_hint(inverted: bool) -> void:
		if not _in_range:
			return
		var dir := 1.0 if inverted else -1.0
		var y := roundf(dir * (18.0 + sin(_hint_phase) * 1.5))
		var sz := Keycaps.keycap_size("E", 1.0)
		Keycaps.draw_keycap(self, Vector2(-roundf(sz.x * 0.5), y - roundf(sz.y * 0.5)), "E", 1.0, Color("#ffe26d"))

	static func _make_texture(state: int, grip_override := Color.TRANSPARENT) -> Texture2D:
		const Art := preload("res://scripts/mechanism_art.gd")
		var grip: Color = [Color("#48defa"), Color("#ff943c"), Color("#f6ce80"), Art.SHADE][state]
		if grip_override.a > 0:
			grip = grip_override
		var ink := {"o": Art.INK, "d": Art.SHADE, "b": Art.BONE, "w": Art.EDGE,
			"c": Art.BRONZE, "g": grip, "s": grip.darkened(0.42), "h": grip.lightened(0.68)}
		var handle := [
			"..ooo", ".ohggo", "owgggso", "obggsso", ".ocssco",
			"..owbo", "...owbo", "...owbdo", "....owbo", ".....owbo", ".....owbo"]
		if state == 3:
			handle = ["", "", "", "", "", "", "", "", ".oooo", "obddboooo",
				"odddcbwwo", ".odddbbbo", "..oooooo"]
		var base := ["......oooo", ".....owwwbo", "....obcggcdo", "....owcsscbo",
			"...obddooddbo", "..owcbbddbbcbo", "..oooooooooooo"]
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		for y in handle.size():
			for x in handle[y].length():
				var c: String = handle[y][x]
				if ink.has(c):
					img.set_pixel(15 - x if state in [1, 2] else x, y, ink[c])
		for y in base.size():
			for x in base[y].length():
				var c: String = base[y][x]
				if ink.has(c):
					img.set_pixel(x, 9 + y, ink[c])
		return ImageTexture.create_from_image(img)
