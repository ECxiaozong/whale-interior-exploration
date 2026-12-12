extends RefCounted
## 共享踏板。以接触面为原点，台面凸出 5px，固定底座嵌入 3px。
## 宽度只改变横梁长度。两端状态灯与中央压纹始终按原生像素绘制。
const IDLE := Color("#ffb636")
const ACTIVE := Color("#39f5ce")
const INK := Color("#0a1327")
const CENTER_Y := -1
static var _textures := {}

static func texture(width: float, down: bool, accent := IDLE) -> ImageTexture:
	var w := maxi(12, roundi(width))
	var key := Vector3i(w, int(down), accent.to_rgba32())
	if _textures.has(key):
		return _textures[key]
	var img := Image.create(w, 8, false, Image.FORMAT_RGBA8)
	var center := w / 2
	var lamp := ACTIVE if down else accent
	var gleam := lamp.lerp(Color.WHITE, 0.72)
	# 暗边让踏板在亮石和血肉暗面都保留轮廓。两侧灯嵌在地面以下，箱子压住仍可见。
	img.fill_rect(Rect2i(0, 4, w, 4), INK)
	img.fill_rect(Rect2i(1, 5, w - 2, 2), Color("#3d5976"))
	for side in [1, w - 4]:
		img.fill_rect(Rect2i(side, 5, 3, 2), lamp)
		img.set_pixel(side + 1, 5, gleam)
	if down:
		img.fill_rect(Rect2i(1, 3, w - 2, 2), INK)
		img.fill_rect(Rect2i(2, 4, w - 4, 1), gleam)
		img.fill_rect(Rect2i(4, 5, w - 8, 2), INK)
		img.fill_rect(Rect2i(5, 5, w - 10, 1), ACTIVE)
		img.fill_rect(Rect2i(center - 2, 6, 4, 1), accent if accent != IDLE else ACTIVE.darkened(0.36))
	else:
		img.fill_rect(Rect2i(1, 1, w - 2, 3), INK)
		img.fill_rect(Rect2i(2, 0, w - 4, 5), INK)
		img.fill_rect(Rect2i(3, 1, w - 6, 1), gleam)
		img.fill_rect(Rect2i(2, 2, w - 4, 1), accent)
		img.fill_rect(Rect2i(3, 3, w - 6, 1), accent.darkened(0.32))
		for x in 3:
			img.set_pixel(center - 3 + x, 1 + x, INK)
			img.set_pixel(center + 2 - x, 1 + x, INK)
			img.set_pixel(center - 3 + x, 2 + x, gleam)
			img.set_pixel(center + 2 - x, 2 + x, gleam)
		for x in [2, w - 3]:
			img.set_pixel(x, 4, Color("#b3c7d6"))
	_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]

static func draw_at(canvas: CanvasItem, bounds: Rect2, down: bool, accent := IDLE) -> void:
	var tex := texture(bounds.size.x, down, accent)
	var origin := Vector2(bounds.get_center().x - tex.get_width() * 0.5, bounds.end.y + CENTER_Y - 4)
	canvas.draw_texture(tex, origin.round())

static func setup(node: Node2D, size: Vector2, fields: Dictionary, idle_glow: Color) -> void:
	var art := Sprite2D.new()
	art.name = "Art"
	art.texture = texture(size.x, false)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.position.y = size.y * 0.5 + CENTER_Y
	art.z_index = 3
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	art.material = unlit
	node.add_child(art)
	var glow := node.get_node("Glow") as Sprite2D
	var bright: bool = fields.get("high_visibility", false)
	idle_glow.a = clampf(float(fields.get("glow_strength", 0.36 if bright else idle_glow.a)), 0.0, 1.0)
	node.set_meta("idle_glow", idle_glow)
	glow.self_modulate = idle_glow
	glow.position.y = art.position.y
	glow.scale = Vector2(size.x + 20, 24 if bright else 14) / glow.texture.get_size()
	glow.z_index = 2
	var additive := CanvasItemMaterial.new()
	additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = additive
