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
	signal toggled(channel: String, world_pos: Vector2)
	var channel := "default"
	var phase := 0
	var cooldown := 0.30
	var _cd_left := 0.0
	var _pulse := 0.0
	var _was_pressed := false
	var _light: PointLight2D

	func configure(ch: String, initial_phase := 0) -> void:
		channel = ch if ch != "" else "default"
		phase = initial_phase & 1
		z_index = 2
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
		_light.energy = 0.45 + _pulse * 0.45

	func trigger_switch(force := false) -> bool:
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

	func _draw() -> void:
		var edge := COLOR_A_EDGE if phase == 0 else COLOR_B_EDGE
		var fill := COLOR_A_FILL if phase == 0 else COLOR_B_FILL
		var core := COLOR_A_CORE if phase == 0 else COLOR_B_CORE
		# 底座与深骨外框
		draw_rect(Rect2(-7, -7, 14, 14), Color(0.07, 0.11, 0.17, 0.96), true)
		draw_rect(Rect2(-6, -6, 12, 12), fill, true)
		draw_rect(Rect2(-6.5, -6.5, 13, 13), edge, false, 1.2)
		# 色盲友好双态徽记：A 相青蓝菱形，B 相暖橙十字
		if phase == 0:
			draw_colored_polygon(PackedVector2Array([Vector2(0, -4), Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0)]), core)
		else:
			draw_rect(Rect2(-4, -1.5, 8, 3), core, true)
			draw_rect(Rect2(-1.5, -4, 3, 8), core, true)
		if _pulse > 0.04:
			var r := 7.0 + (1.0 - _pulse) * 14.0
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 20, Color(edge.r, edge.g, edge.b, _pulse * 0.85), 1.5)


class ToggleBlockNode extends StaticBody2D:
	var channel := "default"
	var active_phase := 0
	var box_size := Vector2(16, 16)
	var is_solid := true
	var pending_solid := false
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

	func _draw() -> void:
		var half := box_size * 0.5
		var fill := COLOR_A_FILL if active_phase == 0 else COLOR_B_FILL
		var edge := COLOR_A_EDGE if active_phase == 0 else COLOR_B_EDGE
		var core := COLOR_A_CORE if active_phase == 0 else COLOR_B_CORE
		var cols := maxi(1, int(roundf(box_size.x / 16.0)))
		var rows := maxi(1, int(roundf(box_size.y / 16.0)))
		var cw := box_size.x / float(cols)
		var ch := box_size.y / float(rows)
		if is_solid:
			draw_rect(Rect2(-half, box_size), Color(0.06, 0.09, 0.14, 0.96), true)
			draw_rect(Rect2(-half + Vector2(1, 1), box_size - Vector2(2, 2)), fill.lerp(core, _flash * 0.45), true)
			draw_line(Vector2(-half.x + 1, -half.y + 1), Vector2(half.x - 1, -half.y + 1), core, 1.5)
			draw_rect(Rect2(-half + Vector2(0.5, 0.5), box_size - Vector2(1, 1)), edge, false, 1.0)
			for r in rows:
				for c in cols:
					var ctr := Vector2(-half.x + (c + 0.5) * cw, -half.y + (r + 0.5) * ch)
					if active_phase == 0:
						draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -3), ctr + Vector2(3, 0), ctr + Vector2(0, 3), ctr + Vector2(-3, 0)]), Color(core.r, core.g, core.b, 0.85))
					else:
						draw_rect(Rect2(ctr.x - 3, ctr.y - 1, 6, 2), Color(core.r, core.g, core.b, 0.85), true)
						draw_rect(Rect2(ctr.x - 1, ctr.y - 3, 2, 6), Color(core.r, core.g, core.b, 0.85), true)
		else:
			var a := 0.72 + (0.24 * absf(sin(Time.get_ticks_msec() * 0.014)) if pending_solid else 0.0)
			var ghost_col := Color(edge.r, edge.g, edge.b, a)
			draw_rect(Rect2(-half + Vector2(1, 1), box_size - Vector2(2, 2)), Color(edge.r, edge.g, edge.b, 0.16), true)
			draw_rect(Rect2(-half + Vector2(1, 1), box_size - Vector2(2, 2)), ghost_col, false, 1.2)
			for r in rows:
				for c in cols:
					var ctr := Vector2(-half.x + (c + 0.5) * cw, -half.y + (r + 0.5) * ch)
					if active_phase == 0:
						draw_rect(Rect2(ctr - Vector2(2.0, 2.0), Vector2(4, 4)), ghost_col, false, 1.0)
					else:
						draw_line(ctr + Vector2(-2.5, 0), ctr + Vector2(2.5, 0), ghost_col, 1.2)
						draw_line(ctr + Vector2(0, -2.5), ctr + Vector2(0, 2.5), ghost_col, 1.2)
