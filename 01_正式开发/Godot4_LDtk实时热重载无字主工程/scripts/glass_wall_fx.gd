extends StaticBody2D
## 透明海玻璃隔断墙（#8）：物理实心不可穿越，同时保持高度透光让玩家一眼看到背后的隐藏密室与收集物。

var box_size := Vector2(16, 80)
var tint := Color("#8be8ff")
var _tex: ImageTexture

func configure(sz: Vector2, glass_tint := "#8be8ff") -> void:
	box_size = Vector2(maxf(8.0, sz.x), maxf(16.0, sz.y))
	tint = Color(glass_tint) if Color.html_is_valid(glass_tint) else Color("#8be8ff")
	collision_layer = 1
	collision_mask = 0
	set_meta("surface", "hard_smooth")
	z_index = 2
	_build_tex()

func _build_tex() -> void:
	var w := maxi(8, roundi(box_size.x))
	var h := maxi(16, roundi(box_size.y))
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rim_dark := Color("#163046")
	var rim_edge := Color("#4c8aa8")
	var glass_fill := Color(tint.r, tint.g, tint.b, 0.22)
	var glass_shine := Color(0.92, 0.99, 1.0, 0.56)
	var glass_rib := Color(0.60, 0.94, 1.0, 0.36)
	img.fill(glass_fill)
	for py in h:
		for px in w:
			var border_x := px == 0 or px == w - 1
			var border_y := py == 0 or py == h - 1
			if border_x or border_y:
				img.set_pixel(px, py, rim_dark if (px == 0 or py == 0 or px == w - 1 or py == h - 1) else rim_edge)
			elif px == 1 or px == w - 2 or py == 1 or py == h - 2:
				img.set_pixel(px, py, rim_edge)
			elif (py % 16) == 0:
				img.set_pixel(px, py, glass_rib)
			elif ((px + py) % 13) == 3 or ((px + py) % 13) == 4:
				img.set_pixel(px, py, glass_shine)
	_tex = ImageTexture.create_from_image(img)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()

func _draw() -> void:
	if _tex != null:
		draw_texture(_tex, -box_size * 0.5)
