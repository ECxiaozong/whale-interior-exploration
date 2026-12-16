extends Node
## 红蓝交替方块系统（Animal Well / 驳斥方块风格）：
## - ToggleSwitchNode（交替开关）：玩家触碰、骨箱推入或手枪虾远程命中时切换同 channel 相位（0 <-> 1）。
## - ToggleBlockNode（A/B 交替骨块）：phase == active_phase 时为硬质实心块，否则虚化无碰撞；
##   切回实心时若与玩家或骨箱重叠，自动延迟至离开后再闭合，绝不卡死。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

const COLOR_A_FILL := Color("#164b68")
const COLOR_A_EDGE := Color("#4ceeff")
const COLOR_A_CORE := Color("#a8f9ff")
const COLOR_B_FILL := Color("#7a3416")
const COLOR_B_EDGE := Color("#ffb24a")
const COLOR_B_CORE := Color("#ffe7b0")

class ToggleSwitchNode extends Area2D:
	const LungArt := preload("res://scripts/lung_control_art.gd")
	signal toggled(channel: String, world_pos: Vector2)
	var channel := "default"
	var phase := 0
	var cooldown := 0.30
	var shot_only := false
	var jelly_sensor := false
	var _cd_left := 0.0
	var _pulse := 0.0
	var _was_pressed := false
	var _light: PointLight2D

	func configure(ch: String, initial_phase := 0) -> void:
		channel = ch if ch != "" else "default"
		phase = initial_phase & 1
		z_index = 2
		if channel in ["hs_fans", "hs_baffle"]:
			var paint := CanvasItemMaterial.new()
			paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			material = paint
		_light = PointLight2D.new()
		_light.texture = Atmosphere.light_texture()
		_light.texture_scale = 0.72
		_light.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(_light)
		_sync_light()

	func set_phase(p: int) -> void:
		phase = p & 1
		_pulse = 1.0
		_sync_light()
		queue_redraw()

	func _sync_light() -> void:
		if _light == null:
			return
		_light.color = COLOR_A_EDGE if phase == 0 else COLOR_B_EDGE
		if channel == "hs_fans":
			_light.color = Color("#ffd158")
		elif channel in ["hs_baffle", "hs_b", "hs_c", "hs_d"]:
			_light.color = Color(get_meta("fields", {}).get("signal_color", "#ffe067"))
		_light.energy = 0.45 + _pulse * 0.45

	func trigger_switch(force := false) -> bool:
		return false if shot_only or jelly_sensor else _commit_trigger(force)

	func trigger_from_shot() -> bool:
		return shot_only and _commit_trigger(false)

	func _commit_trigger(force: bool) -> bool:
		if not force and _cd_left > 0.0:
			return false
		_cd_left = cooldown
		_pulse = 1.0
		toggled.emit(channel, global_position)
		return true

	func tick_switch(dt: float, player: Node2D, boxes: Array) -> void:
		if _cd_left > 0.0:
			_cd_left = maxf(0.0, _cd_left - dt)
		if _pulse > 0.0:
			_pulse = maxf(0.0, _pulse - dt * 3.2)
		_sync_light()
		queue_redraw()
		if shot_only or jelly_sensor:
			return
		var box_rect := Rect2(global_position - Vector2(8.0, 8.0), Vector2(16.0, 16.0))
		var pressed := false
		if is_instance_valid(player) and player.has_method("body_rect"):
			pressed = (player.body_rect() as Rect2).intersects(box_rect)
		if not pressed:
			for b in boxes:
				if is_instance_valid(b) and b.visible and (b.collision_layer != 0 or b.is_in_group("rolling_urchin") or b.is_in_group("echo_mimic")):
					var bsz: Vector2 = b.get_meta("size", Vector2(14, 14))
					var bctr: Vector2 = b.global_position + (Vector2(0, -7) if b.is_in_group("echo_mimic") else Vector2.ZERO)
					if Rect2(bctr - bsz * 0.5, bsz).intersects(box_rect):
						pressed = true
						break
		if pressed and not _was_pressed:
			trigger_switch(false)
		_was_pressed = pressed

	var _sw_tex: Array[ImageTexture] = []

	func _switch_tex(ph: int) -> ImageTexture:
		if _sw_tex.is_empty():
			# 双相切半核心（左侧青 / 右侧橙），激活半边高亮、未激活半边暗透，一眼看懂“双态切换靶心”
			var rows := [
				"......oooo......",
				"....ooAABBoo....",
				"...oAAABBBAAo...",
				"..oAAAABBbbbbo..",
				".oAAcAAbbbbbbo..",
				".oAcccAbbBbbbo..",
				"oAAccccbbbbbbbo.",
				"oAAccccBBBBbbbo.",
				"oAAccccBBBBbbbo.",
				"oAAccccbbbbbbbo.",
				".oAcccAbbBbbbo..",
				".oAAcAAbbbbbbo..",
				"..oAAAABBbbbbo..",
				"...oAAABBBAAo...",
				"....ooAABBoo....",
				"......oooo......"
			]
			var pals := [
				{
					".": Color(0, 0, 0, 0), "o": Color("#070d19"),
					"A": Color("#38cfff"), "c": Color("#d8ffff"),
					"B": Color("#5a321c"), "b": Color("#3d2215"),
				},
				{
					".": Color(0, 0, 0, 0), "o": Color("#140908"),
					"A": Color("#18485c"), "c": Color("#2a6d85"),
					"B": Color("#ffe29a"), "b": Color("#ff9d3b"),
				},
			]
			for p in pals:
				var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
				img.fill(Color(0, 0, 0, 0))
				for y in 16:
					var row: String = rows[y]
					for x in 16:
						var ch := row[x]
						if p.has(ch):
							img.set_pixel(x, y, p[ch])
				_sw_tex.append(ImageTexture.create_from_image(img))
		return _sw_tex[ph & 1]

	func _draw() -> void:
		var fields: Dictionary = get_meta("fields",{})
		if channel == "hs_fans":
			LungArt.draw_fan(self, "TOGGLE", _pulse if _pulse > 0.8 else 0.0)
			# 原有触碰开关没有 E 提示，亮起的底灯表示已送风。
			draw_rect(Rect2(-7,6,9,2), Color("#ffd158") if phase else Color("#364d64"))
			if phase:
				draw_rect(Rect2(-6,6,7,1), Color("#fff0b3"))
			return
		if jelly_sensor and (channel in ["tier_a","tier_c","tier_exit","hs_b","hs_c","hs_d"] or fields.get("sensor_style", "") == "plate"):
			var angle := PI if channel in ["tier_exit","hs_b","hs_c","hs_d"] else PI/2 if channel=="tier_a" else -PI/2
			draw_set_transform(Vector2.ZERO,angle)
			preload("res://scripts/pressure_plate_art.gd").draw_at(self,Rect2(-8,-4,16,8),phase==1,Color(fields.get("signal_color","#ffb636")))
			return
		if jelly_sensor:
			var bell := Color("#adffde") if phase == 1 else Color("#8db8dc")
			if fields.has("signal_color"):
				bell = Color(fields.signal_color).lightened(.55 if phase else 0.0)
			draw_rect(Rect2(-5, -4, 10, 7), Color("#122036"))
			draw_rect(Rect2(-3, -4, 6, 1), bell)
			draw_rect(Rect2(-4, -3, 8, 2), bell)
			draw_rect(Rect2(-5, -1, 10, 2), bell)
			for x in [-3, 0, 3]:
				draw_rect(Rect2(x, 2, 1, 3 if x == 0 else 2), bell)
			return
		var t := float(Time.get_ticks_msec()) * 0.004
		var bob := roundf(sin(t + global_position.x * 0.05) * 1.2)
		var edge := COLOR_A_EDGE if phase == 0 else COLOR_B_EDGE
		var ring_a := 0.58 + 0.25 * sin(t * 2.2)
		var span := 9.0 + roundf(0.5 + 0.5 * sin(t * 2.2))
		var bcol := Color(edge.r, edge.g, edge.b, ring_a)
		# 外圈四角瞄准爪环（明确提示“触碰或射击可切换”）
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				var cx := float(sx) * span
				var cy := float(sy) * span + bob
				draw_rect(Rect2(cx - (3.0 if sx > 0 else 0.0), cy, 4.0, 1.0), bcol)
				draw_rect(Rect2(cx, cy - (3.0 if sy > 0 else 0.0), 1.0, 4.0), bcol)
		draw_texture(_switch_tex(phase), Vector2(-8.0, -8.0 + bob))
		if shot_only:
			# A fixed, pale crosshair distinguishes the target from touch crystals.
			var center := Vector2(0.0, bob)
			var reticle := Color("#fff3b9")
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(center - axis * 6.0, center - axis * 3.0, reticle)
				draw_line(center + axis * 3.0, center + axis * 6.0, reticle)
			draw_rect(Rect2(center - Vector2.ONE, Vector2(2, 2)), reticle)
		if _pulse > 0.05:
			var pad := roundf((1.0 - _pulse) * 6.0)
			var c := Color(edge.r, edge.g, edge.b, _pulse * 0.85)
			draw_rect(Rect2(-8.0 - pad, -8.0 - pad, 16.0 + pad * 2.0, 1.0), c)
			draw_rect(Rect2(-8.0 - pad, 7.0 + pad, 16.0 + pad * 2.0, 1.0), c)
			draw_rect(Rect2(-8.0 - pad, -8.0 - pad, 1.0, 16.0 + pad * 2.0), c)
			draw_rect(Rect2(7.0 + pad, -8.0 - pad, 1.0, 16.0 + pad * 2.0), c)


class ToggleBlockNode extends StaticBody2D:
	var channel := "default"
	var active_phase := 0
	var box_size := Vector2(16, 16)
	var is_solid := true
	var pending_solid := false
	var paint_override := Callable()
	var _flash := 0.0

	func configure(ch: String, act_phase: int, sz: Vector2, initial_phase := 0) -> void:
		channel = ch if ch != "" else "default"
		active_phase = act_phase & 1
		box_size = Vector2(maxf(16.0, sz.x), maxf(16.0, sz.y))
		z_index = 1
		set_meta("surface", "hard_rough")
		add_to_group("toggle_block")
		is_solid = (initial_phase & 1) == active_phase
		pending_solid = false
		_apply_collision()

	func _apply_collision() -> void:
		collision_layer = 1 if is_solid else 0
		collision_mask = 0
		queue_redraw()

	func _blocked_by_actors(player: Node2D, boxes: Array, mimics: Array) -> bool:
		var hull := Rect2(global_position - box_size * 0.5, box_size).grow(-1.0)
		if is_instance_valid(player) and player.has_method("body_rect"):
			if (player.body_rect() as Rect2).intersects(hull):
				return true
		for arr in [boxes, mimics]:
			for b in arr:
				if is_instance_valid(b) and b.visible and b.collision_layer != 0:
					var bsz: Vector2 = b.get_meta("size", Vector2(16, 16))
					if Rect2(b.global_position - bsz * 0.5, bsz).intersects(hull):
						return true
		return false

	func set_phase(p: int, player: Node2D, boxes: Array, mimics: Array) -> void:
		var want_solid := (p & 1) == active_phase
		if want_solid:
			if is_solid:
				return
			if _blocked_by_actors(player, boxes, mimics):
				pending_solid = true
				queue_redraw()
			else:
				is_solid = true
				pending_solid = false
				_flash = 1.0
				_apply_collision()
		else:
			pending_solid = false
			if is_solid:
				is_solid = false
				_flash = 0.6
				_apply_collision()

	func tick_block(dt: float, player: Node2D, boxes: Array, mimics: Array) -> void:
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - dt * 3.8)
			queue_redraw()
		if pending_solid and not _blocked_by_actors(player, boxes, mimics):
			is_solid = true
			pending_solid = false
			_flash = 1.0
			_apply_collision()
		elif pending_solid:
			queue_redraw()

	static var _blk_tex: Array[ImageTexture] = []

	static func _block_tex(ph: int) -> ImageTexture:
		if _blk_tex.is_empty():
			var rows_a := [
				".oooooooooooooo.",
				"oeeeeeeeeeeeeeeo",
				"oelmmllllllmmlmo",
				"oelddddddddddldo",
				"oedmddooodddmdoo",
				"oelddocccodddldo",
				"oeldocHHccodlldo",
				"oeldocHHccodlldo",
				"oelddocccodddldo",
				"oedmddooodddmdoo",
				"oelddddddddddldo",
				"oemddddddddddmmo",
				"oeddddddddddddeo",
				"oeeeeeeeeeeeeeeo",
				".oooooooooooooo.",
				"................"
			]
			var rows_b := [
				".oooooooooooooo.",
				"oeeeeeeeeeeeeeeo",
				"oelmmllllllmmlmo",
				"oelddddddddddldo",
				"oedmdooccooMdmdo",
				"oelddocHcodddldo",
				"oeldccHHHccddldo",
				"oeldccHHHccddldo",
				"oelddocHcodddldo",
				"oedmdooccooMdmdo",
				"oelddddddddddldo",
				"oemddddddddddmmo",
				"oeddddddddddddeo",
				"oeeeeeeeeeeeeeeo",
				".oooooooooooooo.",
				"................"
			]
			var pals := [
				{
					".": Color(0, 0, 0, 0), "o": Color("#060b18"), "d": Color("#112340"),
					"m": Color("#1e436e"), "l": Color("#3878a8"), "e": Color("#5ad6f2"),
					"c": Color("#4ce8ff"), "H": Color("#d8fbff"), "M": Color("#112340"),
				},
				{
					".": Color(0, 0, 0, 0), "o": Color("#14080a"), "d": Color("#331518"),
					"m": Color("#632920"), "l": Color("#9c4e28"), "e": Color("#eba046"),
					"c": Color("#ffba52"), "H": Color("#fff0c4"), "M": Color("#331518"),
				},
			]
			var arts := [rows_a, rows_b]
			for idx in 2:
				var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
				img.fill(Color(0, 0, 0, 0))
				var p: Dictionary = pals[idx]
				var rlist: Array = arts[idx]
				for y in 16:
					var row: String = rlist[y]
					for x in 16:
						var ch := row[x]
						if p.has(ch):
							img.set_pixel(x, y, p[ch])
				_blk_tex.append(ImageTexture.create_from_image(img))
		return _blk_tex[ph & 1]

	func _draw() -> void:
		if paint_override.is_valid():
			paint_override.call(self, box_size, active_phase, is_solid, pending_solid, _flash)
			return
		var half := box_size * 0.5
		var edge := COLOR_A_EDGE if active_phase == 0 else COLOR_B_EDGE
		var cols := maxi(1, int(roundf(box_size.x / 16.0)))
		var rows := maxi(1, int(roundf(box_size.y / 16.0)))
		if is_solid:
			var tex := _block_tex(active_phase)
			var tint := Color.WHITE.lerp(Color(1.4, 1.4, 1.4, 1.0), _flash * 0.5)
			for r in rows:
				for c in cols:
					var pos := Vector2(roundf(-half.x + c * 16.0), roundf(-half.y + r * 16.0))
					draw_texture(tex, pos, tint)
		else:
			# 对标《动物井》off_02.jpg 虚化砖块：精致 1px 虚线像素框，绝不画丑陋黑方块！
			var a := 0.56 + (0.28 * absf(sin(Time.get_ticks_msec() * 0.012)) if pending_solid else 0.0)
			var dot_col := Color(edge.r, edge.g, edge.b, a)
			for r in rows:
				for c in cols:
					var ox := roundf(-half.x + c * 16.0)
					var oy := roundf(-half.y + r * 16.0)
					for step in range(1, 15, 3):
						draw_rect(Rect2(ox + step, oy + 1.0, 2.0, 1.0), dot_col)
						draw_rect(Rect2(ox + step, oy + 14.0, 2.0, 1.0), dot_col)
						draw_rect(Rect2(ox + 1.0, oy + step, 1.0, 2.0), dot_col)
						draw_rect(Rect2(ox + 14.0, oy + step, 1.0, 2.0), dot_col)

class CeilingPlate extends ToggleSwitchNode:
	var previous_head := Vector2.INF

	func trigger_switch(_force := false) -> bool:
		return false

	func tick_switch(_dt: float, player: Node2D, _boxes: Array) -> void:
		var body: Rect2 = player.body_rect()
		var head := Vector2(body.get_center().x, body.position.y)
		var size: Vector2 = get_meta("size")
		var face := global_position.y + size.y * 0.5
		if previous_head.is_finite() and previous_head.y > face and head.y <= face:
			var crossing_x := lerpf(previous_head.x, head.x, (previous_head.y - face) / (previous_head.y - head.y))
			if absf(crossing_x - global_position.x) < (size.x + body.size.x) * 0.5 - 1.0:
				_commit_trigger(true)
		previous_head = head

	func _draw() -> void:
		var size: Vector2 = get_meta("size")
		var art := preload("res://scripts/pressure_plate_art.gd").texture(size.x, phase == 1)
		draw_set_transform(Vector2.ZERO, 0, Vector2(1, -1))
		draw_texture(art, -Vector2(art.get_size()) * 0.5)
