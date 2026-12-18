extends RefCounted
## 只画在原有骨箱表面和装饰层。落井时源箱和井底落点共用同一枚心扣。
const DROP := "a2_11_crate_drop"

static func marked_box(fields: Dictionary) -> bool:
	return fields.get("channel", "") == DROP or str(fields.get("requires_channel", "")).get_slice(":", 1) == DROP

static func pixels(rows: Array, ink: Array, unlit: bool) -> Sprite2D:
	var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var shade := int(rows[y][x])
			if shade:
				img.set_pixel(x, y, ink[shade - 1])
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if unlit:
		var enamel := CanvasItemMaterial.new()
		enamel.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		sprite.material = enamel
	return sprite

static func heart() -> Sprite2D:
	var stud := pixels([
		"0011001100",
		"0133113310",
		"1344333321",
		"1333333321",
		"0123333210",
		"0012332100",
		"0001221000",
		"0000110000",
	], [Color("#381733"), Color("#b43468"), Color("#ff78a1"), Color("#ffe4d4")], true)
	stud.name = "HeartStud"
	return stud

static func straw_hat() -> Sprite2D:
	var hat := pixels([
		"0000000000000000",
		"0000000000000000",
		"0000000000000000",
		"0000000000000000",
		"0000000000000000",
		"0000001111000000",
		"0000114554110000",
		"0001545454431000",
		"0001454443431000",
		"0001444343321000",
		"0001677777661000",
		"0014666666663100",
		"1145444443434311",
		"1343443434333321",
		"0112222222222110",
		"0001111111111000",
	], [Color("#291932"), Color("#88502f"), Color("#ca803b"), Color("#f5bc55"),
		Color("#ffe297"), Color("#a32238"), Color("#ff4544")], false)
	hat.z_index = -1
	return hat
