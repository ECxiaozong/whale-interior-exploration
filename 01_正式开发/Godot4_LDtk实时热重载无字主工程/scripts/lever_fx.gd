extends RefCounted
## 玩家从一侧横穿杆轴时拨向行进方向。回程杆向左锁定后放平。
const Toggle := preload("res://scripts/toggle_block_fx.gd")

class Lever extends Toggle.ToggleSwitchNode:
	var latching := false
	var _previous := Vector2.INF
	static var _textures := {}

	func tick_switch(dt: float, player: Node2D, _boxes: Array) -> void:
		if _pulse > 0.0:
			_pulse = maxf(0.0, _pulse - dt * 4.2)
			_sync_light()
		if not is_instance_valid(player) or (latching and phase == 1):
			return
		var feet := player.global_position - global_position
		var before := _previous
		_previous = feet
		if not before.is_finite() or before.distance_to(feet) > 32.0:
			return
		# 两个档位相隔两像素，避免停在轴心时因碰撞微调反复翻档。
		var direction := -1 if latching or phase == 1 else 1
		if before.x * direction >= 1.0 or feet.x * direction < 1.0:
			return
		var t := (float(direction) - before.x) / (feet.x - before.x)
		if absf(lerpf(before.y, feet.y, t) - 8.0) > 5.0:
			return
		super.trigger_switch(true)

	func trigger_switch(_force := false) -> bool:
		# 炮击或普通触碰不能绕过方向判定。
		return false

	func _sync_light() -> void:
		if not latching:
			super._sync_light()
		elif _light != null:
			_light.color = Color("#ffd993")
			_light.energy = 0.32 if phase == 0 else 0.0

	func _draw() -> void:
		var state := (2 if latching else 0) + phase
		if not _textures.has(state):
			_textures[state] = _make_texture(state)
		draw_texture(_textures[state], Vector2(-8, -8))

	static func _make_texture(state: int) -> Texture2D:
		var grip: Color = [Color("#48defa"), Color("#ff943c"), Color("#f6ce80"), Color("#788aaa")][state]
		var ink := {"o": Color("#11172d"), "d": Color("#334462"), "b": Color("#798fa6"),
			"w": Color("#cddedc"), "g": grip, "s": grip.darkened(0.40), "h": grip.lightened(0.65)}
		var handle := [
			"..ooo", ".ohggo", ".oggsso", "..osso", "...owbo",
			"....owbo", "....owbo", ".....owbo", ".....owbo", "......owbo", "......owbo"]
		if state == 3:
			handle = ["", "", "", "", "", "", "", "", ".ooo", "ohggoooo",
				"oggsbwwwo", ".ossdbbbo", "..oooooo"]
		var base := ["......oooo", ".....obwwbo", "....odwggwdo", "....obdssdbo",
			"...owbdbbdbwo", "..obddooooddbo", "..oooooooooooo"]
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
