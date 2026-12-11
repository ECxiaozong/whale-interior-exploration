extends RefCounted

const SIZES := {
	"temple_statue_octopus": Vector2i(32, 32),
	"temple_statue_shrimp": Vector2i(24, 24),
	"temple_statue_puffer": Vector2i(24, 24),
	"temple_statue_octopus_corrupt": Vector2i(32, 32),
	"temple_statue_shrimp_corrupt": Vector2i(24, 24),
	"temple_statue_puffer_corrupt": Vector2i(24, 24),
	"temple_brazier_holy": Vector2i(16, 24),
	"temple_brazier_corrupt": Vector2i(16, 24),
	"temple_torch_wall": Vector2i(12, 20),
	"temple_sakura_tree": Vector2i(64, 64),
	"temple_spider_lily_tree": Vector2i(64, 64),
}
# Ink, carved shadow, stone face, polished lip.
const MARBLE := [Color("#6d5e50"), Color("#b8a58e"), Color("#e8dac2"), Color("#fff7e8")]
const RUIN := [Color("#1d060d"), Color("#541727"), Color("#8e2a3f"), Color("#cc5264")]
const IRON := [Color("#1c2332"), Color("#39485b"), Color("#697b8d"), Color("#9eacb6")]
const VINE := [Color("#280814"), Color("#6b142a"), Color("#a82644"), Color("#9952c2")]
const BARK_SAKURA := [Color("#2e1c18"), Color("#4d322b"), Color("#704b3e"), Color("#8c6252")]
const PROP_SAKURA_TEX := preload("res://assets/environment/act5_temple/prop_sakura_tree.png")
const PROP_SPIDER_TEX := preload("res://assets/environment/act5_temple/prop_spider_lily_tree.png")

const OCTOPUS := [
	"...........11111",
	".........122334321",
	"........12344333221",
	".......1234333333221",
	".......1233333333221",
	".......1233323333221",
	"........22232333221",
	"........21232231221",
	".........223332221",
	".......122333332221",
	".....1223322332333221",
	"...1233322332232233321",
	"..123321233212322123321",
	"..2321.23321.2321..23221",
	".2321.23221..12321..23221",
	".232..2321....12321..1232.21",
	".2321.1232..21.12321..232.32",
	".12332.1232231..123212332231",
	"..1221..12331.21.1233322111",
	"......21.....1321..1221",
	".....123222223322221",
]
const SHRIMP := [
	"...............1111",
	"............1221...21",
	"..........121...121",
	".....11..21..12321",
	"....2322122212321...21",
	"....123233331231..1231",
	".21..1233321333212321",
	".23212322333321233331",
	"..23332232221.23443221",
	"..123232221..234333221",
	"...123221.21..1222221",
	"..2321..12.12...1111",
	".23321.21...21",
	".1221",
]
const PUFFER := [
	".........2....2",
	".....2...32..23",
	".....32123322321",
	"...12233443333221",
	"...233433323333322",
	"..23333333332234221..32",
	".223233233322231321.232",
	"23333333322332333212321",
	".2333333322343333223321",
	"..233332322233332212321",
	"...222333333333221..21",
	"....1222323222221",
	"......21.232.221",
	"..........2...1",
]
const CHALICE := [
	"1443334333344431", "1232222222223221", ".23232323232321",
	"..232323232321", "...1223232321", ".....122321", "......2321",
	"......231", "......231", ".....12321", "....1233221",
	"...123333221", "..144333333321", "..122222222221",
]
const SCONCE := [
	".143333321", "..2323221", "...23221", "....221..21", "....231.231",
	"....1232321", ".....122321", ".......1231", "........231", "........121",
]
const FLAMES := [
	["....2", "...23", ".1.23", ".21232", "..23221", ".123332", ".123432", "..23321"],
	["..2", "..21", "..32..2", "..232.2", ".123232", ".123332", "..234321", "..23321"],
	[".....1", "....21", "...231", "..232", "..232.1", ".123322", ".123432", "..23321"],
]
const GOLD := [Color("#b66947"), Color("#eaa64e"), Color("#ffd978"), Color("#fff6cc")]
const COALS := [
	["..12", ".123.1", "12233221"],
	[".....1", "..1222", "12232321"],
	["...1", ".1221", "12332221"],
]
const EMBER := [Color("#4a1525"), Color("#762331"), Color("#a82838"), Color("#be5553")]
static var _frames := {}
static var _halo: ImageTexture

static func supports(key: String) -> bool:
	return SIZES.has(key)

static func _stamp(img: Image, origin: Vector2i, rows: Array, palette: Array) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				img.set_pixel(origin.x + x, origin.y + y, palette[int(row[x]) - 1])

static func _statue(img: Image, key: String, stone: Array, corrupt: bool) -> void:
	var width := img.get_width()
	var base := img.get_height() - 6
	if key.contains("octopus"):
		_stamp(img, Vector2i(1, base - OCTOPUS.size()), OCTOPUS, stone)
	elif key.contains("shrimp"):
		_stamp(img, Vector2i(1, base - SHRIMP.size()), SHRIMP, stone)
	else:
		_stamp(img, Vector2i(0, base - PUFFER.size()), PUFFER, stone)
	img.fill_rect(Rect2i(3, base, width - 6, 5), stone[0])
	img.fill_rect(Rect2i(2, base, width - 4, 1), stone[3])
	img.fill_rect(Rect2i(4, base + 1, width - 8, 3), stone[1])
	for x in range(4, width - 7, 5):
		_stamp(img, Vector2i(x, base + 1), ["..32", ".31", "21"], stone)
	img.fill_rect(Rect2i(1, base + 4, width - 2, 1), stone[2])
	img.fill_rect(Rect2i(1, base + 5, width - 2, 1), stone[0])
	if corrupt:
		# A split through the relief and a hooked vine climbing across its plinth.
		_stamp(img, Vector2i(width >> 1, base - 12), ["..1", ".1", ".11", "1..1", ".1", ".1"], stone)
		_stamp(img, Vector2i(3, base - 9), [
			"...3", "..22", ".21..2", ".21.2", "..221", "...122...3",
			".....12222", ".....2...1221", "............221", "..............22",
		], VINE)
		img.flip_y()

static func _lamp(img: Image, key: String, index: int, stone: Array) -> void:
	var torch := key == "temple_torch_wall"
	var corrupt := key == "temple_brazier_corrupt"
	if torch:
		_stamp(img, Vector2i(1, 10), SCONCE, IRON)
	else:
		_stamp(img, Vector2i(0, 10), CHALICE, stone)
	if corrupt:
		_stamp(img, Vector2i(7, 10), ["1", ".1", "1", ".1"], RUIN)
		_stamp(img, Vector2i(4, 7), COALS[index], EMBER)
		img.flip_y()
		# Detached ash drifts towards screen-up even beneath the inverted bowl.
		img.set_pixel(2 + index % 2, 19 - index * 2, Color("#87677599"))
		img.set_pixel(12, 22 - index, EMBER[1])
	else:
		_stamp(img, Vector2i(3 if torch else 4, 2), FLAMES[index], GOLD)

static func _draw_disc(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				var px := cx + dx
				var py := cy + dy
				if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
					img.set_pixel(px, py, col)

static func _draw_branch(img: Image, p0: Vector2, p1: Vector2, r0: float, r1: float, bark: Array) -> void:
	var steps := maxi(8, int(p0.distance_to(p1) * 1.4))
	for i in steps + 1:
		var t := float(i) / float(steps)
		var pt := p0.lerp(p1, t)
		var rad := roundi(lerpf(r0, r1, t))
		_draw_disc(img, roundi(pt.x), roundi(pt.y), rad, bark[0])
		if rad >= 1:
			_draw_disc(img, roundi(pt.x), roundi(pt.y), maxi(0, rad - 1), bark[1])
		var hi_x := clampi(roundi(pt.x) - maxi(0, rad - 1), 0, img.get_width() - 1)
		var hi_y := clampi(roundi(pt.y), 0, img.get_height() - 1)
		img.set_pixel(hi_x, hi_y, bark[2])

static func _outline_pass(img: Image, ink: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var copy := img.duplicate() as Image
	for y in h:
		for x in w:
			if copy.get_pixel(x, y).a > 0.05:
				continue
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nx := x + d.x
				var ny := y + d.y
				if nx >= 0 and nx < w and ny >= 0 and ny < h and copy.get_pixel(nx, ny).a > 0.1:
					img.set_pixel(x, y, ink)
					break

static func _art_frames(key: String) -> SpriteFrames:
	if _frames.has(key):
		return _frames[key]
	var frames := SpriteFrames.new()
	var size: Vector2i = SIZES[key]
	var statue := key.begins_with("temple_statue")
	var tree := key in ["temple_sakura_tree", "temple_spider_lily_tree"]
	var corrupt := key.ends_with("_corrupt") or key == "temple_spider_lily_tree"
	var stone := RUIN if corrupt else MARBLE
	var outline := Color("#12030a") if corrupt else Color("#3a2e27")
	frames.set_animation_speed(&"default", 6.0)
	if tree:
		var tex := PROP_SPIDER_TEX if corrupt else PROP_SAKURA_TEX
		frames.add_frame(&"default", ImageTexture.create_from_image(tex.get_image()))
	else:
		for i in (1 if statue else 3):
			var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			if statue:
				_statue(img, key, stone, corrupt)
			else:
				_lamp(img, key, i, stone)
			_outline_pass(img, outline)
			frames.add_frame(&"default", ImageTexture.create_from_image(img))
	_frames[key] = frames
	return frames

static func _glow_texture() -> ImageTexture:
	if _halo == null:
		var img := Image.create(17, 17, false, Image.FORMAT_RGBA8)
		for y in 17:
			for x in 17:
				var falloff := maxf(0.0, 1.0 - Vector2(x - 8, y - 8).length() / 8.0)
				img.set_pixel(x, y, Color(Color.WHITE, falloff * falloff))
		_halo = ImageTexture.create_from_image(img)
	return _halo

static func build(key: String, size: Vector2, additive_material: Callable) -> Node2D:
	var prop := Node2D.new()
	prop.z_index = -2
	prop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prop.scale = size / Vector2(SIZES[key])
	var art := AnimatedSprite2D.new()
	art.name = "Art"
	art.sprite_frames = _art_frames(key)
	prop.add_child(art)
	if art.sprite_frames.get_frame_count(&"default") > 1:
		var glow := Sprite2D.new()
		glow.name = "Glow"
		glow.texture = _glow_texture()
		# The room shares this material with interactive lights.
		var mat: CanvasItemMaterial = additive_material.call().duplicate()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		glow.material = mat
		var corrupt := key.ends_with("_corrupt")
		glow.modulate = Color("#a8283838") if corrupt else Color("#ffd97842")
		glow.position = Vector2(0, 4 if corrupt else -4)
		glow.show_behind_parent = true
		art.add_child(glow)
		art.play()
	return prop
