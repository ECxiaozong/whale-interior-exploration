extends Sprite2D
## 镶在固定底座的灯条。踏面压下时仍可辨认，颜色与回声灵一致。
func setup(plate: Node2D) -> void:
	name = "EchoStrip"
	var size: Vector2 = plate.get_meta("size")
	var width := maxi(12, 2 * roundi(size.x * 0.375))
	var pixels := Image.create(width, 2, false, Image.FORMAT_RGBA8)
	for x in width:
		var edge := mini(x, width - 1 - x)
		pixels.set_pixel(x, 0, Color("#5e85ff") if edge < 2 else (Color("#d1ffff") if edge == 2 else Color("#69efff")))
		pixels.set_pixel(x, 1, Color("#213573") if edge < 2 else Color("#2085df"))
	texture = ImageTexture.create_from_image(pixels)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var glow := CanvasItemMaterial.new()
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = glow
	z_index = 5
	position.y = size.y * 0.5 + 3
	if plate.has_meta("mirror_inverted"):
		position.y = -position.y
		flip_v = true
	set_pressed(false)

func set_pressed(down: bool) -> void:
	self_modulate = Color.WHITE if down else Color("#91cbec")
