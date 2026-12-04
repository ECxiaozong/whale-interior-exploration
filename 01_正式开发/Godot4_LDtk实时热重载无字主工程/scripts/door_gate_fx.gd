extends Node
## 通透柔光过图出口（DoorwayPortalFX）与 1:1 像素不拉伸雕花骨栅锁门（BoneGateFX）。
## 彻底告别 16x16 贴图被拉伸成 3 倍长条的违和门板，实现「开放通道 vs 机关锁门」一秒可辨。

class DoorwayPortalFX extends Node2D:
	var box_size := Vector2(16, 48)
	var dir := Vector2.RIGHT

	func configure(sz: Vector2, direction: Vector2) -> void:
		box_size = sz
		dir = direction.normalized() if direction.length() > 0.1 else Vector2.RIGHT
		z_index = 1

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var half := box_size * 0.5
		var t := Time.get_ticks_msec() * 0.0022
		var pulse := 0.85 + 0.15 * sin(t)
		var c_out := Color(0.56, 0.90, 0.96, 0.24 * pulse)
		var c_in := Color(0.28, 0.66, 0.82, 0.0)
		var tl := Vector2(-half.x, -half.y)
		var tr := Vector2(half.x, -half.y)
		var br := Vector2(half.x, half.y)
		var bl := Vector2(-half.x, half.y)
		# 柔和的外缘透光渐变（仅提示“洞外有空间”，绝不遮挡视野）
		var cols: PackedColorArray
		if absf(dir.x) >= absf(dir.y):
			cols = PackedColorArray([c_in, c_out, c_out, c_in]) if dir.x > 0.0 else PackedColorArray([c_out, c_in, c_in, c_out])
		else:
			cols = PackedColorArray([c_in, c_in, c_out, c_out]) if dir.y > 0.0 else PackedColorArray([c_out, c_out, c_in, c_in])
		draw_polygon(PackedVector2Array([tl, tr, br, bl]), cols)
		# 3 颗朝出口方向缓缓飘逝的微小浮尘，温柔引导前进方向
		for i in 3:
			var p := fmod(t * 0.28 + float(i) * 0.333, 1.0)
			var across := -0.34 + float(i) * 0.34
			var pos: Vector2
			if absf(dir.x) >= absf(dir.y):
				pos = Vector2(lerpf(-half.x * 0.7, half.x * 0.7, p if dir.x > 0.0 else 1.0 - p), across * box_size.y)
			else:
				pos = Vector2(across * box_size.x, lerpf(-half.y * 0.7, half.y * 0.7, p if dir.y > 0.0 else 1.0 - p))
			var a := sin(p * PI) * 0.65
			draw_rect(Rect2(roundf(pos.x), roundf(pos.y), 1.5, 1.5), Color(0.76, 0.96, 1.0, a), true)


class BoneGateFX extends Node2D:
	var box_size := Vector2(16, 48)
	var momentary := false

	func configure(sz: Vector2, is_momentary := false) -> void:
		box_size = Vector2(maxf(12.0, sz.x), maxf(12.0, sz.y))
		momentary = is_momentary
		z_index = 2

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var half := box_size * 0.5
		var t := Time.get_ticks_msec() * 0.0032
		var void_c := Color("#050814")
		var bone_d := Color("#162547")
		var bone_m := Color("#2e4d82")
		var bone_hi := Color("#8cc8e8")
		var neon_rim := Color("#54e6ff") if not momentary else Color("#5cffc4")
		var pearl_core := Color("#e8feff")

		# 雕刻深海古鲸骨栅门（与新砖壁同一深海蓝骨色系，告别紫色电量格违和感）
		draw_rect(Rect2(-half, box_size), void_c, true)
		var vertical := box_size.y >= box_size.x
		if vertical:
			draw_rect(Rect2(-half.x, -half.y, 2.0, box_size.y), bone_d, true)
			draw_rect(Rect2(half.x - 2.0, -half.y, 2.0, box_size.y), bone_d, true)
			draw_rect(Rect2(-half.x + 1.0, -half.y, 1.0, box_size.y), bone_m, true)
			draw_rect(Rect2(half.x - 2.0, -half.y, 1.0, box_size.y), bone_m, true)
			# 两根纵贯骨栅栏 + 交错鲸骨咬合牙
			draw_rect(Rect2(-4.0, -half.y + 3.0, 2.0, box_size.y - 6.0), bone_m, true)
			draw_rect(Rect2(2.0, -half.y + 3.0, 2.0, box_size.y - 6.0), bone_m, true)
			draw_rect(Rect2(-4.0, -half.y + 3.0, 1.0, box_size.y - 6.0), bone_hi, true)
			draw_rect(Rect2(2.0, -half.y + 3.0, 1.0, box_size.y - 6.0), bone_hi, true)
			var bars := maxi(3, int(box_size.y / 12.0))
			for idx in bars:
				var ty := roundf(-half.y + 5.0 + float(idx) * ((box_size.y - 10.0) / float(bars)))
				draw_rect(Rect2(-half.x + 2.0, ty, box_size.x - 4.0, 2.0), bone_d, true)
				draw_rect(Rect2(-half.x + 2.0, ty, box_size.x - 4.0, 1.0), bone_hi, true)
			for cap_y in [-half.y, half.y - 4.0]:
				draw_rect(Rect2(-half.x, cap_y, box_size.x, 4.0), bone_d, true)
				draw_rect(Rect2(-half.x + 1.0, cap_y + 1.0, box_size.x - 2.0, 1.0), bone_hi, true)
		else:
			draw_rect(Rect2(-half.x + 3.0, -4.0, box_size.x - 6.0, 2.0), bone_m, true)
			draw_rect(Rect2(-half.x + 3.0, 2.0, box_size.x - 6.0, 2.0), bone_m, true)
			var bars_h := maxi(3, int(box_size.x / 12.0))
			for idx in bars_h:
				var tx := roundf(-half.x + 5.0 + float(idx) * ((box_size.x - 10.0) / float(bars_h)))
				draw_rect(Rect2(tx, -half.y + 2.0, 2.0, box_size.y - 4.0), bone_d, true)
				draw_rect(Rect2(tx, -half.y + 2.0, 1.0, box_size.y - 4.0), bone_hi, true)
			for cap_x in [-half.x, half.x - 4.0]:
				draw_rect(Rect2(cap_x, -half.y, 4.0, box_size.y), bone_d, true)
				draw_rect(Rect2(cap_x + 1.0, -half.y + 1.0, 1.0, box_size.y - 2.0), bone_hi, true)

		# 中央古鲸珍珠锁核（克制青光呼吸）
		var glow := 0.72 + 0.28 * sin(t)
		draw_rect(Rect2(-3.0, -3.0, 6.0, 6.0), void_c, true)
		draw_rect(Rect2(-2.0, -2.0, 4.0, 4.0), Color(neon_rim.r, neon_rim.g, neon_rim.b, glow), true)
		draw_rect(Rect2(-1.0, -1.0, 2.0, 2.0), pearl_core, true)
