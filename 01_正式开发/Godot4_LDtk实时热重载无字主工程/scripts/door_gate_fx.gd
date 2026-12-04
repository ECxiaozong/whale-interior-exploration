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
		var rim := Color("#0a121d")
		var steel := Color("#1a2b3e")
		var bone_d := Color("#465d72")
		var bone_m := Color("#839eb3")
		var bone_hi := Color("#cce2ee")
		var lock_col := Color("#ffb84d") if not momentary else Color("#5cf2d6")
		var lock_core := Color("#fff0c2") if not momentary else Color("#d2fff6")

		# 外轮廓与沉稳深骨铁底
		draw_rect(Rect2(-half, box_size), rim, true)
		draw_rect(Rect2(-half + Vector2(1, 1), box_size - Vector2(2, 2)), steel, true)

		var vertical := box_size.y >= box_size.x
		if vertical:
			# 1:1 像素不拉伸双道骨栅竖柱 + 规整横铆钉
			var bx1 := roundf(-half.x + 3.0)
			var bx2 := roundf(half.x - 6.0)
			for bx in [bx1, bx2]:
				draw_rect(Rect2(bx, -half.y + 4, 3, box_size.y - 8), bone_d, true)
				draw_rect(Rect2(bx, -half.y + 4, 1.5, box_size.y - 8), bone_m, true)
			# 上下雕刻厚重门楣与基座（固定 5px 高，绝不拉伸！）
			for cap_y in [-half.y + 1.0, half.y - 6.0]:
				draw_rect(Rect2(-half.x + 1, cap_y, box_size.x - 2, 5), bone_d, true)
				draw_rect(Rect2(-half.x + 2, cap_y, box_size.x - 4, 1.5), bone_hi, true)
				draw_rect(Rect2(-half.x + 1, cap_y + 4, box_size.x - 2, 1), rim, true)
			# 横向锁闩
			draw_rect(Rect2(-half.x + 1, -3, box_size.x - 2, 6), rim, true)
			draw_rect(Rect2(-half.x + 2, -2, box_size.x - 4, 4), bone_m, true)
		else:
			# 横门：左右门墩 + 双道横骨栅
			for by in [roundf(-half.y + 3.0), roundf(half.y - 6.0)]:
				draw_rect(Rect2(-half.x + 4, by, box_size.x - 8, 3), bone_d, true)
				draw_rect(Rect2(-half.x + 4, by, box_size.x - 8, 1.5), bone_m, true)
			for cap_x in [-half.x + 1.0, half.x - 6.0]:
				draw_rect(Rect2(cap_x, -half.y + 1, 5, box_size.y - 2), bone_d, true)
				draw_rect(Rect2(cap_x, -half.y + 2, 1.5, box_size.y - 4), bone_hi, true)
			draw_rect(Rect2(-3, -half.y + 1, 6, box_size.y - 2), rim, true)
			draw_rect(Rect2(-2, -half.y + 2, 4, box_size.y - 4), bone_m, true)

		# 中央发光机关锁芯（一眼看出需要开关/压板解锁！）
		var glow := 0.78 + 0.22 * sin(t)
		draw_rect(Rect2(-4, -4, 8, 8), rim, true)
		draw_rect(Rect2(-3, -3, 6, 6), Color(lock_col.r, lock_col.g, lock_col.b, glow), true)
		draw_rect(Rect2(-1.5, -1.5, 3, 3), lock_core, true)
