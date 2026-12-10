extends RefCounted

const Grid := preload("res://scripts/room_grid.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const EXTRA_PROPS := preload("res://assets/environment/props/extra_props_decor_sheet.png")
const PHASE_COLORS := {"orange": Color("#c99567"), "cyan": Color("#77bcb5"), "violet": Color("#ae91ca"), "red": Color("#c68189")}

# Each row is a strip of the bridge at native pixel resolution. The dark
# underside breaks into teeth so light can show through the split timbers.
const BONE_STRIP := [
	".hhiiiiiiihhhiiiiihhhhii",
	"ihhhhhhhhhiiiihiiiiiiihh",
	"hhggcccchhhhhhhhhhccgggh",
	"ccgggggcccchccchhhgggccg",
	"cchhhccgggccggcchhhhccgg",
	"hccccccbbggggccgggcccchh",
	"ggggbbbgcccccggbbgggggcc",
	"bbgggccgggggccggggbbbbgg",
	"sbbbbbbbbbgggbbbbbbbbsbb",
	"ssbsdddssbbbbsdddsbbsssd",
	".dd...dsdsbssd...dssdd..",
	".......d..dsd.....dd....",
]
const BONE_INK := {
	"i": Color("#d8d2b8"), "h": Color("#bab198"), "g": Color("#8b7a5e"),
	"c": Color("#a28e70"), "b": Color("#4e3f35"), "s": Color("#1d2c28"),
	"d": Color("#0f1719"), ".": Color.TRANSPARENT,
}
const CARRIAGE_STRIP := [
	"hhhiiiiiihhh", "gghhhhggghhg", "bbbggggggbbb", "rbbbbbbbbrbb",
	"grccccccrgcc", "cgrccccrgccc", "ccgrccrgcccc", "bbbgrrgbbbbb",
	"ssbbbbbbbbss", "..ssssssss..",
]
const CARRIAGE_INK := {
	"i": Color("#def5de"), "h": Color("#b8ddd4"), "g": Color("#788e88"),
	"r": Color("#7a5e44"), "c": Color("#38454f"), "b": Color("#253539"),
	"s": Color("#162224"), ".": Color.TRANSPARENT,
}
static var textures: Dictionary = {}

static func platform_image(size: Vector2i, brittle: bool) -> Image:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var strip := BONE_STRIP if brittle else CARRIAGE_STRIP
	var ink := BONE_INK if brittle else CARRIAGE_INK
	for y in size.y:
		var row: String = strip[floori(float(y) * strip.size() / size.y)]
		for x in size.x:
			img.set_pixel(x, y, ink[row[x % row.length()]])
	if brittle:
		paint_fractures(img, BONE_INK.g, BONE_INK.b)
	else:
		for x in range(10, size.x - 5, 24):
			img.fill_rect(Rect2i(x, 2, 4, 3), Color("#17342e"))
			img.fill_rect(Rect2i(x + 1, 3, 2, 1), Color("#74efc0"))
	for edge in [0, maxi(0, size.x - 4)]:
		img.fill_rect(Rect2i(edge, 1, 4, maxi(1, size.y - 3)), Color("#2d242c"))
		img.fill_rect(Rect2i(edge + 1, 1, 2, maxi(1, size.y - 4)), Color("#68574b"))
		img.fill_rect(Rect2i(edge + 1, 2, 1, 1), Color("#cbb99c"))
		img.fill_rect(Rect2i(edge + 2, size.y - 4, 1, 1), Color("#171c22"))
	return img

static func paint_fractures(img: Image, lip: Color, fissure: Color) -> void:
	for x in range(8, img.get_width() - 4, 12):
		var depth := 2 + (x / 12) % 3
		img.fill_rect(Rect2i(x, 0, 1, 2), lip)
		img.fill_rect(Rect2i(x - 1, 2, 1, depth), fissure)
		img.fill_rect(Rect2i(x - 2, depth + 2, 1, 1), lip)

static func panel_image(size: Vector2i, accent: Color, control: bool) -> Image:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color("#20292e"))
	img.fill_rect(Rect2i(1, 1, size.x - 2, size.y - 2), accent.darkened(0.50))
	img.fill_rect(Rect2i(2, 1, size.x - 4, 1), accent.lightened(0.18))
	img.fill_rect(Rect2i(3, 3, size.x - 6, size.y - 6), Color("#303842"))
	var mid := size.y / 2
	if control:
		# A recessed indicator between two bronze contacts.
		img.fill_rect(Rect2i(2, mid - 1, size.x - 4, 3), Color("#7a5e44"))
		img.fill_rect(Rect2i(size.x / 4, mid - 2, maxi(2, size.x / 2), 3), accent)
		img.fill_rect(Rect2i(size.x / 4 + 1, mid - 2, maxi(1, size.x / 2 - 2), 1), accent.lightened(0.65))
	else:
		# Pairs of opposing steps read as a phase crystal, even on a tall gate.
		for cy in range(mid % 12, size.y, 12):
			for cx in range(7, size.x - 2, 12):
				for step in range(-2, 3):
					var span := 3 - absi(step)
					img.fill_rect(Rect2i(cx - span + 1, cy + step, span * 2 - 1, 1), accent)
				img.fill_rect(Rect2i(cx, cy - 1, 1, 2), accent.lightened(0.64))
	return img

static func mechanism_texture(kind: String, f: Dictionary, size: Vector2i) -> ImageTexture:
	var brittle := f.has("crumble_delay")
	var accent: Color = PHASE_COLORS.get(f.get("channel", ""), Color("#c39b70"))
	var key := [kind, size, brittle, accent]
	if not textures.has(key):
		var img: Image
		if kind == "Act2Platform":
			img = platform_image(size, brittle)
		else:
			img = panel_image(size, accent, kind == "Act2Control")
		textures[key] = ImageTexture.create_from_image(img)
	return textures[key]

# The room owns the channel logic. Follow its latched or momentary value
# here so the sprite's lamp also responds to shots and linked controls.
class ControlArt extends Sprite2D:
	var channel: String
	func _physics_process(_dt: float) -> void:
		var room := get_parent().get_parent()
		self_modulate = Color("#e2ffb2") if room.act2_channels_on(channel) else Color.WHITE

static func wall_texture() -> ImageTexture:
	var atlas := Grid.TILESET.get_source(0) as TileSetAtlasSource
	return ImageTexture.create_from_image(atlas.texture.get_image().get_region(Rect2i(0, 0, 16, 16)))

static func attach(node: Node2D, kind: String, f: Dictionary, size: Vector2, pos: Vector2, iid: String, wall: Texture2D) -> void:
	if kind in ["Act2Platform", "Act2PhaseBlock", "Act2Control"]:
		var art := ControlArt.new() if kind == "Act2Control" else Sprite2D.new()
		if art is ControlArt:
			art.channel = str(f.get("channel", ""))
		art.name = "MechanismArt"
		var pixels := Vector2i(size.round()).max(Vector2i.ONE)
		art.texture = mechanism_texture(kind, f, pixels)
		if kind == "Act2Platform" and f.has("crumble_delay"):
			var key := ["cracks", pixels]
			if not textures.has(key):
				var fissures := Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
				paint_fractures(fissures, Color("#ffe6a6"), Color("#ffaf78"))
				textures[key] = ImageTexture.create_from_image(fissures)
			var cracks := Sprite2D.new()
			cracks.name = "Cracks"
			cracks.texture = textures[key]
			cracks.hide()
			art.add_child(cracks)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		node.add_child(art)
	elif kind in ["Act2Solid", "Act2AcidPool"]:
		var art := Sprite2D.new()
		art.name = "MechanismArt"
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		art.region_enabled = true
		art.region_rect = Rect2(Vector2.ZERO, size)
		if kind == "Act2Solid":
			if wall == null and not textures.has("wall"):
				textures["wall"] = wall_texture()
			art.texture = wall if wall != null else textures["wall"]
			art.self_modulate = Color("#a9bdad") if wall != null else Color("#906c79")
			art.visible = f.get("show_art", true)
		else:
			if not textures.has("acid"):
				var liquid := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
				liquid.fill(Color("#587444"))
				liquid.fill_rect(Rect2i(2, 4, 4, 1), Color("#6b8949"))
				liquid.fill_rect(Rect2i(6, 3, 2, 1), Color("#7e994e"))
				liquid.fill_rect(Rect2i(11, 12, 3, 1), Color("#435c3c"))
				textures["acid"] = ImageTexture.create_from_image(liquid)
			art.texture = textures["acid"]
		node.add_child(art)
	elif kind == "Act2AcidDrop":
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var nozzle := Sprite2D.new()
		nozzle.name = "Nozzle"
		nozzle.texture = EXTRA_PROPS
		nozzle.region_enabled = true
		nozzle.region_rect = Rect2(0, 16, 16, 16)
		nozzle.position = Vector2(0, -1)
		nozzle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		nozzle.material = unshaded
		nozzle.modulate = Color("#c8f66c")
		node.add_child(nozzle)
		var nozzle_halo := Sprite2D.new()
		nozzle_halo.name = "NozzleHalo"
		nozzle_halo.texture = Atmosphere.light_texture()
		nozzle_halo.scale = Vector2(0.24, 0.24)
		nozzle_halo.position = Vector2(0, 2)
		nozzle_halo.material = add_mat
		nozzle_halo.modulate = Color(0.62, 1.0, 0.22, 0.26)
		node.add_child(nozzle_halo)
		if f.has("mount_y"):
			var pipe := Line2D.new()
			pipe.points = PackedVector2Array([Vector2(0, float(f.mount_y)-pos.y),Vector2(0,-5)])
			pipe.width = 2
			pipe.default_color = Color("#9f9262")
			node.add_child(pipe)
		var drop := Polygon2D.new()
		drop.name = "Drop"
		drop.polygon = PackedVector2Array()
		drop.color = Color.TRANSPARENT
		var drop_halo := Sprite2D.new()
		drop_halo.texture = Atmosphere.light_texture()
		drop_halo.scale = Vector2(0.26, 0.26)
		drop_halo.material = add_mat
		drop_halo.modulate = Color(0.74, 1.0, 0.24, 0.42)
		drop.add_child(drop_halo)
		var drop_art := Sprite2D.new()
		drop_art.texture = EXTRA_PROPS
		drop_art.region_enabled = true
		drop_art.region_rect = Rect2(16, 16, 16, 16)
		drop_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		drop_art.material = unshaded
		drop_art.modulate = Color("#e8ff64")
		drop.add_child(drop_art)
		node.add_child(drop)
		node.set_meta("offset", float(int(iid) % 5) * 0.47)
		node.set_meta("cycle", -1)
		node.set_meta("landed", false)
	elif kind == "Act2PhaseLever":
		var arm := Line2D.new()
		arm.name = "Arm"
		arm.points = PackedVector2Array([Vector2(0,5),Vector2(-5,-6)])
		arm.width = 2
		arm.default_color = PHASE_COLORS.get(f.channel, Color.WHITE)
		node.add_child(arm)
