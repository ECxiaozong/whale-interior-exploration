extends RefCounted
const GameKeys := preload("res://scripts/gameplay_keys.gd")

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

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
	"temple_aegean_palm": Vector2i(48, 56),
	"temple_seashell": Vector2i(16, 12),
	"temple_harp": Vector2i(20, 28),
	"temple_vine_fishbone": Vector2i(48, 28),
	"temple_blood_altar": Vector2i(48, 40),
}
# Ink, carved shadow, stone face, polished lip.
const MARBLE := [Color("#6d5e50"), Color("#b8a58e"), Color("#e8dac2"), Color("#fff7e8")]
const RUIN := [Color("#1d060d"), Color("#541727"), Color("#8e2a3f"), Color("#cc5264")]
const IRON := [Color("#1c2332"), Color("#39485b"), Color("#697b8d"), Color("#9eacb6")]
const VINE := [Color("#280814"), Color("#6b142a"), Color("#a82644"), Color("#9952c2")]
const BARK_SAKURA := [Color("#2e1c18"), Color("#4d322b"), Color("#704b3e"), Color("#8c6252")]
const PROP_SAKURA_TEX := preload("res://assets/environment/act5_temple/prop_sakura_tree.png")
const PROP_SPIDER_TEX := preload("res://assets/environment/act5_temple/prop_spider_lily_tree.png")
const ACT5_CANDLE := preload("res://assets/environment/act5_temple/act5_mirror_candle.png")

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
	var corrupt := key.ends_with("_corrupt") or key in ["temple_spider_lily_tree", "temple_vine_fishbone", "temple_blood_altar"]
	var stone := RUIN if corrupt else MARBLE
	var outline := Color("#12030a") if corrupt else Color("#4a538a")
	frames.set_animation_speed(&"default", 6.0)
	if tree:
		var tex := PROP_SPIDER_TEX if corrupt else PROP_SAKURA_TEX
		frames.add_frame(&"default", ImageTexture.create_from_image(tex.get_image()))
	elif key == "temple_aegean_palm":
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		_draw_aegean_palm(img)
		frames.add_frame(&"default", ImageTexture.create_from_image(img))
	elif key == "temple_seashell":
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		_draw_seashell(img)
		frames.add_frame(&"default", ImageTexture.create_from_image(img))
	elif key == "temple_vine_fishbone":
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		_draw_vine_fishbone(img)
		frames.add_frame(&"default", ImageTexture.create_from_image(img))
	elif key == "temple_harp":
		for i in 3:
			var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			_draw_harp(img, i)
			_outline_pass(img, Color("#4a538a"))
			frames.add_frame(&"default", ImageTexture.create_from_image(img))
	elif key == "temple_blood_altar":
		var props := ACT5_CANDLE.get_image()
		for i in 3:
			var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			_draw_blood_altar(img, i, props)
			_outline_pass(img, Color("#0c0104"))
			frames.add_frame(&"default", ImageTexture.create_from_image(img))
	else:
		for i in (1 if statue else 3):
			var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			if statue:
				_statue(img, key, stone, corrupt)
			else:
				_lamp(img, key, i, stone)
			_outline_pass(img, Color("#12030a") if corrupt else Color("#3a2e27"))
			frames.add_frame(&"default", ImageTexture.create_from_image(img))
	_frames[key] = frames
	return frames

static func _draw_aegean_palm(img: Image) -> void:
	# 爱琴海希腊棕榈树：弧形浅沙棕树干 + 柔和青绿/奶金向阳棕榈羽叶
	var trunk := [Color("#636db3"), Color("#b89d7a"), Color("#dfc89f"), Color("#f5e8c8")]
	var leaf := [Color("#436a7a"), Color("#639c9b"), Color("#8ec7b8"), Color("#d8f0dc")]
	# 微微弯曲的树干 (底部 x=23, y=55 -> 树冠 x=26, y=18)
	for step in range(38):
		var t := float(step) / 37.0
		var py := 55 - step
		var px := roundi(23.0 + sin(t * 2.2) * 3.8 + t * 2.5)
		var rad := 2 if t < 0.28 else 1
		for dx in range(-rad, rad + 1):
			var c: Color = trunk[0] if (dx == -rad or dx == rad) else (trunk[3] if (step % 4 == 0 and dx <= 0) else (trunk[2] if dx <= 0 else trunk[1]))
			if px + dx >= 0 and px + dx < img.get_width() and py >= 0 and py < img.get_height():
				img.set_pixel(px + dx, py, c)
	# 6 枝展开下垂的爱琴海棕榈羽叶
	var crown := Vector2(26, 17)
	var fronds := [
		Vector2(-19, -6), Vector2(-17, 5), Vector2(-10, -13),
		Vector2(18, -7), Vector2(17, 6), Vector2(9, -13),
	]
	for dir: Vector2 in fronds:
		for i in range(1, 18):
			var t := float(i) / 17.0
			var p := crown + dir * t + Vector2(0, t * t * 9.5)
			var ix := roundi(p.x)
			var iy := roundi(p.y)
			if ix < 1 or ix >= img.get_width() - 1 or iy < 1 or iy >= img.get_height() - 1:
				continue
			img.set_pixel(ix, iy, leaf[3] if t < 0.55 else leaf[2])
			img.set_pixel(ix, iy - 1, leaf[3] if t < 0.4 else leaf[1])
			# 羽状下垂小叶丝
			var droop := 2 + int(sin(t * PI) * 3.5)
			for dy in range(1, droop + 1):
				if iy + dy < img.get_height():
					img.set_pixel(ix, iy + dy, leaf[0] if dy == droop else (leaf[1] if dy > 1 else leaf[2]))
	# 树冠椰果/金果点缀
	for cpos: Vector2i in [Vector2i(24, 19), Vector2i(27, 19), Vector2i(25, 21)]:
		_draw_disc(img, cpos.x, cpos.y, 1, trunk[2])
		img.set_pixel(cpos.x, cpos.y - 1, trunk[3])

static func _draw_seashell(img: Image) -> void:
	# 爱琴海珍珠扇贝 + 旁侧小海螺
	var p := [Color("#5c65a8"), Color("#b8c3ee"), Color("#e8ecf9"), Color("#ffffff"), Color("#f0dca2")]
	var rows := [
		"....1111........",
		"..11343411......",
		".1343434321.....",
		".1234343221..11.",
		"..12333221..1451",
		"...125521..13421",
		"....1111...1111.",
	]
	_stamp(img, Vector2i(0, 5), rows, p)

static func _draw_harp(img: Image, idx: int) -> void:
	# 希腊神圣金白竖琴（Lyre/Harp）
	var g := [Color("#9e7d40"), Color("#d9bc77"), Color("#f0dca2"), Color("#fff9e2"), Color("#dce2f7")]
	var rows := [
		".....1233321....",
		"...12343223421..",
		"..13421....1341.",
		"..1321......1321",
		"..1321......1321",
		"...121......121.",
		"...121......121.",
		"....121....121..",
		"....121....121..",
		".....121..121...",
		".....12222221...",
		"....1555555551..",
		"...154444444451.",
		"...111111111111.",
	]
	_stamp(img, Vector2i(2, 13), rows, g)
	# 4 根微光琴弦（随帧轻微闪烁）
	for sx: int in [7, 9, 11, 13]:
		for sy in range(15, 24):
			var shimmer: bool = ((sx + sy + idx) % 3 == 0)
			img.set_pixel(sx, sy, g[3] if shimmer else g[2])

static func _draw_vine_fishbone(img: Image) -> void:
	# 48x28 高对比惨白大号鱼骨头（鱼头骷髅+粗脊柱+5对长鱼肋+尾骨）+ 猩红粗藤缠绕勒紧
	var bone := [Color("#18060c"), Color("#b3a4aa"), Color("#e8dee2"), Color("#ffffff")]
	var vine := [Color("#0c0104"), Color("#5c0916"), Color("#a81426"), Color("#e6293f")]
	var rows := [
		".......111111...................................",
		".....1134444311.................................",
		"....134444444431......11...11...11...11.........",
		"...13441114444431....1341.1341.1341.1341.....11.",
		"..1344111114444431...1341.1341.1341.1341....1341",
		"..1344111114444431...1231.1231.1231.1231...13431",
		"..1344411144444431111134111341113411134111134321",
		"..134444444444444444444444444444444444444444321.",
		"...134144144144431111134111341113411134111134321",
		"....1212212212231....1231.1231.1231.1231...13431",
		".....11111111111.....1341.1341.1341.1341....1341",
		".....................1231.1231.1231.1231.....11.",
		"......................11...11...11...11.........",
	]
	_stamp(img, Vector2i(0, 7), rows, bone)
	# 两道粗壮猩红藤蔓斜穿勒住鱼骨脊柱（保留大面积高亮白骨不被盖死！）
	for band_x: int in [16, 26, 35]:
		for dy in range(0, 26):
			var vx := band_x + roundi(sin(float(dy) * 0.25) * 2.5)
			if vx >= 1 and vx < img.get_width() - 2:
				img.set_pixel(vx - 1, dy, vine[0])
				img.set_pixel(vx, dy, vine[3] if (dy % 3 == 0) else vine[2])
				img.set_pixel(vx + 1, dy, vine[1])
				img.set_pixel(vx + 2, dy, vine[0])

static func _draw_blood_altar(img: Image, idx: int, props: Image) -> void:
	# 48x40 正立高对比暗黑哥特血腥祭坛（冷灰石轮廓+尖拱石柱+鲜红血池血瀑+双烛台火苗）
	var st := [Color("#0c0104"), Color("#3b2830"), Color("#6b565e"), Color("#a68c94")]
	var bl := [Color("#5c0916"), Color("#a81426"), Color("#e62238"), Color("#ff7582")]
	# 两级宽大阶梯底座
	img.fill_rect(Rect2i(3, 35, 42, 4), st[2])
	img.fill_rect(Rect2i(4, 35, 40, 1), st[3])
	img.fill_rect(Rect2i(6, 31, 36, 4), st[1])
	img.fill_rect(Rect2i(7, 31, 34, 1), st[3])
	# 中央哥特石祭台柱身 + 尖拱镂空洞
	img.fill_rect(Rect2i(10, 19, 28, 12), st[2])
	img.fill_rect(Rect2i(11, 20, 26, 10), st[1])
	for y in range(22, 31):
		var half := mini(6, (y - 20))
		for x in range(24 - half, 24 + half):
			img.set_pixel(x, y, st[0])
	# 祭台宽大石桌面（冷灰高光顶缘，在暗红背景前一眼辨认！）
	img.fill_rect(Rect2i(4, 17, 40, 4), st[2])
	img.fill_rect(Rect2i(2, 16, 44, 2), st[3])
	# 台面发光鲜红血池 + 3 道醒目垂流血瀑
	img.fill_rect(Rect2i(9, 16, 30, 3), bl[2])
	img.fill_rect(Rect2i(12, 16, 24, 1), bl[3])
	for sx: int in [15, 23, 31]:
		var drip: int = 7 + ((sx + idx * 3) % 8)
		for dy in range(drip):
			img.set_pixel(sx, 19 + dy, bl[3] if dy == drip - 1 else bl[2])
			img.set_pixel(sx + 1, 19 + dy, bl[1])
	# 两侧复用紫烛的三帧燃烧图，错开一帧。中央仍是祭坛自己的红焰。
	for side in 2:
		var frame := 1 + (idx + side) % 3
		img.blend_rect(props, Rect2i(frame * 16, 16, 16, 16), Vector2i(2 + side * 28, 0))
	_stamp(img, Vector2i(20, 7), FLAMES[(idx + 1) % 3], bl)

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
		var corrupt := key.ends_with("_corrupt") or key == "temple_blood_altar"
		glow.modulate = Color("#c91e3044") if corrupt else Color("#ffd97848")
		glow.position = Vector2(0, 4 if corrupt else -4)
		glow.show_behind_parent = true
		art.add_child(glow)
		art.play()
	# 圣火盆、腐化火盆、壁灯火把、血腥祭坛自带真实 PointLight2D 照亮环境，并支持互动爆燃/共鸣机关反馈
	if key in ["temple_brazier_holy", "temple_brazier_corrupt", "temple_torch_wall", "temple_blood_altar"]:
		var light := PointLight2D.new()
		light.name = "TempleLight"
		light.texture = Atmosphere.light_texture()
		if key in ["temple_brazier_holy", "temple_torch_wall"]:
			light.color = Color("#ffe39b")
			light.energy = 0.78 if key == "temple_brazier_holy" else 0.68
			light.texture_scale = 0.92 if key == "temple_brazier_holy" else 0.78
			light.position = Vector2(0, -6)
		elif key == "temple_blood_altar":
			light.color = Color("#ff3850")
			light.energy = 0.92
			light.texture_scale = 1.15
			light.position = Vector2(0, -4)
		else:
			light.color = Color("#d62b42")
			light.energy = 0.58
			light.texture_scale = 0.74
			light.position = Vector2(0, 6)
		prop.add_child(light)
		var mech := TempleMechanismFX.new()
		mech.name = "TempleMechanismFX"
		mech.kind = "blood_altar" if key == "temple_blood_altar" else ("corrupt_torch" if key == "temple_brazier_corrupt" else "holy_torch")
		mech.light_node = light
		mech.base_energy = light.energy
		prop.add_child(mech)
	# 缠藤鱼骨：受主角经过或按 E 触发晃动+骨响+血滴粒子机关反馈
	if key == "temple_vine_fishbone":
		var bone_mech := TempleMechanismFX.new()
		bone_mech.name = "TempleMechanismFX"
		bone_mech.kind = "fishbone"
		bone_mech.art_node = art
		prop.add_child(bone_mech)
	# 希腊竖琴：可互动演奏（靠近按 E 拨弦发声 + 飘出金白音符光点）
	if key == "temple_harp":
		var interact := HarpInteract.new()
		interact.name = "HarpInteract"
		prop.add_child(interact)
	return prop

class TempleMechanismFX extends Node2D:
	var kind := "holy_torch"
	var light_node: PointLight2D = null
	var art_node: Node2D = null
	var base_energy := 0.75
	var _cooldown := 0.0
	var _flare := 0.0
	var _sway_t := 0.0
	var _prev_e := false
	var _prev_near := false
	var _sparks: Array[Dictionary] = []

	func _process(dt: float) -> void:
		_cooldown = maxf(0.0, _cooldown - dt)
		_flare = maxf(0.0, _flare - dt * 1.45)
		if light_node != null:
			var flicker := sin(Time.get_ticks_msec() * 0.009 + global_position.x * 0.1) * 0.06
			light_node.energy = base_energy + flicker + _flare * 0.65
		if art_node != null and _sway_t > 0.0:
			_sway_t = maxf(0.0, _sway_t - dt * 2.2)
			art_node.rotation = sin(_sway_t * 20.0) * 0.16 * _sway_t
		for i in range(_sparks.size() - 1, -1, -1):
			var sp: Dictionary = _sparks[i]
			sp.t = float(sp.t) + dt
			sp.pos = Vector2(sp.pos) + Vector2(sp.vel) * dt
			if float(sp.t) >= float(sp.life):
				_sparks.remove_at(i)
		var hero := get_tree().get_first_node_in_group("player") as Node2D
		var near := hero != null and hero.global_position.distance_to(global_position) <= 30.0
		var e_now := GameKeys.held(KEY_E)
		if _cooldown <= 0.0:
			if kind == "fishbone" and near and not _prev_near:
				_trigger()
			elif near and e_now and not _prev_e:
				_trigger()
		_prev_near = near
		_prev_e = e_now
		if _flare > 0.0 or not _sparks.is_empty():
			queue_redraw()

	func _trigger() -> void:
		_cooldown = 0.45
		_flare = 1.0
		var audio := get_node_or_null("/root/AudioManager")
		if kind == "fishbone":
			_sway_t = 1.0
			if audio != null and audio.has_method("play_sfx"):
				audio.play_sfx("hippo_step_bone", 0.85, -8.0)
			for i in 5:
				_sparks.append({
					"pos": Vector2((i - 2) * 5.0, 2.0),
					"vel": Vector2((i - 2) * 4.0, 18.0 + float(i % 2) * 8.0),
					"t": 0.0,
					"life": 0.65,
					"col": Color("#e6293f") if (i & 1) == 0 else Color("#f0e9ec"),
				})
		elif kind == "blood_altar":
			if audio != null and audio.has_method("play_sfx"):
				audio.play_sfx("altar_save_chime", 0.62, -5.0)
			for i in 8:
				var ang := -PI * 0.5 + (float(i) - 3.5) * 0.28
				_sparks.append({
					"pos": Vector2((i - 3.5) * 3.0, -4.0),
					"vel": Vector2(cos(ang) * 16.0, sin(ang) * 26.0 - 6.0),
					"t": 0.0,
					"life": 0.85,
					"col": Color("#ff5964") if (i & 1) == 0 else Color("#ff9966"),
				})
		else:
			if audio != null and audio.has_method("play_sfx"):
				audio.play_sfx("altar_save_chime", 1.35 if kind == "holy_torch" else 0.78, -9.0)
			var c := Color("#ffe699") if kind == "holy_torch" else Color("#ff4757")
			for i in 6:
				_sparks.append({
					"pos": Vector2((i - 2.5) * 2.0, -6.0 if kind == "holy_torch" else 6.0),
					"vel": Vector2((i - 2.5) * 5.0, -24.0 if kind == "holy_torch" else 20.0),
					"t": 0.0,
					"life": 0.65,
					"col": c,
				})
		queue_redraw()

	func _draw() -> void:
		for sp in _sparks:
			var a := clampf(1.0 - float(sp.t) / float(sp.life), 0.0, 1.0)
			var p := Vector2(sp.pos)
			var c: Color = sp.col
			c.a = a
			draw_rect(Rect2(roundf(p.x), roundf(p.y), 2, 2), c)

class HarpInteract extends Node2D:
	const NOTES := [1.0, 1.122, 1.26, 1.498, 1.682, 2.0]
	var _cooldown := 0.0
	var _note_idx := 0
	var _pulse := 0.0
	var _prev_e := false
	var _sparks: Array[Dictionary] = []

	func _process(dt: float) -> void:
		_cooldown = maxf(0.0, _cooldown - dt)
		_pulse = maxf(0.0, _pulse - dt * 2.4)
		for i in range(_sparks.size() - 1, -1, -1):
			var sp: Dictionary = _sparks[i]
			sp.t = float(sp.t) + dt
			sp.pos = Vector2(sp.pos) + Vector2(sp.vel) * dt
			if float(sp.t) >= float(sp.life):
				_sparks.remove_at(i)
		var e_now := GameKeys.held(KEY_E)
		if _cooldown <= 0.0 and e_now and not _prev_e:
			var hero := get_tree().get_first_node_in_group("player") as Node2D
			if hero != null and hero.global_position.distance_to(global_position) <= 28.0:
				_strum()
		_prev_e = e_now
		if _pulse > 0.0 or not _sparks.is_empty():
			queue_redraw()

	func _strum() -> void:
		_cooldown = 0.25
		_pulse = 1.0
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null and audio.has_method("play_sfx"):
			audio.play_sfx("altar_save_chime", NOTES[_note_idx % NOTES.size()], -6.0)
		_note_idx += 1
		for i in 6:
			var ang := -PI * 0.5 + (float(i) - 2.5) * 0.34
			_sparks.append({
				"pos": Vector2((i - 2.5) * 2.2, -4.0),
				"vel": Vector2(cos(ang) * 14.0, sin(ang) * 22.0 - 8.0),
				"t": 0.0,
				"life": 0.75 + float(i % 3) * 0.15,
			})
		queue_redraw()

	func _draw() -> void:
		if _pulse > 0.0:
			draw_rect(Rect2(-6, -10, 12, 16), Color(1.0, 0.94, 0.68, _pulse * 0.28))
		for sp in _sparks:
			var a := clampf(1.0 - float(sp.t) / float(sp.life), 0.0, 1.0)
			var p := Vector2(sp.pos)
			draw_rect(Rect2(roundf(p.x), roundf(p.y), 2, 2), Color(1.0, 0.95, 0.72, a))
			draw_rect(Rect2(roundf(p.x) + 1, roundf(p.y) - 2, 1, 2), Color(0.92, 0.96, 1.0, a * 0.85))
